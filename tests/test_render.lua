-- tests/test_render.lua — 渲染冒烟测试（同时覆盖「程序化回退路径」与「正式贴图路径」）
package.path = "scripts/?.lua;tests/?.lua;" .. package.path
local Stubs = require("stubs")
local realPrint = print
print = function() end
local Config = require("game/Config")
local Art = require("game/Art")
local Assets = require("game/Assets")
local Game = require("game/Game")
local Views = require("game/Views")
local Screens = require("game/Screens")
Art.STRICT = true

local pass, fail = 0, 0
local function try(name, fn)
    local ok, err = pcall(fn)
    if ok then
        local ok2, err2 = pcall(Stubs.CheckBalanced)
        if ok2 then pass = pass + 1 else fail = fail + 1; realPrint("FAIL: " .. name .. " -> " .. tostring(err2)) end
    else
        fail = fail + 1; realPrint("FAIL: " .. name .. " -> " .. tostring(err))
    end
end

math.randomseed(5)
Views.Init()
Game.Init()
Game.meta.tutorialDone = true
Game.Reset({ skipTutorial = true })
local root = Screens.Build()
local NVG = {}

local function place(w, x, y, ww, hh) w.layout = { x = x, y = y, w = ww, h = hh } end
local battleView = Views.BattleView {}
local trayView = Views.TrayView {}
place(battleView, 0, 44, 390, 460)
place(trayView, 8, 530, 374, 196)

local function renderAll()
    battleView:Render(NVG)
    trayView:Render(NVG)
    Stubs.Walk(root, function(w)
        if w.Render and w ~= root and getmetatable(w) then
            local mt = getmetatable(w)
            local name = mt.__name
            if name == "Icon" or name == "ComboGlyph" or name == "RedDot" or name == "NineSliceFrame"
                or name == "FantasyToggle" or name == "ImageBackdrop"
                or name == "MiniCard" or name == "MiniDie" or name == "SuitIcon" or name == "TutorialSpotlight" or name == "RevealView" then
                local full = name == "TutorialSpotlight" or name == "RevealView"
                w.layout = full and { x = 0, y = 0, w = 390, h = 844 } or { x = 10, y = 10, w = 80, h = 64 }
                w:Render(NVG)
            end
        end
    end)
end

local function runSuite(prefix)
    try(prefix .. " idle + tutorial spotlight", function()
        Game.StartTutorial()
        Screens.Refresh(0.016)
        renderAll()
        Game.SkipTutorial()
        Game.StartNewRun({ skipTutorial = true })
        renderAll()
    end)

    try(prefix .. " throw + all coins + curses", function()
        Game.StartNewRun()
        local hand = {}
        for k in pairs(Config.COINS) do hand[#hand + 1] = { kind = "coin", type = k } end
        hand[#hand + 1] = { kind = "die", type = "gold" }
        hand[#hand + 1] = { kind = "die", type = "doom", curse = true }
        hand[#hand + 1] = { kind = "card", rank = "W", suit = "D" }
        hand[#hand + 1] = { kind = "card", rank = "X", suit = "S", curse = true }
        local Combo = require("game/Combo")
        local orig = Combo.Grab
        Combo.Grab = function() return hand end
        Game.Throw()
        Combo.Grab = orig
        for _ = 1, 60 * 5 do Game.Update(1 / 60); renderAll() end
    end)

    try(prefix .. " reveal popup: big hand, no-card hand, no-dice hand, skip", function()
        local Combo = require("game/Combo")
        local orig = Combo.Grab
        local hands = {
            { { kind = "card", rank = "J", suit = "S" }, { kind = "card", rank = "Q", suit = "H" }, { kind = "card", rank = "W", suit = "D" },
              { kind = "die", type = "normal" }, { kind = "die", type = "lead" }, { kind = "die", type = "gold" }, { kind = "coin", type = "gambler" },
              { kind = "coin", type = "lucky" } },
            { { kind = "die", type = "normal" }, { kind = "die", type = "normal" }, { kind = "coin", type = "copper" } },
            { { kind = "card", rank = "K", suit = "C" }, { kind = "card", rank = "X", suit = "S", curse = true }, { kind = "coin", type = "crown" } },
        }
        for hi, hand in ipairs(hands) do
            Game.StartNewRun({ skipTutorial = true })
            Combo.Grab = function() return hand end
            Game.throwsLeft = 3
            assert(Game.Throw(), "throw refused " .. hi)
            Combo.Grab = orig
            local frames = 0
            for _ = 1, 60 * 24 do
                Game.Update(1 / 60)
                Screens.Refresh(1 / 60)
                renderAll()
                frames = frames + 1
                if hi == 3 and Game.resolveT > 1 then Game.SkipReveal() end
                if Game.IsWaitingRevealConfirm and Game.IsWaitingRevealConfirm() then Game.ConfirmReveal() end
                if Game.resolveT < 0 and not Game.tray.rolling and frames > 30 then break end
            end
            assert(Game.resolveT < 0, "reveal did not finish for hand " .. hi)
        end
        Combo.Grab = orig
    end)

    try(prefix .. " battle + thunder + shield + boss", function()
        Game.state = "prep"; Game.throwsLeft = 0; Game.resolveT = -1
        Game.wave = 5; Game.battle.wave = 5
        Game.battle.waveShield = 1
        Game.battle.waveThunder = 1
        Game.battle:DeployField("frost_field", 1)
        Game.battle:DeployField("war_forge", 1)
        Game.battle:DeployField("spike_trap", 1)
        Game.battle:DeployField("arrow_tower", 1)
        Game.battle:Summon("sword", 3, "S")
        Game.battle:Summon("shield", 2, "H")
        Game.battle:Summon("mage", 3, "C")
        Game.battle:Summon("bow", 3, "D")
        Game.battle:Summon("assassin", 2, "S")
        Game.battle:Summon("cannon", 3, "D")
        Game.battle:Summon("necro", 3, "C")
        Game.battle:Summon("priest", 2, "H")
        Game.battle:Summon("bard", 2, "D")
        -- 分段合星（共鸣待合 + 飞行合星中）零分配平衡渲染检查
        Game.battle:Summon("sword", 1, "S", false, { deferMerge = true })
        Game.battle:Summon("sword", 1, "H", false, { deferMerge = true })
        Game.battle:Summon("sword", 1, "C", false, { deferMerge = true })
        renderAll()
        for _ = 1, 30 do
            Game.Update(0.02)
            if Game.battle.mergeAnim then break end
        end
        renderAll()
        Game.battle:FlushMerges()
        if Game.battle.units[1] then
            Game.battle.units[1].mana = 75
            Game.battle.units[1].ultFlash = 0.35
        end
        Game.equipInventory = { "blood_blade", "titan_armor", "arcane_tome", "thorns_crown" }
        Game.EquipFromInventory(1, 1)
        Game.EquipFromInventory(1, 2)
        Game.EquipFromInventory(1, 3)
        Game.EquipFromInventory(1, 1)
        assert(Game.StartBattle(), "start refused")
        Game.battle:SpawnEnemy("imp")
        Game.battle:SpawnEnemy("swarm")
        Game.battle:SpawnEnemy("armored")
        Game.battle:SpawnEnemy("drake")
        Game.battle:SpawnEnemy("burrower")
        for i = 1, 30 * 20 do
            Game.Update(1 / 30)
            if i % 3 == 0 then renderAll() end
        end
    end)

    try(prefix .. " all modals + refresh no widget allocation", function()
        local created = Stubs.created
        Screens.OpenBagModal("prep")
        Screens.OpenEquipModal()
        Game.mysteryBoxes = 2
        Screens.OpenMysteryBox()
        Game.OpenMysteryBox(0.2)
        Screens.OpenMysteryBox(true)
        Screens.OpenCombos()
        Screens.SetCombosTab("heroes")
        Screens.SetCombosTab("combos")
        Screens.OpenCodex()
        Screens.SetCodexTab("heroes")
        Screens.SetCodexTab("skins")
        Screens.OpenHeroDetail("sword", 1)
        Screens.OpenHeroDetail("necro", 3)
        Game.state = "prep"; Game.resolveT = -1
        Game.battle:Summon("sword", 1, "S"); Game.battle:Summon("bow", 1, "C")
        local nU = #Game.battle.units
        Screens.OpenHeroDetail(Game.battle.units[1].type, 1, Game.battle.units[1])
        Screens.BeginAbsorb(Game.battle.units[nU])
        Game.AbsorbUnit(nU, 1)
        Screens.OpenImprintPick()
        Game.PickImprint("convert")
        Game.battle:Summon("cannon", 3, "D")
        Screens.OpenPromotion(Game.battle.units[#Game.battle.units])
        Game.battle:Summon("shield", 3, "S")
        Game.battle:Summon("priest", 3, "H")
        Game.FuseMythic("myth_paladin")
        Game.battle:Summon("plague", 2, "C")
        Game.battle:Summon("smith", 2, "S")
        Game.battle:Summon("oracle", 2, "D")
        Game.battle:Summon("lich", 2, "H")
        Game.battle:DeployField("venom_mire", 1)
        Game.battle:DeployField("storm_altar", 1)
        local mp = Game.battle.units[#Game.battle.units]
        mp.equips = { "relic_plague_furnace", "venom_blade" }
        mp.mount = "mount_frostwolf"
        mp.gilded = true; mp.suit2 = "D"
        Screens.OpenEquipModal("equip")
        Screens.SetEquipTab("relic")
        Screens.SetEquipTab("mount")
        Screens.OpenMythicModal()
        Screens.OpenHeroDetail(mp.type, 3, mp)
        Screens.OpenHeroDetail("myth_hellforge", 4)
        Screens.OpenHeroDetail("myth_frostbow", 4)
        Screens.OpenCombos("heroes")
        Screens.SetCombosHeroPage(2)
        Screens.OpenCodex("heroes")
        Screens.SetCodexHeroPage(2)
        Screens.OpenLineups(1)
        Screens.OpenLineups(4)
        Game.state = "reward"; Game.gold = 40; Game.rewardRerolls = 0
        Game.rewardOptions = { Config.REWARDS[1], Config.REWARDS[2], Config.REWARDS[3] }
        Screens.OnState()
        Screens.Refs.rewardRerollBtn.props.onClick(Screens.Refs.rewardRerollBtn)
        Game.EnterShop()
        Screens.OnState()
        Screens.Refs.shopBuyBtn.props.onClick(Screens.Refs.shopBuyBtn)
        Screens.Refs.shopRefreshBtn.props.onClick(Screens.Refs.shopRefreshBtn)
        renderAll()
        Screens.OpenBagModal("shop_delete")
        renderAll()
        if Screens.Refs and Screens.Refs.bagOverlay then Screens.Refs.bagOverlay:Hide() end
        Game.LeaveShop()
        Game.wave = 7; Game.state = "prep"; Game.absorbDonor = nil
        Game.battle.fields = {}
        renderAll()
        Game.wave = Config.RUN_WAVES
        Game.state = "battle"; Game.battle.active = true; Game.battle.queue = {}; Game.battle.queueIdx = 1; Game.battle.enemies = {}
        Game.Update(0.05)
        Screens.OnState()
        Screens.OpenSettings()
        Screens.OpenGuide("rules")
        Screens.OpenGuide("combos")
        Screens.OpenGuide("coins")
        Screens.OpenUpdateNotes()
        Game.dirty = true
        Screens.Refresh(0.016)
        assert(Stubs.created == created, "widgets created during modal open or Refresh")
    end)
end

-- 1) 无贴图回退路径
Stubs.mockImages = false
Assets.ResetCache()
runSuite("fallback")

-- 2) 正式贴图路径
Stubs.mockImages = true
Assets.ResetCache()
runSuite("textured")

realPrint(string.format("test_render: %d passed, %d failed (nvg calls: %d)", pass, fail, Stubs.calls))
if fail > 0 then os.exit(1) end
