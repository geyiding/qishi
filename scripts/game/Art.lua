-- Art.lua
-- 美术渲染（优先正式贴图 Assets，加载失败或无头测试时无缝回退 NanoVG 程序化绘制）。

local Config = require("game/Config")
local Assets = require("game/Assets")

local Art = {}
Art.STRICT = false
Art.FONT = "sans"
Art.FONT_BOLD = "sans"

local floor, sin, cos, pi, min, max = math.floor, math.sin, math.cos, math.pi, math.min, math.max
local PAL = Config.PAL
local FALLBACK = { 255, 0, 255, 255 }

local function clamp255(v)
    v = floor(v + 0.5)
    if v < 0 then return 0 elseif v > 255 then return 255 end
    return v
end

local function col(c, a, k)
    if c == nil then
        if Art.STRICT then error("Art.col: color is nil", 2) end
        c = FALLBACK
    end
    k = k or 1
    return nvgRGBA(clamp255(c[1] * k), clamp255(c[2] * k), clamp255(c[3] * k), clamp255((c[4] or 255) * (a or 1)))
end
Art.col = col

local function mixWhite(c, t, a)
    if c == nil then
        if Art.STRICT then error("Art.mixWhite: color is nil", 2) end
        c = FALLBACK
    end
    return nvgRGBA(clamp255(c[1] + (255 - c[1]) * t), clamp255(c[2] + (255 - c[2]) * t),
        clamp255(c[3] + (255 - c[3]) * t), clamp255((c[4] or 255) * (a or 1)))
end
Art.mixWhite = mixWhite

local function fillCircle(nvg, x, y, r, c)
    nvgBeginPath(nvg); nvgCircle(nvg, x, y, r); nvgFillColor(nvg, c); nvgFill(nvg)
end

local function starPath(nvg, cx, cy, r, inner)
    nvgBeginPath(nvg)
    for i = 0, 9 do
        local a = -pi / 2 + i * pi / 5
        local rr = (i % 2 == 0) and r or r * (inner or 0.45)
        local x, y = cx + cos(a) * rr, cy + sin(a) * rr
        if i == 0 then nvgMoveTo(nvg, x, y) else nvgLineTo(nvg, x, y) end
    end
    nvgClosePath(nvg)
end
Art.StarPath = starPath

local function softShadow(nvg, x, y, rx, ry, a)
    nvgBeginPath(nvg)
    nvgEllipse(nvg, x, y, rx, ry)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, x, y, rx * 0.3, rx, nvgRGBA(0, 0, 0, clamp255(110 * a)), nvgRGBA(0, 0, 0, 0)))
    nvgFill(nvg)
end

---------------------------------------------------------------------------
-- 文本（带描边）
---------------------------------------------------------------------------
function Art.Text(nvg, x, y, text, size, c, a, strokeC)
    nvgFontFace(nvg, Art.FONT_BOLD)
    nvgFontSize(nvg, size)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    local o = max(1, size * 0.08)
    nvgFillColor(nvg, col(strokeC or PAL.ink, a))
    nvgText(nvg, x - o, y, text); nvgText(nvg, x + o, y, text)
    nvgText(nvg, x, y - o, text); nvgText(nvg, x, y + o + o * 0.6, text)
    nvgFillColor(nvg, col(c, a))
    nvgText(nvg, x, y, text)
end

---------------------------------------------------------------------------
-- 符号（程序化兜底用）
---------------------------------------------------------------------------
function Art.DrawFace(nvg, face, cx, cy, s, a)
    a = a or 1
    local def = Config.FACES[face]
    local c = def and def.color or nil
    local dark = col(c, a, 0.6)
    nvgStrokeWidth(nvg, max(1, s * 0.09))
    if face == "sword" then
        nvgSave(nvg)
        nvgTranslate(nvg, cx, cy)
        nvgRotate(nvg, pi / 4)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, 0, -s * 1.05); nvgLineTo(nvg, s * 0.17, -s * 0.8)
        nvgLineTo(nvg, s * 0.17, s * 0.32); nvgLineTo(nvg, -s * 0.17, s * 0.32)
        nvgLineTo(nvg, -s * 0.17, -s * 0.8); nvgClosePath(nvg)
        nvgFillColor(nvg, mixWhite(c, 0.25, a)); nvgFill(nvg)
        nvgStrokeColor(nvg, dark); nvgStroke(nvg)
        nvgBeginPath(nvg); nvgRoundedRect(nvg, -s * 0.5, s * 0.3, s * 1.0, s * 0.17, s * 0.06)
        nvgFillColor(nvg, col(c, a)); nvgFill(nvg)
        nvgBeginPath(nvg); nvgRect(nvg, -s * 0.08, s * 0.45, s * 0.16, s * 0.38)
        nvgFillColor(nvg, dark); nvgFill(nvg)
        fillCircle(nvg, 0, s * 0.9, s * 0.13, col(c, a))
        nvgRestore(nvg)
    elseif face == "bow" then
        local ox = cx - s * 0.35
        nvgBeginPath(nvg); nvgArc(nvg, ox, cy, s * 0.85, -1.1, 1.1, NVG_CW)
        nvgStrokeColor(nvg, col(c, a)); nvgStrokeWidth(nvg, s * 0.2); nvgStroke(nvg)
        local ex = ox + s * 0.85 * cos(1.1)
        local ey = s * 0.85 * sin(1.1)
        nvgBeginPath(nvg); nvgMoveTo(nvg, ex, cy - ey); nvgLineTo(nvg, ex, cy + ey)
        nvgStrokeColor(nvg, dark); nvgStrokeWidth(nvg, max(1, s * 0.06)); nvgStroke(nvg)
        nvgBeginPath(nvg); nvgMoveTo(nvg, cx - s * 0.75, cy); nvgLineTo(nvg, cx + s * 0.6, cy)
        nvgStrokeColor(nvg, dark); nvgStrokeWidth(nvg, s * 0.09); nvgStroke(nvg)
        nvgBeginPath(nvg); nvgMoveTo(nvg, cx + s * 0.95, cy); nvgLineTo(nvg, cx + s * 0.55, cy - s * 0.22); nvgLineTo(nvg, cx + s * 0.55, cy + s * 0.22); nvgClosePath(nvg)
        nvgFillColor(nvg, dark); nvgFill(nvg)
    elseif face == "shield" then
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx - s * 0.72, cy - s * 0.78); nvgLineTo(nvg, cx + s * 0.72, cy - s * 0.78); nvgLineTo(nvg, cx + s * 0.72, cy - s * 0.05)
        nvgBezierTo(nvg, cx + s * 0.72, cy + s * 0.5, cx + s * 0.3, cy + s * 0.75, cx, cy + s * 0.95)
        nvgBezierTo(nvg, cx - s * 0.3, cy + s * 0.75, cx - s * 0.72, cy + s * 0.5, cx - s * 0.72, cy - s * 0.05); nvgClosePath(nvg)
        nvgFillColor(nvg, col(c, a)); nvgFill(nvg); nvgStrokeColor(nvg, dark); nvgStroke(nvg)
        nvgBeginPath(nvg); nvgRect(nvg, cx - s * 0.12, cy - s * 0.7, s * 0.24, s * 1.45); nvgFillColor(nvg, mixWhite(c, 0.6, a)); nvgFill(nvg)
        nvgBeginPath(nvg); nvgRect(nvg, cx - s * 0.64, cy - s * 0.3, s * 1.28, s * 0.22); nvgFillColor(nvg, mixWhite(c, 0.6, a)); nvgFill(nvg)
    elseif face == "mage" then
        nvgBeginPath(nvg); nvgMoveTo(nvg, cx - s * 0.6, cy + s * 0.9); nvgLineTo(nvg, cx + s * 0.15, cy - s * 0.2)
        nvgStrokeColor(nvg, nvgRGBA(120, 78, 44, clamp255(255 * a))); nvgStrokeWidth(nvg, s * 0.18); nvgStroke(nvg)
        fillCircle(nvg, cx + s * 0.3, cy - s * 0.42, s * 0.46, col(c, a))
        fillCircle(nvg, cx + s * 0.3, cy - s * 0.42, s * 0.28, mixWhite(c, 0.45, a))
        fillCircle(nvg, cx + s * 0.18, cy - s * 0.55, s * 0.1, nvgRGBA(255, 255, 255, clamp255(230 * a)))
        starPath(nvg, cx - s * 0.55, cy - s * 0.55, s * 0.22, 0.4); nvgFillColor(nvg, col(c, a)); nvgFill(nvg)
    elseif face == "gold" then
        fillCircle(nvg, cx, cy, s * 0.85, col(c, a))
        nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, s * 0.66); nvgStrokeColor(nvg, col(c, a, 0.7)); nvgStrokeWidth(nvg, s * 0.08); nvgStroke(nvg)
        nvgBeginPath(nvg); nvgRect(nvg, cx - s * 0.22, cy - s * 0.22, s * 0.44, s * 0.44); nvgFillColor(nvg, col(c, a, 0.55)); nvgFill(nvg)
        nvgBeginPath(nvg); nvgArc(nvg, cx, cy, s * 0.72, pi * 1.1, pi * 1.45, NVG_CW)
        nvgStrokeColor(nvg, nvgRGBA(255, 250, 210, clamp255(200 * a))); nvgStrokeWidth(nvg, s * 0.1); nvgStroke(nvg)
    elseif face == "star" then
        starPath(nvg, cx, cy + s * 0.05, s * 1.0, 0.46); nvgFillColor(nvg, col(c, a)); nvgFill(nvg)
        nvgStrokeColor(nvg, dark); nvgStroke(nvg)
        starPath(nvg, cx - s * 0.08, cy - s * 0.06, s * 0.42, 0.46); nvgFillColor(nvg, nvgRGBA(255, 236, 160, clamp255(230 * a))); nvgFill(nvg)
    end
end

function Art.Suit(nvg, suit, cx, cy, r, a)
    a = a or 1
    if Assets.Draw(nvg, "suit_" .. (suit or "S"), cx - r, cy - r, r * 2, r * 2, a) then
        return
    end
    local def = Config.SUITS[suit]
    local c = (def and def.red) and PAL.suitRed or PAL.suitBlack
    nvgBeginPath(nvg)
    if suit == "H" then
        nvgMoveTo(nvg, cx, cy + r * 0.9)
        nvgBezierTo(nvg, cx - r * 1.25, cy, cx - r * 0.75, cy - r * 1.0, cx, cy - r * 0.38)
        nvgBezierTo(nvg, cx + r * 0.75, cy - r * 1.0, cx + r * 1.25, cy, cx, cy + r * 0.9)
    elseif suit == "D" then
        nvgMoveTo(nvg, cx, cy - r); nvgLineTo(nvg, cx + r * 0.72, cy)
        nvgLineTo(nvg, cx, cy + r); nvgLineTo(nvg, cx - r * 0.72, cy); nvgClosePath(nvg)
    elseif suit == "S" then
        nvgMoveTo(nvg, cx, cy - r * 0.95)
        nvgBezierTo(nvg, cx + r * 1.25, cy - r * 0.05, cx + r * 0.75, cy + r * 0.85, cx, cy + r * 0.3)
        nvgBezierTo(nvg, cx - r * 0.75, cy + r * 0.85, cx - r * 1.25, cy - r * 0.05, cx, cy - r * 0.95)
        nvgMoveTo(nvg, cx, cy + r * 0.2); nvgLineTo(nvg, cx + r * 0.32, cy + r); nvgLineTo(nvg, cx - r * 0.32, cy + r); nvgClosePath(nvg)
    else
        nvgCircle(nvg, cx, cy - r * 0.45, r * 0.4)
        nvgCircle(nvg, cx - r * 0.47, cy + r * 0.12, r * 0.4)
        nvgCircle(nvg, cx + r * 0.47, cy + r * 0.12, r * 0.4)
        nvgMoveTo(nvg, cx, cy); nvgLineTo(nvg, cx + r * 0.3, cy + r); nvgLineTo(nvg, cx - r * 0.3, cy + r); nvgClosePath(nvg)
    end
    nvgFillColor(nvg, col(c, a)); nvgFill(nvg)
end

---------------------------------------------------------------------------
-- 我方棋子（贴图优先 + 外观光环 + 护盾 + 花色角标 + 星级 + 血条）
---------------------------------------------------------------------------
local SKIN = { 252, 224, 192, 255 }
local STEEL = { 196, 204, 214, 255 }
local bone = { 236, 228, 214, 255 }

local function findSkinAura(skinId)
    if not skinId or skinId == "classic" then return nil end
    for _, sk in ipairs(Config.SKINS) do
        if sk.id == skinId then return sk.aura end
    end
    return nil
end

function Art.DrawUnit(nvg, u, x, y, s, t, rally, skinId)
    local c = Config.FACES[u.type].color
    local R = 15 * s * (1 + 0.12 * (u.star - 1))
    local a = u.dead and 0.35 or 1
    local pop = 1
    if u.summonT and u.summonT < 0.35 then
        local k = u.summonT / 0.35
        pop = k < 0.7 and (k / 0.7) * 1.15 or 1.15 - (k - 0.7) / 0.3 * 0.15
    end
    local bob = u.dead and 0 or sin(t * 3 + (u.slot or 1) * 1.7) * 1.2 * s
    local lunge = (u.atkAnim and u.atkAnim > 0) and -5 * s * (u.atkAnim / 0.2) or 0
    local fl = (u.flash and u.flash > 0) and 0.7 or 0

    softShadow(nvg, x + 2 * s, y + 2 * s, R * 1.2, R * 0.42, a)

    local skinAura = findSkinAura(skinId)
    if skinAura and not u.dead then
        local p = 0.55 + 0.45 * sin(t * 5 + (u.slot or 1))
        nvgBeginPath(nvg); nvgEllipse(nvg, x, y, R * 1.18, R * 0.48)
        nvgStrokeColor(nvg, col(skinAura, 0.75 * p)); nvgStrokeWidth(nvg, 1.8 * s); nvgStroke(nvg)
    end

    if rally and not u.dead then
        local p = 0.5 + 0.5 * sin(t * 8)
        nvgBeginPath(nvg); nvgEllipse(nvg, x, y, R * (1.25 + 0.15 * p), R * (0.5 + 0.06 * p))
        nvgStrokeColor(nvg, col(PAL.luck, 0.8)); nvgStrokeWidth(nvg, 2 * s); nvgStroke(nvg)
    end

    if u.shield and u.shield > 0 and not u.dead then
        local sp = 0.65 + 0.35 * sin(t * 6)
        nvgBeginPath(nvg); nvgCircle(nvg, x, y - R * 1.0, R * 1.35)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, x, y - R * 1.0, R * 0.6, R * 1.35, nvgRGBA(120, 210, 255, 0), nvgRGBA(140, 225, 255, floor(90 * sp))))
        nvgFill(nvg)
        nvgStrokeColor(nvg, nvgRGBA(170, 238, 255, floor(170 * sp))); nvgStrokeWidth(nvg, 1.4 * s); nvgStroke(nvg)
    end

    nvgSave(nvg)
    nvgTranslate(nvg, x, y + lunge)
    nvgScale(nvg, pop, pop)
    if u.dead then nvgGlobalAlpha(nvg, 0.4) end

    local texKey = "unit_" .. u.type .. (u.star >= 3 and "_awaken" or "")
    if u.divine then texKey = "unit_divine" end

    local sz = R * 3.1
    local drewTex = Assets.Draw(nvg, texKey, -sz / 2, -sz * 0.86 + bob, sz, sz, 1)
    if drewTex then
        if fl > 0 then
            fillCircle(nvg, 0, -sz * 0.42 + bob, R * 0.95, nvgRGBA(255, 255, 255, 110))
        end
        if u.suit then
            fillCircle(nvg, 0, R * 0.14, R * 0.32, col(PAL.ivory))
            Art.Suit(nvg, u.suit, 0, R * 0.14, R * 0.22, 1)
        end
    else
        -- 程序化兜底
        nvgBeginPath(nvg); nvgEllipse(nvg, 0, 0, R * 1.02, R * 0.4); nvgFillColor(nvg, col(c, 1, 0.7)); nvgFill(nvg)
        nvgBeginPath(nvg); nvgEllipse(nvg, 0, -R * 0.1, R * 0.92, R * 0.34)
        nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, -R * 0.45, 0, R * 0.2, col(PAL.brass), col(PAL.brassDark))); nvgFill(nvg)
        if u.suit then
            fillCircle(nvg, 0, R * 0.12, R * 0.3, col(PAL.ivory))
            Art.Suit(nvg, u.suit, 0, R * 0.12, R * 0.2, 1)
        end
        local by = -R * 0.15 + bob
        nvgBeginPath(nvg); nvgMoveTo(nvg, -R * 0.62, by); nvgLineTo(nvg, R * 0.62, by); nvgLineTo(nvg, R * 0.46, by - R * 1.05)
        nvgQuadTo(nvg, 0, by - R * 1.32, -R * 0.46, by - R * 1.05); nvgClosePath(nvg)
        nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, by - R * 1.2, 0, by, mixWhite(c, 0.25 + fl), col(c, 1, 0.8 + fl))); nvgFill(nvg)
        nvgStrokeColor(nvg, col(PAL.ink, 0.8)); nvgStrokeWidth(nvg, max(1, R * 0.07)); nvgStroke(nvg)
        nvgBeginPath(nvg); nvgRect(nvg, -R * 0.55, by - R * 0.42, R * 1.1, R * 0.14); nvgFillColor(nvg, col(PAL.brassDark)); nvgFill(nvg)
        local hy = by - R * 1.55
        fillCircle(nvg, 0, hy, R * 0.56, mixWhite(SKIN, fl))
        nvgBeginPath(nvg); nvgCircle(nvg, 0, hy, R * 0.56); nvgStrokeColor(nvg, col(PAL.ink, 0.8)); nvgStroke(nvg)
        fillCircle(nvg, -R * 0.2, hy + R * 0.06, R * 0.075, col(PAL.ink))
        fillCircle(nvg, R * 0.2, hy + R * 0.06, R * 0.075, col(PAL.ink))
        local typ = u.type
        if typ == "sword" then
            nvgBeginPath(nvg); nvgArc(nvg, 0, hy - R * 0.02, R * 0.6, pi, 0, NVG_CW); nvgClosePath(nvg)
            nvgFillColor(nvg, col(STEEL)); nvgFill(nvg)
        elseif typ == "shield" then
            nvgBeginPath(nvg); nvgArc(nvg, 0, hy, R * 0.62, pi * 1.05, pi * 1.95, NVG_CW); nvgClosePath(nvg)
            nvgFillColor(nvg, col(c, 1, 0.85)); nvgFill(nvg)
        elseif typ == "bow" then
            nvgBeginPath(nvg); nvgArc(nvg, 0, hy, R * 0.6, pi, 0, NVG_CW); nvgClosePath(nvg)
            nvgFillColor(nvg, col(c, 1, 0.75)); nvgFill(nvg)
        elseif typ == "mage" then
            nvgBeginPath(nvg); nvgMoveTo(nvg, -R * 0.78, hy - R * 0.22); nvgLineTo(nvg, R * 0.78, hy - R * 0.22); nvgLineTo(nvg, R * 0.2, hy - R * 1.35); nvgClosePath(nvg)
            nvgFillColor(nvg, col(c, 1, 0.75)); nvgFill(nvg)
        end
    end
    nvgRestore(nvg)

    local sy = y - R * (drewTex and 2.55 or 2.65) * pop + lunge
    if u.star >= 3 then
        Art.DrawIcon(nvg, "crown", x, sy - R * 0.15, R * 0.52)
    else
        for i = 1, u.star do
            local sx = x + (i - (u.star + 1) / 2) * R * 0.52
            starPath(nvg, sx, sy, R * 0.24, 0.45)
            nvgFillColor(nvg, col(PAL.luck, a)); nvgFill(nvg)
            nvgStrokeColor(nvg, col(PAL.ink, a)); nvgStrokeWidth(nvg, 1); nvgStroke(nvg)
        end
    end
    if not u.dead and u.hp < u.maxHp then
        Art.HpBar(nvg, x, y + R * 0.55, R * 1.7, 3.5 * s, u.hp / u.maxHp, PAL.good)
    end
end

function Art.HpBar(nvg, cx, cy, w, h, k, c)
    k = max(0, min(1, k))
    nvgBeginPath(nvg); nvgRoundedRect(nvg, cx - w / 2 - 1, cy - 1, w + 2, h + 2, h * 0.5 + 1)
    nvgFillColor(nvg, nvgRGBA(20, 12, 24, 200)); nvgFill(nvg)
    if k > 0 then
        nvgBeginPath(nvg); nvgRoundedRect(nvg, cx - w / 2, cy, w * k, h, h * 0.5)
        nvgFillColor(nvg, col(c)); nvgFill(nvg)
    end
end

---------------------------------------------------------------------------
-- 厄运军（贴图优先 + 受击闪白/弹跳 + 血条）
---------------------------------------------------------------------------
local function eyes(nvg, x, y, r, gap, glow)
    for side = -1, 1, 2 do
        local ex = x + side * gap
        fillCircle(nvg, ex, y, r, nvgRGBA(255, 255, 255, 255))
        fillCircle(nvg, ex + side * r * 0.15, y + r * 0.2, r * 0.55, glow or col(PAL.ink))
    end
end

function Art.DrawEnemy(nvg, e, x, y, s, t)
    local R = e.radius * s
    local fl = e.flash > 0 and 0.75 or 0
    local doom = PAL.doom
    if e.kind ~= "bat" then softShadow(nvg, x + 2 * s, y + R * 0.75, R * 1.05, R * 0.35, 1) end
    local hitDip = e.atkAnim > 0 and R * 0.18 or 0
    local pop = e.flash > 0 and 1.1 or 1.0

    local texKey = "enemy_" .. e.kind
    local sz = R * (e.isBoss and 2.65 or 2.75) * pop
    local wob = e.isBoss and sin(t * 2) * 0.06 or (e.kind == "bat" and sin(t * 14 + e.phase) * 0.05 or 0)

    if Assets.Get(nvg, texKey) > 0 then
        if e.isBoss then
            local aura = 0.5 + 0.5 * sin(t * 3)
            nvgBeginPath(nvg); nvgCircle(nvg, x, y, R * 1.8)
            nvgFillPaint(nvg, nvgRadialGradient(nvg, x, y, R * 0.6, R * 1.8, col(PAL.doom, 0.55 * aura), col(PAL.doom, 0)))
            nvgFill(nvg)
        end
        nvgSave(nvg)
        nvgTranslate(nvg, x, y + hitDip)
        if wob ~= 0 then nvgRotate(nvg, wob) end
        Assets.Draw(nvg, texKey, -sz / 2, -sz / 2, sz, sz, 1)
        if fl > 0 then
            fillCircle(nvg, 0, 0, R * 0.9, nvgRGBA(255, 255, 255, 115))
        end
        nvgRestore(nvg)
    else
        -- 程序化兜底
        if e.kind == "slime" then
            local w = 1 + 0.08 * sin(t * 6 + e.phase)
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, x - R * w, y + R * 0.7)
            nvgBezierTo(nvg, x - R * w * 1.1, y - R * 0.4, x - R * 0.5, y - R * 1.05 / w + hitDip, x, y - R * 1.05 / w + hitDip)
            nvgBezierTo(nvg, x + R * 0.5, y - R * 1.05 / w + hitDip, x + R * w * 1.1, y - R * 0.4, x + R * w, y + R * 0.7)
            nvgClosePath(nvg)
            nvgFillPaint(nvg, nvgLinearGradient(nvg, x, y - R, x, y + R * 0.7, mixWhite(doom, 0.25 + fl), col(doom, 1, 0.65 + fl)))
            nvgFill(nvg)
            eyes(nvg, x, y - R * 0.1, R * 0.22, R * 0.34)
        elseif e.kind == "skeleton" then
            nvgBeginPath(nvg); nvgRoundedRect(nvg, x - R * 0.5, y - R * 0.2, R, R * 0.9, R * 0.2); nvgFillColor(nvg, col(PAL.doomDark)); nvgFill(nvg)
            fillCircle(nvg, x, y - R * 0.65 + hitDip, R * 0.62, mixWhite(bone, fl))
            local gl = 0.7 + 0.3 * sin(t * 7 + e.phase)
            fillCircle(nvg, x - R * 0.24, y - R * 0.68 + hitDip, R * 0.17, col(PAL.doom, gl, 1.4))
            fillCircle(nvg, x + R * 0.24, y - R * 0.68 + hitDip, R * 0.17, col(PAL.doom, gl, 1.4))
        elseif e.kind == "bat" then
            fillCircle(nvg, x, y, R * 0.6, mixWhite(PAL.doom, fl * 0.8, 1))
            fillCircle(nvg, x - R * 0.2, y - R * 0.05, R * 0.12, col(PAL.bad))
            fillCircle(nvg, x + R * 0.2, y - R * 0.05, R * 0.12, col(PAL.bad))
        elseif e.kind == "boss" then
            nvgBeginPath(nvg); nvgRoundedRect(nvg, x - R, y - R, R * 2, R * 2, R * 0.3)
            nvgFillColor(nvg, col(PAL.doomDark, 1, 0.9 + fl)); nvgFill(nvg)
            fillCircle(nvg, x, y, R * 0.42, nvgRGBA(255, 240, 220, 255))
            fillCircle(nvg, x, y, R * 0.22, col(PAL.bad))
        end
    end

    if not e.isBoss and e.hp < e.maxHp then
        Art.HpBar(nvg, x, y - R * 1.45, R * 1.8, 3 * s, e.hp / e.maxHp, PAL.bad)
    end
end

---------------------------------------------------------------------------
-- 图标（支持全部 UI/局内/扩展图标，自动贴图优先）
---------------------------------------------------------------------------
local ICON_TEX = {
    sword        = "unit_sword",
    bow          = "unit_bow",
    shield       = "unit_shield",
    mage         = "unit_mage",
    gold         = "icon_coin",
    coin         = "icon_coin",
    heart        = "icon_heart",
    flag         = "icon_flag",
    bolt         = "icon_bolt",
    die          = "die_5",
    clover       = "icon_clover",
    clover_empty = "icon_clover_empty",
    crown        = "icon_crown",
    close        = "icon_close",
    star         = "icon_star",
    bag          = "icon_bag",
    gear         = "icon_gear",
    codex        = "icon_codex",
    auto         = "icon_auto",
    sound        = "icon_sound",
    skull        = "card_X",
    doom_die     = "die_doom",
    joker        = "card_W",
    lead         = "die_6",
}

function Art.Clover(nvg, cx, cy, r, filled, a)
    a = a or 1
    local key = filled and "icon_clover" or "icon_clover_empty"
    if Assets.Draw(nvg, key, cx - r * 1.15, cy - r * 1.15, r * 2.3, r * 2.3, a) then
        return
    end
    local cfill = filled and nvgRGBA(96, 200, 110, clamp255(255 * a)) or nvgRGBA(255, 255, 255, clamp255(40 * a))
    for i = 0, 3 do
        local ang = i * pi / 2 + pi / 4
        fillCircle(nvg, cx + cos(ang) * r * 0.42, cy + sin(ang) * r * 0.42, r * 0.42, cfill)
    end
    if filled then fillCircle(nvg, cx, cy, r * 0.18, col(PAL.luck, a)) end
    nvgBeginPath(nvg); nvgMoveTo(nvg, cx, cy); nvgQuadTo(nvg, cx + r * 0.2, cy + r * 0.7, cx + r * 0.5, cy + r * 1.0)
    nvgStrokeColor(nvg, filled and nvgRGBA(70, 150, 80, clamp255(255 * a)) or nvgRGBA(255, 255, 255, clamp255(40 * a)))
    nvgStrokeWidth(nvg, max(1, r * 0.14)); nvgStroke(nvg)
end

function Art.DrawIcon(nvg, kind, cx, cy, r, a)
    a = a or 1
    local texKey = ICON_TEX[kind]
    if not texKey and type(kind) == "string" and kind:sub(1, 5) == "coin_" then
        texKey = kind .. "_h"
    elseif not texKey and type(kind) == "string" and Assets.Path(kind) then
        texKey = kind
    end
    if texKey and Assets.Draw(nvg, texKey, cx - r, cy - r, r * 2, r * 2, a) then
        return
    end

    -- 程序化兜底
    if Config.FACES[kind] then
        Art.DrawFace(nvg, kind, cx, cy, r * 0.9, a)
    elseif kind == "coin" then
        Art.DrawFace(nvg, "gold", cx, cy, r, a)
    elseif kind == "heart" then
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx, cy + r * 0.85)
        nvgBezierTo(nvg, cx - r * 1.3, cy - r * 0.1, cx - r * 0.7, cy - r * 1.05, cx, cy - r * 0.4)
        nvgBezierTo(nvg, cx + r * 0.7, cy - r * 1.05, cx + r * 1.3, cy - r * 0.1, cx, cy + r * 0.85)
        nvgFillColor(nvg, col(PAL.bad, a)); nvgFill(nvg)
    elseif kind == "flag" then
        nvgBeginPath(nvg); nvgMoveTo(nvg, cx - r * 0.6, cy + r * 0.9); nvgLineTo(nvg, cx - r * 0.6, cy - r * 0.9)
        nvgStrokeColor(nvg, col(PAL.textDim, a)); nvgStrokeWidth(nvg, max(1, r * 0.16)); nvgStroke(nvg)
        nvgBeginPath(nvg); nvgMoveTo(nvg, cx - r * 0.55, cy - r * 0.85); nvgLineTo(nvg, cx + r * 0.85, cy - r * 0.55); nvgLineTo(nvg, cx - r * 0.55, cy - r * 0.05); nvgClosePath(nvg)
        nvgFillColor(nvg, col(PAL.doom, a, 1.3)); nvgFill(nvg)
    elseif kind == "bolt" then
        nvgBeginPath(nvg); nvgMoveTo(nvg, cx + r * 0.2, cy - r); nvgLineTo(nvg, cx - r * 0.55, cy + r * 0.15); nvgLineTo(nvg, cx - r * 0.02, cy + r * 0.15)
        nvgLineTo(nvg, cx - r * 0.25, cy + r); nvgLineTo(nvg, cx + r * 0.6, cy - r * 0.2); nvgLineTo(nvg, cx + r * 0.05, cy - r * 0.2); nvgClosePath(nvg)
        nvgFillColor(nvg, col(PAL.luck, a)); nvgFill(nvg)
    elseif kind == "die" then
        Art.MiniDie(nvg, cx, cy, r * 1.5, 5, -0.15)
    elseif kind == "clover" then
        Art.Clover(nvg, cx, cy - r * 0.15, r * 0.9, true, a)
    elseif kind == "crown" then
        nvgBeginPath(nvg); nvgMoveTo(nvg, cx - r, cy + r * 0.5); nvgLineTo(nvg, cx - r, cy - r * 0.4); nvgLineTo(nvg, cx - r * 0.5, cy + r * 0.05)
        nvgLineTo(nvg, cx, cy - r * 0.7); nvgLineTo(nvg, cx + r * 0.5, cy + r * 0.05); nvgLineTo(nvg, cx + r, cy - r * 0.4); nvgLineTo(nvg, cx + r, cy + r * 0.5); nvgClosePath(nvg)
        nvgFillColor(nvg, col(PAL.luck, a)); nvgFill(nvg)
    elseif kind == "close" then
        nvgBeginPath(nvg); nvgMoveTo(nvg, cx - r * 0.55, cy - r * 0.55); nvgLineTo(nvg, cx + r * 0.55, cy + r * 0.55)
        nvgMoveTo(nvg, cx + r * 0.55, cy - r * 0.55); nvgLineTo(nvg, cx - r * 0.55, cy + r * 0.55)
        nvgStrokeColor(nvg, col(PAL.text, a)); nvgStrokeWidth(nvg, max(2, r * 0.22)); nvgStroke(nvg)
    else
        fillCircle(nvg, cx, cy, r * 0.78, col(PAL.brass, a))
        starPath(nvg, cx, cy, r * 0.45, 0.45); nvgFillColor(nvg, col(PAL.luck, a)); nvgFill(nvg)
    end
end

function Art.Medal(nvg, cx, cy, r, kind, selected, t)
    if selected then
        nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, r * 1.15)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, cx, cy, r * 0.8, r * 1.15, col(PAL.luck, 0.7), col(PAL.luck, 0)))
        nvgFill(nvg)
    end
    nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, r)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, cx, cy - r, cx, cy + r, col(PAL.brass), col(PAL.brassDark)))
    nvgFill(nvg)
    nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, r * 0.84)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, cx, cy - r * 0.3, r * 0.1, r * 0.9, nvgRGBA(70, 50, 60, 255), nvgRGBA(36, 24, 36, 255)))
    nvgFill(nvg)
    Art.DrawIcon(nvg, kind, cx, cy, r * 0.64, 1)
end

---------------------------------------------------------------------------
-- 迷你牌 / 迷你骰（组合表格子主图）
---------------------------------------------------------------------------
local MINI_PIPS = {
    { 0, 0 }, { -1, -1, 1, 1 }, { -1, -1, 0, 0, 1, 1 }, { -1, -1, 1, -1, -1, 1, 1, 1 },
    { -1, -1, 1, -1, 0, 0, -1, 1, 1, 1 }, { -1, -1, 1, -1, -1, 0, 1, 0, -1, 1, 1, 1 },
}
function Art.MiniDie(nvg, cx, cy, size, v, tilt)
    local h = size / 2
    nvgSave(nvg); nvgTranslate(nvg, cx, cy); nvgRotate(nvg, tilt or 0)
    if not Assets.Draw(nvg, "die_" .. tostring(v or 1), -h, -h, size, size, 1, h * 0.25) then
        nvgBeginPath(nvg); nvgRoundedRect(nvg, -h, -h, size, size, h * 0.3)
        nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, -h, 0, h, col(PAL.ivory), col(PAL.ivoryShade))); nvgFill(nvg)
        nvgStrokeColor(nvg, nvgRGBA(150, 128, 100, 255)); nvgStrokeWidth(nvg, 1); nvgStroke(nvg)
        local p = MINI_PIPS[v] or MINI_PIPS[1]
        local red = v == 1 or v == 4
        for j = 1, #p, 2 do
            nvgBeginPath(nvg); nvgCircle(nvg, p[j] * h * 0.5, p[j + 1] * h * 0.5, v == 1 and h * 0.3 or h * 0.17)
            nvgFillColor(nvg, red and nvgRGBA(200, 30, 40, 255) or col(PAL.ink)); nvgFill(nvg)
        end
    end
    nvgRestore(nvg)
end

local RANK_LABEL = { J = "J", Q = "Q", K = "K", A = "A", W = "王" }
function Art.MiniCard(nvg, cx, cy, w, rank, suit, tilt)
    local h = w * 1.4
    nvgSave(nvg); nvgTranslate(nvg, cx, cy); nvgRotate(nvg, tilt or 0)
    if not Assets.Draw(nvg, "card_" .. (rank or "J"), -w / 2, -h / 2, w, h, 1, w * 0.12) then
        nvgBeginPath(nvg); nvgRoundedRect(nvg, -w / 2, -h / 2, w, h, w * 0.14)
        nvgFillColor(nvg, col(PAL.ivory)); nvgFill(nvg)
        nvgStrokeColor(nvg, nvgRGBA(120, 96, 70, 255)); nvgStrokeWidth(nvg, 1); nvgStroke(nvg)
        local rk = Config.RANKS[rank]
        if rk and rk.unit then Art.DrawFace(nvg, rk.unit, 0, h * 0.1, w * 0.3, 1) end
    end
    local red = Config.SUITS[suit] and Config.SUITS[suit].red
    nvgFontFace(nvg, Art.FONT_BOLD); nvgFontSize(nvg, w * 0.42)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, red and col(PAL.suitRed) or col(PAL.suitBlack))
    nvgText(nvg, -w * 0.26, -h * 0.32, RANK_LABEL[rank] or "?")
    Art.Suit(nvg, suit, w * 0.24, -h * 0.32, w * 0.13, 1)
    nvgRestore(nvg)
end

local GLYPHS = {
    loose    = { { "d", 1 }, { "d", 3 }, { "d", 6 } },
    pair     = { { "d", 5 }, { "d", 5 } },
    straight = { { "d", 3 }, { "d", 4 }, { "d", 5 } },
    leopard  = { { "d", 4 }, { "d", 4 }, { "d", 4 } },
    run4     = { { "d", 2 }, { "d", 3 }, { "d", 4 }, { "d", 5 } },
    four     = { { "d", 6 }, { "d", 6 }, { "d", 6 }, { "d", 6 } },
    run5     = { { "d", 1 }, { "d", 2 }, { "d", 3 }, { "d", 4 }, { "d", 5 } },
    five     = { { "d", 5 }, { "d", 5 }, { "d", 5 }, { "d", 5 }, { "d", 5 } },
    lucky    = { { "d", 6 }, { "d", 6 } },
    run6     = { { "d", 1 }, { "d", 2 }, { "d", 3 }, { "d", 4 }, { "d", 5 }, { "d", 6 } },
    sixkind  = { { "d", 6 }, { "d", 6 }, { "d", 6 }, { "d", 6 }, { "d", 6 }, { "d", 6 } },
}
Art.GLYPHS = GLYPHS

function Art.ComboGlyph(nvg, key, x, y, w, h)
    local list = GLYPHS[key]
    if not list then return end
    local n = #list
    local isCard = list[1][1] == "c"
    local unitW = isCard and min(w / (n * 0.78 + 0.4), h / 1.5) or min(w / (n + 0.3), h * 0.8)
    local step = isCard and unitW * 0.78 or unitW * 1.02
    local total = step * (n - 1)
    for i, e in ipairs(list) do
        local cx = x + w / 2 - total / 2 + (i - 1) * step
        local tilt = (i - (n + 1) / 2) * 0.12
        if e[1] == "c" then
            Art.MiniCard(nvg, cx, y + h / 2, unitW, e[2], e[3], tilt)
        else
            Art.MiniDie(nvg, cx, y + h / 2 + (i % 2) * 2, unitW * 0.82, e[2], tilt * 0.8)
        end
    end
    if key == "lucky" then Art.Clover(nvg, x + w - unitW * 0.3, y + unitW * 0.35, unitW * 0.3, true, 1) end
end

---------------------------------------------------------------------------
-- 场景：战场背景
---------------------------------------------------------------------------
local DECOR = {}
local FLAG_X = { 0.25, 0.75 }
do
    local seed = 7
    local function rnd() seed = (seed * 16807) % 2147483647; return seed / 2147483647 end
    for i = 1, 26 do DECOR[i] = { x = rnd() * 360, y = 40 + rnd() * 270, k = rnd() } end
end

function Art.DrawField(nvg, ox, oy, sx, sy, W, H, t, wallK)
    local s = min(sx, sy)
    if Assets.DrawCover(nvg, "battlefield_bg", ox, oy, W * sx, H * sy, 1) then
        -- 顶部动态紫雾微光
        for i = 0, 3 do
            local fx = ox + (i * 110 + sin(t * 0.6 + i) * 22) * sx
            nvgBeginPath(nvg); nvgCircle(nvg, fx, oy + 8 * sy, 46 * s)
            nvgFillPaint(nvg, nvgRadialGradient(nvg, fx, oy + 8 * sy, 6 * s, 46 * s, col(PAL.doom, 0.26), col(PAL.doom, 0)))
            nvgFill(nvg)
        end
        if wallK < 1 then
            local wy = oy + (H - 36) * sy
            nvgBeginPath(nvg); nvgRect(nvg, ox, wy, W * sx, 36 * sy)
            nvgFillColor(nvg, col(PAL.bad, (1 - wallK) * 0.35)); nvgFill(nvg)
        end
        return
    end

    -- 程序化兜底
    local tw, th = W / 8, (H - 40) / 9
    for row = 0, 8 do
        for c = 0, 7 do
            nvgBeginPath(nvg); nvgRect(nvg, ox + c * tw * sx, oy + row * th * sy, tw * sx + 1, th * sy + 1)
            nvgFillColor(nvg, col((row + c) % 2 == 0 and PAL.grassA or PAL.grassB)); nvgFill(nvg)
        end
    end
    for _, d in ipairs(DECOR) do
        local x, y = ox + d.x * sx, oy + d.y * sy
        if d.k >= 0.5 then
            fillCircle(nvg, x, y, 2.2 * s, d.k > 0.8 and nvgRGBA(255, 236, 150, 220) or nvgRGBA(255, 255, 255, 200))
        end
    end
    nvgBeginPath(nvg); nvgRect(nvg, ox, oy, W * sx, H * 0.3 * sy)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, ox, oy, ox, oy + H * 0.3 * sy, col(PAL.doomDark, 0.92), col(PAL.doomDark, 0))); nvgFill(nvg)
    local wy = oy + (H - 34) * sy
    local wh = 34 * sy
    nvgBeginPath(nvg); nvgRect(nvg, ox, wy, W * sx, wh)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, ox, wy, ox, wy + wh, col(PAL.wallStone), col(PAL.wallDark))); nvgFill(nvg)
    local mw = W / 12
    for i = 0, 11, 2 do
        nvgBeginPath(nvg); nvgRect(nvg, ox + i * mw * sx, wy - 8 * sy, mw * sx, 8 * sy + 1)
        nvgFillColor(nvg, col(PAL.wallStone)); nvgFill(nvg)
    end
    if wallK < 1 then
        nvgBeginPath(nvg); nvgRect(nvg, ox, wy - 8 * sy, W * sx, wh + 8 * sy)
        nvgFillColor(nvg, col(PAL.bad, (1 - wallK) * 0.35)); nvgFill(nvg)
    end
    for _, fx in ipairs(FLAG_X) do
        local bx, byy = ox + W * fx * sx, wy + 2 * sy
        nvgBeginPath(nvg); nvgMoveTo(nvg, bx - 9 * s, byy); nvgLineTo(nvg, bx + 9 * s, byy); nvgLineTo(nvg, bx + 9 * s, byy + 26 * sy); nvgLineTo(nvg, bx, byy + 20 * sy); nvgLineTo(nvg, bx - 9 * s, byy + 26 * sy); nvgClosePath(nvg)
        nvgFillColor(nvg, col(PAL.luck, 1, 0.9)); nvgFill(nvg)
        Art.Clover(nvg, bx, byy + 9 * sy, 5 * s, true, 1)
    end
end

function Art.Banner(nvg, cx, cy, w, h, text, c, scale, a)
    nvgSave(nvg)
    nvgTranslate(nvg, cx, cy)
    nvgScale(nvg, scale, scale)
    nvgGlobalAlpha(nvg, a)
    local hw, hh = w / 2, h / 2
    if not Assets.Draw(nvg, "ui_ribbon", -hw * 1.18, -hh * 1.18, w * 1.18, h * 1.18, 1) then
        for side = -1, 1, 2 do
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, side * (hw - 10), -hh + 6); nvgLineTo(nvg, side * (hw + 22), -hh + 6)
            nvgLineTo(nvg, side * (hw + 10), 4); nvgLineTo(nvg, side * (hw + 22), hh + 6)
            nvgLineTo(nvg, side * (hw - 10), hh + 6); nvgClosePath(nvg)
            nvgFillColor(nvg, col(c, 1, 0.65)); nvgFill(nvg)
        end
        nvgBeginPath(nvg); nvgRoundedRect(nvg, -hw, -hh, w, h, 8)
        nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, -hh, 0, hh, mixWhite(c, 0.35), col(c, 1, 0.85))); nvgFill(nvg)
        nvgStrokeColor(nvg, col(PAL.ink)); nvgStrokeWidth(nvg, 2); nvgStroke(nvg)
    end
    Art.Text(nvg, 0, 0, text, h * 0.56, PAL.text, 1, PAL.ink)
    nvgRestore(nvg)
end

return Art
