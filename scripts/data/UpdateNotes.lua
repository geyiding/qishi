-- scripts/data/UpdateNotes.lua
-- 更新公告数据源（按日期倒序排列，最新一期永远在 entries[1]）。
-- 内容指纹用于驱动「设置 / 更新公告」未读红点，点击后标记已读并持久化。

local M = {}

M.entries = {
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
