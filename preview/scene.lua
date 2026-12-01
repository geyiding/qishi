-- preview/scene.lua
-- 离线预览场景：用真实的 Game / Tray / Battle / Views / Art 代码跑一段「抓一把 → 落桌 → 结算 → 开战」，
-- 每帧把 NanoVG 调用录下来交给浏览器回放。布局按 390×844 竖屏手工摆放（与 Screens.lua 的结构一致）。

package.path = "scripts/?.lua;tests/?.lua;preview/?.lua;" .. package.path
require("stubs")                       -- UI 桩
local Rec = require("recorder")        -- 覆盖 nvg* 为录制版
local Config = require("game/Config")
local Combo = require("game/Combo")
local Game = require("game/Game")
local Views = require("game/Views")

local S = {}
local SW, SH = 390, 844
local BOTTOM_H = 8 + 236 + 8 + 52 + 12
local L = {
    hud = { x = 0, y = 0, w = SW, h = 44 },
    battle = { x = 0, y = 44, w = SW, h = SH - 44 - BOTTOM_H },
    bottom = { x = 0, y = SH - BOTTOM_H, w = SW, h = BOTTOM_H },
    tray = { x = 8, y = SH - BOTTOM_H + 8, w = SW - 16, h = 236 },
}
local btnY = L.tray.y + L.tray.h + 8
local bw = (SW - 16 - 20) / 4
L.btnCombo = { x = 8, y = btnY, w = bw, h = 52 }
L.btnRaise = { x = 8 + bw + 10, y = btnY, w = bw, h = 52 }
L.btnThrow = { x = 8 + bw * 2 + 20, y = btnY, w = bw * 2, h = 52 }

local widgets = {}
local function place(w, r) w.layout = { x = r.x, y = r.y, w = r.w, h = r.h }; return w end

function S.Setup(mode)
    math.randomseed(11)
    Views.Init()
    Game.Init()
    widgets.battle = place(Views.BattleView {}, L.battle)
    widgets.tray = place(Views.TrayView {}, L.tray)
    widgets.icons = {
        place(Views.Icon { kind = "flag" }, { x = 12, y = 11, w = 22, h = 22 }),
        place(Views.Icon { kind = "heart" }, { x = 84, y = 11, w = 22, h = 22 }),
        place(Views.Icon { kind = "coin" }, { x = 172, y = 11, w = 22, h = 22 }),
    }
    -- 场上先放几枚棋子（模拟第 3 波备战）
    Game.wave = 3
    Game.battle.wave = 3
    Game.gold = 46
    local b = Game.battle
    b:Summon("shield", 2, "D"); b:Summon("sword", 1, "S"); b:Summon("sword", 1, "H")
    b:Summon("mage", 1, "C"); b:Summon("bow", 2, "S")
    for _, u in ipairs(b.units) do u.summonT = 5 end
    for _, p in ipairs(b.particles) do p.active = false end
    for _, f in ipairs(b.floaters) do f.active = false end
    Game.throwsLeft = 2
    print("[preview] setup done")
end

--- 丢一把固定的展示手牌（K♦ J♠ Q♥ + 3 骰 + 赌徒币），骰子保底出对子
function S.Throw()
    local hand = {
        { kind = "card", rank = "K", suit = "D" },
        { kind = "die", type = "normal" },
        { kind = "card", rank = "J", suit = "S" },
        { kind = "coin", type = "gambler" },
        { kind = "die", type = "normal" },
        { kind = "card", rank = "Q", suit = "H" },
        { kind = "die", type = "normal" },
    }
    local orig = Combo.Grab
    Combo.Grab = function() return hand end
    Game.Throw()
    Combo.Grab = orig
    local rig = { 5, 5, 2 }
    local k = 0
    for i = 1, Game.tray.count do
        local o = Game.tray.items[i]
        if o.kind == "coin" then o.heads = true end
        if o.kind == "die" then k = k + 1; o.rigTo = rig[k] end
    end
end

function S.StartBattle(wave)
    Game.wave = wave
    Game.battle.wave = wave
    Game.throwsLeft = 0
    Game.resolveT = -1
    Game.StartBattle()
end

function S.Step(dt) Game.Update(dt) end

local function q(s) return '"' .. s .. '"' end

function S.Frame()
    Rec.Begin()
    widgets.battle:Render(0)
    widgets.tray:Render(0)
    for _, ic in ipairs(widgets.icons) do ic:Render(0) end
    -- 主按钮文字（与 Screens.Refresh 同逻辑）
    local mode, n = Game.state, Game.throwsLeft
    local throwText, throwDis
    if mode == "prep" and n > 0 then throwText, throwDis = "抓一把×" .. n, not Game.CanThrow()
    elseif mode == "prep" then throwText, throwDis = "开战", not Game.CanStartBattle()
    else throwText, throwDis = "战斗中", true end
    local b = Game.battle
    local chrome = string.format(
        '{"layout":{"bottomY":%d,"btnY":%d,"bw":%.2f},"hud":[%s,%s,%s],"btn":[[%s,%s],[%s,%s],[%s,%s]]}',
        L.bottom.y, btnY, bw,
        q(tostring(Game.wave)), q(b.wallHp .. "/" .. b.wallMax), q(tostring(Game.gold)),
        q("组合"), "false", q("加注·" .. Game.RaiseCost()), tostring(not Game.CanRaise()), q(throwText), tostring(throwDis))
    return '{"ops":' .. Rec.Json() .. ',"chrome":' .. chrome .. "}"
end

return S
