-- tests/test_logic.lua  —  纯逻辑测试：抓取 / 结算 / 物理 / 召唤合成 / 无头整局
-- 运行（仓库根目录）：lua5.4 tests/test_logic.lua
package.path = "scripts/?.lua;tests/?.lua;" .. package.path
require("stubs")
local realPrint = print
print = function() end
local Config = require("game/Config")
local Combo = require("game/Combo")
local Tray = require("game/Tray")
local Game = require("game/Game")

local pass, fail = 0, 0
local function check(name, cond, extra)
    if cond then pass = pass + 1 else fail = fail + 1; realPrint("FAIL: " .. name .. (extra ~= nil and (" -> " .. tostring(extra)) or "")) end
end

-- 构造一个「已落定」的桌面
local function table_(spec)
    local items = {}
    for i, s in ipairs(spec) do
        local o = { kind = s.kind, src = s, value = s.value, heads = s.heads, pair = s.pair }
        items[i] = o
    end
    return items, #items
end

---------------------------------------------------------------------------
-- 1. 结算规则
---------------------------------------------------------------------------
do -- 骰子归属 → 兵数 = ceil(点数和 / 3)
    local items, n = table_({
        { kind = "card", rank = "J", suit = "S" },
        { kind = "die", type = "normal", value = 6, pair = 1 },
        { kind = "die", type = "normal", value = 4, pair = 1 },
    })
    local out = Combo.Resolve(items, n)
    check("pips 10 -> 4 soldiers x1.0", out.squads[1].count == 4, out.squads[1].count)
    check("no dice pattern for 6,4", out.dicePattern == nil, out.dicePattern)
end
do -- 骰子对子 ×1.5
    local items, n = table_({
        { kind = "card", rank = "K", suit = "H" },
        { kind = "die", type = "normal", value = 5, pair = 1 },
        { kind = "die", type = "normal", value = 5, pair = 1 },
    })
    local out = Combo.Resolve(items, n)
    check("dice pair pattern", out.dicePattern == "pair_dice", out.dicePattern)
    check("pair x1.5 (4 -> 6)", out.squads[1].count == 6, out.squads[1].count)
    check("K summons shield(骑士)", out.squads[1].unit == "shield")
end
do -- 豹子 +1★，666 额外神兵
    local items, n = table_({
        { kind = "card", rank = "Q", suit = "C" },
        { kind = "die", type = "normal", value = 3, pair = 1 },
        { kind = "die", type = "normal", value = 3, pair = 1 },
        { kind = "die", type = "normal", value = 3, pair = 1 },
    })
    local out = Combo.Resolve(items, n)
    check("leopard", out.dicePattern == "leopard", out.dicePattern)
    check("leopard +1 star", out.squads[1].star == 2, out.squads[1].star)
    items[2].value, items[3].value, items[4].value = 6, 6, 6
    out = Combo.Resolve(items, n)
    check("666 pattern", out.dicePattern == "six", out.dicePattern)
    check("666 divine squad", out.squads[#out.squads].divine == true)
end
do -- 顺子：本波多抓一把
    local items, n = table_({
        { kind = "card", rank = "A", suit = "S" },
        { kind = "die", type = "normal", value = 4, pair = 1 },
        { kind = "die", type = "normal", value = 5, pair = 1 },
        { kind = "die", type = "normal", value = 6, pair = 1 },
    })
    local out = Combo.Resolve(items, n)
    check("straight", out.dicePattern == "straight" and out.extraThrow == 1, out.dicePattern)
end
do -- 牌对子 +1★、王室顺、同花、大王
    local items, n = table_({
        { kind = "card", rank = "J", suit = "H" },
        { kind = "card", rank = "J", suit = "H" },
        { kind = "card", rank = "Q", suit = "H" },
        { kind = "card", rank = "W", suit = "S" },
        { kind = "die", type = "normal", value = 2, pair = 1 },
    })
    local out = Combo.Resolve(items, n)
    check("joker becomes J -> trips", out.cardPattern == "trips_card", out.cardPattern)
    check("flush hearts", out.flushSuit == "H", out.flushSuit)
    check("trips J star 3", out.squads[1].star == 3, out.squads[1].star)
    check("no royal without K", out.royal == false)
    items[4].src = { kind = "card", rank = "K", suit = "D" }
    out = Combo.Resolve(items, n)
    check("royal J+Q+K", out.royal == true)
    check("pair of J -> +1 star", out.squads[1].star == 2, out.squads[1].star)
end
do -- 硬币
    local items, n = table_({
        { kind = "card", rank = "J", suit = "S" },
        { kind = "die", type = "normal", value = 6, pair = 1 },
        { kind = "coin", type = "gambler", heads = true },
        { kind = "coin", type = "copper", heads = true },
        { kind = "coin", type = "lucky", heads = false },
        { kind = "coin", type = "copy", heads = true },
    })
    local out = Combo.Resolve(items, n)
    check("gambler heads x2 (2 -> 4)", out.squads[1].count == 4, out.squads[1].count)
    check("copper +3 gold", out.gold == 3, out.gold)
    check("lucky tails -> luck +1", out.luckDelta == 1)
    check("copy coin duplicates squad", #out.squads == 2 and out.squads[2].copied)
    check("coin labels", #out.coins == 4 and out.coins[1].text == "兵×2")
end

---------------------------------------------------------------------------
-- 2. 抓一把：保证至少 1 牌 + 1 骰，不重复
---------------------------------------------------------------------------
do
    math.randomseed(3)
    local ok = true
    for _ = 1, 500 do
        local hand = Combo.Grab(Config.START_BAG, Config.HAND_SIZE)
        local c, d, seen = 0, 0, {}
        for _, it in ipairs(hand) do
            if it.kind == "card" then c = c + 1 end
            if it.kind == "die" then d = d + 1 end
            if seen[it] then ok = false end
            seen[it] = true
        end
        if c < 1 or d < 1 or #hand ~= Config.HAND_SIZE then ok = false end
    end
    check("grab guarantees card+die, no duplicates", ok)
end

---------------------------------------------------------------------------
-- 3. 牌桌物理：不出界、会停、硬币落在决定好的一面、保底骰
---------------------------------------------------------------------------
do
    local bad, slow, rigOk = 0, 0, true
    local hist = { 0, 0, 0, 0, 0, 0 }
    for seed = 1, 120 do
        math.randomseed(seed)
        local t = Tray.New()
        local hand = { { kind = "card", rank = "J" }, { kind = "die", type = "normal" }, { kind = "die", type = "normal" },
            { kind = "coin", type = "copper" }, { kind = "card", rank = "K" }, { kind = "die", type = "lead" } }
        t:Throw(hand, { nil, nil, nil, seed % 2 == 0, nil, nil })
        if seed % 10 == 0 then t.items[2].rigTo = 6 end
        local time = 0
        while t.rolling and time < 6 do t:Update(1 / 60); time = time + 1 / 60 end
        if time > 3 then slow = slow + 1 end
        for i = 1, t.count do
            local o = t.items[i]
            if o.x < 0 or o.x > Tray.W or o.y < 0 or o.y > Tray.D then bad = bad + 1 end
            if o.kind == "coin" and math.abs(math.cos(o.flip) - (o.heads and 1 or -1)) > 0.01 then bad = bad + 1 end
            if o.kind == "die" and i == 2 then hist[o.value] = hist[o.value] + 1 end
            if o.kind == "die" and i == 6 and o.value < 4 then bad = bad + 1 end   -- 灌铅骰只出 4~6
        end
        if seed % 10 == 0 and t.items[2].value ~= 6 then rigOk = false end
    end
    check("items stay on table, coins land on decided side, lead die 4-6", bad == 0, bad)
    check("throws settle within 3s", slow == 0, slow)
    check("pity rig forces 6", rigOk)
    local mn, mx = 1e9, 0
    for _, v in ipairs(hist) do mn = math.min(mn, v); mx = math.max(mx, v) end
    check("every die face occurs", mn > 0, table.concat(hist, ","))
end

---------------------------------------------------------------------------
-- 4. 召唤 / 合成 / 满员
---------------------------------------------------------------------------
Game.Init()
local b = Game.battle
b:Summon("sword", 1, "S"); b:Summon("sword", 1, "H")
check("two 1-star swords", b:CountUnits("sword", 1) == 2)
b:Summon("sword", 1, "S")
check("merge to 2-star", b:CountUnits("sword", 2) == 1 and b:CountUnits("sword", 1) == 0)
for _ = 1, 6 do b:Summon("sword", 1, "S") end
check("chain merge to 3-star", b:CountUnits("sword", 3) == 1, b:CountUnits("sword", 2))
for _ = 1, 20 do b:Summon("shield", 1, "D"); b:Summon("mage", 1, "C"); b:Summon("bow", 1, "S") end
local rows, dup, slots = { front = 0, back = 0 }, false, {}
for _, u in ipairs(b.units) do
    rows[u.row] = rows[u.row] + 1
    local k = u.row .. u.slot
    if slots[k] then dup = true end
    slots[k] = true
end
check("rows never exceed slots", rows.front <= Config.ROW_SLOTS and rows.back <= Config.ROW_SLOTS)
check("no two units share a slot", not dup)

---------------------------------------------------------------------------
-- 5. 无头整局：自动抓 / 自动开战 / 随机进货
---------------------------------------------------------------------------
math.randomseed(7)
Game.Init()
local seen = { prep = 0, battle = 0, reward = 0, over = 0, win = 0 }
Game.listeners.state = function() seen[Game.state] = seen[Game.state] + 1 end
local maxWave = 1
for frame = 1, 30 * 900 do
    if Game.CanThrow() then Game.Throw() end
    if Game.state == "reward" then Game.PickReward(math.random(3)) end
    if Game.state == "over" or Game.state == "win" then maxWave = math.max(maxWave, Game.wave); Game.Reset() end
    Game.Update(frame % 300 == 0 and 0.5 or 1 / 30)     -- 偶尔塞超大 dt，验证钳制
    maxWave = math.max(maxWave, Game.wave)
    assert(Game.throwsLeft >= 0, "throwsLeft negative")
    assert(Game.battle.wallHp >= 0, "wall hp negative")
    assert(#Game.battle.units <= Config.ROW_SLOTS * 2, "too many units")
end
check("auto-play reaches wave 4+", maxWave >= 4, maxWave)
check("battle + reward phases happen", seen.battle > 0 and seen.reward > 0)
realPrint(string.format("  headless: max wave %d, battles %d, rewards %d, overs %d, wins %d",
    maxWave, seen.battle, seen.reward, seen.over, seen.win))

realPrint(string.format("test_logic: %d passed, %d failed", pass, fail))
if fail > 0 then os.exit(1) end
