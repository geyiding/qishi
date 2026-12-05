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
    self.necroFrenzy = 0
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

local function hasSuit(u, s)
    return u and (u.suit == s or (u.gilded and u.suit2 == s))
end

local function suitMulFor(s)
    return ((SUIT_COUNT[s or "S"] or 0) >= (Config.SUIT_SYNERGY_NEED or 3)) and 2 or 1
end

local BONUS_KEYS = { "hpPct", "atkPct", "spdPct", "skillPct", "lifesteal", "critLifesteal", "dmgRed", "thorns", "deathBlastPct",
    "splashPct", "bossDmg", "killHeal", "regenPct", "startShield", "auraSpd", "manaBonus", "ultGold",
    "poisonOnHit", "vulnOnHit", "frostOnHit", "detonateDot", "poisonMul", "vulnBonus",
    "frontRedBonus", "frontAtkBonus", "backAtkBonus", "backCritBonus", "freezeDurBonus", "chainSplash", "undyingWave" }

local function isMeleeKind(kind)
    return kind == "melee_cleave" or kind == "tank_bash" or kind == "assassin_leap"
end

local function canUnitHitAir(u)
    local def = u and u.type and Config.UNITS[u.type]
    return def and def.canHitAir == true or false
end

local function addBonus(b, src, keepDoubleEvery, ownerUnit)
    if not src then return end
    local def = ownerUnit and ownerUnit.type and Config.UNITS[ownerUnit.type]
    local isMelee = def and isMeleeKind(def.kind)
    local hasAoe = def and ((def.splash or 0) > 0 or (def.cleaveR or 0) > 0)
    for _, k in ipairs(BONUS_KEYS) do
        if src[k] then
            if k == "splashPct" and src.meleeSplashOnly and not isMelee then
                local tierMul = src.tier and ((Config.IMPRINT_TIER_MUL and Config.IMPRINT_TIER_MUL[src.tier]) or 1) or 1
                b.spdPct = b.spdPct + 0.08 * tierMul
            elseif k == "splashPct" and src.aoeSplashScale and not hasAoe then
                local tierMul = src.tier and ((Config.IMPRINT_TIER_MUL and Config.IMPRINT_TIER_MUL[src.tier]) or 1) or 1
                b.splashPct = b.splashPct + math.min(0.25, 0.15 * tierMul)
            else
                b[k] = b[k] + src[k]
            end
        end
    end
    if src.critChance then
        b.critChance = b.critChance + src.critChance
        b.critMul = math.max(b.critMul, src.critMul or 1.8)
    end
    if src.slowOnHit then b.slowOnHit = math.min(b.slowOnHit, src.slowOnHit) end
    if src.deathSummon then b.deathSummon = b.deathSummon + src.deathSummon end
    if src.minionCap then b.minionCap = b.minionCap + src.minionCap end
    if src.taunt then b.taunt = true end
    if src.fullStartMana then b.fullStartMana = true end
    if src.doubleUlt then b.doubleUlt = true end
    if src.chargeWave then b.chargeWave = true end
    if src.dragonBreath then b.dragonBreath = true end
    if src.windGust then b.windGust = true end
    if src.frozenCrit then b.frozenCrit = true end
    if src.shieldPulse then b.shieldPulse = true end
    if src.frostAura then b.frostAura = true end
    if src.chainEvery then
        b.chainEvery = b.chainEvery and math.min(b.chainEvery, src.chainEvery) or src.chainEvery
    end
    if not keepDoubleEvery and src.doubleEvery then
        b.doubleEvery = b.doubleEvery and math.min(b.doubleEvery, src.doubleEvery) or src.doubleEvery
    end
end

--- 汇总一名英雄的全部加成：装备/红装 + 战魂坐骑 + 吸收印记 + 3★ 晋升 + 阵营羁绊
local function equipBonuses(u)
    local b = {
        hpPct = 0, atkPct = 0, spdPct = 0, skillPct = 0,
        lifesteal = 0, critLifesteal = 0, doubleEvery = nil, dmgRed = 0,
        critChance = 0, critMul = 1, thorns = 0, deathBlastPct = 0,
        splashPct = 0, bossDmg = 0, killHeal = 0, regenPct = 0, startShield = 0, auraSpd = 0,
        slowOnHit = 1, deathSummon = 0, minionCap = 0, taunt = false,
        fullStartMana = false, doubleUlt = false, manaBonus = 0, ultGold = 0,
        chargeWave = false, dragonBreath = false, windGust = false,
        poisonOnHit = 0, vulnOnHit = 0, frostOnHit = 0, detonateDot = 0, poisonMul = 0, vulnBonus = 0,
        frontRedBonus = 0, frontAtkBonus = 0, backAtkBonus = 0, backCritBonus = 0,
        freezeDurBonus = 0, chainSplash = 0, chainEvery = nil, undyingWave = 0,
        frozenCrit = false, shieldPulse = false, frostAura = false,
    }
    if not u then return b end
    local list = u.equips
    if list and #list > 0 then
        local featherCount = 0
        for _, eid in ipairs(list) do
            local eq = Config.EQUIPS and Config.EQUIPS[eid]
            if eq then
                addBonus(b, eq, true, u)
                if eq.doubleEvery then
                    featherCount = featherCount + 1
                    local d = featherCount >= 2 and math.max(2, eq.doubleEvery - 1) or eq.doubleEvery
                    b.doubleEvery = b.doubleEvery and math.min(b.doubleEvery, d) or d
                end
            end
        end
    end
    if u.mount and Config.MOUNTS and Config.MOUNTS[u.mount] then
        addBonus(b, Config.MOUNTS[u.mount], false, u)
    end
    if u.promo then addBonus(b, Config.PROMO_BY_ID[u.promo], false, u) end
    if u.type ~= "minion" or u.owner then addBonus(b, TEAM, false, u) end
    if u.auraSpdBonus and u.auraSpdBonus > 0 then b.spdPct = b.spdPct + u.auraSpdBonus end
    if u.frontRedAura and u.frontRedAura > 0 then b.dmgRed = b.dmgRed + u.frontRedAura end
    if u.frontAtkAura and u.frontAtkAura > 0 then b.atkPct = b.atkPct + u.frontAtkAura end
    if u.backAtkAura and u.backAtkAura > 0 then b.atkPct = b.atkPct + u.backAtkAura end
    if u.backCritAura and u.backCritAura > 0 then
        b.critChance = b.critChance + u.backCritAura
        b.critMul = math.max(b.critMul, 1.8)
    end
    if u.backSpdAura and u.backSpdAura > 0 then b.spdPct = b.spdPct + u.backSpdAura end
    b.dmgRed = math.min(0.75, b.dmgRed)
    b.critChance = math.min(0.95, b.critChance)
    return b
end
Battle.UnitBonuses = equipBonuses

local function unitStats(self, u)
    local base = Config.UNITS[u.type]
    local mul = Config.STAR_MUL[u.star or 1] or 1
    local typeMul = self.typeAtk[u.type] or 1
    local forge = self:GetField("war_forge")
    local forgeBonus = forge and (Config.FIELDS.war_forge.atkBonus * fieldLevelScale(forge.level)) or 0
    local blood = self:GetField("blood_altar")
    local lowHpBonus = (blood and (u.maxHp or 0) > 0 and (u.hp or u.maxHp) < u.maxHp * 0.5)
        and (Config.FIELDS.blood_altar.lowHpAtk * fieldLevelScale(blood.level)) or 0
    local buffAtk = (u.buffT and u.buffT > 0) and (u.buffAtk or 0) or 0
    local eb = equipBonuses(u)
    local ownerSkillMul = u.ownerSkillMul or 1
    local crypt = (u.type == "minion") and self:GetField("crypt_altar") or nil
    local cryptMul = crypt and (1 + Config.FIELDS.crypt_altar.minionStat * fieldLevelScale(crypt.level)) or 1
    local atk = (base.atk * mul + (u.absorbAtk or 0)) * typeMul * self.globalAtk * (self.waveAtk + forgeBonus + buffAtk + lowHpBonus) * (1 + eb.atkPct) * ownerSkillMul * cryptMul
    if hasSuit(u, "S") then atk = atk * (1 + Config.SUIT_ATK * suitMulFor("S")) end
    local hp = (base.hp * mul + (u.absorbHp or 0)) * (1 + eb.hpPct) * ownerSkillMul * cryptMul
    return hp, atk
end

local function unitSpeedMul(self, u)
    local eb = equipBonuses(u)
    local starSpd = (Config.STAR_SPD_MUL and Config.STAR_SPD_MUL[u.star or 1]) or 1
    local buffSpd = (u.buffT and u.buffT > 0) and (u.buffSpd or 0) or 0
    local passSpd = 0
    if (u.type == "sword" and (u.star or 1) >= 2 or u.type == "myth_shadowblade") and (u.maxHp or 0) > 0 then
        local miss = math.max(0, 1 - (u.hp or u.maxHp) / u.maxHp)
        passSpd = passSpd + miss * 1.2
    elseif ((u.type == "necro" and (u.star or 1) >= 2) or u.type == "myth_hellforge")
        or (u.type == "minion" and u.owner and ((u.owner.star or 1) >= 2 or u.owner.type == "myth_hellforge")) then
        passSpd = passSpd + (self.necroFrenzy or 0)
    end
    if (u.undyingT or 0) > 0 then passSpd = passSpd + 0.60 end
    return (self.waveSpd + buffSpd) * starSpd * (1 + eb.spdPct + passSpd)
end

function Battle:CountUnits(type, star)
    local n = 0
    for _, u in ipairs(self.units) do
        if not u.dead and u.type == type and u.star == star then n = n + 1 end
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
    u.mana = ((u.star or 1) >= 3 and u.type ~= "minion") and (Config.ULT_START_MANA or 20) or 0
    u.ultFlash, u.ultCount = 0, 0
    u.smiteCdT, u.shieldAuraCdT = 0, 0
    u.markTarget, u.markStacks = nil, 0
end

local function absorbEquips(self, keep, removed)
    keep.equips = keep.equips or {}
    if not removed then return end
    -- 合星继承：吸收属性 / 吸收等级 / 印记（最多 3 个）/ 晋升
    keep.absorbHp = (keep.absorbHp or 0) + (removed.absorbHp or 0)
    keep.absorbAtk = (keep.absorbAtk or 0) + (removed.absorbAtk or 0)
    keep.absorbLv = (keep.absorbLv or 0) + (removed.absorbLv or 0)
    keep.imprints = keep.imprints or {}
    keep.imprintTiers = keep.imprintTiers or {}
    for idx, iid in ipairs(removed.imprints or {}) do
        local tier = (removed.imprintTiers and removed.imprintTiers[idx]) or 1
        local foundIdx
        for k, kiid in ipairs(keep.imprints) do if kiid == iid then foundIdx = k break end end
        if foundIdx then
            keep.imprintTiers[foundIdx] = math.max(keep.imprintTiers[foundIdx] or 1, tier)
        elseif #keep.imprints < (Config.MAX_IMPRINTS or 3) then
            keep.imprints[#keep.imprints + 1] = iid
            keep.imprintTiers[#keep.imprints] = tier
        end
    end
    if removed.promo and not keep.promo then keep.promo = removed.promo end
    if removed.gilded and not keep.gilded then
        keep.gilded = true
        keep.suit2 = (removed.suit2 ~= keep.suit) and removed.suit2 or removed.suit
        if keep.suit2 == keep.suit then keep.suit2 = (keep.suit == "H") and "S" or "H" end
    end
    if removed.mount then
        if not keep.mount and (keep.star or 1) >= 3 then
            keep.mount = removed.mount
        elseif self.game and self.game.mountInventory then
            self.game.mountInventory[#self.game.mountInventory + 1] = removed.mount
        end
    end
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
    local def = Config.UNITS[u.type]
    if def and def.mythic then return end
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
        if u.gilded and u.suit2 and u.suit2 ~= u.suit and SUIT_COUNT[u.suit2] then
            SUIT_COUNT[u.suit2] = SUIT_COUNT[u.suit2] + 1
        end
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

--- 吸收献祭：donor 献祭给 host，固定吸收 20% 当前生命与攻击（无印记弹窗或额外特效）
function Battle:Absorb(donorIdx, hostIdx)
    local donor, host = self.units[donorIdx], self.units[hostIdx]
    if not donor or not host or donor == host then return false, "请选择另一名英雄作为宿主" end
    local donorStar = math.max(1, math.min(4, math.floor(tonumber(donor.star) or 1)))
    local base = Config.UNITS[donor.type]
    local mul = Config.STAR_MUL[donorStar] or 1
    local ratio = Config.ABSORB_RATIO or 0.20
    local gainHp = (base.hp * mul + (donor.absorbHp or 0)) * ratio
    local gainAtk = (base.atk * mul + (donor.absorbAtk or 0)) * ratio
    local oldMax = math.max(1, host.maxHp or 1)
    local hpRatio = math.max(0, math.min(1, (host.hp or oldMax) / oldMax))
    host.absorbHp = (host.absorbHp or 0) + gainHp
    host.absorbAtk = (host.absorbAtk or 0) + gainAtk
    host.absorbLv = (host.absorbLv or 0) + donorStar
    -- 献祭者装备/坐骑/镀金转交宿主（装备满槽进行囊）
    local maxSlots = Config.MAX_UNIT_EQUIPS or 2
    host.equips = host.equips or {}
    for _, eid in ipairs(donor.equips or {}) do
        if #host.equips < maxSlots then host.equips[#host.equips + 1] = eid
        elseif self.game and self.game.equipInventory then self.game.equipInventory[#self.game.equipInventory + 1] = eid end
    end
    if donor.mount then
        if not host.mount and (host.star or 1) >= 3 then host.mount = donor.mount
        elseif self.game and self.game.mountInventory then self.game.mountInventory[#self.game.mountInventory + 1] = donor.mount end
    end
    if donor.gilded and not host.gilded and (host.star or 1) >= 3 then
        host.gilded = true
        host.suit2 = (donor.suit2 ~= host.suit) and donor.suit2 or donor.suit
        if host.suit2 == host.suit then host.suit2 = (host.suit == "H") and "S" or "H" end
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
    local info = { donorStar = donorStar, donorType = donor.type, gainHp = gainHp, gainAtk = gainAtk, tier = donorStar }
    return true, "吸收成功", false, info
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
    if u.dead then return false, "该英雄已阵亡" end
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

function Battle:AttachMount(unitIdx, mountId)
    local u = self.units[unitIdx]
    local m = Config.MOUNTS and Config.MOUNTS[mountId]
    if not u or not m then return false, "无效目标" end
    if u.dead then return false, "该英雄已阵亡" end
    if (u.star or 1) < 3 then return false, "仅 3★ / 4★ 英雄可骑乘战魂坐骑" end
    local oldMount = u.mount
    local oldMax = math.max(1, u.maxHp or 1)
    local ratio = math.max(0, math.min(1, (u.hp or oldMax) / oldMax))
    u.mount = mountId
    local newMax = unitStats(self, u)
    u.maxHp = newMax
    if not u.dead then u.hp = math.min(newMax, math.max(1, math.floor(newMax * ratio + 0.5))) end
    self:Burst(u.x, u.y - Battle.CARD_H * 0.5, 14, m.col or Config.PAL.luck, 110, 2.6)
    self:Vfx("rune_circle", u.x, u.y - Battle.CARD_H * 0.5, { scale = 0.95 })
    self:Float(u.x, u.y - Battle.CARD_H - 10, "骑乘·" .. m.name, m.col or Config.PAL.luck, 13)
    return true, nil, oldMount
end

function Battle:CountMythics()
    local n = 0
    for _, u in ipairs(self.units or {}) do
        local def = Config.UNITS[u.type]
        if (u.star or 1) >= 4 or (def and def.mythic) then n = n + 1 end
    end
    return n
end

function Battle:FindAvailableFusions()
    local list = {}
    if self:CountMythics() >= (Config.MYTHIC_CAP or 2) then return list end
    for _, rec in ipairs(Config.MYTHIC_RECIPES or {}) do
        local idxA, idxB
        for i, u in ipairs(self.units or {}) do
            if not u.dead and (u.star or 1) == 3 then
                if not idxA and u.type == rec.a then idxA = i end
                if not idxB and u.type == rec.b then idxB = i end
            end
        end
        if idxA and idxB and idxA ~= idxB then
            list[#list + 1] = {
                recipe = rec, idxA = idxA, idxB = idxB,
                unitA = self.units[idxA], unitB = self.units[idxB],
            }
        end
    end
    return list
end

function Battle:FuseMythic(recipeId)
    if self:CountMythics() >= (Config.MYTHIC_CAP or 2) then
        return false, "每局最多融合 " .. (Config.MYTHIC_CAP or 2) .. " 名 4★ 神话英雄"
    end
    local rec
    for _, r in ipairs(Config.MYTHIC_RECIPES or {}) do
        if r.id == recipeId then rec = r break end
    end
    if not rec then return false, "未知融合配方" end
    local idxA, idxB
    for i, u in ipairs(self.units) do
        if not u.dead and (u.star or 1) == 3 then
            if not idxA and u.type == rec.a then idxA = i end
            if not idxB and u.type == rec.b then idxB = i end
        end
    end
    if not idxA or not idxB or idxA == idxB then
        return false, "需同时拥有 3★ " .. (Config.UNITS[rec.a].name or "") .. " 与 3★ " .. (Config.UNITS[rec.b].name or "")
    end
    local keepIdx, remIdx = idxA, idxB
    if idxA > idxB then keepIdx, remIdx = idxB, idxA end
    local keep = self.units[keepIdx]
    local rem = table.remove(self.units, remIdx)
    local wasInjured = ((keep.hp or keep.maxHp or 1) < (keep.maxHp or 1)) or ((rem.hp or rem.maxHp or 1) < (rem.maxHp or 1))
    self:Burst(rem.x, rem.y - 20, 18, Config.PAL.luck, 120, 3)
    self:Vfx("teleport_flash", rem.x, rem.y - Battle.CARD_H * 0.5, { scale = 1.1 })
    self:Particle("dash_trail", rem.x, rem.y - Battle.CARD_H * 0.5, 0, 0, 0.45, 16, Config.PAL.luck, keep.x, keep.y - Battle.CARD_H * 0.5)
    absorbEquips(self, keep, rem)
    keep.type = rec.id
    keep.star = 4
    keep.promo = nil
    keep.promoPending = false
    local def = Config.UNITS[rec.id]
    if def and def.row and keep.row ~= def.row then
        local oldSlot = keep.slot
        keep.row = def.row
        keep.slot = 0
        local s = freeSlot(self, def.row)
        keep.slot = s or oldSlot
        keep.homeX = Battle.SLOT_X[keep.slot] or Battle.W / 2
        keep.homeY = def.row == "front" and Battle.FRONT_Y or Battle.BACK_Y
        keep.x, keep.y = keep.homeX, keep.homeY
    end
    refreshUnit(self, keep)
    if wasInjured then
        self:Vfx("heal_ring", keep.x, keep.y - Battle.CARD_H * 0.5, { scale = 1.1, silent = true })
    end
    keep.summonT = 0.08
    self:StarUpFx(keep)
    self:Vfx("shockwave_ring", keep.x, keep.y - Battle.CARD_H * 0.5, { scale = 1.6 })
    self.flash, self.flashColor = 0.35, Config.PAL.luck
    self:Float(keep.x, keep.y - Battle.CARD_H - 18, "神话降临·" .. (def and def.name or ""), Config.PAL.luck, 16)
    self:RecalcSynergy()
    return true, "成功融合 4★ " .. (def and def.name or "")
end

local function addMana(u, amt)
    if not u or u.dead or (u.star or 1) < 3 or u.type == "minion" then return end
    local maxM = Config.ULT_MANA_MAX or 100
    u.mana = math.min(maxM, (u.mana or 0) + amt)
end

local function grantShield(self, ally, amount, cap, addMode)
    if not ally or ally.dead or not amount or amount <= 0 then return 0 end
    local prev = ally.shield or 0
    local maxCap = cap or math.floor((ally.maxHp or 1) * 0.65)
    local nxt = addMode and math.min(maxCap, prev + amount) or math.max(prev, math.min(maxCap, amount))
    local gained = math.floor(nxt - prev)
    if gained <= 0 then return 0 end
    ally.shield = nxt
    if self.active then
        for _, p in ipairs(self.units) do
            if ((p.type == "priest" and (p.star or 1) >= 2) or p.type == "myth_paladin") and not p.dead and (p.smiteCdT or 0) <= 0 then
                local best, bestD = nil, 1e9
                for _, e in ipairs(self.enemies) do
                    if not e.dead and e.y >= Battle.VISIBLE_Y and (p.type ~= "myth_paladin" or not e.flying) then
                        local d = (e.x - p.x) ^ 2 + (e.y - p.y) ^ 2
                        if d < bestD then best, bestD = e, d end
                    end
                end
                if best then
                    p.smiteCdT = 0.6
                    local _, patk = unitStats(self, p)
                    local smiteDmg = math.max(patk * (p.type == "myth_paladin" and 1.4 or 1.2), gained * 0.8)
                    self:Vfx("lightning_strike", best.x, best.y - 26, { scale = 0.72, silent = true })
                    self:Vfx("holy_hit", best.x, best.y, { scale = 0.85, silent = true })
                    self:Float(best.x, best.y - 18, "圣辉 " .. math.floor(smiteDmg + 0.5), (Config.FACES[p.type] or Config.FACES.priest).color, 12)
                    self:DamageEnemy(best, smiteDmg, p, true)
                end
            end
        end
    end
    return gained
end

function Battle:ApplyWaveShield()
    if self.waveShield <= 0 then return end
    for _, u in ipairs(self.units) do
        if not u.dead then
            grantShield(self, u, math.floor(u.maxHp * 0.25 * self.waveShield), u.maxHp, false)
        end
    end
    for _, m in ipairs(self.minions or {}) do
        if not m.dead then
            grantShield(self, m, math.floor(m.maxHp * 0.25 * self.waveShield), m.maxHp, false)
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
        if not cand.dead and st < 3 and self:CountUnits(cand.type, st) >= need then
            local all = {}
            for i, u in ipairs(self.units) do
                if not u.dead and u.type == cand.type and (u.star or 1) == st then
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
    for i = #self.units, 1, -1 do
        local u = self.units[i]
        if not u.slot or u.slot == 0 then
            local s = freeSlot(self, u.row)
            if s then
                u.slot = s
                u.homeX = Battle.SLOT_X[s]
                u.homeY = u.row == "front" and Battle.FRONT_Y or Battle.BACK_Y
                u.x, u.y = u.homeX, u.homeY
            elseif not self.summonBusy and not self.mergeAnim and not self.mergePending and not findMergeTriple(self) then
                if self.game and self.game.equipInventory then
                    for _, eid in ipairs(u.equips or {}) do
                        self.game.equipInventory[#self.game.equipInventory + 1] = eid
                    end
                end
                if u.mount and self.game and self.game.mountInventory then
                    self.game.mountInventory[#self.game.mountInventory + 1] = u.mount
                end
                table.remove(self.units, i)
                if self.game and self.game.AddGold then
                    self.game.AddGold(5, Battle.W / 2, Battle.FRONT_Y - 40)
                    self:Float(Battle.W / 2, Battle.FRONT_Y - 60, "满员 +5", Config.PAL.luck, 15)
                end
            end
        end
    end
end

local function finishMergeAnim(self)
    local anim = self.mergeAnim
    if not anim then return end
    self.mergeAnim = nil
    local keep = anim.keep
    local wasInjured = (keep.hp or keep.maxHp or 1) < (keep.maxHp or 1)
    for _, d in ipairs(anim.donors) do
        d.merging = nil
        if (d.hp or d.maxHp or 1) < (d.maxHp or 1) then wasInjured = true end
        self:Burst(keep.x, keep.y - 16, 10, Config.FACES[keep.type].color, 90, 2.5)
        absorbEquips(self, keep, d)
    end
    keep.star = anim.nextStar
    refreshUnit(self, keep)
    keep.summonT = 0.16
    self:StarUpFx(keep)
    if wasInjured then
        self:Vfx("heal_ring", keep.x, keep.y - Battle.CARD_H * 0.5, { scale = 0.95, silent = true })
        self:Float(keep.x, keep.y - Battle.CARD_H - 18, "合成满血!", Config.PAL.good, 14)
    end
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
        local wasInjured = (keep.hp or keep.maxHp or 1) < (keep.maxHp or 1)
        table.sort(donorIdxs, function(a, b) return a > b end)
        for _, idx in ipairs(donorIdxs) do
            local d = table.remove(self.units, idx)
            if (d.hp or d.maxHp or 1) < (d.maxHp or 1) then wasInjured = true end
            self:Burst(d.x, d.y - 16, 10, Config.FACES[d.type].color, 90, 2.5)
            absorbEquips(self, keep, d)
        end
        keep.star = (keep.star or 1) + 1
        refreshUnit(self, keep)
        self:StarUpFx(keep)
        if wasInjured then
            self:Vfx("heal_ring", keep.x, keep.y - Battle.CARD_H * 0.5, { scale = 0.95, silent = true })
            self:Float(keep.x, keep.y - Battle.CARD_H - 18, "合成满血!", Config.PAL.good, 14)
        end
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
            if not u.dead and u.type == type and u.star == star then
                if not keep then keep = u else removeIdx = i break end
            end
        end
        local removed = table.remove(self.units, removeIdx)
        local wasInjured = ((keep.hp or keep.maxHp or 1) < (keep.maxHp or 1)) or (removed and (removed.hp or removed.maxHp or 1) < (removed.maxHp or 1))
        self:Burst(removed.x, removed.y - 16, 10, Config.FACES[type].color, 90, 2.5)
        -- 新召唤的这张卡先在场上闪现，再与同名卡合星
        self:Vfx("summon_card", removed.x, removed.y - Battle.CARD_H * 0.42, { scale = 0.9, silent = true })
        self:Vfx("teleport_flash", removed.x, removed.y - Battle.CARD_H * 0.5, { scale = 0.8, delay = 0.1 })
        absorbEquips(self, keep, removed)
        keep.star = star + 1
        refreshUnit(self, keep)
        self:StarUpFx(keep)
        if wasInjured then
            self:Vfx("heal_ring", keep.x, keep.y - Battle.CARD_H * 0.5, { scale = 0.95, silent = true })
            self:Float(keep.x, keep.y - Battle.CARD_H - 18, "合成满血!", Config.PAL.good, 14)
        end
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
            if not u.dead and u.type == type and (u.star or 1) == star then overflowTwin = u break end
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
            if not u.dead and u.type == type and u.star == star then found[#found + 1] = i end
            if #found >= Config.MERGE_COUNT then break end
        end
        local keep = self.units[found[1]]
        local wasInjured = (keep.hp or keep.maxHp or 1) < (keep.maxHp or 1)
        for k = #found, 2, -1 do
            local r = table.remove(self.units, found[k])
            if (r.hp or r.maxHp or 1) < (r.maxHp or 1) then wasInjured = true end
            self:Burst(r.x, r.y - 16, 10, Config.FACES[type].color, 90, 2.5)
            absorbEquips(self, keep, r)
        end
        keep.star = star + 1
        refreshUnit(self, keep)
        self:StarUpFx(keep)
        if wasInjured then
            self:Vfx("heal_ring", keep.x, keep.y - Battle.CARD_H * 0.5, { scale = 0.95, silent = true })
            self:Float(keep.x, keep.y - Battle.CARD_H - 18, "合成满血!", Config.PAL.good, 14)
        end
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

function Battle:HealAllUnits(pct)
    local healedCount, totalGain = 0, 0
    for _, u in ipairs(self.units) do
        if not u.dead and (u.hp or 0) > 0 then
            local maxHp = math.max(1, u.maxHp or unitStats(self, u))
            u.maxHp = maxHp
            local cur = math.min(maxHp, math.max(1, u.hp or maxHp))
            local add = math.max(1, math.floor(maxHp * (pct or 1) + 0.5))
            local newHp = math.min(maxHp, cur + add)
            local gain = math.floor(newHp - cur + 0.5)
            u.hp = newHp
            if gain > 0 then
                healedCount = healedCount + 1
                totalGain = totalGain + gain
                self:Vfx("heal_ring", u.x, u.y - Battle.CARD_H * 0.5, { scale = 0.9, silent = true })
                self:Float(u.x, u.y - Battle.CARD_H - 12, "+" .. gain, Config.PAL.good, 13)
            end
        end
    end
    if healedCount > 0 and self.game and self.game.MarkDirty then
        self.game.MarkDirty()
    end
    return healedCount, totalGain
end

--- 波次结算：战死英雄下回合不再复活（返还其装备/坐骑），存活英雄保留剩余血量继续出战
function Battle:SettleWave()
    self.minions = {}
    self.fields = {}
    self.necroFrenzy = 0
    local fallen, returnedGear = 0, 0
    for i = #self.units, 1, -1 do
        local u = self.units[i]
        if u.dead or (u.hp or 0) <= 0 then
            if self.game and self.game.equipInventory then
                for _, eid in ipairs(u.equips or {}) do
                    self.game.equipInventory[#self.game.equipInventory + 1] = eid
                    returnedGear = returnedGear + 1
                end
            end
            if u.mount and self.game and self.game.mountInventory then
                self.game.mountInventory[#self.game.mountInventory + 1] = u.mount
                returnedGear = returnedGear + 1
            end
            table.remove(self.units, i)
            fallen = fallen + 1
        else
            u.x = u.homeX or Battle.SLOT_X[u.slot] or Battle.W / 2
            u.y = u.homeY or (u.row == "front" and Battle.FRONT_Y or Battle.BACK_Y)
            u.buffT, u.buffAtk, u.buffSpd = 0, 0, 0
            u.leapCdT, u.summonCdT, u.buffCdT = 0.4, 0.6, 0.7
            u.mana = ((u.star or 1) >= 3 and u.type ~= "minion") and (Config.ULT_START_MANA or 20) or 0
            u.ultFlash, u.ultCount = 0, 0
            u.smiteCdT, u.shieldAuraCdT = 0, 0
            u.markTarget, u.markStacks = nil, 0
            local newMax = unitStats(self, u)
            u.maxHp = newMax
            u.hp = math.max(1, math.min(newMax, math.floor((u.hp or newMax) + 0.5)))
            u.dead, u.shield, u.deadT = false, 0, nil
        end
    end
    self:RecalcSynergy()
    if fallen > 0 and self.game and self.game.ShowToast then
        self.game.ShowToast("本波阵亡 " .. fallen .. " 名英雄" .. (returnedGear > 0 and "（装备/坐骑已返还）" or ""), false)
    end
end
Battle.ReviveAll = Battle.SettleWave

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
    local total = 0
    for _, k in ipairs(self.queue) do
        local def = Config.ENEMIES[k]
        total = total + ((def and def.spawnPack) or 1)
    end
    self.spawnTotal = total
    self.killed = 0
    self.boss = nil
    self.necroFrenzy = 0
    self.active = true
    self.doomBuff = math.min(Config.DOOM_BUFF_MAX, (self.pendingDoomPips or 0) * Config.DOOM_BUFF_PER_PIP)
    self.pendingDoomPips = 0
    self.pendingThunder = self.waveThunder or 0
    self.thunderTimer = 1.6
    self:RecalcSynergy()
    self:ApplyWaveShield()
    -- 印记 / 红装 / 晋升 / 羁绊带来的开战护盾 + 3★/4★ 初始充能 + 坐骑开战效果
    for _, u in ipairs(self.units) do
        local eb = equipBonuses(u)
        if (u.star or 1) >= 3 and u.type ~= "minion" then
            u.mana = eb.fullStartMana and (Config.ULT_MANA_MAX or 100) or (Config.ULT_START_MANA or 20)
        else
            u.mana = 0
        end
        u.ultFlash, u.ultCount = 0, 0
        u.smiteCdT, u.shieldAuraCdT, u.smithSaveCdT, u.starFollowCd = 0, 0, 0, 0
        u.smithUltT, u.oracleUltT, u.undyingT, u.undyingUsed = 0, 0, 0, false
        u.markTarget, u.markStacks, u.chainHits = nil, 0, 0
        u.mountChargePending = (eb.chargeWave == true)
        u.mountGustT = 3.5
        if eb.startShield > 0 and not u.dead then
            grantShield(self, u, math.floor(u.maxHp * eb.startShield), u.maxHp, false)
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
    self.necroFrenzy = 0
    self:SettleWave()
end

function Battle:SpawnEnemy(kind)
    local def = Config.ENEMIES[kind]
    if not def then return end
    local mult = 1 + (self.doomBuff or 0)
    local baseWaves = Config.RUN_WAVES or 10
    local hpGrow, atkGrow
    if self.wave > baseWaves then
        local ew = self.wave - baseWaves
        hpGrow = (Config.WAVE_HP_GROWTH ^ (baseWaves - 1)) * (1.36 ^ ew)
        atkGrow = (Config.WAVE_ATK_GROWTH ^ (baseWaves - 1)) * (1.20 ^ ew)
    else
        hpGrow = Config.WAVE_HP_GROWTH ^ (self.wave - 1)
        atkGrow = Config.WAVE_ATK_GROWTH ^ (self.wave - 1)
    end
    local pack = def.spawnPack or 1
    local baseX = 30 + math.random() * (Battle.W - 60)
    for pi = 1, pack do
        local hp = def.hp * hpGrow * mult
        local ex = pack > 1 and math.max(24, math.min(Battle.W - 24, baseX + (pi - (pack + 1) * 0.5) * 26)) or baseX
        local ey = -def.radius - (pi - 1) * 10
        local e = {
            kind = kind, x = ex, y = ey,
            hp = hp, maxHp = hp, spd = def.spd * (0.9 + math.random() * 0.2),
            atk = def.atk * atkGrow * mult, cd = def.cd, cdT = 0,
            range = def.range or 0, ranged = def.ranged == true,
            radius = def.radius, flying = def.flying, isBoss = def.boss,
            ai = def.ai or (def.flying and "air" or (def.ranged and "ranged" or "patrol")),
            aggroR = def.aggroR or 0, tauntWeak = 0,
            armor = def.armor or 0, backlineDiver = def.backlineDiver == true,
            deathBoom = def.deathBoom or 0, isSwarm = def.isSwarm == true,
            flash = 0, dead = false, laneOff = (math.random() - 0.5) * 26, phase = math.random() * 6.28,
            atkAnim = 0, poisonT = 0, poisonDps = 0, slowT = 0, slowMul = 1, burnT = 0, burnDps = 0, freezeT = 0,
            frostStacks = 0, vulnPct = 0, vulnT = 0,
        }
        if e.isBoss then
            e.x = Battle.W / 2; self.boss = e
            self:Vfx("boss_aura", e.x, 40, { scale = 1.1, follow = e, offY = 0 })
        elseif (self.doomBuff or 0) > 0 then
            self:Vfx("curse_mark", e.x, 24, { scale = 0.55, follow = e, silent = math.random() < 0.7 })
        end
        self.enemies[#self.enemies + 1] = e
    end
    if (def.ai == "siege" or def.ai == "air") and self.game and self.game.Emit then
        self.game.Emit("siege_warn")
    end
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

local function triggerChainLightning(self, startE, baseDmg, bounces, src, vulnPct, forceCrit)
    if not startE or startE.dead or (bounces or 0) <= 0 then return end
    local cur = startE
    local hit = { [cur] = true }
    for hop = 1, bounces do
        self:Vfx(hop == 1 and "lightning_strike" or "electric_burst", cur.x, cur.y - 12, { scale = hop == 1 and 0.9 or 0.72, silent = hop > 1 })
        self:DamageEnemy(cur, baseDmg, src, true, forceCrit)
        if not cur.dead and (vulnPct or 0) > 0 then
            cur.vulnPct = math.max(cur.vulnPct or 0, vulnPct)
            cur.vulnT = math.max(cur.vulnT or 0, 2.5)
        end
        local nxt, bestD = nil, 155 * 155
        for _, o in ipairs(self.enemies) do
            if not o.dead and not hit[o] then
                local dx, dy = o.x - cur.x, o.y - cur.y
                local d2 = dx * dx + dy * dy
                if d2 <= bestD then nxt, bestD = o, d2 end
            end
        end
        if not nxt then break end
        self:Particle("dash_trail", cur.x, cur.y, 0, 0, 0.22, 6, Config.FACES.storm_altar and Config.FACES.storm_altar.color or Config.PAL.luck, nxt.x, nxt.y)
        hit[nxt] = true
        cur = nxt
    end
end

local function applyFrostStack(self, e, stacks, src, baseDur)
    if not e or e.dead or (stacks or 0) <= 0 then return end
    local sb = (src and src.type) and equipBonuses(src) or nil
    e.slowT = math.max(e.slowT or 0, 1.5)
    e.slowMul = math.min(e.slowMul or 1, 0.72)
    e.frostStacks = (e.frostStacks or 0) + stacks
    if e.frostStacks >= 3 then
        e.frostStacks = 0
        local dur = (baseDur or 1.5) + (sb and sb.freezeDurBonus or 0)
        local shatterBase = src and select(2, unitStats(self, src)) or (e.maxHp * 0.14)
        local skillMul = 1 + (sb and sb.skillPct or 0)
        self:Vfx("ice_nova", e.x, e.y, { scale = 1.05 })
        self:Float(e.x, e.y - 22, "冰封碎裂!", Config.FACES.lich and Config.FACES.lich.color or Config.PAL.luck, 13)
        for _, o in ipairs(self.enemies) do
            if not o.dead then
                local dx, dy = o.x - e.x, o.y - e.y
                if dx * dx + dy * dy <= 48 * 48 then
                    o.freezeT = math.max(o.freezeT or 0, dur)
                    o.vulnPct = math.max(o.vulnPct or 0, 0.25)
                    o.vulnT = math.max(o.vulnT or 0, 2.0)
                    self:DamageEnemy(o, shatterBase * 1.25 * skillMul, src, true)
                end
            end
        end
        -- 2★ 寒霜巫妖·极寒共鸣：场上冻结爆发 85% 碎冰冲击
        for _, ally in ipairs(self.units) do
            if not ally.dead and ally.type == "lich" and (ally.star or 1) >= 2 then
                local _, lAtk = unitStats(self, ally)
                local lEb = equipBonuses(ally)
                local boom = lAtk * 0.85 * (1 + (lEb.skillPct or 0))
                for _, o in ipairs(self.enemies) do
                    if not o.dead then
                        local dx, dy = o.x - e.x, o.y - e.y
                        if dx * dx + dy * dy <= 56 * 56 then
                            self:DamageEnemy(o, boom, ally, true)
                        end
                    end
                end
                break
            end
        end
    end
end

function Battle:DamageEnemy(e, dmg, src, quiet, forceCrit)
    if not e or e.dead then return end
    local isCrit = false
    local wasFrosted = (e.slowT or 0) > 0 or (e.freezeT or 0) > 0 or (e.frostStacks or 0) > 0
    if (e.vulnT or 0) > 0 and (e.vulnPct or 0) > 0 then
        dmg = dmg * (1 + e.vulnPct)
    end
    local sb = (src and src.type) and equipBonuses(src) or nil
    if sb and not quiet then
        local critTriggered = forceCrit == true
        -- 2★ 神射·猎杀标记 / 4★ 霜箭魔导师：同目标连射叠伤，<30%(35%)血必暴击
        if (src.type == "bow" and (src.star or 1) >= 2) or src.type == "myth_frostbow" then
            if src.markTarget == e then
                src.markStacks = math.min(10, (src.markStacks or 1) + 1)
            else
                src.markTarget = e
                src.markStacks = 1
            end
            local stepBonus = src.type == "myth_frostbow" and 0.20 or 0.18
            local execRatio = src.type == "myth_frostbow" and 0.35 or 0.30
            dmg = dmg * (1 + (src.markStacks - 1) * stepBonus)
            if e.hp / math.max(1, e.maxHp) < execRatio then critTriggered = true end
        end
        -- 2★ 女巫·寒霜碎裂 / 4★ 霜箭魔导师 / 冰原霜狼：对减速/冻结/冰原目标增伤
        if ((src.type == "mage" and (src.star or 1) >= 2) or src.type == "myth_frostbow") and (wasFrosted or self:GetField("frost_field")) then
            dmg = dmg * (src.type == "myth_frostbow" and 1.70 or 1.60)
        end
        if sb.frostAura and wasFrosted then
            dmg = dmg * 1.35
        end
        if ((src.type == "lich" and (src.star or 1) >= 2) and (e.freezeT or 0) > 0) or (sb.frozenCrit and wasFrosted) then
            critTriggered = true
        end
        if critTriggered or (sb.critChance > 0 and math.random() < sb.critChance) then
            local cMul = math.max(1.8, sb.critMul or 1.8)
            if sb.frozenCrit and wasFrosted then cMul = math.max(cMul, 2.0) end
            dmg = dmg * cMul
            isCrit = true
        end
        if e.isBoss and sb.bossDmg > 0 then dmg = dmg * (1 + sb.bossDmg) end
    elseif forceCrit then
        dmg = dmg * 1.8
        isCrit = true
    end
    local srcDef = src and src.type and Config.UNITS[src.type]
    local pierced = isCrit or (src == nil) or (srcDef and srcDef.pierce == true)
    if (e.armor or 0) > 0 and not pierced then
        dmg = dmg * (1 - e.armor)
    end
    e.hp = e.hp - dmg
    if isCrit then
        self:Vfx("crit_burst", e.x, e.y, { scale = 0.8, rot = randRot(1.2) })
        -- 2★ 星陨督军·星辰共鸣：后排暴击追加 60% 星光追踪弹
        if src and not quiet and src.type ~= "oracle" and (srcDef and srcDef.row == "back") then
            for _, orc in ipairs(self.units) do
                if not orc.dead and orc.type == "oracle" and (orc.star or 1) >= 2 and (orc.starFollowCd or 0) <= 0 and not e.dead then
                    orc.starFollowCd = 0.35
                    local _, oAtk = unitStats(self, orc)
                    self:FireProjectile("arrow", orc, e, oAtk * 0.60, { silent = true })
                    break
                end
            end
        end
    end
    -- 印记 / 晋升 / 红装 / 坐骑 / 2★ 机制（走 quiet 的次生伤害不再二次触发）
    if sb and not quiet then
        if sb.slowOnHit < 1 then
            e.slowT = math.max(e.slowT or 0, 1.0)
            e.slowMul = math.min(e.slowMul or 1, sb.slowOnHit)
        end
        if sb.dragonBreath then
            e.burnT = math.max(e.burnT or 0, 2.4)
            e.burnDps = math.max(e.burnDps or 0, dmg * 0.30)
        end
        -- 瘟疫药师 & 剧毒淬刃 / 瘟疫熔炉：先检测是否引爆现有毒/灼伤，再刷新新层数
        local isPlague = (src.type == "plague")
        local hadPoison = (e.poisonT or 0) > 0
        local hadDot = hadPoison or (e.burnT or 0) > 0
        if ((isPlague and (src.star or 1) >= 2 and hadPoison) or ((sb.detonateDot or 0) > 0 and hadDot))
            and not ((src.type == "cannon" and (src.star or 1) >= 2) or src.type == "myth_hellforge") then
            local rem = ((e.burnT or 0) > 0 and e.burnT * (e.burnDps or 0) or 0)
                + ((e.poisonT or 0) > 0 and e.poisonT * (e.poisonDps or 0) or 0)
            e.burnT, e.poisonT, e.burnDps, e.poisonDps = 0, 0, 0, 0
            local detMul = math.max(isPlague and 1.25 or 0, sb.detonateDot or 0)
            local detDmg = rem * detMul + dmg * 0.35
            self:Vfx("poison_cloud", e.x, e.y, { scale = 0.9 })
            self:Float(e.x, e.y - 22, "毒爆!", Config.FACES.plague and Config.FACES.plague.color or Config.PAL.good, 13)
            if e.hp > 0 then e.hp = e.hp - detDmg end
            if isPlague then
                for _, o in ipairs(self.enemies) do
                    if o ~= e and not o.dead then
                        local ox, oy = o.x - e.x, o.y - e.y
                        if ox * ox + oy * oy <= 54 * 54 then
                            o.poisonT = math.max(o.poisonT or 0, 3.5)
                            o.poisonDps = math.max(o.poisonDps or 0, dmg * 0.24 * (1 + (sb.poisonMul or 0)))
                            self:DamageEnemy(o, detDmg * 0.6, src, true)
                        end
                    end
                end
            end
        end
        local poisonStacks = (isPlague and (srcDef.poisonStacks or 2) or 0) + (sb.poisonOnHit or 0)
        if poisonStacks > 0 and not e.dead then
            local pScale = (1 + (sb.poisonMul or 0)) * (1 + (sb.skillPct or 0) * 0.4)
            e.poisonT = math.max(e.poisonT or 0, 4.0)
            e.poisonDps = math.max(e.poisonDps or 0, dmg * 0.14 * poisonStacks * pScale)
        end
        local vulnAdd = (isPlague and (srcDef.vulnPct or 0.25) or 0) + (sb.vulnOnHit or 0) + (sb.vulnBonus or 0)
        if vulnAdd > 0 and not e.dead then
            e.vulnPct = math.min(0.85, math.max(e.vulnPct or 0, vulnAdd))
            e.vulnT = math.max(e.vulnT or 0, 3.5)
        end
        local frostStacks = (src.type == "lich" and 1 or 0) + (sb.frostOnHit or 0)
        if frostStacks > 0 and not e.dead then
            applyFrostStack(self, e, frostStacks, src, 1.5)
        end
        if sb.chainEvery and sb.chainEvery > 0 then
            src.chainHits = (src.chainHits or 0) + 1
            if src.chainHits % sb.chainEvery == 0 then
                triggerChainLightning(self, e, dmg * 0.75, math.max(3, sb.chainSplash or 3), src, 0, (sb.chainSplash or 0) >= 4)
            end
        end
        if sb.splashPct > 0 then
            local allowAirSplash = canUnitHitAir(src)
            for _, o in ipairs(self.enemies) do
                if o ~= e and not o.dead and (not o.flying or allowAirSplash) then
                    local ox, oy = o.x - e.x, o.y - e.y
                    if ox * ox + oy * oy <= 46 * 46 then self:DamageEnemy(o, dmg * sb.splashPct, src, true) end
                end
            end
        end
        -- 2★ 炮手·连环引爆 / 4★ 炼狱炮匠：命中灼烧/中毒目标立刻引爆剩余持续伤
        if src.type == "myth_hellforge" then
            e.burnT = math.max(e.burnT or 0, 2.5)
            e.burnDps = math.max(e.burnDps or 0, dmg * 0.20)
        end
        if ((src.type == "cannon" and (src.star or 1) >= 2) or src.type == "myth_hellforge") and ((e.burnT or 0) > 0 or (e.poisonT or 0) > 0) then
            local rem = ((e.burnT or 0) > 0 and e.burnT * (e.burnDps or 0) or 0)
                + ((e.poisonT or 0) > 0 and e.poisonT * (e.poisonDps or 0) or 0)
            e.burnT, e.poisonT, e.burnDps, e.poisonDps = 0, 0, 0, 0
            local detMul = src.type == "myth_hellforge" and 1.8 or 1.5
            local detDmg = rem * detMul + dmg * 0.5
            self:Vfx("fire_explosion", e.x, e.y, { scale = 1.15 })
            self:Float(e.x, e.y - 24, "引爆!", Config.FACES.cannon.color, 13)
            if e.hp > 0 then e.hp = e.hp - detDmg end
            for _, o in ipairs(self.enemies) do
                if o ~= e and not o.dead and not o.flying then
                    local ox, oy = o.x - e.x, o.y - e.y
                    if ox * ox + oy * oy <= 58 * 58 then self:DamageEnemy(o, detDmg, src, true) end
                end
            end
        end
    end
    local eb = sb
    if src and src.type and not quiet and not src.dead then
        local critLs = isCrit and (eb.critLifesteal or 0) or 0
        local bloodField = self:GetField("blood_altar")
        local fieldLs = bloodField and (Config.FIELDS.blood_altar.lifesteal * fieldLevelScale(bloodField.level)) or 0
        local totalLs = (eb.lifesteal or 0) + critLs + fieldLs
        if totalLs > 0 and src.hp < src.maxHp then
            local heal = math.min(src.maxHp - src.hp, dmg * totalLs)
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
        self:Float(e.x + (math.random() - 0.5) * 10, e.y - e.radius - 6, lbl,
            isCrit and Config.PAL.luck or (((e.armor or 0) > 0 and not pierced) and Config.PAL.textDim or Config.PAL.text),
            isCrit and 15 or 13)
        if self.game and self.game.Emit then self.game.Emit("hit") end
    end
    if hasSuit(src, "C") then
        e.poisonDps = math.max(e.poisonDps, dmg * Config.SUIT_POISON * suitMulFor("C") / 2)
        e.poisonT = 2
    end
    local forge = src and self:GetField("war_forge")
    if forge then
        e.burnDps = math.max(e.burnDps or 0, Config.FIELDS.war_forge.burnDps * fieldLevelScale(forge.level))
        e.burnT = 2.5
    end
    if src and ((src.type == "assassin" and (src.star or 1) >= 2) or src.type == "myth_shadowblade") and not quiet and (isCrit or e.hp <= 0) then
        src.leapCdT = 0
    end
    if e.hp <= 0 and not e.dead then
        e.dead = true
        self.killed = self.killed + 1
        self:Burst(e.x, e.y, e.isBoss and 40 or 12, Config.PAL.doom, e.isBoss and 200 or 110, e.isBoss and 4 or 2.5)
        local g = Config.ENEMIES[e.kind].gold
        if hasSuit(src, "D") then g = g + Config.SUIT_GOLD * suitMulFor("D") end
        self.game.AddGold(g, e.x, e.y)
        local extraKillHeal = (src and src.type == "myth_shadowblade") and 0.10 or 0
        local totalKillHeal = ((eb and eb.killHeal) or 0) + extraKillHeal
        if totalKillHeal > 0 and src and not src.dead and src.maxHp then
            local heal = math.min(src.maxHp - src.hp, src.maxHp * totalKillHeal)
            if heal > 0 then
                src.hp = src.hp + heal
                self:Float(src.x, src.y - Battle.CARD_H * 0.72, "+" .. math.floor(heal + 0.5), Config.PAL.good, 11)
            end
        end
        if (e.deathBoom or 0) > 0 then
            local boomDmg = e.atk * e.deathBoom
            self:Vfx("fire_explosion", e.x, e.y, { scale = 1.15 })
            self:Float(e.x, e.y - 18, "毒爆!", Config.PAL.bad, 13)
            for _, m in ipairs(self.minions or {}) do
                if not m.dead then
                    local dx, dy = m.x - e.x, (m.y - Battle.CARD_H * 0.5) - e.y
                    if dx * dx + dy * dy <= 76 * 76 then self:DamageUnit(m, boomDmg, nil) end
                end
            end
            for _, a in ipairs(self.units) do
                if not a.dead then
                    local dx, dy = a.x - e.x, (a.y - Battle.CARD_H * 0.5) - e.y
                    if dx * dx + dy * dy <= 76 * 76 then self:DamageUnit(a, boomDmg, nil) end
                end
            end
        end
        -- 2★ 女巫·寒霜碎裂 / 4★ 霜箭魔导师：击杀减速目标触发冰爆传染
        if src and ((src.type == "mage" and (src.star or 1) >= 2) or src.type == "myth_frostbow") and not quiet and wasFrosted then
            self:Vfx("ice_nova", e.x, e.y, { scale = 0.9 })
            for _, o in ipairs(self.enemies) do
                if o ~= e and not o.dead then
                    local ox, oy = o.x - e.x, o.y - e.y
                    if ox * ox + oy * oy <= 58 * 58 then
                        o.slowT = math.max(o.slowT or 0, 1.5)
                        o.slowMul = math.min(o.slowMul or 1, 0.72)
                        self:DamageEnemy(o, dmg * 0.65, src, true)
                    end
                end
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
    if not u or u.dead then return end
    local def = Config.UNITS[u.type]
    local eb = equipBonuses(u)
    local innateThorns = (u.type == "myth_paladin" and ((u.shield or 0) > 0 and 0.70 or 0.45))
        or ((u.type == "shield" and (u.star or 1) >= 2 and (u.shield or 0) > 0) and 0.50 or (def and def.thorns or 0))
    local thornsTotal = innateThorns + (eb.thorns or 0)
    if attacker and not attacker.dead and thornsTotal > 0 then
        self:DamageEnemy(attacker, dmg * thornsTotal, u, true)
    end
    -- 2★ 圣盾·荆棘壁垒 / 4★ 圣殿神官 / 玄铁圣龟：受击为邻近或全队套护盾
    if (((u.type == "shield" and (u.star or 1) >= 2) or u.type == "myth_paladin") or eb.shieldPulse) and (u.shieldAuraCdT or 0) <= 0 and self.active then
        u.shieldAuraCdT = eb.shieldPulse and 1.8 or 1.5
        local fullTeam = (u.type == "myth_paladin" or eb.shieldPulse)
        local pct = (u.type == "myth_paladin" and 0.10) or (eb.shieldPulse and 0.06) or 0.08
        local maxR2 = fullTeam and 1e9 or (115 * 115)
        for _, a in ipairs(self.units) do
            if (fullTeam or a ~= u) and not a.dead then
                local dx, dy = a.x - u.x, a.y - u.y
                if dx * dx + dy * dy <= maxR2 then
                    grantShield(self, a, math.floor((a.maxHp or 1) * pct), math.floor((a.maxHp or 1) * 0.65), true)
                end
            end
        end
    end
    local totalRed = eb.dmgRed or 0
    if ((u.type == "sword" and (u.star or 1) >= 2) or u.type == "myth_shadowblade") and (u.maxHp or 0) > 0 then
        local miss = math.max(0, 1 - (u.hp or u.maxHp) / u.maxHp)
        totalRed = math.min(0.75, totalRed + miss * 0.40)
    end
    if attacker and (attacker.tauntWeak or 0) > 0 then
        dmg = dmg * (1 - attacker.tauntWeak)
    end
    if totalRed > 0 then
        dmg = dmg * (1 - totalRed)
    end
    if u.shield and u.shield > 0 then
        local absorbed = math.min(u.shield, dmg)
        u.shield = u.shield - absorbed
        dmg = dmg - absorbed
        if dmg <= 0 then
            u.flash = 0.08
            addMana(u, 8)
            return
        end
    end
    if (u.undyingT or 0) > 0 then
        u.hp = math.max(1, u.hp - dmg)
        u.flash = 0.08
        addMana(u, 10)
        return
    end
    u.hp = u.hp - dmg
    u.flash = 0.12
    addMana(u, 10)
    -- 2★ 铁壁圣匠·圣匠护体：前排跌破 50% 血立刻急救 20% 护盾
    if u.hp > 0 and (u.maxHp or 0) > 0 and u.hp < u.maxHp * 0.5 and (u.row == "front" or u.type == "minion") and (u.smithSaveCdT or 0) <= 0 and self.active then
        for _, sm in ipairs(self.units) do
            if not sm.dead and sm.type == "smith" and (sm.star or 1) >= 2 then
                u.smithSaveCdT = 4.0
                grantShield(self, u, math.floor(u.maxHp * 0.20), math.floor(u.maxHp * 0.70), true)
                self:Float(u.x, u.y - Battle.CARD_H * 0.7, "圣匠急救!", Config.FACES.smith and Config.FACES.smith.color or Config.PAL.good, 12)
                break
            end
        end
    end
    if u.hp <= 0 and (eb.undyingWave or 0) > 0 and not u.undyingUsed then
        u.undyingUsed = true
        u.undyingT = eb.undyingWave
        u.hp = 1
        self:Vfx("blood_burst", u.x, u.y - Battle.CARD_H * 0.5, { scale = 1.1 })
        self:Float(u.x, u.y - Battle.CARD_H * 0.75, "血熊不屈!", Config.MOUNTS.mount_bloodbear.col, 14)
        return
    end
    if u.hp <= 0 then
        u.hp = 0
        u.dead = true
        u.deadT = 0                                          -- 从这一刻开始翻面
        local cy = u.y - Battle.CARD_H * 0.5
        self:Burst(u.x, cy, 10, Config.PAL.textDim, 80, 2.5)
        self:Vfx("death_puff", u.x, cy, { scale = 0.8, silent = true })
        -- 2★ 唤灵·亡灵狂潮 / 4★ 炼狱炮匠：骸卫阵亡自爆 + 本波唤灵/骸卫攻速永久 +12%
        if u.type == "minion" and u.owner and ((u.owner.star or 1) >= 2 or u.owner.type == "myth_hellforge") then
            local mBlast = math.max(12, (u.maxHp or 40) * 0.45)
            self:Vfx("dark_hit", u.x, cy, { scale = 1.0 })
            self:Float(u.x, cy - 16, "亡灵爆裂!", Config.FACES.necro.color, 12)
            self.necroFrenzy = math.min(1.20, (self.necroFrenzy or 0) + 0.12)
            for _, e in ipairs(self.enemies) do
                if not e.dead and not e.flying then
                    local ex, ey = e.x - u.x, e.y - cy
                    if ex * ex + ey * ey <= 64 * 64 then self:DamageEnemy(e, mBlast, u.owner, true) end
                end
            end
        end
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
                if not e.dead and not e.flying then
                    local ex, ey = e.x - u.x, e.y - cy
                    if ex * ex + ey * ey <= 150 * 150 then
                        self:DamageEnemy(e, blastDmg, nil)
                    end
                end
            end
        end
    end
end
Battle.DamageUnit = damageUnit

local function forEachLivingAlly(self, fn)
    for _, m in ipairs(self.minions or {}) do
        if not m.dead then fn(m) end
    end
    for _, u in ipairs(self.units) do
        if not u.dead then fn(u) end
    end
end

local function getUnitTauntInfo(u)
    if not u then return 0, 0 end
    local def = Config.UNITS[u.type]
    local r = (def and def.taunt and (def.tauntR or 135)) or 0
    local weak = 0
    if u.promo and Config.PROMO_BY_ID and Config.PROMO_BY_ID[u.promo] then
        local pr = Config.PROMO_BY_ID[u.promo]
        if pr.tauntR ~= nil then r = pr.tauntR
        elseif pr.taunt and r == 0 then r = 120 end
        if pr.tauntWeak then weak = math.max(weak, pr.tauntWeak) end
    end
    for _, eid in ipairs(u.equips or {}) do
        local eq = Config.EQUIPS and Config.EQUIPS[eid]
        if eq and eq.tauntR and eq.tauntR > r then r = eq.tauntR end
    end
    if u.mount and Config.MOUNTS and Config.MOUNTS[u.mount] then
        local mt = Config.MOUNTS[u.mount]
        if mt.tauntR and mt.tauntR > r then r = mt.tauntR end
    end
    return r, weak
end
Battle.UnitTauntRadius = function(u)
    local r = getUnitTauntInfo(u)
    return r
end

local function isTauntUnit(u)
    return getUnitTauntInfo(u) > 0
end

local function allyDist(u, e)
    local uy = u.y - (u.type == "minion" and 16 or 24)
    local dx, dy = u.x - e.x, uy - e.y
    return math.sqrt(dx * dx + dy * dy)
end

local function pickBlocker(self, e)
    local ai = e.ai or (e.backlineDiver and "diver" or "patrol")
    -- 第一步：所有地面敌军先检测「嘲讽半径」强拉（掘地突袭仅限前排嘲讽拦截）
    local bestTaunt, bestTD, bestWeak = nil, 1e9, 0
    for _, u in ipairs(self.units) do
        if not u.dead and (ai ~= "diver" or u.row == "front") then
            local tr, tw = getUnitTauntInfo(u)
            if tr > 0 then
                local d = allyDist(u, e)
                if d <= tr and d < bestTD then
                    bestTaunt, bestTD, bestWeak = u, d, tw
                end
            end
        end
    end
    if ai ~= "diver" then
        for _, m in ipairs(self.minions or {}) do
            if not m.dead then
                local tr, tw = getUnitTauntInfo(m)
                if tr > 0 then
                    local d = allyDist(m, e)
                    if d <= tr and d < bestTD then
                        bestTaunt, bestTD, bestWeak = m, d, tw
                    end
                end
            end
        end
    end
    if bestTaunt then
        e.tauntWeak = bestWeak
        return bestTaunt
    end
    e.tauntWeak = 0

    -- 第二步：未被嘲讽时按怪物本性与警戒距离决断（攻城怪无视英雄直冲城墙，巡逻怪只打路过警戒圈内目标）
    local best, bestD = nil, 1e9
    if ai == "diver" then
        if e.y > Battle.FRONT_Y - 140 then
            for _, u in ipairs(self.units) do
                if not u.dead and u.row == "back" then
                    local d = allyDist(u, e)
                    if d < bestD then best, bestD = u, d end
                end
            end
            if best then return best end
            for _, u in ipairs(self.units) do
                if not u.dead and u.row == "front" then
                    local d = allyDist(u, e)
                    if d <= 85 and d < bestD then best, bestD = u, d end
                end
            end
        end
        return best
    end

    local aggroR = e.aggroR or (ai == "patrol" and 80 or 0)
    if aggroR <= 0 then return nil end

    for _, m in ipairs(self.minions or {}) do
        if not m.dead then
            local d = allyDist(m, e)
            if d <= aggroR and d < bestD then best, bestD = m, d end
        end
    end
    for _, u in ipairs(self.units) do
        if not u.dead then
            local d = allyDist(u, e)
            if d <= aggroR and d < bestD then best, bestD = u, d end
        end
    end
    return best
end

local function pickRangedAllyTarget(self, e)
    local bestTaunt, bestTD, bestWeak = nil, 1e9, 0
    local best, bestD = nil, 1e9
    forEachLivingAlly(self, function(u)
        local d = allyDist(u, e)
        if d <= e.range then
            local tr, tw = getUnitTauntInfo(u)
            if tr > 0 and d <= tr and d < bestTD then
                bestTaunt, bestTD, bestWeak = u, d, tw
            end
            if d < bestD then best, bestD = u, d end
        end
    end)
    if bestTaunt then
        e.tauntWeak = bestWeak
        return bestTaunt
    end
    e.tauntWeak = 0
    return best
end

local function nearestEnemy(self, u, range, preferLow, minY, allowAir)
    local best, bestV = nil, nil
    minY = minY or Battle.VISIBLE_Y
    for _, e in ipairs(self.enemies) do
        if not e.dead and e.y >= minY and (allowAir ~= false or not e.flying) then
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
    local def = u and u.type and Config.UNITS[u.type]
    local allowAir = def and def.leapHitsAir == true
    local best, bestScore = nil, -1e9
    for _, e in ipairs(self.enemies) do
        if not e.dead and e.y >= Battle.AGGRO_Y and (allowAir or not e.flying) then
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

local function spawnCryptMinion(self, star)
    if #(self.minions or {}) >= 16 then return end
    local cnt = 0
    for _, m in ipairs(self.minions or {}) do
        if not m.dead and m.fromCrypt then cnt = cnt + 1 end
    end
    local mx = math.max(32, math.min(Battle.W - 32, 72 + (cnt % 4) * 68))
    local my = Battle.FRONT_Y - 12
    local m = {
        type = "minion", star = star or 1, suit = "C", row = "front", slot = 1,
        fromCrypt = true, ownerSkillMul = 1,
        homeX = mx, homeY = my, x = mx, y = my,
        cdT = 0.35, atkAnim = 0, flash = 0, dead = false, hp = 1, maxHp = 1, shield = 0,
        buffT = 0, buffAtk = 0, buffSpd = 0,
    }
    local hp = unitStats(self, m)
    m.maxHp, m.hp = hp, hp
    if self.waveShield > 0 then m.shield = math.floor(hp * 0.25 * self.waveShield) end
    m.summonT = 0
    self.minions[#self.minions + 1] = m
    self:Vfx("summon_portal", m.x, m.y - 14, { scale = 0.72, ground = true })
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

local function hasLivingEnemy(self, allowFlying)
    for _, e in ipairs(self.enemies) do
        if not e.dead and (allowFlying or not e.flying) then return true end
    end
    return false
end

local function ultNeedsGround(t)
    return t == "sword" or t == "shield" or t == "cannon" or t == "myth_shadowblade" or t == "myth_hellforge"
end

local function castUltimate(self, u, isEcho)
    local ult = Config.HERO_ULTIMATES and Config.HERO_ULTIMATES[u.type]
    local t = u.type
    local allowAirUlt = not ultNeedsGround(t)
    if not ult or not hasLivingEnemy(self, allowAirUlt) then return false end
    local _, atk = unitStats(self, u)
    local eb = equipBonuses(u)
    local skillMul = 1 + (eb.skillPct or 0)
    local cy = u.y - Battle.CARD_H * 0.5
    if not isEcho then
        u.mana = 0
        u.ultFlash = 0.55
        u.ultCount = (u.ultCount or 0) + 1
        u.atkAnim = 0.25
        self:Float(u.x, u.y - Battle.CARD_H - 14, "必杀·" .. ult.name, Config.PAL.luck, 15)
        if self.game and self.game.Emit then self.game.Emit("combo") end
        if (eb.ultGold or 0) > 0 and self.game and self.game.AddGold then
            self.game.AddGold(eb.ultGold, u.x, cy - 10)
            self:Float(u.x, cy - 26, "+" .. eb.ultGold .. "G", Config.PAL.luck, 14)
        end
    end

    if t == "sword" then
        self:Vfx("slash_steel", u.x, cy, { scale = 1.8 })
        self:Particle("ring", u.x, cy, 0, 0, 0.4, 96, Config.FACES.sword.color)
        for _, e in ipairs(self.enemies) do
            if not e.dead and not e.flying then
                local dx, dy = e.x - u.x, e.y - cy
                if dx * dx + dy * dy <= 118 * 118 then self:DamageEnemy(e, atk * 2.2 * skillMul, u) end
            end
        end
        if u.hp < u.maxHp then
            local h = math.min(u.maxHp - u.hp, u.maxHp * 0.15)
            u.hp = u.hp + h
            if h >= 2 then self:Float(u.x, cy - 16, "+" .. math.floor(h + 0.5), Config.PAL.good, 12) end
        end
    elseif t == "shield" then
        self:Vfx("shield_bubble", u.x, cy, { scale = 1.6 })
        self:Particle("ring", u.x, cy, 0, 0, 0.45, 110, Config.FACES.shield.color)
        forEachLivingAlly(self, function(a)
            grantShield(self, a, math.floor((a.maxHp or 1) * 0.35 * skillMul), math.floor((a.maxHp or 1) * 0.70), true)
        end)
        for _, e in ipairs(self.enemies) do
            if not e.dead and not e.flying then
                local dx, dy = e.x - u.x, e.y - cy
                if dx * dx + dy * dy <= 135 * 135 then
                    e.freezeT = math.max(e.freezeT or 0, 1.8)
                    if not e.isBoss then e.y = math.max(30, e.y - 24) end
                end
            end
        end
    elseif t == "bow" then
        local alive = {}
        for _, e in ipairs(self.enemies) do
            if not e.dead and e.y >= Battle.VISIBLE_Y then alive[#alive + 1] = e end
        end
        if #alive == 0 then for _, e in ipairs(self.enemies) do if not e.dead then alive[#alive + 1] = e end end end
        for k = 1, 7 do
            local tgt = alive[((k - 1) % math.max(1, #alive)) + 1]
            if tgt then
                self:FireProjectile("arrow", u, tgt, atk * 1.1 * skillMul, { sx = u.x + (k - 4) * 5 })
            end
        end
    elseif t == "mage" then
        self:Vfx("ice_nova", Battle.W / 2, Battle.H * 0.42, { scale = 2.4 })
        self.flash, self.flashColor = 0.25, Config.FACES.mage.color
        for _, e in ipairs(self.enemies) do
            if not e.dead then
                e.freezeT = math.max(e.freezeT or 0, 2.0)
                e.slowT = math.max(e.slowT or 0, 3.0)
                e.slowMul = math.min(e.slowMul or 1, 0.65)
                self:DamageEnemy(e, atk * 1.8 * skillMul, u)
            end
        end
    elseif t == "assassin" then
        local best
        for _, e in ipairs(self.enemies) do
            if not e.dead and (not best or e.hp > best.hp) then best = e end
        end
        if best then
            local sx, sy = u.x, u.y
            u.x = math.max(24, math.min(Battle.W - 24, best.x))
            u.y = math.max(Battle.MELEE_MIN_Y - 42, math.min(Battle.BACK_Y, best.y + Battle.CARD_H * 0.52 + best.radius * 0.5))
            self:Particle("dash_trail", sx, sy, 0, 0, 0.3, 14, Config.FACES.assassin.color, u.x, u.y)
            for k = 1, 3 do
                self:Vfx("stab_shadow", best.x, best.y, { scale = 1.2, delay = (k - 1) * 0.08, silent = k > 1 })
                self:Vfx("crit_burst", best.x, best.y, { scale = 1.0, delay = (k - 1) * 0.08 + 0.03, silent = true })
                if not best.dead then self:DamageEnemy(best, atk * 1.6 * skillMul, u, false, true) end
            end
        end
    elseif t == "cannon" then
        local alive = {}
        for _, e in ipairs(self.enemies) do if not e.dead and not e.flying then alive[#alive + 1] = e end end
        for k = 1, 3 do
            local tgt = alive[((k - 1) % math.max(1, #alive)) + 1]
            if tgt then
                self:FireProjectile("cannon", u, tgt, atk * 1.8 * skillMul, {
                    sx = u.x + (k - 2) * 8, splash = 68, knockback = 28, hitScale = 1.4,
                })
            end
        end
    elseif t == "necro" then
        local def = Config.UNITS.necro
        local maxMinions = (def.maxMinions or 2) + math.max(0, (u.star or 1) - 1) + (eb.minionCap or 0)
        self:Vfx("summon_portal", u.x, cy, { scale = 1.4 })
        while countOwnerMinions(self, u) < maxMinions and #(self.minions or {}) < 16 do
            spawnMinion(self, u)
        end
        for _, m in ipairs(self.minions or {}) do
            if not m.dead then
                m.hp = m.maxHp
                m.buffT = math.max(m.buffT or 0, 4.0)
                m.buffAtk = math.max(m.buffAtk or 0, 0.45 * skillMul)
                m.buffSpd = math.max(m.buffSpd or 0, 0.45 * skillMul)
            end
        end
    elseif t == "priest" then
        self:Vfx("heal_burst", u.x, cy, { scale = 1.5 })
        forEachLivingAlly(self, function(a)
            local heal = math.floor((a.maxHp or 1) * 0.45 * skillMul)
            a.hp = math.min(a.maxHp, a.hp + heal)
            grantShield(self, a, math.floor((a.maxHp or 1) * 0.25 * skillMul), math.floor((a.maxHp or 1) * 0.60), true)
            self:Vfx("heal_burst", a.x, a.y - Battle.CARD_H * 0.5, { scale = 0.75, silent = true })
        end)
        local hits = 0
        for _, e in ipairs(self.enemies) do
            if not e.dead and hits < 3 then
                hits = hits + 1
                self:Vfx("lightning_strike", e.x, e.y - 26, { scale = 0.9, delay = (hits - 1) * 0.06, silent = hits > 1 })
                self:DamageEnemy(e, atk * 1.5 * skillMul, u)
            end
        end
    elseif t == "bard" then
        self:Vfx("buff_attack", u.x, cy, { scale = 1.6 })
        self:Particle("buff_ring", u.x, cy, 0, 0, 0.55, 160, Config.FACES.bard.color)
        forEachLivingAlly(self, function(a)
            a.buffT = math.max(a.buffT or 0, 4.0)
            a.buffAtk = math.max(a.buffAtk or 0, 0.50 * skillMul)
            a.buffSpd = math.max(a.buffSpd or 0, 0.50 * skillMul)
            if a ~= u and (a.star or 1) >= 3 then
                local dx, dy = a.x - u.x, a.y - u.y
                if dx * dx + dy * dy <= 190 * 190 then addMana(a, Config.ULT_MANA_MAX or 100) end
            end
        end)
    elseif t == "plague" then
        self:Vfx("poison_cloud", Battle.W * 0.5, 180, { scale = 1.9 })
        for _, e in ipairs(self.enemies) do
            if not e.dead then
                local rem = ((e.poisonT or 0) > 0 and e.poisonT * (e.poisonDps or 0) or 0)
                    + ((e.burnT or 0) > 0 and e.burnT * (e.burnDps or 0) or 0)
                e.poisonT = math.max(e.poisonT or 0, 5.0)
                e.poisonDps = math.max(e.poisonDps or 0, atk * 0.56 * skillMul)
                e.vulnPct = math.min(0.85, math.max(e.vulnPct or 0, 0.40))
                e.vulnT = math.max(e.vulnT or 0, 5.0)
                self:DamageEnemy(e, atk * 1.1 * skillMul + rem * 1.6, u, true)
            end
        end
    elseif t == "smith" then
        u.smithUltT = 4.0
        self:Vfx("shield_bubble", u.x, cy, { scale = 1.8 })
        self:Particle("buff_ring", u.x, cy, 0, 0, 0.55, 180, Config.FACES.smith.color)
        forEachLivingAlly(self, function(a)
            if a.row == "front" or a.type == "minion" then
                grantShield(self, a, math.floor((a.maxHp or 1) * 0.60 * skillMul), math.floor((a.maxHp or 1) * 0.90), true)
                self:Vfx("shield_bubble", a.x, a.y - Battle.CARD_H * 0.45, { scale = 0.7, silent = true })
            end
        end)
    elseif t == "oracle" then
        u.oracleUltT = 4.0
        self:Vfx("rune_circle", u.x, cy, { scale = 1.6 })
        local alive = {}
        for _, e in ipairs(self.enemies) do if not e.dead then alive[#alive + 1] = e end end
        table.sort(alive, function(a, b) return a.y > b.y end)
        for k = 1, 6 do
            local tgt = alive[((k - 1) % math.max(1, #alive)) + 1]
            if tgt and not tgt.dead then
                self:Vfx("lightning_strike", tgt.x, tgt.y - 22, { scale = 0.95, delay = (k - 1) * 0.05, silent = k > 1 })
                self:DamageEnemy(tgt, atk * 1.4 * skillMul, u, false, true)
            end
        end
    elseif t == "lich" then
        self:Vfx("ice_nova", Battle.W * 0.5, 185, { scale = 1.9 })
        for _, e in ipairs(self.enemies) do
            if not e.dead then
                e.freezeT = math.max(e.freezeT or 0, 2.2 + (eb.freezeDurBonus or 0))
                e.frostStacks = 0
                e.vulnPct = math.max(e.vulnPct or 0, 0.30)
                e.vulnT = math.max(e.vulnT or 0, 2.5)
                self:DamageEnemy(e, atk * 1.7 * skillMul, u, true)
            end
        end
    elseif t == "myth_paladin" then
        self:Vfx("shield_bubble", u.x, cy, { scale = 1.9 })
        self:Vfx("heal_burst", u.x, cy, { scale = 1.7 })
        self.flash, self.flashColor = 0.30, Config.PAL.luck
        forEachLivingAlly(self, function(a)
            a.hp = math.min(a.maxHp, a.hp + math.floor((a.maxHp or 1) * 0.45 * skillMul))
            grantShield(self, a, math.floor((a.maxHp or 1) * 0.50 * skillMul), math.floor((a.maxHp or 1) * 0.85), true)
        end)
        local hits = 0
        for _, e in ipairs(self.enemies) do
            if not e.dead and not e.flying then
                local dx, dy = e.x - u.x, e.y - cy
                if dx * dx + dy * dy <= 180 * 180 then
                    e.freezeT = math.max(e.freezeT or 0, 2.2)
                    if not e.isBoss then e.y = math.max(30, e.y - 28) end
                end
                if hits < 5 then
                    hits = hits + 1
                    self:Vfx("lightning_strike", e.x, e.y - 26, { scale = 1.0, delay = (hits - 1) * 0.06, silent = hits > 1 })
                    self:DamageEnemy(e, atk * 1.2 * skillMul, u)
                end
            end
        end
    elseif t == "myth_frostbow" then
        self:Vfx("ice_nova", Battle.W / 2, Battle.H * 0.42, { scale = 2.6 })
        self.flash, self.flashColor = 0.25, Config.FACES.myth_frostbow.color
        local alive = {}
        for _, e in ipairs(self.enemies) do
            if not e.dead then
                e.freezeT = math.max(e.freezeT or 0, 2.2)
                e.slowT = math.max(e.slowT or 0, 3.5)
                e.slowMul = math.min(e.slowMul or 1, 0.60)
                alive[#alive + 1] = e
            end
        end
        for k = 1, 10 do
            local tgt = alive[((k - 1) % math.max(1, #alive)) + 1]
            if tgt then
                self:FireProjectile("arrow", u, tgt, atk * 1.35 * skillMul, {
                    sx = u.x + (k - 5.5) * 4, splash = 50, slowT = 2.0, slowMul = 0.60,
                })
            end
        end
    elseif t == "myth_shadowblade" then
        local alive = {}
        for _, e in ipairs(self.enemies) do if not e.dead and not e.flying then alive[#alive + 1] = e end end
        table.sort(alive, function(a, b2) return a.hp > b2.hp end)
        for k = 1, 5 do
            local tgt = alive[((k - 1) % math.max(1, #alive)) + 1]
            if tgt and not tgt.dead then
                local sx, sy = u.x, u.y
                u.x = math.max(24, math.min(Battle.W - 24, tgt.x))
                u.y = math.max(Battle.MELEE_MIN_Y - 42, math.min(Battle.BACK_Y, tgt.y + Battle.CARD_H * 0.52 + tgt.radius * 0.5))
                self:Particle("dash_trail", sx, sy, 0, 0, 0.25, 14, Config.FACES.myth_shadowblade.color, u.x, u.y)
                self:Vfx("stab_shadow", tgt.x, tgt.y, { scale = 1.25, delay = (k - 1) * 0.06, silent = k > 1 })
                self:Vfx("crit_burst", tgt.x, tgt.y, { scale = 1.05, delay = (k - 1) * 0.06 + 0.02, silent = true })
                self:DamageEnemy(tgt, atk * 2.0 * skillMul, u, false, true)
                for _, o in ipairs(self.enemies) do
                    if o ~= tgt and not o.dead and not o.flying then
                        local ox, oy = o.x - tgt.x, o.y - tgt.y
                        if ox * ox + oy * oy <= 52 * 52 then self:DamageEnemy(o, atk * 1.2 * skillMul, u, true) end
                    end
                end
            end
        end
        if u.hp < u.maxHp then
            local h = math.min(u.maxHp - u.hp, u.maxHp * 0.15)
            u.hp = u.hp + h
            if h >= 2 then self:Float(u.x, cy - 16, "+" .. math.floor(h + 0.5), Config.PAL.good, 12) end
        end
    elseif t == "myth_hellforge" then
        local def = Config.UNITS.myth_hellforge
        local maxMinions = (def.maxMinions or 4) + 2 + (eb.minionCap or 0)
        self:Vfx("summon_portal", u.x, cy, { scale = 1.5 })
        while countOwnerMinions(self, u) < maxMinions and #(self.minions or {}) < 16 do
            local before = #(self.minions or {})
            spawnMinion(self, u)
            if #(self.minions or {}) <= before then break end
        end
        for _, m in ipairs(self.minions or {}) do
            if not m.dead then
                m.hp = m.maxHp
                m.buffT = math.max(m.buffT or 0, 5.0)
                m.buffAtk = math.max(m.buffAtk or 0, 0.60 * skillMul)
                m.buffSpd = math.max(m.buffSpd or 0, 0.60 * skillMul)
            end
        end
        local alive = {}
        for _, e in ipairs(self.enemies) do if not e.dead and not e.flying then alive[#alive + 1] = e end end
        for k = 1, 4 do
            local tgt = alive[((k - 1) % math.max(1, #alive)) + 1]
            if tgt then
                self:FireProjectile("cannon", u, tgt, atk * 2.2 * skillMul, {
                    sx = u.x + (k - 2.5) * 7, splash = 76, knockback = 30, hitScale = 1.5,
                })
            end
        end
    end
    if not isEcho and eb.doubleUlt and hasLivingEnemy(self, allowAirUlt) then
        u.ultCount = (u.ultCount or 0) + 1
        self:Float(u.x, u.y - Battle.CARD_H - 28, "时停连放!", Config.PAL.luck, 14)
        castUltimate(self, u, true)
    end
    return true
end

local function updateAllyUnit(self, u, dt)
    if u.flash > 0 then u.flash = u.flash - dt end
    if u.atkAnim > 0 then u.atkAnim = u.atkAnim - dt end
    if u.buffT and u.buffT > 0 then u.buffT = math.max(0, u.buffT - dt) end
    if u.ultFlash and u.ultFlash > 0 then u.ultFlash = math.max(0, u.ultFlash - dt) end
    if u.smiteCdT and u.smiteCdT > 0 then u.smiteCdT = math.max(0, u.smiteCdT - dt) end
    if u.shieldAuraCdT and u.shieldAuraCdT > 0 then u.shieldAuraCdT = math.max(0, u.shieldAuraCdT - dt) end
    if u.smithSaveCdT and u.smithSaveCdT > 0 then u.smithSaveCdT = math.max(0, u.smithSaveCdT - dt) end
    if u.starFollowCd and u.starFollowCd > 0 then u.starFollowCd = math.max(0, u.starFollowCd - dt) end
    if u.smithUltT and u.smithUltT > 0 then u.smithUltT = math.max(0, u.smithUltT - dt) end
    if u.oracleUltT and u.oracleUltT > 0 then u.oracleUltT = math.max(0, u.oracleUltT - dt) end
    if u.undyingT and u.undyingT > 0 then u.undyingT = math.max(0, u.undyingT - dt) end
    u.summonT = (u.summonT or 0) + dt
    if u.dead then
        u.deadT = (u.deadT or 0) + dt
        return
    end

    local def = Config.UNITS[u.type]
    local eb = equipBonuses(u)
    local spd = unitSpeedMul(self, u)
    if self.active and u.mountChargePending and hasLivingEnemy(self, true) then
        u.mountChargePending = false
        local _, atk = unitStats(self, u)
        self:Vfx("shockwave_ring", u.x, u.y - Battle.CARD_H * 0.5, { scale = 1.25 })
        self:Float(u.x, u.y - Battle.CARD_H - 12, "战马冲锋!", Config.PAL.luck, 13)
        local hits = 0
        for _, e in ipairs(self.enemies) do
            if not e.dead and hits < 5 then
                hits = hits + 1
                if not e.isBoss then e.y = math.max(20, e.y - 32) end
                self:DamageEnemy(e, atk * 1.6, u)
            end
        end
    end
    if self.active and eb.windGust then
        u.mountGustT = (u.mountGustT or 0) - dt
        if u.mountGustT <= 0 and hasLivingEnemy(self, true) then
            u.mountGustT = 5.0
            self:Vfx("wind_blades", u.x, u.y - Battle.CARD_H * 0.5, { scale = 1.1 })
            self:Float(u.x, u.y - Battle.CARD_H - 12, "狮鹫飓风!", Config.MOUNTS.mount_griffin.col, 13)
            grantShield(self, u, math.floor((u.maxHp or 1) * 0.15), math.floor((u.maxHp or 1) * 0.65), true)
            for _, e in ipairs(self.enemies) do
                if not e.dead and not e.isBoss then
                    local dx, dy = e.x - u.x, e.y - (u.y - Battle.CARD_H * 0.5)
                    if dx * dx + dy * dy <= 185 * 185 then e.y = math.max(20, e.y - 26) end
                end
            end
        end
    end
    if self.active and (u.star or 1) >= 3 and not def.isMinion
        and (u.mana or 0) >= (Config.ULT_MANA_MAX or 100) and hasLivingEnemy(self, not ultNeedsGround(u.type)) then
        castUltimate(self, u)
    end
    if hasSuit(u, "H") and u.hp < u.maxHp then
        u.hp = math.min(u.maxHp, u.hp + u.maxHp * Config.SUIT_REGEN * suitMulFor("H") * dt)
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
                addMana(u, 18 + (eb.manaBonus or 0))
                self:Float(leapTarget.x, leapTarget.y - 16, "暴击!", (Config.FACES[u.type] or Config.FACES.assassin).color, 13)
                return
            end
        end

        local chaseTarget = nearestEnemy(self, u, def.aggroRange or 165, false, Battle.AGGRO_Y, canUnitHitAir(u))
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

    -- 唤灵召唤（2★/3★/4★ 炼狱炮匠均持续召唤，奥术法典强化召唤体属性）
    if (def.kind == "summon" or u.type == "myth_hellforge") and self.active then
        u.summonCdT = (u.summonCdT or 0) - dt * spd
        if u.summonCdT <= 0 then
            local maxMinions = (def.maxMinions or 2) + ((u.type == "myth_hellforge") and 0 or math.max(0, (u.star or 1) - 1)) + (eb.minionCap or 0)
            if countOwnerMinions(self, u) < maxMinions and #(self.minions or {}) < 18 then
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
                    if (u.star or 1) >= 2 and a ~= u then addMana(a, 35) end
                    if a ~= u then
                        self:Vfx((pre and pre.cast) or "buff_speed", a.x, a.y - Battle.CARD_H * 0.45, { scale = 0.6, follow = a, offY = -Battle.CARD_H * 0.45, silent = true })
                    end
                end
            end)
            addMana(u, 24 + (eb.manaBonus or 0))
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
                    grantShield(self, hurt, math.floor(over * 0.8), cap, true)
                    self:Vfx((pre and pre.shield) or "shield_bubble", hurt.x, hurt.y - Battle.CARD_H * 0.5, { scale = 0.85, follow = hurt, offY = -Battle.CARD_H * 0.5, delay = 0.1 })
                end
                addMana(u, 24 + (eb.manaBonus or 0))
                self:Particle("heal_beam", u.x, u.y - Battle.CARD_H * 0.65, 0, 0, 0.32, 4, Config.PAL.good, hurt.x, hurt.y - Battle.CARD_H * 0.5)
                self:Vfx((pre and pre.skill) or "heal_burst", hurt.x, hurt.y - Battle.CARD_H * 0.5, { scale = 0.9, follow = hurt, offY = -Battle.CARD_H * 0.5 })
                self:Float(hurt.x, hurt.y - Battle.CARD_H * 0.6, "+" .. math.floor(heal + 0.5), Config.PAL.good, 13)
                return
            end
        elseif def.kind == "smith_aura" then
            local lowFront, lowScore = nil, 1e9
            forEachLivingAlly(self, function(a)
                if a.row == "front" or a.type == "minion" then
                    local score = (a.hp + (a.shield or 0)) / math.max(1, a.maxHp or 1)
                    if score < lowScore then lowFront, lowScore = a, score end
                end
            end)
            if lowFront then
                local mul = Config.STAR_MUL[u.star or 1] or 1
                local shAmt = (def.shieldAmt or 24) * mul * (1 + (eb.skillPct or 0))
                grantShield(self, lowFront, math.floor(shAmt + 0.5), math.floor((lowFront.maxHp or 1) * 0.70), true)
                self:Vfx("shield_bubble", lowFront.x, lowFront.y - Battle.CARD_H * 0.45, { scale = 0.65, silent = true })
                self:Float(lowFront.x, lowFront.y - Battle.CARD_H * 0.65, "+" .. math.floor(shAmt + 0.5) .. "盾", Config.FACES.smith.color, 11)
            end
        end

        local effRange = (def.range or 0) + (u.backRangeAura or 0)
        local target = nearestEnemy(self, u, effRange, not isMeleeKind(def.kind), Battle.VISIBLE_Y, canUnitHitAir(u))
        if target then
            u.cdT = def.cd
            u.atkAnim = 0.2
            u.actCount = (u.actCount or 0) + 1
            addMana(u, (def.cd >= 1.2 and 24 or 18) + (eb.manaBonus or 0))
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
                            if not e.dead and not e.flying and e ~= target and hitExtra < maxExtra then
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
                    if u.type == "myth_shadowblade" and (def.cleaveR or 0) > 0 then
                        local hitExtra = 0
                        for _, e in ipairs(self.enemies) do
                            if not e.dead and not e.flying and e ~= target and hitExtra < 4 then
                                local ex, ey = e.x - target.x, e.y - target.y
                                if ex * ex + ey * ey <= (def.cleaveR + e.radius) ^ 2 then
                                    hitExtra = hitExtra + 1
                                    self:DamageEnemy(e, atk * 0.65 * dmgScale, u)
                                end
                            end
                        end
                    end
                else
                    local pKind = ((def.kind == "heal" or def.kind == "smith_aura") and "holy_bolt")
                        or (def.kind == "buff" and "music_note")
                        or (def.kind == "summon" and "dark_bolt")
                        or (def.kind == "star_command" and "arrow")
                        or (def.kind == "frost_nova" and "orb")
                        or def.kind
                    self:FireProjectile(pKind, u, target, atk * dmgScale, {
                        sx = u.x + (sIdx == 2 and 8 or 0),
                        splash = def.splash, slowT = def.slowT, slowMul = def.slowMul, knockback = def.knockback,
                    })
                end
            end
        elseif def.kind == "smith_aura" then
            u.cdT = def.cd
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
    -- 光环攻速与前后排定向光环（圣匠护前排 / 星陨督后排 / 圣壁祭坛 / 鹰眼高台）：零每帧表分配
    local frontRedSum, frontAtkSum, backAtkSum, backCritSum, backSpdSum, backRangeSum = 0, 0, 0, 0, 0, 0
    for _, src in ipairs(self.units) do
        if not src.dead then
            if src.type == "smith" then
                local st = src.star or 1
                local pr = src.promo and Config.PROMO_BY_ID[src.promo]
                frontRedSum = frontRedSum + ((st >= 3 and 0.38) or (st == 2 and 0.28) or 0.18) + ((pr and pr.frontRedBonus) or 0)
                if (src.smithUltT or 0) > 0 then frontRedSum = frontRedSum + 0.25 end
                if st >= 2 then frontAtkSum = frontAtkSum + 0.18 end
                if pr and pr.frontAtkBonus then frontAtkSum = frontAtkSum + pr.frontAtkBonus end
            elseif src.type == "oracle" then
                local st = src.star or 1
                local pr = src.promo and Config.PROMO_BY_ID[src.promo]
                backAtkSum = backAtkSum + ((st >= 3 and 0.50) or (st == 2 and 0.38) or 0.25) + ((pr and pr.backAtkBonus) or 0)
                backCritSum = backCritSum + ((st >= 3 and 0.30) or (st == 2 and 0.22) or 0.15) + ((pr and pr.backCritBonus) or 0)
                if st >= 2 then
                    backSpdSum = backSpdSum + 0.15
                    backRangeSum = backRangeSum + 35
                end
                if (src.oracleUltT or 0) > 0 then
                    backCritSum = backCritSum + 0.70
                    backSpdSum = backSpdSum + 0.35
                end
            end
        end
    end
    local aegisField = self:GetField("aegis_sanctum")
    if aegisField then
        frontRedSum = frontRedSum + Config.FIELDS.aegis_sanctum.frontRed * fieldLevelScale(aegisField.level)
    end
    local perchField = self:GetField("sniper_perch")
    if perchField then
        backAtkSum = backAtkSum + Config.FIELDS.sniper_perch.backAtk * fieldLevelScale(perchField.level)
        backRangeSum = backRangeSum + Config.FIELDS.sniper_perch.backRange
    end

    for _, u in ipairs(self.units) do
        u.auraSpdBonus = 0
        if u.row == "front" then
            u.frontRedAura, u.frontAtkAura = frontRedSum, frontAtkSum
            u.backAtkAura, u.backCritAura, u.backSpdAura, u.backRangeAura = 0, 0, 0, 0
        else
            u.frontRedAura, u.frontAtkAura = 0, 0
            u.backAtkAura, u.backCritAura, u.backSpdAura, u.backRangeAura = backAtkSum, backCritSum, backSpdSum, backRangeSum
        end
    end
    for _, m in ipairs(self.minions or {}) do
        m.frontRedAura, m.frontAtkAura = frontRedSum, frontAtkSum
        m.backAtkAura, m.backCritAura, m.backSpdAura, m.backRangeAura = 0, 0, 0, 0
    end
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
    local venom = self:GetField("venom_mire")
    local venomMul = venom and math.max(0.45, 1 - (1 - Config.FIELDS.venom_mire.slowMul) * fieldLevelScale(venom.level)) or 1
    local venomDps = venom and (Config.FIELDS.venom_mire.dps * fieldLevelScale(venom.level)) or 0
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
        elseif self.active and f.type == "aegis_sanctum" then
            f.cdT = (f.cdT or 0) - dt
            if f.cdT <= 0 then
                local def = Config.FIELDS.aegis_sanctum
                local pct = def.shieldPct * fieldLevelScale(f.level)
                f.cdT = def.shieldCd or 4.5
                f.anim = 0.35
                forEachLivingAlly(self, function(a)
                    if a.row == "front" or a.type == "minion" then
                        grantShield(self, a, math.floor((a.maxHp or 1) * pct), math.floor((a.maxHp or 1) * 0.70), true)
                    end
                end)
            end
        elseif self.active and f.type == "storm_altar" then
            f.cdT = (f.cdT or 0) - dt
            if f.cdT <= 0 then
                local def = Config.FIELDS.storm_altar
                local target = nearestEnemy(self, { x = Battle.W * 0.5, y = Battle.BACK_Y }, 400, true, 10, true)
                if target then
                    local scale = fieldLevelScale(f.level)
                    f.cdT = def.cd or 3.2
                    f.anim = 0.35
                    triggerChainLightning(self, target, def.dmg * scale, def.chains + (math.min(3, f.level or 1) >= 3 and 1 or 0), nil, def.vulnPct or 0.20, false)
                else
                    f.cdT = 0.3
                end
            end
        elseif self.active and f.type == "crypt_altar" then
            f.cdT = (f.cdT or 0) - dt
            if f.cdT <= 0 then
                local def = Config.FIELDS.crypt_altar
                local cap = (def.maxExtra or 2) * math.min(2, f.level or 1)
                local cnt = 0
                for _, m in ipairs(self.minions or {}) do if not m.dead and m.fromCrypt then cnt = cnt + 1 end end
                if cnt < cap then
                    spawnCryptMinion(self, math.min(3, math.max(1, math.floor((self.wave + 1) / 3))))
                    f.anim = 0.35
                end
                f.cdT = def.minionCd or 6.5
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
            if e.vulnT and e.vulnT > 0 then
                e.vulnT = e.vulnT - dt
                if e.vulnT <= 0 then e.vulnPct = 0 end
            end
            if e.poisonT > 0 then
                e.poisonT = e.poisonT - dt
                self:DamageEnemy(e, e.poisonDps * dt, nil, true)
            end
            if not e.dead and e.burnT and e.burnT > 0 then
                e.burnT = e.burnT - dt
                self:DamageEnemy(e, (e.burnDps or 0) * dt, nil, true)
            end
            if frost and not e.dead and e.y >= 75 and e.y <= 265 then
                self:DamageEnemy(e, frostDps * dt, nil, true)
            end
            if venom and not e.dead and e.y >= 80 and e.y <= 265 then
                e.poisonT = math.max(e.poisonT or 0, 1.5)
                e.poisonDps = math.max(e.poisonDps or 0, venomDps)
                e.vulnPct = math.max(e.vulnPct or 0, Config.FIELDS.venom_mire.vulnPct or 0.15)
                e.vulnT = math.max(e.vulnT or 0, 0.5)
                self:DamageEnemy(e, venomDps * dt, nil, true)
            end
            if not e.dead then
                if e.freezeT and e.freezeT > 0 then
                    e.freezeT = math.max(0, e.freezeT - dt)
                else
                    local curSpd = e.spd
                        * ((frost and e.y >= 75 and e.y <= 265) and frostMul or 1)
                        * ((venom and e.y >= 80 and e.y <= 265) and venomMul or 1)
                        * (e.slowMul or 1)
                    local rangedTarget = e.ranged and e.y >= Battle.ENGAGE_Y and pickRangedAllyTarget(self, e) or nil
                    local blocker = (not e.flying) and (not e.ranged) and e.y > 40 and pickBlocker(self, e) or nil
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
                        if not e.dead and (not e.flying or (p.src and canUnitHitAir(p.src))) then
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
