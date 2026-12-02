-- Config.lua
-- 骰子骑士 · 全部数值 / 文案 / 调色板集中在这里（配置与逻辑分离）
-- 核心规则一句话：抓一把往桌上丢 —— 牌定「谁」，骰定「多少」，币定「花样」。

local Config = {}

---------------------------------------------------------------------------
-- 调色板（Style Bible：桌游奇幻 · 转运金 vs 厄运紫）
---------------------------------------------------------------------------
Config.PAL = {
    bgDeep      = { 26, 20, 34, 255 },     -- 整体背景（深紫黑）
    -- 牌桌
    woodLight   = { 150, 94, 52, 255 },
    woodDark    = { 82, 48, 28, 255 },
    brass       = { 228, 184, 92, 255 },
    brassDark   = { 150, 108, 40, 255 },
    feltCenter  = { 30, 112, 84, 255 },
    feltEdge    = { 12, 58, 46, 255 },
    -- 骰子 / 牌面
    ivory       = { 250, 243, 226, 255 },
    ivoryShade  = { 216, 200, 170, 255 },
    cardBack    = { 132, 36, 48, 255 },    -- 牌背：酒红 + 金色四叶草
    -- 战场
    grassA      = { 122, 170, 92, 255 },
    grassB      = { 112, 160, 84, 255 },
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
    suitRed     = { 206, 44, 52, 255 },
    suitBlack   = { 40, 32, 36, 255 },
}

---------------------------------------------------------------------------
-- 兵种（我方「棋子」）
---------------------------------------------------------------------------
Config.FACES = {
    sword  = { name = "剑", color = { 214, 70, 60, 255 } },
    bow    = { name = "弓", color = { 64, 160, 80, 255 } },
    shield = { name = "盾", color = { 62, 112, 206, 255 } },
    mage   = { name = "法", color = { 32, 162, 176, 255 } },
    gold   = { name = "金", color = { 230, 168, 30, 255 } },
    star   = { name = "星", color = { 232, 84, 160, 255 } },
}

Config.UNITS = {
    sword  = { name = "剑卫",   row = "front", hp = 72,  atk = 13, cd = 0.80, range = 40,  kind = "melee" },
    shield = { name = "骑士",   row = "front", hp = 175, atk = 6,  cd = 1.00, range = 36,  kind = "melee", taunt = true },
    mage   = { name = "女巫",   row = "back",  hp = 32,  atk = 16, cd = 1.40, range = 200, kind = "orb", splash = 42 },
    bow    = { name = "神射手", row = "back",  hp = 36,  atk = 11, cd = 0.60, range = 230, kind = "arrow" },
}

Config.STAR_MUL = { 1.0, 2.2, 4.6 }
Config.MERGE_COUNT = 3
Config.ROW_SLOTS = 6
Config.FIELD_X = { 35, 93, 151, 209, 267, 325 }

---------------------------------------------------------------------------
-- 人头牌与诅咒牌
---------------------------------------------------------------------------
Config.RANKS = {
    J = { unit = "sword",  label = "J", name = "剑卫牌" },
    Q = { unit = "mage",   label = "Q", name = "女巫牌" },
    K = { unit = "shield", label = "K", name = "骑士牌" },
    A = { unit = "bow",    label = "A", name = "神射手牌" },
    W = { unit = nil,      label = "王", name = "大王" },
    X = { unit = nil,      label = "☠", name = "骷髅诅咒", curse = true },
}

Config.SUITS = {
    S = { glyph = "♠", red = false, name = "锋刃", desc = "攻击 +25%" },
    H = { glyph = "♥", red = true,  name = "圣心", desc = "每秒回血 4%" },
    C = { glyph = "♣", red = false, name = "毒藤", desc = "攻击附毒" },
    D = { glyph = "♦", red = true,  name = "金钻", desc = "击杀 +1 金" },
}
Config.SUIT_ATK = 0.25
Config.SUIT_REGEN = 0.04
Config.SUIT_POISON = 0.5
Config.SUIT_GOLD = 1

---------------------------------------------------------------------------
-- 骰子与厄运黑骰
---------------------------------------------------------------------------
-- 抽签规则：牌组成卡池（每张人头牌 = 1 支签），骰子只决定「抽几次」。
--   抽数 = 保底 1 次 + 骰子奖励（没抓到骰子 = 只有保底）
--   骰子奖励：同点数成组 + 最长连号（两者都算，可叠加）；都没有 = 散骰 +1
--   梯度按出现概率排（越难越多），两对 = 2 组对子 = +4，与豹子同值
Config.DRAW_BASE = 1
Config.DICE_BONUS = {
    loose = 1,                                         -- 散骰（有骰子但没组合）
    group = { [2] = 2, [3] = 4, [4] = 10, [5] = 16, [6] = 25 },   -- n 颗同点：对子/豹子/四条/五条/六条（每组都算）
    run   = { [3] = 3, [4] = 5, [5] = 9, [6] = 14 },              -- n 颗连号：顺子/四连顺/五连顺/大顺（只算最长一段）
}
Config.GROUP_KEY = { [2] = "pair", [3] = "leopard", [4] = "four", [5] = "five", [6] = "sixkind" }
Config.RUN_KEY = { [3] = "straight", [4] = "run4", [5] = "run5", [6] = "run6" }
Config.LUCKY_COIN_DRAWS = 2                            -- 幸运币正面：多抽 2 次
Config.DICE_TYPES = {
    normal = { name = "骰子",     faces = { 1, 2, 3, 4, 5, 6 } },
    lead   = { name = "灌铅骰",   faces = { 4, 4, 5, 5, 6, 6 }, tint = { 120, 120, 130, 255 } },
    gold   = { name = "黄金骰",   faces = { 1, 2, 3, 4, 5, 6 }, tint = { 240, 196, 80, 255 }, goldPips = true },
    doom   = { name = "厄运黑骰", faces = { 1, 2, 3, 4, 5, 6 }, tint = { 74, 44, 118, 255 }, curse = true },
}
Config.DOOM_BUFF_PER_PIP = 0.03
Config.DOOM_BUFF_MAX = 0.30

---------------------------------------------------------------------------
-- 硬币（6 枚基础 + 3 枚局外解锁传奇硬币 = 9 枚，适配 3×3 图鉴）
---------------------------------------------------------------------------
Config.COINS = {
    copper  = { name = "铜钱",   heads = "+3 金币",       tails = "无",           color = { 214, 150, 60, 255 }, starter = true },
    lucky   = { name = "幸运币", heads = "多抽 2 次",     tails = "转运槽 +1",    color = { 96, 200, 110, 255 }, starter = true },
    gambler = { name = "命运币", heads = "召唤数 ×2",     tails = "召唤数 ×0.5",  color = { 200, 60, 70, 255 }, starter = true },
    copy    = { name = "复制币", heads = "最多的兵种再来一份", tails = "无",           color = { 120, 150, 230, 255 }, starter = true },
    eagle   = { name = "双头鹰", heads = "+5 金币",       tails = "+5 金币",      color = { 236, 200, 90, 255 }, alwaysHeads = true, starter = true },
    berserk = { name = "狂战币", heads = "本波攻速 +30%", tails = "城墙 -1",      color = { 230, 110, 40, 255 }, starter = true },
    holy    = { name = "圣盾币", heads = "城墙+2·护盾",   tails = "城墙 +1",      color = { 236, 212, 132, 255 }, unlockCost = 30, desc = "正面回复城墙 2 并赐予全军护盾；反面回复城墙 1" },
    thunder = { name = "雷鸣币", heads = "开战天雷",      tails = "攻速 +15%",    color = { 76, 146, 224, 255 }, unlockCost = 45, desc = "正面开战召唤天雷劈伤敌军；反面本波攻速 +15%" },
    crown   = { name = "皇冠币", heads = "最多兵种 1 个 +1★", tails = "+4 金币",   color = { 216, 86, 134, 255 }, unlockCost = 60, desc = "正面使本把召唤最多的兵种中 1 个升 1 星；反面 +4 金币" },
}
Config.COIN_ORDER = { "copper", "lucky", "gambler", "copy", "eagle", "berserk", "holy", "thunder", "crown" }

---------------------------------------------------------------------------
-- 兵种皮肤（局外徽章解锁）
---------------------------------------------------------------------------
Config.SKINS = {
    { id = "classic", name = "木漆原色", cost = 0,  desc = "经典的黄铜底座手绘桌游涂装。", aura = nil },
    { id = "gilded",  name = "鎏金荣光", cost = 40, desc = "底座泛起皇家鎏金光环，荣耀加身。", aura = { 255, 212, 86, 255 } },
    { id = "astral",  name = "星辉秘银", cost = 70, desc = "底座环绕星辉青芒，神秘而灵动。", aura = { 90, 224, 240, 255 } },
}

---------------------------------------------------------------------------
-- 袋子 / 净化 / 节奏
---------------------------------------------------------------------------
Config.START_BAG = {
    { kind = "card", rank = "J", suit = "S" },
    { kind = "card", rank = "J", suit = "H" },
    { kind = "card", rank = "Q", suit = "C" },
    { kind = "card", rank = "K", suit = "D" },
    { kind = "card", rank = "A", suit = "S" },
    { kind = "die", type = "normal" },
    { kind = "die", type = "normal" },
    { kind = "die", type = "normal" },
    { kind = "coin", type = "copper" },
    { kind = "coin", type = "lucky" },
}
Config.HAND_SIZE = 5
Config.MAX_HAND = 7
Config.THROWS_PER_WAVE = 3
Config.RAISE_COST = 6
Config.RAISE_STEP = 4
Config.PURIFY_COST = 12
Config.PURIFY_STEP = 4
Config.AUTO_START_DELAY = 1.6
Config.LUCK_MAX = 3
Config.LUCK_BAD = 1                       -- 本把召唤 ≤ 1 个兵 → 转运槽 +1；满 3 格下一把骰子全部落成 6

---------------------------------------------------------------------------
-- 组合说明（3×3）
---------------------------------------------------------------------------
Config.COMBOS = {
    loose    = { name = "散骰",   short = "+1 抽",  desc = "抓到了骰子但没凑成组合：多抽 1 次" },
    pair     = { name = "对子",   short = "+2 抽",  desc = "两颗同点：多抽 2 次。每多一组对子再 +2（两对 = +4）" },
    straight = { name = "顺子",   short = "+3 抽",  desc = "三颗连号（如 3-4-5）：多抽 3 次。可与对子叠加" },
    leopard  = { name = "豹子",   short = "+4 抽",  desc = "三颗同点：多抽 4 次" },
    run4     = { name = "四连顺", short = "+5 抽",  desc = "四颗连号：多抽 5 次" },
    four     = { name = "四条",   short = "+10 抽", desc = "四颗同点：多抽 10 次" },
    run5     = { name = "五连顺", short = "+9 抽",  desc = "五颗连号：多抽 9 次（六颗 1~6 大顺 +14）" },
    five     = { name = "五条",   short = "+16 抽", desc = "五颗同点：多抽 16 次（六条 +25）" },
    lucky    = { name = "转运",   short = "保底",   desc = "连续 3 把只召唤 0~1 个兵：下一把骰子全部落成 6" },
    -- 以下只用于结算弹窗文字，不进组合表
    run6     = { name = "大顺",   short = "+14 抽", desc = "六颗 1~6 连号：多抽 14 次" },
    sixkind  = { name = "六条",   short = "+25 抽", desc = "六颗同点：多抽 25 次" },
}
Config.COMBO_ORDER = { "loose", "pair", "straight", "leopard", "run4", "four", "run5", "five", "lucky" }

---------------------------------------------------------------------------
-- 敌人（厄运军）
---------------------------------------------------------------------------
Config.ENEMIES = {
    slime    = { name = "厄运史莱姆", hp = 32,  spd = 34, atk = 7,  cd = 1.0, radius = 13, wallDmg = 1, gold = 1 },
    skeleton = { name = "骷髅兵",     hp = 68,  spd = 28, atk = 10, cd = 1.1, radius = 13, wallDmg = 2, gold = 2 },
    bat      = { name = "噩梦蝠",     hp = 24,  spd = 54, atk = 5,  cd = 0.8, radius = 11, wallDmg = 1, gold = 1, flying = true },
    boss     = { name = "厄运骰魔",   hp = 1080, spd = 12, atk = 30, cd = 1.4, radius = 30, wallDmg = 8, gold = 30, boss = true },
}
Config.WAVE_HP_GROWTH = 1.36    -- v3 抽签规则下重新调平（随机自动玩约 40% 通关）
Config.WAVE_ATK_GROWTH = 1.20
Config.BOSS_EVERY = 5
Config.RUN_WAVES = 10
Config.WALL_HP = 20

function Config.WaveList(n)
    local list = {}
    local count = 6 + n * 2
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
    return math.max(0.5, 1.3 - n * 0.07)
end

---------------------------------------------------------------------------
-- 波次间「进货」三选一
---------------------------------------------------------------------------
Config.REWARDS = {
    { id = "cardJ",       name = "剑卫牌",   tag = "J",     icon = "sword",  desc = "袋子 +1 张 J：召唤近战剑卫", item = { kind = "card", rank = "J" } },
    { id = "cardQ",       name = "女巫牌",   tag = "Q",     icon = "mage",   desc = "袋子 +1 张 Q：召唤范围法术女巫", item = { kind = "card", rank = "Q" } },
    { id = "cardK",       name = "骑士牌",   tag = "K",     icon = "shield", desc = "袋子 +1 张 K：召唤重甲骑士（嘲讽）", item = { kind = "card", rank = "K" } },
    { id = "cardA",       name = "神射手牌", tag = "A",     icon = "bow",    desc = "袋子 +1 张 A：召唤远程神射手", item = { kind = "card", rank = "A" } },
    { id = "joker",       name = "大王",     tag = "万能",  icon = "star",   desc = "袋子 +1 张大王：自动变成本把最多的牌", item = { kind = "card", rank = "W", suit = "S" } },
    { id = "dieN",        name = "骰子",     tag = "+1骰",  icon = "die",    desc = "袋子 +1 颗骰子：更常抓到骰子、更容易凑组合多抽", item = { kind = "die", type = "normal" } },
    { id = "dieLead",     name = "灌铅骰",   tag = "4~6",   icon = "die",    desc = "袋子 +1 颗灌铅骰：只出 4、5、6，更容易凑对子和豹子", item = { kind = "die", type = "lead" } },
    { id = "dieGold",     name = "黄金骰",   tag = "生金",  icon = "die",    desc = "袋子 +1 颗黄金骰：掷出点数同步变成金币", item = { kind = "die", type = "gold" } },
    { id = "coinGam",     name = "命运币",   tag = "×2",    icon = "coin_gambler", desc = "正面召唤数 ×2，反面召唤数 ×0.5", item = { kind = "coin", type = "gambler" } },
    { id = "coinCopy",    name = "复制币",   tag = "复制",  icon = "coin_copy",    desc = "正面：本把召唤最多的兵种再来一份", item = { kind = "coin", type = "copy" } },
    { id = "coinEag",     name = "双头鹰",   tag = "+5",    icon = "coin_eagle",   desc = "两面都是正面：每把 +5 金", item = { kind = "coin", type = "eagle" } },
    { id = "coinBerserk", name = "狂战币",   tag = "攻速↑", icon = "coin_berserk", desc = "正面本波攻速 +30%，反面城墙 -1", item = { kind = "coin", type = "berserk" } },
    { id = "coinHoly",    name = "圣盾币",   tag = "护盾",  icon = "coin_holy",    unlockCoin = "holy",    desc = "正面城墙+2且赐护盾，反面城墙+1", item = { kind = "coin", type = "holy" } },
    { id = "coinThunder", name = "雷鸣币",   tag = "天雷",  icon = "coin_thunder", unlockCoin = "thunder", desc = "正面开战降天雷，反面攻速+15%", item = { kind = "coin", type = "thunder" } },
    { id = "coinCrown",   name = "皇冠币",   tag = "升星",  icon = "coin_crown",   unlockCoin = "crown",   desc = "正面最多兵种 1 个 +1★，反面 +4 金", item = { kind = "coin", type = "crown" } },
    { id = "hand",        name = "大手",     tag = "抓+1",  icon = "bolt",   desc = "每把多抓 1 件（上限 7）" },
    { id = "wall",        name = "加固城墙", tag = "+6",    icon = "heart",  desc = "城墙上限 +6 并回满" },
}

return Config
