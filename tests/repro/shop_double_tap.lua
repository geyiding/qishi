-- tests/repro/shop_double_tap.lua — 复现 P1「商店 / 删卡按钮连点」
--
-- 问题：购买或删卡后选中格被重置到第 1 格，按钮又没有防抖，
--       连点第二下会买下第 1 格 / 删掉第 1 张牌。
-- 位置：Screens.lua 商店购买按钮（约 716 行）、删卡确认（约 546 行）。
--
-- 运行（仓库根目录）：lua5.4 tests/repro/shop_double_tap.lua
--
-- 修复前的输出（v14，种子 5）：
--   gold 100 -> 74 sold: 1:true(10) ... 4:true(16) ...   <- 只想买第 4 格，第 1 格也被买了
--   bag 9 -> 7 gold 100 -> 80 bag[1] still same? false   <- 只想删第 5 张，第 1 张也没了
-- 修复后应该：gold 100 -> 84，只有第 4 格 sold；bag 9 -> 8，bag[1] 不变。

package.path = "scripts/?.lua;tests/?.lua;" .. package.path
require("stubs")
local realPrint = print
print = function() end
local Game = require("game/Game")
local Views = require("game/Views")
local Screens = require("game/Screens")
math.randomseed(5)
Views.Init(); Game.Init()
Game.meta.tutorialDone = true
Game.Reset({ skipTutorial = true })
Screens.Build()
local R = Screens.Refs

-- 商店：选第 4 格（装备），连点两下「购买」
Game.gold = 100
Game.EnterShop()
R.shopCells[4].panel.props.onClick(R.shopCells[4].panel)
local before = Game.gold
R.shopBuyBtn.props.onClick(R.shopBuyBtn)
R.shopBuyBtn.props.onClick(R.shopBuyBtn)
local sold = {}
for i, it in ipairs(Game.shopItems) do
  sold[#sold + 1] = i .. ":" .. tostring(it.sold) .. "(" .. tostring(it.price) .. ")"
end
realPrint("gold", before, "->", Game.gold, "sold:", table.concat(sold, " "))

-- 删卡：选第 5 张，连点两下「删除」
Game.gold = 100
local bagN = #Game.bag
Screens.OpenBagModal("shop_delete")
R.bagSlots[5].panel.props.onClick(R.bagSlots[5].panel)
local first = Game.bag[1]
R.bagActionBtn.props.onClick(R.bagActionBtn)
R.bagActionBtn.props.onClick(R.bagActionBtn)
realPrint("bag", bagN, "->", #Game.bag, "gold 100 ->", Game.gold, "bag[1] still same?", Game.bag[1] == first)
