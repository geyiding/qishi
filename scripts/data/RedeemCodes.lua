-- scripts/data/RedeemCodes.lua
-- 兑换码配置（纯数据表，不区分大小写，防止重复领取）。

local M = {}

M.CODES = {
    DICE2026 = {
        title = "骑士启程礼",
        medals = 25,
        desc = "幸运徽章 +25",
    },
    KNIGHT666 = {
        title = "皇家补给礼",
        medals = 35,
        desc = "幸运徽章 +35",
    },
    LUCKY666 = {
        title = "四叶草赠礼",
        medals = 40,
        unlockCoin = "holy",
        desc = "幸运徽章 +40 · 解锁「圣盾币」",
    },
    CLOVER2026 = {
        title = "金色庆典礼",
        medals = 50,
        desc = "幸运徽章 +50",
    },
}

function M.Normalize(code)
    if type(code) ~= "string" then return "" end
    local trimmed = code:gsub("^%s+", ""):gsub("%s+$", "")
    return string.upper(trimmed)
end

function M.Redeem(meta, rawCode)
    if not meta then return false, "存档尚未就绪" end
    local code = M.Normalize(rawCode)
    if code == "" then return false, "请输入兑换码" end
    local reward = M.CODES[code]
    if not reward then return false, "兑换码无效或已过期" end
    meta.redeemedCodes = meta.redeemedCodes or {}
    if meta.redeemedCodes[code] then return false, "该兑换码已领取过" end

    meta.redeemedCodes[code] = os.time()
    if reward.medals and reward.medals > 0 then
        meta.medals = (meta.medals or 0) + reward.medals
    end
    if reward.unlockCoin then
        meta.unlockedCoins = meta.unlockedCoins or {}
        meta.unlockedCoins[reward.unlockCoin] = true
    end
    return true, "兑换成功：" .. (reward.desc or reward.title)
end

return M
