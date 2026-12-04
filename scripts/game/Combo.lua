-- Combo.lua
-- 纯逻辑：一把落定后的桌面 → 结算结果。不依赖引擎，可在纯 Lua 测试里跑。
--
-- 规则（v3，三件东西各管一件事）：
--   ① 牌 = 卡池：每张人头牌往卡池放 1 支签（点数 = 兵种，花色 = 这个兵的属性）。大王 = 万能签。
--      一张牌都没抓到 → 本把无法召唤。诅咒骷髅牌不进卡池，城墙 -1。
--   ② 骰子 = 抽几次：抽数 = 保底 1 次 + 骰子奖励。
--      骰子奖励 = 每组同点（对子 +2 / 豹子 +4 / 四条 +10 …）+ 最长一段连号（顺子 +3 / 四连顺 +5 …）；
--      有骰子但都没凑成 = 散骰 +1。厄运黑骰不参与组合，点数给敌人。
--   ③ 老虎机：按抽数从卡池里随机抽签，每抽一次召唤 1 个 1★ 兵。
--   ④ 硬币 = 最后修正：幸运币多抽 → 复制币 → 命运币 ×2/×0.5 → 皇冠币升星；其余硬币给金币/增益。
--
-- 输出 out 里保留了每一步的中间结果，结算弹窗按顺序把它们演出来。

local Config = require("game/Config")

local Combo = {}

local max, min, floor, ceil = math.max, math.min, math.floor, math.ceil
local RANK_ORDER = Config.UNIT_RANK_ORDER

function Combo.IsCurseItem(it)
    if not it then return false end
    if it.kind == "card" and it.rank == "X" then return true end
    if it.kind == "die" and it.type == "doom" then return true end
    return false
end

--- 骰子组合：返回 bonus 明细（按「大的在前」排序）与总奖励
--- @param values integer[] 参与组合的骰子点数
function Combo.DiceBonus(values)
    local lines, total = {}, 0
    if #values == 0 then return lines, 0 end
    local count = {}
    for _, v in ipairs(values) do count[v] = (count[v] or 0) + 1 end
    -- 同点成组（每组都算）
    for v = 6, 1, -1 do
        local n = count[v]
        if n and n >= 2 then
            local k = min(n, 6)
            local b = Config.DICE_BONUS.group[k]
            lines[#lines + 1] = { key = Config.GROUP_KEY[k], bonus = b, value = v, n = n, kind = "group" }
            total = total + b
        end
    end
    -- 最长连号（只算一段）
    local best, bestStart, run, start = 0, 0, 0, 0
    for v = 1, 6 do
        if count[v] then
            if run == 0 then start = v end
            run = run + 1
            if run > best then best, bestStart = run, start end
        else
            run = 0
        end
    end
    if best >= 3 then
        local k = min(best, 6)
        local b = Config.DICE_BONUS.run[k]
        lines[#lines + 1] = { key = Config.RUN_KEY[k], bonus = b, value = bestStart, n = best, kind = "run" }
        total = total + b
    end
    if #lines == 0 then
        lines[1] = { key = "loose", bonus = Config.DICE_BONUS.loose, kind = "loose", n = #values }
        total = Config.DICE_BONUS.loose
    end
    table.sort(lines, function(a, b) return a.bonus > b.bonus end)
    return lines, total
end

local function mostCommonUnit(list)
    local cnt, best, bestN = {}, nil, 0
    for _, r in ipairs(list) do
        if not r.removed then
            cnt[r.unit] = (cnt[r.unit] or 0) + 1
            if cnt[r.unit] > bestN then best, bestN = r.unit, cnt[r.unit] end
        end
    end
    return best
end

--- @param items table[]  桌面物体（Tray.items 的前 count 个），需含 kind/src/value/heads
--- @param count integer
--- @return table outcome
function Combo.Resolve(items, count)
    local out = {
        pool = {},          -- 卡池签：{ idx, rank, unit, suit, wild }
        fields = {},        -- 本把抓到的地形/机关部署：{ fieldType, rank, level, suit, idxList }
        fieldCards = {},    -- 桌面上每张地形/机关牌：{ idx, rank, fieldType, suit }
        curseIdx = {},      -- 诅咒牌桌面下标
        dice = {},          -- { idx, value, type, curse }
        lines = {},         -- 骰子奖励明细
        base = Config.DRAW_BASE,
        diceBonus = 0,
        draws = 0,          -- 老虎机转几次（硬币前）
        slots = {},         -- 老虎机每次停下的签：{ ticket = 卡池下标 }
        coins = {},         -- { idx, coinType, text, good, op, changed = { 结果下标... } }
        results = {},       -- 最终召唤清单：{ unit, suit, star, from = "slot"|"lucky"|"copy"|"gambler", removed, starUp }
        squads = {},        -- 兼容旧接口：每个结果一条 { unit, star, suit, count = 1 }
        gold = 0, luckDelta = 0, haste = 0, wallDelta = 0,
        shieldBuff = 0, thunderStrike = 0, doomPips = 0, curseCards = 0,
        extraThrow = 0, total = 0,
    }

    -- ① 卡池 + 地形/机关牌
    local rankCount = {}
    for _, r in ipairs(RANK_ORDER) do rankCount[r] = 0 end
    local fieldByType = {}
    for i = 1, count do
        local o = items[i]
        if o.kind == "card" then
            local rk = Config.RANKS[o.src.rank]
            if o.src.rank == "X" or o.src.curse then
                out.curseCards = out.curseCards + 1
                out.wallDelta = out.wallDelta - 1
                out.curseIdx[#out.curseIdx + 1] = i
            elseif rk and rk.field then
                local ft = rk.field
                out.fieldCards[#out.fieldCards + 1] = { idx = i, rank = o.src.rank, fieldType = ft, suit = o.src.suit or "S" }
                local rec = fieldByType[ft]
                if not rec then
                    rec = { fieldType = ft, rank = o.src.rank, level = 1, suit = o.src.suit or "S", idxList = { i } }
                    fieldByType[ft] = rec
                    out.fields[#out.fields + 1] = rec
                else
                    rec.level = rec.level + 1
                    rec.idxList[#rec.idxList + 1] = i
                end
            else
                out.pool[#out.pool + 1] = { idx = i, rank = o.src.rank, suit = o.src.suit or "S", wild = o.src.rank == "W" }
                if rankCount[o.src.rank] ~= nil then rankCount[o.src.rank] = rankCount[o.src.rank] + 1 end
            end
        end
    end
    -- 大王 = 池里最多的点数（并列按 UNIT_RANK_ORDER；全是大王当 J）
    local wildRank, wildN = "J", 0
    for _, r in ipairs(RANK_ORDER) do
        if (rankCount[r] or 0) > wildN then wildRank, wildN = r, rankCount[r] end
    end
    for _, t in ipairs(out.pool) do
        if t.wild then t.rank = wildRank end
        local rk = Config.RANKS[t.rank]
        t.unit = (rk and rk.unit) or "sword"
    end

    -- ② 骰子（每次固定投 1 颗：几点就召唤几个 + 骰子自带额外效果）
    out.base = 0
    out.diePips, out.dieExtraDraws, out.maxPip, out.dieFxText = 0, 0, 0, nil
    out.lines = {}
    local values = {}
    for i = 1, count do
        local o = items[i]
        if o.kind == "die" and o.value then
            local dt = o.src and o.src.type or "normal"
            local def = Config.DICE_TYPES[dt]
            local curse = def and def.curse or false
            out.dice[#out.dice + 1] = { idx = i, value = o.value, type = dt, curse = curse }
            if curse then
                out.doomPips = out.doomPips + o.value
                local net = max(1, o.value - 1)
                out.diePips = out.diePips + net
                out.dieFxText = string.format("厄运-%d·敌+%d%%", o.value - net, o.value * 3)
                out.lines[#out.lines + 1] = {
                    key = dt, name = def and def.name or "厄运黑骰",
                    bonus = net, value = o.value, extraDraws = 0, curse = true,
                }
            else
                values[#values + 1] = o.value
                out.diePips = out.diePips + o.value
                out.maxPip = max(out.maxPip, o.value)
                local ex = (def and def.extraDraws) or 0
                local gd = (def and def.goldPips) and o.value or 0
                local hs = (def and def.hasteBonus) or 0
                if ex > 0 then out.dieExtraDraws = out.dieExtraDraws + ex end
                if gd > 0 then out.gold = out.gold + gd end
                if hs > 0 then out.haste = out.haste + hs end
                if ex > 0 then
                    out.dieFxText = "狂欢 +" .. ex .. "抽"
                elseif gd > 0 then
                    out.dieFxText = "黄金 +" .. gd .. "金"
                elseif hs > 0 then
                    out.dieFxText = string.format("迅捷 +%d%%速", floor(hs * 100 + 0.5))
                end
                out.lines[#out.lines + 1] = {
                    key = dt, name = (def and def.name) or "普通骰",
                    bonus = o.value + ex, value = o.value, extraDraws = ex,
                    gold = gd, haste = hs, curse = false,
                }
            end
        end
    end
    if #out.dice == 0 then
        out.draws = 1
        out.diceBonus = 1
    else
        out.draws = max(1, out.diePips + out.dieExtraDraws)
        out.diceBonus = out.draws
    end

    -- ③ 老虎机抽签（每张牌一支签，等概率，可重复抽到）
    local results = out.results
    local function drawOnce(from)
        local k = math.random(#out.pool)
        local t = out.pool[k]
        results[#results + 1] = { unit = t.unit, suit = t.suit, star = 1, from = from, ticket = k }
        return k
    end
    if #out.pool > 0 then
        for s = 1, out.draws do out.slots[s] = { ticket = drawOnce("slot") } end
    end

    -- ④ 硬币：先记录每枚硬币的文字，再按固定顺序修改召唤清单
    local ops = {}
    for i = 1, count do
        local o = items[i]
        if o.kind == "coin" then
            local t, heads = o.src.type, o.heads
            local c = { idx = i, coinType = t, heads = heads, text = "—", good = nil, op = nil, changed = {} }
            if t == "copper" then
                if heads then out.gold = out.gold + 3; c.text, c.good = "+3金", true end
            elseif t == "lucky" then
                if heads then c.text, c.good, c.op = "多抽" .. Config.LUCKY_COIN_DRAWS, true, "lucky"
                else out.luckDelta = out.luckDelta + 1; c.text, c.good = "槽+1", true end
            elseif t == "gambler" then
                if heads then c.text, c.good, c.op = "召唤×2", true, "double"
                else c.text, c.good, c.op = "召唤×0.5", false, "half" end
            elseif t == "copy" then
                if heads then c.text, c.good, c.op = "复制", true, "copy" end
            elseif t == "eagle" then
                out.gold = out.gold + 5; c.text, c.good = "+5金", true
            elseif t == "berserk" then
                if heads then out.haste = out.haste + 0.3; c.text, c.good = "攻速↑", true
                else out.wallDelta = out.wallDelta - 1; c.text, c.good = "城墙-1", false end
            elseif t == "holy" then
                if heads then out.wallDelta = out.wallDelta + 2; out.shieldBuff = out.shieldBuff + 1; c.text, c.good = "护盾+2", true
                else out.wallDelta = out.wallDelta + 1; c.text, c.good = "城墙+1", true end
            elseif t == "thunder" then
                if heads then out.thunderStrike = out.thunderStrike + 1; c.text, c.good = "天雷", true
                else out.haste = out.haste + 0.15; c.text, c.good = "攻速↑", true end
            elseif t == "crown" then
                if heads then c.text, c.good, c.op = "+1★", true, "crown"
                else out.gold = out.gold + 4; c.text, c.good = "+4金", true end
            end
            out.coins[#out.coins + 1] = c
            if c.op then ops[#ops + 1] = c end
        end
    end
    -- 固定顺序：多抽 → 复制 → 翻倍/减半 → 升星（与弹窗演出顺序一致）
    local ORDER = { lucky = 1, copy = 2, double = 3, half = 3, crown = 4 }
    table.sort(ops, function(a, b)
        if ORDER[a.op] ~= ORDER[b.op] then return ORDER[a.op] < ORDER[b.op] end
        return a.idx < b.idx
    end)
    out.coinOrder = {}
    for _, c in ipairs(out.coins) do if not c.op then out.coinOrder[#out.coinOrder + 1] = c end end
    for _, c in ipairs(ops) do
        out.coinOrder[#out.coinOrder + 1] = c
        if #out.pool > 0 then
            if c.op == "lucky" then
                for _ = 1, Config.LUCKY_COIN_DRAWS do drawOnce("lucky"); c.changed[#c.changed + 1] = #results end
            elseif c.op == "copy" then
                local u = mostCommonUnit(results)
                local n = #results
                for j = 1, n do
                    local r = results[j]
                    if not r.removed and r.unit == u then
                        results[#results + 1] = { unit = r.unit, suit = r.suit, star = r.star, from = "copy" }
                        c.changed[#c.changed + 1] = #results
                    end
                end
            elseif c.op == "double" then
                local n = #results
                for j = 1, n do
                    local r = results[j]
                    if not r.removed then
                        results[#results + 1] = { unit = r.unit, suit = r.suit, star = r.star, from = "gambler" }
                        c.changed[#c.changed + 1] = #results
                    end
                end
            elseif c.op == "half" then
                local alive = {}
                for j = 1, #results do if not results[j].removed then alive[#alive + 1] = j end end
                local remove = floor(#alive / 2)            -- 保留一半（向上取整），至少 1 个
                for k = #alive, #alive - remove + 1, -1 do
                    results[alive[k]].removed = true
                    c.changed[#c.changed + 1] = alive[k]
                end
            elseif c.op == "crown" then
                local u = mostCommonUnit(results)
                for j = 1, #results do
                    local r = results[j]
                    if not r.removed and r.unit == u and r.star < 3 then
                        r.star = r.star + 1
                        r.starUp = true
                        c.changed[#c.changed + 1] = j
                        break
                    end
                end
            end
        end
    end

    for _, r in ipairs(results) do
        if not r.removed then
            out.squads[#out.squads + 1] = { unit = r.unit, star = r.star, suit = r.suit, count = 1 }
            out.total = out.total + 1
        end
    end
    return out
end

local function pickOneUnused(lists, used)
    for _, list in ipairs(lists) do
        if #list > 0 then
            local idx = list[math.random(#list)]
            if not used[idx] then
                used[idx] = true
                return idx
            end
        end
    end
    return nil
end

--- 抓一把：固定从「骰子池」抽 1 颗骰子，其余槽位从「牌/硬币池」抽（保底至少 1 张正常牌，剩余全随机不放回）
function Combo.Grab(bag, n)
    if not bag or #bag == 0 or not n or n <= 0 then return {} end
    local dicePool, ccPool = {}, {}
    for i = 1, #bag do
        local it = bag[i]
        if it.kind == "die" then dicePool[#dicePool + 1] = i
        else ccPool[#ccPool + 1] = i end
    end

    local hand = {}
    if #dicePool > 0 then
        hand[#hand + 1] = bag[dicePool[math.random(#dicePool)]]
    end

    local ccNeed = min(#ccPool, max(0, n - #hand))
    local used = {}
    if ccNeed >= 1 then
        local heroCards, normCards, anyCards = {}, {}, {}
        for _, idx in ipairs(ccPool) do
            local it = bag[idx]
            if it.kind == "card" then
                anyCards[#anyCards + 1] = idx
                if not Combo.IsCurseItem(it) then
                    normCards[#normCards + 1] = idx
                    local rk = Config.RANKS and Config.RANKS[it.rank]
                    if not (rk and rk.field) then
                        heroCards[#heroCards + 1] = idx
                    end
                end
            end
        end
        local cIdx = pickOneUnused({ heroCards, normCards, anyCards }, used)
        if cIdx then hand[#hand + 1] = bag[cIdx] end
    end

    local rest = {}
    for _, idx in ipairs(ccPool) do
        if not used[idx] then rest[#rest + 1] = idx end
    end
    for i = #rest, 2, -1 do
        local j = math.random(i)
        rest[i], rest[j] = rest[j], rest[i]
    end
    for k = 1, #rest do
        if #hand >= min(n, #dicePool > 0 and (1 + #ccPool) or #ccPool) then break end
        hand[#hand + 1] = bag[rest[k]]
    end
    for i = #hand, 2, -1 do
        local j = math.random(i)
        hand[i], hand[j] = hand[j], hand[i]
    end
    return hand
end

return Combo
