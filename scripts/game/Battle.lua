-- Battle.lua
-- 上半屏战场模拟（纯逻辑，不依赖引擎），逻辑坐标 W × H，渲染时缩放。
--
-- 战场示意（竖屏，敌人自上而下推进）：
--   y=0    ┌──────────────────────┐  ← 厄运迷雾：敌人出生
--          │   ●  ●   ●           │  敌人向下走
--          │                      │
--   y=318  │  [剑] [盾] [剑] [  ] │  前排（挡怪，最多 4）
--   y=372  │  [弓] [法] [  ] [  ] │  后排（远程，最多 4）
--   y=400  ╞══════ 城 墙 ═════════╡  敌人碰到城墙 → 扣城墙血并消失
--          └──────────────────────┘
-- 敌人逻辑：地面敌人遇到「存活的前排」就锁定最近（盾卫优先嘲讽）开打；
--           前排全倒则找后排；都没有就冲城墙。飞行敌人（噩梦蝠）无视阻挡直冲城墙。

local Config = require("game/Config")

local Battle = {}
Battle.__index = Battle

Battle.W = 360
Battle.H = 420
Battle.FRONT_Y = 318
Battle.BACK_Y = 372
Battle.WALL_Y = 400
Battle.SLOT_X = { 45, 135, 225, 315 }
local SLOT_ORDER = { 2, 3, 1, 4 }        -- 先占中间，阵型好看

local PROJ_POOL, PART_POOL, FLOAT_POOL = 64, 220, 48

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
    self.projectiles = newPool(PROJ_POOL, { kind = "arrow", x = 0, y = 0, tx = 0, ty = 0, target = false, speed = 0, dmg = 0, splash = 0 })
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
    self.rally = { sword = 0, bow = 0, shield = 0, mage = 0 }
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
local function unitStats(self, u)
    local base = Config.UNITS[u.type]
    local mul = Config.STAR_MUL[u.star]
    return base.hp * mul, base.atk * mul * self.typeAtk[u.type] * self.globalAtk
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
    u.dead = false
    u.summonT = 0
end

-- 升星演出：光柱 + 金色爆点 + 飘字
function Battle:StarUpFx(u)
    self:Burst(u.x, u.y - 20, 18, Config.PAL.luck, 120, 3)
    self:Particle("ring", u.x, u.y - 10, 0, 0, 0.5, 40, Config.PAL.luck)
    self:Float(u.x, u.y - 56, u.star == 3 and "★★★" or "★★", Config.PAL.luck, 18)
end

--- 召唤：同种同星已有 2 个 → 直接合成升星；否则占空位；排满 → 升级同种最低星；还不行 → 折算金币
function Battle:Summon(type, star)
    star = math.min(star, 3)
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
        print(string.format("[Battle] Merge %s -> %d star", type, keep.star))
        -- 连锁合成（例如 2★ 也凑满了）
        if keep.star < 3 and self:CountUnits(type, keep.star) >= Config.MERGE_COUNT then
            self:MergeChain(type, keep.star)
        end
        return "merge"
    end

    local row = Config.UNITS[type].row
    local slot = freeSlot(self, row)
    if slot then
        local u = {
            type = type, star = star, row = row, slot = slot,
            x = Battle.SLOT_X[slot], y = row == "front" and Battle.FRONT_Y or Battle.BACK_Y,
            cdT = 0.3, atkAnim = 0, flash = 0, dead = false, hp = 1, maxHp = 1,
        }
        refreshUnit(self, u)
        self.units[#self.units + 1] = u
        self:Particle("pillar", u.x, u.y, 0, 0, 0.7, 30, Config.FACES[type].color)
        self:Burst(u.x, u.y - 14, 12, Config.FACES[type].color, 100, 2.5)
        if star >= 2 then self:StarUpFx(u) end
        print(string.format("[Battle] Summon %s %d star at %s slot %d", type, star, row, slot))
        if star < 3 and self:CountUnits(type, star) >= Config.MERGE_COUNT then
            self:MergeChain(type, star)
        end
        return "summon"
    end

    -- 排满：折算金币（升星只能靠合成，保证养成节奏）
    self.game.AddGold(5, Battle.W / 2, Battle.FRONT_Y - 40)
    self:Float(Battle.W / 2, Battle.FRONT_Y - 60, "满员 +5", Config.PAL.luck, 15)
    print("[Battle] Row full, converted to gold")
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
        print(string.format("[Battle] Chain merge %s -> %d star", type, star))
    end
end

function Battle:Buff(type)
    self.typeAtk[type] = self.typeAtk[type] + Config.BUFF_ATK
    self.rally[type] = Config.RALLY_TIME
    for _, u in ipairs(self.units) do
        if u.type == type and not u.dead then
            self:Particle("ring", u.x, u.y - 6, 0, 0, 0.45, 26, Config.FACES[type].color)
            self:Float(u.x, u.y - 50, "攻↑", Config.PAL.good, 15)
        end
    end
end

function Battle:Rainbow()
    for _, u in ipairs(self.units) do
        local hp = unitStats(self, u)
        u.maxHp, u.hp, u.dead = hp, hp, false
        self:Particle("ring", u.x, u.y - 6, 0, 0, 0.6, 34, Config.PAL.luck)
    end
    self:HealWall(Config.RAINBOW_WALL)
    self.game.AddGold(Config.RAINBOW_GOLD, Battle.W / 2, Battle.WALL_Y - 30)
    self.flash, self.flashColor = 0.35, Config.PAL.luck
end

function Battle:Ult(type)
    self.flash, self.flashColor = 0.5, Config.FACES[type].color
    self.shake = 0.35
    if type == "shield" then
        self:HealWall(8)
        for _, u in ipairs(self.units) do u.hp, u.dead = u.maxHp, false end
        return
    end
    local dmg = 100 * Config.WAVE_HP_GROWTH ^ math.max(0, self.wave - 1)
    for _, e in ipairs(self.enemies) do
        if not e.dead then
            self:Particle("ring", e.x, e.y, 0, 0, 0.5, 30, Config.FACES[type].color)
            self:DamageEnemy(e, dmg)
        end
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
        u.maxHp, u.hp, u.dead = hp, hp, false
    end
end

---------------------------------------------------------------------------
-- 波次与敌人
---------------------------------------------------------------------------
function Battle:StartWave(n)
    self.wave = n
    self.queue = Config.WaveList(n)
    self.queueIdx = 1
    self.spawnT = 0.6
    self.spawnTotal = #self.queue
    self.killed = 0
    self.boss = nil
    print(string.format("[Battle] Wave %d start, %d enemies", n, #self.queue))
end

function Battle:SpawnEnemy(kind)
    local def = Config.ENEMIES[kind]
    local hp = def.hp * Config.WAVE_HP_GROWTH ^ (self.wave - 1)
    local e = {
        kind = kind, x = 30 + math.random() * (Battle.W - 60), y = -def.radius,
        hp = hp, maxHp = hp, spd = def.spd * (0.9 + math.random() * 0.2),
        atk = def.atk * Config.WAVE_ATK_GROWTH ^ (self.wave - 1), cd = def.cd, cdT = 0,
        radius = def.radius, flying = def.flying, isBoss = def.boss,
        flash = 0, dead = false, laneOff = (math.random() - 0.5) * 26, phase = math.random() * 6.28,
        atkAnim = 0,
    }
    if e.isBoss then e.x = Battle.W / 2; self.boss = e end
    self.enemies[#self.enemies + 1] = e
end

function Battle:DamageEnemy(e, dmg)
    if e.dead then return end
    e.hp = e.hp - dmg
    e.flash = 0.12
    self:Float(e.x + (math.random() - 0.5) * 10, e.y - e.radius - 6, tostring(math.floor(dmg + 0.5)), Config.PAL.text, 13)
    if e.hp <= 0 then
        e.dead = true
        self.killed = self.killed + 1
        self:Burst(e.x, e.y, e.isBoss and 40 or 12, Config.PAL.doom, e.isBoss and 200 or 110, e.isBoss and 4 or 2.5)
        local g = Config.ENEMIES[e.kind].gold
        self.game.AddGold(g, e.x, e.y)
        if e.isBoss then self.shake = 0.5; self.flash, self.flashColor = 0.4, Config.PAL.luck end
    end
end

local function damageUnit(self, u, dmg)
    u.hp = u.hp - dmg
    u.flash = 0.12
    if u.hp <= 0 then
        u.hp = 0
        u.dead = true
        self:Burst(u.x, u.y - 14, 10, Config.PAL.textDim, 80, 2.5)
        print("[Battle] Unit down: " .. u.type)
    end
end

local function pickBlocker(self, e)
    local best, bestD, row = nil, 1e9, nil
    -- 先看前排，再看后排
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
                local v = preferLow and -e.y or d     -- 远程优先打最靠近城墙的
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
    for k, v in pairs(self.rally) do
        if v > 0 then self.rally[k] = v - dt end
    end

    -- 出怪
    if self.queueIdx <= #self.queue then
        self.spawnT = self.spawnT - dt
        if self.spawnT <= 0 then
            self:SpawnEnemy(self.queue[self.queueIdx])
            self.queueIdx = self.queueIdx + 1
            self.spawnT = Config.SpawnInterval(self.wave)
        end
    end

    -- 敌人
    for _, e in ipairs(self.enemies) do
        if not e.dead then
            if e.flash > 0 then e.flash = e.flash - dt end
            if e.atkAnim > 0 then e.atkAnim = e.atkAnim - dt end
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
                    print(string.format("[Battle] Wall hit -%d, hp=%d", dmg, self.wallHp))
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
            local spd = self.rally[u.type] > 0 and Config.RALLY_SPEED or 1
            u.cdT = u.cdT - dt * spd
            if u.cdT <= 0 then
                local target = nearestEnemy(self, u, def.range, def.kind ~= "melee")
                if target then
                    local _, atk = unitStats(self, u)
                    u.cdT = def.cd
                    u.atkAnim = 0.2
                    if def.kind == "melee" then
                        self:Particle("slash", target.x, target.y, 0, 0, 0.22, 18 + u.star * 4, Config.FACES[u.type].color)
                        self:DamageEnemy(target, atk)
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
                            if ex * ex + ey * ey <= (p.splash + e.radius) ^ 2 then self:DamageEnemy(e, p.dmg) end
                        end
                    end
                elseif p.target and not p.target.dead then
                    self:DamageEnemy(p.target, p.dmg)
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

    -- 清理死亡敌人（倒序原地删，无新表）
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
