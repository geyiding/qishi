-- Game.lua
-- 状态机：
--   prep（备战：抓一把丢 ×3，召唤棋子）→ battle（自动战斗）→ reward（进货三选一）→ prep …
--   城墙归零 → over；打完第 RUN_WAVES 波 → win
-- UI 只读这里的数据；数据变化时 MarkDirty()，UI 下一帧只刷新变化的字段。

local Config = require("game/Config")
local Combo = require("game/Combo")
local Tray = require("game/Tray")
local Battle = require("game/Battle")

local Game = {}

local RESOLVE_AT = {   -- 落定后的演出时间轴（秒）
    coins = 0.0,
    pair = 0.35,
    dice = 0.75,
    cards = 1.05,
    summon = 1.35,
}
Game.RESOLVE_AT = RESOLVE_AT

local function copyItem(it)
    local t = {}
    for k, v in pairs(it) do t[k] = v end
    return t
end

function Game.Init()
    Game.tray = Tray.New()
    Game.battle = Battle.New(Game)
    Game.listeners = Game.listeners or {}
    Game.best = 0
    Game.clock = 0
    Game.Reset()
end

function Game.Reset()
    Game.state = "prep"
    Game.paused = false
    Game.gold = 0
    Game.wave = 1
    Game.bag = {}
    for i, it in ipairs(Config.START_BAG) do Game.bag[i] = copyItem(it) end
    Game.handSize = Config.HAND_SIZE
    Game.throwsLeft = Config.THROWS_PER_WAVE
    Game.raises = 0
    Game.luck = 0
    Game.outcome = nil
    Game.resolveT = -1
    Game.applied = {}
    Game.autoStartT = -1
    Game.summonQ, Game.summonIdx, Game.summonT = {}, 1, 0
    Game.rewardOptions = {}
    Game.battle:Reset()
    Game.battle.wave = 1
    Game.tray.count = 0
    Game.tray.rolling = false
    Game.dirty = true
    print("[Game] Reset")
end

function Game.MarkDirty() Game.dirty = true end

function Game.Emit(evt)
    local fn = Game.listeners[evt]
    if fn then fn() end
end

function Game.AddGold(n, x, y)
    Game.gold = Game.gold + n
    if x then Game.battle:Particle("coin", x, y, 0, -60, 0.6, 5, Config.PAL.luck) end
    Game.dirty = true
end

---------------------------------------------------------------------------
-- 抓一把 / 加注
---------------------------------------------------------------------------
function Game.Busy()
    return Game.tray.rolling or Game.resolveT >= 0
end

function Game.CanThrow()
    return Game.state == "prep" and not Game.paused and Game.throwsLeft >= 1 and not Game.Busy()
end

function Game.Throw()
    if not Game.CanThrow() then return false end
    Game.throwsLeft = Game.throwsLeft - 1
    Game.autoStartT = -1
    local hand = Combo.Grab(Game.bag, Game.handSize)
    local heads = {}
    for i, it in ipairs(hand) do
        if it.kind == "coin" then
            local def = Config.COINS[it.type]
            heads[i] = def.alwaysHeads or math.random() < 0.5
        end
    end
    Game.tray:Throw(hand, heads)
    -- 转运保底：本把骰子全部落成 6
    Game.lucky = Game.luck >= Config.LUCK_MAX
    if Game.lucky then
        for i = 1, Game.tray.count do
            local o = Game.tray.items[i]
            if o.kind == "die" then o.rigTo = 6 end
        end
        Game.luck = 0
    end
    Game.dirty = true
    return true
end

function Game.RaiseCost()
    return Config.RAISE_COST + Game.raises * Config.RAISE_STEP
end

function Game.CanRaise()
    return Game.state == "prep" and not Game.paused and Game.gold >= Game.RaiseCost()
end

function Game.Raise()
    if not Game.CanRaise() then return false end
    Game.gold = Game.gold - Game.RaiseCost()
    Game.raises = Game.raises + 1
    Game.throwsLeft = Game.throwsLeft + 1
    Game.autoStartT = -1
    Game.dirty = true
    print("[Game] Raise: +1 throw")
    return true
end

---------------------------------------------------------------------------
-- 结算（落定后按时间轴逐步演出 + 生效）
---------------------------------------------------------------------------
local function beginResolve()
    local tray = Game.tray
    tray:PairDice()
    local out = Combo.Resolve(tray.items, tray.count)
    Game.outcome = out
    Game.resolveT = 0
    Game.applied.coins, Game.applied.pair, Game.applied.dice, Game.applied.cards, Game.applied.summon = false, false, false, false, false
    print(string.format("[Game] Resolve: squads=%d total=%d dice=%s cards=%s flush=%s royal=%s gold=%d",
        #out.squads, out.total, tostring(out.dicePattern), tostring(out.cardPattern), tostring(out.flushSuit), tostring(out.royal), out.gold))

    -- 预先算好每张牌的角标文字（演出时只读，不在每帧拼字符串）
    for i = 1, tray.count do tray.items[i].badge = nil end
    for _, sq in ipairs(out.squads) do
        if not sq.copied and not sq.divine then
            local o = tray.items[sq.card]
            o.badge = "×" .. sq.count
            o.badgeT = -RESOLVE_AT.pair
        end
    end
    for _, c in ipairs(out.coins) do
        local o = tray.items[c.idx]
        o.coinText, o.coinGood = c.text, c.good
    end
    -- 横幅队列
    if Game.lucky then tray:AddBanner(0.0, "转运！", Config.PAL.luck, true) end
    if out.dicePattern then
        local info = Config.COMBOS[out.dicePattern]
        tray:AddBanner(RESOLVE_AT.dice, info.name .. "·" .. info.short, Config.PAL.luck, out.dicePattern ~= "pair_dice")
    end
    if out.cardPattern then
        local info = Config.COMBOS[out.cardPattern]
        tray:AddBanner(RESOLVE_AT.cards, info.name .. "·" .. info.short, Config.FACES.sword.color, out.cardPattern == "trips_card")
    end
    if out.royal then tray:AddBanner(RESOLVE_AT.cards + 0.15, "王室顺·全军↑", Config.PAL.luck, true) end
    if out.flushSuit then
        tray:AddBanner(RESOLVE_AT.cards + 0.3, "同花·" .. Config.SUITS[out.flushSuit].name .. "×2", Config.FACES.shield.color, false)
    end
    if out.total >= 8 then tray:AddBanner(RESOLVE_AT.summon, "军团！×" .. out.total, Config.PAL.luck, true) end
end

local function stepResolve(dt)
    if Game.resolveT < 0 then return end
    Game.resolveT = Game.resolveT + dt
    local out, ap, tray, b = Game.outcome, Game.applied, Game.tray, Game.battle
    local t = Game.resolveT

    if not ap.coins and t >= RESOLVE_AT.coins then
        ap.coins = true
        for _, c in ipairs(out.coins) do
            local o = tray.items[c.idx]
            o.glow = c.good and Config.PAL.luck or (c.good == false and Config.PAL.bad or nil)
            o.glowT = 0
        end
    end
    if not ap.pair and t >= RESOLVE_AT.pair then
        ap.pair = true
        for i = 1, tray.count do
            local o = tray.items[i]
            if o.kind == "die" and o.pair then o.glow = Config.PAL.luck; o.glowT = 0 end
        end
    end
    if not ap.cards and t >= RESOLVE_AT.cards then
        ap.cards = true
        for _, sq in ipairs(out.squads) do
            local o = tray.items[sq.card]
            if o and o.kind == "card" then o.glow = Config.FACES[sq.unit].color; o.glowT = 0 end
        end
    end
    if not ap.summon and t >= RESOLVE_AT.summon then
        ap.summon = true
        if out.gold > 0 then Game.AddGold(out.gold, Battle.W / 2, Battle.WALL_Y - 30) end
        Game.luck = math.min(Config.LUCK_MAX, Game.luck + out.luckDelta)
        if out.total <= Config.LUCK_BAD and not Game.lucky then Game.luck = math.min(Config.LUCK_MAX, Game.luck + 1) end
        Game.throwsLeft = Game.throwsLeft + out.extraThrow
        if out.haste > 0 then b.waveSpd = b.waveSpd + out.haste end
        if out.royal then b.waveAtk = b.waveAtk + Config.ROYAL_ATK end
        if out.flushSuit then b.flushSuit = out.flushSuit end
        if out.wallDelta ~= 0 then b.wallHp = math.max(1, b.wallHp + out.wallDelta) end
        -- 逐个入场（军团集结的节奏感），不在同一帧全部生成
        for _, sq in ipairs(out.squads) do
            for _ = 1, sq.count do
                Game.summonQ[#Game.summonQ + 1] = sq
            end
            local o = tray.items[sq.card]
            if o then o.lift = 0.001 end          -- 牌「飞」向战场
        end
        Game.summonT = 0
        Game.dirty = true
    end
    if t >= RESOLVE_AT.summon + 0.45 and Game.summonIdx > #Game.summonQ then
        Game.resolveT = -1
        if Game.throwsLeft <= 0 then Game.autoStartT = Config.AUTO_START_DELAY end
        Game.dirty = true
    end
end

---------------------------------------------------------------------------
-- 开战 / 波次
---------------------------------------------------------------------------
function Game.CanStartBattle()
    return Game.state == "prep" and not Game.Busy() and not Game.paused
end

function Game.StartBattle()
    if not Game.CanStartBattle() then return false end
    Game.state = "battle"
    Game.autoStartT = -1
    Game.battle:StartWave(Game.wave)
    Game.dirty = true
    Game.Emit("state")
    return true
end

local function rollRewards()
    local pool = {}
    for _, r in ipairs(Config.REWARDS) do
        if not (r.id == "hand" and Game.handSize >= Config.MAX_HAND) then pool[#pool + 1] = r end
    end
    for i = #pool, 2, -1 do
        local j = math.random(i)
        pool[i], pool[j] = pool[j], pool[i]
    end
    Game.rewardOptions = { pool[1], pool[2], pool[3] }
end

local SUIT_KEYS = { "S", "H", "C", "D" }

function Game.PickReward(i)
    local r = Game.rewardOptions[i]
    if Game.state ~= "reward" or not r then return end
    print("[Game] Pick reward " .. r.id)
    if r.item then
        local it = copyItem(r.item)
        if it.kind == "card" and not it.suit then it.suit = SUIT_KEYS[math.random(4)] end
        Game.bag[#Game.bag + 1] = it
    elseif r.id == "hand" then
        Game.handSize = math.min(Config.MAX_HAND, Game.handSize + 1)
    elseif r.id == "wall" then
        Game.battle.wallMax = Game.battle.wallMax + 6
        Game.battle.wallHp = Game.battle.wallMax
    end
    Game.NextWave()
end

function Game.NextWave()
    Game.wave = Game.wave + 1
    Game.battle.wave = Game.wave
    Game.throwsLeft = Config.THROWS_PER_WAVE
    Game.raises = 0
    Game.state = "prep"
    Game.dirty = true
    Game.Emit("state")
end

function Game.Update(dt)
    dt = math.min(dt, 0.05)              -- 切后台回来防穿越/连发
    Game.clock = Game.clock + dt         -- 纯表现用时钟
    if Game.paused then return end
    Game.tray:Update(dt)
    if Game.tray.justSettled then beginResolve() end
    stepResolve(dt)
    -- 召唤队列：每 0.07 秒入场一个
    if Game.summonIdx <= #Game.summonQ then
        Game.summonT = Game.summonT - dt
        while Game.summonT <= 0 and Game.summonIdx <= #Game.summonQ do
            local sq = Game.summonQ[Game.summonIdx]
            Game.summonIdx = Game.summonIdx + 1
            Game.battle:Summon(sq.unit, sq.star, sq.suit)
            Game.summonT = Game.summonT + 0.07
        end
        if Game.summonIdx > #Game.summonQ then
            for i = #Game.summonQ, 1, -1 do Game.summonQ[i] = nil end
            Game.summonIdx = 1
        end
    end
    -- 牌飞向战场（纯表现）
    for i = 1, Game.tray.count do
        local o = Game.tray.items[i]
        if o.lift and o.lift > 0 then o.lift = o.lift + dt end
    end

    Game.battle:Update(dt)

    if Game.state == "prep" then
        if Game.autoStartT >= 0 then
            Game.autoStartT = Game.autoStartT - dt
            if Game.autoStartT <= 0 then Game.StartBattle() end
        end
    elseif Game.state == "battle" then
        if Game.battle.wallHp <= 0 then
            Game.state = "over"
            Game.best = math.max(Game.best, Game.wave)
            Game.dirty = true
            print("[Game] Game over at wave " .. Game.wave)
            Game.Emit("state")
        elseif Game.battle:IsWaveClear() then
            Game.battle:EndWave()
            if Game.wave >= Config.RUN_WAVES then
                Game.state = "win"
                Game.best = math.max(Game.best, Game.wave)
                print("[Game] Run cleared!")
            else
                Game.state = "reward"
                rollRewards()
                print("[Game] Wave clear " .. Game.wave)
            end
            Game.dirty = true
            Game.Emit("state")
        end
    end
end

return Game
