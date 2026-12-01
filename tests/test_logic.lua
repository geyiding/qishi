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

-- 1. 原有核心规则
do
    local items, n = table_({
        { kind = "card", rank = "J", suit = "S" },
        { kind = "die", type = "normal", value = 6, pair = 1 },
        { kind = "die", type = "normal", value = 4, pair = 1 },
    })
    local out = Combo.Resolve(items, n)
    check("pips 10 -> 4 soldiers x1.0", out.squads[1].count == 4, out.squads[1].count)
end
do
    local items, n = table_({
        { kind = "card", rank = "K", suit = "H" },
        { kind = "die", type = "normal", value = 5, pair = 1 },
        { kind = "die", type = "normal", value = 5, pair = 1 },
    })
    local out = Combo.Resolve(items, n)
    check("dice pair x1.5 (4 -> 6)", out.dicePattern == "pair_dice" and out.squads[1].count == 6)
end
do
    local items, n = table_({
        { kind = "card", rank = "Q", suit = "C" },
        { kind = "die", type = "normal", value = 6, pair = 1 },
        { kind = "die", type = "normal", value = 6, pair = 1 },
        { kind = "die", type = "normal", value = 6, pair = 1 },
    })
    local out = Combo.Resolve(items, n)
    check("666 divine squad", out.dicePattern == "six" and out.squads[#out.squads].divine == true)
end
do
    local items, n = table_({
        { kind = "card", rank = "J", suit = "H" },
        { kind = "card", rank = "J", suit = "H" },
        { kind = "card", rank = "Q", suit = "H" },
        { kind = "card", rank = "W", suit = "S" },
        { kind = "die", type = "normal", value = 2, pair = 1 },
    })
    local out = Combo.Resolve(items, n)
    check("joker trips + flush", out.cardPattern == "trips_card" and out.flushSuit == "H")
end

-- 2. 新硬币与诅咒物（骷髅牌 / 厄运黑骰）
do
    local items, n = table_({
        { kind = "card", rank = "J", suit = "S" },
        { kind = "card", rank = "X", suit = "S", curse = true },
        { kind = "die", type = "normal", value = 6, pair = 1 },
        { kind = "die", type = "doom", value = 5, curse = true },
        { kind = "coin", type = "holy", heads = true },
        { kind = "coin", type = "thunder", heads = true },
        { kind = "coin", type = "crown", heads = true },
    })
    local out = Combo.Resolve(items, n)
    check("skull curse -1 wall, +2 holy = +1 net", out.curseCards == 1 and out.wallDelta == 1, out.wallDelta)
    check("doom die records doomPips = 5", out.doomPips == 5 and out.dice == 1, out.doomPips)
    check("holy shield + thunder + crown star", out.shieldBuff == 1 and out.thunderStrike == 1 and out.squads[1].star == 2, out.squads[1].star)
end

-- 3. 抓一把不重复、保证正常牌+正常骰
do
    math.randomseed(3)
    local bag = {}
    for _, it in ipairs(Config.START_BAG) do bag[#bag + 1] = it end
    bag[#bag + 1] = { kind = "card", rank = "X", curse = true }
    bag[#bag + 1] = { kind = "die", type = "doom", curse = true }
    local ok = true
    for _ = 1, 200 do
        local hand = Combo.Grab(bag, Config.HAND_SIZE)
        local c, d, seen = 0, 0, {}
        for _, it in ipairs(hand) do
            if it.kind == "card" and not Combo.IsCurseItem(it) then c = c + 1 end
            if it.kind == "die" and not Combo.IsCurseItem(it) then d = d + 1 end
            if seen[it] then ok = false end
            seen[it] = true
        end
        if c < 1 or d < 1 or #hand ~= Config.HAND_SIZE then ok = false end
    end
    check("grab guarantees non-curse card+die", ok)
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

    -- 第 1 把固定：J + 6点骰 + 铜钱正面 -> +3金、2名1★剑卫
    assert(Game.Throw(), "tut throw 1 failed")
    for _ = 1, 60 * 6 do Game.Update(1 / 60) end
    check("tut step 2 reached with fixed gold=3 and 2 swords",
        Game.tutorialStep == 2 and Game.gold == 3 and Game.battle:CountUnits("sword", 1) == 2,
        string.format("step=%d gold=%d", Game.tutorialStep, Game.gold))

    assert(Game.AdvanceTutorial() and Game.tutorialStep == 3, "tut advance to 3 failed")

    -- 第 2 把固定：J + J + 4 + 4 -> 牌对子升星 + 骰对子×1.5，出 6 名 2★ 剑卫（1+2 满员部分转化或升星）
    assert(Game.Throw(), "tut throw 2 failed")
    for _ = 1, 60 * 6 do Game.Update(1 / 60) end
    check("tut step 4 reached with dice/card pair outcomes", Game.tutorialStep == 4 and Game.outcome.cardPattern == "pair_card" and Game.outcome.dicePattern == "pair_dice")

    assert(Game.AdvanceTutorial() and Game.tutorialStep == 5, "tut advance to 5 failed")

    -- 第 3 把固定：Q + 6 + 6 + 6 + 幸运币正面 -> 666 神兵降临
    assert(Game.Throw(), "tut throw 3 failed")
    for _ = 1, 60 * 6 do Game.Update(1 / 60) end
    check("tut step 6 reached with 666 divine archer", Game.tutorialStep == 6 and Game.outcome.dicePattern == "six")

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

realPrint(string.format("test_logic: %d passed, %d failed", pass, fail))
if fail > 0 then os.exit(1) end
