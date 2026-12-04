-- tests/test_balance.lua — 蒙特卡洛整局数值平衡验证（N = 60 局）
package.path = "scripts/?.lua;tests/?.lua;" .. package.path
require("stubs")
local realPrint = print
print = function() end
local Config = require("game/Config")
local Game = require("game/Game")

local N = 60
local wins = 0
local waves = {}
local sumWave = 0
local boss5Pass = 0

math.randomseed(20261201)
for run = 1, N do
    Game.Init()
    Game.meta.tutorialDone = true
    Game.Reset({ skipTutorial = true })
    local steps = 0
    while Game.state ~= "win" and Game.state ~= "over" and steps < 30 * 1200 do
        steps = steps + 1
        while (Game.mysteryBoxes or 0) > 0 do
            Game.OpenMysteryBox()
        end
        if #(Game.equipInventory or {}) > 0 and #(Game.battle.units or {}) > 0 then
            local bestIdx, bestScore = nil, -1
            for i, u in ipairs(Game.battle.units) do
                if #(u.equips or {}) < (Config.MAX_UNIT_EQUIPS or 2) then
                    local sc = (u.star or 1) * 10 - #(u.equips or {})
                    if sc > bestScore then bestIdx, bestScore = i, sc end
                end
            end
            if bestIdx then
                Game.EquipFromInventory(1, bestIdx)
            end
        end
        if Game.state == "prep" then
            if Game.CountCurses() > 0 and Game.gold >= Game.PurifyCost() then
                for i = 1, #Game.bag do
                    if Game.PurifyItem(i) then break end
                end
            end
            if Game.CanRaise() and Game.throwsLeft == 0 and Game.gold >= Game.RaiseCost() then
                Game.Raise()
            elseif Game.CanThrow() then
                Game.Throw()
            end
        elseif Game.state == "reward" then
            Game.PickReward(math.random(3))
        end
        if Game.IsWaitingRevealConfirm and Game.IsWaitingRevealConfirm() then
            Game.ConfirmReveal()
        end
        Game.Update(1 / 30)
    end
    if Game.state == "win" then wins = wins + 1 end
    if Game.wave > 5 or Game.state == "win" then boss5Pass = boss5Pass + 1 end
    waves[run] = Game.wave
    sumWave = sumWave + Game.wave
end

table.sort(waves)
local median = waves[math.floor(N / 2)]
local winRate = wins / N * 100
local avgWave = sumWave / N
realPrint(string.format("Monte Carlo N=%d: winRate=%.1f%% (%d/%d), avgWave=%.2f, medianWave=%d, wave5BossClear=%.1f%%",
    N, winRate, wins, N, avgWave, median, boss5Pass / N * 100))

if winRate < 20 or winRate > 85 then
    realPrint("WARN: winRate outside healthy 20%-85% target band!")
end
