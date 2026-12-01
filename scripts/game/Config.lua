-- Config.lua
-- 骰子骑士 · 全部数值 / 文案 / 调色板集中在这里（配置与逻辑分离）
-- 其它 AI 落地时：改数值只改本文件；新增牌/骰/硬币，先在这里登记。
--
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
-- 兵种（我方「棋子」）。内部 id 沿用 sword/shield/mage/bow，美术按 id 画。
-- color/图标也用于 UI；row: front 前排挡怪 / back 后排输出
---------------------------------------------------------------------------
Config.FACES = {   -- 兵种主色（也是图标 key）
    sword  = { name = "剑", color = { 214, 70, 60, 255 } },
    bow    = { name = "弓", color = { 64, 160, 80, 255 } },
    shield = { name = "盾", color = { 62, 112, 206, 255 } },
    mage   = { name = "法", color = { 32, 162, 176, 255 } },
    gold   = { name = "金", color = { 230, 168, 30, 255 } },
    star   = { name = "星", color = { 232, 84, 160, 255 } },
}
Config.UNITS = {
    sword  = { name = "剑卫",   row = "front", hp = 70,  atk = 12, cd = 0.80, range = 40,  kind = "melee" },
    shield = { name = "骑士",   row = "front", hp = 170, atk = 6,  cd = 1.00, range = 36,  kind = "melee", taunt = true },
    mage   = { name = "女巫",   row = "back",  hp = 30,  atk = 15, cd = 1.40, range = 200, kind = "orb", splash = 40 },
    bow    = { name = "神射手", row = "back",  hp = 34,  atk = 10, cd = 0.60, range = 230, kind = "arrow" },
}
Config.STAR_MUL = { 1.0, 2.2, 4.6 }       -- 1★/2★/3★ 属性倍率
Config.MERGE_COUNT = 3                    -- 3 个同种同星 → 自动合成高一星
Config.ROW_SLOTS = 6                      -- 每排 6 格，两排共 12 个棋子；运气好一把满场 = 「军团」
Config.FIELD_X = { 35, 93, 151, 209, 267, 325 }

---------------------------------------------------------------------------
-- 人头牌：点数 = 兵种；花色 = 属性
---------------------------------------------------------------------------
Config.RANKS = {
    J = { unit = "sword",  label = "J" },
    Q = { unit = "mage",   label = "Q" },
    K = { unit = "shield", label = "K" },
    A = { unit = "bow",    label = "A" },
    W = { unit = nil,      label = "王" },  -- 大小王：万能，变成本把最多的那种牌
}
Config.SUITS = {
    S = { glyph = "♠", red = false, name = "锋刃", desc = "攻击 +25%" },
    H = { glyph = "♥", red = true,  name = "圣心", desc = "每秒回血 4%" },
    C = { glyph = "♣", red = false, name = "毒藤", desc = "攻击附毒" },
    D = { glyph = "♦", red = true,  name = "金钻", desc = "击杀 +1 金" },
}
Config.SUIT_ATK = 0.25
Config.SUIT_REGEN = 0.04
Config.SUIT_POISON = 0.5                   -- 毒：额外造成 50% 伤害，2 秒内结算
Config.SUIT_GOLD = 1

---------------------------------------------------------------------------
-- 骰子：点数 = 兵力；骰型 = 加成
-- 每颗骰子落地后归属「离它最近的那张牌」，牌召唤的兵数 = ceil(归属点数之和 / 3)，至少 1
---------------------------------------------------------------------------
Config.PIPS_PER_SOLDIER = 3
Config.DICE_TYPES = {
    normal = { name = "骰子",   faces = { 1, 2, 3, 4, 5, 6 } },
    lead   = { name = "灌铅骰", faces = { 4, 4, 5, 5, 6, 6 }, tint = { 120, 120, 130, 255 } },
    gold   = { name = "黄金骰", faces = { 1, 2, 3, 4, 5, 6 }, tint = { 240, 196, 80, 255 }, goldPips = true },
}
Config.DICE_PAIR_MUL = 1.5                 -- 骰子对子：本把兵数 ×1.5
-- 豹子（三颗同点）：本把召唤的兵 +1★；顺子（三连号）：本波 +1 次抓；666：开战天降神兵；111：召唤 1 个 3★

---------------------------------------------------------------------------
-- 硬币：自定义正/反面效果（组合无限的主要来源）
---------------------------------------------------------------------------
Config.COINS = {
    copper  = { name = "铜钱",   heads = "+3 金币",       tails = "无",           color = { 214, 150, 60, 255 } },
    lucky   = { name = "幸运币", heads = "本把兵 +2",     tails = "转运槽 +1",    color = { 96, 200, 110, 255 } },
    gambler = { name = "赌徒币", heads = "本把兵 ×2",     tails = "本把兵 ×0.5",  color = { 200, 60, 70, 255 } },
    copy    = { name = "复制币", heads = "复制一张人头牌", tails = "无",           color = { 120, 150, 230, 255 } },
    eagle   = { name = "双头鹰", heads = "+5 金币",       tails = "+5 金币",      color = { 236, 200, 90, 255 }, alwaysHeads = true },
    berserk = { name = "狂战币", heads = "本波攻速 +30%", tails = "城墙 -1",      color = { 230, 110, 40, 255 } },
}

---------------------------------------------------------------------------
-- 袋子（构筑）：每次「抓一把」从袋子里随机拿 HAND_SIZE 件，保证至少 1 张牌 + 1 颗骰子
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
Config.THROWS_PER_WAVE = 3                -- 每波备战阶段抓 3 把，然后开战
Config.RAISE_COST = 6                     -- 「加注」：花金币本波多抓 1 把
Config.RAISE_STEP = 4                     -- 每次加注本波涨价，下一波重置
Config.AUTO_START_DELAY = 1.6             -- 最后一把结算完后自动开战
Config.LUCK_MAX = 3                       -- 转运槽：连续 3 把兵数 ≤ 2 → 下一把骰子全部变 6
Config.LUCK_BAD = 2
Config.ROYAL_ATK = 0.30

---------------------------------------------------------------------------
-- 组合说明（组合表 3×3）
---------------------------------------------------------------------------
Config.COMBOS = {
    pair_card  = { name = "牌·对子", short = "升1星", desc = "两张同点人头牌：召唤的这批兵 +1★" },
    trips_card = { name = "牌·三条", short = "升2星", desc = "三张同点人头牌：召唤的这批兵 +2★" },
    flush      = { name = "同花",    short = "属性×2", desc = "3 张以上同花色：该花色属性本波翻倍" },
    royal      = { name = "王室顺",  short = "全军↑",  desc = "J+Q+K 同时出现：本波全军攻击 +30%" },
    pair_dice  = { name = "骰·对子", short = "兵×1.5", desc = "两颗骰子同点：本把召唤的兵数 ×1.5" },
    leopard    = { name = "豹子",    short = "全升星", desc = "三颗骰子同点：本把召唤的兵全部 +1★" },
    straight   = { name = "顺子",    short = "再抓",   desc = "三颗骰子连号：本波多抓一把" },
    six        = { name = "666",     short = "神兵",   desc = "三颗 6：天降神兵，额外召唤 1 个 3★ 神射手" },
    lucky      = { name = "转运",    short = "保底",   desc = "连续 3 把兵数 ≤ 2：下一把骰子全部变 6" },
}
Config.COMBO_ORDER = { "pair_card", "trips_card", "flush", "royal", "pair_dice", "leopard", "straight", "six", "lucky" }

---------------------------------------------------------------------------
-- 敌人（厄运军）
---------------------------------------------------------------------------
Config.ENEMIES = {
    slime    = { name = "厄运史莱姆", hp = 30,  spd = 34, atk = 6,  cd = 1.0, radius = 13, wallDmg = 1, gold = 1 },
    skeleton = { name = "骷髅兵",     hp = 64,  spd = 28, atk = 9,  cd = 1.1, radius = 13, wallDmg = 2, gold = 2 },
    bat      = { name = "噩梦蝠",     hp = 22,  spd = 54, atk = 4,  cd = 0.8, radius = 11, wallDmg = 1, gold = 1, flying = true },
    boss     = { name = "厄运骰魔",   hp = 800, spd = 12, atk = 26, cd = 1.4, radius = 30, wallDmg = 8, gold = 30, boss = true },
}
Config.WAVE_HP_GROWTH = 1.40               -- 每波敌人血量 ×1.40（首版：随机自动玩约 50% 通关）
Config.WAVE_ATK_GROWTH = 1.22              -- 每波敌人攻击 ×1.22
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
-- 波次间「进货」三选一：往袋子里加东西 / 升级抓取数
---------------------------------------------------------------------------
Config.REWARDS = {
    { id = "cardJ",   name = "剑卫牌",  tag = "J",     icon = "sword",  desc = "袋子 +1 张 J：召唤近战剑卫", item = { kind = "card", rank = "J" } },
    { id = "cardQ",   name = "女巫牌",  tag = "Q",     icon = "mage",   desc = "袋子 +1 张 Q：召唤范围法术女巫", item = { kind = "card", rank = "Q" } },
    { id = "cardK",   name = "骑士牌",  tag = "K",     icon = "shield", desc = "袋子 +1 张 K：召唤重甲骑士（嘲讽）", item = { kind = "card", rank = "K" } },
    { id = "cardA",   name = "神射手牌", tag = "A",    icon = "bow",    desc = "袋子 +1 张 A：召唤远程神射手", item = { kind = "card", rank = "A" } },
    { id = "joker",   name = "大王",    tag = "万能",  icon = "star",   desc = "袋子 +1 张大王：自动变成本把最多的牌", item = { kind = "card", rank = "W", suit = "S" } },
    { id = "dieN",    name = "骰子",    tag = "+1骰",  icon = "die",    desc = "袋子 +1 颗骰子：兵更多", item = { kind = "die", type = "normal" } },
    { id = "dieLead", name = "灌铅骰",  tag = "4~6",   icon = "die",    desc = "袋子 +1 颗灌铅骰：只出 4、5、6", item = { kind = "die", type = "lead" } },
    { id = "coinGam", name = "赌徒币",  tag = "×2",    icon = "coin",   desc = "正面兵 ×2，反面兵 ×0.5", item = { kind = "coin", type = "gambler" } },
    { id = "coinCopy", name = "复制币", tag = "复制",  icon = "coin",   desc = "正面复制本把兵最多的一队", item = { kind = "coin", type = "copy" } },
    { id = "coinEag", name = "双头鹰",  tag = "+5",    icon = "coin",   desc = "两面都是正面：每把 +5 金", item = { kind = "coin", type = "eagle" } },
    { id = "hand",    name = "大手",    tag = "抓+1",  icon = "bolt",   desc = "每把多抓 1 件（上限 7）" },
    { id = "wall",    name = "加固城墙", tag = "+6",   icon = "heart",  desc = "城墙上限 +6 并回满" },
}

return Config
