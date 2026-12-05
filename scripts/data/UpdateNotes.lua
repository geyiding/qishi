-- scripts/data/UpdateNotes.lua
-- 更新公告数据源（按日期倒序排列，最新一期永远在 entries[1]）。
-- 内容指纹用于驱动「设置 / 更新公告」未读红点，点击后标记已读并持久化。
-- 文案规范：标题 ≤ 12 字，每条 ≤ 16 字，每期 ≤ 4 条，只写玩家能感知的变化。

local M = {}

M.entries = {
    {
        date = "2026-12-05",
        title = "流派大扩充 · 经典阵容",
        items = {
            "新增4英雄6地形6装4坐骑",
            "波后进商店买装/卡/坐骑与删卡",
            "三选一移除删卡并新增金币重随",
            "设置页新增经典成型阵容百科",
        },
    },
    {
        date = "2026-12-04",
        title = "战损延续 · 单骰玩法",
        items = {
            "战死英雄不复活，合星可回满血",
            "三选一新增全队治疗奖励项",
            "单骰卡池上线，点数即召唤数",
            "取消增援钮并优化晋升弹窗排版",
        },
    },
    {
        date = "2026-12-03",
        title = "流派大更新",
        items = {
            "新增献祭吸收与印记",
            "新增三大阵营羁绊",
            "新增 3★ 晋升二选一",
            "地形生效战场变色，音乐循环",
        },
    },
    {
        date = "2026-12-03",
        title = "原创配乐 · 英雄名号",
        items = {
            "新增 3 首配乐与 13 个音效",
            "修复部分设备无声问题",
            "9 位英雄获得专属名号",
            "新增 1~3★ 数值技能图鉴",
        },
    },
    {
        date = "2026-12-02",
        title = "美术全面重绘",
        items = {
            "主界面与设置页全新重绘",
            "结算界面改为木雕祭台",
            "全体英雄与敌人重绘立绘",
        },
    },
    {
        date = "2026-12-02",
        title = "战斗体验升级",
        items = {
            "新增 60 组技能特效",
            "交锋固定在战场中部",
            "召唤落地新增法阵特效",
        },
    },
    {
        date = "2026-12-02",
        title = "装备与盲盒",
        items = {
            "新增 6 件英雄装备",
            "新增惊喜盲盒",
            "高星英雄实力大幅提升",
        },
    },
    {
        date = "2026-12-02",
        title = "新兵种与地形牌",
        items = {
            "新增 6 个兵种",
            "新增 4 张地形 / 机关牌",
            "每波只抓一把",
        },
    },
    {
        date = "2026-12-01",
        title = "正式版上线",
        items = {
            "卡池 + 老虎机抽兵玩法",
            "传奇硬币与棋子外观",
            "双端存档与兑换码",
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
