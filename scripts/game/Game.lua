-- Game.lua
-- 游戏状态机：play（战斗+投掷）→ reward（波次间三选一）→ play … → over（城破）
-- UI 只读这里的数据；数据变化时 MarkDirty()，UI 在下一帧只刷新变化的字段。

local Config = require("game/Config")
local Combo = require("game/Combo")
local Tray = require("game/Tray")
local Battle = require("game/Battle")

local Game = {}

local function copyFaces(src)
    local t = {}
    for i, f in ipairs(src) do t[i] = f end
    return t
end

function Game.Init()
    Game.tray = Tray.New()
    Game.battle = Battle.New(Game)
    Game.listeners = {}
    Game.best = 0
    Game.clock = 0
    Game.Reset()
end

function Game.Reset()
    Game.state = "play"
    Game.paused = false
    Game.gold = 0
    Game.wave = 1
    Game.dice = {}
    for i, key in ipairs(Config.START_DICE) do Game.dice[i] = copyFaces(Config[key]) end
    Game.chargeMax = Config.CHARGE_MAX
    Game.chargeTime = Config.CHARGE_TIME
    Game.charges = Game.chargeMax
    Game.chargeT = 0
    Game.luck = 0
    Game.raises = 0
    Game.goldMul = 1
    Game.tutorial = 1
    Game.pendingResults = nil
    Game.lastCombo = nil
    Game.rewardOptions = {}
    Game.battle:Reset()
    Game.battle:StartWave(1)
    Game.tray.count = 0
    Game.tray.rolling = false
    Game.tray.banner = nil
    Game.dirty = true
    print("[Game] Reset")
end

function Game.MarkDirty() Game.dirty = true end

function Game.Emit(evt)
    local fn = Game.listeners[evt]
    if fn then fn() end
end

function Game.AddGold(n, x, y)
    Game.gold = Game.gold + n
    if x then Game.battle:Particle("coin", x, y, 0, -60, 0.6, 5, Config.PAL.luck) end
    Game.dirty = true
end

-- 平局时万能星偏向哪个兵种：场上星级最高的兵种（让「养成主力」更顺手）
local function preferredType()
    local best, bestStar = nil, 0
    for _, u in ipairs(Game.battle.units) do
        if u.star > bestStar then best, bestStar = u.type, u.star end
    end
    return best
end

function Game.CanThrow()
    return Game.state == "play" and not Game.paused and Game.charges >= 1 and not Game.tray.rolling
end

function Game.Throw()
    if not Game.CanThrow() then return false end
    Game.charges = Game.charges - 1
    local results = {}
    for i, faces in ipairs(Game.dice) do results[i] = faces[math.random(#faces)] end

    local lucky = false
    if Game.tutorial <= #Config.TUTORIAL_RIGS then
        results = Combo.RigTriple(results, Config.TUTORIAL_RIGS[Game.tutorial])
        Game.tutorial = Game.tutorial + 1
    elseif Game.luck >= Config.LUCK_MAX then
        local t = preferredType() or Config.UNIT_FACES[math.random(#Config.UNIT_FACES)]
        results = Combo.RigTriple(results, t)
        Game.luck = 0
        lucky = true
    end
    Game.pendingResults = results
    Game.pendingLucky = lucky
    Game.tray:Throw(results, Game.dice)
    Game.dirty = true
    return true
end

function Game.RaiseCost()
    return Config.RAISE_COST + Game.raises * Config.RAISE_STEP
end

function Game.CanRaise()
    return Game.state == "play" and not Game.paused and Game.gold >= Game.RaiseCost() and Game.charges < Game.chargeMax
end

function Game.Raise()
    if not Game.CanRaise() then return false end
    Game.gold = Game.gold - Game.RaiseCost()
    Game.raises = Game.raises + 1
    Game.charges = Game.charges + 1
    Game.dirty = true
    print("[Game] Raise: +1 throw")
    return true
end

-- 骰子落定 → 结算组合 → 施加效果
local function resolve()
    local results = Game.pendingResults
    if not results then return end
    Game.pendingResults = nil
    local res = Combo.Evaluate(results, { preferred = preferredType(), goldMul = Game.goldMul })
    Game.lastCombo = res
    print(string.format("[Game] Combo %s (score %d) faces=%s", res.rank, res.score, table.concat(results, ",")))

    -- 骰子发光：组内骰子发该组颜色；万能星发它加入的组的颜色
    for _, g in ipairs(res.groups) do
        local col = Config.FACES[g.face].color
        for _, idx in ipairs(g.dice) do Game.tray:SetGlow(idx, col) end
    end
    if res.rainbow then
        for idx, f in pairs(res.starTarget) do Game.tray:SetGlow(idx, Config.FACES[f].color) end
    end

    local b = Game.battle
    for _, e in ipairs(res.effects) do
        if e.kind == "summon" then b:Summon(e.unit, e.star)
        elseif e.kind == "buff" then b:Buff(e.unit)
        elseif e.kind == "ult" then b:Ult(e.unit)
        elseif e.kind == "rainbow" then b:Rainbow()
        elseif e.kind == "gold" then Game.AddGold(e.amount, Battle.W / 2, Battle.WALL_Y - 30)
        end
    end

    if Game.pendingLucky then
        Game.luck = 0
    elseif res.hasTriple then
        Game.luck = 0
    else
        Game.luck = math.min(Config.LUCK_MAX, Game.luck + 1)
    end
    local info = Config.COMBOS[res.rank]
    local text = info and info.name or "散牌"
    if Game.pendingLucky then text = "转运·" .. text end
    local color
    if Config.COMBO_RANK[res.rank] >= Config.COMBO_RANK.fullhouse or Game.pendingLucky then
        color = Config.PAL.luck
    elseif res.groups[1] then
        color = Config.FACES[res.groups[1].face].color
    elseif res.rank == "gold" then
        color = Config.FACES.gold.color
    else
        color = Config.PAL.textDim
    end
    Game.tray:ShowBanner(res.rank, text, color)
    Game.dirty = true
end

local function rollRewards()
    -- 不放回抽 3 个（数量少，直接洗牌前 3）
    local pool = {}
    for i, r in ipairs(Config.REWARDS) do
        if not (r.id == "addDie" and #Game.dice >= Config.MAX_DICE) then pool[#pool + 1] = r end
    end
    for i = #pool, 2, -1 do
        local j = math.random(i)
        pool[i], pool[j] = pool[j], pool[i]
    end
    Game.rewardOptions = { pool[1], pool[2], pool[3] }
end

local function replaceFace(die, from, to)
    for k, f in ipairs(die) do
        if f == from then die[k] = to return true end
    end
    return false
end

function Game.PickReward(i)
    local r = Game.rewardOptions[i]
    if Game.state ~= "reward" or not r then return end
    print("[Game] Pick reward " .. r.id)
    if r.id == "addDie" then
        Game.dice[#Game.dice + 1] = copyFaces(Config.PLAIN_DIE)
    elseif r.id == "charge" then
        Game.chargeTime = Game.chargeTime * 0.8
        Game.chargeMax = Game.chargeMax + 1
    elseif r.id == "wall" then
        Game.battle.wallMax = Game.battle.wallMax + 6
        Game.battle.wallHp = Game.battle.wallMax
    elseif r.id == "greed" then
        Game.goldMul = Game.goldMul * 2
    elseif r.face then
        local times = r.face == "star" and 1 or 2
        -- 随机挑骰子：先换金币面，没有金币面就跳过这颗
        local order = {}
        for k = 1, #Game.dice do order[k] = k end
        for k = #order, 2, -1 do local j = math.random(k); order[k], order[j] = order[j], order[k] end
        local done = 0
        for _, k in ipairs(order) do
            if done >= times then break end
            if replaceFace(Game.dice[k], "gold", r.face) then done = done + 1 end
        end
        if done == 0 then Game.AddGold(10) end   -- 金币面换光了：折算 10 金
    end
    Game.NextWave()
end

function Game.NextWave()
    Game.wave = Game.wave + 1
    Game.battle:ReviveAll()
    Game.battle:StartWave(Game.wave)
    Game.charges = Game.chargeMax
    Game.chargeT = 0
    Game.raises = 0
    Game.state = "play"
    Game.dirty = true
    Game.Emit("state")
end

function Game.Update(dt)
    dt = math.min(dt, 0.05)              -- 切后台回来防穿越/连发
    Game.clock = Game.clock + dt         -- 纯表现用时钟（暂停时 UI 动效仍然在动）
    if Game.paused then return end        -- 打开组合表时整局暂停
    Game.tray:Update(dt)
    if Game.tray.justSettled then resolve() end
    if Game.state ~= "play" then return end

    if Game.charges < Game.chargeMax then
        Game.chargeT = Game.chargeT + dt
        if Game.chargeT >= Game.chargeTime then
            Game.chargeT = 0
            Game.charges = Game.charges + 1
            Game.dirty = true
        end
    else
        Game.chargeT = 0
    end

    Game.battle:Update(dt)

    if Game.battle.wallHp <= 0 then
        Game.state = "over"
        Game.best = math.max(Game.best, Game.wave)
        Game.dirty = true
        print("[Game] Game over at wave " .. Game.wave)
        Game.Emit("state")
    elseif Game.battle:IsWaveClear() and not Game.tray.rolling then
        if Game.wave >= Config.RUN_WAVES then
            Game.state = "win"
            Game.best = math.max(Game.best, Game.wave)
            print("[Game] Run cleared!")
        else
            Game.state = "reward"
            rollRewards()
            print("[Game] Wave clear " .. Game.wave)
        end
        Game.dirty = true
        Game.Emit("state")
    end
end

return Game
