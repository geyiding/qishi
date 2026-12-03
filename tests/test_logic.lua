-- tests/test_logic.lua — 全面纯逻辑测试（核心结算 / 物理 / 诅咒净化 / 精简 / 新硬币 / 外观 / 存档 / 兑换码 / 公告）
package.path = "scripts/?.lua;tests/?.lua;" .. package.path
require("stubs")
local realPrint = print
print = function() end
local Config = require("game/Config")
local Combo = require("game/Combo")
local Tray = require("game/Tray")
local Game = require("game/Game")
local Save = require("game/Save")
local UpdateNotes = require("data/UpdateNotes")
local RedeemCodes = require("data/RedeemCodes")

local pass, fail = 0, 0
local function check(name, cond, extra)
    if cond then pass = pass + 1 else fail = fail + 1; realPrint("FAIL: " .. name .. (extra ~= nil and (" -> " .. tostring(extra)) or "")) end
end

local function table_(spec)
    local items = {}
    for i, s in ipairs(spec) do
        items[i] = { kind = s.kind, src = s, value = s.value, heads = s.heads, pair = s.pair }
    end
    return items, #items
end

-- 1. v3 规则：牌 = 卡池，骰子 = 抽几次（保底 1 + 组合奖励），硬币 = 最后修正
local function countUnits(out, unit)
    local n = 0
    for _, sq in ipairs(out.squads) do if sq.unit == unit then n = n + 1 end end
    return n
end
do -- 骰子梯度
    local cases = {
        { {}, 0 }, { { 6 }, 1 }, { { 1, 3, 6 }, 1 }, { { 5, 5 }, 2 }, { { 3, 4, 5 }, 3 }, { { 4, 4, 4 }, 4 },
        { { 2, 2, 5, 5 }, 4 }, { { 3, 4, 5, 5 }, 5 }, { { 1, 2, 3, 4 }, 5 }, { { 6, 6, 6, 6 }, 10 },
        { { 1, 2, 3, 4, 5 }, 9 }, { { 2, 2, 2, 2, 2 }, 16 }, { { 1, 2, 3, 4, 5, 6 }, 14 }, { { 3, 3, 3, 3, 3, 3 }, 25 },
    }
    for _, c in ipairs(cases) do
        local _, total = Combo.DiceBonus(c[1])
        check("dice bonus {" .. table.concat(c[1], ",") .. "}", total == c[2], total)
    end
end
do -- 没骰子 = 保底 1 次；每抽一次召唤 1 个 1★
    local items, n = table_({ { kind = "card", rank = "J", suit = "S" } })
    local out = Combo.Resolve(items, n)
    check("no dice -> 1 draw", out.draws == 1 and out.total == 1 and out.squads[1].unit == "sword" and out.squads[1].star == 1)
end
do -- 一颗骰子散骰 = 2 次；对子 = 3 次
    local items, n = table_({ { kind = "card", rank = "K", suit = "H" }, { kind = "die", type = "normal", value = 3 } })
    check("one die loose -> 2 draws", Combo.Resolve(items, n).draws == 2)
    items, n = table_({ { kind = "card", rank = "K", suit = "H" }, { kind = "die", type = "normal", value = 5 }, { kind = "die", type = "normal", value = 5 } })
    local out = Combo.Resolve(items, n)
    check("pair -> 3 draws, all knights", out.draws == 3 and countUnits(out, "shield") == 3)
end
do -- 没牌 = 本把无法召唤（骰子再好也没用）
    local items, n = table_({ { kind = "die", type = "normal", value = 6 }, { kind = "die", type = "normal", value = 6 }, { kind = "die", type = "normal", value = 6 } })
    local out = Combo.Resolve(items, n)
    check("no cards -> nothing summoned", out.draws == 5 and out.total == 0 and #out.slots == 0)
end
do -- 卡池抽签：两张 J 一张 Q，J 的概率约 2/3；花色跟着签走
    math.randomseed(11)
    local items, n = table_({
        { kind = "card", rank = "J", suit = "S" }, { kind = "card", rank = "J", suit = "H" }, { kind = "card", rank = "Q", suit = "C" },
        { kind = "die", type = "normal", value = 1 }, { kind = "die", type = "normal", value = 2 }, { kind = "die", type = "normal", value = 3 },
    })
    local j, q, suitOk = 0, 0, true
    for _ = 1, 600 do
        local out = Combo.Resolve(items, n)
        for _, sq in ipairs(out.squads) do
            if sq.unit == "sword" then j = j + 1; if sq.suit ~= "S" and sq.suit ~= "H" then suitOk = false end
            elseif sq.unit == "mage" then q = q + 1; if sq.suit ~= "C" then suitOk = false end end
        end
    end
    local ratio = j / (j + q)
    check("pool weights ~2/3 sword", ratio > 0.62 and ratio < 0.71, ratio)
    check("suit follows the drawn card", suitOk)
end
do -- 大王 = 池里最多的点数
    local items, n = table_({ { kind = "card", rank = "Q", suit = "C" }, { kind = "card", rank = "Q", suit = "S" }, { kind = "card", rank = "W", suit = "D" } })
    local out = Combo.Resolve(items, n)
    check("joker becomes Q", out.pool[3].rank == "Q" and out.pool[3].unit == "mage")
end
do -- 硬币：幸运币多抽 2 → 复制 → 命运币翻倍 → 皇冠升星（固定顺序）
    local items, n = table_({
        { kind = "coin", type = "gambler", heads = true },
        { kind = "card", rank = "A", suit = "S" },
        { kind = "coin", type = "lucky", heads = true },
        { kind = "coin", type = "crown", heads = true },
        { kind = "coin", type = "copper", heads = true },
    })
    local out = Combo.Resolve(items, n)
    -- 抽 1 次 → 幸运 +2 = 3 → 命运 ×2 = 6；皇冠让其中 1 个 2★
    check("coin ops order: 1 + lucky 2 = 3, x2 = 6", out.total == 6, out.total)
    local stars = 0
    for _, sq in ipairs(out.squads) do if sq.star == 2 then stars = stars + 1 end end
    check("crown upgrades exactly one", stars == 1, stars)
    check("copper +3 gold", out.gold == 3, out.gold)
    items, n = table_({ { kind = "card", rank = "A", suit = "S" }, { kind = "die", type = "normal", value = 4 }, { kind = "die", type = "normal", value = 4 },
        { kind = "coin", type = "gambler", heads = false } })
    out = Combo.Resolve(items, n)
    check("gambler tails keeps ceil(half): 3 -> 2", out.total == 2, out.total)
    items, n = table_({ { kind = "card", rank = "J", suit = "S" }, { kind = "card", rank = "K", suit = "S" }, { kind = "die", type = "normal", value = 4 },
        { kind = "coin", type = "copy", heads = true } })
    out = Combo.Resolve(items, n)
    check("copy duplicates most common unit", out.total >= 3 and out.total <= 4, out.total)
end

-- 2. 新硬币与诅咒物（骷髅牌 / 厄运黑骰）
do
    local items, n = table_({
        { kind = "card", rank = "J", suit = "S" },
        { kind = "card", rank = "X", suit = "S", curse = true },
        { kind = "die", type = "normal", value = 6 },
        { kind = "die", type = "doom", value = 5, curse = true },
        { kind = "coin", type = "holy", heads = true },
        { kind = "coin", type = "thunder", heads = true },
        { kind = "coin", type = "crown", heads = true },
    })
    local out = Combo.Resolve(items, n)
    check("skull curse -1 wall, +2 holy = +1 net", out.curseCards == 1 and out.wallDelta == 1, out.wallDelta)
    check("skull is not in the pool", #out.pool == 1)
    check("doom die records doomPips and is excluded from combos", out.doomPips == 5 and out.draws == 2, out.draws)
    check("holy shield + thunder + crown star", out.shieldBuff == 1 and out.thunderStrike == 1 and out.squads[1].star == 2, out.squads[1].star)
end

-- 3. 抓一把：成分完全随机、不重复
do
    math.randomseed(3)
    local bag = {}
    for _, it in ipairs(Config.START_BAG) do bag[#bag + 1] = it end
    local ok, noCard, noDie = true, 0, 0
    for _ = 1, 3000 do
        local hand = Combo.Grab(bag, Config.HAND_SIZE)
        local c, d, seen = 0, 0, {}
        for _, it in ipairs(hand) do
            if it.kind == "card" then c = c + 1 end
            if it.kind == "die" then d = d + 1 end
            if seen[it] then ok = false end
            seen[it] = true
        end
        if #hand ~= math.min(Config.HAND_SIZE, #bag) then ok = false end
        if c == 0 then noCard = noCard + 1 end
        if d == 0 then noDie = noDie + 1 end
    end
    check("grab has no duplicates and right size", ok)
    check("grab is fully random (some hands have no dice)", noDie > 0, noDie)
end

-- 4. 净化、精简袋子、藏宝阁解锁与皮肤、2x 倍速
do
    Game.Init()
    Game.SkipTutorial()
    Game.bag[#Game.bag + 1] = { kind = "card", rank = "X", curse = true }
    local curseIdx = #Game.bag
    Game.gold = 20
    local okPurify = Game.PurifyItem(curseIdx)
    check("purify removes curse and spends gold", okPurify and Game.CountCurses() == 0 and Game.gold == 20 - Config.PURIFY_COST)

    Game.state = "reward"
    local beforeBag = #Game.bag
    local okDel = Game.RemoveBagItemInReward(beforeBag)
    check("reward bag delete reduces bag and advances wave", okDel and #Game.bag == beforeBag - 1 and Game.wave == 2 and Game.state == "prep")

    Game.meta.medals = 200
    local okCoin = Game.UnlockCoin("holy")
    local okSkin = Game.SelectSkin("gilded")
    check("unlock coin & equip skin", okCoin and Game.meta.unlockedCoins.holy and okSkin and Game.meta.activeSkin == "gilded")
end

-- 5. 双端存档：离线读写、云领先采用、换设备云失败防覆盖、看门狗超时
do
    Save.ResetForTest()
    local files = {}
    local cloudStore = {}
    local cloudFailMode = false
    Save.backend = {
        dir = "mem/",
        read = function(name) return files[name] end,
        write = function(name, content) files[name] = content; return true end,
        cloud = {
            userId = "u1001",
            BatchGet = function()
                local q = {}
                return {
                    Key = function(self, k) q[#q + 1] = k; return self end,
                    Fetch = function(self, cb)
                        if cloudFailMode == "error" then cb.error(-1, "net") return end
                        if cloudFailMode == "hang" then return end
                        cb.ok({ dk_save_body = cloudStore.dk_save_body }, { dk_has_save = cloudStore.dk_has_save or 0 })
                    end,
                }
            end,
            BatchSet = function()
                local kv = {}
                return {
                    SetInt = function(self, k, v) kv[k] = v; return self end,
                    Set = function(self, k, v) kv[k] = v; return self end,
                    Save = function(self, _, cb)
                        for k, v in pairs(kv) do cloudStore[k] = v end
                        if cb and cb.ok then cb.ok() end
                    end,
                }
            end,
        },
    }

    Save.prefs.music = false
    Save.SavePrefs()
    Save.prefs.music = true
    Save.LoadPrefs()
    check("prefs save/load persists music=false", Save.prefs.music == false)

    -- 无本地档 + 云读失败 → overwriteBlocked = true + onCloudFail
    cloudFailMode = "error"
    local failTriggered = false
    Save.Startup({
        onReady = function() end,
        onCloudFail = function() failTriggered = true end,
    })
    check("cross-device cloud fail blocks silent overwrite", failTriggered and Save.overwriteBlocked == true)

    -- 超时看门狗测试（dt 钳制 + 10s 看门狗）
    Save.ResetForTest()
    cloudFailMode = "hang"
    local timeoutTriggered = false
    Save.Startup({ onReady = function() end, onCloudFail = function() timeoutTriggered = true end })
    for _ = 1, 220 do Save.Update(0.05, false) end
    check("10s cloud watchdog triggers on hang", timeoutTriggered and Save.overwriteBlocked == true)

    -- 确认新档 + 双端提交 + 切新设备恢复
    Save.ConfirmNewProfile()
    cloudFailMode = false
    Game.Init()
    Game.meta.medals = 88
    local okL, okC
    Save.Commit(function() return { meta = Game.ExportMeta(), run = Game.ExportRun() } end, true, function(l, c) okL, okC = l, c end)
    check("dual save commit succeeds", okL and okC and cloudStore.dk_has_save == 1)

    files = {}
    Save.ResetForTest()
    local adopted
    Save.Startup({ onReady = function(env) adopted = env end, onCloudFail = function() end })
    check("cloud save adopted with original timestamp", adopted and adopted.body.meta.medals == 88 and files["dk_save.json"] ~= nil)
end

-- 6. 兑换码 & 更新公告未读红点
do
    Game.Init()
    local ok1, msg1 = RedeemCodes.Redeem(Game.meta, "lucky666")
    local ok2, msg2 = RedeemCodes.Redeem(Game.meta, "LUCKY666")
    check("redeem case-insensitive once", ok1 and not ok2 and Game.meta.unlockedCoins.holy, msg1 .. " | " .. msg2)
    check("update notes initially unread, then mark read", UpdateNotes.HasUnread(Game.meta) and UpdateNotes.MarkRead(Game.meta) and not UpdateNotes.HasUnread(Game.meta))
end

-- 7. 牌桌物理 & 无头自动跑局 + 大 dt 钳制
do
    math.randomseed(7)
    Game.Init()
    Game.SkipTutorial()
    local seen = { title = 0, prep = 0, battle = 0, reward = 0, over = 0, win = 0 }
    Game.listeners.state = function() seen[Game.state] = (seen[Game.state] or 0) + 1 end
    Game.ToggleSpeed()
    local maxWave = 1
    for frame = 1, 30 * 500 do
        if Game.CanThrow() then Game.Throw() end
        if Game.state == "reward" then Game.PickReward(math.random(3)) end
        if Game.state == "over" or Game.state == "win" then maxWave = math.max(maxWave, Game.wave); Game.Reset({ skipTutorial = true }) end
        Game.Update(frame % 200 == 0 and 5.0 or 1 / 30)
        maxWave = math.max(maxWave, Game.wave)
        assert(Game.throwsLeft >= 0 and Game.throwsLeft == Game.throwsLeft)
        assert(Game.battle.wallHp >= 0 and Game.battle.wallHp == Game.battle.wallHp)
    end
    check("headless 2x sim reaches wave 4+", maxWave >= 4, maxWave)
end

-- 8. 第一关前固定教学关卡（确定性三把抛掷 → 演练战斗 → 通关奖励 → 重温教学）
do
    math.randomseed(42)
    Game.Init()
    check("new player enters tutorial stage at wave 0 step 1", Game.isTutorial and Game.wave == 0 and Game.tutorialStep == 1)

    local function waitStep(target)
        for _ = 1, 60 * 20 do
            Game.Update(1 / 60)
            if Game.tutorialStep == target then return end
        end
    end
    -- 第 1 把固定：J + 1 颗骰 + 铜钱正面 -> 保底 1 + 散骰 1 = 抽 2 次 → 2 名 1★ 剑卫，+3 金
    assert(Game.Throw(), "tut throw 1 failed")
    waitStep(2)
    check("tut step 2 reached with fixed gold=3 and 2 swords",
        Game.tutorialStep == 2 and Game.gold == 3 and Game.battle:CountUnits("sword", 1) == 2,
        string.format("step=%d gold=%d", Game.tutorialStep, Game.gold))

    assert(Game.AdvanceTutorial() and Game.tutorialStep == 3, "tut advance to 3 failed")

    -- 第 2 把固定：J + J + 4 + 4 -> 对子 +2 → 抽 3 次 → 3 名剑卫，场上 5 个 1★ 合成出 1 个 2★
    assert(Game.Throw(), "tut throw 2 failed")
    waitStep(4)
    check("tut step 4: pair -> 3 draws, sword merged to 2-star",
        Game.tutorialStep == 4 and Game.outcome.draws == 3 and Game.outcome.lines[1].key == "pair" and Game.battle:CountUnits("sword", 2) == 1,
        string.format("step=%d draws=%s", Game.tutorialStep, tostring(Game.outcome and Game.outcome.draws)))

    assert(Game.AdvanceTutorial() and Game.tutorialStep == 5, "tut advance to 5 failed")

    -- 第 3 把固定：Q + 6 + 6 + 6 + 幸运币正面 -> 豹子 +4 → 抽 5 次，幸运币 +2 → 7 名女巫
    assert(Game.Throw(), "tut throw 3 failed")
    waitStep(6)
    check("tut step 6: leopard + lucky -> 7 witches", Game.tutorialStep == 6 and Game.outcome.lines[1].key == "leopard" and Game.outcome.total == 7,
        string.format("step=%d total=%s", Game.tutorialStep, tostring(Game.outcome and Game.outcome.total)))

    assert(Game.StartBattle() and Game.tutorialStep == 7, "tut start battle failed")
    for _ = 1, 30 * 40 do
        Game.Update(1 / 30)
        if Game.tutorialStep == 8 then break end
    end
    check("tut battle clears into graduation step 8", Game.tutorialStep == 8 and Game.state == "prep")

    assert(Game.FinishTutorial(), "finish tutorial failed")
    check("finish tutorial starts wave 1 and grants +10 medals once",
        not Game.isTutorial and Game.wave == 1 and Game.meta.tutorialDone and Game.meta.medals == 10)

    -- 重温教学再通关，不重复领徽章
    Game.StartTutorial()
    check("replay tutorial sets isTutorial wave 0", Game.isTutorial and Game.wave == 0 and Game.tutorialStep == 1)
    Game.FinishTutorial()
    check("replay finish does not duplicate medals", Game.meta.medals == 10 and Game.wave == 1)
end

-- 9. v4：开局 3 兵种、9 种卡池、4 种地形/机关牌与主动卡牌战斗全覆盖
do
    local starterUnits = {}
    for _, it in ipairs(Config.START_BAG) do
        if it.kind == "card" and Config.RANKS[it.rank] and Config.RANKS[it.rank].unit then
            starterUnits[Config.RANKS[it.rank].unit] = true
        end
    end
    local nStarter = 0
    for _ in pairs(starterUnits) do nStarter = nStarter + 1 end
    check("START_BAG contains exactly 3 starter unit archetypes",
        nStarter == 3 and starterUnits.sword and starterUnits.shield and starterUnits.bow)

    -- 地形/机关牌不进卡池、不稀释兵种抽取，同种叠加等级
    local items, n = table_({
        { kind = "card", rank = "TF", suit = "C" },
        { kind = "card", rank = "TF", suit = "D" },
        { kind = "card", rank = "TS", suit = "S" },
        { kind = "card", rank = "S",  suit = "S" },
        { kind = "die",  type = "normal", value = 5 },
    })
    local out = Combo.Resolve(items, n)
    check("terrain/trap cards do not enter unit pool and stack level",
        #out.pool == 1 and out.pool[1].unit == "assassin" and #out.fieldCards == 3
        and #out.fields == 2 and out.fields[1].level == 2,
        string.format("pool=%d fields=%d", #out.pool, #out.fields))

    -- 主动迎敌 / 坦克反伤 / 刺客闪袭 / 唤灵召唤 / 牧师盾疗 / 乐手鼓舞 / 4 地形机关 / 火魔远程交火
    Game.Init()
    Game.Reset({ skipTutorial = true })
    local b = Game.battle
    b.wave = 3
    b:DeployField("frost_field", 1)
    b:DeployField("war_forge", 1)
    b:DeployField("spike_trap", 1)
    b:DeployField("arrow_tower", 1)
    b:Summon("sword", 1, "S")
    b:Summon("shield", 1, "H")
    b:Summon("assassin", 1, "S")
    b:Summon("cannon", 1, "D")
    b:Summon("necro", 2, "C")
    b:Summon("priest", 2, "H")
    b:Summon("bard", 2, "D")
    b.units[1].hp = b.units[1].maxHp * 0.4
    local swY0 = b.units[1].y
    b.active = true
    b.queue = { "imp", "skeleton", "slime" }
    b.queueIdx = 4
    b:SpawnEnemy("imp")
    b:SpawnEnemy("skeleton")
    b:SpawnEnemy("slime")
    b.enemies[1].x = b.units[3].x; b.enemies[1].y = 140
    b.enemies[2].x = b.units[1].x; b.enemies[2].y = 190
    b.enemies[3].x = b.units[2].x; b.enemies[3].y = 205
    local movedForward, sawMinion, sawBuff, sawHealOrShield, sawEnemyShot = false, false, false, false, false
    for _ = 1, 30 * 6 do
        b:Update(1 / 30)
        if b.units[1].y < swY0 - 4 then movedForward = true end
        if #(b.minions or {}) > 0 then sawMinion = true end
        if b.units[1].buffT and b.units[1].buffT > 0 then sawBuff = true end
        if b.units[1].hp > b.units[1].maxHp * 0.45 or (b.units[1].shield or 0) > 0 then sawHealOrShield = true end
        for _, p in ipairs(b.projectiles) do if p.active and p.fromEnemy then sawEnemyShot = true end end
    end
    check("melee card marches forward actively", movedForward)
    check("necro summons skeleton minions", sawMinion)
    check("bard applies war-banner buff aura", sawBuff)
    check("priest heals/shields allies", sawHealOrShield)
    check("ranged enemy imp fires at allied cards", sawEnemyShot)
end

-- 10. v5：星级断层战力（2★>3×1★，3★>3×2★）、自走棋装备不进袋+合星退回、惊喜盲盒触发与4档开奖、读写档
do
    Game.Init()
    Game.Reset({ skipTutorial = true })
    local b = Game.battle
    b:Summon("sword", 1, "S")
    local u1 = b.units[1]
    local hp1, atk1 = b:GetUnitStats(u1)

    Game.Reset({ skipTutorial = true })
    b = Game.battle
    b:Summon("sword", 2, "S")
    local u2 = b.units[1]
    local hp2, atk2 = b:GetUnitStats(u2)

    Game.Reset({ skipTutorial = true })
    b = Game.battle
    b:Summon("sword", 3, "S")
    local u3 = b.units[1]
    local hp3, atk3 = b:GetUnitStats(u3)

    check("2-star HP/ATK strictly exceeds 3x 1-star", hp2 > hp1 * 3 and atk2 > atk1 * 3,
        string.format("1*=(%.1f,%.1f) 2*=(%.1f,%.1f)", hp1, atk1, hp2, atk2))
    check("3-star HP/ATK strictly exceeds 3x 2-star", hp3 > hp2 * 3 and atk3 > atk2 * 3,
        string.format("2*=(%.1f,%.1f) 3*=(%.1f,%.1f)", hp2, atk2, hp3, atk3))

    -- 装备直接佩戴 + 2格上限 + 合星继承并把溢出退回装备行囊 + 存档还原
    Game.Reset({ skipTutorial = true })
    b = Game.battle
    b:Summon("bow", 1, "S")
    b:Summon("bow", 1, "S")
    Game.equipInventory = { "blood_blade", "titan_armor", "swift_feather" }
    local bagLenBefore = #Game.bag
    check("attach equip 1 & 2 on unit 1 succeed",
        Game.EquipFromInventory(1, 1) and Game.EquipFromInventory(1, 1))
    check("equip inventory never dilutes Game.bag", #Game.bag == bagLenBefore)
    check("attach 3rd equip on unit 1 rejected at slot cap 2",
        not Game.EquipFromInventory(1, 1))
    -- 把第 3 件贴给第 2 个 1★ 神射，再召唤第 3 个神射合星 → 留 2 件在 2★ 卡上，多余 1 件退回 equipInventory
    check("attach 3rd equip to unit 2 succeeds", Game.EquipFromInventory(1, 2))
    check("equipInventory empty before merge", #Game.equipInventory == 0)
    local res = b:Summon("bow", 1, "S")
    check("3rd bow merges into 2-star and refunds excess equip",
        res == "merge" and #b.units == 1 and b.units[1].star == 2
        and #(b.units[1].equips or {}) == 2 and #Game.equipInventory == 1)

    -- 验证泰坦重甲/嗜血战刃战斗数值生效（对照裸身 2★ 神射）
    local bowRawHp, bowRawAtk = Config.UNITS.bow.hp * Config.STAR_MUL[2], Config.UNITS.bow.atk * Config.STAR_MUL[2]
    local hpArmored, atkArmored = b:GetUnitStats(b.units[1])
    check("equipped titan_armor + blood_blade boost stats",
        hpArmored > bowRawHp * 1.45 and atkArmored > bowRawAtk * 1.25)

    -- 惊喜盲盒：高阶骰型触发 + 通关波次掉落 + 金币购买递增 + 4档开奖均有效
    Game.Reset({ skipTutorial = true })
    Game.gold = 60
    check("initial box cost matches Config", Game.BoxBuyCost() == Config.BOX_BUY_COST)
    check("BuyMysteryBox deducts gold and increments boxBuys/cost",
        Game.BuyMysteryBox() and Game.mysteryBoxes == 1 and Game.BoxBuyCost() == Config.BOX_BUY_COST + Config.BOX_BUY_STEP)

    local bagBeforeBox = #Game.bag
    local ok1, p1 = Game.OpenMysteryBox(0.20) -- 55% 装备牌
    check("box equip prize goes to equipInventory not bag",
        ok1 and p1.kind == "equip" and #Game.equipInventory == 1 and #Game.bag == bagBeforeBox)

    Game.mysteryBoxes = 3
    local ok2, p2 = Game.OpenMysteryBox(0.65) -- 20% 稀有英雄牌
    check("box rare unit prize pushes valid Config.RANKS unit card",
        ok2 and p2.kind == "unit" and Config.RANKS[Game.bag[#Game.bag].rank].unit ~= nil)
    local ok3, p3 = Game.OpenMysteryBox(0.82) -- 15% 地形/机关牌
    check("box field prize pushes valid Config.RANKS field card",
        ok3 and p3.kind == "field" and Config.RANKS[Game.bag[#Game.bag].rank].field ~= nil)
    local wallBefore = Game.battle.wallMax
    local goldBefore = Game.gold
    local ok4, p4 = Game.OpenMysteryBox(0.95) -- 10% 传说大奖
    check("box jackpot grants equip + 15 gold + wallMax+4",
        ok4 and p4.kind == "jackpot" and Game.gold == goldBefore + 15 and Game.battle.wallMax == wallBefore + 4)

    -- 投出顺子/豹子高阶骰型（diceBonus >= 3）触发盲盒
    Game.Reset({ skipTutorial = true })
    local items, n = table_({
        { kind = "card", rank = "J", suit = "S" },
        { kind = "die", type = "normal", value = 2 },
        { kind = "die", type = "normal", value = 3 },
        { kind = "die", type = "normal", value = 4 },
    })
    Game.outcome = Combo.Resolve(items, n)
    Game.battle.units = {}
    b = Game.battle
    Game.state = "prep"; Game.throwsLeft = 0; Game.resolveT = 10
    Game.reveal = { coins = 0, summon = 1, close = 2, cards = 0, dice = 0, lines = 0, slot = 0, slotEnd = 1, spins = {}, coinAt = {} }
    Game.revealMark = { cards = 0, dice = 0, lines = 0, spins = 0, coins = 0 }
    Game.applied = {}
    Game.Update(0.016)
    check("high dice combo >=3 grants MysteryBox", (Game.mysteryBoxes or 0) >= 1)

    -- 存档 / 读档保留装备行囊、盲盒数、英雄已穿装备
    Game.EquipFromInventory(1, 1) -- safely handle if unit exists
    b:Summon("shield", 2, "H")
    Game.equipInventory = { "arcane_tome" }
    Game.EquipFromInventory(1, #b.units)
    Game.equipInventory = { "crit_dagger" }
    Game.mysteryBoxes = 2
    Game.boxBuys = 1
    local saved = Game.ExportRun()
    Game.Reset({ skipTutorial = true })
    check("ImportRun restores equipInventory, mysteryBoxes, boxBuys and unit equips",
        Game.ImportRun(saved) and Game.mysteryBoxes == 2 and Game.boxBuys == 1
        and Game.equipInventory[1] == "crit_dagger"
        and Game.battle.units[#Game.battle.units].equips[1] == "arcane_tome")
end

-- 11. 通用特效库：目录完整性、职业预设引用、播放/跟随/过期、音效事件、弹道精灵与命中特效
do
    local Catalog = require("data/VfxCatalog")
    local Vfx = require("game/Vfx")
    local Assets = require("game/Assets")
    local Audio = require("game/Audio")
    local nFx, nProj = 0, 0
    for _ in pairs(Catalog.EFFECTS) do nFx = nFx + 1 end
    for _ in pairs(Catalog.PROJECTILES) do nProj = nProj + 1 end
    check("vfx catalog has >= 60 effects and >= 18 projectiles", nFx >= 60 and nProj >= 18, nFx .. "/" .. nProj)
    local okRefs = true
    for name, p in pairs(Catalog.PRESETS) do
        for _, k in ipairs({ "hit", "hit3", "skill", "cast", "status", "shield" }) do
            if p[k] and not Catalog.EFFECTS[p[k]] then okRefs = false; print("bad ref", name, k, p[k]) end
        end
        if p.proj and not Catalog.PROJECTILES[p.proj] then okRefs = false end
        if p.shoot and not Audio.SFX["vfx_" .. p.shoot] then okRefs = false end
    end
    for id, d in pairs(Catalog.EFFECTS) do
        if not Audio.SFX["vfx_" .. d.sfx] or not Assets.Path("fx_" .. id) then okRefs = false end
    end
    check("every preset/effect references valid effects, sprites, sfx and asset paths", okRefs)
    local unitsOk = true
    for t, def in pairs(Config.UNITS) do
        if not Vfx.PresetFor(def) then unitsOk = false; print("unit without fxPreset", t) end
    end
    for k, def in pairs(Config.ENEMIES) do
        if not Vfx.PresetFor(def) then unitsOk = false; print("enemy without fxPreset", k) end
    end
    check("all units and enemies are bound to a vfx preset", unitsOk)

    Game.Init()
    Game.Reset({ skipTutorial = true })
    local b = Game.battle
    local sfxHeard = {}
    local prevListener = Game.listeners.vfx
    Game.listeners.vfx = function(key) sfxHeard[key] = (sfxHeard[key] or 0) + 1 end
    local v = b:Vfx("fire_explosion", 100, 100, { scale = 1.5, delay = 0.1 })
    check("Battle:Vfx spawns pooled instance with scaled size", v and v.active and math.abs(v.size - Catalog.EFFECTS.fire_explosion.size * 1.5) < 0.01)
    b:Update(0.05)
    check("delayed vfx stays silent before its delay", not sfxHeard.fire_explosion)
    b:Update(0.1)
    check("vfx emits its catalog sfx once delay elapses", sfxHeard.fire_explosion == 1)
    for _ = 1, 30 do b:Update(0.05) end
    check("non-loop vfx expires after its frame duration", not v.active)

    b:Summon("bow", 1, "S")
    b:Summon("cannon", 1, "D")
    b.active = true
    b.queue = { "slime" }; b.queueIdx = 2
    b:SpawnEnemy("slime")
    local e = b.enemies[1]
    e.x, e.y = b.units[1].x, 150
    e.hp, e.maxHp = 99999, 99999
    local sawArrow, sawCannon, sawHitFx = false, false, false
    for _ = 1, 30 * 4 do
        b:Update(1 / 30)
        for _, p in ipairs(b.projectiles) do
            if p.active and p.sprite == "arrow" and p.hitFx == "arrow_hit" then sawArrow = true end
            if p.active and p.sprite == "cannonball" and p.hitFx == "fire_explosion" then sawCannon = true end
        end
        for _, fx in ipairs(b.vfx) do
            if fx.active and (fx.id == "arrow_hit" or fx.id == "fire_explosion") then sawHitFx = true end
        end
    end
    check("archer projectile uses preset sprite + hit vfx", sawArrow)
    check("cannoneer projectile uses cannonball + explosion vfx", sawCannon)
    check("projectile impact spawns hit vfx", sawHitFx)
    check("shoot sfx emitted from preset (bow_shot)", (sfxHeard.bow_shot or 0) > 0)
    Game.listeners.vfx = prevListener
end

-- 12. 交战纵深：近战不冲出屏幕、远程敌人必须走进近战够得着的区域才开火、近战能反杀远程
do
    local Battle = require("game/Battle")
    Game.Init()
    Game.Reset({ skipTutorial = true })
    local b = Game.battle
    b.wave = 3
    b:Summon("sword", 1, "S")
    b:Summon("shield", 1, "H")
    b.active = true
    b.queue = { "imp" }; b.queueIdx = 2
    b:SpawnEnemy("imp")
    local imp = b.enemies[1]
    imp.x = b.units[1].x
    local minMeleeY, firedAbove, killedAt = 1e9, false, nil
    for i = 1, 30 * 30 do
        b:Update(1 / 30)
        for _, u in ipairs(b.units) do minMeleeY = math.min(minMeleeY, u.y) end
        for _, p in ipairs(b.projectiles) do
            if p.active and p.fromEnemy and p.src == imp and imp.y < Battle.ENGAGE_Y - 1 then firedAbove = true end
        end
        if imp.dead and not killedAt then killedAt = i / 30 end
    end
    check("melee cards never advance above MELEE_MIN_Y (fight stays on screen)", minMeleeY >= Battle.MELEE_MIN_Y - 0.5,
        string.format("minY=%.1f", minMeleeY))
    check("ranged imp never opens fire above ENGAGE_Y", not firedAbove)
    check("melee cards can reach and kill the ranged imp (no free kiting)", killedAt ~= nil,
        "killedAt=" .. tostring(killedAt))
end

-- 13. 召唤在结算弹窗淡出后才逐张落地
do
    Game.Init()
    Game.Reset({ skipTutorial = true })
    local orig = Combo.Grab
    Combo.Grab = function() return {
        { kind = "card", rank = "J", suit = "S" }, { kind = "card", rank = "A", suit = "H" },
        { kind = "die", type = "normal" }, { kind = "die", type = "normal" },
    } end
    Game.throwsLeft = 1
    Game.Throw()
    Combo.Grab = orig
    local summonedDuringReveal = false
    local everSummoned = false
    for _ = 1, 60 * 20 do
        Game.Update(1 / 60)
        local revealVisible = Game.resolveT >= 0 and Game.reveal and Game.resolveT < Game.reveal.close
        if revealVisible and #Game.battle.units > 0 then summonedDuringReveal = true end
        if #Game.battle.units > 0 then everSummoned = true end
        if Game.resolveT < 0 and everSummoned then break end
    end
    check("units are summoned only after the result overlay fades", everSummoned and not summonedDuringReveal)
end

-- 14. 全量重置游戏进度 Game.ResetAllProgress()
do
    Game.Init()
    Game.Reset({ skipTutorial = true })
    Game.meta.best = 7
    Game.meta.medals = 45
    Game.meta.tutorialDone = true
    Game.meta.unlockedCoins.gold_curse = true
    Game.gold = 99
    Game.wave = 5
    Game.mysteryBoxes = 2
    Game.ResetAllProgress()
    check("ResetAllProgress clears meta and run back to fresh title",
        Game.state == "title" and Game.meta.best == 0 and Game.meta.medals == 0
        and not Game.meta.tutorialDone and Game.wave == 1 and Game.gold == 0
        and Game.mysteryBoxes == 0 and not Game.HasActiveRun())
end

-- 15. 英雄专属命名、全星级数值与两段式结算跳过
do
    local seenNames = {}
    for _, rKey in ipairs(Config.UNIT_RANK_ORDER) do
        local rk = Config.RANKS[rKey]
        local uKey = rk and rk.unit
        local u = uKey and Config.UNITS[uKey]
        check("hero " .. rKey .. " has lore name, skillDesc, and 1-3 starDesc",
            u ~= nil and type(u.name) == "string" and u.name ~= ""
            and not seenNames[u.name] and type(u.lore) == "string" and u.lore ~= ""
            and type(u.skillDesc) == "string" and u.skillDesc ~= ""
            and type(u.starDesc) == "table" and u.starDesc[1] and u.starDesc[2] and u.starDesc[3])
        if u and u.name then seenNames[u.name] = true end
        local s1 = Config.HeroStarStats(uKey, 1)
        local s2 = Config.HeroStarStats(uKey, 2)
        local s3 = Config.HeroStarStats(uKey, 3)
        check("HeroStarStats " .. uKey .. " scales with STAR_MUL & STAR_SPD_MUL",
            s1 and s2 and s3
            and s2.hp == math.floor(u.hp * Config.STAR_MUL[2] + 0.5)
            and s3.atk == math.floor(u.atk * Config.STAR_MUL[3] + 0.5)
            and s3.aps > s2.aps and s2.aps > s1.aps)
    end

    Game.Init()
    Game.Reset({ skipTutorial = true })
    local orig = Combo.Grab
    Combo.Grab = function() return {
        { kind = "card", rank = "J", suit = "S" },
        { kind = "die", type = "normal" },
        { kind = "die", type = "normal" },
        { kind = "coin", type = "copper" },
    } end
    Game.throwsLeft = 1
    assert(Game.Throw())
    Combo.Grab = orig
    for _ = 1, 60 * 3 do
        Game.Update(1 / 60)
        if Game.resolveT >= 0 then break end
    end
    assert(Game.resolveT >= 0 and Game.reveal)
    local jumped1 = Game.SkipReveal()
    check("first SkipReveal pauses at summon overview instead of closing",
        jumped1 and math.abs(Game.resolveT - Game.reveal.summon) < 0.05 and #Game.battle.units == 0)
    local jumped2 = Game.SkipReveal()
    check("second SkipReveal advances into close fade-out",
        jumped2 and Game.resolveT >= Game.reveal.close - 0.4)
    for _ = 1, 60 do Game.Update(1 / 60) end
    check("summon units land after second tap fade-out", Game.resolveT < 0 and #Game.battle.units > 0)
end

-- 16. 流派系统：吸收献祭 / 印记 / 阵营羁绊 / 同花色翻倍 / 3★ 晋升 / 存档往返
do
    local Battle = require("game/Battle")
    Game.Init()
    Game.Reset({ skipTutorial = true })
    local b = Game.battle
    b:Summon("sword", 1, "S")
    b:Summon("bow", 1, "C")
    local host = b.units[1]
    local hp0, atk0 = b:GetUnitStats(host)
    local ok, _, needImprint = Game.AbsorbUnit(2, 1)
    local hp1, atk1 = b:GetUnitStats(host)
    check("absorb removes donor and grows host by ~40% of donor stats",
        ok and #b.units == 1 and host.absorbLv == 1 and hp1 > hp0 and atk1 > atk0
        and math.abs((hp1 - hp0) - Config.UNITS.bow.hp * 0.4) < 2)
    check("first absorb offers 3 imprints led by donor class",
        needImprint and Game.pendingImprint and #Game.pendingImprint.offers == 3
        and Game.pendingImprint.offers[1] == Config.CLASS_IMPRINTS.bow[1])
    Game.PickImprint(1)
    check("picked imprint attaches to host", host.imprints and host.imprints[1] == "rapid" and Game.pendingImprint == nil)
    local eb = Battle.UnitBonuses(host)
    check("imprint bonus flows into unit bonuses", eb.spdPct >= 0.2 - 1e-6)

    -- 献祭需要备战阶段
    Game.state = "battle"
    local okB = Game.AbsorbUnit(1, 1)
    check("absorb blocked outside prep", not okB)
    Game.state = "prep"

    -- 阵营羁绊：骑士团 2 名 → 受伤 -8%
    Game.Reset({ skipTutorial = true })
    b = Game.battle
    b:Summon("sword", 1, "S")
    b:Summon("shield", 1, "S")
    b:Summon("bard", 1, "S")
    check("royal faction counts 3 and reaches tier 1", b.factionCount.royal == 3 and b.factionTier.royal == 1)
    check("faction bonus applies team-wide", Battle.UnitBonuses(b.units[1]).dmgRed >= 0.08 - 1e-6)
    check("3 same-suit units activate suit synergy", b:SuitSynergyActive("S"))

    -- 3★ 晋升：直接召唤 3★ 进入待晋升队列，选择后获得加成
    Game.Reset({ skipTutorial = true })
    b = Game.battle
    b:Summon("mage", 3, "H")
    local m = b.units[1]
    check("3-star unit queues promotion", m.promoPending and Game.NextPendingPromotion() == m)
    local atkBefore = select(2, b:GetUnitStats(m))
    Game.PromoteUnit(m, 2)
    local atkAfter = select(2, b:GetUnitStats(m))
    check("promotion applies and leaves queue", m.promo == "mage_star" and atkAfter > atkBefore * 1.5 and Game.NextPendingPromotion() == nil)

    -- 合星继承吸收与印记
    Game.Reset({ skipTutorial = true })
    b = Game.battle
    b:Summon("sword", 1, "S")
    b:Summon("priest", 1, "H")
    Game.AbsorbUnit(2, 1)
    Game.PickImprint(1)
    b:Summon("sword", 1, "D")
    b:Summon("sword", 1, "C")
    local merged = b.units[1]
    check("merge keeps absorb level and imprints", #b.units == 1 and merged.star == 2 and merged.absorbLv == 1 and merged.imprints[1] == "mending")

    -- 存档往返
    local run = Game.ExportRun()
    Game.ImportRun(run)
    local r = Game.battle.units[1]
    check("save/load preserves absorb, imprints and promo fields",
        r and r.absorbLv == 1 and r.imprints[1] == "mending" and (r.absorbHp or 0) > 0)
end

-- 17. 分段召唤→落地→合星动画 & 满排溢出合成 & BattleView 指针响应
do
    Game.Reset({ skipTutorial = true })
    local b = Game.battle
    b:Summon("sword", 1, "S", false, { deferMerge = true })
    b:Summon("sword", 1, "H", false, { deferMerge = true })
    b:Summon("sword", 1, "C", false, { deferMerge = true })
    check("deferred summon lands all 3 copies before merging", #b.units == 3 and b:HasPendingMerge())
    -- 推进合星延迟 → 进入 mergeAnim 飞行阶段
    for _ = 1, 30 do
        b:Update(0.02)
        if b.mergeAnim then break end
    end
    check("staged merge enters mergeAnim with 2 donors", b.mergeAnim ~= nil and #b.mergeAnim.donors == 2 and #b.units == 1)
    -- 完成飞行合星 → 变成 1 名 2★
    for _ = 1, 40 do
        b:Update(0.02)
        if not b:HasPendingMerge() then break end
    end
    check("staged merge completes to 2-star", not b:HasPendingMerge() and #b.units == 1 and b.units[1].star == 2)

    -- 7 个同排后排延迟召唤（满 6 格溢出落地再逐级合成）
    Game.Reset({ skipTutorial = true })
    b = Game.battle
    for i = 1, 7 do
        local res = b:Summon("mage", 1, "H", false, { deferMerge = true })
        assert(res == "summon", "7th mage should overflow-land instead of gold")
    end
    check("7 deferred back-row summons all land on field", #b.units == 7 and b:HasPendingMerge())
    for _ = 1, 120 do
        b:Update(0.02)
        if not b:HasPendingMerge() then break end
    end
    check("7 deferred mages merge into two 2-star + one 1-star with valid slots",
        not b:HasPendingMerge() and #b.units == 3 and b:CountUnits("mage", 2) == 2 and b:CountUnits("mage", 1) == 1
        and (b.units[1].slot or 0) >= 1 and (b.units[2].slot or 0) >= 1 and (b.units[3].slot or 0) >= 1)

    -- FlushMerges 在合星动画途中强制完成合星且不丢单位
    Game.Reset({ skipTutorial = true })
    b = Game.battle
    b:Summon("bow", 1, "S", false, { deferMerge = true })
    b:Summon("bow", 1, "H", false, { deferMerge = true })
    b:Summon("bow", 1, "C", false, { deferMerge = true })
    for _ = 1, 30 do b:Update(0.02); if b.mergeAnim then break end end
    assert(b.mergeAnim ~= nil)
    b:FlushMerges()
    check("FlushMerges finishes mid-animation cleanly", not b:HasPendingMerge() and #b.units == 1 and b.units[1].star == 2)

    local Views = require("game/Views")
    local bv = Views.BattleView { onClick = function() end }
    local bvNoClick = Views.BattleView {}
    check("BattleView defaults pointerEvents=auto when onClick is set",
        bv.props.pointerEvents == "auto" and bvNoClick.props.pointerEvents == "none")
end

realPrint(string.format("test_logic: %d passed, %d failed", pass, fail))
if fail > 0 then os.exit(1) end
