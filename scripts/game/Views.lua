-- Views.lua
-- 自定义 UI 控件：由 Yoga 负责摆位，Render(nvg) 里调用 Art/TableArt 绘制。

local UI = require("urhox-libs/UI")
local Config = require("game/Config")
local Art = require("game/Art")
local Game = require("game/Game")
local Battle = require("game/Battle")
local Tray = require("game/Tray")
local TableArt = require("game/TableArt")
local Assets = require("game/Assets")

local Views = {}
local min, sin = math.min, math.sin

function Views.Init()
    Art.FONT = UI.Theme.FontFace("sans", "normal")
    Art.FONT_BOLD = UI.Theme.FontFace("sans", "bold")
    print("[Views] fonts:", tostring(Art.FONT), tostring(Art.FONT_BOLD))
end

---------------------------------------------------------------------------
-- BattleView
---------------------------------------------------------------------------
local BattleView = UI.Widget:Extend("BattleView")
local PREP_TEXT = "备战 · 抓一把召唤棋子"
Views.BattleView = BattleView

function BattleView:Init(props)
    props = props or {}
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
end

local function drawParticles(nvg, b, ox, oy, sx, sy, s, wantPillar)
    for _, p in ipairs(b.particles) do
        if p.active and ((p.kind == "pillar") == wantPillar) then
            local k = p.life / p.max
            local x, y = ox + p.x * sx, oy + p.y * sy
            if p.kind == "spark" then
                nvgBeginPath(nvg); nvgCircle(nvg, x, y, p.size * s * (0.5 + k * 0.5))
                nvgFillColor(nvg, Art.col(p.color, k)); nvgFill(nvg)
            elseif p.kind == "coin" then
                Art.DrawIcon(nvg, "coin", x, y, 7 * s, k)
            elseif p.kind == "ring" then
                nvgBeginPath(nvg); nvgCircle(nvg, x, y, p.size * s * (1.2 - k * 0.7))
                nvgStrokeColor(nvg, Art.col(p.color, k)); nvgStrokeWidth(nvg, 3 * s * k + 1); nvgStroke(nvg)
            elseif p.kind == "slash" then
                nvgBeginPath(nvg)
                nvgArc(nvg, x, y, p.size * s, -2.4 + (1 - k) * 0.8, -0.6 + (1 - k) * 0.8, NVG_CW)
                nvgStrokeColor(nvg, Art.mixWhite(p.color, 0.6, k)); nvgStrokeWidth(nvg, 4 * s * k + 1); nvgStroke(nvg)
            elseif p.kind == "pillar" then
                local w = p.size * s
                nvgBeginPath(nvg); nvgRect(nvg, x - w / 2, oy, w, y - oy)
                nvgFillPaint(nvg, nvgLinearGradient(nvg, x, oy, x, y, Art.col(p.color, 0), Art.mixWhite(p.color, 0.5, 0.75 * k)))
                nvgFill(nvg)
            elseif p.kind == "lightning" then
                nvgBeginPath(nvg)
                nvgMoveTo(nvg, x - 6 * s, oy)
                nvgLineTo(nvg, x + 8 * s, (oy + y) * 0.35)
                nvgLineTo(nvg, x - 7 * s, (oy + y) * 0.65)
                nvgLineTo(nvg, x, y)
                nvgStrokeColor(nvg, Art.col(Config.PAL.luck, k)); nvgStrokeWidth(nvg, 5 * s * k + 1); nvgStroke(nvg)
                nvgStrokeColor(nvg, nvgRGBA(255, 255, 240, math.floor(255 * k))); nvgStrokeWidth(nvg, 2 * s); nvgStroke(nvg)
            end
        end
    end
end

function BattleView:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local b = Game.battle
    if not b then return end
    local W, H = Battle.W, Battle.H
    local sx, sy = l.w / W, l.h / H
    local s = min(sx, sy)
    local t = Game.clock or 0
    local ox, oy = l.x, l.y
    if b.shake > 0 then
        ox = ox + sin(t * 90) * 5 * b.shake
        oy = oy + sin(t * 77) * 3 * b.shake
    end
    local skinId = Game.meta and Game.meta.activeSkin

    nvgSave(nvg)
    nvgScissor(nvg, l.x, l.y, l.w, l.h)
    Art.DrawField(nvg, ox, oy, sx, sy, W, H, t, b.wallHp / b.wallMax)
    drawParticles(nvg, b, ox, oy, sx, sy, s, true)

    for _, e in ipairs(b.enemies) do
        if not e.flying then Art.DrawEnemy(nvg, e, ox + e.x * sx, oy + e.y * sy, s, t) end
    end
    for pass = 1, 2 do
        local row = pass == 1 and "front" or "back"
        for _, u in ipairs(b.units) do
            if u.row == row then
                Art.DrawUnit(nvg, u, ox + u.x * sx, oy + u.y * sy, s, t, b.waveSpd > 1 or b.waveAtk > 1, skinId)
            end
        end
    end
    for _, e in ipairs(b.enemies) do
        if e.flying then Art.DrawEnemy(nvg, e, ox + e.x * sx, oy + e.y * sy, s, t) end
    end

    for _, p in ipairs(b.projectiles) do
        if p.active then
            local x, y = ox + p.x * sx, oy + p.y * sy
            if p.kind == "arrow" then
                local dx, dy = p.tx - p.x, p.ty - p.y
                local d = math.sqrt(dx * dx + dy * dy) + 0.001
                local tx, ty = x - dx / d * 12 * s, y - dy / d * 12 * s
                nvgBeginPath(nvg); nvgMoveTo(nvg, tx, ty); nvgLineTo(nvg, x, y)
                nvgStrokeColor(nvg, nvgRGBA(110, 70, 40, 255)); nvgStrokeWidth(nvg, 2 * s); nvgStroke(nvg)
                nvgBeginPath(nvg); nvgCircle(nvg, x, y, 2.2 * s)
                nvgFillColor(nvg, nvgRGBA(230, 230, 240, 255)); nvgFill(nvg)
            else
                local c = Config.FACES.mage.color
                nvgBeginPath(nvg); nvgCircle(nvg, x, y, 10 * s)
                nvgFillPaint(nvg, nvgRadialGradient(nvg, x, y, 2 * s, 10 * s, Art.mixWhite(c, 0.6, 1), Art.col(c, 0)))
                nvgFill(nvg)
            end
        end
    end

    drawParticles(nvg, b, ox, oy, sx, sy, s, false)

    for _, f in ipairs(b.floaters) do
        if f.active then
            local k = f.life / f.max
            Art.Text(nvg, ox + f.x * sx, oy + f.y * sy, f.text, f.size * s * (k > 0.8 and 1 + (k - 0.8) * 2 or 1), f.color, min(1, k * 2))
        end
    end

    if b.active then
        local total = b.spawnTotal > 0 and b.spawnTotal or 1
        local k = 1 - b.killed / total
        Art.HpBar(nvg, l.x + l.w / 2, l.y + 8, l.w * 0.5, 6, k, Config.PAL.doom)
    elseif Game.state == "prep" then
        Art.Text(nvg, l.x + l.w / 2, l.y + 18, PREP_TEXT, 15, Config.PAL.luck, 0.75 + 0.25 * sin(t * 3))
    end
    if b.boss and not b.boss.dead then
        local by = l.y + 26
        Art.HpBar(nvg, l.x + l.w / 2, by, l.w * 0.7, 10, b.boss.hp / b.boss.maxHp, Config.PAL.bad)
        Art.Text(nvg, l.x + l.w / 2, by + 20, Config.ENEMIES.boss.name, 13, Config.PAL.text, 1)
    end

    if Game.tray then TableArt.DrawBanner(nvg, Game.tray, l.x + l.w / 2, l.y + l.h * 0.4, s) end

    if b.flash > 0 then
        nvgBeginPath(nvg); nvgRect(nvg, l.x, l.y, l.w, l.h)
        nvgFillColor(nvg, Art.col(b.flashColor, min(0.45, b.flash))); nvgFill(nvg)
    end
    nvgRestore(nvg)
end

---------------------------------------------------------------------------
-- TrayView
---------------------------------------------------------------------------
local TrayView = UI.Widget:Extend("TrayView")
Views.TrayView = TrayView

local HINT = "点牌桌 · 抓一把"
local START_TEXT = "开战！"
local FIGHT_TEXT = "战斗中…"

function TrayView:Init(props)
    props = props or {}
    UI.Widget.Init(self, props)
end

function TrayView:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local tray = Game.tray
    if not tray then return end
    local t = Game.clock or 0
    if l.w > 0 and l.h > 0 then Tray.SetAspect(l.h / l.w) end
    local VW, VH = Tray.VIEW_W, Tray.VIEW_H
    local s = l.w / VW
    local ox = l.x
    local oy = l.y + (l.h - VH * s) / 2

    nvgSave(nvg)
    nvgScissor(nvg, l.x, l.y, l.w, l.h)
    nvgTranslate(nvg, ox, oy)
    nvgScale(nvg, s, s)
    TableArt.Draw(nvg, tray, t, Game.RESOLVE_AT)

    local full = Game.luck >= Config.LUCK_MAX
    for i = 1, Config.LUCK_MAX do
        local a = full and (0.75 + 0.25 * sin(t * 8)) or 1
        Art.Clover(nvg, 24 + (i - 1) * 18, 24, 6.5, i <= Game.luck, a)
    end

    if Game.state == "prep" then
        if tray.count == 0 and not tray.rolling then
            Art.Text(nvg, VW / 2, VH * 0.55, HINT, 17, Config.PAL.text, 0.55 + 0.45 * sin(t * 4))
        end
        if Game.autoStartT > 0 then
            local k = 1 + 0.08 * sin(t * 10)
            nvgSave(nvg); nvgTranslate(nvg, VW / 2, VH * 0.5); nvgScale(nvg, k, k)
            Art.Text(nvg, 0, 0, START_TEXT, 30, Config.PAL.luck, 1)
            nvgRestore(nvg)
        end
    elseif Game.state == "battle" then
        nvgBeginPath(nvg); nvgRect(nvg, 0, 0, VW, VH)
        nvgFillColor(nvg, nvgRGBA(10, 6, 16, 90)); nvgFill(nvg)
        Art.Text(nvg, VW / 2, VH * 0.5, FIGHT_TEXT, 16, Config.PAL.textDim, 0.8)
    end
    nvgRestore(nvg)
end

---------------------------------------------------------------------------
-- Icon（支持锁态与纯贴图/程序化回退）
---------------------------------------------------------------------------
local Icon = UI.Widget:Extend("Icon")
Views.Icon = Icon

function Icon:Init(props)
    props = props or {}
    if props.size then
        props.width = props.width or props.size
        props.height = props.height or props.size
    end
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
end

function Icon:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local p = self.props
    local cx, cy = l.x + l.w / 2, l.y + l.h / 2
    local r = min(l.w, l.h) / 2
    local a = p.dimmed and 0.42 or 1
    if p.medal then
        Art.Medal(nvg, cx, cy, r * 0.92, p.kind, p.selected, Game.clock or 0)
    else
        Art.DrawIcon(nvg, p.kind, cx, cy, r * 0.92, a)
    end
end

---------------------------------------------------------------------------
-- ComboGlyph
---------------------------------------------------------------------------
local ComboGlyph = UI.Widget:Extend("ComboGlyph")
Views.ComboGlyph = ComboGlyph

function ComboGlyph:Init(props)
    props = props or {}
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
end

function ComboGlyph:Render(nvg)
    local l = self:GetAbsoluteLayout()
    Art.ComboGlyph(nvg, self.props.combo, l.x, l.y, l.w, l.h)
end

---------------------------------------------------------------------------
-- RedDot（未读角标，用于设置与更新公告按钮）
---------------------------------------------------------------------------
local RedDot = UI.Widget:Extend("RedDot")
Views.RedDot = RedDot

function RedDot:Init(props)
    props = props or {}
    props.width = props.width or 14
    props.height = props.height or 14
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
end

function RedDot:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local cx, cy = l.x + l.w / 2, l.y + l.h / 2
    local r = min(l.w, l.h) / 2
    nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, r)
    nvgFillColor(nvg, nvgRGBA(232, 54, 54, 255)); nvgFill(nvg)
    nvgStrokeColor(nvg, nvgRGBA(255, 245, 225, 255)); nvgStrokeWidth(nvg, 1.5); nvgStroke(nvg)
    Art.Text(nvg, cx, cy, "!", r * 1.1, Config.PAL.text, 1)
end

---------------------------------------------------------------------------
-- NineSliceFrame（辅助框体装饰，优先 9-slice 贴图，无图时四层程序化铆钉框）
---------------------------------------------------------------------------
local NineSliceFrame = UI.Widget:Extend("NineSliceFrame")
Views.NineSliceFrame = NineSliceFrame

function NineSliceFrame:Init(props)
    props = props or {}
    props.position = "absolute"
    props.top = 0
    props.left = 0
    props.width = "100%"
    props.height = "100%"
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
end

function NineSliceFrame:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 2 or l.h <= 2 then return end
    local p = self.props
    local key = p.variant or "ui_panel"
    local slice = p.slice or { 22, 22, 22, 22 }
    if Assets.DrawNineSlice(nvg, key, l.x, l.y, l.w, l.h, slice, slice, p.alpha or 1) then
        return
    end
    -- 程序化四层立体描边兜底
    local rad = p.radius or 12
    local bg = (key == "ui_cell_selected") and { 52, 34, 40, 255 }
        or (key == "ui_cell") and { 38, 26, 32, 255 }
        or (key == "ui_pill") and { 36, 24, 44, 235 }
        or { 58, 40, 34, 255 }
    local rim = (key == "ui_cell_selected") and Config.PAL.luck or Config.PAL.brass
    nvgBeginPath(nvg); nvgRoundedRect(nvg, l.x, l.y, l.w, l.h, rad)
    nvgFillColor(nvg, Art.col(bg, p.alpha or 1)); nvgFill(nvg)
    nvgStrokeColor(nvg, Art.col(rim, p.alpha or 1)); nvgStrokeWidth(nvg, key == "ui_cell_selected" and 2.5 or 1.5); nvgStroke(nvg)
end

---------------------------------------------------------------------------
-- MiniCard / MiniDie / SuitIcon（用于教学气泡与图文指南视觉卡片）
---------------------------------------------------------------------------
local MiniCard = UI.Widget:Extend("MiniCard")
Views.MiniCard = MiniCard

function MiniCard:Init(props)
    props = props or {}
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
end

function MiniCard:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 2 or l.h <= 2 then return end
    local p = self.props
    local w = min(l.w * 0.9, l.h / 1.45)
    Art.MiniCard(nvg, l.x + l.w * 0.5, l.y + l.h * 0.5, w, p.rank or "J", p.suit or "S", p.tilt or 0)
end

local MiniDie = UI.Widget:Extend("MiniDie")
Views.MiniDie = MiniDie

function MiniDie:Init(props)
    props = props or {}
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
end

function MiniDie:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 2 or l.h <= 2 then return end
    local p = self.props
    local s = min(l.w, l.h) * 0.86
    Art.MiniDie(nvg, l.x + l.w * 0.5, l.y + l.h * 0.5, s, p.val or 6, p.tilt or 0)
end

local SuitIcon = UI.Widget:Extend("SuitIcon")
Views.SuitIcon = SuitIcon

function SuitIcon:Init(props)
    props = props or {}
    if props.size then
        props.width = props.width or props.size
        props.height = props.height or props.size
    end
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
end

function SuitIcon:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 2 or l.h <= 2 then return end
    Art.Suit(nvg, self.props.suit or "S", l.x + l.w * 0.5, l.y + l.h * 0.5, min(l.w, l.h) * 0.44, 1)
end

---------------------------------------------------------------------------
-- TutorialSpotlight（挖空高亮区域 + 金色呼吸边框 + 指引箭头）
---------------------------------------------------------------------------
local TutorialSpotlight = UI.Widget:Extend("TutorialSpotlight")
Views.TutorialSpotlight = TutorialSpotlight

function TutorialSpotlight:Init(props)
    props = props or {}
    props.position = "absolute"
    props.top = 0
    props.left = 0
    props.width = "100%"
    props.height = "100%"
    if not props.onClick then
        props.onClick = function(_, e)
            if self.props.hideScrim then return end
            local hole = self.props.getHole and self.props.getHole() or nil
            if hole and e and e.x and e.y then
                if e.x >= hole.x and e.x <= hole.x + hole.w and e.y >= hole.y and e.y <= hole.y + hole.h then
                    if self.props.onHoleClick then self.props.onHoleClick() end
                    return
                end
            end
            self.pulseT = 0.45
        end
    end
    UI.Widget.Init(self, props)
    self.pulseT = 0
end

function TutorialSpotlight:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 0 or l.h <= 0 then return end
    local p = self.props
    if p.hideScrim then return end
    local hole = p.getHole and p.getHole() or nil
    local dimA = 148
    if self.pulseT and self.pulseT > 0 then
        self.pulseT = math.max(0, self.pulseT - 0.016)
    end

    nvgSave(nvg)
    if hole and hole.w > 4 and hole.h > 4 then
        local hx = math.max(l.x, hole.x)
        local hy = math.max(l.y, hole.y)
        local hw = math.min(l.x + l.w - hx, hole.w)
        local hh = math.min(l.y + l.h - hy, hole.h)
        nvgFillColor(nvg, nvgRGBA(10, 6, 18, dimA))
        if hy > l.y then
            nvgBeginPath(nvg); nvgRect(nvg, l.x, l.y, l.w, hy - l.y); nvgFill(nvg)
        end
        if hy + hh < l.y + l.h then
            nvgBeginPath(nvg); nvgRect(nvg, l.x, hy + hh, l.w, (l.y + l.h) - (hy + hh)); nvgFill(nvg)
        end
        if hx > l.x then
            nvgBeginPath(nvg); nvgRect(nvg, l.x, hy, hx - l.x, hh); nvgFill(nvg)
        end
        if hx + hw < l.x + l.w then
            nvgBeginPath(nvg); nvgRect(nvg, hx + hw, hy, (l.x + l.w) - (hx + hw), hh); nvgFill(nvg)
        end

        local t = Game.clock or 0
        local boost = (self.pulseT or 0) > 0 and 0.35 or 0
        local pulse = 0.65 + 0.35 * sin(t * 5) + boost
        nvgBeginPath(nvg); nvgRoundedRect(nvg, hx - 4, hy - 4, hw + 8, hh + 8, 14)
        nvgStrokeColor(nvg, nvgRGBA(255, 208, 72, math.floor(math.min(1, pulse) * 145)))
        nvgStrokeWidth(nvg, 7); nvgStroke(nvg)
        nvgBeginPath(nvg); nvgRoundedRect(nvg, hx - 1, hy - 1, hw + 2, hh + 2, 12)
        nvgStrokeColor(nvg, nvgRGBA(255, 232, 128, 255))
        nvgStrokeWidth(nvg, 2.5); nvgStroke(nvg)

        if p.showArrow ~= false then
            local ax = hx + hw * 0.5
            local bob = sin(t * 6) * 4
            local ay = hy - 12 + bob
            if hy < l.y + 40 then
                ay = hy + hh + 12 - bob
                nvgBeginPath(nvg)
                nvgMoveTo(nvg, ax, ay - 9); nvgLineTo(nvg, ax - 10, ay + 5); nvgLineTo(nvg, ax + 10, ay + 5)
            else
                nvgBeginPath(nvg)
                nvgMoveTo(nvg, ax, ay + 9); nvgLineTo(nvg, ax - 10, ay - 5); nvgLineTo(nvg, ax + 10, ay - 5)
            end
            nvgClosePath(nvg)
            nvgFillColor(nvg, nvgRGBA(255, 214, 78, 255)); nvgFill(nvg)
            nvgStrokeColor(nvg, nvgRGBA(46, 30, 22, 255)); nvgStrokeWidth(nvg, 1.5); nvgStroke(nvg)
        end
    else
        nvgBeginPath(nvg); nvgRect(nvg, l.x, l.y, l.w, l.h)
        nvgFillColor(nvg, nvgRGBA(10, 6, 18, dimA)); nvgFill(nvg)
    end
    nvgRestore(nvg)
end

---------------------------------------------------------------------------
-- ImageBackdrop（直接走 Assets.DrawCover / Draw，Web VFS 下无需 cache:Exists 预判）
---------------------------------------------------------------------------
local ImageBackdrop = UI.Widget:Extend("ImageBackdrop")
Views.ImageBackdrop = ImageBackdrop

function ImageBackdrop:Init(props)
    props = props or {}
    if props.position == nil then props.position = "absolute" end
    if props.top == nil then props.top = 0 end
    if props.left == nil then props.left = 0 end
    if props.width == nil then props.width = "100%" end
    if props.height == nil then props.height = "100%" end
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
end

function ImageBackdrop:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 1 or l.h <= 1 then return end
    local p = self.props
    local a = p.alpha or 1
    local ok = false
    if p.fit == "cover" then
        ok = Assets.DrawCover(nvg, p.key, l.x, l.y, l.w, l.h, a)
    else
        ok = Assets.Draw(nvg, p.key, l.x, l.y, l.w, l.h, a, p.radius)
    end
    if not ok and p.fallbackColor then
        nvgBeginPath(nvg)
        if p.radius and p.radius > 0 then
            nvgRoundedRect(nvg, l.x, l.y, l.w, l.h, p.radius)
        else
            nvgRect(nvg, l.x, l.y, l.w, l.h)
        end
        nvgFillColor(nvg, Art.col(p.fallbackColor, a))
        nvgFill(nvg)
    end
end

return Views
