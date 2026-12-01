-- Views.lua
-- 自定义 UI 控件：由 Yoga 负责摆位，Render(nvg) 里用 Art 程序化绘制。
--   BattleView  上半屏战场
--   TrayView    下半屏骰盘（点击即掷骰）
--   Icon        图标 / 勋章（props.kind, props.medal, props.selected）
--   ComboGlyph  组合示意（props.combo）
-- 控件只「读」Game 的状态并绘制，不在 Render 里改数据、不建控件、不拼字符串。

local UI = require("urhox-libs/UI")
local Config = require("game/Config")
local Art = require("game/Art")
local Game = require("game/Game")
local Battle = require("game/Battle")
local Tray = require("game/Tray")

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
                Art.DrawFace(nvg, "gold", x, y, 6 * s, k)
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

    nvgSave(nvg)
    nvgScissor(nvg, l.x, l.y, l.w, l.h)
    Art.DrawField(nvg, ox, oy, sx, sy, W, H, t, b.wallHp / b.wallMax)
    drawParticles(nvg, b, ox, oy, sx, sy, s, true)

    -- 地面敌人 → 前排 → 后排 → 飞行敌人（简易前后遮挡）
    for _, e in ipairs(b.enemies) do
        if not e.flying then Art.DrawEnemy(nvg, e, ox + e.x * sx, oy + e.y * sy, s, t) end
    end
    for pass = 1, 2 do
        local row = pass == 1 and "front" or "back"
        for _, u in ipairs(b.units) do
            if u.row == row then
                Art.DrawUnit(nvg, u, ox + u.x * sx, oy + u.y * sy, s, t, b.rally[u.type] > 0)
            end
        end
    end
    for _, e in ipairs(b.enemies) do
        if e.flying then Art.DrawEnemy(nvg, e, ox + e.x * sx, oy + e.y * sy, s, t) end
    end

    -- 弹道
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

    -- 顶部：本波进度条（剩余敌人）
    local total = b.spawnTotal > 0 and b.spawnTotal or 1
    local k = 1 - b.killed / total
    Art.HpBar(nvg, l.x + l.w / 2, l.y + 8, l.w * 0.5, 6, k, Config.PAL.doom)
    -- Boss 血条
    if b.boss and not b.boss.dead then
        local by = l.y + 26
        Art.HpBar(nvg, l.x + l.w / 2, by, l.w * 0.7, 10, b.boss.hp / b.boss.maxHp, Config.PAL.bad)
        Art.Text(nvg, l.x + l.w / 2, by + 20, Config.ENEMIES.boss.name, 13, Config.PAL.text, 1)
    end

    -- 全屏闪光（召唤大招 / 城墙受击）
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

local HINT = "点骰盘 · 掷骰"

function TrayView:Init(props)
    props = props or {}
    UI.Widget.Init(self, props)
end

function TrayView:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local tray = Game.tray
    if not tray then return end
    local t = Game.clock or 0
    local sx, sy = l.w / Tray.W, l.h / Tray.H
    local s = min(sx, sy)
    local m = Tray.MARGIN * s
    Art.DrawTray(nvg, l.x, l.y, l.w, l.h, m)

    nvgSave(nvg)
    nvgScissor(nvg, l.x + m, l.y + m, l.w - m * 2, l.h - m * 2)

    -- 转运槽：左上角 3 片四叶草
    local full = Game.luck >= Config.LUCK_MAX
    for i = 1, Config.LUCK_MAX do
        local a = full and (0.75 + 0.25 * sin(t * 8)) or 1
        Art.Clover(nvg, l.x + m + 14 * s + (i - 1) * 20 * s, l.y + m + 13 * s, 7 * s, i <= Game.luck, a)
    end

    if tray.count == 0 then
        local a = 0.55 + 0.45 * sin(t * 4)
        Art.Text(nvg, l.x + l.w / 2, l.y + l.h / 2 + 22 * s, HINT, 16 * s, Config.PAL.text, a)
    end

    for i = 1, tray.count do
        local d = tray.dice[i]
        local pop = 1
        if d.settled and d.settleT < 0.2 then pop = 1 + 0.15 * sin(d.settleT / 0.2 * math.pi) end
        Art.DrawDie(nvg, l.x + d.x * sx, l.y + d.y * sy, Tray.DIE * s, d.a, d.shown, d.glow, d.glowT, pop)
    end

    -- 组合横幅
    local bn = tray.banner
    if bn and bn.t < 1.8 then
        local sc = bn.t < 0.18 and (bn.t / 0.18) * 1.12 or (bn.t < 0.3 and 1.12 - (bn.t - 0.18) / 0.12 * 0.12 or 1)
        local a = bn.t > 1.4 and (1.8 - bn.t) / 0.4 or 1
        Art.Banner(nvg, l.x + l.w / 2, l.y + m + 24 * s, 150 * s, 34 * s, bn.text, bn.color, sc, a)
    end

    -- 投掷回复进度（底边细条）
    if Game.charges < Game.chargeMax and Game.state == "play" then
        Art.HpBar(nvg, l.x + l.w / 2, l.y + l.h - m - 8 * s, l.w * 0.4, 4 * s, Game.chargeT / Game.chargeTime, Config.PAL.luck)
    end
    nvgRestore(nvg)
end

---------------------------------------------------------------------------
-- Icon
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
    if p.medal then
        Art.Medal(nvg, cx, cy, r * 0.9, p.kind, p.selected, Game.clock or 0)
    else
        Art.DrawIcon(nvg, p.kind, cx, cy, r * 0.9)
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

return Views
