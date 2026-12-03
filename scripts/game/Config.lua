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
    sword       = { name = "剑", color = { 214, 70, 60, 255 } },
    bow         = { name = "弓", color = { 64, 160, 80, 255 } },
    shield      = { name = "盾", color = { 62, 112, 206, 255 } },
    mage        = { name = "法", color = { 32, 162, 176, 255 } },
    assassin    = { name = "影", color = { 138, 76, 208, 255 } },
    cannon      = { name = "炮", color = { 224, 128, 44, 255 } },
    necro       = { name = "灵", color = { 150, 74, 198, 255 } },
    priest      = { name = "牧", color = { 242, 206, 86, 255 } },
    bard        = { name = "乐", color = { 218, 62, 92, 255 } },
    minion      = { name = "骨", color = { 166, 152, 182, 255 } },
    frost_field = { name = "冰", color = { 76, 174, 240, 255 } },
    war_forge   = { name = "焰", color = { 244, 118, 42, 255 } },
    spike_trap  = { name = "刺", color = { 168, 176, 190, 255 } },
    arrow_tower = { name = "弩", color = { 212, 168, 72, 255 } },
    gold        = { name = "金", color = { 230, 168, 30, 255 } },
    star        = { name = "星", color = { 232, 84, 160, 255 } },
}

-- 9 大我方英雄（开局默认 3 种：红锋罗兰 J / 晨盾亚瑟 K / 风语希尔 A；其余 6 种通过战后 3 选 1 构筑）+ 古墓骸卫
Config.UNITS = {
    sword    = { name = "红锋罗兰", shortName = "罗兰", archetype = "剑卫",     rank = "J", role = "近战",   starter = true,  row = "front", hp = 78,  atk = 14, cd = 0.82, range = 46,  aggroRange = 340, moveSpd = 76, cleaveR = 44, maxTargets = 3, kind = "melee_cleave",
        desc = "前排横扫剑士，主动迎敌最多顺劈 3 名敌人",
        lore = "四叶草酒馆最热血的见习剑士，掷出幸运骰便拔剑冲锋，誓守王国第一道防线。",
        skillDesc = "主动迎敌近战横扫，副目标承受 65% 溅射伤害",
        starDesc = {
            [1] = "顺劈主目标 + 2 名副目标（共 3 名）",
            [2] = "战力 ×3.4、攻速 +15%，顺劈增至共 4 名敌人",
            [3] = "战力 ×11.2、攻速 +35%，觉醒形态，顺劈增至共 5 名敌人",
        } },
    shield   = { name = "晨盾亚瑟", shortName = "亚瑟", archetype = "圣盾骑士", rank = "K", role = "坦克",   starter = true,  row = "front", hp = 195, atk = 8,  cd = 1.05, range = 42,  aggroRange = 340, moveSpd = 66, taunt = true, knockback = 14, thorns = 0.25, kind = "tank_bash",
        desc = "重甲嘲讽坦克，盾击击退并反弹 25% 伤害",
        lore = "王城皇家卫队年轻队长，手握镀金四叶草大盾，以身躯挡下厄运军团重击。",
        skillDesc = "重甲嘲讽吸引仇恨，盾击击退（14 距）并反弹 25% 伤害",
        starDesc = {
            [1] = "前排高血嘲讽反伤 25%，盾击击退近身敌人",
            [2] = "战力 ×3.4（高额坦度）、攻速 +15%，反伤与击退压制更稳",
            [3] = "战力 ×11.2、攻速 +35%，觉醒形态，城墙级铁壁盾阵",
        } },
    bow      = { name = "风语希尔", shortName = "希尔", archetype = "神射手",   rank = "A", role = "远程",   starter = true,  row = "back",  hp = 38,  atk = 12, cd = 0.58, range = 290, kind = "arrow",
        desc = "高攻速远距弓手，优先点射最靠近防线的敌军",
        lore = "来自翡翠林地的精灵神射手，箭羽轻快如风，专挑最逼近城墙的敌人点射。",
        skillDesc = "超远射程 290 高频速射，优先狙杀最接近城墙的目标",
        starDesc = {
            [1] = "基础高频点射（约 1.72 次/秒），精准拦截防线前敌军",
            [2] = "战力 ×3.4、攻速 +15%（约 1.98 次/秒），火力骤增",
            [3] = "战力 ×11.2、攻速 +35%（约 2.33 次/秒），觉醒连珠狙杀",
        } },
    mage     = { name = "星纱薇拉", shortName = "薇拉", archetype = "秘法女巫", rank = "Q", role = "远程",   starter = false, row = "back",  hp = 34,  atk = 17, cd = 1.35, range = 250, kind = "orb", splash = 46, slowT = 1.2, slowMul = 0.75,
        desc = "奥术爆裂范围法术，附带短暂减速",
        lore = "皇家星象塔天才学徒，把星尘与幸运咒语揉进法球，炸裂并迟缓成群敌人。",
        skillDesc = "奥术法球范围爆裂（半径 46），命中减速 25% 持续 1.2 秒",
        starDesc = {
            [1] = "范围奥术爆裂 + 25% 减速（1.2 秒）",
            [2] = "战力 ×3.4、攻速 +15%，群体减速覆盖更密集",
            [3] = "战力 ×11.2、攻速 +35%，觉醒形态，毁灭级范围法术清场",
        } },
    assassin = { name = "夜影凯尔", shortName = "凯尔", archetype = "暗影刺客", rank = "S", role = "近战",   starter = false, row = "front", hp = 56,  atk = 20, cd = 0.72, range = 44,  aggroRange = 360, moveSpd = 104, leapRange = 280, leapCd = 2.8, critMul = 1.7, kind = "assassin_leap",
        desc = "闪袭突进高威胁或后排敌军，首击必暴击",
        lore = "行走于王城屋檐间的暗影密探，专猎厄运军团后排火魔与空中噩梦蝠。",
        skillDesc = "每 2.8 秒闪袭切入后排/飞行目标（射程 280），首击必打 1.7× 暴击",
        starDesc = {
            [1] = "闪袭突进高威胁目标，首击 1.7× 暴击",
            [2] = "战力 ×3.4、攻速与闪袭冷却 +15%，切后频率显著提升",
            [3] = "战力 ×11.2、攻速与闪袭冷却 +35%，觉醒形态，一击斩杀后排",
        } },
    cannon   = { name = "焰须巴林", shortName = "巴林", archetype = "矮人炮手", rank = "G", role = "远程",   starter = false, row = "back",  hp = 46,  atk = 24, cd = 1.75, range = 265, kind = "cannon", splash = 52, knockback = 20,
        desc = "重型轰炸爆破大片敌军并击退冲击",
        lore = "铁炉山谷的传奇矮人火炮大师，扛着自制幸运加农炮一发轰飞厄运魔潮。",
        skillDesc = "重型榴弹大范围轰炸（半径 52）并强力击退（20 距）",
        starDesc = {
            [1] = "大范围高伤爆破 + 强力击退（20 距）",
            [2] = "战力 ×3.4、攻速 +15%，重炮持续压退敌阵",
            [3] = "战力 ×11.2、攻速 +35%，觉醒形态，炮火洗地轰碎敌群",
        } },
    necro    = { name = "幽灯莉丝", shortName = "莉丝", archetype = "唤灵术士", rank = "N", role = "召唤",   starter = false, row = "back",  hp = 42,  atk = 9,  cd = 1.25, range = 240, kind = "summon", summonCd = 3.2, maxMinions = 2,
        desc = "持续召唤古墓骸卫前线参战，并射出暗影箭",
        lore = "曾掌管王室古墓的守夜术士，能唤醒沉睡的古墓骸卫重披战甲护卫城邦。",
        skillDesc = "每 3.2 秒召唤同星「古墓骸卫」前线作战，并射出暗影箭",
        starDesc = {
            [1] = "召唤 1★ 古墓骸卫（HP 38 / ATK 8），最多同时存在 2 名",
            [2] = "战力 ×3.4、攻速 +15%，召唤 2★ 古墓骸卫（HP 129 / ATK 27），上限增至 3 名",
            [3] = "战力 ×11.2、攻速 +35%，觉醒形态，召唤 3★ 古墓骸卫（HP 426 / ATK 90），上限增至 4 名",
        } },
    priest   = { name = "圣咏艾琳", shortName = "艾琳", archetype = "圣光牧师", rank = "P", role = "辅助",   starter = false, row = "back",  hp = 44,  atk = 10, cd = 1.15, range = 260, kind = "heal", healAmt = 22,
        desc = "治疗重伤友军（溢出转护盾），其余时间释放圣光弹",
        lore = "幸运大教堂的祈福圣女，圣光既能愈合伤痛，溢出光芒还会化作金色护盾。",
        skillDesc = "优先治疗血量 <85% 友军（溢出 80% 转护盾，上限 35% 血量），否则放圣光弹",
        starDesc = {
            [1] = "单次治疗 22（溢出转护盾），维持前排续航",
            [2] = "战力与治疗 ×3.4（单次治疗 75）、施法 +15%",
            [3] = "战力与治疗 ×11.2（单次治疗 246）、施法 +35%，觉醒圣辉护盾",
        } },
    bard     = { name = "金号里奥", shortName = "里奥", archetype = "战旗乐手", rank = "B", role = "辅助",   starter = false, row = "back",  hp = 46,  atk = 10, cd = 1.20, range = 260, kind = "buff", buffCd = 2.6, buffDur = 3.2, buffAtk = 0.28, buffSpd = 0.25, buffR = 160,
        desc = "号角振奋周围友军攻击与攻速，并投射音符冲击",
        lore = "走遍王国酒馆的吟游诗人，吹响四叶草战号便能点燃全军攻速与战意。",
        skillDesc = "每 2.6 秒鼓舞半径 160 内友军（持续 3.2 秒），并投射音符冲击",
        starDesc = {
            [1] = "鼓舞周围友军：攻击 +28%、攻速 +25%（持续 3.2 秒）",
            [2] = "战力 ×3.4、攻速 +15%，鼓舞倍率 ×1.45（攻击 +41%、攻速 +36%）",
            [3] = "战力 ×11.2、攻速 +35%，觉醒形态，鼓舞倍率 ×1.90（攻击 +53%、攻速 +48%）",
        } },
    minion   = { name = "古墓骸卫", shortName = "骸卫", archetype = "召唤物", role = "召唤物", starter = false, row = "front", hp = 38, atk = 8,  cd = 0.90, range = 38,  aggroRange = 360, moveSpd = 84, cleaveR = 24, maxTargets = 1, kind = "melee_cleave", isMinion = true,
        desc = "幽灯莉丝召唤出的前线古墓骷髅卫士" },
}

-- 职业特效预设（定义见 data/VfxCatalog.lua 的 PRESETS，共 32 套）：
-- 新增兵种 / 敌人时只要写 fxPreset = "<预设名>"，弹道精灵、命中特效、技能特效与配套音效即可整套复用。
Config.UNITS.sword.fxPreset    = "warrior"
Config.UNITS.shield.fxPreset   = "paladin"
Config.UNITS.bow.fxPreset      = "archer"
Config.UNITS.mage.fxPreset     = "arcane_mage"
Config.UNITS.assassin.fxPreset = "assassin"
Config.UNITS.cannon.fxPreset   = "cannoneer"
Config.UNITS.necro.fxPreset    = "necromancer"
Config.UNITS.priest.fxPreset   = "priest"
Config.UNITS.bard.fxPreset     = "bard"
Config.UNITS.minion.fxPreset   = "beast"

-- 地形牌 / 机关牌（抓到后在本波战场立即生效，不占卡池名额，多张同种可叠加等级）
Config.FIELDS = {
    frost_field = { name = "寒冰沼泽", category = "terrain", rank = "TF", label = "冰", icon = "field_frost", slowMul = 0.58, dps = 4, desc = "地形牌：敌军进入冰原移速 -42% 并持续受到霜冻伤害" },
    war_forge   = { name = "烈焰战阵", category = "terrain", rank = "TW", label = "焰", icon = "field_forge", atkBonus = 0.28, burnDps = 5, desc = "地形牌：本波我方攻击 +28%，攻击附带持续灼烧" },
    spike_trap  = { name = "穿刺地刺", category = "trap",    rank = "TS", label = "刺", icon = "field_spike", cd = 1.8, dmg = 24, knockback = 8, desc = "机关牌：前线周期弹出尖刺，重创并震退地面敌军" },
    arrow_tower = { name = "齿轮连弩", category = "trap",    rank = "TT", label = "弩", icon = "field_tower", cd = 0.68, dmg = 13, range = 270, desc = "机关牌：部署自动机械连弩，持续点射地面与飞行敌军" },
}

Config.UNIT_RANK_ORDER = { "J", "K", "A", "Q", "S", "G", "N", "P", "B" }
Config.FIELD_RANK_ORDER = { "TF", "TW", "TS", "TT" }

Config.STAR_MUL = { 1.0, 3.4, 11.2 }
Config.STAR_SPD_MUL = { 1.0, 1.15, 1.35 }
Config.MERGE_COUNT = 3
Config.ROW_SLOTS = 6
Config.FIELD_X = { 35, 93, 151, 209, 267, 325 }

function Config.HeroStarStats(unitKey, star)
    local u = Config.UNITS[unitKey]
    if not u then return nil end
    local st = math.max(1, math.min(3, math.floor(tonumber(star) or 1)))
    local mul = Config.STAR_MUL[st] or 1
    local spdMul = (Config.STAR_SPD_MUL and Config.STAR_SPD_MUL[st]) or 1
    local cd = u.cd or 1
    local aps = spdMul / cd
    return {
        star = st,
        hp = math.floor((u.hp or 0) * mul + 0.5),
        atk = math.floor((u.atk or 0) * mul + 0.5),
        cd = cd,
        aps = math.floor(aps * 100 + 0.5) / 100,
        range = u.range or 0,
        role = u.role or "",
        rowLabel = u.row == "front" and "前排" or "后排",
        starMul = mul,
        spdMul = spdMul,
        starEffect = (u.starDesc and u.starDesc[st]) or u.desc or "",
    }
end

---------------------------------------------------------------------------
-- 流派系统 ①：吸收献祭 + 印记（参考《转运军团》Absorb / Imprint）
--   备战阶段把一名英雄献祭给另一名英雄：宿主永久获得献祭者 40% 生命与攻击，吸收等级 +1；
--   第 1 / 3 / 5 次吸收时从「献祭者职业」的印记池三选一（或放弃印记换取额外属性）。
---------------------------------------------------------------------------
Config.ABSORB_RATIO = 0.40           -- 献祭者生命 / 攻击（含星级）转移比例
Config.ABSORB_CONVERT_RATIO = 0.20   -- 放弃印记时额外转移比例
Config.IMPRINT_LEVELS = { [1] = true, [3] = true, [5] = true }
Config.MAX_IMPRINTS = 3

-- 每条印记的字段与装备同构（hpPct / atkPct / spdPct / skillPct / lifesteal / dmgRed / critChance / critMul / thorns），
-- 另有特殊字段：splashPct 溅射 / slowOnHit 命中减速 / bossDmg 首领增伤 / deathSummon 亡语召唤 /
-- killHeal 击杀回血 / regenPct 每秒回血 / startShield 开战护盾 / auraSpd 光环攻速 / minionCap 骸卫上限
Config.IMPRINTS = {
    whirl      = { name = "旋风", icon = "sword",    col = { 230, 96, 80, 255 },  splashPct = 0.30, desc = "攻击溅射周围敌人 30% 伤害" },
    valor      = { name = "斗志", icon = "sword",    col = { 240, 150, 70, 255 }, atkPct = 0.22,    desc = "攻击 +22%" },
    bulwark    = { name = "铁壁", icon = "shield",   col = { 96, 150, 230, 255 }, dmgRed = 0.15,    desc = "受到伤害 -15%" },
    spines     = { name = "荆棘", icon = "shield",   col = { 140, 190, 120, 255 }, thorns = 0.22, hpPct = 0.10, desc = "反弹 22% 伤害，生命 +10%" },
    rapid      = { name = "疾射", icon = "bow",      col = { 110, 200, 120, 255 }, spdPct = 0.20,   desc = "攻速 +20%" },
    hawkeye    = { name = "鹰眼", icon = "bow",      col = { 200, 220, 110, 255 }, critChance = 0.15, critMul = 1.8, desc = "15% 概率打出 1.8× 暴击" },
    frostbite  = { name = "霜咒", icon = "mage",     col = { 110, 200, 250, 255 }, slowOnHit = 0.75, desc = "命中使敌人减速 25%（1 秒）" },
    arcana     = { name = "奥能", icon = "mage",     col = { 150, 120, 250, 255 }, skillPct = 0.30, desc = "技能 / 治疗 / 召唤 / 鼓舞强度 +30%" },
    lethal     = { name = "致命", icon = "assassin", col = { 170, 90, 220, 255 }, critChance = 0.20, critMul = 2.0, desc = "20% 概率打出 2.0× 暴击" },
    bloodlust  = { name = "嗜血", icon = "assassin", col = { 220, 60, 80, 255 },  lifesteal = 0.15, desc = "命中吸取 15% 伤害回血" },
    blast      = { name = "爆裂", icon = "cannon",   col = { 244, 128, 44, 255 }, splashPct = 0.45, desc = "攻击溅射周围敌人 45% 伤害" },
    siege      = { name = "攻城", icon = "cannon",   col = { 210, 160, 80, 255 }, bossDmg = 0.40,   desc = "对首领伤害 +40%" },
    deathrite  = { name = "亡语", icon = "necro",    col = { 150, 80, 200, 255 }, deathSummon = 2,  desc = "阵亡时召唤 2 名古墓骸卫" },
    soulsiphon = { name = "汲魂", icon = "necro",    col = { 120, 100, 180, 255 }, killHeal = 0.08, desc = "击杀敌人回复 8% 生命" },
    mending    = { name = "圣愈", icon = "priest",   col = { 250, 220, 110, 255 }, regenPct = 0.03, desc = "每秒回复 3% 生命" },
    aegis      = { name = "圣盾", icon = "priest",   col = { 255, 240, 170, 255 }, startShield = 0.30, desc = "每波开战获得 30% 生命护盾" },
    warsong    = { name = "战歌", icon = "bard",     col = { 230, 80, 110, 255 }, auraSpd = 0.10,   desc = "周围友军攻速 +10%" },
    fervor     = { name = "激昂", icon = "bard",     col = { 250, 130, 150, 255 }, spdPct = 0.12, atkPct = 0.10, desc = "攻速 +12%，攻击 +10%" },
}
Config.CLASS_IMPRINTS = {
    sword = { "whirl", "valor" },        shield = { "bulwark", "spines" },   bow = { "rapid", "hawkeye" },
    mage = { "frostbite", "arcana" },    assassin = { "lethal", "bloodlust" }, cannon = { "blast", "siege" },
    necro = { "deathrite", "soulsiphon" }, priest = { "mending", "aegis" },   bard = { "warsong", "fervor" },
}
Config.IMPRINT_ORDER = {
    "whirl", "valor", "bulwark", "spines", "rapid", "hawkeye", "frostbite", "arcana", "lethal",
    "bloodlust", "blast", "siege", "deathrite", "soulsiphon", "mending", "aegis", "warsong", "fervor",
}

---------------------------------------------------------------------------
-- 流派系统 ②：三大阵营羁绊（场上同阵营英雄数量 2 / 4 / 6 → 全队增益）+ 同花色 3 名效果翻倍
---------------------------------------------------------------------------
Config.FACTION_ORDER = { "royal", "ranger", "arcane" }
Config.FACTIONS = {
    royal = {
        name = "王城骑士团", short = "骑士团", col = { 96, 150, 230, 255 }, icon = "shield",
        members = { "sword", "shield", "bard" },
        tiers = {
            { need = 2, dmgRed = 0.08, desc = "全队受到伤害 -8%" },
            { need = 4, dmgRed = 0.15, startShield = 0.15, desc = "全队受伤 -15%，开战护盾 15%" },
            { need = 6, dmgRed = 0.22, startShield = 0.30, desc = "全队受伤 -22%，开战护盾 30%" },
        },
    },
    ranger = {
        name = "翡翠游侠", short = "游侠", col = { 110, 200, 120, 255 }, icon = "bow",
        members = { "bow", "assassin", "cannon" },
        tiers = {
            { need = 2, critChance = 0.10, critMul = 1.8, desc = "全队暴击率 +10%" },
            { need = 4, critChance = 0.18, critMul = 1.9, spdPct = 0.10, desc = "全队暴击 +18%，攻速 +10%" },
            { need = 6, critChance = 0.25, critMul = 2.0, spdPct = 0.20, desc = "全队暴击 +25%，攻速 +20%" },
        },
    },
    arcane = {
        name = "星辉秘社", short = "秘社", col = { 160, 120, 250, 255 }, icon = "mage",
        members = { "mage", "necro", "priest" },
        tiers = {
            { need = 2, skillPct = 0.20, desc = "全队技能强度 +20%" },
            { need = 4, skillPct = 0.40, regenPct = 0.01, desc = "技能 +40%，每秒回血 1%" },
            { need = 6, skillPct = 0.60, regenPct = 0.02, desc = "技能 +60%，每秒回血 2%" },
        },
    },
}
Config.UNIT_FACTION = {}
for fk, f in pairs(Config.FACTIONS) do
    for _, uk in ipairs(f.members) do Config.UNIT_FACTION[uk] = fk end
end
Config.SUIT_SYNERGY_NEED = 3          -- 场上同花色 ≥3 名：该花色被动效果翻倍

---------------------------------------------------------------------------
-- 流派系统 ③：3★ 晋升分支（升到 3★ 时二选一转职）
---------------------------------------------------------------------------
Config.PROMOTIONS = {
    sword    = {
        { id = "sword_berserk", name = "狂战剑圣", lifesteal = 0.20, splashPct = 0.30, atkPct = 0.20, desc = "吸血 20%，溅射 30%，攻击 +20%" },
        { id = "sword_oath",    name = "守誓骑士", hpPct = 0.60, dmgRed = 0.20, taunt = true, desc = "生命 +60%，受伤 -20%，获得嘲讽" },
    },
    shield   = {
        { id = "shield_bastion", name = "圣殿壁垒", hpPct = 0.50, startShield = 0.40, desc = "生命 +50%，开战护盾 40%" },
        { id = "shield_avenger", name = "复仇铁卫", thorns = 0.40, atkPct = 0.50, desc = "反伤 +40%，攻击 +50%" },
    },
    bow      = {
        { id = "bow_storm",  name = "风暴游侠", doubleEvery = 3, spdPct = 0.15, desc = "每 3 次出手连射，攻速 +15%" },
        { id = "bow_sniper", name = "鹰眼狙神", critChance = 0.35, critMul = 2.4, desc = "35% 概率打出 2.4× 暴击" },
    },
    mage     = {
        { id = "mage_frost", name = "霜语大师", slowOnHit = 0.65, skillPct = 0.30, splashPct = 0.20, desc = "命中减速 35%，技能 +30%，溅射 20%" },
        { id = "mage_star",  name = "星陨术士", atkPct = 0.60, bossDmg = 0.30, desc = "攻击 +60%，对首领伤害 +30%" },
    },
    assassin = {
        { id = "assassin_dance", name = "影舞者", critChance = 0.30, critMul = 2.0, spdPct = 0.20, desc = "暴击率 +30%，攻速 +20%" },
        { id = "assassin_blood", name = "血刃",   lifesteal = 0.30, atkPct = 0.30, desc = "吸血 30%，攻击 +30%" },
    },
    cannon   = {
        { id = "cannon_siege", name = "攻城巨炮", bossDmg = 0.60, atkPct = 0.30, desc = "对首领伤害 +60%，攻击 +30%" },
        { id = "cannon_rapid", name = "连环炮手", spdPct = 0.35, splashPct = 0.20, desc = "攻速 +35%，额外溅射 20%" },
    },
    necro    = {
        { id = "necro_lord",    name = "亡灵领主",   minionCap = 3, skillPct = 0.30, desc = "骸卫上限 +3，召唤强度 +30%" },
        { id = "necro_reaper",  name = "灵魂收割者", killHeal = 0.10, atkPct = 0.40, desc = "击杀回血 10%，攻击 +40%" },
    },
    priest   = {
        { id = "priest_arch",   name = "大主教",   skillPct = 0.60, startShield = 0.20, desc = "治疗强度 +60%，开战护盾 20%" },
        { id = "priest_judge",  name = "审判圣女", atkPct = 0.80, splashPct = 0.25, desc = "攻击 +80%，圣光溅射 25%" },
    },
    bard     = {
        { id = "bard_marshal", name = "战争指挥官", auraSpd = 0.15, skillPct = 0.40, desc = "周围友军攻速 +15%，鼓舞 +40%" },
        { id = "bard_rhapsody", name = "狂想诗人", doubleEvery = 3, atkPct = 0.40, desc = "每 3 次出手连击，攻击 +40%" },
    },
}
Config.PROMO_BY_ID = {}
for uk, list in pairs(Config.PROMOTIONS) do
    for i, p in ipairs(list) do p.unit = uk; p.idx = i; Config.PROMO_BY_ID[p.id] = p end
end

-- 装备牌（自走棋式直接佩戴在场上角色牌上，不进入卡组避免污染抽牌）
Config.MAX_UNIT_EQUIPS = 2
Config.FIELD_ORDER = { "frost_field", "war_forge", "spike_trap", "arrow_tower" }
Config.EQUIP_ORDER = {
    "blood_blade", "swift_feather", "titan_armor",
    "crit_dagger", "arcane_tome", "thorns_crown",
}
Config.EQUIPS = {
    blood_blade = {
        id = "blood_blade", name = "嗜血战刃", tag = "吸血",
        icon = "equip_blood_blade", col = { 218, 68, 78, 255 },
        atkPct = 0.30, lifesteal = 0.25,
        desc = "ATK+30%，每次命中吸取 25% 伤害回复自身生命",
    },
    swift_feather = {
        id = "swift_feather", name = "疾风羽翼", tag = "连击",
        icon = "equip_swift_feather", col = { 96, 204, 244, 255 },
        spdPct = 0.30, doubleEvery = 4,
        desc = "攻速与施法+30%，每第 4 次出手额外连击 1 次",
    },
    titan_armor = {
        id = "titan_armor", name = "泰坦重甲", tag = "铁壁",
        icon = "equip_titan_armor", col = { 112, 198, 134, 255 },
        hpPct = 0.55, dmgRed = 0.25,
        desc = "HP+55%，受到的一切伤害降低 25%",
    },
    crit_dagger = {
        id = "crit_dagger", name = "破甲暴刃", tag = "暴击",
        icon = "equip_crit_dagger", col = { 232, 162, 68, 255 },
        atkPct = 0.15, critChance = 0.35, critMul = 2.0,
        desc = "ATK+15%，拥有 35% 概率打出 2.0× 暴击",
    },
    arcane_tome = {
        id = "arcane_tome", name = "奥术法典", tag = "法强",
        icon = "equip_arcane_tome", col = { 164, 122, 246, 255 },
        skillPct = 0.45, spdPct = 0.12,
        desc = "技能/召唤/治疗/鼓舞倍率+45%，攻速+12%",
    },
    thorns_crown = {
        id = "thorns_crown", name = "荆棘王冠", tag = "反伤",
        icon = "equip_thorns_crown", col = { 238, 196, 86, 255 },
        hpPct = 0.25, thorns = 0.35, deathBlastPct = 0.40,
        desc = "HP+25%，受击反弹 35% 伤害；阵亡爆裂造成 40% 最大生命真伤",
    },
}

-- 惊喜盲盒触发与抽奖配置
Config.BOX_COMBO_MIN_BONUS = 3
Config.BOX_MILESTONE_WAVES = { [2] = 1, [4] = 1, [5] = 1, [6] = 1, [8] = 1 }
Config.BOX_BUY_COST = 15
Config.BOX_BUY_STEP = 5

---------------------------------------------------------------------------
-- 人头牌、地形/机关牌与诅咒牌
---------------------------------------------------------------------------
Config.RANKS = {
    J  = { unit = "sword",    label = "J",  name = "红锋罗兰" },
    K  = { unit = "shield",   label = "K",  name = "晨盾亚瑟" },
    A  = { unit = "bow",      label = "A",  name = "风语希尔" },
    Q  = { unit = "mage",     label = "Q",  name = "星纱薇拉" },
    S  = { unit = "assassin", label = "S",  name = "夜影凯尔" },
    G  = { unit = "cannon",   label = "G",  name = "焰须巴林" },
    N  = { unit = "necro",    label = "N",  name = "幽灯莉丝" },
    P  = { unit = "priest",   label = "P",  name = "圣咏艾琳" },
    B  = { unit = "bard",     label = "B",  name = "金号里奥" },
    TF = { field = "frost_field", label = "冰", name = "寒冰沼泽" },
    TW = { field = "war_forge",   label = "焰", name = "烈焰战阵" },
    TS = { field = "spike_trap",  label = "刺", name = "穿刺地刺" },
    TT = { field = "arrow_tower", label = "弩", name = "齿轮连弩" },
    W  = { unit = nil,        label = "王", name = "大王" },
    X  = { unit = nil,        label = "☠", name = "骷髅诅咒", curse = true },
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
-- 卡组 / 净化 / 节奏
---------------------------------------------------------------------------
-- 开局默认 3 个基础兵种（剑卫 J / 圣盾骑士 K / 神射手 A），其余 6 种与地形机关通过三选一构筑
Config.START_BAG = {
    { kind = "card", rank = "J", suit = "S" },
    { kind = "card", rank = "J", suit = "H" },
    { kind = "card", rank = "K", suit = "D" },
    { kind = "card", rank = "A", suit = "S" },
    { kind = "card", rank = "A", suit = "C" },
    { kind = "die", type = "normal" },
    { kind = "die", type = "normal" },
    { kind = "die", type = "normal" },
    { kind = "coin", type = "copper" },
    { kind = "coin", type = "lucky" },
}
Config.HAND_SIZE = 5
Config.MAX_HAND = 7
Config.THROWS_PER_WAVE = 1                -- 正式关卡每波只抓一把（2026-12-02 由 3 把改为 1 把；单把的抽数等规则不变）
Config.TUTORIAL_THROWS = 3                -- 教学关沿用原来的三把固定脚本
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
    slime    = { name = "厄运史莱姆", hp = 36,  spd = 36, atk = 8,  cd = 1.0, radius = 13, wallDmg = 1, gold = 1 },
    skeleton = { name = "骷髅兵",     hp = 78,  spd = 30, atk = 12, cd = 1.05, radius = 13, wallDmg = 2, gold = 2 },
    bat      = { name = "噩梦蝠",     hp = 28,  spd = 56, atk = 6,  cd = 0.8, radius = 11, wallDmg = 1, gold = 1, flying = true },
    imp      = { name = "厄运火魔",   hp = 48,  spd = 32, atk = 11, cd = 1.35, range = 135, ranged = true, radius = 13, wallDmg = 2, gold = 2 },
    boss     = { name = "厄运骰魔",   hp = 1320, spd = 13, atk = 34, cd = 1.35, radius = 30, wallDmg = 8, gold = 30, boss = true },
}
Config.ENEMIES.imp.fxPreset      = "fire_mage"     -- 火魔远程：火球弹道 + 小型爆炸
Config.ENEMIES.skeleton.fxPreset = "warrior"
Config.ENEMIES.slime.fxPreset    = "plaguebearer"
Config.ENEMIES.bat.fxPreset      = "beast"
Config.ENEMIES.boss.fxPreset     = "guardian"      -- 骰魔重锤：震地冲击
Config.WAVE_HP_GROWTH = 1.73    -- v6 交战纵深修复后（远程怪不再白嫖）重新调平（目标随机自动玩 30%-55% 通关）
Config.WAVE_ATK_GROWTH = 1.41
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
        if n >= 3 and r == 5 then kind = "imp" end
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
    -- 9 大兵种卡牌
    { id = "cardJ",       name = "红锋罗兰",   tag = "近战·J",  slot = "unit",  icon = "sword",       desc = "剑卫：主动迎敌横扫最多 3 名敌人", item = { kind = "card", rank = "J" } },
    { id = "cardK",       name = "晨盾亚瑟",   tag = "坦克·K",  slot = "unit",  icon = "shield",      desc = "圣盾骑士：重甲嘲讽盾击击退并反伤", item = { kind = "card", rank = "K" } },
    { id = "cardA",       name = "风语希尔",   tag = "远程·A",  slot = "unit",  icon = "bow",         desc = "神射手：高攻速远距狙击射手", item = { kind = "card", rank = "A" } },
    { id = "cardQ",       name = "星纱薇拉",   tag = "远程·Q",  slot = "unit",  icon = "mage",        desc = "秘法女巫：范围奥术爆裂并减速敌人", item = { kind = "card", rank = "Q" } },
    { id = "cardS",       name = "夜影凯尔",   tag = "近战·S",  slot = "unit",  icon = "assassin",    desc = "暗影刺客：闪袭切入高威胁目标并暴击", item = { kind = "card", rank = "S" } },
    { id = "cardG",       name = "焰须巴林",   tag = "远程·G",  slot = "unit",  icon = "cannon",      desc = "矮人炮手：重型榴弹范围轰炸并击退", item = { kind = "card", rank = "G" } },
    { id = "cardN",       name = "幽灯莉丝",   tag = "召唤·N",  slot = "unit",  icon = "necro",       desc = "唤灵术士：持续召唤古墓骸卫参战", item = { kind = "card", rank = "N" } },
    { id = "cardP",       name = "圣咏艾琳",   tag = "辅助·P",  slot = "unit",  icon = "priest",      desc = "圣光牧师：治疗友军并将溢出治疗转为护盾", item = { kind = "card", rank = "P" } },
    { id = "cardB",       name = "金号里奥",   tag = "辅助·B",  slot = "unit",  icon = "bard",        desc = "战旗乐手：战旗号角提升周围友军攻速与攻击", item = { kind = "card", rank = "B" } },
    { id = "joker",       name = "大王",       tag = "万能",    slot = "unit",  icon = "star",        desc = "万能牌：自动变成本把最多的兵种牌", item = { kind = "card", rank = "W", suit = "S" } },
    -- 4 张地形 / 机关牌
    { id = "fieldFrost",  name = "寒冰沼泽",   tag = "地形·冰", slot = "field", icon = "field_frost", desc = "抓到即生效：冰原使敌军移速 -42% 并持续霜伤", item = { kind = "card", rank = "TF", suit = "C" } },
    { id = "fieldForge",  name = "烈焰战阵",   tag = "地形·焰", slot = "field", icon = "field_forge", desc = "抓到即生效：战阵使我方攻击 +28% 且附带灼烧", item = { kind = "card", rank = "TW", suit = "S" } },
    { id = "fieldSpike",  name = "穿刺地刺",   tag = "机关·刺", slot = "field", icon = "field_spike", desc = "抓到即生效：前线周期弹出尖刺重创并震退敌军", item = { kind = "card", rank = "TS", suit = "D" } },
    { id = "fieldTower",  name = "齿轮连弩",   tag = "机关·弩", slot = "field", icon = "field_tower", desc = "抓到即生效：架设自动连弩塔持续点射地面与空中敌军", item = { kind = "card", rank = "TT", suit = "H" } },
    -- 骰子 / 硬币 / 强化
    { id = "dieN",        name = "骰子",       tag = "+1骰",    slot = "util",  icon = "die",         desc = "更常抓到骰子，更容易凑组合多抽", item = { kind = "die", type = "normal" } },
    { id = "dieLead",     name = "灌铅骰",     tag = "4~6",     slot = "util",  icon = "die",         desc = "只出 4、5、6，更容易凑对子和豹子", item = { kind = "die", type = "lead" } },
    { id = "dieGold",     name = "黄金骰",     tag = "生金",    slot = "util",  icon = "die",         desc = "掷出点数同步变成金币", item = { kind = "die", type = "gold" } },
    { id = "coinGam",     name = "命运币",     tag = "×2",      slot = "util",  icon = "coin_gambler", desc = "正面召唤数 ×2，反面召唤数 ×0.5", item = { kind = "coin", type = "gambler" } },
    { id = "coinCopy",    name = "复制币",     tag = "复制",    slot = "util",  icon = "coin_copy",    desc = "正面：本把召唤最多的兵种再来一份", item = { kind = "coin", type = "copy" } },
    { id = "coinEag",     name = "双头鹰",     tag = "+5",      slot = "util",  icon = "coin_eagle",   desc = "两面都是正面：每把 +5 金", item = { kind = "coin", type = "eagle" } },
    { id = "coinBerserk", name = "狂战币",     tag = "攻速↑",   slot = "util",  icon = "coin_berserk", desc = "正面本波攻速 +30%，反面城墙 -1", item = { kind = "coin", type = "berserk" } },
    { id = "coinHoly",    name = "圣盾币",     tag = "护盾",    slot = "util",  icon = "coin_holy",    unlockCoin = "holy",    desc = "正面城墙+2且赐护盾，反面城墙+1", item = { kind = "coin", type = "holy" } },
    { id = "coinThunder", name = "雷鸣币",     tag = "天雷",    slot = "util",  icon = "coin_thunder", unlockCoin = "thunder", desc = "正面开战降天雷，反面攻速+15%", item = { kind = "coin", type = "thunder" } },
    { id = "coinCrown",   name = "皇冠币",     tag = "升星",    slot = "util",  icon = "coin_crown",   unlockCoin = "crown",   desc = "正面最多兵种 1 个 +1★，反面 +4 金", item = { kind = "coin", type = "crown" } },
    { id = "hand",        name = "大手",       tag = "抓+1",    slot = "util",  icon = "bolt",        desc = "每把多抓 1 件（上限 7）" },
    { id = "wall",        name = "加固城墙",   tag = "+6",      slot = "util",  icon = "heart",       desc = "城墙上限 +6 并回满" },
}

return Config
