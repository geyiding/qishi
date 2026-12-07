-- tests/repro/zombie_run.lua — 复现 P0「僵尸局」
--
-- 问题：输掉或通关后回标题，旧局还能「继续征战」，每次重进都再结算一次徽章。
-- 原因：Game.lua finishRun 不调用 EndWave，battle.active 一直为 true，
--       于是 Game.HasActiveRun() 在标题页仍返回 true，ExportRun 也还能导出。
--
-- 运行（仓库根目录）：lua5.4 tests/repro/zombie_run.lua
--
-- 修复前的输出（v14）：
--   after loss state= over medals= 12 runsPlayed= 1 battle.active= true
--   on title HasActiveRun= true ...
--   loop 1..3: medals 24 / 36 / 48，runsPlayed 2 / 3 / 4   <- 每次重进都再拿一次徽章
--   win? ... medals= 118，2 倍领取后 188，回标题 HasActiveRun= true
--   continue -> state= prep wave= 10                       <- 通关后还能从第 10 波继续
-- 修复后应该：回标题 HasActiveRun= false，徽章不再增加。

package.path = "scripts/?.lua;tests/?.lua;" .. package.path
require("stubs")
local realPrint = print
print = function() end
local Config = require("game/Config")
local Game = require("game/Game")
Game.Init()
Game.meta.tutorialDone = true

-- 失败路径：第 3 波城墙归零
Game.StartNewRun()
Game.wave = 3; Game.battle.wave = 3; Game.gold = 5
Game.StartBattle()
Game.battle.wallHp = 0
Game.Update(0.016)
realPrint("after loss state=", Game.state, "medals=", Game.meta.medals,
  "runsPlayed=", Game.meta.runsPlayed, "battle.active=", Game.battle.active)
realPrint("ExportRun at over:", Game.ExportRun() ~= nil)
Game.EnterTitle()
realPrint("on title HasActiveRun=", Game.HasActiveRun(), "ExportRun~=nil:", Game.ExportRun() ~= nil)
for i = 1, 3 do
  Game.ContinueOrStartRun()
  local st = Game.state
  Game.Update(0.016)
  realPrint(("loop %d: resumed=%s -> state=%s medals=%d runsPlayed=%d"):format(
    i, st, Game.state, Game.meta.medals, Game.meta.runsPlayed))
  Game.EnterTitle()
end

-- 通关路径：第 10 波直接清场
Game.StartNewRun()
Game.wave = Config.RUN_WAVES; Game.battle.wave = Game.wave
Game.StartBattle()
Game.battle.enemies = {}; Game.battle.queue = {}; Game.battle.queueIdx = 1
local okClear = Game.battle.IsWaveClear and Game.battle:IsWaveClear()
Game.Update(0.016)
realPrint("win? clear=", okClear, "state=", Game.state, "medals=", Game.meta.medals)
if Game.state == "win" then
  Game.ClaimDoubleVictory()
  realPrint("after 2x medals=", Game.meta.medals)
  Game.EnterTitle()
  realPrint("title HasActiveRun=", Game.HasActiveRun())
  Game.ContinueOrStartRun()
  realPrint("continue -> state=", Game.state, "wave=", Game.wave, "throwsLeft=", Game.throwsLeft)
end
