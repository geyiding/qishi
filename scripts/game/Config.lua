-- Config.lua
-- 骰子骑士 · 全部数值 / 文案 / 调色板集中在这里（配置与逻辑分离）
-- 其它 AI 落地时：改数值只改本文件；新增兵种/骰面/组合，先在这里登记。

local Config = {}

---------------------------------------------------------------------------
-- 调色板（Style Bible：桌游奇幻 · 转运金 vs 厄运紫）
---------------------------------------------------------------------------
Config.PAL = {
    -- 底色
    bgDeep      = { 26, 20, 34, 255 },     -- 整体背景（深紫黑）
    -- 骰盘
    woodLight   = { 150, 94, 52, 255 },
    woodDark    = { 82, 48, 28, 255 },
    brass       = { 228, 184, 92, 255 },
    brassDark   = { 150, 108, 40, 255 },
    feltCenter  = { 30, 112, 84, 255 },
    feltEdge    = { 12, 58, 46, 255 },
    -- 骰子
    ivory       = { 250, 243, 226, 255 },
    ivoryShade  = { 216, 200, 170, 255 },
    -- 战场（棋盘草地 + 羊皮纸道路）
    grassA      = { 122, 170, 92, 255 },
    grassB      = { 112, 160, 84, 255 },
    path        = { 226, 204, 152, 255 },
    wallStone   = { 168, 160, 150, 255 },
    wallDark    = { 110, 102, 96, 255 },
    -- 语义
    luck        = { 255, 204, 64, 255 },   -- 转运金：奖励/稀有
    doom        = { 112, 64, 168, 255 },   -- 厄运紫：敌人/诅咒
    doomDark    = { 44, 26, 74, 255 },
    good        = { 96, 214, 120, 255 },
    bad         = { 236, 80, 72, 255 },
    text        = { 255, 248, 232, 255 },
    textDim     = { 200, 186, 170, 255 },
    ink         = { 46, 30, 22, 255 },
}

---------------------------------------------------------------------------
-- 骰面（face）：4 个兵种面 + 金币面 + 万能星面
---------------------------------------------------------------------------
Config.FACES = {
    sword  = { name = "剑", color = { 214, 70, 60, 255 } },
    bow    = { name = "弓", color = { 64, 160, 80, 255 } },
    shield = { name = "盾", color = { 62, 112, 206, 255 } },
    mage   = { name = "法", color = { 32, 162, 176, 255 } },
    gold   = { name = "金", color = { 230, 168, 30, 255 } },
    star   = { name = "星", color = { 232, 84, 160, 255 } },
}
Config.UNIT_FACES = { "sword", "bow", "shield", "mage" }   -- 平局时的优先顺序

-- 初始骰袋：4 颗普通骰 + 1 颗幸运骰（带 1 个万能星面）。构筑（改面/加骰）改的是本局副本。
-- 概率（tests 中 20 万次模拟）：三条及以上 ≈ 20%，彩虹 ≈ 10%，对子 ≈ 40%，纯金币 ≈ 21%
Config.PLAIN_DIE = { "sword", "bow", "shield", "mage", "gold", "gold" }
Config.LUCKY_DIE = { "sword", "bow", "shield", "mage", "gold", "star" }
Config.START_DICE = { "PLAIN_DIE", "PLAIN_DIE", "PLAIN_DIE", "PLAIN_DIE", "LUCKY_DIE" }
Config.MAX_DICE = 7
Config.TUTORIAL_RIGS = { "sword", "bow" }  -- 开局前 2 投必出三条（剑士、弓手），10 秒内看到召唤

---------------------------------------------------------------------------
-- 兵种（全部为我方「棋子」）
-- row: front 前排挡怪 / back 后排输出
---------------------------------------------------------------------------
Config.UNITS = {
    sword  = { name = "剑士", row = "front", hp = 70,  atk = 12, cd = 0.80, range = 40,  kind = "melee" },
    shield = { name = "盾卫", row = "front", hp = 160, atk = 5,  cd = 1.00, range = 36,  kind = "melee", taunt = true },
    bow    = { name = "弓手", row = "back",  hp = 34,  atk = 8,  cd = 0.55, range = 300, kind = "arrow" },
    mage   = { name = "法师", row = "back",  hp = 30,  atk = 15, cd = 1.40, range = 260, kind = "orb", splash = 42 },
}
Config.STAR_MUL = { 1.0, 2.2, 4.6 }      -- 1★/2★/3★ 属性倍率
Config.MERGE_COUNT = 3                    -- 3 个同星同种 → 自动合成高一星
Config.ROW_SLOTS = 4                      -- 每排最多 4 个棋子
Config.BUFF_ATK = 0.04                    -- 对子：该兵种攻击 +4%（本局永久，可叠加）
Config.RALLY_TIME = 4.0                   -- 对子同时触发「鼓舞」：攻速 ×1.6 持续 4 秒
Config.RALLY_SPEED = 1.6

---------------------------------------------------------------------------
-- 组合（combo）：显示用的名字/说明。判定逻辑见 Combo.lua
---------------------------------------------------------------------------
Config.COMBOS = {
    pair      = { name = "对子", short = "鼓舞", desc = "2 个同兵种：该兵种攻速 ×1.6 持续 4 秒，攻击永久 +4%" },
    twopair   = { name = "两对", short = "双鼓舞", desc = "两组对子：两个兵种同时鼓舞 + 永久强化" },
    three     = { name = "三条", short = "召唤", desc = "3 个同兵种：召唤 1★ 棋子。凑满 3 个同星自动合成" },
    fullhouse = { name = "葫芦", short = "召唤+鼓舞", desc = "三条 + 对子：召唤 + 鼓舞，额外 +5 金币" },
    four      = { name = "四条", short = "升星", desc = "4 个同兵种：直接召唤 2★ 棋子" },
    five      = { name = "五条", short = "大招", desc = "5 个同兵种：召唤 3★ 棋子 + 释放兵种大招" },
    rainbow   = { name = "彩虹", short = "全军", desc = "剑弓盾法各 1：全军复活回满血，城墙 +3，金币 +8" },
    gold      = { name = "金币", short = "进账", desc = "每个金币面 +2 金；3/4/5 个额外 +6/+15/+40" },
    lucky     = { name = "转运", short = "保底", desc = "连续 3 次没出三条：下一投必出三条以上" },
}
-- 展示顺序（组合表网格 3×3）
Config.COMBO_ORDER = { "pair", "twopair", "three", "fullhouse", "four", "five", "rainbow", "gold", "lucky" }
-- 横幅优先级：越大越先展示
Config.COMBO_RANK = { none = 0, gold = 1, pair = 2, twopair = 3, three = 4, fullhouse = 5, rainbow = 6, four = 7, five = 8 }

Config.GOLD_PER_FACE = 2
Config.GOLD_BONUS = { [3] = 6, [4] = 15, [5] = 40, [6] = 60, [7] = 90 }
Config.FULLHOUSE_GOLD = 5
Config.RAINBOW_GOLD = 8
Config.RAINBOW_WALL = 3
Config.LUCK_MAX = 3                        -- 转运槽：连续 N 次没出三条 → 下一投保底

---------------------------------------------------------------------------
-- 投掷节奏
---------------------------------------------------------------------------
Config.CHARGE_MAX = 3
Config.CHARGE_TIME = 3.0                   -- 每 3 秒回 1 次投掷
Config.RAISE_COST = 5                      -- 「加注」：花金币立刻 +1 次投掷；首次 5 金
Config.RAISE_STEP = 3                      -- 每加注一次本波涨 3 金（下一波重置），防止囤金无限连投
Config.ROLL_MAX_TIME = 1.25                -- 骰子最长翻滚时间（之后强制落定，保证节奏）

---------------------------------------------------------------------------
-- 敌人（厄运军）
---------------------------------------------------------------------------
Config.ENEMIES = {
    slime    = { name = "厄运史莱姆", hp = 30,  spd = 26, atk = 5,  cd = 1.0, radius = 13, wallDmg = 1, gold = 1 },
    skeleton = { name = "骷髅兵",     hp = 60,  spd = 22, atk = 8,  cd = 1.1, radius = 13, wallDmg = 2, gold = 2 },
    bat      = { name = "噩梦蝠",     hp = 20,  spd = 46, atk = 4,  cd = 0.8, radius = 11, wallDmg = 1, gold = 1, flying = true },
    boss     = { name = "厄运骰魔",   hp = 700, spd = 9,  atk = 24, cd = 1.4, radius = 30, wallDmg = 8, gold = 30, boss = true },
}
Config.WAVE_HP_GROWTH = 1.24               -- 每波敌人血量 ×1.24（指数）
Config.WAVE_ATK_GROWTH = 1.12              -- 每波敌人攻击 ×1.12（指数）
Config.BOSS_EVERY = 5
Config.RUN_WAVES = 10                      -- 一局 10 波（第 5、10 波 Boss），通关进入胜利结算

-- 第 n 波的敌人列表（数据驱动，便于以后换成关卡表）
function Config.WaveList(n)
    local list = {}
    local count = 5 + n * 2
    for i = 1, count do
        local r = (i * 7 + n * 3) % 10
        local kind = "slime"
        if n >= 2 and r < 3 then kind = "skeleton" end
        if n >= 3 and r >= 8 then kind = "bat" end
        list[#list + 1] = kind
    end
    if n % Config.BOSS_EVERY == 0 then list[#list + 1] = "boss" end
    return list
end
function Config.SpawnInterval(n)
    return math.max(0.55, 1.5 - n * 0.08)
end

Config.WALL_HP = 20

---------------------------------------------------------------------------
-- 波次间「幸运奖励」三选一（骰袋构筑）
-- icon 对应 Art.DrawIcon 的 kind；face 字段用于改面类
---------------------------------------------------------------------------
Config.REWARDS = {
    { id = "addDie",    name = "新骰子",   tag = "+1骰",  icon = "die",    desc = "骰盘里多 1 颗普通骰子（上限 7 颗）" },
    { id = "faceSword", name = "剑之灌铅", tag = "剑+1",  icon = "sword",  face = "sword",  desc = "随机 2 颗骰子的金币面改成剑" },
    { id = "faceBow",   name = "弓之灌铅", tag = "弓+1",  icon = "bow",    face = "bow",    desc = "随机 2 颗骰子的金币面改成弓" },
    { id = "faceMage",  name = "法之灌铅", tag = "法+1",  icon = "mage",   face = "mage",   desc = "随机 2 颗骰子的金币面改成法" },
    { id = "faceStar",  name = "万能星",   tag = "星+1",  icon = "star",   face = "star",   desc = "随机 1 颗骰子的 1 个金币面改成万能星" },
    { id = "charge",    name = "快手",     tag = "-20%",  icon = "bolt",   desc = "投掷回复速度 +20%，上限 +1" },
    { id = "wall",      name = "加固城墙", tag = "+6",    icon = "heart",  desc = "城墙上限 +6 并回满" },
    { id = "greed",     name = "财神",     tag = "×2",    icon = "gold",   desc = "金币面收益翻倍" },
}

return Config
