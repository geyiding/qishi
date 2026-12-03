-- Battle.lua
-- 上半屏战场模拟（纯逻辑，不依赖引擎），逻辑坐标 W × H，渲染时缩放。

local Config = require("game/Config")
local Vfx = require("game/Vfx")

local Battle = {}
Battle.__index = Battle

Battle.W = 360
Battle.H = 420
Battle.CARD_H = 72            -- 我方卡牌高度（与 Art.CARD_H 一致）：决定前排站位和敌人卡牌的停位
Battle.FRONT_Y = 286          -- 前排卡牌底边；与后排（372）之间留 86 像素，高星卡牌血条与底星绝不互挡
Battle.BACK_Y = 372
Battle.WALL_Y = 400
Battle.SLOT_X = Config.FIELD_X
-- 交战纵深（逻辑坐标，战场高 420）：保证所有交锋都发生在玩家看得见的屏幕中部
Battle.VISIBLE_Y = 30         -- 敌人进入此线以下才会被我方远程锁定（屏幕外不开火）
Battle.AGGRO_Y = 104          -- 敌人越过此线，我方近战才会出击追击
Battle.ENGAGE_Y = 128         -- 敌方远程单位必须走到此线以下才会停下射击（我方近战一定够得着）
Battle.MELEE_MIN_Y = 206      -- 我方近战卡牌底边最多推进到这里（卡面上沿约 134，战场正中），不再冲到屏幕顶端
local SLOT_ORDER = { 3, 4, 2, 5, 1, 6 }

local PROJ_POOL, PART_POOL, FLOAT_POOL, VFX_POOL = 96, 260, 56, 72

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
    self.projectiles = newPool(PROJ_POOL, { kind = "arrow", x = 0, y = 0, tx = 0, ty = 0, target = false, src = false, fromEnemy = false, speed = 0, dmg = 0, splash = 0, slowT = 0, slowMul = 1, knockback = 0,
        sprite = false, hitFx = false, hitScale = 1, projScale = 1 })
    self.particles = newPool(PART_POOL, { kind = "spark", x = 0, y = 0, vx = 0, vy = 0, tx = 0, ty = 0, life = 0, max = 1, size = 1, color = false })
    self.floaters = newPool(FLOAT_POOL, { x = 0, y = 0, text = "", life = 0, max = 1, color = false, size = 14 })
    self.vfx = newPool(VFX_POOL, { id = "", x = 0, y = 0, t = 0, dur = 0, size = 0, rot = 0, flip = false, alpha = 1,
        target = false, offY = 0, ground = false, sfx = false, gain = 0.55 })
    self:Reset()
    return self
end

function Battle:Reset()
    self.units = {}
    self.minions = {}
    self.fields = {}
    self.enemies = {}
    for _, p in ipairs(self.projectiles) do p.active = false end
    for _, p in ipairs(self.particles) do p.active = false end
    for _, p in ipairs(self.floaters) do p.active = false end
    for _, v in ipairs(self.vfx) do v.active = false end
    self.typeAtk = {}
    for k in pairs(Config.UNITS) do self.typeAtk[k] = 1 end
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
    self.mergeAnim = nil
    self.mergeDelay = 0
    self.mergePending = false
    self.summonBusy = false
    self:RecalcSynergy()
end

---------------------------------------------------------------------------
-- 特效池
---------------------------------------------------------------------------
function Battle:Particle(kind, x, y, vx, vy, life, size, color, tx, ty)
    for _, p in ipairs(self.particles) do
        if not p.active then
            p.active, p.kind, p.x, p.y, p.vx, p.vy = true, kind, x, y, vx, vy
            p.tx, p.ty = tx or 0, ty or 0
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

---------------------------------------------------------------------------
-- 通用序列帧特效（data/VfxCatalog.lua，60 组 + 职业预设）
---------------------------------------------------------------------------
--- 在逻辑坐标 (x, y) 播放特效 id；opts: scale / size / rot / flip / delay / follow(对象) / offY / ground / silent / gain / alpha
function Battle:Vfx(id, x, y, opts)
    local def = Vfx.Def(id)
    if not def then return nil end
    opts = opts or {}
    for _, v in ipairs(self.vfx) do
        if not v.active then
            v.active, v.id, v.x, v.y = true, id, x, y
            v.t = -(opts.delay or 0)
            v.dur = opts.dur or Vfx.Duration(id)
            v.size = (opts.size or def.size) * (opts.scale or 1)
            v.rot = opts.rot or 0
            v.flip = opts.flip == true
            v.alpha = opts.alpha or 1
            v.target = opts.follow or false
            v.offY = opts.offY or 0
            v.ground = opts.ground == true
            v.sfx = (not opts.silent) and def.sfx or false
            v.gain = opts.gain or 0.55
            return v
        end
    end
    return nil
end

--- 取某个单位 / 敌人对象的职业特效预设
function Battle:FxPreset(obj)
    if not obj then return nil end
    local def = (obj.type and Config.UNITS[obj.type]) or (obj.kind and Config.ENEMIES[obj.kind])
    return Vfx.PresetFor(def)
end

local function randRot(spread)
    return (math.random() - 0.5) * (spread or 0.8)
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
local function fieldLevelScale(lv)
    return 1 + math.max(0, (lv or 1) - 1) * 0.4
end

function Battle:GetField(fieldType)
    for _, f in ipairs(self.fields or {}) do
        if f.type == fieldType then return f end
    end
end

function Battle:DeployField(fieldType, level)
    local def = Config.FIELDS[fieldType]
    if not def then return end
    level = level or 1
    local existing = self:GetField(fieldType)
    if existing then
        existing.level = existing.level + level
        existing.anim = 0.5
    else
        self.fields[#self.fields + 1] = { type = fieldType, level = level, cdT = 0.6, anim = 0.5 }
    end
    local fc = (Config.FACES[fieldType] and Config.FACES[fieldType].color) or Config.PAL.luck
    self:Burst(Battle.W / 2, 195, 16, fc, 120, 3)
    if def.category == "terrain" then
        self.flash, self.flashColor = 0.38, fc       -- 地形降临：全场染色闪光
    end
    local FIELD_FX = { frost_field = "ice_nova", war_forge = "fire_pillar", spike_trap = "earth_spikes", arrow_tower = "spawn_smoke" }
    if fieldType == "arrow_tower" then
        self:Vfx("spawn_smoke", Battle.W - 22, Battle.BACK_Y - 20, { scale = 0.9 })
    else
        self:Vfx(FIELD_FX[fieldType] or "rune_circle", Battle.W / 2, 200, { scale = 1.35 })
    end
    self:Float(Battle.W / 2, 175, "部署·" .. def.name, fc, 14)
end

-- 全队羁绊增益（Battle:RecalcSynergy 刷新；场上只有一个战场实例）
local TEAM = {}
local SUIT_COUNT = { S = 0, H = 0, C = 0, D = 0 }

local function suitMul(self, u)
    return ((SUIT_COUNT[u.suit or "S"] or 0) >= (Config.SUIT_SYNERGY_NEED or 3)) and 2 or 1
end

local BONUS_KEYS = { "hpPct", "atkPct", "spdPct", "skillPct", "lifesteal", "dmgRed", "thorns", "deathBlastPct",
    "splashPct", "bossDmg", "killHeal", "regenPct", "startShield", "auraSpd" }

local function addBonus(b, src)
    if not src then return end
    for _, k in ipairs(BONUS_KEYS) do
        if src[k] then b[k] = b[k] + src[k] end
    end
    if src.critChance then
        b.critChance = b.critChance + src.critChance
        b.critMul = math.max(b.critMul, src.critMul or 1.8)
    end
    if src.slowOnHit then b.slowOnHit = math.min(b.slowOnHit, src.slowOnHit) end
    if src.deathSummon then b.deathSummon = b.deathSummon + src.deathSummon end
    if src.minionCap then b.minionCap = b.minionCap + src.minionCap end
    if src.taunt then b.taunt = true end
    if src.doubleEvery then
        b.doubleEvery = b.doubleEvery and math.min(b.doubleEvery, src.doubleEvery) or src.doubleEvery
    end
end

--- 汇总一名英雄的全部加成：装备 + 吸收印记 + 3★ 晋升 + 阵营羁绊
local function equipBonuses(u)
    local b = {
        hpPct = 0, atkPct = 0, spdPct = 0, skillPct = 0,
        lifesteal = 0, doubleEvery = nil, dmgRed = 0,
        critChance = 0, critMul = 1, thorns = 0, deathBlastPct = 0,
        splashPct = 0, bossDmg = 0, killHeal = 0, regenPct = 0, startShield = 0, auraSpd = 0,
        slowOnHit = 1, deathSummon = 0, minionCap = 0, taunt = false,
    }
    if not u then return b end
    local list = u.equips
    if list and #list > 0 then
        local featherCount = 0
        for _, eid in ipairs(list) do
            local eq = Config.EQUIPS and Config.EQUIPS[eid]
            if eq then
                b.hpPct = b.hpPct + (eq.hpPct or 0)
                b.atkPct = b.atkPct + (eq.atkPct or 0)
                b.spdPct = b.spdPct + (eq.spdPct or 0)
                b.skillPct = b.skillPct + (eq.skillPct or 0)
                b.lifesteal = b.lifesteal + (eq.lifesteal or 0)
                b.dmgRed = b.dmgRed + (eq.dmgRed or 0)
                b.thorns = b.thorns + (eq.thorns or 0)
                b.deathBlastPct = b.deathBlastPct + (eq.deathBlastPct or 0)
                if eq.critChance then
                    b.critChance = b.critChance + eq.critChance
                    b.critMul = math.max(b.critMul, eq.critMul or 1.8)
                end
                if eq.doubleEvery then
                    featherCount = featherCount + 1
                    local d = featherCount >= 2 and math.max(2, eq.doubleEvery - 1) or eq.doubleEvery
                    b.doubleEvery = b.doubleEvery and math.min(b.doubleEvery, d) or d
                end
            end
        end
    end
    for _, iid in ipairs(u.imprints or {}) do addBonus(b, Config.IMPRINTS[iid]) end
    if u.promo then addBonus(b, Config.PROMO_BY_ID[u.promo]) end
    if u.type ~= "minion" or u.owner then addBonus(b, TEAM) end
    if u.auraSpdBonus and u.auraSpdBonus > 0 then b.spdPct = b.spdPct + u.auraSpdBonus end
    b.dmgRed = math.min(0.60, b.dmgRed)
    b.critChance = math.min(0.85, b.critChance)
    return b
end
Battle.UnitBonuses = equipBonuses

local function unitStats(self, u)
    local base = Config.UNITS[u.type]
    local mul = Config.STAR_MUL[u.star or 1] or 1
    local typeMul = self.typeAtk[u.type] or 1
    local forge = self:GetField("war_forge")
    local forgeBonus = forge and (Config.FIELDS.war_forge.atkBonus * fieldLevelScale(forge.level)) or 0
    local buffAtk = (u.buffT and u.buffT > 0) and (u.buffAtk or 0) or 0
    local eb = equipBonuses(u)
    local ownerSkillMul = u.ownerSkillMul or 1
    local atk = (base.atk * mul + (u.absorbAtk or 0)) * typeMul * self.globalAtk * (self.waveAtk + forgeBonus + buffAtk) * (1 + eb.atkPct) * ownerSkillMul
    if u.suit == "S" then atk = atk * (1 + Config.SUIT_ATK * suitMul(self, u)) end
    local hp = (base.hp * mul + (u.absorbHp or 0)) * (1 + eb.hpPct) * ownerSkillMul
    return hp, atk
end

local function unitSpeedMul(self, u)
    local eb = equipBonuses(u)
    local starSpd = (Config.STAR_SPD_MUL and Config.STAR_SPD_MUL[u.star or 1]) or 1
    local buffSpd = (u.buffT and u.buffT > 0) and (u.buffSpd or 0) or 0
    return (self.waveSpd + buffSpd) * starSpd * (1 + eb.spdPct)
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
    u.equips = u.equips or {}
    local hp = unitStats(self, u)
    u.maxHp = hp
    u.hp = hp
    u.shield = (self.waveShield > 0) and math.floor(hp * 0.25 * self.waveShield) or 0
    u.dead = false
    u.deadT = nil
    u.summonT = 0
    u.actCount = 0
    u.buffT, u.buffAtk, u.buffSpd = 0, 0, 0
    u.leapCdT, u.summonCdT, u.buffCdT = 0.6, 0.8, 0.9
end

local function absorbEquips(self, keep, removed)
    keep.equips = keep.equips or {}
    if not removed then return end
    -- 合星继承：吸收属性 / 吸收等级 / 印记（最多 3 个）/ 晋升
    keep.absorbHp = (keep.absorbHp or 0) + (removed.absorbHp or 0)
    keep.absorbAtk = (keep.absorbAtk or 0) + (removed.absorbAtk or 0)
    keep.absorbLv = (keep.absorbLv or 0) + (removed.absorbLv or 0)
    keep.imprints = keep.imprints or {}
    for _, iid in ipairs(removed.imprints or {}) do
        local has = false
        for _, k in ipairs(keep.imprints) do if k == iid then has = true break end end
        if not has and #keep.imprints < (Config.MAX_IMPRINTS or 3) then keep.imprints[#keep.imprints + 1] = iid end
    end
    if removed.promo and not keep.promo then keep.promo = removed.promo end
    if not removed.equips then return end
    local maxSlots = Config.MAX_UNIT_EQUIPS or 2
    for _, eid in ipairs(removed.equips) do
        if #keep.equips < maxSlots then
            keep.equips[#keep.equips + 1] = eid
        elseif self.game and self.game.equipInventory then
            self.game.equipInventory[#self.game.equipInventory + 1] = eid
        end
    end
end

--- 升到 3★ 且尚未晋升：通知 Game 排队弹出「晋升二选一」
local function checkPromotion(self, u)
    if (u.star or 1) >= 3 and not u.promo and not u.promoPending and Config.PROMOTIONS[u.type] then
        u.promoPending = true
        if self.game and self.game.QueuePromotion then self.game.QueuePromotion(u) end
    end
end
Battle.CheckPromotion = checkPromotion

--- 重新统计阵营羁绊与同花色人数（召唤 / 合星 / 吸收 / 读档 / 开战时调用）
function Battle:RecalcSynergy()
    for k in pairs(TEAM) do TEAM[k] = nil end
    for k in pairs(SUIT_COUNT) do SUIT_COUNT[k] = 0 end
    self.factionCount = self.factionCount or {}
    self.factionTier = self.factionTier or {}
    for fk in pairs(Config.FACTIONS) do self.factionCount[fk] = 0; self.factionTier[fk] = 0 end
    for _, u in ipairs(self.units) do
        local fk = Config.UNIT_FACTION[u.type]
        if fk then self.factionCount[fk] = self.factionCount[fk] + 1 end
        if u.suit and SUIT_COUNT[u.suit] then SUIT_COUNT[u.suit] = SUIT_COUNT[u.suit] + 1 end
    end
    for fk, f in pairs(Config.FACTIONS) do
        local n = self.factionCount[fk]
        local best
        for ti, tier in ipairs(f.tiers) do
            if n >= tier.need then best = tier; self.factionTier[fk] = ti end
        end
        if best then
            for key, v in pairs(best) do
                if type(v) == "number" and key ~= "need" then
                    if key == "critMul" then TEAM.critMul = math.max(TEAM.critMul or 0, v)
                    else TEAM[key] = (TEAM[key] or 0) + v end
                end
            end
        end
    end
    self.suitCount = SUIT_COUNT
end

function Battle:SuitSynergyActive(suit)
    return (SUIT_COUNT[suit] or 0) >= (Config.SUIT_SYNERGY_NEED or 3)
end

--- 吸收献祭：donor 献祭给 host，返回 ok, msg, needImprint
function Battle:Absorb(donorIdx, hostIdx)
    local donor, host = self.units[donorIdx], self.units[hostIdx]
    if not donor or not host or donor == host then return false, "请选择另一名英雄作为宿主" end
    local base = Config.UNITS[donor.type]
    local mul = Config.STAR_MUL[donor.star or 1] or 1
    local ratio = Config.ABSORB_RATIO or 0.4
    local gainHp = (base.hp * mul + (donor.absorbHp or 0)) * ratio
    local gainAtk = (base.atk * mul + (donor.absorbAtk or 0)) * ratio
    local oldMax = math.max(1, host.maxHp or 1)
    local hpRatio = math.max(0, math.min(1, (host.hp or oldMax) / oldMax))
    host.absorbHp = (host.absorbHp or 0) + gainHp
    host.absorbAtk = (host.absorbAtk or 0) + gainAtk
    host.absorbLv = (host.absorbLv or 0) + 1
    -- 献祭者装备转交宿主（满了进行囊），印记不转移
    local maxSlots = Config.MAX_UNIT_EQUIPS or 2
    host.equips = host.equips or {}
    for _, eid in ipairs(donor.equips or {}) do
        if #host.equips < maxSlots then host.equips[#host.equips + 1] = eid
        elseif self.game and self.game.equipInventory then self.game.equipInventory[#self.game.equipInventory + 1] = eid end
    end
    table.remove(self.units, donorIdx)
    for i = #self.minions, 1, -1 do
        if self.minions[i].owner == donor then table.remove(self.minions, i) end
    end
    local newMax = unitStats(self, host)
    host.maxHp = newMax
    host.hp = math.max(1, math.floor(newMax * hpRatio + 0.5))
    self:RecalcSynergy()
    -- 演出：献祭者化作能量流向宿主
    local dc = Config.FACES[donor.type] and Config.FACES[donor.type].color or Config.PAL.luck
    self:Particle("dash_trail", donor.x, donor.y - Battle.CARD_H * 0.5, 0, 0, 0.4, 12, dc, host.x, host.y - Battle.CARD_H * 0.5)
    self:Vfx("death_puff", donor.x, donor.y - Battle.CARD_H * 0.5, { scale = 0.8, silent = true })
    self:Vfx("level_up", host.x, host.y - Battle.CARD_H * 0.6, { scale = 1.0, delay = 0.15 })
    self:Burst(host.x, host.y - Battle.CARD_H * 0.5, 16, dc, 110, 3)
    self:Float(host.x, host.y - Battle.CARD_H - 8, "吸收 Lv" .. host.absorbLv, Config.PAL.luck, 14)
    if self.game and self.game.Emit then self.game.Emit("merge") end
    local needImprint = Config.IMPRINT_LEVELS[host.absorbLv] == true and #(host.imprints or {}) < (Config.MAX_IMPRINTS or 3)
    return true, "吸收成功", needImprint
end

function Battle:GetUnitStats(u)
    return unitStats(self, u)
end

function Battle:GetUnitSpeedMul(u)
    return unitSpeedMul(self, u)
end

function Battle:AttachEquip(unitIdx, equipId)
    local u = self.units[unitIdx]
    local eq = Config.EQUIPS and Config.EQUIPS[equipId]
    if not u or not eq then return false, "无效目标" end
    u.equips = u.equips or {}
    local maxSlots = Config.MAX_UNIT_EQUIPS or 2
    if #u.equips >= maxSlots then
        return false, "该英雄装备槽已满（最多 " .. maxSlots .. " 件）"
    end
    local oldMax = math.max(1, u.maxHp or 1)
    local ratio = math.max(0, math.min(1, (u.hp or oldMax) / oldMax))
    u.equips[#u.equips + 1] = equipId
    local newMax = unitStats(self, u)
    u.maxHp = newMax
    if not u.dead then
        u.hp = math.min(newMax, math.max(1, math.floor(newMax * ratio + 0.5)))
        if self.waveShield > 0 then
            u.shield = math.max(u.shield or 0, math.floor(newMax * 0.25 * self.waveShield))
        end
    end
    self:Burst(u.x, u.y - Battle.CARD_H * 0.5, 12, eq.col or Config.PAL.luck, 100, 2.5)
    local EQUIP_FX = { blood_blade = "blood_burst", swift_feather = "buff_speed", titan_armor = "buff_defense",
        crit_dagger = "crit_burst", arcane_tome = "rune_circle", thorns_crown = "buff_attack" }
    self:Vfx(EQUIP_FX[equipId] or "buff_attack", u.x, u.y - Battle.CARD_H * 0.5, { scale = 0.9 })
    self:Float(u.x, u.y - Battle.CARD_H - 6, "+" .. eq.name, eq.col or Config.PAL.luck, 13)
    return true
end

function Battle:ApplyWaveShield()
    if self.waveShield <= 0 then return end
    for _, u in ipairs(self.units) do
        if not u.dead then
            local targetShield = math.floor(u.maxHp * 0.25 * self.waveShield)
            u.shield = math.max(u.shield or 0, targetShield)
        end
    end
    for _, m in ipairs(self.minions or {}) do
        if not m.dead then
            local targetShield = math.floor(m.maxHp * 0.25 * self.waveShield)
            m.shield = math.max(m.shield or 0, targetShield)
        end
    end
end

function Battle:StarUpFx(u)
    self:Burst(u.x, u.y - 20, 18, Config.PAL.luck, 120, 3)
    self:Particle("ring", u.x, u.y - 10, 0, 0, 0.5, 40, Config.PAL.luck)
    self:Vfx("level_up", u.x, u.y - Battle.CARD_H * 0.62, { scale = (u.star or 1) >= 3 and 1.25 or 1.0 })
    self:Float(u.x, u.y - 56, "升星", Config.PAL.luck, 15)
    if self.game and self.game.Emit then self.game.Emit("merge") end
end

local function findMergeTriple(self)
    local need = Config.MERGE_COUNT or 3
    for _, cand in ipairs(self.units) do
        local st = cand.star or 1
        if st < 3 and self:CountUnits(cand.type, st) >= need then
            local all = {}
            for i, u in ipairs(self.units) do
                if u.type == cand.type and (u.star or 1) == st then
                    all[#all + 1] = i
                end
            end
            local keepIdx = all[1]
            for _, i in ipairs(all) do
                local u, ku = self.units[i], self.units[keepIdx]
                local uReal, kReal = (u.slot or 0) > 0, (ku.slot or 0) > 0
                if (uReal and not kReal)
                    or (uReal == kReal and (u.absorbLv or 0) > (ku.absorbLv or 0)) then
                    keepIdx = i
                end
            end
            local donorIdxs = {}
            for _, i in ipairs(all) do
                if i ~= keepIdx and #donorIdxs < need - 1 then
                    donorIdxs[#donorIdxs + 1] = i
                end
            end
            return keepIdx, donorIdxs
        end
    end
end

local function settleOverflowSlots(self)
    for _, u in ipairs(self.units) do
        if not u.slot or u.slot == 0 then
            local s = freeSlot(self, u.row)
            if s then
                u.slot = s
                u.homeX = Battle.SLOT_X[s]
                u.homeY = u.row == "front" and Battle.FRONT_Y or Battle.BACK_Y
                u.x, u.y = u.homeX, u.homeY
            end
        end
    end
end

local function finishMergeAnim(self)
    local anim = self.mergeAnim
    if not anim then return end
    self.mergeAnim = nil
    local keep = anim.keep
    for _, d in ipairs(anim.donors) do
        d.merging = nil
        self:Burst(keep.x, keep.y - 16, 10, Config.FACES[keep.type].color, 90, 2.5)
        absorbEquips(self, keep, d)
    end
    keep.star = anim.nextStar
    refreshUnit(self, keep)
    keep.summonT = 0.16
    self:StarUpFx(keep)
    checkPromotion(self, keep)
    settleOverflowSlots(self)
    self:RecalcSynergy()
    if findMergeTriple(self) then
        self.mergePending = true
        self.mergeDelay = 0.28
    else
        self.mergePending = false
        self.mergeDelay = 0
    end
end

local function startNextMergeAnim(self)
    local keepIdx, donorIdxs = findMergeTriple(self)
    if not keepIdx or not donorIdxs or #donorIdxs == 0 then
        self.mergePending = false
        self.mergeDelay = 0
        return false
    end
    local keep = self.units[keepIdx]
    table.sort(donorIdxs, function(a, b) return a > b end)
    local donors = {}
    for _, idx in ipairs(donorIdxs) do
        local d = table.remove(self.units, idx)
        d.merging = true
        self:Burst(d.x, d.y - 16, 10, Config.FACES[d.type].color, 90, 2.5)
        self:Vfx("teleport_flash", d.x, d.y - Battle.CARD_H * 0.5, { scale = 0.85, silent = true })
        donors[#donors + 1] = d
    end
    self:Particle("ring", keep.x, keep.y - Battle.CARD_H * 0.45, 0, 0, 0.45, 36, Config.PAL.luck)
    self.mergeAnim = { keep = keep, donors = donors, t = 0, dur = 0.48, nextStar = (keep.star or 1) + 1 }
    self.mergePending = false
    return true
end

function Battle:HasPendingMerge()
    return self.mergeAnim ~= nil or self.mergePending == true
end

function Battle:FlushMerges()
    if self.mergeAnim then finishMergeAnim(self) end
    while true do
        local keepIdx, donorIdxs = findMergeTriple(self)
        if not keepIdx or not donorIdxs or #donorIdxs == 0 then break end
        local keep = self.units[keepIdx]
        table.sort(donorIdxs, function(a, b) return a > b end)
        for _, idx in ipairs(donorIdxs) do
            local d = table.remove(self.units, idx)
            self:Burst(d.x, d.y - 16, 10, Config.FACES[d.type].color, 90, 2.5)
            absorbEquips(self, keep, d)
        end
        keep.star = (keep.star or 1) + 1
        refreshUnit(self, keep)
        self:StarUpFx(keep)
        checkPromotion(self, keep)
    end
    settleOverflowSlots(self)
    self.mergeDelay = 0
    self.mergePending = false
    self:RecalcSynergy()
end

function Battle:Summon(type, star, suit, divine, opts)
    star = math.min(star, 3)
    suit = suit or "S"
    local deferMerge = opts and opts.deferMerge == true
    if not deferMerge and star < 3 and self:CountUnits(type, star) >= Config.MERGE_COUNT - 1 then
        local keep, removeIdx
        for i, u in ipairs(self.units) do
            if u.type == type and u.star == star then
                if not keep then keep = u else removeIdx = i break end
            end
        end
        local removed = table.remove(self.units, removeIdx)
        self:Burst(removed.x, removed.y - 16, 10, Config.FACES[type].color, 90, 2.5)
        -- 新召唤的这张卡先在场上闪现，再与同名卡合星
        self:Vfx("summon_card", removed.x, removed.y - Battle.CARD_H * 0.42, { scale = 0.9, silent = true })
        self:Vfx("teleport_flash", removed.x, removed.y - Battle.CARD_H * 0.5, { scale = 0.8, delay = 0.1 })
        absorbEquips(self, keep, removed)
        keep.star = star + 1
        refreshUnit(self, keep)
        self:StarUpFx(keep)
        if keep.star < 3 and self:CountUnits(type, keep.star) >= Config.MERGE_COUNT then
            self:MergeChain(type, keep.star)
        end
        checkPromotion(self, keep)
        self:RecalcSynergy()
        return "merge"
    end

    local row = Config.UNITS[type].row
    local slot = freeSlot(self, row)
    local overflowTwin
    if not slot and deferMerge and star < 3 and self:CountUnits(type, star) >= (Config.MERGE_COUNT or 3) - 1 then
        for _, u in ipairs(self.units) do
            if u.type == type and (u.star or 1) == star then overflowTwin = u break end
        end
    end
    if slot or overflowTwin then
        local hx, hy
        if slot then
            hx = Battle.SLOT_X[slot]
            hy = row == "front" and Battle.FRONT_Y or Battle.BACK_Y
        else
            local oxDir = (overflowTwin.x > Battle.W - 64) and -22 or 22
            hx = math.max(36, math.min(Battle.W - 36, overflowTwin.x + oxDir))
            hy = overflowTwin.y + 8
            slot = 0
        end
        local u = {
            type = type, star = star, suit = suit, row = row, slot = slot, divine = divine == true,
            equips = {}, actCount = 0,
            homeX = hx, homeY = hy, x = hx, y = hy,
            cdT = 0.3, atkAnim = 0, flash = 0, dead = false, hp = 1, maxHp = 1, shield = 0,
        }
        refreshUnit(self, u)
        self.units[#self.units + 1] = u
        self:Particle("pillar", u.x, u.y, 0, 0, 0.7, 30, Config.FACES[type].color)
        self:Burst(u.x, u.y - 14, 12, Config.FACES[type].color, 100, 2.5)
        self:Vfx("summon_card", u.x, u.y - Battle.CARD_H * 0.42, { scale = 1.0 + (star - 1) * 0.2 })
        self:Vfx("spawn_smoke", u.x, u.y - Battle.CARD_H * 0.5, { scale = 0.7, delay = 0.12, silent = true })
        if self.game and self.game.Emit then self.game.Emit("summon") end
        if star >= 2 then self:StarUpFx(u) end
        if deferMerge then
            if findMergeTriple(self) then
                self.mergePending = true
                self.mergeDelay = 0.45
            end
        elseif star < 3 and self:CountUnits(type, star) >= Config.MERGE_COUNT then
            self:MergeChain(type, star)
        end
        checkPromotion(self, u)
        self:RecalcSynergy()
        return "summon"
    end

    self.game.AddGold(5, Battle.W / 2, Battle.FRONT_Y - 40)
    self:Vfx("gold_burst", Battle.W / 2, Battle.FRONT_Y - 40, { scale = 0.9 })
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
            absorbEquips(self, keep, r)
        end
        keep.star = star + 1
        refreshUnit(self, keep)
        self:StarUpFx(keep)
        checkPromotion(self, keep)
        star = keep.star
    end
    self:RecalcSynergy()
end

function Battle:HealWall(n)
    self.wallHp = math.min(self.wallMax, self.wallHp + n)
    self:Float(Battle.W / 2, Battle.WALL_Y - 16, "+" .. n, Config.PAL.good, 18)
    self.game.MarkDirty()
end

function Battle:ReviveAll()
    self.minions = {}
    self.fields = {}
    for _, u in ipairs(self.units) do
        u.x = u.homeX or Battle.SLOT_X[u.slot] or Battle.W / 2
        u.y = u.homeY or (u.row == "front" and Battle.FRONT_Y or Battle.BACK_Y)
        u.buffT, u.buffAtk, u.buffSpd = 0, 0, 0
        u.leapCdT, u.summonCdT, u.buffCdT = 0.4, 0.6, 0.7
        local hp = unitStats(self, u)
        u.maxHp, u.hp, u.dead, u.shield, u.deadT = hp, hp, false, 0, nil
    end
end

---------------------------------------------------------------------------
-- 波次与敌人
---------------------------------------------------------------------------
function Battle:StartWave(n)
    self:FlushMerges()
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
    self:RecalcSynergy()
    self:ApplyWaveShield()
    -- 印记 / 晋升 / 羁绊带来的开战护盾
    for _, u in ipairs(self.units) do
        local eb = equipBonuses(u)
        if eb.startShield > 0 and not u.dead then
            u.shield = math.max(u.shield or 0, math.floor(u.maxHp * eb.startShield))
        end
    end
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
        range = def.range or 0, ranged = def.ranged == true,
        radius = def.radius, flying = def.flying, isBoss = def.boss,
        flash = 0, dead = false, laneOff = (math.random() - 0.5) * 26, phase = math.random() * 6.28,
        atkAnim = 0, poisonT = 0, poisonDps = 0, slowT = 0, slowMul = 1, burnT = 0, burnDps = 0,
    }
    if e.isBoss then
        e.x = Battle.W / 2; self.boss = e
        self:Vfx("boss_aura", e.x, 40, { scale = 1.1, follow = e, offY = 0 })
    elseif (self.doomBuff or 0) > 0 then
        self:Vfx("curse_mark", e.x, 24, { scale = 0.55, follow = e, silent = math.random() < 0.7 })
    end
    self.enemies[#self.enemies + 1] = e
end

function Battle:TriggerThunder()
    local hits = 0
    for _, e in ipairs(self.enemies) do
        if not e.dead and hits < 3 then
            hits = hits + 1
            local dmg = math.max(26, e.maxHp * 0.22)
            self:Particle("lightning", e.x, e.y, 0, 0, 0.35, 22, Config.PAL.luck)
            self:Vfx("lightning_strike", e.x, e.y - 36, { scale = 1.0, delay = (hits - 1) * 0.08, silent = hits > 1 })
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
    local isCrit = false
    local sb = (src and src.type) and equipBonuses(src) or nil
    if sb and not quiet then
        if sb.critChance > 0 and math.random() < sb.critChance then
            dmg = dmg * (sb.critMul or 2.0)
            isCrit = true
        end
        if e.isBoss and sb.bossDmg > 0 then dmg = dmg * (1 + sb.bossDmg) end
    end
    e.hp = e.hp - dmg
    if isCrit then
        self:Vfx("crit_burst", e.x, e.y, { scale = 0.8, rot = randRot(1.2) })
    end
    -- 印记 / 晋升：命中减速 + 溅射（溅射伤害走 quiet，不再二次触发）
    if sb and not quiet then
        if sb.slowOnHit < 1 then
            e.slowT = math.max(e.slowT or 0, 1.0)
            e.slowMul = math.min(e.slowMul or 1, sb.slowOnHit)
        end
        if sb.splashPct > 0 then
            for _, o in ipairs(self.enemies) do
                if o ~= e and not o.dead then
                    local ox, oy = o.x - e.x, o.y - e.y
                    if ox * ox + oy * oy <= 46 * 46 then self:DamageEnemy(o, dmg * sb.splashPct, src, true) end
                end
            end
        end
    end
    local eb = sb
    if src and src.type and not quiet and not src.dead then
        local eb = equipBonuses(src)
        if eb.lifesteal > 0 and src.hp < src.maxHp then
            local heal = math.min(src.maxHp - src.hp, dmg * eb.lifesteal)
            if heal > 0 then
                src.hp = src.hp + heal
                if heal >= 2 then
                    self:Float(src.x, src.y - Battle.CARD_H * 0.72, "+" .. math.floor(heal + 0.5), Config.PAL.good, 11)
                    if math.random() < 0.35 then
                        self:Vfx("blood_burst", src.x, src.y - Battle.CARD_H * 0.5, { scale = 0.6, silent = math.random() < 0.6 })
                    end
                end
            end
        end
    end
    if not quiet then
        e.flash = 0.12
        local lbl = isCrit and ("暴击!" .. tostring(math.floor(dmg + 0.5))) or tostring(math.floor(dmg + 0.5))
        self:Float(e.x + (math.random() - 0.5) * 10, e.y - e.radius - 6, lbl, isCrit and Config.PAL.luck or Config.PAL.text, isCrit and 15 or 13)
        if self.game and self.game.Emit then self.game.Emit("hit") end
    end
    if src and src.suit == "C" then
        e.poisonDps = math.max(e.poisonDps, dmg * Config.SUIT_POISON * suitMul(self, src) / 2)
        e.poisonT = 2
    end
    local forge = src and self:GetField("war_forge")
    if forge then
        e.burnDps = math.max(e.burnDps or 0, Config.FIELDS.war_forge.burnDps * fieldLevelScale(forge.level))
        e.burnT = 2.5
    end
    if e.hp <= 0 then
        e.dead = true
        self.killed = self.killed + 1
        self:Burst(e.x, e.y, e.isBoss and 40 or 12, Config.PAL.doom, e.isBoss and 200 or 110, e.isBoss and 4 or 2.5)
        local g = Config.ENEMIES[e.kind].gold
        if src and src.suit == "D" then g = g + Config.SUIT_GOLD * suitMul(self, src) end
        self.game.AddGold(g, e.x, e.y)
        if eb and eb.killHeal > 0 and src and not src.dead and src.maxHp then
            local heal = math.min(src.maxHp - src.hp, src.maxHp * eb.killHeal)
            if heal > 0 then
                src.hp = src.hp + heal
                self:Float(src.x, src.y - Battle.CARD_H * 0.72, "+" .. math.floor(heal + 0.5), Config.PAL.good, 11)
            end
        end
        if e.isBoss then
            self:Vfx("fire_explosion", e.x, e.y, { scale = 1.6 })
            self:Vfx("shockwave_ring", e.x, e.y, { scale = 1.8, delay = 0.08, silent = true })
            self:Vfx("gold_burst", e.x, e.y - 10, { scale = 1.4, delay = 0.18 })
            self.shake = 0.5
            self.flash, self.flashColor = 0.4, Config.PAL.luck
            if self.game and self.game.Emit then self.game.Emit("boss_die") end
        else
            self:Vfx("death_puff", e.x, e.y, { scale = e.radius / 16, silent = math.random() < 0.55 })
        end
    end
end

local function damageUnit(self, u, dmg, attacker)
    local def = Config.UNITS[u.type]
    local eb = equipBonuses(u)
    local thornsTotal = (def and def.thorns or 0) + (eb.thorns or 0)
    if attacker and not attacker.dead and thornsTotal > 0 then
        self:DamageEnemy(attacker, dmg * thornsTotal, u, true)
    end
    if eb.dmgRed > 0 then
        dmg = dmg * (1 - eb.dmgRed)
    end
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
        u.deadT = 0                                          -- 从这一刻开始翻面
        local cy = u.y - Battle.CARD_H * 0.5
        self:Burst(u.x, cy, 10, Config.PAL.textDim, 80, 2.5)
        self:Vfx("death_puff", u.x, cy, { scale = 0.8, silent = true })
        if (eb.deathSummon or 0) > 0 and u.type ~= "minion" and self.spawnMinionFor then
            for _ = 1, eb.deathSummon do self:spawnMinionFor(u) end
            self:Float(u.x, cy - 30, "亡语!", Config.FACES.necro.color, 13)
        end
        if eb.deathBlastPct > 0 and (u.maxHp or 0) > 0 then
            local blastDmg = u.maxHp * eb.deathBlastPct
            self:Particle("ring", u.x, cy, 0, 0, 0.4, 130, Config.PAL.doom)
            self:Vfx("shockwave_ring", u.x, cy, { scale = 2.2 })
            self:Vfx("blood_burst", u.x, cy, { scale = 1.4, delay = 0.05 })
            self:Float(u.x, cy - 18, "荆棘爆裂!", Config.PAL.doom, 14)
            for _, e in ipairs(self.enemies) do
                if not e.dead then
                    local ex, ey = e.x - u.x, e.y - cy
                    if ex * ex + ey * ey <= 150 * 150 then
                        self:DamageEnemy(e, blastDmg, nil)
                    end
                end
            end
        end
    end
end

local function forEachLivingAlly(self, fn)
    for _, m in ipairs(self.minions or {}) do
        if not m.dead then fn(m) end
    end
    for _, u in ipairs(self.units) do
        if not u.dead then fn(u) end
    end
end

local function pickBlocker(self, e)
    local best, bestD = nil, 1e9
    -- 先看前排与召唤物，再看后排
    for _, m in ipairs(self.minions or {}) do
        if not m.dead then
            local d = math.abs(m.x - e.x) + math.max(0, m.y - e.y) * 0.35 - 20
            if d < bestD then best, bestD = m, d end
        end
    end
    for pass = 1, 2 do
        local row = pass == 1 and "front" or "back"
        for _, u in ipairs(self.units) do
            if not u.dead and u.row == row then
                local d = math.abs(u.x - e.x) + math.max(0, u.y - e.y) * 0.35
                if Config.UNITS[u.type].taunt or (u.promo and Config.PROMO_BY_ID[u.promo] and Config.PROMO_BY_ID[u.promo].taunt) then d = d - 90 end
                if d < bestD then best, bestD = u, d end
            end
        end
        if best then return best end
    end
end

local function pickRangedAllyTarget(self, e)
    local best, bestD = nil, 1e9
    forEachLivingAlly(self, function(u)
        local uy = u.y - Battle.CARD_H * 0.5
        local dx, dy = u.x - e.x, uy - e.y
        local d = math.sqrt(dx * dx + dy * dy)
        if d <= e.range then
            local isTaunt = Config.UNITS[u.type].taunt or (u.promo and Config.PROMO_BY_ID[u.promo] and Config.PROMO_BY_ID[u.promo].taunt)
            local score = d - (isTaunt and 80 or 0)
            if score < bestD then best, bestD = u, score end
        end
    end)
    return best
end

local function nearestEnemy(self, u, range, preferLow, minY)
    local best, bestV = nil, nil
    minY = minY or Battle.VISIBLE_Y
    for _, e in ipairs(self.enemies) do
        if not e.dead and e.y >= minY then
            local dx, dy = e.x - u.x, e.y - (u.y - Battle.CARD_H * 0.62)
            local d = math.sqrt(dx * dx + dy * dy) - e.radius
            if d <= range then
                local v = preferLow and -e.y or d
                if not bestV or v < bestV then best, bestV = e, v end
            end
        end
    end
    return best
end

local function pickAssassinTarget(self, u, range)
    local best, bestScore = nil, -1e9
    for _, e in ipairs(self.enemies) do
        if not e.dead and e.y >= Battle.AGGRO_Y then
            local dx, dy = e.x - u.x, e.y - (u.y - Battle.CARD_H * 0.62)
            local d = math.sqrt(dx * dx + dy * dy) - e.radius
            if d <= range then
                local sc = (e.ranged and 220 or 0) + (e.flying and 120 or 0) + e.y * 0.4 - d * 0.5
                if sc > bestScore then best, bestScore = e, sc end
            end
        end
    end
    return best
end

local function moveTowards(obj, tx, ty, spd, dt)
    local dx, dy = tx - obj.x, ty - obj.y
    local d = math.sqrt(dx * dx + dy * dy)
    if d <= 1 then return d end
    local step = math.min(d, spd * dt)
    obj.x = obj.x + dx / d * step
    obj.y = obj.y + dy / d * step
    return d
end

local function countOwnerMinions(self, owner)
    local n = 0
    for _, m in ipairs(self.minions or {}) do
        if not m.dead and m.owner == owner then n = n + 1 end
    end
    return n
end

local function spawnMinion(self, owner)
    if #(self.minions or {}) >= 16 then return end
    local star = owner.star or 1
    local eb = equipBonuses(owner)
    local offX = ((countOwnerMinions(self, owner) % 2 == 0) and -1 or 1) * 18
    local mx = math.max(24, math.min(Battle.W - 24, owner.x + offX))
    local my = Battle.FRONT_Y - 10
    local m = {
        type = "minion", star = star, suit = owner.suit or "S", row = "front", slot = owner.slot,
        owner = owner, ownerSkillMul = 1 + (eb.skillPct or 0),
        homeX = mx, homeY = my, x = mx, y = my,
        cdT = 0.35, atkAnim = 0, flash = 0, dead = false, hp = 1, maxHp = 1, shield = 0,
        buffT = 0, buffAtk = 0, buffSpd = 0,
    }
    local hp = unitStats(self, m)
    m.maxHp, m.hp = hp, hp
    if self.waveShield > 0 then m.shield = math.floor(hp * 0.25 * self.waveShield) end
    m.summonT = 0
    self.minions[#self.minions + 1] = m
    self:Particle("pillar", m.x, m.y, 0, 0, 0.5, 22, Config.FACES.necro.color)
    self:Burst(m.x, m.y - 12, 8, Config.FACES.necro.color, 80, 2.2)
    self:Vfx("summon_portal", m.x, m.y - 14, { scale = 0.75, ground = true })
end

--- 亡语印记：任意英雄阵亡时以其为主人召唤古墓骸卫
function Battle:spawnMinionFor(owner)
    spawnMinion(self, owner)
end

-- 未配置职业预设时，按弹道类型兜底的精灵与命中特效
local KIND_FX = {
    arrow      = { proj = "arrow",      hit = "arrow_hit" },
    tower_bolt = { proj = "arrow",      hit = "arrow_hit", hitScale = 0.8 },
    orb        = { proj = "arcane_orb", hit = "arcane_hit" },
    cannon     = { proj = "cannonball", hit = "fire_explosion", hitScale = 0.75 },
    holy_bolt  = { proj = "holy_orb",   hit = "holy_hit" },
    music_note = { proj = "music_note", hit = "music_hit" },
    dark_bolt  = { proj = "dark_bolt",  hit = "dark_hit" },
    enemy_bolt = { proj = "fireball",   hit = "fire_explosion", hitScale = 0.4 },
}

function Battle:FireProjectile(kind, src, target, dmg, opts)
    opts = opts or {}
    for _, p in ipairs(self.projectiles) do
        if not p.active then
            p.active, p.kind = true, kind
            p.fromEnemy = opts.fromEnemy == true
            if p.fromEnemy then
                p.x, p.y = src.x, src.y
                p.tx, p.ty = target.x, target.y - Battle.CARD_H * 0.5
            else
                p.x, p.y = opts.sx or src.x, opts.sy or (src.y - Battle.CARD_H * 0.75)
                p.tx, p.ty = target.x, target.y
            end
            p.target = target
            p.src = src
            p.speed = (kind == "arrow" or kind == "tower_bolt") and 520 or (kind == "cannon" and 280 or 320)
            p.dmg = dmg
            p.splash = opts.splash or 0
            p.slowT = opts.slowT or 0
            p.slowMul = opts.slowMul or 1
            p.knockback = opts.knockback or 0
            -- 弹道精灵 / 命中特效：显式参数 > 职业预设 > 弹道类型兜底
            local preset = (src and (src.type or src.kind)) and self:FxPreset(src) or nil
            local fb = KIND_FX[kind] or KIND_FX.orb
            if kind == "tower_bolt" then preset = nil end
            p.sprite = opts.sprite or (preset and preset.proj) or fb.proj
            p.hitFx = opts.hitFx or (preset and preset.hit) or fb.hit
            p.hitScale = opts.hitScale or (preset and preset.hitScale) or fb.hitScale or 1
            p.projScale = (preset and preset.projScale) or 1
            if preset and preset.shoot and not opts.silent and self.game and self.game.Emit then
                self.game.Emit("vfx", preset.shoot, 0.4)
            end
            return p
        end
    end
end

local function isMeleeKind(kind)
    return kind == "melee_cleave" or kind == "tank_bash" or kind == "assassin_leap"
end

local function updateAllyUnit(self, u, dt)
    if u.flash > 0 then u.flash = u.flash - dt end
    if u.atkAnim > 0 then u.atkAnim = u.atkAnim - dt end
    if u.buffT and u.buffT > 0 then u.buffT = math.max(0, u.buffT - dt) end
    u.summonT = (u.summonT or 0) + dt
    if u.dead then
        u.deadT = (u.deadT or 0) + dt
        return
    end

    local def = Config.UNITS[u.type]
    local eb = equipBonuses(u)
    local spd = unitSpeedMul(self, u)
    if u.suit == "H" and u.hp < u.maxHp then
        u.hp = math.min(u.maxHp, u.hp + u.maxHp * Config.SUIT_REGEN * suitMul(self, u) * dt)
    end
    if eb.regenPct > 0 and u.hp < u.maxHp then
        u.hp = math.min(u.maxHp, u.hp + u.maxHp * eb.regenPct * dt)
    end

    -- 主动迎敌（近战 / 坦克 / 刺客卡牌往前方交锋位置移动）
    if isMeleeKind(def.kind) then
        if u.leapCdT and u.leapCdT > 0 then u.leapCdT = u.leapCdT - dt * spd end
        if def.kind == "assassin_leap" and (u.leapCdT or 0) <= 0 then
            local leapTarget = pickAssassinTarget(self, u, def.leapRange or 240)
            if leapTarget then
                local sx, sy = u.x, u.y
                u.x = math.max(24, math.min(Battle.W - 24, leapTarget.x))
                u.y = math.max(Battle.MELEE_MIN_Y - 42, math.min(Battle.BACK_Y, leapTarget.y + Battle.CARD_H * 0.52 + leapTarget.radius * 0.5))
                u.leapCdT = def.leapCd or 2.8
                u.cdT = def.cd
                u.atkAnim = 0.22
                local _, atk = unitStats(self, u)
                local crit = atk * (def.critMul or 1.7) * (1 + (eb.skillPct or 0) * 0.5)
                self:Particle("dash_trail", sx, sy, 0, 0, 0.28, 12, Config.FACES.assassin.color, u.x, u.y)
                local pre = self:FxPreset(u)
                self:Vfx((pre and pre.cast) or "teleport_flash", sx, sy - Battle.CARD_H * 0.5, { scale = 0.8 })
                self:Vfx((pre and pre.hit) or "stab_shadow", leapTarget.x, leapTarget.y, { scale = 1.15, rot = randRot(0.6), flip = u.x > leapTarget.x, silent = true })
                self:Vfx((pre and pre.skill) or "crit_burst", leapTarget.x, leapTarget.y, { scale = 0.9, delay = 0.06 })
                self:DamageEnemy(leapTarget, crit, u)
                self:Float(leapTarget.x, leapTarget.y - 16, "暴击!", Config.FACES.assassin.color, 13)
                return
            end
        end

        local chaseTarget = nearestEnemy(self, u, def.aggroRange or 165, false, Battle.AGGRO_Y)
        if chaseTarget then
            local dyCheck = math.abs(chaseTarget.y - (u.y - Battle.CARD_H * 0.62)) - chaseTarget.radius
            local dxCheck = math.abs(chaseTarget.x - u.x)
            if dxCheck > 20 or dyCheck > def.range then
                local tx = math.max(24, math.min(Battle.W - 24, chaseTarget.x))
                -- 推进上限：近战卡牌最多走到 MELEE_MIN_Y，交锋留在屏幕中部，敌人必须自己走下来
                local ty = math.max(Battle.MELEE_MIN_Y, math.min(Battle.BACK_Y, chaseTarget.y + Battle.CARD_H * 0.68 + chaseTarget.radius * 0.5))
                moveTowards(u, tx, ty, (def.moveSpd or 64) * spd, dt)
            end
        elseif u.homeX and u.homeY then
            moveTowards(u, u.homeX, u.homeY, (def.moveSpd or 64) * 0.75, dt)
        end
    end

    -- 唤灵召唤（2★/3★ 提升上限，奥术法典强化召唤体属性）
    if def.kind == "summon" and self.active then
        u.summonCdT = (u.summonCdT or 0) - dt * spd
        if u.summonCdT <= 0 then
            local maxMinions = (def.maxMinions or 2) + math.max(0, (u.star or 1) - 1) + (eb.minionCap or 0)
            if countOwnerMinions(self, u) < maxMinions and #(self.minions or {}) < 14 then
                spawnMinion(self, u)
                u.atkAnim = 0.2
            end
            u.summonCdT = def.summonCd or 3.2
        end
    end

    -- 战旗号角鼓舞（星级 + 法强增幅）
    if def.kind == "buff" and self.active then
        u.buffCdT = (u.buffCdT or 0) - dt * spd
        if u.buffCdT <= 0 then
            u.buffCdT = def.buffCd or 2.6
            u.atkAnim = 0.2
            local starScale = (1 + ((u.star or 1) - 1) * 0.45) * (1 + (eb.skillPct or 0))
            local bAtk = (def.buffAtk or 0.28) * starScale
            local bSpd = (def.buffSpd or 0.25) * starScale
            local bR = def.buffR or 140
            self:Particle("buff_ring", u.x, u.y - Battle.CARD_H * 0.5, 0, 0, 0.45, bR * 0.65, Config.FACES.bard.color)
            local pre = self:FxPreset(u)
            self:Vfx((pre and pre.skill) or "buff_attack", u.x, u.y - Battle.CARD_H * 0.5, { scale = 1.0 + ((u.star or 1) - 1) * 0.15 })
            self:Float(u.x, u.y - Battle.CARD_H - 6, "鼓舞!", Config.PAL.luck, 13)
            forEachLivingAlly(self, function(a)
                local dx, dy = a.x - u.x, a.y - u.y
                if dx * dx + dy * dy <= bR * bR then
                    a.buffT = def.buffDur or 3.2
                    a.buffAtk = math.max(a.buffAtk or 0, bAtk)
                    a.buffSpd = math.max(a.buffSpd or 0, bSpd)
                    if a ~= u then
                        self:Vfx((pre and pre.cast) or "buff_speed", a.x, a.y - Battle.CARD_H * 0.45, { scale = 0.6, follow = a, offY = -Battle.CARD_H * 0.45, silent = true })
                    end
                end
            end)
        end
    end

    u.cdT = u.cdT - dt * spd
    if u.cdT <= 0 then
        local _, atk = unitStats(self, u)
        if def.kind == "heal" then
            local hurt, lowRatio = nil, 0.85
            forEachLivingAlly(self, function(a)
                local r = a.hp / math.max(1, a.maxHp)
                if r < lowRatio then hurt, lowRatio = a, r end
            end)
            if hurt then
                u.cdT = def.cd
                u.atkAnim = 0.2
                local mul = Config.STAR_MUL[u.star or 1] or 1
                local heal = (def.healAmt or 22) * mul * (1 + ((u.buffT and u.buffT > 0) and (u.buffAtk or 0) or 0)) * (1 + (eb.skillPct or 0))
                local missing = hurt.maxHp - hurt.hp
                local actual = math.min(missing, heal)
                hurt.hp = math.min(hurt.maxHp, hurt.hp + actual)
                local over = heal - actual
                local pre = self:FxPreset(u)
                if over > 1 then
                    local cap = math.floor(hurt.maxHp * 0.35)
                    hurt.shield = math.min(cap, math.floor((hurt.shield or 0) + over * 0.8))
                    self:Vfx((pre and pre.shield) or "shield_bubble", hurt.x, hurt.y - Battle.CARD_H * 0.5, { scale = 0.85, follow = hurt, offY = -Battle.CARD_H * 0.5, delay = 0.1 })
                end
                self:Particle("heal_beam", u.x, u.y - Battle.CARD_H * 0.65, 0, 0, 0.32, 4, Config.PAL.good, hurt.x, hurt.y - Battle.CARD_H * 0.5)
                self:Vfx((pre and pre.skill) or "heal_burst", hurt.x, hurt.y - Battle.CARD_H * 0.5, { scale = 0.9, follow = hurt, offY = -Battle.CARD_H * 0.5 })
                self:Float(hurt.x, hurt.y - Battle.CARD_H * 0.6, "+" .. math.floor(heal + 0.5), Config.PAL.good, 13)
                return
            end
        end

        local target = nearestEnemy(self, u, def.range, not isMeleeKind(def.kind))
        if target then
            u.cdT = def.cd
            u.atkAnim = 0.2
            u.actCount = (u.actCount or 0) + 1
            local doDouble = eb.doubleEvery and eb.doubleEvery > 0 and (u.actCount % eb.doubleEvery == 0)
            local strikes = doDouble and 2 or 1
            if doDouble then
                self:Float(u.x, u.y - Battle.CARD_H - 12, "疾风连击!", Config.FACES.bow.color or Config.PAL.luck, 12)
                self:Vfx("wind_blades", u.x, u.y - Battle.CARD_H * 0.5, { scale = 0.65, follow = u, offY = -Battle.CARD_H * 0.5 })
            end
            local pre = self:FxPreset(u)
            local hitId = pre and (((u.star or 1) >= 3 and pre.hit3) or pre.hit) or nil
            local hitScale = 1.05 + ((u.star or 1) - 1) * 0.2
            for sIdx = 1, strikes do
                local dmgScale = sIdx == 1 and 1 or 0.8
                if def.kind == "melee_cleave" then
                    self:Vfx(hitId or "slash_steel", target.x, target.y, { scale = (u.type == "minion" and 0.6 or hitScale), rot = randRot(0.7), flip = math.random() < 0.5, delay = (sIdx - 1) * 0.08 })
                    self:DamageEnemy(target, atk * dmgScale, u)
                    local cleaveR = def.cleaveR or 0
                    local starExtra = ((u.star or 1) >= 3 and 2) or ((u.star or 1) >= 2 and 1 or 0)
                    local maxExtra = (def.maxTargets or 1) - 1 + starExtra
                    if cleaveR > 0 and maxExtra > 0 then
                        local hitExtra = 0
                        for _, e in ipairs(self.enemies) do
                            if not e.dead and e ~= target and hitExtra < maxExtra then
                                local ex, ey = e.x - target.x, e.y - target.y
                                if ex * ex + ey * ey <= (cleaveR + e.radius) ^ 2 then
                                    hitExtra = hitExtra + 1
                                    self:DamageEnemy(e, atk * 0.65 * dmgScale, u)
                                end
                            end
                        end
                    end
                elseif def.kind == "tank_bash" then
                    self:Vfx(hitId or "shield_bash", target.x, target.y, { scale = hitScale * 0.9, delay = (sIdx - 1) * 0.08 })
                    if (u.actCount or 0) % 3 == 0 and pre and pre.skill then
                        self:Vfx(pre.skill, target.x, target.y + 6, { scale = hitScale * 0.8, delay = 0.06 })
                    end
                    self:DamageEnemy(target, atk * dmgScale, u)
                    if not target.dead and not target.isBoss and def.knockback then
                        target.y = math.max(-target.radius, target.y - def.knockback)
                    end
                elseif def.kind == "assassin_leap" then
                    self:Vfx(hitId or "stab_shadow", target.x, target.y, { scale = hitScale * 0.9, rot = randRot(0.9), flip = u.x > target.x, delay = (sIdx - 1) * 0.08 })
                    self:DamageEnemy(target, atk * dmgScale, u)
                else
                    local pKind = (def.kind == "heal" and "holy_bolt")
                        or (def.kind == "buff" and "music_note")
                        or (def.kind == "summon" and "dark_bolt")
                        or def.kind
                    self:FireProjectile(pKind, u, target, atk * dmgScale, {
                        sx = u.x + (sIdx == 2 and 8 or 0),
                        splash = def.splash, slowT = def.slowT, slowMul = def.slowMul, knockback = def.knockback,
                    })
                end
            end
        end
    end
end

function Battle:Update(dt)
    self.time = self.time + dt
    if self.mergeAnim then
        self.mergeAnim.t = self.mergeAnim.t + dt
        if self.mergeAnim.t >= self.mergeAnim.dur then
            finishMergeAnim(self)
        end
    elseif self.mergePending and not self.summonBusy then
        self.mergeDelay = self.mergeDelay - dt
        if self.mergeDelay <= 0 then
            startNextMergeAnim(self)
        end
    end
    -- 光环攻速（战歌印记 / 战争指挥官）：每帧按距离给周围友军挂加成
    for _, u in ipairs(self.units) do u.auraSpdBonus = 0 end
    for _, src in ipairs(self.units) do
        if not src.dead and (src.imprints or src.promo) then
            local aura = 0
            for _, iid in ipairs(src.imprints or {}) do
                local im = Config.IMPRINTS[iid]
                if im and im.auraSpd then aura = aura + im.auraSpd end
            end
            local pr = src.promo and Config.PROMO_BY_ID[src.promo]
            if pr and pr.auraSpd then aura = aura + pr.auraSpd end
            if aura > 0 then
                for _, a in ipairs(self.units) do
                    if a ~= src and not a.dead then
                        local dx, dy = a.x - src.x, a.y - src.y
                        if dx * dx + dy * dy <= 150 * 150 then a.auraSpdBonus = a.auraSpdBonus + aura end
                    end
                end
            end
        end
    end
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

    -- 地形与机关更新
    local frost = self:GetField("frost_field")
    local frostMul = frost and math.max(0.32, 1 - (1 - Config.FIELDS.frost_field.slowMul) * fieldLevelScale(frost.level)) or 1
    local frostDps = frost and (Config.FIELDS.frost_field.dps * fieldLevelScale(frost.level)) or 0
    for _, f in ipairs(self.fields or {}) do
        if f.anim and f.anim > 0 then f.anim = math.max(0, f.anim - dt) end
        if self.active and f.type == "spike_trap" then
            f.cdT = (f.cdT or 0) - dt
            if f.cdT <= 0 then
                local def = Config.FIELDS.spike_trap
                local scale = fieldLevelScale(f.level)
                local triggered = false
                for _, e in ipairs(self.enemies) do
                    if not e.dead and not e.flying and e.y >= 150 and e.y <= 275 then
                        triggered = true
                        self:DamageEnemy(e, def.dmg * scale, nil)
                        if not e.dead and not e.isBoss then
                            e.y = math.max(60, e.y - def.knockback)
                        end
                        self:Particle("spike_snap", e.x, e.y, 0, 0, 0.3, 14, Config.FACES.spike_trap.color)
                        self:Vfx("earth_spikes", e.x, e.y + 4, { scale = 0.5 + 0.1 * math.min(3, f.level or 1), silent = triggered and math.random() < 0.6 })
                    end
                end
                if triggered then
                    f.anim = 0.35
                    f.cdT = def.cd
                else
                    f.cdT = 0.25
                end
            end
        elseif self.active and f.type == "arrow_tower" then
            f.cdT = (f.cdT or 0) - dt
            if f.cdT <= 0 then
                local def = Config.FIELDS.arrow_tower
                local tx, ty = Battle.W - 22, Battle.BACK_Y - 14
                local target = nearestEnemy(self, { x = tx, y = ty + Battle.CARD_H * 0.5 }, def.range, true)
                if target then
                    f.cdT = def.cd
                    f.anim = 0.18
                    self:FireProjectile("tower_bolt", { x = tx, y = ty }, target, def.dmg * fieldLevelScale(f.level), { sx = tx, sy = ty - 14 })
                else
                    f.cdT = 0.2
                end
            end
        end
    end

    -- 敌人
    for _, e in ipairs(self.enemies) do
        if not e.dead then
            if e.flash > 0 then e.flash = e.flash - dt end
            if e.atkAnim > 0 then e.atkAnim = e.atkAnim - dt end
            if e.slowT and e.slowT > 0 then
                e.slowT = e.slowT - dt
                if e.slowT <= 0 then e.slowMul = 1 end
            end
            if e.poisonT > 0 then
                e.poisonT = e.poisonT - dt
                self:DamageEnemy(e, e.poisonDps * dt, nil, true)
            end
            if e.burnT and e.burnT > 0 then
                e.burnT = e.burnT - dt
                self:DamageEnemy(e, (e.burnDps or 0) * dt, nil, true)
            end
            if frost and not e.dead and e.y >= 75 and e.y <= 265 then
                self:DamageEnemy(e, frostDps * dt, nil, true)
            end
            local curSpd = e.spd * ((frost and e.y >= 75 and e.y <= 265) and frostMul or 1) * (e.slowMul or 1)
            local rangedTarget = e.ranged and e.y >= Battle.ENGAGE_Y and pickRangedAllyTarget(self, e) or nil
            local blocker = (not e.flying) and (not e.ranged) and e.y > Battle.FRONT_Y - 125 and pickBlocker(self, e) or nil
            if rangedTarget then
                e.cdT = e.cdT - dt
                if e.cdT <= 0 then
                    e.cdT = e.cd
                    e.atkAnim = 0.18
                    self:FireProjectile("enemy_bolt", e, rangedTarget, e.atk, { fromEnemy = true })
                end
            elseif blocker then
                local tx = blocker.x + e.laneOff
                local ty = blocker.y - Battle.CARD_H - 4 - e.radius * 0.9
                local dx, dy = tx - e.x, ty - e.y
                local d = math.sqrt(dx * dx + dy * dy)
                if d > 8 then
                    local s = curSpd * dt / d
                    e.x, e.y = e.x + dx * s, e.y + dy * s
                else
                    e.cdT = e.cdT - dt
                    if e.cdT <= 0 then
                        e.cdT = e.cd
                        e.atkAnim = 0.18
                        local epre = self:FxPreset(e)
                        local ehit = e.isBoss and ((epre and epre.hit) or "smash_ground") or ((epre and epre.hit) or "claw_beast")
                        self:Vfx(ehit, blocker.x, blocker.y - Battle.CARD_H * 0.55,
                            { scale = e.isBoss and 1.0 or 0.55, rot = randRot(0.8), flip = math.random() < 0.5, silent = not e.isBoss and math.random() < 0.7 })
                        damageUnit(self, blocker, e.atk, e)
                    end
                end
            else
                e.y = e.y + curSpd * dt
                if e.flying then e.x = e.x + math.sin(self.time * 3 + e.phase) * 30 * dt end
                if e.y >= Battle.WALL_Y - e.radius * 0.5 then
                    e.dead = true
                    local dmg = Config.ENEMIES[e.kind].wallDmg
                    self.wallHp = math.max(0, self.wallHp - dmg)
                    self.shake = 0.25
                    self.flash, self.flashColor = 0.18, Config.PAL.bad
                    self:Burst(e.x, Battle.WALL_Y, 10, Config.PAL.bad, 120, 3)
                    self:Vfx("smash_ground", e.x, Battle.WALL_Y - 8, { scale = 0.6 + dmg * 0.06, silent = true })
                    self:Float(e.x, Battle.WALL_Y - 20, "-" .. dmg, Config.PAL.bad, 18)
                    self.killed = self.killed + 1
                    self.game.MarkDirty()
                    if self.game and self.game.Emit then self.game.Emit("wall_hit") end
                end
            end
        end
    end

    -- 我方棋子与召唤物
    for _, u in ipairs(self.units) do updateAllyUnit(self, u, dt) end
    for i = #(self.minions or {}), 1, -1 do
        local m = self.minions[i]
        updateAllyUnit(self, m, dt)
        if m.dead and (m.deadT or 0) > 0.45 then
            table.remove(self.minions, i)
        end
    end

    -- 弹道
    for _, p in ipairs(self.projectiles) do
        if p.active then
            if p.target and not p.target.dead then
                p.tx = p.target.x
                p.ty = p.fromEnemy and (p.target.y - Battle.CARD_H * 0.5) or p.target.y
            end
            local dx, dy = p.tx - p.x, p.ty - p.y
            local d = math.sqrt(dx * dx + dy * dy)
            local step = p.speed * dt
            if d <= step then
                p.active = false
                if p.hitFx then
                    local splashMul = p.splash > 0 and math.max(1, p.splash / 46) or 1
                    local starMul = (p.src and p.src.star) and (1 + (p.src.star - 1) * 0.15) or 1
                    self:Vfx(p.hitFx, p.tx, p.ty, { scale = 1.15 * (p.hitScale or 1) * splashMul * starMul, rot = randRot(0.5), flip = math.random() < 0.5 })
                end
                if p.fromEnemy then
                    if p.target and not p.target.dead then
                        damageUnit(self, p.target, p.dmg, p.src)
                    end
                elseif p.splash > 0 then
                    local rc = p.kind == "cannon" and Config.FACES.cannon.color or Config.FACES.mage.color
                    self:Particle("ring", p.tx, p.ty, 0, 0, 0.35, p.splash, rc)
                    for _, e in ipairs(self.enemies) do
                        if not e.dead then
                            local ex, ey = e.x - p.tx, e.y - p.ty
                            if ex * ex + ey * ey <= (p.splash + e.radius) ^ 2 then
                                self:DamageEnemy(e, p.dmg, p.src)
                                if not e.dead and p.slowT > 0 then
                                    e.slowT = math.max(e.slowT or 0, p.slowT)
                                    e.slowMul = math.min(e.slowMul or 1, p.slowMul or 0.75)
                                end
                                if not e.dead and not e.isBoss and p.knockback > 0 then
                                    e.y = math.max(-e.radius, e.y - p.knockback * 0.55)
                                end
                            end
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
    for _, v in ipairs(self.vfx) do
        if v.active then
            v.t = v.t + dt
            if v.sfx and v.t >= 0 then
                if self.game and self.game.Emit then self.game.Emit("vfx", v.sfx, v.gain) end
                v.sfx = false
            end
            local tg = v.target
            if tg and not tg.dead then
                v.x = tg.x
                v.y = tg.y + v.offY
            end
            if v.t >= v.dur then v.active = false; v.target = false end
        end
    end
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
