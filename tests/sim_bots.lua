-- tests/sim_bots.lua — 机器人整局模拟（排查用，不是回归测试）
--
-- 用途：在纯 Lua 环境里用不同"打法"的机器人跑整局，看通关率、死在第几波、
--       骰子点数对胜负的影响、每波战斗时长等。docs/REVIEW_2026-12-07.md
--       「玩法与设计问题」一节的数字都来自这个脚本。
--
-- 用法（在仓库根目录运行）：
--   lua5.4 tests/sim_bots.lua <局数N> <打法mode> <随机种子seed>
--
-- 审查报告用的参数（v14 数值，改了平衡后结果会变）：
--   lua5.4 tests/sim_bots.lua 150 smart   11   -> 通关 46.7%
--   lua5.4 tests/sim_bots.lua 120 noshop  22   -> 通关 60.0%
--   lua5.4 tests/sim_bots.lua 120 noequip 21   -> 通关  6.7%
--   lua5.4 tests/sim_bots.lua 150 lazy    12   -> 通关  6.0%
--   150 局大约需要 1~2 分钟。
--
-- 打法 mode：
--   smart   和 tests/test_balance.lua 的机器人一致：开盲盒；装备给
--           "星级×10 − 已穿件数"最高的英雄；坐骑给第一个没坐骑的 3★；
--           备战时有钱就净化诅咒；英雄平均血量 < 72% 时选回血，否则随机选；
--           商店里坐骑/装备/英雄牌买得起就买，有诅咒就删。
--   noshop  同 smart，但商店什么都不买、不删牌。
--   noequip 同 smart，但从不穿装备、不上坐骑（商店照买）。
--   lazy    "什么都不操作"：不开盲盒、不穿装备、不净化、不逛商店，奖励随机选。
--
-- 输出：
--   win                通关率（打完第 10 波）
--   deathWave          失败局死在第几波的分布
--   avg summons/throw  每次掷骰平均召唤数（含硬币修正）；avg pips 是骰子点数
--   summonHist         每次召唤数的分布
--   winners/losers     通关局与失败局的平均点数；pips by wave3 是前 3 波累计点数
--   avg reveal sec     结算演出（卡池→骰子→老虎机→硬币）平均时长
--   battleSec          每波战斗平均秒数（模拟时间，1 倍速）
--   aliveUnitsAtStart  每波开战时存活英雄数
--
-- 原理：tests/stubs.lua 把引擎 API 打桩，Game 模块可以无界面运行；
--   这里 hook 了 Combo.Resolve 记录每次掷骰，然后按 1/30 秒步进 Game.Update，
--   在 prep / reward / shop 状态替玩家做决定。结算演出需要手动确认，
--   这里检测到 Game.IsWaitingRevealConfirm() 就立即确认。
--
-- 注意：机器人不是真人，数字看趋势和差距，不看绝对值。
--   改了机器人决策顺序会改变随机数消耗，同一种子的结果也会变。

package.path = "scripts/?.lua;tests/?.lua;" .. package.path
require("stubs")
local realPrint = print
print = function() end
local Config = require("game/Config")
local Game = require("game/Game")
local Combo = require("game/Combo")

local N = tonumber(arg[1]) or 60
local mode = arg[2] or "smart"
math.randomseed(tonumber(arg[3]) or 1)

local VALID = { smart = true, noshop = true, noequip = true, lazy = true }
if not VALID[mode] then
  realPrint("unknown mode: " .. tostring(mode) .. " (smart | noshop | noequip | lazy)")
  os.exit(1)
end

local usesBoxes = mode ~= "lazy"
local usesEquips = mode == "smart" or mode == "noshop"
local usesShop = mode == "smart" or mode == "noequip"

-- 统计每次掷骰：点数（diePips）和最终召唤数（total）
local sumHist = {}
local curRun
local origResolve = Combo.Resolve
Combo.Resolve = function(items, count)
  local out = origResolve(items, count)
  if curRun then
    local total = out.total or 0
    curRun.throws = curRun.throws + 1
    curRun.pips = curRun.pips + (out.diePips or 0)
    curRun.summons = curRun.summons + total
    local k = math.min(total, 12)
    sumHist[k] = (sumHist[k] or 0) + 1
  end
  return out
end

local deathWave, wins = {}, 0
local agg = { throws = 0, pips = 0, summons = 0 }
local winPips, losePips, winN, loseN = 0, 0, 0, 0
local winEarly, loseEarly = 0, 0
local battleTime, battleCnt = {}, {}
local revealTime, revealCnt = 0, 0
local unitsAtStart, unitsCnt = {}, {}

local function avgHpRatio()
  local sum, cnt = 0, 0
  for _, u in ipairs((Game.battle and Game.battle.units) or {}) do
    if not u.dead and (u.maxHp or 0) > 0 then
      sum = sum + (u.hp or u.maxHp) / u.maxHp
      cnt = cnt + 1
    end
  end
  return cnt > 0 and sum / cnt or 1
end

for _ = 1, N do
  Game.Init()
  Game.meta.tutorialDone = true
  Game.Reset({ skipTutorial = true })
  curRun = { throws = 0, pips = 0, summons = 0, earlyPips = 0 }
  local steps, bt, lastState = 0, 0, nil

  while Game.state ~= "win" and Game.state ~= "over" and steps < 30 * 2400 do
    steps = steps + 1

    -- 随时可做的操作：开盲盒、穿装备、上坐骑
    if usesBoxes then
      while (Game.mysteryBoxes or 0) > 0 do Game.OpenMysteryBox() end
    end
    if usesEquips and #(Game.equipInventory or {}) > 0 and #(Game.battle.units or {}) > 0 then
      local bestIdx, bestScore = nil, -1
      for i, u in ipairs(Game.battle.units) do
        if #(u.equips or {}) < (Config.MAX_UNIT_EQUIPS or 2) then
          local sc = (u.star or 1) * 10 - #(u.equips or {})
          if sc > bestScore then bestIdx, bestScore = i, sc end
        end
      end
      if bestIdx then Game.EquipFromInventory(1, bestIdx) end
    end
    if usesEquips and #(Game.mountInventory or {}) > 0 then
      for i, u in ipairs(Game.battle.units) do
        if (u.star or 1) >= 3 and not u.mount then pcall(Game.EquipMount, 1, i) break end
      end
    end

    if Game.state == "prep" then
      if mode ~= "lazy" and Game.CountCurses() > 0 and Game.gold >= Game.PurifyCost() then
        for i = 1, #Game.bag do if Game.PurifyItem(i) then break end end
      end
      if Game.CanThrow() then Game.Throw() end
    elseif Game.state == "reward" then
      if mode ~= "lazy" then
        local pickIdx
        if avgHpRatio() < 0.72 then
          for idx, opt in ipairs(Game.rewardOptions or {}) do
            if opt.slot == "heal" then pickIdx = idx break end
          end
        end
        Game.PickReward(pickIdx or math.random(3))
      else
        Game.PickReward(math.random(#Game.rewardOptions))
      end
    elseif Game.state == "shop" then
      if usesShop then
        for idx, it in ipairs(Game.shopItems or {}) do
          if not it.sold and (it.kind == "mount" or it.kind == "equip" or it.kind == "card")
              and Game.gold >= (it.price or 0) then
            Game.ShopBuyItem(idx)
          end
        end
        if Game.CountCurses() > 0 and Game.gold >= Game.ShopDeleteCost() then
          for i = #Game.bag, 1, -1 do
            local it = Game.bag[i]
            if it and it.curse then Game.ShopRemoveBagItem(i) break end
          end
        end
      end
      Game.LeaveShop()
    end

    -- 结算演出结束后要点一次"确认召唤"
    if Game.IsWaitingRevealConfirm and Game.IsWaitingRevealConfirm() then
      revealTime = revealTime + Game.reveal.summon
      revealCnt = revealCnt + 1
      Game.ConfirmReveal()
    end

    -- 战斗计时与开战时存活人数
    if Game.state == "battle" and lastState ~= "battle" then
      bt = 0
      local alive = 0
      for _, u in ipairs(Game.battle.units) do if not u.dead then alive = alive + 1 end end
      unitsAtStart[Game.wave] = (unitsAtStart[Game.wave] or 0) + alive
      unitsCnt[Game.wave] = (unitsCnt[Game.wave] or 0) + 1
      if Game.wave == 3 then curRun.earlyPips = curRun.pips end
    end
    if Game.state == "battle" then bt = bt + 1 / 30 end
    if lastState == "battle" and Game.state ~= "battle" then
      local w = Game.wave
      battleTime[w] = (battleTime[w] or 0) + bt
      battleCnt[w] = (battleCnt[w] or 0) + 1
    end
    lastState = Game.state

    Game.Update(1 / 30)
  end

  local avgPips = curRun.pips / math.max(1, curRun.throws)
  if Game.state == "win" then
    wins = wins + 1
    winPips, winN, winEarly = winPips + avgPips, winN + 1, winEarly + curRun.earlyPips
  else
    deathWave[Game.wave] = (deathWave[Game.wave] or 0) + 1
    losePips, loseN, loseEarly = losePips + avgPips, loseN + 1, loseEarly + curRun.earlyPips
  end
  agg.throws = agg.throws + curRun.throws
  agg.summons = agg.summons + curRun.summons
  agg.pips = agg.pips + curRun.pips
end

local function perWave(label, tot, cnt, fmt)
  local s = label .. ":"
  for w = 1, 12 do
    if cnt[w] then s = s .. string.format(" w%d=" .. fmt, w, tot[w] / cnt[w]) end
  end
  return s
end

realPrint(string.format("mode=%s N=%d win=%.1f%%", mode, N, wins / N * 100))
local s = "deathWave:"
for w = 1, 12 do if deathWave[w] then s = s .. string.format(" w%d=%d", w, deathWave[w]) end end
realPrint(s)
realPrint(string.format("avg summons/throw=%.2f avg pips/throw=%.2f",
  agg.summons / agg.throws, agg.pips / agg.throws))
local h = "summonHist:"
for k = 0, 12 do if sumHist[k] then h = h .. string.format(" %d:%.1f%%", k, sumHist[k] / agg.throws * 100) end end
realPrint(h)
realPrint(string.format("avg pips/throw winners=%.2f losers=%.2f ; pips by wave3 winners=%.2f losers=%.2f",
  winPips / math.max(1, winN), losePips / math.max(1, loseN),
  winEarly / math.max(1, winN), loseEarly / math.max(1, loseN)))
realPrint(string.format("avg reveal sec=%.2f", revealTime / math.max(1, revealCnt)))
realPrint(perWave("battleSec", battleTime, battleCnt, "%.0f"))
realPrint(perWave("aliveUnitsAtStart", unitsAtStart, unitsCnt, "%.1f"))
