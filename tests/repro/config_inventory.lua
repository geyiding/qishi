-- tests/repro/config_inventory.lua — 清点 Config 里各系统的条目数
--
-- 审查报告「系统太多」一节的计数出处；也顺带检查奖励表是否缺 tag/icon/name。
--
-- 运行（仓库根目录）：lua5.4 tests/repro/config_inventory.lua
-- v14 输出：
--   rewards=39 missing tag/icon/name:
--   units=13 fields=10 coins=9 equips=9 relics=9 mounts=8 mythic=4 combos=9 skins=3
--   imprints=18      <- 印记表还在，但 MAX_IMPRINTS = 0，是死数据

package.path = "scripts/?.lua;tests/?.lua;" .. package.path
require("stubs")
print = function() end
local Config = require("game/Config")
local n, miss = 0, {}
for _, r in ipairs(Config.REWARDS) do
  n = n + 1
  if r.tag == nil or r.icon == nil or r.name == nil then miss[#miss + 1] = r.id end
end
io.write("rewards=", n, " missing tag/icon/name: ", table.concat(miss, ","), "\n")
io.write("units=", #Config.UNIT_RANK_ORDER, " fields=", #Config.FIELD_RANK_ORDER,
  " coins=", #Config.COIN_ORDER, " equips=", #Config.EQUIP_ORDER,
  " relics=", #Config.RELIC_RECIPES, " mounts=", #Config.MOUNT_ORDER,
  " mythic=", #Config.MYTHIC_RECIPES, " combos=", #Config.COMBO_ORDER,
  " skins=", #Config.SKINS, "\n")
local c = 0
for _ in pairs(Config.IMPRINTS or {}) do c = c + 1 end
io.write("imprints=", c, "\n")
