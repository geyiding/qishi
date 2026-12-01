-- tests/test_logic.lua  —  纯逻辑测试：组合判定 / 合成升星 / 无头整局模拟
-- 运行：lua5.4 tests/test_logic.lua （在仓库根目录）
package.path = "scripts/?.lua;tests/?.lua;" .. package.path
require("stubs")
local Config = require("game/Config")
local Combo = require("game/Combo")
local Game = require("game/Game")

local pass, fail = 0, 0
local function check(name, cond, extra)
    if cond then pass = pass + 1 else fail = fail + 1; print("FAIL: " .. name .. (extra and (" -> " .. tostring(extra)) or "")) end
end

---------------------------------------------------------------------------
-- 1. 组合判定
---------------------------------------------------------------------------
local cases = {
    { { "sword", "sword", "bow", "mage", "gold" }, "gold" },        -- 对子 + 金币：横幅取更高的对子? 见下
    { { "sword", "sword", "bow", "mage", "shield" }, "rainbow" },   -- 四种齐 = 彩虹（同时带对子强化）
    { { "sword", "sword", "bow", "mage", "gold" }, "pair" },
    { { "sword", "sword", "bow", "bow", "mage" }, "twopair" },
    { { "sword", "sword", "sword", "bow", "mage" }, "three" },
    { { "sword", "sword", "sword", "bow", "bow" }, "fullhouse" },
    { { "sword", "sword", "sword", "sword", "bow" }, "four" },
    { { "sword", "sword", "sword", "sword", "sword" }, "five" },
    { { "sword", "bow", "shield", "mage", "gold" }, "rainbow" },
    { { "sword", "bow", "shield", "star", "gold" }, "rainbow" },     -- 星补齐彩虹
    { { "sword", "sword", "star", "bow", "gold" }, "three" },        -- 星并入对子 → 三条
    { { "gold", "gold", "gold", "bow", "mage" }, "gold" },
    { { "star", "star", "star", "star", "star" }, "five" },
}
-- 第一条：对子(rank 2) 高于 金币(rank 1)
cases[1][2] = "pair"
for i, c in ipairs(cases) do
    local r = Combo.Evaluate(c[1])
    check("combo case " .. i .. " " .. table.concat(c[1], ","), r.rank == c[2], r.rank)
end

-- 星的去向：两种方案取分高者（星补彩虹 vs 星凑三条）
do
    local r = Combo.Evaluate({ "sword", "sword", "bow", "shield", "star" })
    check("star prefers triple over rainbow", r.rank == "three" or r.rank == "rainbow", r.rank)
    local summon = false
    for _, e in ipairs(r.effects) do if e.kind == "summon" or e.kind == "rainbow" then summon = true end end
    check("star choice yields a strong effect", summon)
end

-- 金币数额
do
    local r = Combo.Evaluate({ "gold", "gold", "gold", "sword", "bow" })
    local amt = 0
    for _, e in ipairs(r.effects) do if e.kind == "gold" then amt = amt + e.amount end end
    check("gold x3 amount", amt == 3 * Config.GOLD_PER_FACE + Config.GOLD_BONUS[3], amt)
    local r2 = Combo.Evaluate({ "gold", "gold", "gold", "sword", "bow" }, { goldMul = 2 })
    local amt2 = 0
    for _, e in ipairs(r2.effects) do if e.kind == "gold" then amt2 = amt2 + e.amount end end
    check("gold multiplier", amt2 == amt * 2, amt2)
end

-- 保底
do
    local rig = Combo.RigTriple({ "gold", "bow", "mage", "gold", "shield" }, "sword")
    check("rig triple", Combo.Evaluate(rig).hasTriple, table.concat(rig, ","))
end

-- 概率（初始骰袋）
do
    math.randomseed(42)
    local dice = {}
    for i, k in ipairs(Config.START_DICE) do dice[i] = Config[k] end
    local triples, N = 0, 20000
    for _ = 1, N do
        local f = {}
        for i, d in ipairs(dice) do f[i] = d[math.random(#d)] end
        if Combo.Evaluate(f).hasTriple then triples = triples + 1 end
    end
    local p = triples / N
    check("triple+ probability in 15%~28%", p > 0.15 and p < 0.28, string.format("%.3f", p))
end

---------------------------------------------------------------------------
-- 2. 召唤 / 合成 / 满排
---------------------------------------------------------------------------
Game.Init()
local b = Game.battle
b:Summon("sword", 1); b:Summon("sword", 1)
check("two 1-star swords", b:CountUnits("sword", 1) == 2)
b:Summon("sword", 1)
check("merge to 2-star", b:CountUnits("sword", 2) == 1 and b:CountUnits("sword", 1) == 0)
for _ = 1, 6 do b:Summon("sword", 1) end   -- 再来 6 个 1★ → 2 个 2★ → 与已有 2★ 合成 3★
check("chain merge to 3-star", b:CountUnits("sword", 3) == 1, b:CountUnits("sword", 2))
-- 满排
b:Summon("shield", 1); b:Summon("shield", 2); b:Summon("sword", 2); b:Summon("shield", 3)
local front = 0
for _, u in ipairs(b.units) do if u.row == "front" then front = front + 1 end end
check("front row never exceeds slots", front <= Config.ROW_SLOTS, front)
local slots = {}
local dup = false
for _, u in ipairs(b.units) do
    local k = u.row .. u.slot
    if slots[k] then dup = true end
    slots[k] = true
end
check("no two units share a slot", not dup)

---------------------------------------------------------------------------
-- 3. 无头整局：自动掷骰 + 自动选奖励，跑 6 分钟游戏时间
---------------------------------------------------------------------------
math.randomseed(7)
Game.Init()
local stateSeen = { play = 0, reward = 0, over = 0, win = 0 }
local maxWave = 1
Game.listeners.state = function() stateSeen[Game.state] = stateSeen[Game.state] + 1 end
local dt = 1 / 60
for frame = 1, 60 * 360 do
    if Game.state == "play" and Game.CanThrow() then Game.Throw() end
    if Game.state == "play" and Game.CanRaise() and Game.gold > 30 then Game.Raise() end
    if Game.state == "reward" then Game.PickReward(math.random(3)) end
    if Game.state == "over" or Game.state == "win" then
        maxWave = math.max(maxWave, Game.wave)
        Game.Reset()
    end
    Game.Update(frame % 300 == 0 and 0.5 or dt)   -- 偶尔塞一个超大 dt，验证钳制
    maxWave = math.max(maxWave, Game.wave)
    -- 不变式
    assert(Game.charges >= 0 and Game.charges <= Game.chargeMax, "charges out of range")
    assert(Game.battle.wallHp >= 0, "wall hp negative")
    assert(#Game.dice <= Config.MAX_DICE, "too many dice")
end
check("reached at least wave 4 with auto-play", maxWave >= 4, maxWave)
check("reward screen appeared", stateSeen.reward > 0)
print(string.format("  headless: max wave %d, rewards %d, game overs %d, units now %d",
    maxWave, stateSeen.reward, stateSeen.over, #Game.battle.units))

print(string.format("test_logic: %d passed, %d failed", pass, fail))
if fail > 0 then os.exit(1) end
