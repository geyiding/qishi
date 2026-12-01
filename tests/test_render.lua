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
                or name == "MiniCard" or name == "MiniDie" or name == "SuitIcon" or name == "TutorialSpotlight" then
                w.layout = name == "TutorialSpotlight" and { x = 0, y = 0, w = 390, h = 844 } or { x = 10, y = 10, w = 80, h = 64 }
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

    try(prefix .. " battle + thunder + shield + boss", function()
        Game.state = "prep"; Game.throwsLeft = 0; Game.resolveT = -1
        Game.wave = 5; Game.battle.wave = 5
        Game.battle.waveShield = 1
        Game.battle.waveThunder = 1
        Game.battle:Summon("sword", 3, "S")
        Game.battle:Summon("shield", 2, "H")
        Game.battle:Summon("mage", 3, "C")
        Game.battle:Summon("bow", 3, "D")
        assert(Game.StartBattle(), "start refused")
        for i = 1, 30 * 20 do
            Game.Update(1 / 30)
            if i % 3 == 0 then renderAll() end
        end
    end)

    try(prefix .. " all modals + refresh no widget allocation", function()
        local created = Stubs.created
        Screens.OpenBagModal("prep")
        Screens.OpenCombos()
        Screens.OpenCodex()
        Screens.SetCodexTab("skins")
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
