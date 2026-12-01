-- Battle.lua
-- 上半屏战场模拟（纯逻辑，不依赖引擎），逻辑坐标 W × H，渲染时缩放。

local Config = require("game/Config")

local Battle = {}
Battle.__index = Battle

Battle.W = 360
Battle.H = 420
Battle.FRONT_Y = 318
Battle.BACK_Y = 372
Battle.WALL_Y = 400
Battle.SLOT_X = Config.FIELD_X
local SLOT_ORDER = { 3, 4, 2, 5, 1, 6 }

local PROJ_POOL, PART_POOL, FLOAT_POOL = 64, 240, 48

local function newPool(n, proto)
    local p = {}
    for i = 1, n do
        local o = { active = false }
        for k, v in pairs(proto) do o[k] = v end
        p[i] = o
    end
    return p
end

function Battle.New(game)
    local self = setmetatable({}, Battle)
    self.game = game
    self.projectiles = newPool(PROJ_POOL, { kind = "arrow", x = 0, y = 0, tx = 0, ty = 0, target = false, src = false, speed = 0, dmg = 0, splash = 0 })
    self.particles = newPool(PART_POOL, { kind = "spark", x = 0, y = 0, vx = 0, vy = 0, life = 0, max = 1, size = 1, color = false })
    self.floaters = newPool(FLOAT_POOL, { x = 0, y = 0, text = "", life = 0, max = 1, color = false, size = 14 })
    self:Reset()
    return self
end

function Battle:Reset()
    self.units = {}
    self.enemies = {}
    for _, p in ipairs(self.projectiles) do p.active = false end
    for _, p in ipairs(self.particles) do p.active = false end
    for _, p in ipairs(self.floaters) do p.active = false end
    self.typeAtk = { sword = 1, bow = 1, shield = 1, mage = 1 }
    self.globalAtk = 1
    self.waveAtk = 1
    self.waveSpd = 1
    self.waveShield = 0
    self.waveThunder = 0
    self.pendingThunder = 0
    self.thunderTimer = 0
    self.pendingDoomPips = 0
    self.doomBuff = 0
    self.flushSuit = nil
    self.active = false
    self.wallMax = Config.WALL_HP
    self.wallHp = Config.WALL_HP
    self.wave = 0
    self.queue = {}
    self.queueIdx = 1
    self.spawnT = 0
    self.spawnTotal = 0
    self.killed = 0
    self.flash = 0
    self.flashColor = Config.PAL.luck
    self.shake = 0
    self.time = 0
    self.boss = nil
end

---------------------------------------------------------------------------
-- 特效池
---------------------------------------------------------------------------
function Battle:Particle(kind, x, y, vx, vy, life, size, color)
    for _, p in ipairs(self.particles) do
        if not p.active then
            p.active, p.kind, p.x, p.y, p.vx, p.vy = true, kind, x, y, vx, vy
            p.life, p.max, p.size, p.color = life, life, size, color
            return p
        end
    end
end

function Battle:Burst(x, y, n, color, speed, size)
    for _ = 1, n do
        local a = math.random() * math.pi * 2
        local s = speed * (0.4 + math.random() * 0.8)
        self:Particle("spark", x, y, math.cos(a) * s, math.sin(a) * s, 0.35 + math.random() * 0.35, size, color)
    end
end

function Battle:Float(x, y, text, color, size)
    for _, f in ipairs(self.floaters) do
        if not f.active then
            f.active, f.x, f.y, f.text, f.color, f.size = true, x, y, text, color, size or 14
            f.life, f.max = 0.9, 0.9
            return
        end
    end
end

---------------------------------------------------------------------------
-- 我方棋子
---------------------------------------------------------------------------
local function suitMul(self, u)
    return (self.flushSuit and self.flushSuit == u.suit) and 2 or 1
end

local function unitStats(self, u)
    local base = Config.UNITS[u.type]
    local mul = Config.STAR_MUL[u.star]
    local atk = base.atk * mul * self.typeAtk[u.type] * self.globalAtk * self.waveAtk
    if u.suit == "S" then atk = atk * (1 + Config.SUIT_ATK * suitMul(self, u)) end
    return base.hp * mul, atk
end

function Battle:CountUnits(type, star)
    local n = 0
    for _, u in ipairs(self.units) do
        if u.type == type and u.star == star then n = n + 1 end
    end
    return n
end

local function freeSlot(self, row)
    for _, s in ipairs(SLOT_ORDER) do
        local used = false
        for _, u in ipairs(self.units) do
            if u.row == row and u.slot == s then used = true break end
        end
        if not used then return s end
    end
end

local function refreshUnit(self, u)
    local hp = unitStats(self, u)
    u.maxHp = hp
    u.hp = hp
    u.shield = (self.waveShield > 0) and math.floor(hp * 0.25 * self.waveShield) or 0
    u.dead = false
    u.summonT = 0
end

function Battle:ApplyWaveShield()
    if self.waveShield <= 0 then return end
    for _, u in ipairs(self.units) do
        if not u.dead then
            local targetShield = math.floor(u.maxHp * 0.25 * self.waveShield)
            u.shield = math.max(u.shield or 0, targetShield)
        end
    end
end

function Battle:StarUpFx(u)
    self:Burst(u.x, u.y - 20, 18, Config.PAL.luck, 120, 3)
    self:Particle("ring", u.x, u.y - 10, 0, 0, 0.5, 40, Config.PAL.luck)
    self:Float(u.x, u.y - 56, "升星", Config.PAL.luck, 15)
    if self.game and self.game.Emit then self.game.Emit("merge") end
end

function Battle:Summon(type, star, suit, divine)
    star = math.min(star, 3)
    suit = suit or "S"
    if star < 3 and self:CountUnits(type, star) >= Config.MERGE_COUNT - 1 then
        local keep, removeIdx
        for i, u in ipairs(self.units) do
            if u.type == type and u.star == star then
                if not keep then keep = u else removeIdx = i break end
            end
        end
        local removed = table.remove(self.units, removeIdx)
        self:Burst(removed.x, removed.y - 16, 10, Config.FACES[type].color, 90, 2.5)
        keep.star = star + 1
        refreshUnit(self, keep)
        self:StarUpFx(keep)
        if keep.star < 3 and self:CountUnits(type, keep.star) >= Config.MERGE_COUNT then
            self:MergeChain(type, keep.star)
        end
        return "merge"
    end

    local row = Config.UNITS[type].row
    local slot = freeSlot(self, row)
    if slot then
        local u = {
            type = type, star = star, suit = suit, row = row, slot = slot, divine = divine == true,
            x = Battle.SLOT_X[slot], y = row == "front" and Battle.FRONT_Y or Battle.BACK_Y,
            cdT = 0.3, atkAnim = 0, flash = 0, dead = false, hp = 1, maxHp = 1, shield = 0,
        }
        refreshUnit(self, u)
        self.units[#self.units + 1] = u
        self:Particle("pillar", u.x, u.y, 0, 0, 0.7, 30, Config.FACES[type].color)
        self:Burst(u.x, u.y - 14, 12, Config.FACES[type].color, 100, 2.5)
        if self.game and self.game.Emit then self.game.Emit("summon") end
        if star >= 2 then self:StarUpFx(u) end
        if star < 3 and self:CountUnits(type, star) >= Config.MERGE_COUNT then
            self:MergeChain(type, star)
        end
        return "summon"
    end

    self.game.AddGold(5, Battle.W / 2, Battle.FRONT_Y - 40)
    self:Float(Battle.W / 2, Battle.FRONT_Y - 60, "满员 +5", Config.PAL.luck, 15)
    return "gold"
end

function Battle:MergeChain(type, star)
    while star < 3 and self:CountUnits(type, star) >= Config.MERGE_COUNT do
        local found = {}
        for i, u in ipairs(self.units) do
            if u.type == type and u.star == star then found[#found + 1] = i end
            if #found >= Config.MERGE_COUNT then break end
        end
        local keep = self.units[found[1]]
        for k = #found, 2, -1 do
            local r = table.remove(self.units, found[k])
            self:Burst(r.x, r.y - 16, 10, Config.FACES[type].color, 90, 2.5)
        end
        keep.star = star + 1
        refreshUnit(self, keep)
        self:StarUpFx(keep)
        star = keep.star
    end
end

function Battle:HealWall(n)
    self.wallHp = math.min(self.wallMax, self.wallHp + n)
    self:Float(Battle.W / 2, Battle.WALL_Y - 16, "+" .. n, Config.PAL.good, 18)
    self.game.MarkDirty()
end

function Battle:ReviveAll()
    for _, u in ipairs(self.units) do
        local hp = unitStats(self, u)
        u.maxHp, u.hp, u.dead, u.shield = hp, hp, false, 0
    end
end

---------------------------------------------------------------------------
-- 波次与敌人
---------------------------------------------------------------------------
function Battle:StartWave(n)
    self.isTutorialWave = (n == 0)
    self.wave = self.isTutorialWave and 1 or n
    self.queue = self.isTutorialWave and { "slime", "slime", "slime", "slime" } or Config.WaveList(n)
    self.queueIdx = 1
    self.spawnT = self.isTutorialWave and 0.25 or 0.6
    self.spawnTotal = #self.queue
    self.killed = 0
    self.boss = nil
    self.active = true
    self.doomBuff = math.min(Config.DOOM_BUFF_MAX, (self.pendingDoomPips or 0) * Config.DOOM_BUFF_PER_PIP)
    self.pendingDoomPips = 0
    self.pendingThunder = self.waveThunder or 0
    self.thunderTimer = 1.6
    self:ApplyWaveShield()
    print(string.format("[Battle] Wave %d start, %d enemies (doomBuff=%.2f)", n, #self.queue, self.doomBuff))
end

function Battle:EndWave()
    self.active = false
    self.isTutorialWave = false
    self.waveAtk, self.waveSpd, self.flushSuit = 1, 1, nil
    self.waveShield, self.waveThunder, self.pendingThunder = 0, 0, 0
    self.doomBuff = 0
    self:ReviveAll()
end

function Battle:SpawnEnemy(kind)
    local def = Config.ENEMIES[kind]
    local mult = 1 + (self.doomBuff or 0)
    local hp = def.hp * (Config.WAVE_HP_GROWTH ^ (self.wave - 1)) * mult
    local e = {
        kind = kind, x = 30 + math.random() * (Battle.W - 60), y = -def.radius,
        hp = hp, maxHp = hp, spd = def.spd * (0.9 + math.random() * 0.2),
        atk = def.atk * (Config.WAVE_ATK_GROWTH ^ (self.wave - 1)) * mult, cd = def.cd, cdT = 0,
        radius = def.radius, flying = def.flying, isBoss = def.boss,
        flash = 0, dead = false, laneOff = (math.random() - 0.5) * 26, phase = math.random() * 6.28,
        atkAnim = 0, poisonT = 0, poisonDps = 0,
    }
    if e.isBoss then e.x = Battle.W / 2; self.boss = e end
    self.enemies[#self.enemies + 1] = e
end

function Battle:TriggerThunder()
    local hits = 0
    for _, e in ipairs(self.enemies) do
        if not e.dead and hits < 3 then
            hits = hits + 1
            local dmg = math.max(26, e.maxHp * 0.22)
            self:Particle("lightning", e.x, e.y, 0, 0, 0.35, 22, Config.PAL.luck)
            self:Burst(e.x, e.y, 12, Config.PAL.luck, 130, 3)
            self:DamageEnemy(e, dmg, nil, false)
        end
    end
    if hits > 0 then
        self.flash, self.flashColor = 0.2, Config.PAL.luck
        if self.game and self.game.Emit then self.game.Emit("combo") end
    end
end

function Battle:DamageEnemy(e, dmg, src, quiet)
    if e.dead then return end
    e.hp = e.hp - dmg
    if not quiet then
        e.flash = 0.12
        self:Float(e.x + (math.random() - 0.5) * 10, e.y - e.radius - 6, tostring(math.floor(dmg + 0.5)), Config.PAL.text, 13)
        if self.game and self.game.Emit then self.game.Emit("hit") end
    end
    if src and src.suit == "C" then
        e.poisonDps = math.max(e.poisonDps, dmg * Config.SUIT_POISON * suitMul(self, src) / 2)
        e.poisonT = 2
    end
    if e.hp <= 0 then
        e.dead = true
        self.killed = self.killed + 1
        self:Burst(e.x, e.y, e.isBoss and 40 or 12, Config.PAL.doom, e.isBoss and 200 or 110, e.isBoss and 4 or 2.5)
        local g = Config.ENEMIES[e.kind].gold
        if src and src.suit == "D" then g = g + Config.SUIT_GOLD * suitMul(self, src) end
        self.game.AddGold(g, e.x, e.y)
        if e.isBoss then
            self.shake = 0.5
            self.flash, self.flashColor = 0.4, Config.PAL.luck
            if self.game and self.game.Emit then self.game.Emit("boss_die") end
        end
    end
end

local function damageUnit(self, u, dmg)
    if u.shield and u.shield > 0 then
        local absorbed = math.min(u.shield, dmg)
        u.shield = u.shield - absorbed
        dmg = dmg - absorbed
        if dmg <= 0 then
            u.flash = 0.08
            return
        end
    end
    u.hp = u.hp - dmg
    u.flash = 0.12
    if u.hp <= 0 then
        u.hp = 0
        u.dead = true
        self:Burst(u.x, u.y - 14, 10, Config.PAL.textDim, 80, 2.5)
    end
end

local function pickBlocker(self, e)
    local best, bestD, row = nil, 1e9, nil
    for pass = 1, 2 do
        row = pass == 1 and "front" or "back"
        for _, u in ipairs(self.units) do
            if not u.dead and u.row == row then
                local d = math.abs(u.x - e.x)
                if Config.UNITS[u.type].taunt then d = d - 90 end
                if d < bestD then best, bestD = u, d end
            end
        end
        if best then return best end
    end
end

local function nearestEnemy(self, u, range, preferLow)
    local best, bestV = nil, nil
    for _, e in ipairs(self.enemies) do
        if not e.dead then
            local dx, dy = e.x - u.x, e.y - (u.y - 14)
            local d = math.sqrt(dx * dx + dy * dy) - e.radius
            if d <= range then
                local v = preferLow and -e.y or d
                if not bestV or v < bestV then best, bestV = e, v end
            end
        end
    end
    return best
end

function Battle:FireProjectile(kind, u, target, dmg, splash)
    for _, p in ipairs(self.projectiles) do
        if not p.active then
            p.active, p.kind = true, kind
            p.x, p.y = u.x, u.y - 26
            p.tx, p.ty = target.x, target.y
            p.target = target
            p.src = u
            p.speed = kind == "arrow" and 520 or 300
            p.dmg, p.splash = dmg, splash or 0
            return
        end
    end
end

function Battle:Update(dt)
    self.time = self.time + dt
    if self.flash > 0 then self.flash = self.flash - dt end
    if self.shake > 0 then self.shake = self.shake - dt end

    if self.active and self.queueIdx <= #self.queue then
        self.spawnT = self.spawnT - dt
        if self.spawnT <= 0 then
            self:SpawnEnemy(self.queue[self.queueIdx])
            self.queueIdx = self.queueIdx + 1
            self.spawnT = self.isTutorialWave and 0.55 or Config.SpawnInterval(self.wave)
        end
    end

    if self.active and self.pendingThunder > 0 and #self.enemies > 0 then
        self.thunderTimer = self.thunderTimer - dt
        if self.thunderTimer <= 0 then
            self.pendingThunder = self.pendingThunder - 1
            self.thunderTimer = 2.0
            self:TriggerThunder()
        end
    end

    -- 敌人
    for _, e in ipairs(self.enemies) do
        if not e.dead then
            if e.flash > 0 then e.flash = e.flash - dt end
            if e.atkAnim > 0 then e.atkAnim = e.atkAnim - dt end
            if e.poisonT > 0 then
                e.poisonT = e.poisonT - dt
                self:DamageEnemy(e, e.poisonDps * dt, nil, true)
            end
            local blocker = (not e.flying) and e.y > Battle.FRONT_Y - 110 and pickBlocker(self, e) or nil
            if blocker then
                local tx = blocker.x + e.laneOff
                local ty = blocker.y - 26 - e.radius * 0.4
                local dx, dy = tx - e.x, ty - e.y
                local d = math.sqrt(dx * dx + dy * dy)
                if d > 6 then
                    local s = e.spd * dt / d
                    e.x, e.y = e.x + dx * s, e.y + dy * s
                else
                    e.cdT = e.cdT - dt
                    if e.cdT <= 0 then
                        e.cdT = e.cd
                        e.atkAnim = 0.18
                        damageUnit(self, blocker, e.atk)
                    end
                end
            else
                e.y = e.y + e.spd * dt
                if e.flying then e.x = e.x + math.sin(self.time * 3 + e.phase) * 30 * dt end
                if e.y >= Battle.WALL_Y - e.radius * 0.5 then
                    e.dead = true
                    local dmg = Config.ENEMIES[e.kind].wallDmg
                    self.wallHp = math.max(0, self.wallHp - dmg)
                    self.shake = 0.25
                    self.flash, self.flashColor = 0.18, Config.PAL.bad
                    self:Burst(e.x, Battle.WALL_Y, 10, Config.PAL.bad, 120, 3)
                    self:Float(e.x, Battle.WALL_Y - 20, "-" .. dmg, Config.PAL.bad, 18)
                    self.killed = self.killed + 1
                    self.game.MarkDirty()
                    if self.game and self.game.Emit then self.game.Emit("wall_hit") end
                end
            end
        end
    end

    -- 我方棋子
    for _, u in ipairs(self.units) do
        if u.flash > 0 then u.flash = u.flash - dt end
        if u.atkAnim > 0 then u.atkAnim = u.atkAnim - dt end
        u.summonT = (u.summonT or 0) + dt
        if not u.dead then
            local def = Config.UNITS[u.type]
            local spd = self.waveSpd
            if u.suit == "H" and u.hp < u.maxHp then
                u.hp = math.min(u.maxHp, u.hp + u.maxHp * Config.SUIT_REGEN * suitMul(self, u) * dt)
            end
            u.cdT = u.cdT - dt * spd
            if u.cdT <= 0 then
                local target = nearestEnemy(self, u, def.range, def.kind ~= "melee")
                if target then
                    local _, atk = unitStats(self, u)
                    u.cdT = def.cd
                    u.atkAnim = 0.2
                    if def.kind == "melee" then
                        self:Particle("slash", target.x, target.y, 0, 0, 0.22, 18 + u.star * 4, Config.FACES[u.type].color)
                        self:DamageEnemy(target, atk, u)
                    else
                        self:FireProjectile(def.kind, u, target, atk, def.splash)
                    end
                end
            end
        end
    end

    -- 弹道
    for _, p in ipairs(self.projectiles) do
        if p.active then
            if p.target and not p.target.dead then p.tx, p.ty = p.target.x, p.target.y end
            local dx, dy = p.tx - p.x, p.ty - p.y
            local d = math.sqrt(dx * dx + dy * dy)
            local step = p.speed * dt
            if d <= step then
                p.active = false
                if p.splash > 0 then
                    self:Particle("ring", p.tx, p.ty, 0, 0, 0.35, p.splash, Config.FACES.mage.color)
                    for _, e in ipairs(self.enemies) do
                        if not e.dead then
                            local ex, ey = e.x - p.tx, e.y - p.ty
                            if ex * ex + ey * ey <= (p.splash + e.radius) ^ 2 then self:DamageEnemy(e, p.dmg, p.src) end
                        end
                    end
                elseif p.target and not p.target.dead then
                    self:DamageEnemy(p.target, p.dmg, p.src)
                end
                p.target = false
            else
                p.x, p.y = p.x + dx / d * step, p.y + dy / d * step
            end
        end
    end

    -- 粒子 / 飘字
    for _, p in ipairs(self.particles) do
        if p.active then
            p.life = p.life - dt
            if p.life <= 0 then p.active = false
            else
                p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
                if p.kind == "spark" then p.vy = p.vy + 160 * dt end
            end
        end
    end
    for _, f in ipairs(self.floaters) do
        if f.active then
            f.life = f.life - dt
            f.y = f.y - 28 * dt
            if f.life <= 0 then f.active = false end
        end
    end

    for i = #self.enemies, 1, -1 do
        if self.enemies[i].dead then table.remove(self.enemies, i) end
    end
end

function Battle:IsWaveClear()
    return self.queueIdx > #self.queue and #self.enemies == 0
end

function Battle:Remaining()
    return self.spawnTotal - self.killed
end

return Battle
