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
    myth_paladin     = { name = "神", color = { 255, 220, 108, 255 } },
    myth_frostbow    = { name = "霜", color = { 106, 224, 255, 255 } },
    myth_shadowblade = { name = "刃", color = { 236, 76, 134, 255 } },
    myth_hellforge   = { name = "狱", color = { 255, 118, 56, 255 } },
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
    sword    = { name = "红锋罗兰", shortName = "罗兰", archetype = "剑卫",     rank = "J", role = "近战",   starter = true,  row = "front", hp = 92,  atk = 14, cd = 0.82, range = 46,  aggroRange = 135, moveSpd = 76, cleaveR = 44, maxTargets = 3, kind = "melee_cleave",
        canHitAir = false, pierce = false, taunt = false, tauntR = 0, counterTag = "仅对地 · 克人海横扫", weaknessTag = "无嘲讽漏攻城怪、不对空",
        desc = "前排横扫剑士，身板扎实但无嘲讽，只能清理正面迎来的巡逻怪",
        lore = "四叶草酒馆最热血的见习剑士，掷出幸运骰便拔剑冲锋，誓守王国第一道防线。",
        skillDesc = "主动迎敌近战横扫，副目标承受 65% 溅射伤害（仅对地）",
        starDesc = {
            [1] = "顺劈主目标 + 2 名副目标（共 3 名，仅对地）",
            [2] = "战力 ×3.4、攻速 +15%，顺劈增至共 4 名敌人",
            [3] = "战力 ×11.2、攻速 +35%，觉醒形态，顺劈增至共 5 名敌人",
        } },
    shield   = { name = "晨盾亚瑟", shortName = "亚瑟", archetype = "圣盾骑士", rank = "K", role = "坦克",   starter = true,  row = "front", hp = 135, atk = 8,  cd = 1.05, range = 42,  aggroRange = 120, moveSpd = 66, taunt = true, tauntR = 135, knockback = 14, thorns = 0.25, kind = "tank_bash",
        canHitAir = false, pierce = false, counterTag = "中距嘲讽(135) · 仅对地拦截", weaknessTag = "身板中等怕集火、不对空",
        desc = "中距嘲讽坦克，拉住半径 135 内所有地面敌军与突袭怪，但较脆需队友续航",
        lore = "王城皇家卫队年轻队长，手握镀金四叶草大盾，以身躯挡下厄运军团重击。",
        skillDesc = "开启半径 135 嘲讽光环强拉攻城怪与突袭怪，盾击击退（14 距）并反伤 25%",
        starDesc = {
            [1] = "半径 135 嘲讽拉怪，反伤 25% 并击退近身敌人",
            [2] = "战力 ×3.4、攻速 +15%，受伤触发邻近护盾光环",
            [3] = "战力 ×11.2、攻速 +35%，觉醒形态，可转职专注硬度或扩圈控场",
        } },
    bow      = { name = "风语希尔", shortName = "希尔", archetype = "神射手",   rank = "A", role = "远程",   starter = true,  row = "back",  hp = 38,  atk = 12, cd = 0.58, range = 290, kind = "arrow",
        canHitAir = true, pierce = true, counterTag = "对空破甲 · 点杀重坦/魔龙", weaknessTag = "纯单体、极脆怕人海",
        desc = "高攻速远距破甲弓手，防空主力并点杀重甲高血目标",
        lore = "来自翡翠林地的精灵神射手，箭羽轻快如风，专挑最逼近城墙的敌人点射。",
        skillDesc = "超远射程 290 对空破甲速射，优先狙杀最接近城墙的目标",
        starDesc = {
            [1] = "基础高频点射（约 1.72 次/秒），可对空并无视重甲",
            [2] = "战力 ×3.4、攻速 +15%（约 1.98 次/秒），火力骤增",
            [3] = "战力 ×11.2、攻速 +35%（约 2.33 次/秒），觉醒连珠狙杀",
        } },
    mage     = { name = "星纱薇拉", shortName = "薇拉", archetype = "秘法女巫", rank = "Q", role = "远程",   starter = false, row = "back",  hp = 34,  atk = 17, cd = 1.35, range = 250, kind = "orb", splash = 46, slowT = 1.2, slowMul = 0.75,
        canHitAir = true, pierce = false, counterTag = "对空群控 · 克人海与空群", weaknessTag = "脆皮、难破重甲",
        desc = "对空/对地奥术爆裂范围法术，清杂与减速主力",
        lore = "皇家星象塔天才学徒，把星尘与幸运咒语揉进法球，炸裂并迟缓成群敌人。",
        skillDesc = "对空/对地奥术法球范围爆裂（半径 46），命中减速 25%（1.2 秒）",
        starDesc = {
            [1] = "对空/对地范围奥术爆裂 + 25% 减速（1.2 秒）",
            [2] = "战力 ×3.4、攻速 +15%，群体减速覆盖更密集",
            [3] = "战力 ×11.2、攻速 +35%，觉醒形态，毁灭级范围法术清场",
        } },
    assassin = { name = "夜影凯尔", shortName = "凯尔", archetype = "暗影刺客", rank = "S", role = "近战",   starter = false, row = "front", hp = 56,  atk = 20, cd = 0.72, range = 44,  aggroRange = 360, moveSpd = 104, leapRange = 280, leapCd = 2.8, critMul = 1.7, kind = "assassin_leap",
        canHitAir = false, leapHitsAir = true, pierce = true, counterTag = "破甲切后 · 闪袭猎远程/空军", weaknessTag = "纯单体、入人海易暴毙",
        desc = "闪袭突进高威胁或空中目标，无视护甲首击必暴击",
        lore = "行走于王城屋檐间的暗影密探，专猎厄运军团后排火魔与空中噩梦蝠。",
        skillDesc = "每 2.8 秒闪袭切入后排/飞行目标（射程 280），破甲必打 1.7× 暴击",
        starDesc = {
            [1] = "闪袭突进高威胁目标，破甲首击 1.7× 暴击",
            [2] = "战力 ×3.4、攻速与闪袭冷却 +15%，切后频率显著提升",
            [3] = "战力 ×11.2、攻速与闪袭冷却 +35%，觉醒形态，一击斩杀后排",
        } },
    cannon   = { name = "焰须巴林", shortName = "巴林", archetype = "矮人炮手", rank = "G", role = "远程",   starter = false, row = "back",  hp = 46,  atk = 24, cd = 1.75, range = 265, kind = "cannon", splash = 52, knockback = 20,
        canHitAir = false, pierce = false, counterTag = "仅对地 · 重炮群炸击退", weaknessTag = "完全不对空、攻速慢",
        desc = "地面重型轰炸爆破大片敌军并击退冲击（不对空）",
        lore = "铁炉山谷的传奇矮人火炮大师，扛着自制幸运加农炮一发轰飞厄运魔潮。",
        skillDesc = "地面重型榴弹大范围轰炸（半径 52）并强力击退（20 距，不对空）",
        starDesc = {
            [1] = "地面大范围高伤爆破 + 强力击退（20 距，不对空）",
            [2] = "战力 ×3.4、攻速 +15%，重炮持续压退地面敌阵",
            [3] = "战力 ×11.2、攻速 +35%，觉醒形态，地面炮火洗地轰碎敌群",
        } },
    necro    = { name = "幽灯莉丝", shortName = "莉丝", archetype = "唤灵术士", rank = "N", role = "召唤",   starter = false, row = "back",  hp = 42,  atk = 9,  cd = 1.25, range = 240, kind = "summon", summonCd = 3.2, maxMinions = 2,
        canHitAir = true, pierce = false, counterTag = "对空暗箭 · 骸卫抗单体怪", weaknessTag = "骸卫怕自爆/AOE清场",
        desc = "持续召唤地面古墓骸卫吸引火力，本体可射出对空暗影箭",
        lore = "曾掌管王室古墓的守夜术士，能唤醒沉睡的古墓骸卫重披战甲护卫城邦。",
        skillDesc = "每 3.2 秒召唤同星「古墓骸卫」扛线，并射出对空暗影箭",
        starDesc = {
            [1] = "召唤 1★ 古墓骸卫（HP 38 / ATK 8），最多同时存在 2 名",
            [2] = "战力 ×3.4、攻速 +15%，召唤 2★ 古墓骸卫（HP 129 / ATK 27），上限增至 3 名",
            [3] = "战力 ×11.2、攻速 +35%，觉醒形态，召唤 3★ 古墓骸卫（HP 426 / ATK 90），上限增至 4 名",
        } },
    priest   = { name = "圣咏艾琳", shortName = "艾琳", archetype = "圣光牧师", rank = "P", role = "辅助",   starter = false, row = "back",  hp = 44,  atk = 10, cd = 1.15, range = 260, kind = "heal", healAmt = 22,
        canHitAir = true, pierce = false, counterTag = "对空圣光 · 奶盾保核心", weaknessTag = "自身输出极低",
        desc = "治疗重伤友军（溢出转护盾），其余时间释放对空圣光弹",
        lore = "幸运大教堂的祈福圣女，圣光既能愈合伤痛，溢出光芒还会化作金色护盾。",
        skillDesc = "优先治疗血量 <85% 友军（溢出 80% 转护盾，上限 35% 血量），否则放圣光弹",
        starDesc = {
            [1] = "单次治疗 22（溢出转护盾），维持前排续航",
            [2] = "战力与治疗 ×3.4（单次治疗 75）、施法 +15%",
            [3] = "战力与治疗 ×11.2（单次治疗 246）、施法 +35%，觉醒圣辉护盾",
        } },
    bard     = { name = "金号里奥", shortName = "里奥", archetype = "战旗乐手", rank = "B", role = "辅助",   starter = false, row = "back",  hp = 46,  atk = 10, cd = 1.20, range = 260, kind = "buff", buffCd = 2.6, buffDur = 3.2, buffAtk = 0.28, buffSpd = 0.25, buffR = 160,
        canHitAir = true, pierce = false, counterTag = "对空音符 · 团辅充能放大器", weaknessTag = "无法单带清场",
        desc = "号角振奋周围友军攻击与攻速，并投射对空音符冲击",
        lore = "走遍王国酒馆的吟游诗人，吹响四叶草战号便能点燃全军攻速与战意。",
        skillDesc = "每 2.6 秒鼓舞半径 160 内友军（持续 3.2 秒），并投射音符冲击",
        starDesc = {
            [1] = "鼓舞周围友军：攻击 +28%、攻速 +25%（持续 3.2 秒）",
            [2] = "战力 ×3.4、攻速 +15%，鼓舞倍率 ×1.45（攻击 +41%、攻速 +36%）",
            [3] = "战力 ×11.2、攻速 +35%，觉醒形态，鼓舞倍率 ×1.90（攻击 +53%、攻速 +48%）",
        } },
    minion   = { name = "古墓骸卫", shortName = "骸卫", archetype = "召唤物", role = "召唤物", starter = false, row = "front", hp = 34, atk = 8,  cd = 0.90, range = 38,  aggroRange = 100, moveSpd = 84, cleaveR = 24, maxTargets = 1, kind = "melee_cleave", isMinion = true,
        canHitAir = false, pierce = false, taunt = true, tauntR = 80,
        desc = "幽灯莉丝召唤出的前线古墓骷髅卫士（仅对地，自带 80 半径微弱嘲讽拦路）" },
    -- 4 大跨兵种融合 4★ 神话英雄（皇冠★ 唯一王牌，每局上限 2 名；极致特化但保留短板）
    myth_paladin = { name = "圣殿神官", shortName = "神官", archetype = "神话·圣盾+牧师", rank = "MP", role = "神话", mythic = true, starter = false, row = "front",
        hp = 185, atk = 11, cd = 0.92, range = 50, aggroRange = 155, moveSpd = 74, taunt = true, tauntR = 185, knockback = 18, thorns = 0.45, kind = "tank_bash",
        canHitAir = false, pierce = false, counterTag = "大距嘲讽(185) · 仅对地护盾壁垒", weaknessTag = "不对空、单核清场慢",
        desc = "3★晨盾+3★牧师双核融合：极境嘲讽反伤与全队护盾（不对空）",
        lore = "光辉与壁垒合二为一的圣殿化身，以金色大盾守护城邦最后防线。",
        skillDesc = "嘲讽引怪并击退 18 距（反伤 45%，仅对地），持盾期间全队套盾并降地面惩戒",
        starDesc = { [4] = "皇冠 4★ 神话形态（×28.0 战力）：永固地面防线与全队护盾，需队友补防空与输出" } },
    myth_frostbow = { name = "霜箭魔导师", shortName = "霜导", archetype = "神话·射手+女巫", rank = "MF", role = "神话", mythic = true, starter = false, row = "back",
        hp = 42, atk = 21, cd = 0.62, range = 300, kind = "arrow", splash = 48, slowT = 1.6, slowMul = 0.65,
        canHitAir = true, pierce = true, counterTag = "对空破甲 · 极境冰雨洗地", weaknessTag = "极度脆弱、需前排嘲讽",
        desc = "3★神射+3★女巫双核融合：对空破甲极寒霜爆箭，但身板极脆怕切后",
        lore = "将星尘魔力与精灵羽箭熔于一身的冰霜女王，万箭齐发封锁整片战场。",
        skillDesc = "超远 300 对空破甲霜爆箭（半径 48 溅射 + 35% 减速 1.6 秒）",
        starDesc = { [4] = "皇冠 4★ 神话形态（×28.0 战力）：极寒破甲洗地，需前排嘲讽抵挡掘地突袭" } },
    myth_shadowblade = { name = "影刃剑圣", shortName = "影圣", archetype = "神话·剑卫+刺客", rank = "MS", role = "神话", mythic = true, starter = false, row = "front",
        hp = 96, atk = 26, cd = 0.66, range = 48, aggroRange = 360, moveSpd = 112, cleaveR = 54, maxTargets = 5, leapRange = 300, leapCd = 2.2, critMul = 2.1, kind = "assassin_leap",
        canHitAir = false, leapHitsAir = false, pierce = true, counterTag = "仅对地 · 极境地面破甲收割", weaknessTag = "完全不对空、断杀缺续航",
        desc = "3★剑卫+3★刺客双核融合：地面瞬移破甲五连顺劈，完全不对空",
        lore = "同时掌握光明顺劈与幽影暗杀的传奇剑圣，每道剑影皆饮血而归。",
        skillDesc = "每 2.2 秒闪袭切后打出 2.1× 破甲暴击，横扫至多 5 名地面敌人（不对空）",
        starDesc = { [4] = "皇冠 4★ 神话形态（×28.0 战力）：地面破甲收割机，必须配对空队友应对飞龙" } },
    myth_hellforge = { name = "炼狱炮匠", shortName = "炮匠", archetype = "神话·炮手+唤灵", rank = "MH", role = "神话", mythic = true, starter = false, row = "back",
        hp = 64, atk = 28, cd = 1.40, range = 275, kind = "cannon", splash = 62, knockback = 24, summonCd = 3.0, maxMinions = 4,
        canHitAir = false, pierce = false, counterTag = "仅对地 · 极境炮火+4★骸卫海", weaknessTag = "完全不对空、怕魔龙空军",
        desc = "3★炮手+3★唤灵双核融合：重型地面狱火巨炮兼召 4★ 骸卫（完全不对空）",
        lore = "以炼狱炉火锻造幽魂巨炮的传奇工匠，轰碎地面敌阵同时唤醒不灭骸卫海。",
        skillDesc = "每 3.0 秒召唤 4★ 古墓骸卫，地面主炮半径 62 重创击退（不对空）",
        starDesc = { [4] = "皇冠 4★ 神话形态（×28.0 战力）：地面爆破与骸卫海，无法拦截任何空中单位" } },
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
Config.UNITS.myth_paladin.fxPreset     = "paladin"
Config.UNITS.myth_frostbow.fxPreset    = "arcane_mage"
Config.UNITS.myth_shadowblade.fxPreset = "assassin"
Config.UNITS.myth_hellforge.fxPreset   = "cannoneer"

-- 地形牌 / 机关牌（抓到后在本波战场立即生效，不占卡池名额，多张同种可叠加等级）
Config.FIELDS = {
    frost_field = { name = "寒冰沼泽", category = "terrain", rank = "TF", label = "冰", icon = "field_frost", slowMul = 0.58, dps = 4, desc = "地形牌：敌军进入冰原移速 -42% 并持续受到霜冻伤害" },
    war_forge   = { name = "烈焰战阵", category = "terrain", rank = "TW", label = "焰", icon = "field_forge", atkBonus = 0.28, burnDps = 5, desc = "地形牌：本波我方攻击 +28%，攻击附带持续灼烧" },
    spike_trap  = { name = "穿刺地刺", category = "trap",    rank = "TS", label = "刺", icon = "field_spike", cd = 1.8, dmg = 24, knockback = 8, desc = "机关牌：前线周期弹出尖刺，重创并震退地面敌军" },
    arrow_tower = { name = "齿轮连弩", category = "trap",    rank = "TT", label = "弩", icon = "field_tower", cd = 0.68, dmg = 13, range = 270, desc = "机关牌：部署自动机械连弩，持续点射地面与飞行敌军" },
}

Config.UNIT_RANK_ORDER = { "J", "K", "A", "Q", "S", "G", "N", "P", "B" }
Config.FIELD_RANK_ORDER = { "TF", "TW", "TS", "TT" }

Config.STAR_MUL = { 1.0, 3.4, 11.2, 28.0 }
Config.STAR_SPD_MUL = { 1.0, 1.15, 1.35, 1.52 }
Config.MERGE_COUNT = 3
Config.MYTHIC_CAP = 2
Config.ROW_SLOTS = 6
Config.FIELD_X = { 35, 93, 151, 209, 267, 325 }

function Config.HeroStarStats(unitKey, star)
    local u = Config.UNITS[unitKey]
    if not u then return nil end
    local st = u.mythic and 4 or math.max(1, math.min(4, math.floor(tonumber(star) or 1)))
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
Config.ABSORB_RATIO = 0.20           -- 献祭固定吸收被献祭英雄当前总属性的 20%（纯属性叠加，无额外特效）
Config.ABSORB_RATIO_BY_STAR = { 0.20, 0.20, 0.20 }
Config.ABSORB_CONVERT_RATIO = 0.20
Config.IMPRINT_LEVELS = {}
Config.IMPRINT_TIER_MUL = { 1.0, 1.5, 2.0 }
Config.IMPRINT_TIER_NAME = { "普通", "精良", "传说" }
Config.IMPRINT_TIER_COL = {
    Config.PAL.text,
    { 196, 136, 255, 255 },
    Config.PAL.luck,
}
Config.MAX_IMPRINTS = 0

-- 每条印记的字段与装备同构（hpPct / atkPct / spdPct / skillPct / lifesteal / dmgRed / critChance / critMul / thorns），
-- 另有特殊字段：splashPct 溅射 / slowOnHit 命中减速 / bossDmg 首领增伤 / deathSummon 亡语召唤 /
-- killHeal 击杀回血 / regenPct 每秒回血 / startShield 开战护盾 / auraSpd 光环攻速 / minionCap 骸卫上限
Config.IMPRINTS = {
    whirl      = { name = "旋风", icon = "sword",    col = { 230, 96, 80, 255 },  splashPct = 0.30, meleeSplashOnly = true, desc = "近战横扫溅射地面敌人 30%（远程改为攻速+8%）" },
    valor      = { name = "斗志", icon = "sword",    col = { 240, 150, 70, 255 }, atkPct = 0.22,    desc = "攻击 +22%" },
    bulwark    = { name = "铁壁", icon = "shield",   col = { 96, 150, 230, 255 }, dmgRed = 0.15,    desc = "受到伤害 -15%" },
    spines     = { name = "荆棘", icon = "shield",   col = { 140, 190, 120, 255 }, thorns = 0.22, hpPct = 0.10, desc = "反弹 22% 伤害，生命 +10%" },
    rapid      = { name = "疾射", icon = "bow",      col = { 110, 200, 120, 255 }, spdPct = 0.20,   desc = "攻速 +20%" },
    hawkeye    = { name = "鹰眼", icon = "bow",      col = { 200, 220, 110, 255 }, critChance = 0.15, critMul = 1.8, desc = "15% 概率打出 1.8× 暴击" },
    frostbite  = { name = "霜咒", icon = "mage",     col = { 110, 200, 250, 255 }, slowOnHit = 0.75, desc = "命中使敌人减速 25%（1 秒）" },
    arcana     = { name = "奥能", icon = "mage",     col = { 150, 120, 250, 255 }, skillPct = 0.30, desc = "技能 / 治疗 / 召唤 / 鼓舞强度 +30%" },
    lethal     = { name = "致命", icon = "assassin", col = { 170, 90, 220, 255 }, critChance = 0.20, critMul = 2.0, desc = "20% 概率打出 2.0× 暴击" },
    bloodlust  = { name = "嗜血", icon = "assassin", col = { 220, 60, 80, 255 },  lifesteal = 0.15, desc = "命中吸取 15% 伤害回血" },
    blast      = { name = "爆裂", icon = "cannon",   col = { 244, 128, 44, 255 }, splashPct = 0.45, aoeSplashScale = true, desc = "范围攻击额外溅射 45%（纯单体限 15%）" },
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

local SCALED_IMPRINT_CACHE = {}
local function fmtPct(v) return math.floor(v * 100 + 0.5) .. "%" end

--- 按印记品质（1★普通×1.0 / 2★精良×1.5 / 3★传说×2.0）返回缩放后的数值表与说明（带缓存）
function Config.ImprintScaled(iid, tier)
    local im = Config.IMPRINTS[iid]
    if not im then return nil end
    local t = math.max(1, math.min(3, math.floor(tonumber(tier) or 1)))
    SCALED_IMPRINT_CACHE[iid] = SCALED_IMPRINT_CACHE[iid] or {}
    if SCALED_IMPRINT_CACHE[iid][t] then return SCALED_IMPRINT_CACHE[iid][t] end
    local mul = (Config.IMPRINT_TIER_MUL and Config.IMPRINT_TIER_MUL[t]) or 1
    local out = {
        id = iid, name = im.name, icon = im.icon, col = im.col, tier = t,
        tierName = (Config.IMPRINT_TIER_NAME and Config.IMPRINT_TIER_NAME[t]) or "普通",
        tierCol = (Config.IMPRINT_TIER_COL and Config.IMPRINT_TIER_COL[t]) or im.col,
    }
    for _, k in ipairs({ "hpPct", "atkPct", "spdPct", "skillPct", "lifesteal", "thorns",
        "splashPct", "bossDmg", "killHeal", "regenPct", "startShield", "auraSpd" }) do
        if im[k] then out[k] = im[k] * mul end
    end
    out.meleeSplashOnly = im.meleeSplashOnly == true
    out.aoeSplashScale = im.aoeSplashScale == true
    if im.dmgRed then out.dmgRed = math.min(0.35, im.dmgRed * mul) end
    if im.critChance then
        out.critChance = math.min(0.45, im.critChance * mul)
        out.critMul = 1 + ((im.critMul or 1.8) - 1) * mul
    end
    if im.slowOnHit then out.slowOnHit = math.max(0.45, 1 - (1 - im.slowOnHit) * mul) end
    if im.deathSummon then out.deathSummon = math.floor(im.deathSummon * mul + 0.5) end

    if iid == "whirl" then
        out.desc = "近战横扫溅射地面 " .. fmtPct(out.splashPct) .. "（远程+8%速）"
    elseif iid == "blast" then
        out.desc = "范围额外溅射 " .. fmtPct(out.splashPct) .. "（单体限 " .. fmtPct(math.min(0.25, 0.15 * mul)) .. "）"
    elseif iid == "valor" then
        out.desc = "攻击 +" .. fmtPct(out.atkPct)
    elseif iid == "bulwark" then
        out.desc = "受到伤害 -" .. fmtPct(out.dmgRed)
    elseif iid == "spines" then
        out.desc = "反弹 " .. fmtPct(out.thorns) .. " 伤害，生命 +" .. fmtPct(out.hpPct)
    elseif iid == "rapid" then
        out.desc = "攻速 +" .. fmtPct(out.spdPct)
    elseif iid == "hawkeye" or iid == "lethal" then
        out.desc = fmtPct(out.critChance) .. " 概率打出 " .. string.format("%.1f×", out.critMul) .. " 暴击"
    elseif iid == "frostbite" then
        out.desc = "命中使敌人减速 " .. fmtPct(1 - out.slowOnHit) .. "（1 秒）"
    elseif iid == "arcana" then
        out.desc = "技能 / 治疗 / 召唤 / 鼓舞强度 +" .. fmtPct(out.skillPct)
    elseif iid == "bloodlust" then
        out.desc = "命中吸取 " .. fmtPct(out.lifesteal) .. " 伤害回血"
    elseif iid == "siege" then
        out.desc = "对首领伤害 +" .. fmtPct(out.bossDmg)
    elseif iid == "deathrite" then
        out.desc = "阵亡时召唤 " .. out.deathSummon .. " 名古墓骸卫"
    elseif iid == "soulsiphon" then
        out.desc = "击杀敌人回复 " .. fmtPct(out.killHeal) .. " 生命"
    elseif iid == "mending" then
        local v = out.regenPct * 100
        out.desc = "每秒回复 " .. (math.abs(v - math.floor(v + 0.5)) < 0.05 and string.format("%d%%", math.floor(v + 0.5)) or string.format("%.1f%%", v)) .. " 生命"
    elseif iid == "aegis" then
        out.desc = "每波开战获得 " .. fmtPct(out.startShield) .. " 生命护盾"
    elseif iid == "warsong" then
        out.desc = "周围友军攻速 +" .. fmtPct(out.auraSpd)
    elseif iid == "fervor" then
        out.desc = "攻速 +" .. fmtPct(out.spdPct) .. "，攻击 +" .. fmtPct(out.atkPct)
    else
        out.desc = im.desc or ""
    end
    SCALED_IMPRINT_CACHE[iid][t] = out
    return out
end

Config.ULT_MANA_MAX = 100
Config.ULT_START_MANA = 20

-- 2★ 解锁：9 大英雄专属机制被动（流派联动核心）
Config.HERO_PASSIVES = {
    sword    = { name = "战意沸腾", desc = "每损 10% 生命，攻速 +12%、减伤 +4%（不再自带无限吸血）" },
    shield   = { name = "荆棘壁垒", desc = "持盾时反伤翻倍至 50%，受击为邻近友军加 8% 护盾" },
    bow      = { name = "猎杀标记", desc = "连射同目标每箭 +18% 伤害，目标 <30% 血必暴击" },
    mage     = { name = "寒霜碎裂", desc = "对减速/冻结/冰原目标伤害 +60%，击杀触发冰爆" },
    assassin = { name = "暗影收割", desc = "暴击或击杀敌人时立刻刷新「闪袭」冷却" },
    cannon   = { name = "连环引爆", desc = "命中灼烧/中毒目标立即引爆剩余持续伤（1.5× 炸裂）" },
    necro    = { name = "亡灵狂潮", desc = "骸卫阵亡自爆，并使己方唤灵与骸卫本波攻速 +12%" },
    priest   = { name = "圣辉折射", desc = "任意友军获得护盾时，立即降下圣光惩戒最近敌军" },
    bard     = { name = "狂想协奏", desc = "每次鼓舞额外为周围 3★ 友军回复 35 点必杀能量" },
    myth_paladin     = { name = "圣壁惩戒", desc = "持盾反伤升至 70%，受击为全队套 10% 护盾；任意友军获盾降地面惩戒" },
    myth_frostbow    = { name = "极寒猎印", desc = "连射每箭+20%伤且<35%血必暴；对减速/冰原目标+70%伤，击杀触发冰爆" },
    myth_shadowblade = { name = "斩魂瞬影", desc = "每损10%血+12%速+4%减伤；击杀回10%血，暴击或击杀刷新闪袭（不对空）" },
    myth_hellforge   = { name = "亡焰引爆", desc = "骸卫阵亡自爆并全团叠攻速；炮击引爆灼烧中毒造成 1.8× 地面轰炸" },
}

-- 3★/4★ 激活：充能必杀技（蓝条满 100 自动释放）
Config.HERO_ULTIMATES = {
    sword    = { name = "断空旋风斩", desc = "地面 360° 爆发横扫造成 2.2× 伤害，并回复 15% 生命（不对空）" },
    shield   = { name = "天启壁垒",   desc = "全队获得 35% 生命护盾，震退并冻结地面近敌 1.8 秒" },
    bow      = { name = "万箭齐发",   desc = "瞬间向地面/空中敌军齐射 7 支高伤破甲箭（每箭 1.1× 攻击）" },
    mage     = { name = "绝对零度",   desc = "冻结全场敌军 2.0 秒，并降下冰霜陨星全屏 1.8× 伤害（对空）" },
    assassin = { name = "影分身绝杀", desc = "连续 3 次瞬移破甲斩击最高血量目标，每次 1.6× 必暴" },
    cannon   = { name = "天火洗地",   desc = "齐射 3 发地面超级巨炮（每发 1.8× 大范围击退，不对空）" },
    necro    = { name = "亡灵天灾",   desc = "瞬间补满古墓骸卫，并令全部骸卫攻速与攻击 +45%" },
    priest   = { name = "圣域降临",   desc = "全队回血 45% 并套 25% 护盾，同时圣光轰击 3 敌（可对空）" },
    bard     = { name = "终焉交响",   desc = "拉满周围 3★ 友军必杀能量，全队 4 秒攻击/攻速 +50%" },
    myth_paladin     = { name = "神圣天穹",   desc = "全队回血45%+50%护盾，冻结地面近敌2.2秒并降5道地面圣光(1.2×)" },
    myth_frostbow    = { name = "极寒星雨",   desc = "冻结全场敌军2.2秒并齐射10支对空破甲冰箭（每箭1.35×大范围溅射）" },
    myth_shadowblade = { name = "瞬影万剑诀", desc = "对地面高血敌军5连瞬斩(2.0×破甲必暴+溅射)，回复15%生命（不对空）" },
    myth_hellforge   = { name = "冥火天罚",   desc = "补满4★地面骸卫且+60%速攻，齐射4发地面炼狱巨炮(2.2×，不对空)" },
}

-- 4★ 跨兵种双核融合配方（需 2 名指定 3★ 英雄在场，每局上限 2 名神话）
Config.MYTHIC_RECIPES = {
    { id = "myth_paladin",     a = "shield", b = "priest",   desc = "3★晨盾 + 3★牧师 · 嘲讽圣盾天雷" },
    { id = "myth_frostbow",    a = "bow",    b = "mage",     desc = "3★神射 + 3★女巫 · 极寒爆裂星雨" },
    { id = "myth_shadowblade", a = "sword",  b = "assassin", desc = "3★剑卫 + 3★刺客 · 瞬影吸血五连斩" },
    { id = "myth_hellforge",   a = "cannon", b = "necro",    desc = "3★炮手 + 3★唤灵 · 炼狱骸卫巨炮" },
}

--- 返回英雄按星级精准换算的【攻击/必杀】与【机制被动】
function Config.HeroSkillSummary(unitKey, star)
    local u = Config.UNITS[unitKey]
    if not u then return { skill = "", passive = "" } end
    local st = u.mythic and 4 or math.max(1, math.min(4, math.floor(tonumber(star) or 1)))
    local mul = Config.STAR_MUL[st] or 1
    local spdMul = (Config.STAR_SPD_MUL and Config.STAR_SPD_MUL[st]) or 1
    local aps = spdMul / math.max(0.1, u.cd or 1)
    local baseSkill
    if unitKey == "sword" then
        baseSkill = string.format("横扫至多 %d 名敌人（副目标受 65%% 伤害）", 2 + st)
    elseif unitKey == "shield" then
        baseSkill = "嘲讽引怪 + 重盾击退 14 距，受击反伤 25%"
    elseif unitKey == "bow" then
        baseSkill = string.format("优先点射最逼近城墙的目标（%.2f 箭/秒）", aps)
    elseif unitKey == "mage" then
        baseSkill = "奥术法球半径 46 爆裂，命中减速 25%（1.2 秒）"
    elseif unitKey == "assassin" then
        baseSkill = string.format("每 %.1f 秒闪袭切入后排/飞行目标，首击 1.7× 暴击", 2.8 / spdMul)
    elseif unitKey == "cannon" then
        baseSkill = "重型榴弹半径 52 大范围轰炸并击退 20 距"
    elseif unitKey == "necro" then
        baseSkill = string.format("每 3.2 秒召唤 %d★ 古墓骸卫（上限 %d 名，%d血/%d攻）",
            st, st + 1, math.floor(38 * mul + 0.5), math.floor(8 * mul + 0.5))
    elseif unitKey == "priest" then
        baseSkill = string.format("治疗 <85%% 血友军 %d 点（溢出 80%% 转护盾），满血射圣光弹", math.floor(22 * mul + 0.5))
    elseif unitKey == "bard" then
        local buffMul = 1 + (st - 1) * 0.45
        baseSkill = string.format("每 2.6 秒鼓舞半径 160 内友军 +%d%% 攻、+%d%% 速",
            math.floor(28 * buffMul + 0.5), math.floor(25 * buffMul + 0.5))
    else
        baseSkill = u.skillDesc or u.desc or ""
    end

    local p = Config.HERO_PASSIVES[unitKey]
    local ult = Config.HERO_ULTIMATES[unitKey]
    if st >= 4 then
        return {
            skill = (ult and ("【4★ 神话必杀·" .. ult.name .. "】" .. ult.desc .. "\n【普攻】" .. baseSkill)) or baseSkill,
            passive = p and ("【双核被动·" .. p.name .. "】" .. p.desc) or "",
        }
    elseif st == 1 then
        return {
            skill = baseSkill,
            passive = (p and ult) and string.format("2★解锁被动「%s」 · 3★解锁必杀「%s」", p.name, ult.name) or "基础阶段无被动，升星解锁机制",
        }
    elseif st == 2 then
        return {
            skill = baseSkill .. (ult and ("（3★ 解锁必杀「" .. ult.name .. "」）") or ""),
            passive = p and ("【2★ 被动·" .. p.name .. "】" .. p.desc) or "",
        }
    else
        return {
            skill = (ult and ("【3★ 必杀·" .. ult.name .. "】" .. ult.desc .. "\n【普攻】" .. baseSkill)) or baseSkill,
            passive = p and ("【2★ 被动·" .. p.name .. "】" .. p.desc) or "",
        }
    end
end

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
Config.UNIT_FACTION.myth_paladin = "royal"
Config.UNIT_FACTION.myth_frostbow = "ranger"
Config.UNIT_FACTION.myth_shadowblade = "ranger"
Config.UNIT_FACTION.myth_hellforge = "arcane"
Config.SUIT_SYNERGY_NEED = 3          -- 场上同花色 ≥3 名：该花色被动效果翻倍
Config.GILD_COST = 18                 -- 牌面镀金费用：为 3★/4★ 英雄刻上第二花色王冠

---------------------------------------------------------------------------
-- 流派系统 ③：3★ 晋升分支（升到 3★ 时二选一转职）
---------------------------------------------------------------------------
Config.PROMOTIONS = {
    sword    = {
        { id = "sword_berserk", name = "狂战剑圣", lifesteal = 0.20, splashPct = 0.30, atkPct = 0.20, desc = "吸血 20%，溅射 30%，攻击 +20%" },
        { id = "sword_oath",    name = "守誓骑士", hpPct = 0.45, dmgRed = 0.20, taunt = true, tauntR = 120, desc = "生命 +45%，受伤 -20%，获得 120 半径嘲讽" },
    },
    shield   = {
        { id = "shield_bastion", name = "圣殿壁垒", hpPct = 0.55, startShield = 0.40, tauntR = 85, desc = "生命 +55%，开战护盾 40%，嘲讽缩至近身 85" },
        { id = "shield_avenger", name = "战吼铁卫", thorns = 0.30, tauntR = 210, tauntWeak = 0.15, desc = "嘲讽扩至 210，被嘲讽敌人攻击 -15%，反伤 +30%" },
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
        id = "thorns_crown", name = "荆棘王冠", tag = "嘲讽·反伤",
        icon = "equip_thorns_crown", col = { 238, 196, 86, 255 },
        hpPct = 0.25, thorns = 0.35, deathBlastPct = 0.40, taunt = true, tauntR = 110,
        desc = "HP+25%，110 半径嘲讽光环，反伤 35%；阵亡爆裂 40% 最大生命真伤",
    },
    -- 传世红装（2 件基础装备锻造合成，仅占 1 格装备槽，带质变词条）
    relic_crimson_edge = {
        id = "relic_crimson_edge", name = "饮血魔剑", tag = "红装·魔剑", tier = "relic",
        icon = "relic_crimson_edge", col = { 255, 86, 86, 255 },
        atkPct = 0.55, critChance = 0.45, critMul = 2.3, lifesteal = 0.40, critLifesteal = 0.15,
        desc = "ATK+55%，45%暴击(2.3×)，40%吸血，暴击额外回复15%伤害生命",
    },
    relic_chrono_tome = {
        id = "relic_chrono_tome", name = "时停秘典", tag = "红装·秘典", tier = "relic",
        icon = "relic_chrono_tome", col = { 255, 118, 92, 255 },
        skillPct = 0.75, spdPct = 0.40, doubleEvery = 3, fullStartMana = true, doubleUlt = true,
        desc = "技能+75%，攻速+40%，3连击；开战满蓝且必杀技连放两次！",
    },
    relic_aegis_crown = {
        id = "relic_aegis_crown", name = "不朽圣铠", tag = "红装·圣铠", tier = "relic",
        icon = "relic_aegis_crown", col = { 255, 152, 76, 255 },
        hpPct = 0.95, dmgRed = 0.35, thorns = 0.65, startShield = 0.45, deathBlastPct = 0.60, taunt = true, tauntR = 140,
        desc = "HP+95%，140 半径嘲讽，受伤-35%，反伤65%，开战45%护盾，阵亡60%真伤爆裂",
    },
    relic_titan_cleaver = {
        id = "relic_titan_cleaver", name = "血狱重斧", tag = "红装·重斧", tier = "relic",
        icon = "relic_titan_cleaver", col = { 246, 84, 72, 255 },
        hpPct = 0.65, atkPct = 0.50, lifesteal = 0.35, splashPct = 0.45, bossDmg = 0.45,
        desc = "HP+65%，ATK+50%，吸血35%，溅射45%，对首领伤害+45%",
    },
    relic_gale_fang = {
        id = "relic_gale_fang", name = "追风幻刃", tag = "红装·幻刃", tier = "relic",
        icon = "relic_gale_fang", col = { 255, 128, 108, 255 },
        atkPct = 0.25, spdPct = 0.50, critChance = 0.45, critMul = 2.3, doubleEvery = 2,
        desc = "攻速+50%，ATK+25%，45%暴击(2.3×)，每2次出手必触发连击",
    },
    relic_soul_scepter = {
        id = "relic_soul_scepter", name = "冥魂权杖", tag = "红装·权杖", tier = "relic",
        icon = "relic_soul_scepter", col = { 236, 98, 168, 255 },
        skillPct = 0.70, hpPct = 0.45, slowOnHit = 0.65, manaBonus = 16, deathSummon = 2,
        desc = "技能+70%，HP+45%，命中减速35%，出手+16蓝，亡语召2骸卫",
    },
}

Config.RELIC_ORDER = {
    "relic_crimson_edge", "relic_chrono_tome", "relic_aegis_crown",
    "relic_titan_cleaver", "relic_gale_fang", "relic_soul_scepter",
}
Config.RELIC_RECIPES = {
    { id = "relic_crimson_edge",  a = "blood_blade",   b = "crit_dagger" },
    { id = "relic_chrono_tome",   a = "arcane_tome",   b = "swift_feather" },
    { id = "relic_aegis_crown",   a = "titan_armor",   b = "thorns_crown" },
    { id = "relic_titan_cleaver", a = "blood_blade",   b = "titan_armor" },
    { id = "relic_gale_fang",     a = "swift_feather", b = "crit_dagger" },
    { id = "relic_soul_scepter",  a = "arcane_tome",   b = "thorns_crown" },
}

-- 战魂坐骑（仅 3★ / 4★ 英雄可骑乘，独立坐骑槽，不占装备格）
Config.MOUNT_ORDER = { "mount_warhorse", "mount_bonedragon", "mount_griffin", "mount_goldcat" }
Config.MOUNT_MILESTONE_WAVES = { [4] = 1, [8] = 1 }
Config.MOUNTS = {
    mount_warhorse = {
        id = "mount_warhorse", name = "皇家战马", tag = "冲锋",
        icon = "mount_warhorse", col = { 244, 192, 82, 255 },
        hpPct = 0.25, atkPct = 0.20, chargeWave = true,
        desc = "HP+25%，ATK+20%；每波开战冲锋震退前线敌军并造成1.6×冲击伤害",
    },
    mount_bonedragon = {
        id = "mount_bonedragon", name = "幽冥骨龙", tag = "龙息",
        icon = "mount_bonedragon", col = { 168, 114, 248, 255 },
        atkPct = 0.25, skillPct = 0.45, dragonBreath = true,
        desc = "ATK+25%，技能+45%；攻击附带高额龙息持续灼烧",
    },
    mount_griffin = {
        id = "mount_griffin", name = "风行狮鹫", tag = "飓风",
        icon = "mount_griffin", col = { 96, 214, 246, 255 },
        spdPct = 0.35, dmgRed = 0.22, windGust = true,
        desc = "攻速+35%，受伤-22%；每5秒唤起飓风击退敌军并获15%护盾",
    },
    mount_goldcat = {
        id = "mount_goldcat", name = "金箔招财猫", tag = "生金",
        icon = "mount_goldcat", col = { 255, 214, 82, 255 },
        critChance = 0.22, critMul = 2.0, manaBonus = 10, ultGold = 6,
        desc = "暴击+22%(2.0×)，出手+10蓝；每次施放必杀技额外爆出+6金币",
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
    normal = { name = "普通骰",   faces = { 1, 2, 3, 4, 5, 6 }, desc = "掷出 1~6 点，几点就召唤几个英雄" },
    lead   = { name = "灌铅骰",   faces = { 4, 4, 5, 5, 6, 6 }, tint = { 132, 138, 152, 255 }, desc = "只出 4~6 点，稳定召唤 4~6 个英雄" },
    gold   = { name = "黄金骰",   faces = { 1, 2, 3, 4, 5, 6 }, tint = { 240, 196, 80, 255 }, goldPips = true, desc = "按点数召唤，并额外获得等额金币" },
    double = { name = "狂欢骰",   faces = { 1, 2, 3, 4, 5, 6 }, tint = { 236, 94, 138, 255 }, extraDraws = 2, desc = "按点数召唤，并额外多抽 +2 次" },
    haste  = { name = "迅捷骰",   faces = { 2, 2, 3, 4, 5, 6 }, tint = { 92, 212, 240, 255 }, hasteBonus = 0.25, desc = "掷出 2~6 点召唤，且本波全军攻速 +25%" },
    doom   = { name = "厄运黑骰", faces = { 1, 2, 3, 4, 5, 6 }, tint = { 74, 44, 118, 255 }, curse = true, desc = "每点使敌军+3%属性，且召唤数 -1（至少 1），可净化" },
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
    { kind = "coin", type = "copper" },
    { kind = "coin", type = "lucky" },
}
Config.HAND_SIZE = 5
Config.MAX_HAND = 7
Config.THROWS_PER_WAVE = 1                -- 正式关卡每波只抓一把
Config.TUTORIAL_THROWS = 3                -- 教学关沿用原来的三把固定脚本
Config.RAISE_COST = 6
Config.RAISE_STEP = 4
Config.PURIFY_COST = 12
Config.PURIFY_STEP = 4
Config.AUTO_START_DELAY = 1.6
Config.LUCK_MAX = 3
Config.LUCK_BAD = 1                       -- 本把召唤 ≤ 1 个兵 → 转运槽 +1；满 3 格下一把骰子必落 6 点

---------------------------------------------------------------------------
-- 骰子池与核心规则说明（3×3 图鉴）
---------------------------------------------------------------------------
Config.COMBOS = {
    normal_die  = { name = "普通骰",   short = "1~6抽",   desc = "每次必从骰子池抽 1 颗投出：几点就抽几次召唤几名英雄" },
    lead_die    = { name = "灌铅骰",   short = "4~6抽",   desc = "保底高点骰子：只出 4、5、6 点，稳定召唤 4~6 名英雄" },
    gold_die    = { name = "黄金骰",   short = "点数+金", desc = "按点数召唤英雄，并额外获得等额金币（如 5 点 = 5 抽 + 5 金）" },
    double_die  = { name = "狂欢骰",   short = "点数+2抽", desc = "按点数召唤，并额外叠加 +2 次抽签（配合 6 点可一次 8 抽！）" },
    haste_die   = { name = "迅捷骰",   short = "2~6·速",  desc = "保底 2~6 点召唤，且令本波全军攻速额外 +25%" },
    doom_die    = { name = "厄运黑骰", short = "负面骰",  desc = "混入骰子池会稀释好骰：召唤 -1 且敌军强化；建议花金币净化" },
    mystery_six = { name = "6点大吉",  short = "送盲盒",  desc = "非教学局骰子掷出 6 点时，额外赠送【惊喜盲盒】×1" },
    coin_boost  = { name = "硬币修正", short = "滚雪球",  desc = "骰点决定基础抽数后，硬币正面（幸运/复制/命运/皇冠）再放大收益" },
    lucky       = { name = "转运",     short = "必出6点", desc = "连续 3 把仅召唤 0~1 个兵：下一把投出的好骰必定落成 6 点" },
    -- 兼容旧 key（若无头测试/旧文案引用）
    loose    = { name = "散骰",   short = "+1 抽",  desc = "掷出多少点就抽几次" },
    pair     = { name = "对子",   short = "+2 抽",  desc = "旧版对子" },
    straight = { name = "顺子",   short = "+3 抽",  desc = "旧版顺子" },
    leopard  = { name = "豹子",   short = "+4 抽",  desc = "旧版豹子" },
    run4     = { name = "四连顺", short = "+5 抽",  desc = "旧版四连顺" },
    four     = { name = "四条",   short = "+10 抽", desc = "旧版四条" },
    run5     = { name = "五连顺", short = "+9 抽",  desc = "旧版五连顺" },
    five     = { name = "五条",   short = "+16 抽", desc = "旧版五条" },
    run6     = { name = "大顺",   short = "+14 抽", desc = "旧版大顺" },
    sixkind  = { name = "六条",   short = "+25 抽", desc = "旧版六条" },
}
Config.COMBO_ORDER = { "normal_die", "lead_die", "gold_die", "double_die", "haste_die", "doom_die", "mystery_six", "coin_boost", "lucky" }

---------------------------------------------------------------------------
-- 敌人（厄运军）
---------------------------------------------------------------------------
Config.ENEMIES = {
    slime    = { name = "厄运史莱姆", ai = "patrol", aggroR = 78,  hp = 36,  spd = 36, atk = 8,  cd = 1.0, radius = 13, wallDmg = 1, gold = 1 },
    skeleton = { name = "骷髅兵",     ai = "patrol", aggroR = 96,  hp = 78,  spd = 30, atk = 12, cd = 1.05, radius = 13, wallDmg = 2, gold = 2 },
    bat      = { name = "噩梦蝠",     ai = "air",    aggroR = 0,   hp = 28,  spd = 56, atk = 6,  cd = 0.8, radius = 11, wallDmg = 1, gold = 1, flying = true },
    imp      = { name = "厄运火魔",   ai = "ranged", aggroR = 0,   hp = 48,  spd = 32, atk = 11, cd = 1.35, range = 135, ranged = true, radius = 13, wallDmg = 2, gold = 2 },
    swarm    = { name = "厄运小鬼潮", ai = "siege",  aggroR = 0,   hp = 19,  spd = 50, atk = 5,  cd = 0.78, radius = 9, wallDmg = 1, gold = 1, isSwarm = true, spawnPack = 3 },
    armored  = { name = "黑曜石重甲", ai = "siege",  aggroR = 0,   hp = 150, spd = 22, atk = 17, cd = 1.25, radius = 16, wallDmg = 3, gold = 3, armor = 0.55 },
    drake    = { name = "厄运魔龙",   ai = "air",    aggroR = 0,   hp = 120, spd = 33, atk = 16, cd = 1.20, radius = 16, wallDmg = 4, gold = 3, flying = true },
    burrower = { name = "掘地毒爆魔", ai = "diver",  aggroR = 0,   hp = 60,  spd = 45, atk = 14, cd = 0.95, radius = 13, wallDmg = 2, gold = 2, backlineDiver = true, deathBoom = 2.0 },
    boss     = { name = "厄运骰魔",   ai = "siege",  aggroR = 52,  hp = 1320, spd = 13, atk = 34, cd = 1.35, radius = 30, wallDmg = 8, gold = 30, boss = true },
}
Config.ENEMIES.imp.fxPreset      = "fire_mage"     -- 火魔远程：火球弹道 + 小型爆炸
Config.ENEMIES.skeleton.fxPreset = "warrior"
Config.ENEMIES.slime.fxPreset    = "plaguebearer"
Config.ENEMIES.bat.fxPreset      = "beast"
Config.ENEMIES.swarm.fxPreset    = "beast"
Config.ENEMIES.armored.fxPreset  = "guardian"
Config.ENEMIES.drake.fxPreset    = "fire_mage"
Config.ENEMIES.burrower.fxPreset = "assassin"
Config.ENEMIES.boss.fxPreset     = "guardian"      -- 骰魔重锤：震地冲击
Config.WAVE_HP_GROWTH = 1.73    -- v6 交战纵深修复后（远程怪不再白嫖）重新调平（目标随机自动玩 30%-55% 通关）
Config.WAVE_ATK_GROWTH = 1.41
Config.BOSS_EVERY = 5
Config.RUN_WAVES = 10
Config.WALL_HP = 20

function Config.WaveList(n)
    local list = {}
    local count = n <= Config.RUN_WAVES and (6 + n * 2) or math.min(44, 24 + (n - Config.RUN_WAVES) * 3)
    for i = 1, count do
        local r = (i * 7 + n * 3) % 12
        local kind = "slime"
        if n == 2 then
            if r < 4 then kind = "skeleton" end
        elseif n == 3 then
            -- 第 3 波引入早期空军 + 人海考题
            if r < 3 then kind = "skeleton"
            elseif r == 4 or r == 9 then kind = "swarm"
            elseif r >= 10 then kind = "bat" end
        elseif n == 4 then
            -- 第 4 波引入重甲 + 远程火魔
            if r < 3 then kind = "skeleton"
            elseif r == 5 or r == 11 then kind = "imp"
            elseif r == 6 or r == 10 then kind = "armored"
            elseif r >= 8 then kind = "bat" end
        elseif n == 5 then
            if r < 3 then kind = "skeleton"
            elseif r == 4 then kind = "swarm"
            elseif r == 5 then kind = "imp"
            elseif r == 7 then kind = "armored"
            elseif r >= 10 then kind = "bat" end
        elseif n == 6 then
            -- 第 6 波主打空军 + 人海浪潮（逼出防空与AOE）
            if r <= 2 then kind = "drake"
            elseif r <= 5 then kind = "bat"
            elseif r <= 8 then kind = "swarm"
            else kind = "skeleton" end
        elseif n == 7 then
            -- 第 7 波主打重甲 + 掘地切后（逼出破甲与前排嘲讽）
            if r <= 3 then kind = "armored"
            elseif r <= 6 then kind = "burrower"
            elseif r <= 9 then kind = "imp"
            else kind = "skeleton" end
        elseif n >= 8 then
            -- 第 8 波起与无尽模式全兵种立体克制考题（随波次轮替侧重）
            if r <= 1 then kind = "swarm"
            elseif r <= 3 then kind = "skeleton"
            elseif r <= 5 then kind = "armored"
            elseif r <= 7 then kind = (n % 2 == 0) and "drake" or "bat"
            elseif r <= 9 then kind = "burrower"
            else kind = "imp" end
        end
        list[#list + 1] = kind
    end
    local isBossWave = n <= Config.RUN_WAVES and (n % Config.BOSS_EVERY == 0)
        or (n > Config.RUN_WAVES and n % 3 == 0)
    if isBossWave then list[#list + 1] = "boss" end
    return list
end

local THREAT_DEFS = {
    air   = { key = "air",   label = "空军", col = { 104, 212, 255, 255 } },
    armor = { key = "armor", label = "重甲", col = { 196, 174, 146, 255 } },
    swarm = { key = "swarm", label = "人海", col = { 126, 224, 128, 255 } },
    diver = { key = "diver", label = "突袭", col = { 246, 98, 128, 255 } },
    boss  = { key = "boss",  label = "首领", col = { 255, 204, 64, 255 } },
}
local WAVE_THREAT_CACHE = {}

--- 返回第 n 波备战威胁标签（空军/重甲/人海/突袭/首领，带缓存）
function Config.WaveThreats(n)
    n = math.max(1, math.floor(tonumber(n) or 1))
    if WAVE_THREAT_CACHE[n] then return WAVE_THREAT_CACHE[n] end
    local seen = {}
    for _, kind in ipairs(Config.WaveList(n)) do
        local def = Config.ENEMIES[kind]
        if def then
            if def.boss then seen.boss = true end
            if def.flying then seen.air = true end
            if (def.armor or 0) > 0 then seen.armor = true end
            if def.isSwarm then seen.swarm = true end
            if def.backlineDiver then seen.diver = true end
        end
    end
    local out = {}
    for _, key in ipairs({ "boss", "air", "armor", "diver", "swarm" }) do
        if seen[key] and #out < 4 then out[#out + 1] = THREAT_DEFS[key] end
    end
    WAVE_THREAT_CACHE[n] = out
    return out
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
    -- 骰子 / 硬币 / 强化（放入独立骰子池或卡池）
    { id = "dieLead",     name = "灌铅骰",     tag = "骰·4~6",   slot = "util",  icon = "die",         desc = "加入骰子池：只出 4~6 点，稳出高召唤数", item = { kind = "die", type = "lead" } },
    { id = "dieGold",     name = "黄金骰",     tag = "骰·生金",  slot = "util",  icon = "die",         desc = "加入骰子池：按点数召唤并同步获得等额金币", item = { kind = "die", type = "gold" } },
    { id = "dieDouble",   name = "狂欢骰",     tag = "骰·抽+2",  slot = "util",  icon = "die",         desc = "加入骰子池：按点数召唤后，额外再多抽 +2 次", item = { kind = "die", type = "double" } },
    { id = "dieHaste",    name = "迅捷骰",     tag = "骰·2~6速", slot = "util",  icon = "die",         desc = "加入骰子池：出 2~6 点召唤且全军攻速 +25%", item = { kind = "die", type = "haste" } },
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
