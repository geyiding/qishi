-- Game.lua
-- 状态机：
--   title（标题主页）→ prep（备战：每波抓一把丢；教学关沿用三把固定脚本）→ battle（自动战斗）→ reward（进货三选一 / 精简卡组）→ prep …
--   城墙归零 → over；打完第 RUN_WAVES 波 → win
-- 扩展玩法：Boss 厄运诅咒（骷髅牌 / 厄运黑骰）+ 金币净化、精简删件、传奇硬币图鉴、棋子外观、自动战斗与二倍速、3步引导。

local Config = require("game/Config")
local Combo = require("game/Combo")
local Tray = require("game/Tray")
local Battle = require("game/Battle")
local TutorialScript = require("data/TutorialScript")

local Game = {}

-- 牌桌上的气泡时间（v3 起骰子不再连线配对、牌上不再挂兵数角标，只保留诅咒物提示）
local RESOLVE_AT = { coins = 0.0, pair = 1e9 }
Game.RESOLVE_AT = RESOLVE_AT

-- 结算弹窗节奏（秒）：牌 → 骰 → 奖励明细 → 抽数 → 老虎机 → 硬币 → 完整总览 → 召唤
local REVEAL = {
    cardStep = 0.24,  cardHold = 0.65,
    dieStep = 0.24,   dieHold = 0.55,
    lineStep = 0.65,  totalHold = 1.25,
    spinFirst = 0.50, spinMin = 0.22, spinMax = 0.65, spinBudget = 3.0, slotTail = 0.50,
    emptySlot = 1.4,
    coinStep = 0.90,
    summonHold = 2.8,
    autoRate = 1.8,   -- 自动模式下弹窗播放更快
}
Game.REVEAL = REVEAL

local function copyItem(it)
    local t = {}
    for k, v in pairs(it) do t[k] = v end
    return t
end

local function defaultMeta()
    local unlocked = {}
    for k, def in pairs(Config.COINS) do
        if def.starter then unlocked[k] = true end
    end
    return {
        best = 0,
        runsPlayed = 0,
        runsWon = 0,
        medals = 0,
        unlockedCoins = unlocked,
        discoveredCoins = { copper = true, lucky = true },
        coinCounts = {},
        unlockedSkins = { classic = true },
        activeSkin = "classic",
        tutorialDone = false,
        tutorialRewardClaimed = false,
        redeemedCodes = {},
        seenUpdateNoteId = "",
    }
end

function Game.Init()
    Game.tray = Tray.New()
    Game.battle = Battle.New(Game)
    Game.listeners = Game.listeners or {}
    Game.meta = defaultMeta()
    Game.best = 0
    Game.clock = 0
    Game.speed = 1
    Game.autoMode = false
    Game.isTutorial = false
    Game.tutorialStep = 0
    Game.tutorialWaitingResolve = false
    Game.toastMsg = nil
    Game.toastGood = true
    Game.Reset()
end

function Game.ResetAllProgress()
    Game.meta = defaultMeta()
    Game.best = 0
    Game.clock = 0
    Game.speed = 1
    Game.autoMode = false
    Game.isTutorial = false
    Game.tutorialStep = 0
    Game.tutorialWaitingResolve = false
    Game.Reset({ title = true })
    Game.ShowToast("游戏进度已全部重置", true)
end

function Game.Emit(evt, a, b)
    local fn = Game.listeners[evt]
    if fn then fn(a, b) end
end

function Game.ShowToast(msg, good)
    Game.toastMsg = msg
    Game.toastGood = good ~= false
    Game.Emit("toast", msg, good ~= false)
end

function Game.Reset(opts)
    opts = opts or {}
    local startTut = (not opts.title) and (opts.tutorial == true or (not opts.skipTutorial and not Game.meta.tutorialDone))
    Game.state = opts.title and "title" or "prep"
    Game.isTutorial = startTut
    Game.tutorialWaitingResolve = false
    Game.paused = false
    Game.gold = 0
    Game.wave = startTut and 0 or 1
    Game.bag = {}
    for i, it in ipairs(Config.START_BAG) do Game.bag[i] = copyItem(it) end
    Game.handSize = Config.HAND_SIZE
    Game.throwsLeft = startTut and Config.TUTORIAL_THROWS or Config.THROWS_PER_WAVE
    Game.raises = 0
    Game.purifyCount = 0
    Game.luck = 0
    Game.lastRunMedals = 0
    Game.outcome = nil
    Game.resolveT = -1
    Game.revealConfirmed = false
    Game.revealAutoWait = 0
    Game.pendingPostResolve = false
    Game.applied = {}
    Game.autoStartT = -1
    Game.autoThrowT = 0.6
    Game.summonQ, Game.summonIdx, Game.summonT = {}, 1, 0
    Game.rewardOptions = {}
    Game.rewardRerolls = 0
    Game.shopItems = {}
    Game.shopRefreshes = 0
    Game.shopDeletes = 0
    Game.equipInventory = {}
    Game.mountInventory = {}
    Game.mysteryBoxes = 0
    Game.boxBuys = 0
    Game.lastBoxPrize = nil
    Game.endless = false
    Game.canContinueEndless = false
    Game.pendingPromos = {}
    Game.pendingImprint = nil
    Game.absorbDonor = nil
    Game.battle:Reset()
    Game.battle.wave = Game.wave
    Game.tray.count = 0
    Game.tray.rolling = false
    if startTut then
        Game.autoMode = false
        Game.tutorialStep = 1
    else
        Game.tutorialStep = 0
    end
    Game.dirty = true
    Game.Emit("state")
end

function Game.EnterTitle()
    Game.state = "title"
    Game.paused = false
    Game.dirty = true
    Game.Emit("state")
end

function Game.StartNewRun(opts)
    opts = opts or {}
    Game.Reset({ title = false, tutorial = opts.tutorial, skipTutorial = opts.skipTutorial })
end

function Game.StartTutorial()
    Game.Reset({ title = false, tutorial = true })
end

function Game.ContinueOrStartRun()
    if Game.state == "title" then
        if Game.HasActiveRun() then
            if Game.canContinueEndless and not Game.endless then
                Game.state = "win"
            else
                Game.state = Game.battle.active and "battle"
                    or (#Game.rewardOptions > 0 and "reward"
                    or (#(Game.shopItems or {}) > 0 and "shop" or "prep"))
            end
            Game.paused = false
            Game.dirty = true
            Game.Emit("state")
        else
            Game.StartNewRun()
        end
    end
end

function Game.HasActiveRun()
    if Game.isTutorial or Game.state == "over" or (Game.state == "win" and not Game.canContinueEndless) then return false end
    return Game.endless or Game.wave > 1 or Game.gold > 0 or #Game.battle.units > 0 or Game.throwsLeft < Config.THROWS_PER_WAVE or #Game.rewardOptions > 0 or #(Game.shopItems or {}) > 0
end

function Game.MarkDirty() Game.dirty = true end

function Game.AddGold(n, x, y)
    Game.gold = math.max(0, Game.gold + n)
    if x and n > 0 then Game.battle:Particle("coin", x, y, 0, -60, 0.6, 5, Config.PAL.luck) end
    Game.dirty = true
end

function Game.AdvanceTutorial()
    if not Game.isTutorial then return false end
    if Game.tutorialStep == 2 then
        Game.tutorialStep = 3
        Game.dirty = true
        return true
    elseif Game.tutorialStep == 4 then
        Game.tutorialStep = 5
        Game.dirty = true
        return true
    elseif Game.tutorialStep == 8 then
        return Game.FinishTutorial()
    end
    return false
end

function Game.FinishTutorial()
    Game.meta.tutorialDone = true
    if not Game.meta.tutorialRewardClaimed then
        Game.meta.tutorialRewardClaimed = true
        Game.meta.medals = (Game.meta.medals or 0) + 10
        Game.ShowToast("教学通关！获得 10 枚幸运徽章", true)
    end
    Game.Reset({ title = false, skipTutorial = true })
    Game.Emit("save")
    return true
end

function Game.SkipTutorial()
    Game.meta.tutorialDone = true
    if Game.isTutorial then
        Game.Reset({ title = false, skipTutorial = true })
    else
        Game.tutorialStep = 0
        Game.dirty = true
    end
    Game.Emit("save")
end

function Game.ToggleSpeed()
    Game.speed = (Game.speed == 1) and 2 or 1
    Game.dirty = true
    return Game.speed
end

function Game.ToggleAuto()
    Game.autoMode = not Game.autoMode
    Game.autoThrowT = 0.25
    Game.dirty = true
    return Game.autoMode
end

---------------------------------------------------------------------------
-- 抓一把 / 增援 / 净化 / 精简
---------------------------------------------------------------------------
function Game.Busy()
    return Game.tray.rolling or Game.resolveT >= 0
        or (Game.summonIdx <= #(Game.summonQ or {}))
        or (Game.battle and Game.battle.HasPendingMerge and Game.battle:HasPendingMerge())
end

function Game.CanThrow()
    if Game.isTutorial then
        local st = TutorialScript.GetStep(Game.tutorialStep)
        if not st or st.mode ~= "wait_throw" or Game.tutorialWaitingResolve then return false end
    end
    return Game.state == "prep" and not Game.paused and Game.throwsLeft >= 1 and not Game.Busy()
end

function Game.Throw()
    if not Game.CanThrow() then return false end
    Game.throwsLeft = Game.throwsLeft - 1
    Game.autoStartT = -1

    local hand, heads = nil, {}
    if Game.isTutorial then
        local st = TutorialScript.GetStep(Game.tutorialStep)
        hand = {}
        for i, it in ipairs(st.hand) do hand[i] = copyItem(it) end
        for i, it in ipairs(hand) do
            if it.kind == "coin" then
                heads[i] = (st.coinHeads and st.coinHeads[i]) ~= false
            end
        end
        Game.tray:Throw(hand, heads)
        for i, pip in pairs(st.rigDice or {}) do
            local o = Game.tray.items[i]
            if o and o.kind == "die" then o.rigTo = pip end
        end
        Game.lucky = false
        Game.tutorialWaitingResolve = true
    else
        hand = Combo.Grab(Game.bag, Game.handSize)
        for i, it in ipairs(hand) do
            if it.kind == "coin" then
                local def = Config.COINS[it.type]
                heads[i] = (def and def.alwaysHeads) or math.random() < 0.5
                Game.meta.discoveredCoins[it.type] = true
                Game.meta.coinCounts[it.type] = (Game.meta.coinCounts[it.type] or 0) + 1
            end
        end
        Game.tray:Throw(hand, heads)
        if Game.luck >= Config.LUCK_MAX then
            local riggedDie = false
            for i = 1, Game.tray.count do
                local o = Game.tray.items[i]
                local def = Config.DICE_TYPES[o.src and o.src.type or "normal"]
                if o.kind == "die" and not (def and def.curse) then
                    o.rigTo = 6
                    riggedDie = true
                end
            end
            Game.lucky = riggedDie
            if riggedDie then Game.luck = 0 end
        else
            Game.lucky = false
        end
    end

    Game.Emit("throw")
    Game.dirty = true
    return true
end

function Game.RaiseCost()
    return Config.RAISE_COST + Game.raises * Config.RAISE_STEP
end

function Game.CanRaise()
    return false
end

function Game.Raise()
    return false
end

function Game.PurifyCost()
    return Config.PURIFY_COST + Game.purifyCount * Config.PURIFY_STEP
end

function Game.CountCurses()
    local n = 0
    for _, it in ipairs(Game.bag) do
        if Combo.IsCurseItem(it) then n = n + 1 end
    end
    return n
end

function Game.PurifyItem(bagIdx)
    if Game.state ~= "prep" then return false, "仅可在备战阶段净化" end
    local it = Game.bag[bagIdx]
    if not it or not Combo.IsCurseItem(it) then return false, "请选择诅咒牌或厄运黑骰" end
    local cost = Game.PurifyCost()
    if Game.gold < cost then return false, "金币不足" end
    Game.gold = Game.gold - cost
    Game.purifyCount = Game.purifyCount + 1
    table.remove(Game.bag, bagIdx)
    Game.dirty = true
    Game.Emit("purify")
    Game.ShowToast("已净化厄运物品", true)
    return true
end

function Game.CanRemoveFromBag(bagIdx)
    local it = Game.bag[bagIdx]
    if not it then return false, "无效物品" end
    local cards, dice = 0, 0
    for i, b in ipairs(Game.bag) do
        if i ~= bagIdx and not Combo.IsCurseItem(b) then
            if b.kind == "card" then
                local rk = b.rank and Config.RANKS and Config.RANKS[b.rank]
                if rk and rk.unit then cards = cards + 1 end
            elseif b.kind == "die" then dice = dice + 1 end
        end
    end
    if cards < 2 then return false, "至少保留 2 张英雄牌" end
    if dice < 1 then return false, "至少保留 1 颗正常骰" end
    return true
end

function Game.ShopDeleteCost()
    return (Config.SHOP_DELETE_COST or 8) + (Game.shopDeletes or 0) * (Config.SHOP_DELETE_STEP or 4)
end

function Game.CanShopDelete(bagIdx)
    if Game.state ~= "shop" then return false, "仅在战间商店可删卡" end
    if bagIdx then
        local ok, reason = Game.CanRemoveFromBag(bagIdx)
        if not ok then return false, reason end
    end
    if Game.gold < Game.ShopDeleteCost() then return false, "金币不足" end
    return true
end

function Game.ShopRemoveBagItem(bagIdx)
    local ok, reason = Game.CanShopDelete(bagIdx)
    if not ok then return false, reason end
    local cost = Game.ShopDeleteCost()
    Game.gold = Game.gold - cost
    Game.shopDeletes = (Game.shopDeletes or 0) + 1
    table.remove(Game.bag, bagIdx)
    Game.dirty = true
    Game.Emit("purify")
    Game.Emit("state")
    Game.Emit("save")
    Game.ShowToast("已从卡组移除 1 张", true)
    return true
end

function Game.RemoveBagItemInReward(_)
    return false, "删卡已移至波后战间商店"
end

---------------------------------------------------------------------------
-- 结算
---------------------------------------------------------------------------
--- 按结算结果排出弹窗时间轴（只算一次，渲染时只读）
local function buildSchedule(out)
    local S = { spins = {}, coinAt = {} }
    local t = 0
    S.cards = t
    t = t + REVEAL.cardHold + REVEAL.cardStep * math.max(1, #out.pool + #(out.fieldCards or {}) + #out.curseIdx)
    S.dice = t
    t = t + REVEAL.dieHold + REVEAL.dieStep * math.max(1, #out.dice)
    S.lines = t
    t = t + REVEAL.lineStep * math.max(1, #out.lines)
    S.total = t
    t = t + REVEAL.totalHold
    S.slot = t
    if #out.pool == 0 then
        t = t + REVEAL.emptySlot
    else
        local per = math.max(REVEAL.spinMin, math.min(REVEAL.spinMax, REVEAL.spinBudget / math.max(1, out.draws)))
        local poolN = math.max(1, #out.pool)
        local p = 0
        t = t + REVEAL.spinFirst
        for k = 1, out.draws do
            local sl = out.slots[k]
            local target = (sl and sl.ticket or 1) - 1
            local loops = (k == 1) and 3 or 2
            local steps = loops * poolN + ((target - (p % poolN)) % poolN)
            S.spins[k] = { start = t - (k == 1 and REVEAL.spinFirst or 0), stop = t + per, steps = steps }
            p = p + steps
            t = t + per
        end
        S.spinDur = per
        t = t + REVEAL.slotTail
    end
    S.slotEnd = t
    S.coins = t
    for k = 1, #out.coinOrder do
        S.coinAt[k] = t
        t = t + REVEAL.coinStep
    end
    S.summon = t
    S.close = t + 0.38
    return S
end

local function beginResolve()
    local tray = Game.tray
    local out = Combo.Resolve(tray.items, tray.count)
    Game.outcome = out
    Game.reveal = buildSchedule(out)
    Game.revealMark = { cards = 0, dice = 0, lines = 0, spins = 0, coins = 0, spinSteps = {} }
    Game.resolveT = 0
    Game.revealConfirmed = false
    Game.revealAutoWait = 0
    Game.applied.summon = false
    for i = 1, tray.count do
        local o = tray.items[i]
        o.badge, o.coinText = nil, nil
        if o.kind == "card" and (o.src.rank == "X" or o.src.curse) then
            o.badge = "城墙-1"
            o.badgeT = 0
        elseif o.kind == "die" and Config.DICE_TYPES[o.src.type] and Config.DICE_TYPES[o.src.type].curse then
            o.badge = "敌+" .. ((o.value or 1) * 3) .. "%"
            o.badgeT = 0
        end
    end
    print(string.format("[Game] Resolve: pool=%d dice=%d draws=%d results=%d coins=%d",
        #out.pool, #out.dice, out.draws, out.total, #out.coins))
end

function Game.IsWaitingRevealConfirm()
    return Game.resolveT >= 0 and Game.reveal ~= nil and not Game.revealConfirmed and Game.resolveT >= Game.reveal.summon
end

local applySummon

--- 手动确认召唤：总览停留期间由玩家点击触发，淡出并落子
function Game.ConfirmReveal()
    if Game.resolveT < 0 or not Game.reveal or Game.revealConfirmed then return false end
    local out, S, M, tray = Game.outcome, Game.reveal, Game.revealMark, Game.tray
    Game.revealConfirmed = true
    Game.resolveT = S.summon
    if out and M and tray then
        local nPool, nFieldC = #out.pool, #(out.fieldCards or {})
        M.cards = nPool + nFieldC + #out.curseIdx
        M.dice, M.lines, M.spins, M.coins = #out.dice, #out.lines, #S.spins, #out.coinOrder
        for i = 1, #out.pool do
            local o = tray.items[out.pool[i].idx]
            if o then o.glow = Config.PAL.luck; o.glowT = o.glowT or 0 end
        end
        for _, fc in ipairs(out.fieldCards or {}) do
            local o = tray.items[fc.idx]
            if o then o.glow = (Config.FACES[fc.fieldType] and Config.FACES[fc.fieldType].color) or Config.PAL.good; o.glowT = o.glowT or 0 end
        end
        for _, d in ipairs(out.dice) do
            local o = tray.items[d.idx]
            if o then o.glow = d.curse and Config.PAL.doom or Config.PAL.luck; o.glowT = o.glowT or 0 end
        end
        for _, c in ipairs(out.coinOrder) do
            local o = tray.items[c.idx]
            if o then o.glow = c.good and Config.PAL.luck or (c.good == false and Config.PAL.bad or nil); o.glowT = o.glowT or 0 end
        end
    end
    if not Game.applied.summon then
        applySummon()
    else
        Game.dirty = true
    end
    return true
end

--- 两段式点击弹窗：演出中点击直达总览等待确认；总览中再点击立即确认召唤并淡出
function Game.SkipReveal()
    if Game.resolveT >= 0 and Game.reveal then
        if Game.resolveT < Game.reveal.summon then
            Game.resolveT = Game.reveal.summon
            Game.dirty = true
            return true
        elseif not Game.revealConfirmed then
            return Game.ConfirmReveal()
        end
    end
    return false
end

applySummon = function()
    local out, tray, b = Game.outcome, Game.tray, Game.battle
    Game.applied.summon = true
    if out.gold > 0 then Game.AddGold(out.gold, Battle.W / 2, Battle.WALL_Y - 30) end
    Game.luck = math.min(Config.LUCK_MAX, Game.luck + out.luckDelta)
    if out.total <= Config.LUCK_BAD and not Game.lucky then Game.luck = math.min(Config.LUCK_MAX, Game.luck + 1) end
    if out.haste > 0 then
        b.waveSpd = b.waveSpd + out.haste
        for i, u in ipairs(b.units) do
            b:Vfx("buff_speed", u.x, u.y - Battle.CARD_H * 0.5, { scale = 0.8, follow = u, offY = -Battle.CARD_H * 0.5, delay = i * 0.04, silent = i > 1 })
        end
    end
    if out.shieldBuff > 0 then
        b.waveShield = b.waveShield + out.shieldBuff
        b:ApplyWaveShield()
        for i, u in ipairs(b.units) do
            b:Vfx("shield_bubble", u.x, u.y - Battle.CARD_H * 0.5, { scale = 0.85, follow = u, offY = -Battle.CARD_H * 0.5, delay = i * 0.04, silent = i > 1 })
        end
    end
    if out.thunderStrike > 0 then b.waveThunder = b.waveThunder + out.thunderStrike end
    if out.doomPips > 0 then
        b.pendingDoomPips = (b.pendingDoomPips or 0) + out.doomPips
        b:Vfx("curse_mark", Battle.W / 2, 150, { scale = 1.6 })
    end
    if out.wallDelta ~= 0 then
        b.wallHp = math.min(b.wallMax, math.max(1, b.wallHp + out.wallDelta))
    end
    if out.curseCards > 0 or out.doomPips > 0 then Game.Emit("curse") end
    for _, f in ipairs(out.fields or {}) do
        b:DeployField(f.fieldType, f.level)
        for _, idx in ipairs(f.idxList or {}) do
            local o = tray.items[idx]
            if o then o.lift = 0.001 end
        end
    end
    for _, sq in ipairs(out.squads) do
        Game.summonQ[#Game.summonQ + 1] = sq
    end
    for _, t in ipairs(out.pool) do
        local o = tray.items[t.idx]
        if o then o.lift = 0.001 end
    end
    if not Game.isTutorial and (out.maxPip or 0) >= 6 then
        Game.mysteryBoxes = (Game.mysteryBoxes or 0) + 1
        b:Float(Battle.W / 2, Battle.FRONT_Y - 76, "6点大吉 · 盲盒+1!", Config.PAL.luck, 15)
        Game.ShowToast("掷出 6 点大吉！获得【惊喜盲盒】×1", true)
    end
    if out.total > 0 then Game.Emit("summon") end
    Game.summonT = 0
    Game.dirty = true
end

local function stepResolve(dt)
    if Game.resolveT < 0 then return end
    local out, S, M, tray = Game.outcome, Game.reveal, Game.revealMark, Game.tray
    if not Game.revealConfirmed then
        Game.resolveT = math.min(S.summon, Game.resolveT + dt * (Game.autoMode and REVEAL.autoRate or 1))
    else
        Game.resolveT = Game.resolveT + dt
    end
    local t = Game.resolveT

    -- 牌桌联动：牌 / 骰 / 币 依次亮起（和弹窗同步）
    local nPool, nFieldC = #out.pool, #(out.fieldCards or {})
    local nCards = nPool + nFieldC + #out.curseIdx
    while M.cards < nCards and t >= S.cards + REVEAL.cardStep * M.cards do
        M.cards = M.cards + 1
        local o, glowCol
        if M.cards <= nPool then
            o = tray.items[out.pool[M.cards].idx]
            glowCol = Config.PAL.luck
        elseif M.cards <= nPool + nFieldC then
            local fc = out.fieldCards[M.cards - nPool]
            o = tray.items[fc.idx]
            glowCol = (Config.FACES[fc.fieldType] and Config.FACES[fc.fieldType].color) or Config.PAL.good
        else
            o = tray.items[out.curseIdx[M.cards - nPool - nFieldC]]
            glowCol = Config.PAL.bad
        end
        if o then o.glow = glowCol; o.glowT = 0 end
        Game.Emit("click")
    end
    while M.dice < #out.dice and t >= S.dice + REVEAL.dieStep * M.dice do
        M.dice = M.dice + 1
        local d = out.dice[M.dice]
        local o = tray.items[d.idx]
        if o then o.glow = d.curse and Config.PAL.doom or Config.PAL.luck; o.glowT = 0 end
        Game.Emit("bounce")
    end
    while M.lines < #out.lines and t >= S.lines + REVEAL.lineStep * M.lines do
        M.lines = M.lines + 1
        if out.lines[M.lines].key ~= "loose" then Game.Emit("combo") end
    end
    M.spinSteps = M.spinSteps or {}
    for k, sp in ipairs(S.spins) do
        if t >= sp.start and t < sp.stop then
            local frac = (t - sp.start) / math.max(0.01, sp.stop - sp.start)
            local e = 1 - (1 - frac) * (1 - frac) * (1 - frac)
            local step = math.floor(e * (sp.steps or 6))
            if step > (M.spinSteps[k] or 0) then
                M.spinSteps[k] = step
                Game.Emit("slot_tick")
            end
        end
    end
    while M.spins < #S.spins and t >= S.spins[M.spins + 1].stop do
        M.spins = M.spins + 1
        Game.Emit("slot_stop")
    end
    while M.coins < #out.coinOrder and t >= S.coinAt[M.coins + 1] do
        M.coins = M.coins + 1
        local c = out.coinOrder[M.coins]
        local o = tray.items[c.idx]
        if o then
            o.glow = c.good and Config.PAL.luck or (c.good == false and Config.PAL.bad or nil)
            o.glowT = 0
        end
        Game.Emit("coin")
    end

    if t >= S.summon and not Game.revealConfirmed then
        M.cards, M.dice, M.lines, M.spins, M.coins = nCards, #out.dice, #out.lines, #S.spins, #out.coinOrder
        if Game.autoMode then
            Game.revealAutoWait = (Game.revealAutoWait or 0) + dt
            if Game.revealAutoWait >= 0.55 then
                Game.ConfirmReveal()
                return
            end
        end
    end
    if Game.revealConfirmed and t >= S.close and Game.summonIdx > #Game.summonQ then
        Game.resolveT = -1
        Game.revealConfirmed = false
        Game.pendingPostResolve = true
        Game.dirty = true
    end
end

---------------------------------------------------------------------------
-- 开战 / 波次 / 进货
---------------------------------------------------------------------------
function Game.CanStartBattle()
    if Game.isTutorial then
        local st = TutorialScript.GetStep(Game.tutorialStep)
        if not st or st.mode ~= "wait_battle" then return false end
    end
    return Game.state == "prep" and not Game.Busy() and not Game.paused
end

function Game.StartBattle()
    if not Game.CanStartBattle() then return false end
    Game.state = "battle"
    Game.autoStartT = -1
    if Game.isTutorial and Game.tutorialStep == 6 then
        Game.tutorialStep = 7
    end
    Game.battle:StartWave(Game.isTutorial and 0 or Game.wave)
    Game.dirty = true
    Game.Emit("state")
    return true
end

local function shuffle(list)
    for i = #list, 2, -1 do
        local j = math.random(i)
        list[i], list[j] = list[j], list[i]
    end
    return list
end

local function rollRewards()
    local ownedRanks = {}
    local factionHits = { royal = 0, ranger = 0, arcane = 0 }
    local hasDot, hasFrost = false, false
    local function noteUnit(uKey)
        if not uKey then return end
        local fk = Config.UNIT_FACTION and Config.UNIT_FACTION[uKey]
        if fk then factionHits[fk] = (factionHits[fk] or 0) + 1 end
        if uKey == "plague" or uKey == "cannon" or uKey == "myth_hellforge" then hasDot = true end
        if uKey == "mage" or uKey == "lich" or uKey == "myth_frostbow" then hasFrost = true end
    end
    for _, it in ipairs(Game.bag or {}) do
        if it.kind == "card" and it.rank then
            ownedRanks[it.rank] = true
            local rk = Config.RANKS[it.rank]
            if rk and rk.unit then noteUnit(rk.unit) end
            if rk and rk.field == "venom_mire" or (rk and rk.field == "war_forge") then hasDot = true end
            if rk and rk.field == "frost_field" then hasFrost = true end
        end
    end
    for _, u in ipairs((Game.battle and Game.battle.units) or {}) do
        if not u.dead then noteUnit(u.type) end
    end

    local unitPool, newUnitPool, fieldPool, utilPool, healPool = {}, {}, {}, {}, {}
    for _, r in ipairs(Config.REWARDS) do
        local lockedCoin = r.unlockCoin and not Game.meta.unlockedCoins[r.unlockCoin]
        if not lockedCoin and not (r.id == "hand" and Game.handSize >= Config.MAX_HAND) then
            if r.slot == "unit" then
                unitPool[#unitPool + 1] = r
                local rk = r.item and r.item.rank and Config.RANKS[r.item.rank]
                local fk = rk and rk.unit and Config.UNIT_FACTION and Config.UNIT_FACTION[rk.unit]
                if fk and (factionHits[fk] or 0) >= 1 and math.random() < 0.65 then
                    unitPool[#unitPool + 1] = r
                end
                if r.item and r.item.rank and not ownedRanks[r.item.rank] then
                    newUnitPool[#newUnitPool + 1] = r
                    if fk and (factionHits[fk] or 0) >= 1 and math.random() < 0.55 then
                        newUnitPool[#newUnitPool + 1] = r
                    end
                end
            elseif r.slot == "field" then
                fieldPool[#fieldPool + 1] = r
                local rk = r.item and r.item.rank and Config.RANKS[r.item.rank]
                local ft = rk and rk.field
                local syn = (ft == "venom_mire" and hasDot)
                    or (ft == "war_forge" and hasDot)
                    or (ft == "frost_field" and hasFrost)
                    or (ft == "aegis_sanctum" and factionHits.royal >= 1)
                    or (ft == "sniper_perch" and factionHits.ranger >= 1)
                    or (ft == "crypt_altar" and ownedRanks.N)
                if syn and math.random() < 0.65 then
                    fieldPool[#fieldPool + 1] = r
                end
            elseif r.slot == "heal" then
                healPool[#healPool + 1] = r
            else
                utilPool[#utilPool + 1] = r
            end
        end
    end
    shuffle(unitPool); shuffle(newUnitPool); shuffle(fieldPool); shuffle(utilPool); shuffle(healPool)

    local aliveCount, injuredCount, sumRatio, minHpRatio = 0, 0, 0, 1
    for _, u in ipairs((Game.battle and Game.battle.units) or {}) do
        if not u.dead and (u.hp or 0) > 0 then
            aliveCount = aliveCount + 1
            local mx = math.max(1, u.maxHp or 1)
            local ratio = math.min(1, math.max(0, (u.hp or mx) / mx))
            sumRatio = sumRatio + ratio
            if ratio < minHpRatio then minHpRatio = ratio end
            if (u.hp or mx) < mx then injuredCount = injuredCount + 1 end
        end
    end
    local avgHpRatio = aliveCount > 0 and (sumRatio / aliveCount) or 1
    local wallHurt = Game.battle and (Game.battle.wallHp < Game.battle.wallMax)
    local preferHeal = #healPool > 0 and (
        (injuredCount > 0 and (avgHpRatio < 0.78 or minHpRatio < 0.55 or injuredCount >= 2 or math.random() < 0.65))
        or (wallHurt and math.random() < 0.45)
    )

    local picked, used = {}, {}
    local function pickFrom(list)
        for _, r in ipairs(list) do
            if not used[r.id] then
                used[r.id] = true
                picked[#picked + 1] = r
                return true
            end
        end
    end

    -- 第 1 槽：优先未拥有的新兵种牌，构筑流派
    if #newUnitPool > 0 then pickFrom(newUnitPool) else pickFrom(unitPool) end
    -- 第 2 槽：地形 / 机关牌（与常规工具交错出现，首两波更高概率拿到战术牌）
    if #fieldPool > 0 and (Game.wave <= 2 or math.random() < 0.72) then
        pickFrom(fieldPool)
    else
        pickFrom(utilPool)
    end
    -- 第 3 槽：队伍/城墙受伤时优先出现回血选项，否则出硬币 / 骰子 / 扩容
    if not (preferHeal and pickFrom(healPool)) then
        if not pickFrom(utilPool) then
            if not pickFrom(unitPool) then pickFrom(healPool) end
        end
    end
    -- 兜底补齐 3 个
    for _, pool in ipairs({ unitPool, fieldPool, utilPool, healPool }) do
        while #picked < 3 and pickFrom(pool) do end
    end
    Game.rewardOptions = picked
end

local SUIT_KEYS = { "S", "H", "C", "D" }
local RARE_BOX_RANKS = { "Q", "S", "G", "N", "P", "B", "V", "M", "O", "L" }

function Game.RewardRerollCost()
    return (Config.REWARD_REROLL_COST or 6) + (Game.rewardRerolls or 0) * (Config.REWARD_REROLL_STEP or 4)
end

function Game.CanRerollRewards()
    return Game.state == "reward" and not Game.isTutorial and Game.gold >= Game.RewardRerollCost()
end

function Game.RerollRewards()
    if Game.state ~= "reward" then return false end
    local cost = Game.RewardRerollCost()
    if Game.gold < cost then return false end
    Game.gold = Game.gold - cost
    Game.rewardRerolls = (Game.rewardRerolls or 0) + 1
    rollRewards()
    Game.dirty = true
    Game.Emit("click")
    Game.Emit("state")
    return true
end

function Game.BoxBuyCost()
    return (Config.BOX_BUY_COST or 15) + (Game.boxBuys or 0) * (Config.BOX_BUY_STEP or 5)
end

function Game.CanBuyMysteryBox()
    return (Game.state == "prep" or Game.state == "reward" or Game.state == "shop")
        and not Game.isTutorial
        and Game.gold >= Game.BoxBuyCost()
end

function Game.BuyMysteryBox()
    if Game.isTutorial then return false, "教学关暂不可购置盲盒" end
    if Game.state ~= "prep" and Game.state ~= "reward" and Game.state ~= "shop" then return false, "仅可在备战或商店阶段购买" end
    local cost = Game.BoxBuyCost()
    if Game.gold < cost then return false, "金币不足" end
    Game.gold = Game.gold - cost
    Game.boxBuys = (Game.boxBuys or 0) + 1
    Game.mysteryBoxes = (Game.mysteryBoxes or 0) + 1
    Game.dirty = true
    Game.Emit("coin")
    Game.Emit("save")
    Game.ShowToast("购得【惊喜盲盒】×1！快去开启吧", true)
    return true
end

---------------------------------------------------------------------------
-- 流派系统：吸收献祭 / 印记 / 3★ 晋升
---------------------------------------------------------------------------
local function unitIndex(u)
    for i, x in ipairs(Game.battle.units) do if x == u then return i end end
end

function Game.CanAbsorb()
    if Game.isTutorial then return false, "教学关暂不开放吸收" end
    if Game.state ~= "prep" then return false, "只能在备战阶段吸收" end
    if Game.Busy() then return false, "请等待本把结算完成" end
    if #Game.battle.units < 2 then return false, "场上至少需要 2 名英雄" end
    return true
end

--- 献祭 donor 给 host：纯吸收被献祭英雄当前 20% 生命与攻击（无印记弹窗或额外特效）
function Game.AbsorbUnit(donorIdx, hostIdx)
    local ok, why = Game.CanAbsorb()
    if not ok then return false, why end
    local donor = Game.battle.units[donorIdx]
    local host = Game.battle.units[hostIdx]
    if not donor or not host then return false, "无效目标" end
    local okA, msg, _, info = Game.battle:Absorb(donorIdx, hostIdx)
    if not okA then return false, msg end
    Game.pendingImprint = nil
    local gHp = math.floor((info and info.gainHp or 0) + 0.5)
    local gAtk = math.floor((info and info.gainAtk or 0) + 0.5)
    Game.dirty = true
    Game.Emit("save")
    Game.ShowToast(string.format("吸收成功！+%d 生命 / +%d 攻击", gHp, gAtk), true)
    return true, msg, false
end

--- 已取消印记系统：保留安全空接口以防旧引用调用
function Game.PickImprint(_)
    Game.pendingImprint = nil
    return false
end

function Game.QueuePromotion(u)
    Game.pendingPromos = Game.pendingPromos or {}
    for _, x in ipairs(Game.pendingPromos) do if x == u then return end end
    Game.pendingPromos[#Game.pendingPromos + 1] = u
    if Game.autoMode then Game.PromoteUnit(u, 1) end
end

--- 下一个仍在场、待晋升的英雄（失效的自动剔除）
function Game.NextPendingPromotion()
    local q = Game.pendingPromos or {}
    while #q > 0 do
        local u = q[1]
        if u.dead or u.promo or not Config.PROMOTIONS[u.type] or not unitIndex(u) then
            table.remove(q, 1)
        else
            return u
        end
    end
    return nil
end

function Game.PromoteUnit(u, optIdx)
    local list = u and Config.PROMOTIONS[u.type]
    local p = list and list[optIdx]
    if not p or u.promo then return false end
    local oldMax = math.max(1, u.maxHp or 1)
    local ratio = math.max(0, math.min(1, (u.hp or oldMax) / oldMax))
    u.promo = p.id
    u.promoPending = false
    for i = #(Game.pendingPromos or {}), 1, -1 do
        if Game.pendingPromos[i] == u then table.remove(Game.pendingPromos, i) end
    end
    local newMax = Game.battle:GetUnitStats(u)
    u.maxHp = newMax
    if not u.dead then u.hp = math.max(1, math.floor(newMax * ratio + 0.5)) end
    Game.battle:StarUpFx(u)
    Game.battle:Float(u.x, u.y - Battle.CARD_H - 22, "晋升·" .. p.name, Config.PAL.luck, 15)
    Game.dirty = true
    Game.Emit("save")
    return true
end

function Game.EquipFromInventory(invIdx, unitIdx)
    if Game.state == "title" or Game.state == "over" or Game.state == "win" then
        return false, "当前阶段不可佩戴装备"
    end
    local eqId = Game.equipInventory and Game.equipInventory[invIdx]
    if not eqId or not Config.EQUIPS[eqId] then return false, "未找到该装备牌" end
    local ok, err = Game.battle:AttachEquip(unitIdx, eqId)
    if not ok then return false, err end
    table.remove(Game.equipInventory, invIdx)
    Game.dirty = true
    Game.Emit("equip")
    Game.Emit("save")
    local eq = Config.EQUIPS[eqId]
    Game.ShowToast("已为英雄佩戴「" .. eq.name .. "」", true)
    return true
end

local function findRecipeById(recipeId)
    for _, r in ipairs(Config.RELIC_RECIPES or {}) do
        if r.id == recipeId then return r end
    end
end

function Game.CanCraftRelic(recipeId)
    local r = findRecipeById(recipeId)
    if not r then return false, "未知圣物配方" end
    local idxA, idxB
    for i, eid in ipairs(Game.equipInventory or {}) do
        if not idxA and eid == r.a then idxA = i
        elseif not idxB and eid == r.b then idxB = i end
    end
    if not idxA or not idxB then return false, "缺少锻造材料" end
    return true, r, idxA, idxB
end

function Game.CraftRelic(recipeId)
    if Game.state == "title" or Game.state == "over" or Game.state == "win" then
        return false, "当前阶段不可锻造"
    end
    local ok, r, idxA, idxB = Game.CanCraftRelic(recipeId)
    if not ok then return false, r end
    local hi, lo = math.max(idxA, idxB), math.min(idxA, idxB)
    table.remove(Game.equipInventory, hi)
    table.remove(Game.equipInventory, lo)
    table.insert(Game.equipInventory, 1, r.id)
    local relic = Config.EQUIPS[r.id]
    Game.dirty = true
    Game.Emit("merge")
    Game.Emit("save")
    Game.ShowToast("锻造成功！获得红装「" .. (relic and relic.name or r.id) .. "」", true)
    return true, r.id
end

function Game.EquipMount(invIdx, unitIdx)
    if Game.state == "title" or Game.state == "over" or Game.state == "win" then
        return false, "当前阶段不可骑乘坐骑"
    end
    local mountId = Game.mountInventory and Game.mountInventory[invIdx]
    local m = mountId and Config.MOUNTS and Config.MOUNTS[mountId]
    if not m then return false, "未找到该战魂坐骑" end
    local ok, err, oldMount = Game.battle:AttachMount(unitIdx, mountId)
    if not ok then return false, err end
    table.remove(Game.mountInventory, invIdx)
    if oldMount and Config.MOUNTS[oldMount] then
        Game.mountInventory[#Game.mountInventory + 1] = oldMount
    end
    Game.dirty = true
    Game.Emit("equip")
    Game.Emit("save")
    Game.ShowToast("已骑乘战魂「" .. m.name .. "」", true)
    return true
end

function Game.CanGildUnit(u)
    if Game.isTutorial then return false, "教学关暂不开放镀金" end
    if Game.state ~= "prep" then return false, "仅可在备战阶段镀金" end
    if Game.Busy() then return false, "请等待本把结算完成" end
    if not u or not unitIndex(u) then return false, "无效目标" end
    if (u.star or 1) < 3 then return false, "仅 3★ / 4★ 英雄可牌面镀金" end
    if u.gilded then return false, "该英雄已刻上双花色王冠" end
    local cost = Config.GILD_COST or 18
    if Game.gold < cost then return false, "金币不足（需 " .. cost .. "G）" end
    return true
end

function Game.GildUnit(u)
    local ok, why = Game.CanGildUnit(u)
    if not ok then return false, why end
    local cost = Config.GILD_COST or 18
    Game.gold = Game.gold - cost
    -- 优先挑选场上人数最接近 3 的另一花色，最大化触发同花色 ×2 羁绊
    local counts = (Game.battle and Game.battle.suitCount) or {}
    local bestSuit, bestScore = nil, -1
    for _, sk in ipairs(SUIT_KEYS) do
        if sk ~= u.suit then
            local c = counts[sk] or 0
            local sc = (c == 2 and 100) or (c == 1 and 50) or (c == 0 and 10) or c
            if sc > bestScore then bestScore = sc; bestSuit = sk end
        end
    end
    u.gilded = true
    u.suit2 = bestSuit or ((u.suit == "H") and "S" or "H")
    local oldMax = math.max(1, u.maxHp or 1)
    local ratio = math.max(0, math.min(1, (u.hp or oldMax) / oldMax))
    Game.battle:RecalcSynergy()
    local newMax = Game.battle:GetUnitStats(u)
    u.maxHp = newMax
    if not u.dead then u.hp = math.max(1, math.floor(newMax * ratio + 0.5)) end
    Game.battle:Vfx("gold_burst", u.x, u.y - Battle.CARD_H * 0.5, { scale = 1.05 })
    local sd = Config.SUITS[u.suit2]
    Game.battle:Float(u.x, u.y - Battle.CARD_H - 14, "镀金·双花色" .. (sd and sd.glyph or ""), Config.PAL.luck, 14)
    Game.dirty = true
    Game.Emit("merge")
    Game.Emit("save")
    Game.ShowToast("牌面镀金成功！获得副花色【" .. (sd and sd.name or "") .. "】", true)
    return true
end

function Game.FuseMythic(recipeId)
    if Game.isTutorial then return false, "教学关暂不开放神话融合" end
    if Game.state ~= "prep" then return false, "仅可在备战阶段融合神话" end
    if Game.Busy() then return false, "请等待本把结算完成" end
    local ok, msg = Game.battle:FuseMythic(recipeId)
    if not ok then return false, msg end
    Game.dirty = true
    Game.Emit("merge")
    Game.Emit("save")
    Game.ShowToast(msg, true)
    return true, msg
end

local function grantRandomMount()
    local order = Config.MOUNT_ORDER or { "mount_warhorse" }
    local mid = order[math.random(#order)]
    Game.mountInventory = Game.mountInventory or {}
    Game.mountInventory[#Game.mountInventory + 1] = mid
    return mid, Config.MOUNTS and Config.MOUNTS[mid]
end

function Game.OpenMysteryBox(forcedRoll)
    if (Game.mysteryBoxes or 0) < 1 then
        return false, "暂无未开启的惊喜盲盒"
    end
    Game.mysteryBoxes = Game.mysteryBoxes - 1
    local r = forcedRoll or math.random()
    local prize
    if r < 0.45 then
        local order = Config.EQUIP_ORDER or { "blood_blade" }
        local eid = order[math.random(#order)]
        local eq = Config.EQUIPS[eid]
        Game.equipInventory[#Game.equipInventory + 1] = eid
        prize = {
            kind = "equip",
            id = eid,
            title = eq.name,
            tag = "装备牌 · " .. eq.tag,
            sub = eq.desc,
            icon = eq.icon,
            col = eq.col,
            note = "已放入「装备行囊」（不占卡组），可随时直接贴给场上英雄或二合一锻造红装！",
        }
    elseif r < 0.57 then
        local mid, m = grantRandomMount()
        prize = {
            kind = "mount",
            id = mid,
            title = m.name,
            tag = "战魂坐骑 · " .. m.tag,
            sub = m.desc,
            icon = m.icon,
            col = m.col,
            note = "已放入「战魂坐骑栏」（不占装备格），在装备弹窗→战魂坐骑中贴给 3★/4★ 英雄！",
        }
    elseif r < 0.75 then
        local rankKey = RARE_BOX_RANKS[math.random(#RARE_BOX_RANKS)]
        local uType = Config.RANKS[rankKey].unit
        local uDef = Config.UNITS[uType]
        local uFace = Config.FACES[uType]
        Game.bag[#Game.bag + 1] = { kind = "card", rank = rankKey, suit = SUIT_KEYS[math.random(4)] }
        prize = {
            kind = "unit",
            id = uType,
            rank = rankKey,
            title = uDef.name .. " 卡牌",
            tag = "稀有兵种 · " .. (uDef.role or "战友"),
            sub = uDef.desc,
            icon = uType,
            col = uFace.color,
            note = "已加入卡组，下一把抓牌即有机会抽中上阵！",
        }
    elseif r < 0.90 then
        local fRanks = Config.FIELD_RANK_ORDER or { "TF", "TW", "TS", "TT" }
        local rankKey = fRanks[math.random(#fRanks)]
        local fType = Config.RANKS[rankKey].field
        local fDef = Config.FIELDS[fType]
        local fFace = Config.FACES[fType]
        Game.bag[#Game.bag + 1] = { kind = "card", rank = rankKey, suit = SUIT_KEYS[math.random(4)] }
        prize = {
            kind = "field",
            id = fType,
            rank = rankKey,
            title = fDef.name .. " 战术牌",
            tag = "地形 / 机关",
            sub = fDef.desc,
            icon = fType,
            col = fFace.color,
            note = "已加入卡组，打出即可立即布置战场地形或防御机关！",
        }
    else
        local order = Config.EQUIP_ORDER or { "blood_blade" }
        local eid = order[math.random(#order)]
        local eq = Config.EQUIPS[eid]
        Game.equipInventory[#Game.equipInventory + 1] = eid
        Game.AddGold(15, Battle.W / 2, Battle.FRONT_Y - 40)
        Game.battle.wallMax = Game.battle.wallMax + 4
        Game.battle.wallHp = math.min(Game.battle.wallMax, Game.battle.wallHp + 4)
        local bonusMsg = ""
        if (Game.wave or 1) >= 4 then
            local _, m = grantRandomMount()
            if m then bonusMsg = " + 坐骑「" .. m.name .. "」" end
        end
        prize = {
            kind = "jackpot",
            id = eid,
            title = "传说大奖 · " .. eq.name .. " +15G" .. bonusMsg,
            tag = "天选暴富",
            sub = eq.desc .. "；同时获赠 15 金币与城墙上限 +4" .. bonusMsg .. "！",
            icon = eq.icon,
            col = Config.PAL.luck,
            note = "装备与战魂已入行囊（不占卡组），金币与城防同步到账！",
        }
    end
    Game.lastBoxPrize = prize
    Game.dirty = true
    Game.Emit("combo")
    Game.Emit("save")
    return true, prize
end

function Game.PickReward(i)
    local r = Game.rewardOptions[i]
    if Game.state ~= "reward" or not r then return false end
    if r.item then
        local it = copyItem(r.item)
        if it.kind == "card" and not it.suit then it.suit = SUIT_KEYS[math.random(4)] end
        Game.bag[#Game.bag + 1] = it
        if it.kind == "coin" then
            Game.meta.discoveredCoins[it.type] = true
        end
    elseif r.id == "hand" then
        Game.handSize = math.min(Config.MAX_HAND, Game.handSize + 1)
    elseif r.id == "wall" then
        Game.battle.wallMax = Game.battle.wallMax + 6
        Game.battle.wallHp = Game.battle.wallMax
    elseif r.id == "healSpring" then
        Game.battle:HealAllUnits(0.60)
        Game.gold = Game.gold + 6
        Game.Emit("purify")
    elseif r.id == "healFull" then
        Game.battle:HealAllUnits(1.0)
        Game.battle:HealWall(4)
        Game.Emit("purify")
    end
    if Game.tutorialStep == 3 then
        Game.tutorialStep = 0
        Game.meta.tutorialDone = true
        Game.NextWave()
        return true
    end
    Game.EnterShop()
    return true
end

---------------------------------------------------------------------------
-- 战间商店（购卡 / 购地形 / 购装备与红装 / 购坐骑 / 花金币删卡与刷新）
---------------------------------------------------------------------------
local function buildShopEntryForReward(r, catLabel, price)
    local it = copyItem(r.item)
    if it.kind == "card" and not it.suit then it.suit = SUIT_KEYS[math.random(4)] end
    local rk = (it.kind == "card" and it.rank) and Config.RANKS[it.rank] or nil
    local sDef = (it.kind == "card" and it.suit) and Config.SUITS[it.suit] or nil
    local desc = r.desc or ""
    if sDef then desc = desc .. "（花色：" .. sDef.name .. "·" .. sDef.desc .. "）" end
    return {
        kind = it.kind, id = r.id, unitKey = rk and rk.unit or nil,
        name = r.name, cat = catLabel or "卡牌", icon = r.icon,
        desc = desc, price = price, sold = false, item = it,
    }
end

local function rollShopItems()
    local unitRewards, tacticRewards = {}, {}
    for _, r in ipairs(Config.REWARDS) do
        local lockedCoin = r.unlockCoin and not Game.meta.unlockedCoins[r.unlockCoin]
        if not lockedCoin and r.item then
            if r.slot == "unit" and r.item.rank ~= "W" then
                unitRewards[#unitRewards + 1] = r
            elseif r.slot == "field" or r.item.kind == "die" or r.item.kind == "coin" then
                tacticRewards[#tacticRewards + 1] = r
            end
        end
    end
    shuffle(unitRewards)
    shuffle(tacticRewards)

    local equipPool = {}
    for _, eid in ipairs(Config.EQUIP_ORDER or {}) do equipPool[#equipPool + 1] = eid end
    shuffle(equipPool)
    local relicPool = {}
    for _, rid in ipairs(Config.RELIC_ORDER or {}) do relicPool[#relicPool + 1] = rid end
    shuffle(relicPool)
    local mountPool = {}
    for _, mid in ipairs(Config.MOUNT_ORDER or {}) do mountPool[#mountPool + 1] = mid end
    shuffle(mountPool)

    local items = {}
    -- 槽 1 & 槽 3：两名不重复英雄牌
    if unitRewards[1] then
        items[#items + 1] = buildShopEntryForReward(unitRewards[1], "英雄", Config.SHOP_CARD_COST or 10)
    end
    -- 槽 2：地形 / 特殊骰 / 硬币战术牌
    if tacticRewards[1] then
        local tr = tacticRewards[1]
        local cat = tr.slot == "field" and "地形" or (tr.item.kind == "die" and "骰子" or "硬币")
        items[#items + 1] = buildShopEntryForReward(tr, cat, Config.SHOP_FIELD_COST or 12)
    end
    if unitRewards[2] or unitRewards[1] then
        items[#items + 1] = buildShopEntryForReward(unitRewards[2] or unitRewards[1], "英雄", Config.SHOP_CARD_COST or 10)
    end
    -- 槽 4：基础装备
    if equipPool[1] then
        local eq = Config.EQUIPS[equipPool[1]]
        items[#items + 1] = {
            kind = "equip", equipId = eq.id, name = eq.name, cat = "装备",
            icon = eq.icon or eq.id, desc = eq.desc, price = Config.SHOP_EQUIP_COST or 16, sold = false,
        }
    end
    -- 槽 5：第 5 波起 25% 刷出传世红装，其余刷第 2 件不同基础装备
    if Game.wave >= 5 and #relicPool > 0 and math.random() < 0.25 then
        local rq = Config.EQUIPS[relicPool[1]]
        items[#items + 1] = {
            kind = "equip", equipId = rq.id, name = rq.name, cat = "红装",
            icon = rq.icon or rq.id, desc = rq.desc, price = Config.SHOP_RELIC_COST or 32, sold = false,
        }
    elseif equipPool[2] or equipPool[1] then
        local eq2 = Config.EQUIPS[equipPool[2] or equipPool[1]]
        items[#items + 1] = {
            kind = "equip", equipId = eq2.id, name = eq2.name, cat = "装备",
            icon = eq2.icon or eq2.id, desc = eq2.desc, price = Config.SHOP_EQUIP_COST or 16, sold = false,
        }
    end
    -- 槽 6：战魂坐骑
    if mountPool[1] then
        local mt = Config.MOUNTS[mountPool[1]]
        items[#items + 1] = {
            kind = "mount", mountId = mt.id, name = mt.name, cat = "坐骑",
            icon = mt.icon or mt.id, desc = mt.desc, price = Config.SHOP_MOUNT_COST or 26, sold = false,
        }
    end
    Game.shopItems = items
end

function Game.EnterShop()
    Game.rewardOptions = {}
    Game.rewardRerolls = 0
    Game.shopRefreshes = 0
    Game.shopDeletes = 0
    Game.state = "shop"
    rollShopItems()
    Game.dirty = true
    Game.Emit("state")
    Game.Emit("save")
end

function Game.ShopRefreshCost()
    return (Config.SHOP_REFRESH_COST or 6) + (Game.shopRefreshes or 0) * (Config.SHOP_REFRESH_STEP or 4)
end

function Game.CanRefreshShop()
    return Game.state == "shop" and not Game.isTutorial and Game.gold >= Game.ShopRefreshCost()
end

function Game.RefreshShop()
    if Game.state ~= "shop" then return false end
    local cost = Game.ShopRefreshCost()
    if Game.gold < cost then return false, "金币不足" end
    Game.gold = Game.gold - cost
    Game.shopRefreshes = (Game.shopRefreshes or 0) + 1
    rollShopItems()
    Game.dirty = true
    Game.Emit("click")
    Game.Emit("state")
    Game.Emit("save")
    return true
end

function Game.ShopBuyItem(idx)
    if Game.state ~= "shop" then return false, "当前不在商店阶段" end
    local entry = Game.shopItems and Game.shopItems[idx]
    if not entry then return false, "无效商品" end
    if entry.sold then return false, "已售罄" end
    local price = entry.price or 0
    if Game.gold < price then return false, "金币不足" end
    Game.gold = Game.gold - price
    entry.sold = true
    if entry.kind == "equip" and entry.equipId and Config.EQUIPS[entry.equipId] then
        Game.equipInventory = Game.equipInventory or {}
        Game.equipInventory[#Game.equipInventory + 1] = entry.equipId
    elseif entry.kind == "mount" and entry.mountId and Config.MOUNTS[entry.mountId] then
        Game.mountInventory = Game.mountInventory or {}
        Game.mountInventory[#Game.mountInventory + 1] = entry.mountId
    elseif entry.item then
        local it = copyItem(entry.item)
        Game.bag[#Game.bag + 1] = it
        if it.kind == "coin" and it.type then
            Game.meta.discoveredCoins[it.type] = true
        end
    end
    Game.dirty = true
    Game.Emit("click")
    Game.Emit("state")
    Game.Emit("save")
    Game.ShowToast("已购买「" .. (entry.name or "") .. "」", true)
    return true
end

function Game.LeaveShop()
    if Game.state ~= "shop" then return false end
    Game.shopItems = {}
    Game.shopRefreshes = 0
    Game.shopDeletes = 0
    Game.NextWave()
    return true
end

local function injectCursesForWave(w)
    if w == 4 then
        Game.bag[#Game.bag + 1] = { kind = "card", rank = "X", suit = "S", curse = true }
        Game.Emit("curse")
        Game.ShowToast("厄运降临：卡组混入「骷髅诅咒」", false)
    elseif w == 6 then
        Game.bag[#Game.bag + 1] = { kind = "card", rank = "X", suit = "S", curse = true }
        Game.bag[#Game.bag + 1] = { kind = "die", type = "doom", curse = true }
        Game.Emit("curse")
        Game.ShowToast("骰魔遗恨：卡组混入双厄运", false)
    elseif w == 8 then
        Game.bag[#Game.bag + 1] = { kind = "die", type = "doom", curse = true }
        Game.Emit("curse")
        Game.ShowToast("厄运蔓延：卡组混入「厄运黑骰」", false)
    end
end

function Game.NextWave()
    Game.wave = Game.wave + 1
    Game.battle.wave = Game.wave
    Game.throwsLeft = Config.THROWS_PER_WAVE
    Game.raises = 0
    Game.rewardOptions = {}
    Game.rewardRerolls = 0
    Game.shopItems = {}
    Game.shopRefreshes = 0
    Game.shopDeletes = 0
    Game.state = "prep"
    injectCursesForWave(Game.wave)
    Game.dirty = true
    Game.Emit("state")
    Game.Emit("save")
end

---------------------------------------------------------------------------
-- 局外藏宝阁（硬币图鉴 / 兵种外观）
---------------------------------------------------------------------------
function Game.UnlockCoin(coinType)
    local def = Config.COINS[coinType]
    if not def then return false, "未知硬币" end
    if Game.meta.unlockedCoins[coinType] then return true, "已解锁" end
    local cost = def.unlockCost or 0
    if (Game.meta.medals or 0) < cost then return false, "幸运徽章不足" end
    Game.meta.medals = Game.meta.medals - cost
    Game.meta.unlockedCoins[coinType] = true
    Game.meta.discoveredCoins[coinType] = true
    Game.dirty = true
    Game.Emit("coin")
    Game.Emit("save")
    return true, "解锁成功：已加入进货奖池"
end

function Game.SelectSkin(skinId)
    local found
    for _, s in ipairs(Config.SKINS) do
        if s.id == skinId then found = s break end
    end
    if not found then return false, "未知外观" end
    if not Game.meta.unlockedSkins[skinId] then
        if (Game.meta.medals or 0) < found.cost then return false, "幸运徽章不足" end
        Game.meta.medals = Game.meta.medals - found.cost
        Game.meta.unlockedSkins[skinId] = true
        Game.meta.activeSkin = skinId
        Game.dirty = true
        Game.Emit("merge")
        Game.Emit("save")
        return true, "解锁并装备「" .. found.name .. "」"
    end
    Game.meta.activeSkin = skinId
    Game.dirty = true
    Game.Emit("click")
    Game.Emit("save")
    return true, "已装备「" .. found.name .. "」"
end

local function finishRun(win, offerEndless)
    Game.state = win and "win" or "over"
    Game.canContinueEndless = (win and offerEndless) == true
    Game.meta.runsPlayed = (Game.meta.runsPlayed or 0) + 1
    if win then Game.meta.runsWon = (Game.meta.runsWon or 0) + 1 end
    Game.meta.best = math.max(Game.meta.best or 0, Game.wave)
    Game.best = Game.meta.best
    local reward = Game.wave * 4 + (win and 30 or (Game.endless and 20 or 0))
    Game.lastRunMedals = reward
    Game.meta.medals = (Game.meta.medals or 0) + reward
    Game.dirty = true
    Game.Emit(win and "win" or "lose")
    Game.Emit("state")
    Game.Emit("save")
end

function Game.ClaimDoubleVictory()
    if Game.state ~= "win" or not Game.canContinueEndless then return false end
    local bonus = Game.lastRunMedals or 0
    Game.meta.medals = (Game.meta.medals or 0) + bonus
    Game.lastRunMedals = bonus * 2
    Game.canContinueEndless = false
    Game.dirty = true
    Game.Emit("win")
    Game.Emit("state")
    Game.Emit("save")
    Game.ShowToast("双倍幸运徽章凯旋！+" .. bonus .. " 徽章已入账", true)
    return true
end

function Game.EnterEndless()
    if Game.state ~= "win" or not Game.canContinueEndless then return false end
    Game.endless = true
    Game.canContinueEndless = false
    Game.mysteryBoxes = (Game.mysteryBoxes or 0) + 1
    local _, m = grantRandomMount()
    Game.state = "reward"
    rollRewards()
    Game.dirty = true
    Game.Emit("combo")
    Game.Emit("state")
    Game.Emit("save")
    Game.ShowToast("踏入无尽魔潮！获赠盲盒×1 + 坐骑「" .. (m and m.name or "战魂") .. "」", true)
    return true
end

---------------------------------------------------------------------------
-- 存档序列化 / 反序列化
---------------------------------------------------------------------------
function Game.ExportMeta()
    return Game.meta
end

function Game.ImportMeta(m)
    local def = defaultMeta()
    if type(m) == "table" then
        def.best = tonumber(m.best) or 0
        def.runsPlayed = tonumber(m.runsPlayed) or 0
        def.runsWon = tonumber(m.runsWon) or 0
        def.medals = tonumber(m.medals) or 0
        if type(m.unlockedCoins) == "table" then
            for k, v in pairs(m.unlockedCoins) do if v then def.unlockedCoins[k] = true end end
        end
        if type(m.discoveredCoins) == "table" then
            for k, v in pairs(m.discoveredCoins) do if v then def.discoveredCoins[k] = true end end
        end
        if type(m.coinCounts) == "table" then
            for k, v in pairs(m.coinCounts) do def.coinCounts[k] = tonumber(v) or 0 end
        end
        if type(m.unlockedSkins) == "table" then
            for k, v in pairs(m.unlockedSkins) do if v then def.unlockedSkins[k] = true end end
        end
        if type(m.activeSkin) == "string" and m.activeSkin ~= "" then def.activeSkin = m.activeSkin end
        def.tutorialDone = m.tutorialDone == true
        def.tutorialRewardClaimed = m.tutorialRewardClaimed == true
        if type(m.redeemedCodes) == "table" then def.redeemedCodes = m.redeemedCodes end
        if type(m.seenUpdateNoteId) == "string" then def.seenUpdateNoteId = m.seenUpdateNoteId end
    end
    Game.meta = def
    Game.best = def.best
    Game.dirty = true
end

function Game.ExportRun()
    if Game.isTutorial then return nil end
    if Game.state == "over" or (Game.state == "win" and not Game.canContinueEndless) or Game.state == "title" then
        if not Game.HasActiveRun() then return nil end
    end
    if Game.battle and Game.battle.FlushMerges then Game.battle:FlushMerges() end
    local units = {}
    for _, u in ipairs(Game.battle.units) do
        if not u.dead and (u.hp or 0) > 0 then
            local eq = {}
            for _, eid in ipairs(u.equips or {}) do eq[#eq + 1] = eid end
            units[#units + 1] = {
                type = u.type, star = u.star, suit = u.suit, suit2 = u.suit2, gilded = u.gilded == true,
                mount = u.mount, row = u.row, slot = u.slot,
                divine = u.divine == true, equips = eq,
                hp = math.floor((u.hp or u.maxHp or 1) + 0.5),
                absorbHp = u.absorbHp, absorbAtk = u.absorbAtk, absorbLv = u.absorbLv,
                imprints = u.imprints, imprintTiers = u.imprintTiers, promo = u.promo, promoPending = u.promoPending == true,
            }
        end
    end
    local eqInv, mInv = {}, {}
    for _, eid in ipairs(Game.equipInventory or {}) do eqInv[#eqInv + 1] = eid end
    for _, mid in ipairs(Game.mountInventory or {}) do mInv[#mInv + 1] = mid end
    return {
        wave = Game.wave,
        gold = Game.gold,
        handSize = Game.handSize,
        throwsLeft = Game.throwsLeft,
        raises = Game.raises,
        purifyCount = Game.purifyCount,
        luck = Game.luck,
        endless = Game.endless == true,
        canContinueEndless = Game.canContinueEndless == true,
        wallHp = Game.battle.wallHp,
        wallMax = Game.battle.wallMax,
        bag = Game.bag,
        equipInventory = eqInv,
        mountInventory = mInv,
        mysteryBoxes = Game.mysteryBoxes or 0,
        boxBuys = Game.boxBuys or 0,
        rewardRerolls = Game.rewardRerolls or 0,
        shopItems = Game.shopItems or {},
        shopRefreshes = Game.shopRefreshes or 0,
        shopDeletes = Game.shopDeletes or 0,
        units = units,
        rewardIds = (function()
            local ids = {}
            for _, r in ipairs(Game.rewardOptions or {}) do ids[#ids + 1] = r.id end
            return ids
        end)(),
    }
end

function Game.ImportRun(r)
    if type(r) ~= "table" or not r.bag then return false end
    Game.Reset({ title = true })
    Game.wave = math.max(1, tonumber(r.wave) or 1)
    Game.gold = math.max(0, tonumber(r.gold) or 0)
    Game.handSize = math.max(Config.HAND_SIZE, math.min(Config.MAX_HAND, tonumber(r.handSize) or Config.HAND_SIZE))
    -- 旧存档可能存着「每波三把」时的剩余次数，按现行每波一把封顶
    Game.throwsLeft = math.min(Config.THROWS_PER_WAVE, math.max(0, tonumber(r.throwsLeft) or Config.THROWS_PER_WAVE))
    Game.raises = math.max(0, tonumber(r.raises) or 0)
    Game.purifyCount = math.max(0, tonumber(r.purifyCount) or 0)
    Game.luck = math.max(0, math.min(Config.LUCK_MAX, tonumber(r.luck) or 0))
    Game.endless = r.endless == true
    Game.canContinueEndless = r.canContinueEndless == true
    Game.bag = r.bag
    local hasDie = false
    for _, it in ipairs(Game.bag) do
        if it.kind == "die" then hasDie = true break end
    end
    if not hasDie then Game.bag[#Game.bag + 1] = { kind = "die", type = "normal" } end
    Game.equipInventory = {}
    for _, eid in ipairs(r.equipInventory or {}) do
        if Config.EQUIPS and Config.EQUIPS[eid] then
            Game.equipInventory[#Game.equipInventory + 1] = eid
        end
    end
    Game.mountInventory = {}
    for _, mid in ipairs(r.mountInventory or {}) do
        if Config.MOUNTS and Config.MOUNTS[mid] then
            Game.mountInventory[#Game.mountInventory + 1] = mid
        end
    end
    Game.mysteryBoxes = math.max(0, tonumber(r.mysteryBoxes) or 0)
    Game.boxBuys = math.max(0, tonumber(r.boxBuys) or 0)
    Game.rewardRerolls = math.max(0, tonumber(r.rewardRerolls) or 0)
    Game.shopRefreshes = math.max(0, tonumber(r.shopRefreshes) or 0)
    Game.shopDeletes = math.max(0, tonumber(r.shopDeletes) or 0)
    Game.shopItems = {}
    for _, si in ipairs(r.shopItems or {}) do
        if type(si) == "table" and si.kind then
            Game.shopItems[#Game.shopItems + 1] = si
        end
    end
    Game.battle.wave = Game.wave
    Game.battle.wallMax = math.max(1, tonumber(r.wallMax) or Config.WALL_HP)
    Game.battle.wallHp = math.max(1, math.min(Game.battle.wallMax, tonumber(r.wallHp) or Game.battle.wallMax))
    for _, su in ipairs(r.units or {}) do
        if Config.UNITS[su.type] then
            local base = Config.UNITS[su.type]
            local row = su.row or base.row
            local slot = (su.slot and su.slot > 0) and su.slot or 3
            local hx = Battle.SLOT_X[slot] or Battle.SLOT_X[3]
            local hy = row == "front" and Battle.FRONT_Y or Battle.BACK_Y
            local eq = {}
            for _, eid in ipairs(su.equips or {}) do
                if Config.EQUIPS and Config.EQUIPS[eid] then eq[#eq + 1] = eid end
            end
            local u = {
                type = su.type, star = su.star or 1, suit = su.suit or "S",
                suit2 = su.suit2, gilded = su.gilded == true,
                mount = (su.mount and Config.MOUNTS and Config.MOUNTS[su.mount]) and su.mount or nil,
                row = row, slot = slot, divine = su.divine == true, equips = eq, actCount = 0,
                homeX = hx, homeY = hy, x = hx, y = hy,
                cdT = 0.2, atkAnim = 0, flash = 0, dead = false, hp = 1, maxHp = 1, shield = 0,
            }
            u.absorbHp = tonumber(su.absorbHp) or 0
            u.absorbAtk = tonumber(su.absorbAtk) or 0
            u.absorbLv = tonumber(su.absorbLv) or 0
            u.imprints = {}
            u.imprintTiers = {}
            for idx, iid in ipairs(su.imprints or {}) do
                if Config.IMPRINTS[iid] and #u.imprints < (Config.MAX_IMPRINTS or 3) then
                    u.imprints[#u.imprints + 1] = iid
                    local t = su.imprintTiers and tonumber(su.imprintTiers[idx]) or 1
                    u.imprintTiers[#u.imprints] = math.max(1, math.min(3, math.floor(t)))
                end
            end
            if su.promo and Config.PROMO_BY_ID[su.promo] then u.promo = su.promo end
            local maxHp = Game.battle:GetUnitStats(u)
            u.maxHp = maxHp
            u.hp = su.hp and math.max(1, math.min(maxHp, math.floor(tonumber(su.hp) + 0.5))) or maxHp
            Game.battle.units[#Game.battle.units + 1] = u
            if not base.mythic and not u.promo and (u.star or 1) >= 3 then Battle.CheckPromotion(Game.battle, u) end
        end
    end
    Game.battle:RecalcSynergy()
    if type(r.rewardIds) == "table" and #r.rewardIds > 0 then
        local map = {}
        for _, rw in ipairs(Config.REWARDS) do map[rw.id] = rw end
        for _, id in ipairs(r.rewardIds) do
            if map[id] then Game.rewardOptions[#Game.rewardOptions + 1] = map[id] end
        end
    end
    Game.dirty = true
    return true
end

---------------------------------------------------------------------------
-- 主循环（支持 2× 倍速子步进与自动战斗）
---------------------------------------------------------------------------
local function stepSim(dt)
    Game.clock = Game.clock + dt
    if Game.paused or Game.state == "title" then return end

    local prevRolling = Game.tray.rolling
    Game.tray:Update(dt)
    if prevRolling and not Game.tray.rolling then
        Game.Emit("bounce")
    end
    if Game.tray.justSettled then beginResolve() end
    stepResolve(dt)

    -- 召唤要等结算弹窗完全淡出后才开始逐张落地，玩家能看清每张卡的召唤特效
    local revealGone = Game.resolveT < 0 or not Game.reveal or Game.resolveT >= Game.reveal.close
    if Game.summonIdx <= #Game.summonQ and revealGone then
        Game.summonT = Game.summonT - dt
        local gap = math.min(0.16, 1.8 / math.max(1, #Game.summonQ))
        while Game.summonT <= 0 and Game.summonIdx <= #Game.summonQ do
            local sq = Game.summonQ[Game.summonIdx]
            Game.summonIdx = Game.summonIdx + 1
            Game.battle:Summon(sq.unit, sq.star, sq.suit, sq.divine, { deferMerge = true })
            Game.summonT = Game.summonT + gap
        end
        if Game.summonIdx > #Game.summonQ then
            for i = #Game.summonQ, 1, -1 do Game.summonQ[i] = nil end
            Game.summonIdx = 1
        end
    end
    Game.battle.summonBusy = (Game.summonIdx <= #Game.summonQ)
    for i = 1, Game.tray.count do
        local o = Game.tray.items[i]
        if o.lift and o.lift > 0 then o.lift = o.lift + dt end
    end

    Game.battle:Update(dt)

    if Game.pendingPostResolve and not Game.Busy() then
        Game.pendingPostResolve = false
        if Game.isTutorial then
            Game.tutorialWaitingResolve = false
            if Game.tutorialStep == 1 then Game.tutorialStep = 2
            elseif Game.tutorialStep == 3 then Game.tutorialStep = 4
            elseif Game.tutorialStep == 5 then Game.tutorialStep = 6 end
        elseif Game.throwsLeft <= 0 then
            Game.autoStartT = Config.AUTO_START_DELAY
        end
        Game.dirty = true
    end

    if Game.state == "prep" then
        if Game.autoMode and Game.CanThrow() then
            Game.autoThrowT = Game.autoThrowT - dt
            if Game.autoThrowT <= 0 then
                Game.Throw()
                Game.autoThrowT = 0.45
            end
        elseif Game.autoStartT >= 0 then
            Game.autoStartT = Game.autoStartT - dt
            if Game.autoStartT <= 0 then Game.StartBattle() end
        end
    elseif Game.state == "battle" then
        if Game.battle.wallHp <= 0 then
            finishRun(false)
        elseif Game.battle:IsWaveClear() then
            Game.battle:EndWave()
            if Game.isTutorial then
                Game.state = "prep"
                Game.tutorialStep = 8
                Game.dirty = true
                Game.Emit("win")
                Game.Emit("state")
            elseif Game.wave >= Config.RUN_WAVES and not Game.endless then
                finishRun(true, true)
            else
                local boxDrop = (Config.BOX_MILESTONE_WAVES and Config.BOX_MILESTONE_WAVES[Game.wave])
                    or (Game.endless and Game.wave % 2 == 0 and 1) or 0
                if boxDrop > 0 then
                    Game.mysteryBoxes = (Game.mysteryBoxes or 0) + boxDrop
                    Game.ShowToast("通关第 " .. Game.wave .. " 波！获赠【惊喜盲盒】×" .. boxDrop, true)
                end
                local mountDrop = (Config.MOUNT_MILESTONE_WAVES and Config.MOUNT_MILESTONE_WAVES[Game.wave])
                    or (Game.endless and Game.wave % 3 == 0 and 1) or 0
                if mountDrop > 0 then
                    local _, m = grantRandomMount()
                    if m then
                        Game.ShowToast("第 " .. Game.wave .. " 波凯旋！获赠战魂坐骑「" .. m.name .. "」", true)
                    end
                end
                Game.state = "reward"
                rollRewards()
                Game.dirty = true
                Game.Emit("state")
                Game.Emit("save")
            end
        end
    end
end

function Game.Update(dt)
    dt = math.min(math.max(dt or 0, 0), 0.05)
    local steps = Game.speed == 2 and 2 or 1
    for _ = 1, steps do
        stepSim(dt)
    end
end

return Game
