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
local Audio = require("game/Audio")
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
do -- 单骰制：掷出几点就召唤几个 + 骰子自带额外效果
    local items, n = table_({ { kind = "card", rank = "K", suit = "H" }, { kind = "die", type = "normal", value = 3 } })
    local out = Combo.Resolve(items, n)
    check("normal die 3 -> 3 draws, 3 knights", out.draws == 3 and countUnits(out, "shield") == 3)
    items, n = table_({ { kind = "card", rank = "K", suit = "H" }, { kind = "die", type = "gold", value = 4 } })
    out = Combo.Resolve(items, n)
    check("gold die 4 -> 4 draws + 4 gold", out.draws == 4 and out.gold == 4)
    items, n = table_({ { kind = "card", rank = "K", suit = "H" }, { kind = "die", type = "double", value = 3 } })
    out = Combo.Resolve(items, n)
    check("double die 3 -> 3 + 2 = 5 draws", out.draws == 5 and countUnits(out, "shield") == 5)
    items, n = table_({ { kind = "card", rank = "K", suit = "H" }, { kind = "die", type = "haste", value = 4 } })
    out = Combo.Resolve(items, n)
    check("haste die 4 -> 4 draws + 0.25 haste", out.draws == 4 and math.abs(out.haste - 0.25) < 1e-6)
end
do -- 没牌 = 本把无法召唤（骰子再好也没用）
    local items, n = table_({ { kind = "die", type = "normal", value = 6 } })
    local out = Combo.Resolve(items, n)
    check("no cards -> nothing summoned", out.draws == 6 and out.total == 0 and #out.slots == 0)
end
do -- 卡池抽签：两张 J 一张 Q，J 的概率约 2/3；花色跟着签走
    math.randomseed(11)
    local items, n = table_({
        { kind = "card", rank = "J", suit = "S" }, { kind = "card", rank = "J", suit = "H" }, { kind = "card", rank = "Q", suit = "C" },
        { kind = "die", type = "normal", value = 6 },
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
    -- 无骰保底 1 次 → 幸运 +2 = 3 → 命运 ×2 = 6；皇冠让其中 1 个 2★
    check("coin ops order: 1 + lucky 2 = 3, x2 = 6", out.total == 6, out.total)
    local stars = 0
    for _, sq in ipairs(out.squads) do if sq.star == 2 then stars = stars + 1 end end
    check("crown upgrades exactly one", stars == 1, stars)
    check("copper +3 gold", out.gold == 3, out.gold)
    items, n = table_({ { kind = "card", rank = "A", suit = "S" }, { kind = "die", type = "normal", value = 3 },
        { kind = "coin", type = "gambler", heads = false } })
    out = Combo.Resolve(items, n)
    check("gambler tails keeps ceil(half): 3 -> 2", out.total == 2, out.total)
    items, n = table_({ { kind = "card", rank = "J", suit = "S" }, { kind = "card", rank = "K", suit = "S" }, { kind = "die", type = "normal", value = 2 },
        { kind = "coin", type = "copy", heads = true } })
    out = Combo.Resolve(items, n)
    check("copy duplicates most common unit", out.total >= 3 and out.total <= 4, out.total)
end

-- 2. 新硬币与诅咒物（骷髅牌 / 厄运黑骰）
do
    local items, n = table_({
        { kind = "card", rank = "J", suit = "S" },
        { kind = "card", rank = "X", suit = "S", curse = true },
        { kind = "die", type = "doom", value = 5, curse = true },
        { kind = "coin", type = "holy", heads = true },
        { kind = "coin", type = "thunder", heads = true },
        { kind = "coin", type = "crown", heads = true },
    })
    local out = Combo.Resolve(items, n)
    check("skull curse -1 wall, +2 holy = +1 net", out.curseCards == 1 and out.wallDelta == 1, out.wallDelta)
    check("skull is not in the pool", #out.pool == 1)
    check("doom die records doomPips and reduces draws by 1 (5 -> 4)", out.doomPips == 5 and out.draws == 4, out.draws)
    check("holy shield + thunder + crown star", out.shieldBuff == 1 and out.thunderStrike == 1 and out.squads[1].star == 2, out.squads[1].star)
end

-- 3. 抓一把：独立骰子池固定抽 1 颗骰子，其余槽位从牌币池抽（保底至少 1 张正常牌，剩余全随机）
do
    math.randomseed(3)
    local bag = {}
    for _, it in ipairs(Config.START_BAG) do bag[#bag + 1] = it end
    local ok, noCard, notOneDie, hasCoin = true, 0, 0, 0
    for _ = 1, 3000 do
        local hand = Combo.Grab(bag, Config.HAND_SIZE)
        local c, d, co, seen = 0, 0, 0, {}
        for _, it in ipairs(hand) do
            if it.kind == "card" then c = c + 1 end
            if it.kind == "die" then d = d + 1 end
            if it.kind == "coin" then co = co + 1 end
            if seen[it] then ok = false end
            seen[it] = true
        end
        if #hand ~= math.min(Config.HAND_SIZE, #bag) then ok = false end
        if c == 0 then noCard = noCard + 1 end
        if d ~= 1 then notOneDie = notOneDie + 1 end
        if co >= 1 then hasCoin = hasCoin + 1 end
    end
    check("grab has no duplicates and right size", ok)
    check("grab draws exactly 1 die and >=1 card while remaining slots stay random",
        noCard == 0 and notOneDie == 0 and hasCoin > 0)

    -- 后期卡组膨胀场景：25 张英雄牌 + 2 地形牌 + 1 骷髅 + 5 硬币 + 2 颗骰子（1正常+1黑骰）
    local bloated = {}
    for i = 1, 25 do bloated[#bloated + 1] = { kind = "card", rank = (i % 2 == 0) and "J" or "A", suit = "S" } end
    bloated[#bloated + 1] = { kind = "card", rank = "T1", suit = "H" }
    bloated[#bloated + 1] = { kind = "card", rank = "T2", suit = "D" }
    bloated[#bloated + 1] = { kind = "card", rank = "X", curse = true }
    bloated[#bloated + 1] = { kind = "die", type = "doom" }
    for _ = 1, 5 do bloated[#bloated + 1] = { kind = "coin", type = "copper" } end
    bloated[#bloated + 1] = { kind = "die", type = "normal" }
    local bloatedOk, bCoins, bMultiCards, sawNorm, sawDoom = true, 0, 0, 0, 0
    for _ = 1, 500 do
        local hand = Combo.Grab(bloated, Config.HAND_SIZE)
        local heroC, diceN, coins, seen = 0, 0, 0, {}
        for _, it in ipairs(hand) do
            if seen[it] then bloatedOk = false end
            seen[it] = true
            if it.kind == "card" and not Combo.IsCurseItem(it) and not (Config.RANKS[it.rank] and Config.RANKS[it.rank].field) then
                heroC = heroC + 1
            elseif it.kind == "die" then
                diceN = diceN + 1
                if it.type == "doom" then sawDoom = sawDoom + 1 else sawNorm = sawNorm + 1 end
            elseif it.kind == "coin" then
                coins = coins + 1
            end
        end
        if #hand ~= Config.HAND_SIZE or heroC < 1 or diceN ~= 1 then bloatedOk = false end
        if coins > 0 then bCoins = bCoins + 1 end
        if heroC >= 2 then bMultiCards = bMultiCards + 1 end
    end
    check("bloated bag always draws 1 die from dice pool + >=1 hero card",
        bloatedOk and sawNorm > 0 and sawDoom > 0 and bCoins > 0 and bMultiCards > 0)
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
    local okDelOld = Game.RemoveBagItemInReward(beforeBag)
    check("reward bag delete is retired", okDelOld == false and #Game.bag == beforeBag)

    Game.EnterShop()
    Game.gold = 30
    local okShopDel = Game.ShopRemoveBagItem(beforeBag)
    check("shop bag delete removes card, spends gold, stays in shop",
        okShopDel and #Game.bag == beforeBag - 1 and Game.gold == 30 - Config.SHOP_DELETE_COST and Game.state == "shop")
    Game.LeaveShop()
    check("LeaveShop advances wave to prep", Game.wave == 2 and Game.state == "prep")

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
                        cb.ok({ dk_save_body = cloudStore.dk_save_body, dk_prefs = cloudStore.dk_prefs }, { dk_has_save = cloudStore.dk_has_save or 0 })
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
    Save.prefs.sfx = false
    Save.prefs.vibrate = false
    Save.SavePrefs()
    Save.prefs.music = true
    Save.prefs.sfx = true
    Save.prefs.vibrate = true
    Save.LoadPrefs()
    check("prefs save/load persists music/sfx/vibrate=false", Save.prefs.music == false and Save.prefs.sfx == false and Save.prefs.vibrate == false)
    Audio.ApplySettings(Save.prefs)
    check("Audio.Play muted when sfx=false", Audio.Play("click") == false)
    check("cloud dk_prefs synced on SavePrefs", cloudStore.dk_prefs ~= nil)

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
    check("cloud prefs restored after fresh device wipe", Save.prefs.music == false and Save.prefs.sfx == false and Save.prefs.vibrate == false and files["dk_prefs.json"] ~= nil)
    Audio.ApplySettings({ music = true, sfx = true, vibrate = true })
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
        if Game.IsWaitingRevealConfirm() then Game.ConfirmReveal() end
        if Game.state == "reward" then Game.PickReward(math.random(3)) end
        if Game.state == "shop" then Game.LeaveShop() end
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
            if Game.IsWaitingRevealConfirm() then Game.ConfirmReveal() end
            Game.Update(1 / 60)
            if Game.tutorialStep == target then return end
        end
    end
    -- 第 1 把固定：J + 2 点骰 + 铜钱正面 -> 2 名 1★ 剑卫，+3 金
    assert(Game.Throw(), "tut throw 1 failed")
    waitStep(2)
    check("tut step 2 reached with fixed gold=3 and 2 swords",
        Game.tutorialStep == 2 and Game.gold == 3 and Game.battle:CountUnits("sword", 1) == 2,
        string.format("step=%d gold=%d", Game.tutorialStep, Game.gold))

    assert(Game.AdvanceTutorial() and Game.tutorialStep == 3, "tut advance to 3 failed")

    -- 第 2 把固定：J + J + 灌铅骰 4 点 -> 4 抽 → 4 名剑卫，场上共 6 个合成 2★
    assert(Game.Throw(), "tut throw 2 failed")
    waitStep(4)
    check("tut step 4: lead die 4 -> 4 draws, swords merge to 2-star",
        Game.tutorialStep == 4 and Game.outcome.draws == 4 and Game.outcome.lines[1].key == "lead" and Game.battle:CountUnits("sword", 2) == 2,
        string.format("step=%d draws=%s count2=%s", Game.tutorialStep, tostring(Game.outcome and Game.outcome.draws), tostring(Game.battle:CountUnits("sword", 2))))

    assert(Game.AdvanceTutorial() and Game.tutorialStep == 5, "tut advance to 5 failed")

    -- 第 3 把固定：Q + 5 点骰 + 幸运币正面 -> 5 + 2 = 7 名女巫
    assert(Game.Throw(), "tut throw 3 failed")
    waitStep(6)
    check("tut step 6: 5 pips + lucky -> 7 witches", Game.tutorialStep == 6 and Game.outcome.lines[1].key == "normal" and Game.outcome.total == 7,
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

    -- 投出 6 点触发惊喜盲盒
    Game.Reset({ skipTutorial = true })
    local items, n = table_({
        { kind = "card", rank = "J", suit = "S" },
        { kind = "die", type = "normal", value = 6 },
    })
    Game.outcome = Combo.Resolve(items, n)
    Game.battle.units = {}
    b = Game.battle
    Game.state = "prep"; Game.throwsLeft = 0; Game.resolveT = 10
    Game.reveal = { coins = 0, summon = 1, close = 2, cards = 0, dice = 0, lines = 0, slot = 0, slotEnd = 1, spins = {}, coinAt = {} }
    Game.revealMark = { cards = 0, dice = 0, lines = 0, spins = 0, coins = 0 }
    Game.applied = {}
    Game.revealConfirmed = false
    Game.ConfirmReveal()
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
    local ticks, stops = 0, 0
    Game.listeners.slot_tick = function() ticks = ticks + 1 end
    Game.listeners.slot_stop = function() stops = stops + 1 end
    Game.throwsLeft = 1
    Game.Throw()
    Combo.Grab = orig
    local summonedDuringReveal = false
    local everSummoned = false
    for _ = 1, 60 * 12 do
        Game.Update(1 / 60)
    end
    check("reveal waits at overview for manual summon without auto-summoning",
        Game.IsWaitingRevealConfirm() and #Game.battle.units == 0 and ticks >= 4 and stops >= 2)
    Game.ConfirmReveal()
    for _ = 1, 60 * 4 do
        Game.Update(1 / 60)
        local revealVisible = Game.resolveT >= 0 and Game.reveal and Game.resolveT < Game.reveal.close
        if revealVisible and #Game.battle.units > 0 then summonedDuringReveal = true end
        if #Game.battle.units > 0 then everSummoned = true end
        if Game.resolveT < 0 and everSummoned then break end
    end
    Game.listeners.slot_tick = nil
    Game.listeners.slot_stop = nil
    check("units are summoned only after manual confirm and fade-out", everSummoned and not summonedDuringReveal)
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
    check("second SkipReveal triggers ConfirmReveal into close fade-out",
        jumped2 and Game.revealConfirmed and Game.resolveT >= Game.reveal.close - 0.4)
    for _ = 1, 120 do Game.Update(1 / 60) end
    check("summon units land after second tap fade-out", Game.resolveT < 0 and #Game.battle.units > 0)
end

-- 16. 流派系统：纯 20% 献祭吸收 / 阵营羁绊 / 同花色翻倍 / 3★ 晋升 / 存档往返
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
    check("absorb transfers 20% of donor stats directly without imprint popup",
        ok and not needImprint and Game.pendingImprint == nil
        and #b.units == 1 and host.absorbLv == 1 and hp1 > hp0 and atk1 > atk0
        and math.abs((hp1 - hp0) - Config.UNITS.bow.hp * 0.20) < 2)
    local eb = Battle.UnitBonuses(host)
    check("pure 20% absorb adds zero dmgRed/thorns/splash/spd imprints",
        eb.dmgRed == 0 and eb.thorns == 0 and eb.splashPct == 0 and eb.spdPct == 0)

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

    -- 合星保留吸收数值与等级
    Game.Reset({ skipTutorial = true })
    b = Game.battle
    b:Summon("sword", 1, "S")
    b:Summon("priest", 1, "H")
    Game.AbsorbUnit(2, 1)
    b:Summon("sword", 1, "D")
    b:Summon("sword", 1, "C")
    local merged = b.units[1]
    check("merge keeps absorb level and pure stats", #b.units == 1 and merged.star == 2 and merged.absorbLv == 1 and (merged.absorbHp or 0) > 0)

    -- 存档往返
    local run = Game.ExportRun()
    Game.ImportRun(run)
    local r = Game.battle.units[1]
    check("save/load preserves absorb and promo fields",
        r and r.absorbLv == 1 and (r.absorbHp or 0) > 0)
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

-- 18. 统一 20% 星级属性吸收（无转职继承/无额外特效）与技能摘要
do
    local Battle = require("game/Battle")
    Game.Reset({ skipTutorial = true })
    local b = Game.battle
    b:Summon("bow", 1, "S")
    b:Summon("shield", 2, "H")
    local host = b.units[1]
    local hp0 = b:GetUnitStats(host)
    local ok, _, needImprint, info2 = Game.AbsorbUnit(2, 1)
    local hp1 = b:GetUnitStats(host)
    local expGainHp = Config.UNITS.shield.hp * Config.STAR_MUL[2] * 0.20
    check("2-star donor transfers 20% current stats and +2 absorbLv without imprint",
        ok and not needImprint and host.absorbLv == 2
        and math.abs((hp1 - hp0) - expGainHp) < 2
        and Game.pendingImprint == nil and info2 == nil)

    -- 3★ 献祭：同样纯吸收 20% 属性、absorbLv +3，不继承转职也不触发印记
    Game.Reset({ skipTutorial = true })
    b = Game.battle
    b:Summon("bow", 1, "S")
    b:Summon("sword", 3, "H")
    host = b.units[1]
    Game.PromoteUnit(b.units[2], 1) -- sword_berserk
    local hpB = b:GetUnitStats(host)
    local ok3, _, need3 = Game.AbsorbUnit(2, 1)
    local hpA = b:GetUnitStats(host)
    local expHp3 = Config.UNITS.sword.hp * Config.STAR_MUL[3] * 0.20
    check("3-star donor transfers 20% stats and +3 absorbLv without promo/imprint",
        ok3 and not need3 and host.absorbLv == 3 and host.promo == nil
        and math.abs((hpA - hpB) - expHp3) < 2
        and Game.pendingImprint == nil)
    local eb3 = Battle.UnitBonuses(host)
    check("3-star absorb keeps pure stats with zero imprint buffs",
        eb3.spdPct == 0 and eb3.splashPct == 0 and eb3.dmgRed == 0)
    local saved = Game.ExportRun()
    Game.ImportRun(saved)
    local rl = Game.battle.units[1]
    check("ImportRun restores pure absorbLv and absorbHp", rl and rl.absorbLv == 3 and (rl.absorbHp or 0) > 0)

    -- 全部 9 大英雄 1★~3★ 技能摘要完整
    local allSummaryOk = true
    for _, rKey in ipairs(Config.UNIT_RANK_ORDER) do
        local uk = Config.RANKS[rKey].unit
        for st = 1, 3 do
            local sum = Config.HeroSkillSummary(uk, st)
            if not sum or #sum.skill == 0 or #sum.passive == 0 then allSummaryOk = false end
        end
    end
    check("Config.HeroSkillSummary covers all 9 heroes x 3 stars", allSummaryOk)
end

-- 19. 2★ 专属被动 + 3★ 充能必杀技全覆盖
do
    local Battle = require("game/Battle")
    local defOk = true
    for _, rKey in ipairs(Config.UNIT_RANK_ORDER) do
        local uk = Config.RANKS[rKey].unit
        if not Config.HERO_PASSIVES[uk] or not Config.HERO_ULTIMATES[uk] then defOk = false end
    end
    check("all 9 heroes have 2-star passive and 3-star ultimate definitions", defOk)

    -- 1★ 不积攒必杀能量
    Game.Reset({ skipTutorial = true })
    local b = Game.battle
    b:Summon("bow", 1, "S")
    b:Summon("bard", 1, "H")
    b.active = true
    b.queue = { "slime" }; b.queueIdx = 2
    b:SpawnEnemy("slime")
    b.enemies[1].y = 200
    for _ = 1, 30 do b:Update(0.05) end
    check("1-star units stay at 0 mana", (b.units[1].mana or 0) == 0)

    -- 2★ 被动验证：女巫对减速目标 +60% / 神射叠标 / 炮手引爆灼烧 / 乐手回蓝 / 牧师获盾惩戒
    Game.Reset({ skipTutorial = true })
    b = Game.battle
    b:Summon("mage", 2, "H")
    local mage = b.units[1]
    b.active = true; b.queue = { "boss" }; b.queueIdx = 2
    b:SpawnEnemy("slime")
    local eNorm = b.enemies[1]; eNorm.hp, eNorm.maxHp = 1000, 1000; eNorm.y = 200
    b:DamageEnemy(eNorm, 100, mage, false)
    local dmgNormal = 1000 - eNorm.hp
    eNorm.hp = 1000; eNorm.slowT = 2
    b:DamageEnemy(eNorm, 100, mage, false)
    local dmgSlow = 1000 - eNorm.hp
    check("2-star mage passive deals +60% vs slowed target", dmgSlow > dmgNormal * 1.5)

    -- 神射猎杀标记叠层
    Game.Reset({ skipTutorial = true })
    b = Game.battle
    b:Summon("bow", 2, "S")
    local bow = b.units[1]
    b.active = true; b.queue = { "boss" }; b.queueIdx = 2
    b:SpawnEnemy("slime")
    local eB = b.enemies[1]; eB.hp, eB.maxHp = 2000, 2000; eB.y = 200
    b:DamageEnemy(eB, 100, bow, false)
    local d1 = 2000 - eB.hp
    eB.hp = 2000
    b:DamageEnemy(eB, 100, bow, false)
    local d2 = 2000 - eB.hp
    check("2-star bow passive stacks mark damage (+18%/stack)", d2 > d1 * 1.15)

    -- 炮手引爆灼烧
    Game.Reset({ skipTutorial = true })
    b = Game.battle
    b:Summon("cannon", 2, "D")
    local cannon = b.units[1]
    b.active = true; b.queue = { "boss" }; b.queueIdx = 2
    b:SpawnEnemy("slime")
    local eC = b.enemies[1]; eC.hp, eC.maxHp = 2000, 2000; eC.burnT, eC.burnDps = 2, 50; eC.y = 200
    b:DamageEnemy(eC, 100, cannon, false)
    check("2-star cannon passive detonates burn and clears burnT", eC.burnT == 0 and (2000 - eC.hp) > 250)

    -- 刺客击杀刷新闪袭 CD
    Game.Reset({ skipTutorial = true })
    b = Game.battle
    b:Summon("assassin", 2, "S")
    local ass = b.units[1]
    ass.leapCdT = 2.5
    b.active = true; b.queue = { "boss" }; b.queueIdx = 2
    b:SpawnEnemy("slime")
    local eA = b.enemies[1]; eA.hp, eA.maxHp = 10, 10; eA.y = 200
    b:DamageEnemy(eA, 50, ass, false)
    check("2-star assassin passive resets leapCdT on kill", ass.leapCdT == 0)

    -- 2★ 乐手鼓舞给 3★ 队友 +35 能量，触发 3★ 女巫「绝对零度」冻结敌人 + 3★ 圣盾加全队护盾
    Game.Reset({ skipTutorial = true })
    b = Game.battle
    b:Summon("mage", 3, "C")
    b:Summon("shield", 3, "H")
    b:Summon("priest", 2, "H")
    b:Summon("bard", 2, "D")
    local m3, sh3, bd2 = b.units[1], b.units[2], b.units[4]
    b.active = true; b.queue = { "boss" }; b.queueIdx = 2
    b:SpawnEnemy("slime")
    local eU = b.enemies[1]; eU.hp, eU.maxHp = 5000, 5000; eU.y = 180
    bd2.buffCdT = 0.01
    local mBefore = m3.mana
    b:Update(0.05)
    check("2-star bard grants +35 mana to 3-star allies", (m3.mana or 0) > mBefore)
    m3.mana = 100
    sh3.mana = 100
    b:Update(0.05)
    check("3-star mage and shield trigger ultimates (freeze + team shield + priest smite)",
        (m3.ultCount or 0) >= 1 and (sh3.ultCount or 0) >= 1 and (eU.freezeT or 0) > 1.0 and (m3.shield or 0) > 0 and eU.hp < 5000)

    -- 2★ 唤灵骸卫自爆加速 + 3★ 剑卫旋风回血
    Game.Reset({ skipTutorial = true })
    b = Game.battle
    b:Summon("sword", 3, "S")
    b:Summon("necro", 2, "C")
    local sw3 = b.units[1]
    sw3.hp = math.floor(sw3.maxHp * 0.4)
    sw3.mana = 100
    b.active = true; b.queue = { "boss" }; b.queueIdx = 2
    b:SpawnEnemy("slime")
    local eS = b.enemies[1]; eS.hp, eS.maxHp = 5000, 5000; eS.y = sw3.y - 30; eS.x = sw3.x
    b:Update(0.05)
    check("3-star sword ultimate damages enemy and heals self", (sw3.ultCount or 0) >= 1 and eS.hp < 5000 and sw3.hp > math.floor(sw3.maxHp * 0.4))
end

-- 20. 4★ 跨兵种双核神话融合 + 双核被动与神级必杀 + 每局上限 2 名
do
    Game.Init()
    Game.Reset({ skipTutorial = true })
    local b = Game.battle
    b:Summon("shield", 3, "S")
    b:Summon("priest", 3, "H")
    b.units[1].equips = { "blood_blade" }
    b.units[2].equips = { "arcane_tome", "titan_armor" }
    b.units[1].absorbHp, b.units[1].absorbLv = 150, 2
    b.units[2].imprints = { "valor" }; b.units[2].imprintTiers = { 3 }
    b.units[1].mount = "mount_warhorse"
    b.units[2].mount = "mount_griffin"
    local fusions = b:FindAvailableFusions()
    check("FindAvailableFusions detects 3* shield + 3* priest",
        #fusions == 1 and fusions[1].recipe.id == "myth_paladin")
    local okFuse, msgFuse = Game.FuseMythic("myth_paladin")
    check("FuseMythic creates 4* myth_paladin inheriting equips/absorb/mounts",
        okFuse and #b.units == 1 and b.units[1].type == "myth_paladin" and b.units[1].star == 4
        and #(b.units[1].equips or {}) == 2 and #Game.equipInventory == 1
        and b.units[1].mount == "mount_warhorse" and #Game.mountInventory == 1
        and b.units[1].absorbHp == 150 and b.units[1].absorbLv == 2,
        tostring(msgFuse))

    -- 再融合第 2 名神话（神射+女巫）→ 成功，并测试每局上限 2 名阻断第 3 名
    b:Summon("bow", 3, "S")
    b:Summon("mage", 3, "C")
    local ok2 = Game.FuseMythic("myth_frostbow")
    b:Summon("sword", 3, "S")
    b:Summon("assassin", 3, "D")
    local ok3 = Game.FuseMythic("myth_shadowblade")
    check("Mythic cap 2 allows 2nd mythic and blocks 3rd",
        ok2 and not ok3 and b:CountMythics() == 2)

    -- 4★ 圣殿神官 & 4★ 霜箭魔导师触发必杀技
    b.active = true; b.queue = { "boss" }; b.queueIdx = 2
    b:SpawnEnemy("boss")
    local boss = b.enemies[1]; boss.hp, boss.maxHp = 50000, 50000; boss.y = 180
    b.units[1].mana = 100; b.units[2].mana = 100
    b:Update(0.05)
    check("4* mythics cast ultimates cleanly in combat",
        (b.units[1].ultCount or 0) >= 1 and (b.units[2].ultCount or 0) >= 1
        and (boss.freezeT or 0) > 1.5 and boss.hp < 50000)
end

-- 21. 装备二合一锻造传世红装（占 1 格装备槽 + 时停秘典开战满蓝连放 2 次大招）
do
    Game.Init()
    Game.Reset({ skipTutorial = true })
    Game.equipInventory = { "arcane_tome", "swift_feather", "blood_blade" }
    check("CanCraftRelic true for chrono_tome and false for missing ingredients",
        Game.CanCraftRelic("relic_chrono_tome") and not Game.CanCraftRelic("relic_crimson_edge"))
    local okCraft = Game.CraftRelic("relic_chrono_tome")
    check("CraftRelic consumes 2 base equips and produces 1 red relic",
        okCraft and #Game.equipInventory == 2 and Game.equipInventory[1] == "relic_chrono_tome")

    local b = Game.battle
    b:Summon("mage", 3, "C")
    check("Equip crafted Red Relic onto 3* mage in 1 slot",
        Game.EquipFromInventory(1, 1) and #(b.units[1].equips or {}) == 1 and b.units[1].equips[1] == "relic_chrono_tome")
    b:StartWave(3)
    check("relic_chrono_tome grants full 100 starting mana", b.units[1].mana == Config.ULT_MANA_MAX)
    b:SpawnEnemy("slime")
    b.enemies[1].hp, b.enemies[1].maxHp = 20000, 20000; b.enemies[1].y = 180
    b:Update(0.05)
    check("relic_chrono_tome doubleUlt triggers ultimate twice immediately",
        (b.units[1].ultCount or 0) == 2, "ultCount=" .. tostring(b.units[1].ultCount))
end

-- 22. 战魂坐骑（仅 3★/4★、替换退回 + 4 种战魂实机触发 + 盲盒抽坐骑）
do
    Game.Init()
    Game.Reset({ skipTutorial = true })
    local b = Game.battle
    b:Summon("sword", 2, "S")
    b:Summon("cannon", 3, "D")
    Game.mountInventory = { "mount_warhorse", "mount_goldcat", "mount_griffin" }
    check("EquipMount rejects <3* hero", not Game.EquipMount(1, 1))
    check("EquipMount succeeds on 3* hero", Game.EquipMount(1, 2) and b.units[2].mount == "mount_warhorse" and #Game.mountInventory == 2)
    check("Swapping mount refunds old mount to mountInventory",
        Game.EquipMount(1, 2) and b.units[2].mount == "mount_goldcat" and #Game.mountInventory == 2 and Game.mountInventory[2] == "mount_warhorse")

    -- 招财猫大招额外 +6 金币
    b:StartWave(4)
    b:SpawnEnemy("slime")
    b.enemies[1].hp, b.enemies[1].maxHp = 50000, 50000; b.enemies[1].y = 180
    local g0 = Game.gold
    b.units[2].mana = 100
    b:Update(0.05)
    check("mount_goldcat grants +6 gold on ultimate cast", Game.gold >= g0 + 6,
        string.format("g0=%d g=%d", g0, Game.gold))

    -- 盲盒 0.50 抽出坐骑（不破坏 Test 10 的 0.20/0.65/0.82/0.95 分段）
    Game.mysteryBoxes = 1
    local invBefore = #Game.mountInventory
    local okBox, pMount = Game.OpenMysteryBox(0.50)
    check("Mystery box 0.50 rolls mount without disturbing existing bands",
        okBox and pMount.kind == "mount" and #Game.mountInventory == invBefore + 1)
end

-- 23. 牌面镀金（双花色王冠）+ 通关第 10 波双倍徽章/无尽魔潮 + 存档读写还原
do
    Game.Init()
    Game.Reset({ skipTutorial = true })
    local b = Game.battle
    b:Summon("sword", 3, "S")
    b:Summon("bow", 1, "H")
    b:Summon("shield", 1, "H")
    Game.gold = 30
    check("CanGildUnit false on 1* unit and true on 3* unit",
        not Game.CanGildUnit(b.units[2]) and Game.CanGildUnit(b.units[1]))
    local okGild = Game.GildUnit(b.units[1])
    check("GildUnit deducts GILD_COST and prefers H suit2 to activate 3x H synergy",
        okGild and Game.gold == 30 - Config.GILD_COST and b.units[1].gilded and b.units[1].suit2 == "H"
        and b:SuitSynergyActive("H"))

    -- 模拟第 10 波清场 → 弹出双倍徽章 vs 无尽选择
    Game.wave = Config.RUN_WAVES
    Game.state = "battle"
    b.active = true; b.queue = { "slime" }; b.queueIdx = 2; b.enemies = {}
    Game.Update(0.05)
    check("Clearing Wave 10 enters win state with canContinueEndless = true",
        Game.state == "win" and Game.canContinueEndless == true)
    local medalsBeforeClaim = Game.meta.medals
    local baseRunMedals = Game.lastRunMedals
    check("ClaimDoubleVictory doubles medals and clears canContinueEndless",
        Game.ClaimDoubleVictory() and Game.lastRunMedals == baseRunMedals * 2
        and Game.meta.medals == medalsBeforeClaim + baseRunMedals and not Game.canContinueEndless)

    -- 再次通关第 10 波并选择进入无尽魔潮（第 11 波 + 第 12 波无尽 Boss）
    Game.Reset({ skipTutorial = true })
    Game.wave = Config.RUN_WAVES
    Game.state = "battle"
    Game.battle.active = true; Game.battle.queue = {}; Game.battle.queueIdx = 1; Game.battle.enemies = {}
    Game.Update(0.05)
    check("EnterEndless grants bonus box & mount and opens Wave 10 reward",
        Game.EnterEndless() and Game.endless and Game.state == "reward"
        and Game.mysteryBoxes >= 1 and #(Game.mountInventory or {}) >= 1)
    Game.PickReward(1)
    check("After Wave 10 reward, Endless enters shop before Wave 11", Game.state == "shop")
    Game.LeaveShop()
    check("After Wave 10 shop, Endless advances into Wave 11+", Game.wave == 11 and Game.state == "prep")
    local w12 = Config.WaveList(12)
    check("Endless Wave 12 includes Boss", w12[#w12] == "boss")

    -- ExportRun / ImportRun 完整持久化 4★ 神话、红装、坐骑、镀金双花色、无尽标识
    Game.battle:Summon("shield", 3, "D")
    Game.battle:Summon("priest", 3, "S")
    Game.FuseMythic("myth_paladin")
    local mp = Game.battle.units[1]
    mp.equips = { "relic_aegis_crown" }
    mp.mount = "mount_bonedragon"
    mp.gilded = true; mp.suit2 = "H"
    local saved = Game.ExportRun()
    check("ExportRun captures endless run state with 4* mythic",
        saved ~= nil and saved.endless == true and #saved.mountInventory >= 1)
    Game.Init()
    Game.ImportRun(saved)
    local imp = Game.battle.units[1]
    check("ImportRun restores 4* mythic, Red Relic, Mount, Gilded suit2, endless flag",
        Game.endless == true and imp and imp.type == "myth_paladin" and imp.star == 4
        and imp.equips[1] == "relic_aegis_crown" and imp.mount == "mount_bonedragon"
        and imp.gilded == true and imp.suit2 == "H")
end

-- 24) 克制矩阵（空地隔离、重甲vs破甲、蜂群pack=3、钻地突袭vs嘲讽+自爆、波次敌情预警）
do
    Game.Reset({ skipTutorial = true })
    local b = Game.battle
    Game.wave = 7
    -- 纯对地阵容（sword + cannon + myth_shadowblade + myth_hellforge）无法伤及飞行魔龙
    Game.state = "prep"
    b:Summon("sword", 2, "S")
    b:Summon("cannon", 2, "D")
    b:Summon("sword", 3, "S"); b:Summon("assassin", 3, "C"); assert(Game.FuseMythic("myth_shadowblade"))
    b:Summon("cannon", 3, "D"); b:Summon("necro", 3, "C"); assert(Game.FuseMythic("myth_hellforge"))
    Game.state = "battle"
    b.active = true; b.queue = {}; b.queueIdx = 1; b.enemies = {}
    b:SpawnEnemy("drake")
    local drake = b.enemies[#b.enemies]
    drake.x = b.units[1].x; drake.y = b.FRONT_Y - 12
    for _ = 1, 30 do b:Update(0.05) end
    check("Ground-only heroes cannot damage flying drake", drake and not drake.dead and drake.hp == drake.maxHp)

    -- 补上对空游侠后可以击伤魔龙
    b:Summon("bow", 2, "H")
    for _ = 1, 20 do b:Update(0.05) end
    check("Anti-air archer damages flying drake", drake.dead or drake.hp < drake.maxHp)

    -- 重甲减伤 vs 破甲真伤
    Game.Reset({ skipTutorial = true })
    b = Game.battle; b.active = true; b.queue = {}; b.queueIdx = 1
    Game.state = "battle"; Game.wave = 4
    b:Summon("mage", 1, "H")
    b:SpawnEnemy("armored")
    local ar1 = b.enemies[#b.enemies]
    ar1.x = b.units[1].x; ar1.y = b.FRONT_Y - 20
    local mageAtk = Config.UNITS.mage.atk
    local expectedReduced = math.max(1, math.floor(mageAtk * (1 - Config.ENEMIES.armored.armor)))
    for _ = 1, 25 do b:Update(0.05); if ar1.hp < ar1.maxHp then break end end
    local lostNoPierce = ar1.maxHp - ar1.hp
    check("Armored enemy reduces non-pierce mage attack damage",
        lostNoPierce > 0 and lostNoPierce <= expectedReduced + 1)

    Game.Reset({ skipTutorial = true })
    b = Game.battle; b.active = true; b.queue = {}; b.queueIdx = 1
    Game.state = "battle"; Game.wave = 4
    b:Summon("bow", 1, "H")
    b:SpawnEnemy("armored")
    local ar2 = b.enemies[#b.enemies]
    ar2.x = b.units[1].x; ar2.y = b.FRONT_Y - 20
    local bowAtk = Config.UNITS.bow.atk
    for _ = 1, 25 do b:Update(0.05); if ar2.hp < ar2.maxHp then break end end
    local lostPierce = ar2.maxHp - ar2.hp
    check("Pierce archer ignores armored damage reduction", lostPierce >= bowAtk)

    -- 蜂群成群生成 (spawnPack = 3) 与 spawnTotal 计数
    Game.Reset({ skipTutorial = true })
    b = Game.battle
    b:StartWave(3)
    local expectedTotal = 0
    for _, k in ipairs(b.queue) do
        expectedTotal = expectedTotal + ((Config.ENEMIES[k] and Config.ENEMIES[k].spawnPack) or 1)
    end
    check("Wave 3 spawnTotal counts swarm spawnPack", b.spawnTotal == expectedTotal and expectedTotal > #b.queue)
    b.enemies = {}
    b:SpawnEnemy("swarm")
    check("SpawnEnemy swarm spawns 3 pack units", #b.enemies == 3 and b.enemies[1].isSwarm == true)

    -- 钻地潜伏虫绕开非嘲讽前排直切后排，有圣盾嘲讽时被拦截，死亡触发自爆
    Game.Reset({ skipTutorial = true })
    b = Game.battle; b.active = true; b.queue = {}; b.queueIdx = 1
    Game.state = "battle"; Game.wave = 6
    b:Summon("sword", 2, "H")
    b:Summon("bow", 2, "H")
    local sw, bw = b.units[1], b.units[2]
    b:SpawnEnemy("burrower")
    local bur = b.enemies[#b.enemies]
    bur.hp = 5000; bur.maxHp = 5000
    bur.x = bw.x; bur.y = b.FRONT_Y - 10
    for _ = 1, 60 do b:Update(0.05); if bw.hp < bw.maxHp then break end end
    check("Burrower bypasses non-taunt frontline sword to hit backline bow",
        bw.hp < bw.maxHp and sw.hp == sw.maxHp)

    Game.Reset({ skipTutorial = true })
    b = Game.battle; b.active = true; b.queue = {}; b.queueIdx = 1
    Game.state = "battle"; Game.wave = 6
    b:Summon("shield", 2, "H")
    b:Summon("bow", 2, "H")
    local sh, bw2 = b.units[1], b.units[2]
    b:SpawnEnemy("burrower")
    local bur2 = b.enemies[#b.enemies]
    bur2.hp = 5000; bur2.maxHp = 5000
    bur2.x = bw2.x; bur2.y = b.FRONT_Y - 10
    for _ = 1, 60 do b:Update(0.05); if sh.hp < sh.maxHp then break end end
    check("Taunt shield intercepts burrower backline dive", sh.hp < sh.maxHp and bw2.hp == bw2.maxHp)

    -- 自爆伤害：在 sword 贴脸时击杀 burrower 触发 deathBoom
    Game.Reset({ skipTutorial = true })
    b = Game.battle; b.active = true; b.queue = {}; b.queueIdx = 1
    Game.state = "battle"; Game.wave = 6
    b:Summon("sword", 3, "H")
    local swBoom = b.units[1]
    b:SpawnEnemy("burrower")
    local burBoom = b.enemies[#b.enemies]
    burBoom.x = swBoom.x; burBoom.y = swBoom.y - 10; burBoom.hp = 1
    for _ = 1, 20 do b:Update(0.05); if burBoom.dead then break end end
    check("Burrower deathBoom damages adjacent hero on death", burBoom.dead and swBoom.hp < swBoom.maxHp)

    -- 波次威胁预警检查
    local function hasThreat(list, k)
        for _, item in ipairs(list or {}) do if item.key == k then return true end end
        return false
    end
    local wt3, wt4, wt6, wt7, wt8, wt10 = Config.WaveThreats(3), Config.WaveThreats(4), Config.WaveThreats(6), Config.WaveThreats(7), Config.WaveThreats(8), Config.WaveThreats(10)
    check("WaveThreats labels waves 3/4/6/7/8/10 accurately and caps at 4",
        hasThreat(wt3, "swarm") and hasThreat(wt4, "armor") and hasThreat(wt6, "air")
        and hasThreat(wt7, "diver") and #wt8 == 4 and #wt10 == 4 and hasThreat(wt10, "boss"))
end

-- 25) 距离仇恨与嘲讽半径体系（攻城怪无视非嘲讽、巡逻怪看警戒半径、嘲讽半径与肉度取舍）
do
    local Battle = require("game/Battle")
    -- 攻城怪 armored(siege) 贴脸无嘲讽剑卫也会直接无视并撞城墙
    Game.Reset({ skipTutorial = true })
    local b = Game.battle; b.active = true; b.queue = {}; b.queueIdx = 1
    Game.state = "battle"; Game.wave = 4
    b:Summon("sword", 1, "H")
    local sw = b.units[1]
    b:SpawnEnemy("armored")
    local ar = b.enemies[#b.enemies]
    ar.hp = 5000; ar.maxHp = 5000
    ar.x = sw.x + 22; ar.y = b.FRONT_Y - 12
    for _ = 1, 140 do b:Update(0.05); if b.wallHp < b.wallMax then break end end
    check("Siege armored bypasses non-taunt sword to hit wall",
        b.wallHp < b.wallMax and sw.hp == sw.maxHp)

    -- 攻城怪进入晨盾亚瑟嘲讽圈 (135px) 会被强拉停步打坦克
    Game.Reset({ skipTutorial = true })
    b = Game.battle; b.active = true; b.queue = {}; b.queueIdx = 1
    Game.state = "battle"; Game.wave = 4
    b:Summon("shield", 1, "H")
    local sh = b.units[1] -- slot 1 x=35, y=286 -> ring center (35, 262), r=135
    b:SpawnEnemy("armored")
    local arIn = b.enemies[#b.enemies]
    arIn.hp = 5000; arIn.maxHp = 5000
    arIn.x = 130; arIn.y = 250 -- dist = sqrt(95^2 + 12^2) ~ 95.8 <= 135
    for _ = 1, 60 do b:Update(0.05); if sh.hp < sh.maxHp then break end end
    check("Taunt shield (r=135) pulls siege armored within radius",
        sh.hp < sh.maxHp and b.wallHp == b.wallMax)

    -- 攻城怪在嘲讽圈外（另一边路 x=320, dist ~ 285 > 135）不会被拉住，直接撞墙
    Game.Reset({ skipTutorial = true })
    b = Game.battle; b.active = true; b.queue = {}; b.queueIdx = 1
    Game.state = "battle"; Game.wave = 4
    b:Summon("shield", 1, "H")
    local shFar = b.units[1]
    b:SpawnEnemy("armored")
    local arOut = b.enemies[#b.enemies]
    arOut.hp = 5000; arOut.maxHp = 5000
    arOut.x = 320; arOut.y = 250
    for _ = 1, 160 do b:Update(0.05); if b.wallHp < b.wallMax then break end end
    check("Siege armored outside taunt radius slips down open lane to wall",
        b.wallHp < b.wallMax and shFar.hp == shFar.maxHp)

    -- 巡逻怪 slime(aggroR=78)：近路会拐打剑卫，远边路 (>78) 直接漏向城墙
    Game.Reset({ skipTutorial = true })
    b = Game.battle; b.active = true; b.queue = {}; b.queueIdx = 1
    Game.state = "battle"; Game.wave = 1
    b:Summon("sword", 1, "H")
    local swP = b.units[1] -- (35, 262)
    b:SpawnEnemy("slime")
    local slNear = b.enemies[#b.enemies]
    slNear.hp = 5000; slNear.maxHp = 5000
    slNear.x = 75; slNear.y = 240 -- dist ~ 45.7 <= 78
    for _ = 1, 60 do b:Update(0.05); if swP.hp < swP.maxHp then break end end
    check("Patrol slime engages nearby sword within aggroR=78", swP.hp < swP.maxHp and b.wallHp == b.wallMax)

    Game.Reset({ skipTutorial = true })
    b = Game.battle; b.active = true; b.queue = {}; b.queueIdx = 1
    Game.state = "battle"; Game.wave = 1
    b:Summon("sword", 1, "H")
    local swFar = b.units[1]
    b:SpawnEnemy("slime")
    local slFar = b.enemies[#b.enemies]
    slFar.hp = 5000; slFar.maxHp = 5000
    slFar.x = 325; slFar.y = 240 -- dist from center slot3 (151,262) = 175 > sword.aggroRange(135) & > aggroR(78)
    for _ = 1, 140 do b:Update(0.05); if b.wallHp < b.wallMax then break end end
    check("Patrol slime outside aggroR=78 ignores hero and hits wall", b.wallHp < b.wallMax and swFar.hp == swFar.maxHp)

    -- 3★ 转职与装备的嘲讽半径与肉度取舍
    Game.Reset({ skipTutorial = true })
    b = Game.battle
    b:Summon("shield", 3, "H")
    local shB = b.units[1]
    check("Base shield taunt radius is 135", Battle.UnitTauntRadius(shB) == 135)
    Game.PromoteUnit(shB, 1) -- shield_bastion -> 85
    check("shield_bastion narrows taunt radius to 85", Battle.UnitTauntRadius(shB) == 85)
    b:Summon("shield", 3, "S")
    local shA = b.units[2]
    Game.PromoteUnit(shA, 2) -- shield_avenger -> 210
    check("shield_avenger expands taunt radius to 210", Battle.UnitTauntRadius(shA) == 210)
    b:Summon("mage", 1, "C")
    local mg = b.units[3]
    check("Mage defaults to zero taunt radius", Battle.UnitTauntRadius(mg) == 0)
    mg.equips = { "thorns_crown" }
    check("thorns_crown equips 110 taunt radius", Battle.UnitTauntRadius(mg) == 110)

    -- 攻城怪/空军入场触发 siege_warn 警报音效事件
    local siegeWarned = 0
    Game.listeners.siege_warn = function() siegeWarned = siegeWarned + 1 end
    b:SpawnEnemy("armored")
    b:SpawnEnemy("drake")
    b:SpawnEnemy("slime")
    Game.listeners.siege_warn = nil
    check("SpawnEnemy emits siege_warn only for wall-rushers (siege/air)", siegeWarned == 2)
end

-- 26. v13.1：取消增援、战死不复活（返还装备坐骑）、残血延续与合成满血、三选一全队回血
do
    Game.Init()
    Game.Reset({ skipTutorial = true })
    Game.gold = 999
    check("Raise is removed/disabled", Game.CanRaise() == false and Game.Raise() == false)

    local b = Game.battle
    b:Summon("sword", 1, "H")
    b:Summon("bow", 3, "S")
    local survivor = b.units[1]
    local fallen = b.units[2]
    survivor.hp = math.max(1, math.floor(survivor.maxHp * 0.4))
    local keptHp = survivor.hp
    fallen.equips = { "blood_blade" }
    fallen.mount = "mount_warhorse"
    fallen.hp = 0
    fallen.dead = true

    b:EndWave()
    check("Dead hero permanently removed after EndWave", #b.units == 1 and b.units[1] == survivor)
    check("Fallen hero equips and mount return to inventory",
        #Game.equipInventory == 1 and Game.equipInventory[1] == "blood_blade"
        and #Game.mountInventory == 1 and Game.mountInventory[1] == "mount_warhorse")
    check("Surviving injured hero keeps remaining HP after EndWave", math.abs(survivor.hp - keptHp) <= 1 and survivor.hp < survivor.maxHp)

    -- 残血英雄通过 ExportRun/ImportRun 读档保留血量
    local snap = Game.ExportRun()
    Game.ImportRun(snap)
    check("ImportRun preserves injured survivor HP and excludes dead heroes",
        #Game.battle.units == 1 and math.abs(Game.battle.units[1].hp - keptHp) <= 1)

    -- 残血参与合成升星恢复满血
    b = Game.battle
    b:Summon("sword", 1, "H")
    b:Summon("sword", 1, "S")
    check("Merging injured hero restores full HP",
        #b.units == 1 and b.units[1].star == 2 and b.units[1].hp == b.units[1].maxHp)

    -- 三选一受伤时推出回血选项，选择翡翠甘露 / 圣泉复苏生效
    b.units[1].hp = math.max(1, math.floor(b.units[1].maxHp * 0.25))
    b.wallHp = b.wallMax - 5
    Game.state = "battle"; Game.wave = 2
    Game.battle.enemies = {}; Game.battle.queue = {}; Game.battle.queueIdx = 1
    Game.battle.active = true
    Game.Update(0.05) -- IsWaveClear -> Battle:EndWave -> state = "reward" -> rollRewards
    local healIdx
    for i, opt in ipairs(Game.rewardOptions or {}) do
        if opt.slot == "heal" then healIdx = i break end
    end
    check("Reward modal offers heal option when units are injured", Game.state == "reward" and healIdx ~= nil)

    local u = Game.battle.units[1]
    local preHp = math.max(1, math.floor(u.maxHp * 0.20))
    u.hp = preHp
    local oldGold = Game.gold
    local springOpt, fullOpt
    for _, r in ipairs(Config.REWARDS) do
        if r.id == "healSpring" then springOpt = r elseif r.id == "healFull" then fullOpt = r end
    end
    Game.rewardOptions = { springOpt, fullOpt, Config.REWARDS[1] }
    Game.state = "reward"
    check("PickReward healSpring heals ~60% maxHp and grants +6 gold",
        Game.PickReward(1) and u.hp > preHp and u.hp < u.maxHp and Game.gold == oldGold + 6)

    u.hp = preHp
    Game.battle.wallHp = Game.battle.wallMax - 5
    Game.rewardOptions = { springOpt, fullOpt, Config.REWARDS[1] }
    Game.state = "reward"
    check("PickReward healFull restores 100% unit HP and +4 wall HP",
        Game.PickReward(2) and u.hp == u.maxHp and Game.battle.wallHp == Game.battle.wallMax - 1)
end

-- 27. 全盘排查 Bug 修复回归（地狱火死循环 / 引爆双杀 / DoT死后撞墙 / 满员slot0 / 10波重进 / 吸收重置 / 神话晋升 / 保留英雄牌 / 厄运骰不吞转运 / 重叠云请求 / 融合站位）
do
    local Battle = require("game/Battle")
    Game.Init()
    Game.Reset({ skipTutorial = true })
    local b = Game.battle
    b.active = true; b.queue = {}; b.queueIdx = 1

    -- 1) 满16只骸卫时 myth_hellforge 放必杀不死循环
    b:Summon("shield", 3, "H")
    b:Summon("priest", 3, "S")
    local okFuse = b:FuseMythic("myth_paladin")
    check("FuseMythic moves myth_paladin to front row even from lower-idx back slot",
        okFuse and b.units[1].type == "myth_paladin" and b.units[1].row == "front" and b.units[1].slot > 0)

    b.units = {}
    b:Summon("necro", 3, "S"); b:Summon("cannon", 3, "S")
    assert(b:FuseMythic("myth_hellforge"))
    local hf = b.units[1]
    b:Summon("necro", 3, "H")
    local nc = b.units[2]
    b.minions = {}
    for i = 1, 16 do
        b.minions[i] = { type = "minion", owner = nc, dead = false, x = 100, y = 240, hp = 30, maxHp = 30, row = "front", slot = 0, equips = {}, flash = 0, atkAnim = 0, cdT = 0.2 }
    end
    b:SpawnEnemy("slime")
    hf.mana = 100
    b:Update(0.05)
    check("myth_hellforge ultimate terminates cleanly at 16 minions cap", hf.mana == 0 and #b.minions == 16)

    -- 2) 炼狱炮匠/2★炮手引爆不触发自身二次死亡
    Game.Reset({ skipTutorial = true })
    b = Game.battle; b.active = true; b.queue = {}; b.queueIdx = 1
    b:Summon("cannon", 2, "S")
    local cn = b.units[1]
    b:SpawnEnemy("boss")
    local bs = b.enemies[1]
    bs.hp = 20; bs.maxHp = 20; bs.burnT = 2.0; bs.burnDps = 50
    local killsBefore = b.killed
    b:DamageEnemy(bs, 30, cn, false)
    check("Detonation kill increments b.killed exactly once", b.killed == killsBefore + 1 and bs.dead)

    -- 3) DoT 击杀怪物当帧不再撞城墙扣血
    b.enemies = {}; b.killed = 0; b.wallHp = b.wallMax
    b:SpawnEnemy("slime")
    local dotSl = b.enemies[1]
    dotSl.x = 180; dotSl.y = Battle.WALL_Y - 1; dotSl.hp = 1; dotSl.maxHp = 100; dotSl.burnT = 1.0; dotSl.burnDps = 200
    b:Update(0.05)
    check("Enemy killed by DoT near wall does not deal wall damage or double-count kill",
        b.wallHp == b.wallMax and b.killed == 1)

    -- 4) ContinueOrStartRun 保留 Wave 10 通关状态；Game.Reset 清除 absorbDonor
    Game.Reset({ skipTutorial = true })
    Game.wave = 10; Game.canContinueEndless = true; Game.endless = false; Game.state = "title"
    Game.ContinueOrStartRun()
    check("ContinueOrStartRun restores win state when canContinueEndless=true", Game.state == "win")
    Game.absorbDonor = { type = "sword", star = 1 }
    Game.Reset({ skipTutorial = true })
    check("Game.Reset clears stale absorbDonor", Game.absorbDonor == nil)

    -- 5) NextPendingPromotion 自动清理已融合为 4★ 神话的英雄
    b = Game.battle
    b:Summon("sword", 3, "H"); b:Summon("assassin", 3, "S")
    local fusedBefore = b.units[1]
    check("3★ hero queued for promotion", Game.NextPendingPromotion() == fusedBefore)
    b:FuseMythic("myth_shadowblade")
    check("NextPendingPromotion skips hero fused into 4★ mythic", Game.NextPendingPromotion() == nil)

    -- 6) CanRemoveFromBag 保护英雄牌不被地形牌替代；厄运骰不空耗满格转运
    Game.Reset({ skipTutorial = true })
    Game.bag = {
        { kind = "card", rank = "J", suit = "S" },
        { kind = "card", rank = "A", suit = "H" },
        { kind = "card", rank = "TF", suit = "C" },
        { kind = "card", rank = "TW", suit = "S" },
        { kind = "die", type = "normal" },
    }
    local canRm = Game.CanRemoveFromBag(1)
    check("CanRemoveFromBag requires at least 2 hero unit cards", canRm == false)

    Game.bag = {
        { kind = "card", rank = "J", suit = "S" },
        { kind = "card", rank = "A", suit = "H" },
        { kind = "die", type = "doom", curse = true },
    }
    Game.luck = Config.LUCK_MAX
    Game.throwsLeft = 1
    assert(Game.Throw())
    check("Full luck not consumed when only doom die is drawn", Game.luck == Config.LUCK_MAX and Game.lucky == false)

    -- 7) 重叠云请求会触发旧请求 timeout 回调（不锁死按钮）；Audio 切回时同步新曲目
    Save.ResetForTest()
    local firstReleased = false
    Save.backend = {
        dir = "mem/",
        read = function() return nil end,
        write = function() return true end,
        cloud = {
            userId = "u1001",
            BatchGet = function() return { Key = function(self) return self end, Fetch = function() end } end,
            BatchSet = function() return { SetInt = function(self) return self end, Set = function(self) return self end, Save = function() end } end,
        },
    }
    Save.FetchCloud(function() firstReleased = true end)
    Save.FetchCloud(function() end)
    check("Overlapping cloud request releases prior caller callback", firstReleased == true)

    local Audio = require("game/Audio")
    Audio.Init({ music = false, sfx = true, vibrate = true })
    Audio.SetMusicTrack("boss")
    local wantKey = Audio.CurrentTrack()
    check("Audio tracks pending music change while muted", wantKey == "boss")
end

-- 28. v14.0 跨层流派扩充包：4 新英雄 / 6 新地形 / 6 新装备红装 / 4 新坐骑 / 三选一重随 / 经典阵容百科
do
    local Assets = require("game/Assets")
    local Battle = require("game/Battle")
    local Lineups = require("data/Lineups")

    for _, k in ipairs({ "plague", "smith", "oracle", "lich" }) do
        check("New unit registered in Config & Assets: " .. k,
            Config.UNITS[k] ~= nil and Config.HERO_PASSIVES[k] ~= nil and Config.HERO_ULTIMATES[k] ~= nil
            and Config.PROMOTIONS[k] ~= nil and Assets.Path("unit_" .. k) ~= nil and Assets.Path("unit_" .. k .. "_awaken") ~= nil)
    end
    check("UNIT_RANK_ORDER expanded to 13 heroes", #Config.UNIT_RANK_ORDER == 13)
    for _, fKey in ipairs({ "venom_mire", "aegis_sanctum", "sniper_perch", "storm_altar", "blood_altar", "crypt_altar" }) do
        local fd = Config.FIELDS[fKey]
        check("New field registered: " .. fKey, fd ~= nil and fd.icon ~= nil and Assets.Path(fd.icon) ~= nil)
    end
    for _, eKey in ipairs({ "venom_blade", "frost_core", "storm_coil", "relic_plague_furnace", "relic_winter_heart", "relic_thunder_wrath" }) do
        local eq = Config.EQUIPS[eKey]
        check("New equip/relic registered: " .. eKey, eq ~= nil and Assets.Path(eq.icon) ~= nil)
    end
    for _, mKey in ipairs({ "mount_tortoise", "mount_frostwolf", "mount_pegasus", "mount_bloodbear" }) do
        local mt = Config.MOUNTS[mKey]
        check("New mount registered: " .. mKey, mt ~= nil and Assets.Path(mt.icon) ~= nil)
    end

    -- 阵容百科完整性检查
    check("Lineups has 7 builds", type(Lineups.LIST) == "table" and #Lineups.LIST == 7)
    for _, l in ipairs(Lineups.LIST) do
        local valid = #l.coreUnits >= 3
        for _, uk in ipairs(l.coreUnits) do if not Config.UNITS[uk] then valid = false end end
        for _, fk in ipairs(l.fields or {}) do if not Config.FIELDS[fk] then valid = false end end
        for _, ek in ipairs(l.equips or {}) do if not Config.EQUIPS[ek] then valid = false end end
        for _, mk in ipairs(l.mounts or {}) do if not Config.MOUNTS[mk] then valid = false end end
        check("Lineup valid: " .. l.id, valid)
    end

    -- 铁壁圣匠前排减伤 + 星陨督军后排增益 + 玄铁圣龟嘲讽 + 血熊锁血 + 巫妖 3 层冰冻 + 瘟疫易伤
    Game.Init()
    Game.Reset({ skipTutorial = true })
    local b = Game.battle
    b:Reset()
    b:Summon("sword", 1, "S")
    b:Summon("bow", 1, "A")
    b:Summon("smith", 2, "S")
    b:Summon("oracle", 2, "S")
    b:Update(0.016)
    local front = b.units[1]
    local back = b.units[2]
    local frontB = Battle.UnitBonuses(front)
    local backB = Battle.UnitBonuses(back)
    check("Smith grants front-row dmgRed aura (>=0.28 at 2*)", (frontB.dmgRed or 0) >= 0.279)
    check("Oracle grants back-row atk & crit aura (>=0.38 atk, >=0.22 crit at 2*)",
        (backB.atkPct or 0) >= 0.379 and (backB.critChance or 0) >= 0.219)

    front.mount = "mount_tortoise"
    check("Tortoise mount grants >=150 taunt radius", Battle.UnitTauntRadius(front) >= 150)
    front.mount = "mount_bloodbear"
    front.undyingUsed = false
    front.undyingT = 0
    front.shield = 0
    front.hp = 10
    b.active = true
    Battle.DamageUnit(b, front, 9999, nil)
    check("Bloodbear mount prevents lethal hit once with hp == 1", not front.dead and front.hp == 1 and front.undyingUsed == true)

    -- 巫妖 3 层霜寒触发冰冻 + 易伤，瘟疫药师挂毒 + 易伤
    b:Reset()
    b.active = true
    b:Summon("lich", 1, "S")
    b:Summon("plague", 1, "C")
    local lichU, plagueU = b.units[1], b.units[2]
    b:SpawnEnemy("armored")
    local en = b.enemies[1]
    en.y = 140
    en.hp = 5000; en.maxHp = 5000
    for _ = 1, 3 do b:DamageEnemy(en, 10, lichU) end
    check("Lich 3 stacks freeze enemy", (en.freezeT or 0) > 1.0 and (en.vulnPct or 0) >= 0.25)
    b:DamageEnemy(en, 10, plagueU)
    check("Plague applies poison & vulnPct", (en.poisonT or 0) > 0 and (en.vulnPct or 0) >= 0.25)

    -- 三选一金币重随
    Game.Reset({ skipTutorial = true })
    Game.state = "reward"
    Game.gold = 20
    Game.rewardRerolls = 0
    local cost0 = Game.RewardRerollCost()
    local okReroll = Game.RerollRewards()
    check("RerollRewards deducts gold & increments cost", okReroll and Game.gold == (20 - cost0) and Game.RewardRerollCost() > cost0 and #Game.rewardOptions == 3)
end

-- 29. 战间商店（三选一后进店，买卡/买装/买坐骑/删卡/刷新/读档恢复，离店进下波）
do
    Game.Init()
    Game.Reset({ skipTutorial = true })
    Game.gold = 120
    Game.wave = 5
    Game.rewardOptions = { Config.REWARDS[1], Config.REWARDS[2], Config.REWARDS[3] }
    Game.state = "reward"
    local bagBefore = #Game.bag
    assert(Game.PickReward(1))
    check("PickReward enters shop after non-tutorial reward", Game.state == "shop" and #(Game.shopItems or {}) == 6 and #Game.bag == bagBefore + 1)

    local cardIdx, eqIdx, mtIdx
    for idx, it in ipairs(Game.shopItems) do
        if it.kind == "card" and not cardIdx then cardIdx = idx
        elseif it.kind == "equip" and not eqIdx then eqIdx = idx
        elseif it.kind == "mount" and not mtIdx then mtIdx = idx end
    end
    check("Shop offers card, equip, and mount", cardIdx ~= nil and eqIdx ~= nil and mtIdx ~= nil)

    local gBefore = Game.gold
    local eqInvBefore = #(Game.equipInventory or {})
    local mtInvBefore = #(Game.mountInventory or {})
    check("Buy shop card", Game.ShopBuyItem(cardIdx) and #Game.bag == bagBefore + 2)
    check("Buy shop equip", Game.ShopBuyItem(eqIdx) and #(Game.equipInventory or {}) == eqInvBefore + 1)
    check("Buy shop mount", Game.ShopBuyItem(mtIdx) and #(Game.mountInventory or {}) == mtInvBefore + 1)
    check("Cannot re-buy sold slot", Game.ShopBuyItem(cardIdx) == false)
    check("Gold deducted accurately after multiple purchases", Game.gold < gBefore)

    local refCost = Game.ShopRefreshCost()
    check("RefreshShop rolls new 6 items & bumps refresh cost", Game.RefreshShop() and Game.ShopRefreshCost() > refCost and #Game.shopItems == 6)

    local delCost0 = Game.ShopDeleteCost()
    local curBagLen = #Game.bag
    check("ShopRemoveBagItem deletes last card & bumps delete cost",
        Game.ShopRemoveBagItem(curBagLen) and #Game.bag == curBagLen - 1 and Game.ShopDeleteCost() > delCost0 and Game.state == "shop")

    local snap = Game.ExportRun()
    Game.Init()
    assert(Game.ImportRun(snap))
    Game.ContinueOrStartRun()
    check("ExportRun/ImportRun restores shop state cleanly", Game.state == "shop" and #(Game.shopItems or {}) == 6)

    check("LeaveShop clears shop & starts next wave", Game.LeaveShop() and Game.state == "prep" and Game.wave == 6 and #(Game.shopItems or {}) == 0)
end

realPrint(string.format("test_logic: %d passed, %d failed", pass, fail))
if fail > 0 then os.exit(1) end
