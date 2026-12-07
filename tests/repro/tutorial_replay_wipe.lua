-- tests/repro/tutorial_replay_wipe.lua — 复现 P0「重温教学关清档」
--
-- 问题：设置里的「重温教学关」（Screens.lua 2680、3835）不弹确认，直接调用
--       Game.StartTutorial()，当前局被清空；之后的自动存档会把空局写进存档。
--
-- 运行（仓库根目录）：lua5.4 tests/repro/tutorial_replay_wipe.lua
--
-- 修复前的输出（v14）：
--   before replay ExportRun wave= 6
--   after replay ExportRun= nil wave= 0     <- 第 6 波的进度没了
-- 修复方向：加确认弹窗、对局中隐藏入口，或教学关不覆盖正式局存档。

package.path = "scripts/?.lua;tests/?.lua;" .. package.path
require("stubs")
local realPrint = print
print = function() end
local Game = require("game/Game")
Game.Init()
Game.meta.tutorialDone = true
Game.Reset({ skipTutorial = true }); Game.wave = 6; Game.gold = 50
realPrint("before replay ExportRun wave=", Game.ExportRun().wave)
Game.StartTutorial()
realPrint("after replay ExportRun=", tostring(Game.ExportRun()), "wave=", Game.wave)
