-- tests/test_render.lua  —  渲染冒烟测试（严格 NanoVG 桩 + Art.STRICT）
-- 把所有 Render 路径按「待机态 / 激活态 / 极值态」各跑一遍：nil 颜色、NaN 坐标、越界颜色、
-- Save/Restore 不配对、非字符串文本都会直接报错。
-- 运行（仓库根目录）：lua5.4 tests/test_render.lua
package.path = "scripts/?.lua;tests/?.lua;" .. package.path
local Stubs = require("stubs")
local realPrint = print
print = function() end
local Config = require("game/Config")
local Art = require("game/Art")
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
local root = Screens.Build()
local NVG = {}   -- 任意非 nil 的 ctx

local function place(w, x, y, ww, hh) w.layout = { x = x, y = y, w = ww, h = hh } end
local battleView = Views.BattleView {}
local trayView = Views.TrayView {}
place(battleView, 0, 44, 390, 484)
place(trayView, 8, 536, 374, 236)

local function renderAll()
    battleView:Render(NVG)
    trayView:Render(NVG)
    -- 控件树里所有自定义控件（图标/组合示意）也渲染一遍
    Stubs.Walk(root, function(w)
        if w.Render and w ~= root and getmetatable(w) and getmetatable(w).__name ~= "Panel" then
            local mt = getmetatable(w)
            if mt.__name == "Icon" or mt.__name == "ComboGlyph" then
                w.layout = { x = 10, y = 10, w = 60, h = 60 }
                w:Render(NVG)
            end
        end
    end)
end

-- 待机态
try("idle", function() renderAll() end)

-- 激活态：每个抛掷阶段都渲染
try("throw all phases", function()
    for _ = 1, 3 do
        assert(Game.Throw(), "throw refused")
        for _ = 1, 60 * 5 do
            Game.Update(1 / 60)
            renderAll()
        end
    end
end)
try("battle", function()
    Game.state = "prep"; Game.throwsLeft = 0; Game.resolveT = -1
    Game.wave = 5; Game.battle.wave = 5
    assert(Game.StartBattle(), "start refused")
    for i = 1, 30 * 30 do
        Game.Update(1 / 30)
        if i % 3 == 0 then renderAll() end
    end
end)

-- 极值态：满场 3★、城墙 1、金币极大、特殊骰与全部硬币、所有组合示意
try("extreme", function()
    Game.Reset()
    local b = Game.battle
    for _, t in ipairs({ "sword", "shield", "mage", "bow" }) do
        for _ = 1, 9 do b:Summon(t, 1, "C") end
    end
    b.wallHp = 1
    Game.gold = 123456789
    Game.luck = Config.LUCK_MAX
    Game.dirty = true
    Screens.Refresh()
    local hand = {}
    for k in pairs(Config.COINS) do hand[#hand + 1] = { kind = "coin", type = k } end
    hand[#hand + 1] = { kind = "die", type = "gold" }
    hand[#hand + 1] = { kind = "card", rank = "W", suit = "D" }
    local Combo = require("game/Combo")
    local orig = Combo.Grab
    Combo.Grab = function() return hand end
    Game.Throw()
    Combo.Grab = orig
    for _ = 1, 60 * 5 do Game.Update(1 / 60); renderAll() end
    for _, key in ipairs(Config.COMBO_ORDER) do Art.ComboGlyph(NVG, key, 0, 0, 80, 54) end
    for _, u in ipairs(b.units) do u.hp = u.maxHp * 0.3; u.flash = 0.1 end
    renderAll()
end)

-- UI 刷新不重建控件
try("refresh does not rebuild", function()
    local created = Stubs.created
    for _ = 1, 50 do Game.dirty = true; Screens.Refresh() end
    assert(Stubs.created == created, "widgets created during Refresh")
end)

realPrint(string.format("test_render: %d passed, %d failed (nvg calls: %d)", pass, fail, Stubs.calls))
if fail > 0 then os.exit(1) end
