-- scripts/data/UpdateNotes.lua
-- 更新公告数据源（按日期倒序排列，最新一期永远在 entries[1]）。
-- 内容指纹用于驱动「设置 / 更新公告」未读红点，点击后标记已读并持久化。

local M = {}

M.entries = {
    {
        date = "2026-12-02",
        title = "战斗特效大升级 · 60 组华丽技能特效与音效",
        items = {
            "全新手绘序列帧特效：斩击、重劈、暗影刺击、圣盾猛击、箭矢/奥术/圣光/暗影命中等职业普攻各具特色",
            "新增 18 种飞行道具（火球、冰锥、炮弹、音符弹、暗影箭……）与烈焰爆炸、天雷、冰霜新星、治愈之光、护盾结界、升星荣光等技能演出",
            "敌人冰缓/灼烧/中毒状态实时可见，Boss 登场与击杀拥有专属爆炸与金币迸溅",
            "配套 50 个技能音效，多声道轮转播放，打击感更爽快",
        },
    },
    {
        date = "2026-12-02",
        title = "星级跃迁 · 英雄装备牌与惊喜盲盒",
        items = {
            "高星实力质变：2★ 大于 3 个 1★（3.4×基础战力 + 15% 攻速），3★ 大于 3 个 2★（11.2×基础战力 + 35% 攻速 + 技能进化）",
            "新增 6 件自走棋式英雄装备牌：嗜血战刃、疾风羽翼、泰坦重甲、破甲暴刃、奥术法典、荆棘王冠",
            "装备牌直接存入「装备行囊」并贴给场上英雄卡牌（每卡最多 2 件，绝不进牌袋污染抽牌），合星自动继承",
            "新增「惊喜盲盒」：掷出高阶骰型（骰数奖励≥+3）或通关第 2/4/5/6/8 波必掉，也可在盲盒入口用金币购买",
        },
    },
    {
        date = "2026-12-02",
        title = "战术拓展 · 9大兵种主动交锋与地形机关牌",
        items = {
            "卡牌战场升级：近战/坦克/刺客卡会主动迎敌交锋，新敌人「厄运火魔」登场",
            "新增 6 个流派兵种：秘法女巫、暗影刺客、矮人炮手、唤灵术士、圣光牧师、战旗乐手",
            "开局默认 3 个基础兵种，后续通过每波「3选1」自由构筑流派卡组",
            "新增 4 张地形/机关牌：寒冰沼泽、烈焰战阵、穿刺地刺、齿轮连弩",
        },
    },
    {
        date = "2026-12-02",
        title = "节奏调整 · 每波只抓一把",
        items = {
            "正式关卡每波由抓 3 把改为抓 1 把，抓一把的规则不变",
            "新手教学关保留原来的三把演示",
        },
    },
    {
        date = "2026-12-02",
        title = "玩法 v3 · 卡池 + 老虎机抽签",
        items = {
            "人头牌组成卡池，骰子只决定抽几次",
            "保底抽 1 次：散骰 +1 / 对子 +2 / 顺子 +3 / 豹子 +4",
            "支持 4~6 颗骰子的四条、五连顺等更高奖励",
            "新增每把结算弹窗与老虎机抽取演出，点击可跳过",
            "抓一把成分完全随机：没抓到牌就无法召唤",
        },
    },
    {
        date = "2026-12-01",
        title = "正式版 · 桌游奇幻全面焕新",
        items = {
            "全套手绘 3D 桌游贴图与雕花框体上线",
            "新增 3 枚传奇硬币与 3 套棋子觉醒外观",
            "第 4 波起新增厄运诅咒牌骰与金币净化",
            "过关后支持精简袋子、二倍速与自动战斗",
            "上线双端自动存档、兑换码与背景音乐音效",
        },
    },
    {
        date = "2026-11-20",
        title = "原型预览 · 核心抛掷与自走棋上线",
        items = {
            "上线俯视牌桌物理掷骰、翻币与近邻配对",
            "支持 JQKA 大王兵种召唤与三合一升星",
            "实装 10 波厄运军团与 5/10 波骰魔首领战",
        },
    },
}

function M.Latest()
    return M.entries[1]
end

function M.LatestId()
    local e = M.entries[1]
    if not e then return "" end
    local raw = (e.date or "") .. "|" .. (e.title or "") .. "|" .. table.concat(e.items or {}, "|")
    -- 确定性 FNV-1a 风格 32 位哈希（Lua 5.4 安全位运算/模运算）
    local h = 2166136261
    for i = 1, #raw do
        h = ((h ~ raw:byte(i)) * 16777619) % 4294967296
    end
    return string.format("%s#%u", e.date or "", h)
end

function M.HasUnread(meta)
    local id = M.LatestId()
    if id == "" then return false end
    local seen = meta and meta.seenUpdateNoteId or ""
    return seen ~= id
end

function M.MarkRead(meta)
    local id = M.LatestId()
    if id == "" or not meta then return false end
    if meta.seenUpdateNoteId ~= id then
        meta.seenUpdateNoteId = id
        return true
    end
    return false
end

return M
