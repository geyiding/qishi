-- scripts/data/Lineups.lua
-- 7 套经典成型最优阵容数据表（英雄 × 地形 × 装备/红装 × 坐骑跨层平替方案）

local Lineups = {}

Lineups.LIST = {
    {
        id = "dot_blast",
        name = "毒火核爆流",
        tag = "引爆清屏",
        col = { 126, 226, 114, 255 },
        summary = "群体挂毒挂火 + 易伤 → 炮手重炮一发引爆全部剩余持续伤",
        coreUnits = { "plague", "cannon", "shield" },
        fields = { "venom_mire", "war_forge" },
        equips = { "venom_blade", "relic_plague_furnace", "arcane_tome" },
        mounts = { "mount_bonedragon" },
        substitutes = "· 没抓到【瘟疫药师】：用地形「腐毒泥潭 / 烈焰战阵」、装备「剧毒淬刃」、坐骑「幽冥骨龙」或梅花花色平替挂毒火。\n· 没升到【2★焰须巴林】：锻造红装「瘟疫熔炉」给任意群攻手也能直接引爆全场。",
        tips = "站位重点：前排卡住地面防线防漏怪，药师和炮手站后排互保输出；优先给炮手堆法强与攻击。"
    },
    {
        id = "aegis_thorns",
        name = "铁桶反伤天雷流",
        tag = "前排永固",
        col = { 244, 196, 86, 255 },
        summary = "前排高免伤保盾 + 持盾反伤翻倍 + 获盾降圣光天雷",
        coreUnits = { "shield", "smith", "priest" },
        fields = { "aegis_sanctum" },
        equips = { "titan_armor", "thorns_crown", "relic_aegis_crown" },
        mounts = { "mount_tortoise", "mount_griffin" },
        substitutes = "· 没抓到【铁壁圣匠】：用地形「圣壁祭坛」直接给全前排 -15% 受伤并每 4.5 秒刷 10% 盾。\n· 没抓到【晨盾亚瑟】：用「荆棘王冠 / 不朽圣铠」或坐骑「玄铁圣龟」给任意高血前排补嘲讽与反伤。",
        tips = "双 3★ 晨盾+圣咏艾琳可融合 4★「圣殿神官」成为终极铁壁，但需配1名对空后排防飞龙偷家。"
    },
    {
        id = "backline_carry",
        name = "四保一后排大核流",
        tag = "极致炮台",
        col = { 255, 214, 96, 255 },
        summary = "双前排死保后排拐，把神射/女巫攻速、暴击与破甲叠到极限",
        coreUnits = { "bow", "oracle", "bard", "shield" },
        fields = { "sniper_perch", "war_forge" },
        equips = { "crit_dagger", "swift_feather", "relic_gale_fang" },
        mounts = { "mount_pegasus", "mount_goldcat" },
        substitutes = "· 没抓到【星陨督军】：用地形「鹰眼高台」给全后排 +25% 攻、+45 射程。\n· 没抓到【风语希尔】：换焰须巴林吃暴击爆破地面，或配坐骑「雷霆天马」强化穿甲暴击。",
        tips = "后排拐身板极脆怕掘地魔和空军，务必确保前排有亚瑟/铁壁圣匠嘲讽兜底或「圣壁祭坛」防切后。"
    },
    {
        id = "frost_shatter",
        name = "极寒永冻碎冰流",
        tag = "强控冻结",
        col = { 108, 212, 255, 255 },
        summary = "大范围减速叠霜印触发强制冻结 + 易伤，配合碎冰 60% 暴伤蒸发",
        coreUnits = { "lich", "mage", "bow" },
        fields = { "frost_field" },
        equips = { "frost_core", "relic_winter_heart" },
        mounts = { "mount_frostwolf" },
        substitutes = "· 没抓到【寒霜巫妖】：用装备「极寒霜核」（满3层冰冻）或坐骑「冰原霜狼」平替硬控。\n· 没抓到【寒冰沼泽】：依靠 1★星纱薇拉 + 极寒霜核自建减速与冻结循环。",
        tips = "3★神射+3★女巫可融合 4★「霜箭魔导师」毕业；冻结能打断冲城铁甲魔像与掘地魔突袭。"
    },
    {
        id = "storm_chain",
        name = "高频感电连锁流",
        tag = "全屏电链",
        col = { 96, 224, 246, 255 },
        summary = "高频速射手连续触发感电闪电链，跨地面/空中全屏弹射清杂",
        coreUnits = { "bow", "bard", "oracle" },
        fields = { "storm_altar", "arrow_tower" },
        equips = { "storm_coil", "relic_thunder_wrath", "swift_feather" },
        mounts = { "mount_pegasus" },
        substitutes = "· 本体系零固定单卡门槛：地形「雷鸣祭坛」、装备「雷鸣线圈」或红装「雷神之怒」任意有 1 件即可起飞。\n· 没有高星希尔时，用「齿轮连弩」+「金号里奥」一样能高频点出闪电链。",
        tips = "「雷神之怒」暴击必出 4 链破甲天雷，搭配【星陨督军】或【雷霆天马】可把闪电链清屏密度翻倍。"
    },
    {
        id = "blood_berserk",
        name = "控血不死狂战流",
        tag = "残血战神",
        col = { 244, 98, 98, 255 },
        summary = "残血跨波保留触发剑卫高攻速/高减伤被动，配护盾/锁血抗住绝不倒",
        coreUnits = { "sword", "smith", "assassin" },
        fields = { "blood_altar" },
        equips = { "blood_blade", "relic_titan_cleaver", "relic_crimson_edge" },
        mounts = { "mount_bloodbear" },
        substitutes = "· 没抓到【血狱战熊】锁血：用地形「血战祭坛」（全军15%吸血 + 半血+35%攻）搭配护盾硬扛爆发。\n· 千万别无脑用圣咏艾琳把残血罗兰一口奶满，改用护盾辅助「铁壁圣匠」保血线更强。",
        tips = "血量越低攻速和免伤越高；真掉血危急时可用【三合一合星】或战后【翡翠甘露】精准控血。"
    },
    {
        id = "undead_swarm",
        name = "亡灵自爆人海流",
        tag = "召唤叠速",
        col = { 188, 128, 250, 255 },
        summary = "骸卫海前排嘲讽挡线，阵亡自爆并给全团骸卫/唤灵无限叠攻速",
        coreUnits = { "necro", "bard", "cannon" },
        fields = { "crypt_altar" },
        equips = { "arcane_tome", "relic_soul_scepter", "relic_chrono_tome" },
        mounts = { "mount_warhorse" },
        substitutes = "· 没抽到高星【幽灯莉丝】：用地形「幽冥坟冢」（每 6.5 秒自招骸卫 + 召唤物血攻+30%）或红装「冥魂权杖」平替召唤源。",
        tips = "3★幽灯+3★炮手可融合 4★「炼狱炮匠」招 4★ 骸卫并引爆炮击；注意留至少 1 名对空后排。"
    },
}

return Lineups
