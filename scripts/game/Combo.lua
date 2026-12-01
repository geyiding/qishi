-- Combo.lua
-- 纯逻辑：输入一把骰面，输出组合 + 效果列表。不依赖引擎，可在纯 Lua 测试里跑。
--
-- 规则（与 docs/GDD.md 第 3 节一致）：
--   * 兵种面按数量成组：2=对子(强化) 3=三条(召唤1★) 4=四条(召唤2★) 5+=五条(召唤3★+大招)
--   * 万能星：自动加入「最划算」的组；若能凑齐剑弓盾法四种则也会尝试凑「彩虹」，两种方案取分高者
--   * 金币面独立结算，不吃万能星
--   * 多组可以同时生效（7 颗骰子时可能同时出两组三条）

local Config = require("game/Config")

local Combo = {}

local UNIT_FACES = Config.UNIT_FACES

local function isUnitFace(f)
    return f == "sword" or f == "bow" or f == "shield" or f == "mage"
end

-- 分数只用于在「星去哪组」的两种方案里择优，不展示给玩家
local function effectScore(e)
    if e.kind == "summon" then return ({ 10, 30, 90 })[e.star] or 10 end
    if e.kind == "buff" then return 4 end
    if e.kind == "rainbow" then return 26 end
    if e.kind == "ult" then return 40 end
    return 0
end

-- 构建一种「星的分配方案」的结果
-- unitIdx[face] = { 骰子下标... }（已含分配进来的星）
local function build(unitIdx, goldIdx, rainbow, goldMul)
    local groups = {}
    for _, f in ipairs(UNIT_FACES) do
        local list = unitIdx[f]
        if #list >= 2 then
            groups[#groups + 1] = { face = f, n = #list, dice = list }
        end
    end
    -- 数量大的在前；同数量按兵种顺序（稳定）
    table.sort(groups, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        local ia, ib = 0, 0
        for i, f in ipairs(UNIT_FACES) do
            if f == a.face then ia = i end
            if f == b.face then ib = i end
        end
        return ia < ib
    end)

    local effects = {}
    local rank = "none"
    local function bump(r)
        if Config.COMBO_RANK[r] > Config.COMBO_RANK[rank] then rank = r end
    end

    local nTriples, nPairs = 0, 0
    for _, g in ipairs(groups) do
        if g.n >= 5 then
            effects[#effects + 1] = { kind = "summon", unit = g.face, star = 3 }
            effects[#effects + 1] = { kind = "ult", unit = g.face }
            bump("five")
            nTriples = nTriples + 1
        elseif g.n == 4 then
            effects[#effects + 1] = { kind = "summon", unit = g.face, star = 2 }
            bump("four")
            nTriples = nTriples + 1
        elseif g.n == 3 then
            effects[#effects + 1] = { kind = "summon", unit = g.face, star = 1 }
            bump("three")
            nTriples = nTriples + 1
        else
            effects[#effects + 1] = { kind = "buff", unit = g.face }
            nPairs = nPairs + 1
        end
    end
    if nTriples >= 1 and (nPairs >= 1 or nTriples >= 2) then
        bump("fullhouse")
        effects[#effects + 1] = { kind = "gold", amount = Config.FULLHOUSE_GOLD }
    elseif nTriples == 0 and nPairs >= 2 then
        bump("twopair")
    elseif nTriples == 0 and nPairs == 1 then
        bump("pair")
    end
    if rainbow then
        effects[#effects + 1] = { kind = "rainbow" }
        bump("rainbow")
    end

    local g = #goldIdx
    local goldAmount = 0
    if g > 0 then
        goldAmount = (g * Config.GOLD_PER_FACE + (Config.GOLD_BONUS[g] or 0)) * (goldMul or 1)
        effects[#effects + 1] = { kind = "gold", amount = goldAmount }
        if g >= 3 then
            groups[#groups + 1] = { face = "gold", n = g, dice = goldIdx }
        end
        bump("gold")
    end

    local score = 0
    for _, e in ipairs(effects) do score = score + effectScore(e) end
    return {
        rank = rank,
        groups = groups,
        effects = effects,
        rainbow = rainbow,
        hasTriple = nTriples > 0,
        score = score,
        goldFaces = g,
    }
end

local function pickTarget(unitIdx, preferred)
    local best, bestN = nil, -1
    for _, f in ipairs(UNIT_FACES) do
        local n = #unitIdx[f]
        if n > bestN or (n == bestN and f == preferred) then
            best, bestN = f, n
        end
    end
    if bestN <= 0 and preferred and isUnitFace(preferred) then best = preferred end
    return best or "sword"
end

local function copyIdx(src)
    local t = {}
    for _, f in ipairs(UNIT_FACES) do
        local l = {}
        for i, v in ipairs(src[f]) do l[i] = v end
        t[f] = l
    end
    return t
end

--- 结算一把骰子
-- @param faces string[]  每颗骰子的结果面
-- @param opts table|nil  { preferred = 平局偏好兵种, goldMul = 金币倍率 }
-- @return table  { rank, groups, effects, rainbow, hasTriple, score, starTarget = {[骰子下标]=face} }
function Combo.Evaluate(faces, opts)
    opts = opts or {}
    local base = { sword = {}, bow = {}, shield = {}, mage = {} }
    local stars, golds = {}, {}
    for i, f in ipairs(faces) do
        if isUnitFace(f) then
            local l = base[f]; l[#l + 1] = i
        elseif f == "star" then
            stars[#stars + 1] = i
        elseif f == "gold" then
            golds[#golds + 1] = i
        end
    end

    -- 方案 A：所有星并入最大组
    local a = copyIdx(base)
    local starTargetA = {}
    if #stars > 0 then
        local t = pickTarget(a, opts.preferred)
        for _, si in ipairs(stars) do
            a[t][#a[t] + 1] = si
            starTargetA[si] = t
        end
    end
    local best = build(a, golds, false, opts.goldMul)
    best.starTarget = starTargetA

    -- 方案 B：星先补彩虹缺口，剩余并入最大组
    local missing = {}
    for _, f in ipairs(UNIT_FACES) do
        if #base[f] == 0 then missing[#missing + 1] = f end
    end
    if #missing <= #stars then
        local b = copyIdx(base)
        local starTargetB = {}
        local si = 1
        for _, f in ipairs(missing) do
            local idx = stars[si]; si = si + 1
            b[f][#b[f] + 1] = idx
            starTargetB[idx] = f
        end
        if si <= #stars then
            local t = pickTarget(b, opts.preferred)
            for k = si, #stars do
                b[t][#b[t] + 1] = stars[k]
                starTargetB[stars[k]] = t
            end
        end
        local rb = build(b, golds, true, opts.goldMul)
        rb.starTarget = starTargetB
        if rb.score > best.score then best = rb end
    end

    return best
end

--- 「转运」保底：把结果改成至少三条（返回新数组，不改原表）
function Combo.RigTriple(faces, face)
    local out = {}
    for i, f in ipairs(faces) do out[i] = f end
    local have = 0
    for _, f in ipairs(out) do
        if f == face or f == "star" then have = have + 1 end
    end
    local i = 1
    while have < 3 and i <= #out do
        if out[i] ~= face and out[i] ~= "star" then
            out[i] = face
            have = have + 1
        end
        i = i + 1
    end
    return out
end

return Combo
