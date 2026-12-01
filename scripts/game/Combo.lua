-- Combo.lua
-- 纯逻辑：一把落定后的桌面 → 结算结果。不依赖引擎，可在纯 Lua 测试里跑。
--
-- 结算顺序（与演出顺序一致）：
--   ① 硬币翻面：金币 / 兵数修正 / 倍率 / 复制 / 本波增益
--   ② 骰子：就近归属到牌 → 每张牌兵数 = ceil(归属点数和 / 3)，至少 1；骰型（对子/豹子/顺子/666）
--   ③ 牌型：对子 / 三条（升星）、同花（属性×2）、王室顺（本波全军攻击 +30%）
--   ④ 产出召唤清单 squads：{ unit, star, suit, count, card = 桌上下标 }

local Config = require("game/Config")

local Combo = {}

local ceil, floor, max, min = math.ceil, math.floor, math.max, math.min

--- @param items table[]  桌面物体（Tray.items 的前 count 个），需含 kind/src/value/heads/pair
--- @param count integer
--- @return table outcome
function Combo.Resolve(items, count)
    local out = {
        coins = {},          -- { idx, text, good }
        squads = {},
        cardPattern = nil,   -- pair_card / trips_card
        flushSuit = nil,
        royal = false,
        dicePattern = nil,   -- pair_dice / leopard / straight / six
        gold = 0,
        luckDelta = 0,
        extraThrow = 0,
        haste = 0,
        wallDelta = 0,
        total = 0,
        pips = {},           -- 每张牌（桌面下标）分到的点数
    }

    -- ① 硬币
    local bonus, mul, copy = 0, 1, false
    for i = 1, count do
        local o = items[i]
        if o.kind == "coin" then
            local t = o.src.type
            local heads = o.heads
            local text, good = "—", nil
            if t == "copper" then
                if heads then out.gold = out.gold + 3; text, good = "+3金", true end
            elseif t == "lucky" then
                if heads then bonus = bonus + 2; text, good = "兵+2", true
                else out.luckDelta = out.luckDelta + 1; text, good = "槽+1", true end
            elseif t == "gambler" then
                if heads then mul = mul * 2; text, good = "兵×2", true
                else mul = mul * 0.5; text, good = "兵×0.5", false end
            elseif t == "copy" then
                if heads then copy = true; text, good = "复制", true end
            elseif t == "eagle" then
                out.gold = out.gold + 5; text, good = "+5金", true
            elseif t == "berserk" then
                if heads then out.haste = out.haste + 0.3; text, good = "攻速↑", true
                else out.wallDelta = out.wallDelta - 1; text, good = "城墙-1", false end
            end
            out.coins[#out.coins + 1] = { idx = i, text = text, good = good }
        end
    end

    -- ② 牌：先确定每张牌的点数（大王 = 本把最多的点数，没有则当 J）
    local rankCount = { J = 0, Q = 0, K = 0, A = 0 }
    local suitCount = { S = 0, H = 0, C = 0, D = 0 }
    local cards = {}
    for i = 1, count do
        local o = items[i]
        if o.kind == "card" then
            cards[#cards + 1] = i
            if o.src.rank ~= "W" then rankCount[o.src.rank] = rankCount[o.src.rank] + 1 end
        end
    end
    local wildRank, wildN = "J", -1
    for _, r in ipairs({ "J", "Q", "K", "A" }) do
        if rankCount[r] > wildN then wildRank, wildN = r, rankCount[r] end
    end
    local rankOf = {}
    for _, i in ipairs(cards) do
        local r = items[i].src.rank
        if r == "W" then r = wildRank; rankCount[r] = rankCount[r] + 1 end
        rankOf[i] = r
        local s = items[i].src.suit or "S"
        suitCount[s] = suitCount[s] + 1
    end

    -- ③ 骰子：归属 + 骰型
    local valueCount = {}
    local dice = 0
    for i = 1, count do
        local o = items[i]
        if o.kind == "die" and o.value then
            dice = dice + 1
            valueCount[o.value] = (valueCount[o.value] or 0) + 1
            if o.pair then out.pips[o.pair] = (out.pips[o.pair] or 0) + o.value end
            local def = Config.DICE_TYPES[o.src.type]
            if def and def.goldPips then out.gold = out.gold + o.value end
        end
    end
    local maxSame, maxVal = 0, 0
    for v, n in pairs(valueCount) do
        if n > maxSame or (n == maxSame and v > maxVal) then maxSame, maxVal = n, v end
    end
    local starBonusAll = 0
    if maxSame >= 3 then
        if maxVal == 6 then out.dicePattern = "six" else out.dicePattern = "leopard" end
        starBonusAll = 1
    elseif maxSame == 2 then
        out.dicePattern = "pair_dice"
        mul = mul * Config.DICE_PAIR_MUL
    end
    -- 顺子：任意三个连号
    for v = 1, 4 do
        if valueCount[v] and valueCount[v + 1] and valueCount[v + 2] then
            if not out.dicePattern or out.dicePattern == "pair_dice" then out.dicePattern = "straight" end
            out.extraThrow = 1
            break
        end
    end

    -- ④ 牌型
    local bestRankN = 0
    for _, n in pairs(rankCount) do bestRankN = max(bestRankN, n) end
    if bestRankN >= 3 then out.cardPattern = "trips_card" elseif bestRankN == 2 then out.cardPattern = "pair_card" end
    for s, n in pairs(suitCount) do
        if n >= 3 then out.flushSuit = s end
    end
    out.royal = rankCount.J > 0 and rankCount.Q > 0 and rankCount.K > 0

    -- ⑤ 召唤清单
    local bestSquad
    for k, i in ipairs(cards) do
        local r = rankOf[i]
        local pips = out.pips[i] or 0
        local n = max(1, ceil(pips / Config.PIPS_PER_SOLDIER))
        if k == 1 then n = n + bonus end
        n = max(1, floor(n * mul + 0.5))
        local star = 1 + starBonusAll
        if rankCount[r] >= 3 then star = star + 2 elseif rankCount[r] == 2 then star = star + 1 end
        star = min(3, star)
        local sq = { unit = Config.RANKS[r].unit, star = star, suit = items[i].src.suit or "S", count = n, card = i }
        out.squads[#out.squads + 1] = sq
        out.total = out.total + n
        if not bestSquad or n > bestSquad.count then bestSquad = sq end
    end
    if copy and bestSquad then
        local c = { unit = bestSquad.unit, star = bestSquad.star, suit = bestSquad.suit, count = bestSquad.count, card = bestSquad.card, copied = true }
        out.squads[#out.squads + 1] = c
        out.total = out.total + c.count
    end
    if out.dicePattern == "six" then
        out.squads[#out.squads + 1] = { unit = "bow", star = 3, suit = "S", count = 1, card = cards[1], divine = true }
        out.total = out.total + 1
    end
    out.dice = dice
    return out
end

--- 抓一把：保证至少 1 张牌 + 1 颗骰子，其余随机，不放回
function Combo.Grab(bag, n)
    local idx = {}
    for i = 1, #bag do idx[i] = i end
    for i = #idx, 2, -1 do local j = math.random(i); idx[i], idx[j] = idx[j], idx[i] end
    local hand, used = {}, {}
    local function takeFirst(kind)
        for _, i in ipairs(idx) do
            if not used[i] and bag[i].kind == kind then used[i] = true; hand[#hand + 1] = bag[i]; return end
        end
    end
    takeFirst("card")
    takeFirst("die")
    for _, i in ipairs(idx) do
        if #hand >= n then break end
        if not used[i] then used[i] = true; hand[#hand + 1] = bag[i] end
    end
    -- 打乱顺序（影响出手位置/先后）
    for i = #hand, 2, -1 do local j = math.random(i); hand[i], hand[j] = hand[j], hand[i] end
    return hand
end

return Combo
