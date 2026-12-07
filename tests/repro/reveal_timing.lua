-- tests/repro/reveal_timing.lua — 测量「掷骰 → 结算演出」耗时
--
-- 审查报告里「物理投掷约 1.5~2 秒、结算演出约 7.8 秒」的出处。
-- avgRoll 是从点击投掷到骰子停稳（resolveT >= 0）的模拟时间；
-- avgRevealToSummary 是 Game.reveal.summon，即结算演出播放到"确认召唤"的时长。
--
-- 运行（仓库根目录）：lua5.4 tests/repro/reveal_timing.lua
-- v14 输出：trials=200 avgRoll(physics)=1.72s avgRevealToSummary=8.05s min=5.95 max=9.62

package.path = "scripts/?.lua;tests/?.lua;" .. package.path
require("stubs")
print = function() end
local Game = require("game/Game")
math.randomseed(7)
Game.Init(); Game.meta.tutorialDone = true
local sumS, sumRoll, n, maxS, minS = 0, 0, 0, 0, 1e9
for _ = 1, 200 do
  Game.Reset({ skipTutorial = true })
  Game.Throw()
  local t = 0
  while Game.resolveT < 0 and t < 20 do Game.Update(0.016); t = t + 0.016 end
  if Game.reveal then
    local s = Game.reveal.summon
    sumS = sumS + s; sumRoll = sumRoll + t; n = n + 1
    if s > maxS then maxS = s end
    if s < minS then minS = s end
  end
end
io.write(string.format("trials=%d avgRoll(physics)=%.2fs avgRevealToSummary=%.2fs min=%.2f max=%.2f\n",
  n, sumRoll / n, sumS / n, minS, maxS))
