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
local ABSORB_TXT = {}          -- 吸收等级徽章文字缓存（"+3"），Render 中零拼串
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
    elseif face == "assassin" then
        nvgSave(nvg); nvgTranslate(nvg, cx, cy)
        for side = -1, 1, 2 do
            nvgSave(nvg); nvgRotate(nvg, side * 0.45)
            nvgBeginPath(nvg); nvgMoveTo(nvg, 0, -s * 0.9); nvgLineTo(nvg, s * 0.16, s * 0.35); nvgLineTo(nvg, -s * 0.16, s * 0.35); nvgClosePath(nvg)
            nvgFillColor(nvg, mixWhite(c, 0.35, a)); nvgFill(nvg); nvgStrokeColor(nvg, dark); nvgStroke(nvg)
            nvgRestore(nvg)
        end
        nvgRestore(nvg)
    elseif face == "cannon" then
        nvgBeginPath(nvg); nvgRoundedRect(nvg, cx - s * 0.85, cy - s * 0.25, s * 1.5, s * 0.5, s * 0.12)
        nvgFillColor(nvg, col(c, a)); nvgFill(nvg); nvgStrokeColor(nvg, dark); nvgStroke(nvg)
        fillCircle(nvg, cx - s * 0.3, cy + s * 0.45, s * 0.34, dark)
    elseif face == "necro" then
        fillCircle(nvg, cx, cy - s * 0.1, s * 0.62, mixWhite(c, 0.25, a))
        fillCircle(nvg, cx - s * 0.22, cy - s * 0.14, s * 0.15, col(PAL.ink, a))
        fillCircle(nvg, cx + s * 0.22, cy - s * 0.14, s * 0.15, col(PAL.ink, a))
        nvgBeginPath(nvg); nvgRect(nvg, cx - s * 0.3, cy + s * 0.45, s * 0.6, s * 0.25); nvgFillColor(nvg, mixWhite(c, 0.25, a)); nvgFill(nvg)
    elseif face == "priest" then
        fillCircle(nvg, cx, cy, s * 0.78, col(c, a, 0.35))
        nvgBeginPath(nvg); nvgRect(nvg, cx - s * 0.14, cy - s * 0.72, s * 0.28, s * 1.44); nvgFillColor(nvg, col(c, a)); nvgFill(nvg)
        nvgBeginPath(nvg); nvgRect(nvg, cx - s * 0.68, cy - s * 0.22, s * 1.36, s * 0.28); nvgFillColor(nvg, col(c, a)); nvgFill(nvg)
    elseif face == "bard" then
        nvgBeginPath(nvg); nvgMoveTo(nvg, cx - s * 0.5, cy + s * 0.9); nvgLineTo(nvg, cx - s * 0.5, cy - s * 0.85)
        nvgStrokeColor(nvg, dark); nvgStrokeWidth(nvg, s * 0.14); nvgStroke(nvg)
        nvgBeginPath(nvg); nvgMoveTo(nvg, cx - s * 0.44, cy - s * 0.8); nvgLineTo(nvg, cx + s * 0.8, cy - s * 0.45); nvgLineTo(nvg, cx - s * 0.44, cy + s * 0.05); nvgClosePath(nvg)
        nvgFillColor(nvg, col(c, a)); nvgFill(nvg)
    elseif face == "minion" then
        fillCircle(nvg, cx, cy - s * 0.1, s * 0.55, col(c, a))
        fillCircle(nvg, cx - s * 0.18, cy - s * 0.12, s * 0.13, col(PAL.ink, a))
        fillCircle(nvg, cx + s * 0.18, cy - s * 0.12, s * 0.13, col(PAL.ink, a))
    else
        nvgBeginPath(nvg); nvgRoundedRect(nvg, cx - s * 0.7, cy - s * 0.7, s * 1.4, s * 1.4, s * 0.25)
        nvgFillColor(nvg, col(c or PAL.brass, a)); nvgFill(nvg); nvgStrokeColor(nvg, dark); nvgStroke(nvg)
        starPath(nvg, cx, cy, s * 0.45, 0.45); nvgFillColor(nvg, nvgRGBA(255, 250, 220, clamp255(230 * a))); nvgFill(nvg)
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
-- 卡牌：战场上的我方与敌人都是一张卡牌（形象 + 卡牌封面），整张卡牌一起动
--   · 封面 = assets/image/battle/card_frame_*.png（中间透明镂空），形象画在镂空里；无贴图时回退程序化边框
--   · 卡牌底边中点 = 棋子的落点坐标；出手前冲、受击抖动、倒下翻面都作用在整张卡上
---------------------------------------------------------------------------
Art.CARD_W, Art.CARD_H = 52, 72                          -- 我方卡牌尺寸（战场逻辑像素，Battle.CARD_H 与之一致）
local ALLY_WIN = { 0.1286, 0.1799, 0.8714, 0.856 }         -- 我方封面镂空在卡牌内的比例：左、上、右、下
local ENEMY_WIN = { 0.1536, 0.176, 0.8464, 0.8093 }        -- 敌方封面镂空
local ALLY_SEAL = { 0.17, 0.15 }                           -- 我方封面左上角花色徽章圆心（留出底边放星星）
local ENEMY_CARD_W = { slime = 44, skeleton = 46, bat = 40, imp = 44, swarm = 34, armored = 50, drake = 52, burrower = 46, boss = 100 }    -- 敌人卡牌宽度（高度 = 宽度 × 1.38）
local ENEMY_FIT = { slime = 0.96, skeleton = 1.0, bat = 0.96, imp = 1.0, swarm = 0.98, armored = 1.0, drake = 1.0, burrower = 0.98, boss = 1.0 }   -- 半身像填满镂空窗口的比例
local FRAME_DARK_BOTTOM = { 26, 14, 40, 255 }
local bone = { 236, 228, 214, 255 }

local function findSkinAura(skinId)
    if not skinId or skinId == "classic" then return nil end
    for _, sk in ipairs(Config.SKINS) do
        if sk.id == skinId then return sk.aura end
    end
    return nil
end

--- 镂空矩形（原点 = 卡牌底边中点）：x, y, w, h
local function cardWindow(w, h, win)
    return -w / 2 + w * win[1], -h + h * win[2], w * (win[3] - win[1]), h * (win[4] - win[2])
end

--- 卡内底板：与封面外缘同色，圆角处不露底
local function drawCardPlate(nvg, w, h, c)
    nvgBeginPath(nvg); nvgRoundedRect(nvg, -w / 2 + 0.4, -h + 0.4, w - 0.8, h - 0.8, w * 0.045)
    nvgFillColor(nvg, col(c)); nvgFill(nvg)
    nvgStrokeColor(nvg, col(PAL.ink)); nvgStrokeWidth(nvg, max(1, w * 0.026)); nvgStroke(nvg)
end

--- 镂空里的形象：柔和职业辐射光 + 半身像贴图贴底放大 + 受击闪白（裁剪在镂空内）
local function drawCardPortrait(nvg, key, w, h, win, fit, cTop, cBottom, fl, drawFallback)
    local wx, wy, ww, wh = cardWindow(w, h, win)
    nvgSave(nvg)
    ;(nvgIntersectScissor or nvgScissor)(nvg, wx, wy, ww, wh)
    nvgBeginPath(nvg); nvgRect(nvg, wx, wy, ww, wh)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, wy, 0, wy + wh, cTop, cBottom))
    nvgFill(nvg)
    local cx, cy = wx + ww * 0.5, wy + wh * 0.48
    nvgBeginPath(nvg); nvgRect(nvg, wx, wy, ww, wh)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, cx, cy, ww * 0.1, max(ww, wh) * 0.72, nvgRGBA(255, 248, 228, 95), nvgRGBA(0, 0, 0, 0)))
    nvgFill(nvg)
    local sz = max(ww * 1.04, wh * (fit or 0.98))
    if not Assets.Draw(nvg, key, -sz / 2, wy + wh - sz + sz * 0.02, sz, sz, 1) then
        drawFallback(wx, wy, ww, wh)
    end
    if fl > 0 then
        nvgBeginPath(nvg); nvgRect(nvg, wx, wy, ww, wh)
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, floor(170 * fl))); nvgFill(nvg)
    end
    nvgRestore(nvg)
end

--- 卡牌底边金色星标：亮金五角星 + 暖光晕 + 深墨勾边，3★ 中星略大上拱，4★ 皇冠星
function Art.DrawStars(nvg, count, cx, cy, r, a, boss)
    a = a or 1
    if not count or count <= 0 then return end
    local step = count >= 4 and r * 1.54 or r * 1.82
    local glowCol = (boss and nvgRGBA(198, 126, 255, floor(160 * a)))
        or (count >= 4 and nvgRGBA(255, 110, 96, floor(185 * a)))
        or nvgRGBA(255, 212, 72, floor(150 * a))
    nvgBeginPath(nvg); nvgEllipse(nvg, cx, cy, (count * 0.85 + 0.6) * r, r * 1.15)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, cx, cy, r * 0.2, (count * 0.9 + 0.8) * r, glowCol, nvgRGBA(0, 0, 0, 0)))
    nvgFill(nvg)
    if count >= 4 and not boss then
        local cw, ch, cyc = r * 1.65, r * 0.95, cy - r * 1.25
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx - cw, cyc + ch * 0.45); nvgLineTo(nvg, cx - cw, cyc - ch * 0.45)
        nvgLineTo(nvg, cx - cw * 0.45, cyc + ch * 0.05); nvgLineTo(nvg, cx, cyc - ch * 0.72)
        nvgLineTo(nvg, cx + cw * 0.45, cyc + ch * 0.05); nvgLineTo(nvg, cx + cw, cyc - ch * 0.45)
        nvgLineTo(nvg, cx + cw, cyc + ch * 0.45); nvgClosePath(nvg)
        nvgFillColor(nvg, col(PAL.luck, a)); nvgFill(nvg)
        nvgStrokeColor(nvg, col(PAL.ink, a)); nvgStrokeWidth(nvg, max(0.8, r * 0.18)); nvgStroke(nvg)
    end
    for i = 1, count do
        local px = cx + (i - (count + 1) / 2) * step
        local midBoost = (count >= 4 and (i == 2 or i == 3) and 1.12)
            or (count == 3 and i == 2 and 1.16) or 1.0
        local py = cy - ((count >= 4 and (i == 2 or i == 3) and r * 0.14) or (count == 3 and i == 2 and r * 0.18) or 0)
        starPath(nvg, px, py, r * midBoost, 0.46)
        nvgFillColor(nvg, boss and nvgRGBA(255, 198, 118, floor(255 * a))
            or (count >= 4 and nvgRGBA(255, 224, 108, floor(255 * a)) or col(PAL.luck, a)))
        nvgFill(nvg)
        nvgStrokeColor(nvg, col(PAL.ink, a)); nvgStrokeWidth(nvg, max(0.8, r * 0.22)); nvgStroke(nvg)
    end
end

--- 程序化封面（无贴图时兜底）：金属边带 + 镂空内沿 + 四角圆章
local function drawCardFrameFallback(nvg, w, h, win, dark)
    local r = w * 0.07
    local inset = w * 0.045
    nvgBeginPath(nvg); nvgRoundedRect(nvg, -w / 2 + inset, -h + inset, w - inset * 2, h - inset * 2, r * 0.75)
    nvgStrokeColor(nvg, col(dark and PAL.doom or PAL.brass)); nvgStrokeWidth(nvg, max(1, w * 0.042)); nvgStroke(nvg)
    local wx, wy, ww, wh = cardWindow(w, h, win)
    nvgBeginPath(nvg); nvgRect(nvg, wx, wy, ww, wh)
    nvgStrokeColor(nvg, col(dark and PAL.doom or PAL.brassDark)); nvgStrokeWidth(nvg, max(1, w * 0.022)); nvgStroke(nvg)
    for sx = -1, 1, 2 do
        for sy = 0, 1 do
            local cx, cy = sx * (w / 2 - w * 0.113), -h + h * 0.076 + sy * h * 0.848
            fillCircle(nvg, cx, cy, w * 0.066, col(dark and PAL.doom or PAL.brass))
            nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, w * 0.066)
            nvgStrokeColor(nvg, col(PAL.ink)); nvgStrokeWidth(nvg, 1); nvgStroke(nvg)
        end
    end
end

--- 卡牌背面：倒下时翻过来的样子
local function drawCardBack(nvg, w, h)
    if not Assets.Draw(nvg, "card_back", -w / 2, -h, w, h, 1) then
        nvgBeginPath(nvg); nvgRoundedRect(nvg, -w / 2, -h, w, h, w * 0.07)
        nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, -h, 0, 0, mixWhite(PAL.cardBack, 0.1), col(PAL.cardBack, 1, 0.8)))
        nvgFill(nvg)
        nvgStrokeColor(nvg, col(PAL.ivoryShade)); nvgStrokeWidth(nvg, max(1, w * 0.04)); nvgStroke(nvg)
    end
end

function Art.DrawUnit(nvg, u, x, y, s, t, rally, skinId)
    local isMinion = Config.UNITS[u.type] and Config.UNITS[u.type].isMinion
    local starScale = (not isMinion and (u.star or 1) >= 4 and 1.18)
        or (not isMinion and (u.star or 1) == 3 and 1.12)
        or (not isMinion and u.star == 2 and 1.05) or 1
    local w = (isMinion and 36 or Art.CARD_W) * s * starScale
    local h = (isMinion and 50 or Art.CARD_H) * s * starScale
    local c = Config.FACES[u.type].color

    -- 整张卡牌的动作：出手前冲 / 辅助微升 / 远程后坐、受击抖动
    local dx, dy, rot, sy = 0, 0, 0, 1
    local k = u.atkAnim and u.atkAnim / 0.2 or 0
    if k > 0 then
        local b = sin(k * pi)                                    -- 0 → 1 → 0
        local kind = Config.UNITS[u.type].kind
        if kind == "melee_cleave" or kind == "tank_bash" or kind == "assassin_leap" then
            dy, rot, sy = -13 * s * b, -0.06 * b, 1 + 0.06 * b   -- 近战：整张卡往前扑
        elseif kind == "heal" or kind == "buff" or kind == "summon" then
            dy, sy = -6 * s * b, 1 + 0.04 * b                    -- 辅助/召唤：轻盈上浮施法
        else
            dy, sy = 3 * s * k, 1 - 0.03 * k                     -- 远程：出手后坐
        end
    end
    local fl = (u.flash and u.flash > 0) and min(1, u.flash / 0.12) or 0
    if fl > 0 then dx, rot = dx + sin(t * 80) * 3 * s * fl, rot + 0.1 * fl end
    local pop = 1
    if u.summonT and u.summonT < 0.35 then
        local q = u.summonT / 0.35
        pop = q < 0.7 and (q / 0.7) * 1.15 or 1.15 - (q - 0.7) / 0.3 * 0.15
    end
    -- 倒下：0.3 秒内翻成背面，之后背面朝上压暗躺着
    local deadT = u.dead and (u.deadT or 1) or 0
    local face = cos(min(1, deadT / 0.3) * pi)                  -- 1 → -1
    local a = (u.dead and 0.62 or 1) * min(1, (u.summonT or 1) / 0.12)

    softShadow(nvg, x + 2 * s, y + 2 * s, w * 0.62, w * 0.2, a)

    if not isMinion and not u.dead and (u.star or 1) >= 2 then
        local sp = 0.55 + 0.45 * sin(t * ((u.star >= 3) and 5.5 or 3.5) + (u.slot or 1))
        if (u.star or 1) >= 4 then
            nvgBeginPath(nvg); nvgEllipse(nvg, x, y, w * (0.84 + 0.08 * sp), w * 0.32)
            nvgFillColor(nvg, nvgRGBA(255, 96, 86, floor(58 * sp))); nvgFill(nvg)
            nvgStrokeColor(nvg, nvgRGBA(255, 214, 96, floor(235 * sp))); nvgStrokeWidth(nvg, 2.6 * s); nvgStroke(nvg)
        elseif u.star >= 3 then
            nvgBeginPath(nvg); nvgEllipse(nvg, x, y, w * (0.76 + 0.06 * sp), w * 0.28)
            nvgFillColor(nvg, nvgRGBA(255, 206, 86, floor(46 * sp))); nvgFill(nvg)
            nvgStrokeColor(nvg, nvgRGBA(255, 224, 120, floor(210 * sp))); nvgStrokeWidth(nvg, 2.2 * s); nvgStroke(nvg)
        else
            nvgBeginPath(nvg); nvgEllipse(nvg, x, y, w * 0.68, w * 0.23)
            nvgStrokeColor(nvg, nvgRGBA(246, 198, 96, floor(150 * sp))); nvgStrokeWidth(nvg, 1.5 * s); nvgStroke(nvg)
        end
    end
    if u.mount and Config.MOUNTS and Config.MOUNTS[u.mount] and not u.dead then
        local mc = Config.MOUNTS[u.mount].col or PAL.luck
        local mp = 0.6 + 0.4 * sin(t * 4.5 + (u.slot or 1))
        nvgBeginPath(nvg); nvgEllipse(nvg, x, y + 2 * s, w * 0.80, w * 0.27)
        nvgStrokeColor(nvg, col(mc, 0.72 * mp)); nvgStrokeWidth(nvg, 1.8 * s); nvgStroke(nvg)
    end

    local skinAura = findSkinAura(skinId)
    if skinAura and not u.dead then
        local p = 0.55 + 0.45 * sin(t * 5 + (u.slot or 1))
        nvgBeginPath(nvg); nvgEllipse(nvg, x, y, w * 0.66, w * 0.24)
        nvgStrokeColor(nvg, col(skinAura, 0.75 * p)); nvgStrokeWidth(nvg, 1.8 * s); nvgStroke(nvg)
    end
    if (rally or (u.buffT and u.buffT > 0)) and not u.dead then
        local p = 0.5 + 0.5 * sin(t * 8)
        local bc = (u.buffT and u.buffT > 0) and Config.FACES.bard.color or PAL.luck
        nvgBeginPath(nvg); nvgEllipse(nvg, x, y, w * (0.7 + 0.08 * p), w * (0.26 + 0.03 * p))
        nvgStrokeColor(nvg, col(bc, 0.82)); nvgStrokeWidth(nvg, 2 * s); nvgStroke(nvg)
    end
    if u.shield and u.shield > 0 and not u.dead then
        local sp = 0.65 + 0.35 * sin(t * 6)
        nvgBeginPath(nvg); nvgRoundedRect(nvg, x - w / 2 - 3 * s, y - h - 3 * s, w + 6 * s, h + 6 * s, w * 0.1)
        nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, y - h, 0, y, nvgRGBA(120, 210, 255, floor(26 * sp)), nvgRGBA(140, 225, 255, floor(70 * sp))))
        nvgFill(nvg)
        nvgStrokeColor(nvg, nvgRGBA(170, 238, 255, floor(170 * sp))); nvgStrokeWidth(nvg, 1.4 * s); nvgStroke(nvg)
    end

    nvgSave(nvg)
    nvgTranslate(nvg, x + dx, y + dy)
    nvgRotate(nvg, rot)
    nvgScale(nvg, pop * max(0.02, math.abs(face)), pop * sy)
    if a < 1 then nvgGlobalAlpha(nvg, a) end
    if face < 0 then
        drawCardBack(nvg, w, h)
    else
        local texKey = "unit_" .. u.type .. (u.star >= 3 and not isMinion and Assets.Path("unit_" .. u.type .. "_awaken") and "_awaken" or "")
        if u.divine then texKey = "unit_divine" end
        drawCardPlate(nvg, w, h, PAL.woodDark)
        drawCardPortrait(nvg, texKey, w, h, ALLY_WIN, 1, mixWhite(c, 0.22), col(c, 1, 0.42), fl, function(wx, wy, ww, wh)
            Art.DrawFace(nvg, u.type, wx + ww / 2, wy + wh * 0.5, wh * 0.26, 1)     -- 程序化兜底：兵种徽记当形象
        end)
        if not Assets.Draw(nvg, "card_frame_ally", -w / 2, -h, w, h, 1) then
            drawCardFrameFallback(nvg, w, h, ALLY_WIN, false)
        end
        -- 花色徽记嵌在封面左上角（镀金则呈金边双花色王冠徽记，副花色在右上角）
        local sx, sy = -w / 2 + w * ALLY_SEAL[1], -h + h * ALLY_SEAL[2]
        fillCircle(nvg, sx, sy, w * 0.105, u.gilded and nvgRGBA(255, 232, 152, 255) or col(PAL.ivory))
        nvgBeginPath(nvg); nvgCircle(nvg, sx, sy, w * 0.105)
        nvgStrokeColor(nvg, col(u.gilded and PAL.luck or PAL.brassDark)); nvgStrokeWidth(nvg, max(1, w * (u.gilded and 0.026 or 0.018))); nvgStroke(nvg)
        Art.Suit(nvg, u.suit, sx, sy, w * 0.072, 1)
        if u.gilded and u.suit2 then
            local sx2 = w / 2 - w * ALLY_SEAL[1]
            fillCircle(nvg, sx2, sy, w * 0.105, nvgRGBA(255, 232, 152, 255))
            nvgBeginPath(nvg); nvgCircle(nvg, sx2, sy, w * 0.105)
            nvgStrokeColor(nvg, col(PAL.luck)); nvgStrokeWidth(nvg, max(1, w * 0.026)); nvgStroke(nvg)
            Art.Suit(nvg, u.suit2, sx2, sy, w * 0.072, 1)
        end
        -- 2★/3★/4★ 镶金或红金圣辉边框，所有星级金星统一嵌在卡牌底边正中
        if (u.star or 1) >= 4 then
            nvgBeginPath(nvg); nvgRoundedRect(nvg, -w / 2 + 1, -h + 1, w - 2, h - 2, w * 0.09)
            nvgStrokeColor(nvg, nvgRGBA(255, 92, 76, 235)); nvgStrokeWidth(nvg, 2.6); nvgStroke(nvg)
            nvgBeginPath(nvg); nvgRoundedRect(nvg, -w / 2 - 1, -h - 1, w + 2, h + 2, w * 0.1)
            nvgStrokeColor(nvg, col(PAL.luck, 0.95)); nvgStrokeWidth(nvg, 1.8); nvgStroke(nvg)
        elseif (u.star or 1) >= 2 then
            local ga = u.star >= 3 and 0.78 or 0.48
            nvgBeginPath(nvg); nvgRoundedRect(nvg, -w / 2 + 1, -h + 1, w - 2, h - 2, w * 0.09)
            nvgStrokeColor(nvg, col(PAL.luck, ga)); nvgStrokeWidth(nvg, (u.star >= 3 and 2.2 or 1.4)); nvgStroke(nvg)
        end
        if u.gilded and not isMinion then
            nvgBeginPath(nvg); nvgRoundedRect(nvg, -w / 2 + 2.5, -h + 2.5, w - 5, h - 5, w * 0.08)
            nvgStrokeColor(nvg, nvgRGBA(255, 232, 128, 195)); nvgStrokeWidth(nvg, 1.3); nvgStroke(nvg)
        end
        if not isMinion then
            local sr = w * ((u.star or 1) >= 4 and 0.105 or ((u.star or 1) == 3 and 0.115 or ((u.star or 1) == 2 and 0.106 or 0.098)))
            Art.DrawStars(nvg, u.star or 1, 0, -h * 0.055, sr, 1, false)
        end
        -- 坐骑徽章贴在英雄牌左下边缘（不遮挡头像）
        if u.mount and Config.MOUNTS and Config.MOUNTS[u.mount] and not isMinion then
            local mDef = Config.MOUNTS[u.mount]
            local mr = max(6.5, w * 0.165)
            local mx, my = -w / 2 + w * 0.08, -h * 0.26
            fillCircle(nvg, mx, my, mr, nvgRGBA(24, 16, 32, 236))
            nvgBeginPath(nvg); nvgCircle(nvg, mx, my, mr)
            nvgStrokeColor(nvg, col(mDef.col or PAL.luck)); nvgStrokeWidth(nvg, max(1.2, w * 0.024)); nvgStroke(nvg)
            Art.DrawIcon(nvg, mDef.icon or u.mount, mx, my, mr * 0.84, 1)
        end
        -- 贴在英雄牌右侧边缘的装备徽章（最多 2 个）
        if u.equips and #u.equips > 0 then
            local er = max(6, w * 0.155)
            local ex = w / 2 - w * 0.08
            for idx, eid in ipairs(u.equips) do
                if idx > 2 then break end
                local eq = Config.EQUIPS and Config.EQUIPS[eid]
                local ey = -h + h * (0.28 + (idx - 1) * 0.27)
                fillCircle(nvg, ex, ey, er, nvgRGBA(24, 16, 32, 232))
                nvgBeginPath(nvg); nvgCircle(nvg, ex, ey, er)
                nvgStrokeColor(nvg, col((eq and eq.col) or PAL.luck)); nvgStrokeWidth(nvg, max(1.1, w * 0.022)); nvgStroke(nvg)
                Art.DrawIcon(nvg, (eq and eq.icon) or eid, ex, ey, er * 0.80, 1)
            end
        end
        -- 3★ 晋升：紫金双层边框
        if u.promo and not isMinion then
            local pp = 0.7 + 0.3 * sin(t * 4 + (u.slot or 1))
            nvgBeginPath(nvg); nvgRoundedRect(nvg, -w / 2 - 1.5, -h - 1.5, w + 3, h + 3, w * 0.1)
            nvgStrokeColor(nvg, nvgRGBA(186, 110, 255, floor(230 * pp))); nvgStrokeWidth(nvg, 2.2); nvgStroke(nvg)
        end
        -- 吸收等级徽章（卡牌顶边正中，不被相邻卡牌遮挡）
        if (u.absorbLv or 0) > 0 and not isMinion then
            local br = max(7, w * 0.16)
            local bx, by = 0, -h - br * 0.15
            fillCircle(nvg, bx, by, br, nvgRGBA(96, 40, 150, 245))
            nvgBeginPath(nvg); nvgCircle(nvg, bx, by, br)
            nvgStrokeColor(nvg, nvgRGBA(255, 214, 120, 255)); nvgStrokeWidth(nvg, max(1.2, w * 0.024)); nvgStroke(nvg)
            local lv = min(u.absorbLv, 30)
            ABSORB_TXT[lv] = ABSORB_TXT[lv] or ("+" .. lv)
            Art.Text(nvg, bx, by, ABSORB_TXT[lv], br * 1.15, PAL.text, 1)
        end
    end
    nvgRestore(nvg)

    if u.ultFlash and u.ultFlash > 0 and not u.dead then
        local uf = min(1, u.ultFlash / 0.55)
        nvgBeginPath(nvg); nvgRoundedRect(nvg, x - w / 2 - 4 * s, y - h - 4 * s, w + 8 * s, h + 8 * s, w * 0.12)
        nvgFillColor(nvg, nvgRGBA(255, 214, 86, floor(92 * uf))); nvgFill(nvg)
        nvgStrokeColor(nvg, nvgRGBA(255, 232, 130, floor(245 * uf))); nvgStrokeWidth(nvg, 2.6 * s); nvgStroke(nvg)
    end
    if not u.dead and not u.merging then
        local maxHp = max(1, u.maxHp or 1)
        local hpK = u.hp / maxHp
        local hpCol = hpK > 0.5 and PAL.good or (hpK > 0.25 and PAL.luck or PAL.bad)
        local shK = (u.shield and u.shield > 0) and min(1, u.shield / maxHp) or 0
        Art.HpBar(nvg, x, y + 4 * s, w * 0.86, (isMinion and 3.5 or 4.5) * s, hpK, hpCol, shK)
        if not isMinion and (u.star or 1) >= 3 then
            local maxM = max(1, Config.ULT_MANA_MAX or 100)
            local mk = max(0, min(1, (u.mana or 0) / maxM))
            local mw, mh, my = w * 0.86, 2.6 * s, y + 9.4 * s
            nvgBeginPath(nvg); nvgRoundedRect(nvg, x - mw / 2 - 0.8, my - 0.8, mw + 1.6, mh + 1.6, mh * 0.5 + 0.8)
            nvgFillColor(nvg, nvgRGBA(12, 14, 28, 220)); nvgFill(nvg)
            if mk > 0 then
                nvgBeginPath(nvg); nvgRoundedRect(nvg, x - mw / 2, my, mw * mk, mh, mh * 0.5)
                nvgFillColor(nvg, mk >= 0.9 and col(PAL.luck) or nvgRGBA(78, 196, 255, 250)); nvgFill(nvg)
            end
        end
    end
end

function Art.HpBar(nvg, cx, cy, w, h, k, c, shieldK)
    k = max(0, min(1, k))
    nvgBeginPath(nvg); nvgRoundedRect(nvg, cx - w / 2 - 1, cy - 1, w + 2, h + 2, h * 0.5 + 1)
    nvgFillColor(nvg, nvgRGBA(16, 10, 22, 220)); nvgFill(nvg)
    if k > 0 then
        nvgBeginPath(nvg); nvgRoundedRect(nvg, cx - w / 2, cy, w * k, h, h * 0.5)
        nvgFillColor(nvg, col(c)); nvgFill(nvg)
    end
    if shieldK and shieldK > 0 then
        local sk = min(1, shieldK)
        local sw = w * sk
        local sh = max(1.8, h * 0.45)
        nvgBeginPath(nvg); nvgRoundedRect(nvg, cx - w / 2, cy, sw, sh, sh * 0.4)
        nvgFillColor(nvg, nvgRGBA(110, 226, 255, 240)); nvgFill(nvg)
        nvgBeginPath(nvg); nvgRoundedRect(nvg, cx - w / 2, cy, sw, max(1, h * 0.22), h * 0.2)
        nvgFillColor(nvg, nvgRGBA(224, 250, 255, 250)); nvgFill(nvg)
    end
end

---------------------------------------------------------------------------
-- 厄运军：同样是卡牌（形象 + 黑铁荆棘封面），整张卡压过来
---------------------------------------------------------------------------
local function eyes(nvg, x, y, r, gap, glow)
    for side = -1, 1, 2 do
        local ex = x + side * gap
        fillCircle(nvg, ex, y, r, nvgRGBA(255, 255, 255, 255))
        fillCircle(nvg, ex + side * r * 0.15, y + r * 0.2, r * 0.55, glow or col(PAL.ink))
    end
end

--- 程序化敌人形象（无贴图时兜底），以 (x, y) 为身体中心
local function drawEnemyShape(nvg, e, x, y, R, t, fl)
    local doom = PAL.doom
    if e.kind == "slime" then
        local w = 1 + 0.08 * sin(t * 6 + e.phase)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, x - R * w, y + R * 0.7)
        nvgBezierTo(nvg, x - R * w * 1.1, y - R * 0.4, x - R * 0.5, y - R * 1.05 / w, x, y - R * 1.05 / w)
        nvgBezierTo(nvg, x + R * 0.5, y - R * 1.05 / w, x + R * w * 1.1, y - R * 0.4, x + R * w, y + R * 0.7)
        nvgClosePath(nvg)
        nvgFillPaint(nvg, nvgLinearGradient(nvg, x, y - R, x, y + R * 0.7, mixWhite(doom, 0.25 + fl), col(doom, 1, 0.65 + fl)))
        nvgFill(nvg)
        eyes(nvg, x, y - R * 0.1, R * 0.22, R * 0.34)
    elseif e.kind == "skeleton" then
        nvgBeginPath(nvg); nvgRoundedRect(nvg, x - R * 0.5, y - R * 0.2, R, R * 0.9, R * 0.2); nvgFillColor(nvg, col(PAL.doomDark)); nvgFill(nvg)
        fillCircle(nvg, x, y - R * 0.65, R * 0.62, mixWhite(bone, fl))
        local gl = 0.7 + 0.3 * sin(t * 7 + e.phase)
        fillCircle(nvg, x - R * 0.24, y - R * 0.68, R * 0.17, col(PAL.doom, gl, 1.4))
        fillCircle(nvg, x + R * 0.24, y - R * 0.68, R * 0.17, col(PAL.doom, gl, 1.4))
    elseif e.kind == "bat" or e.kind == "imp" then
        fillCircle(nvg, x, y, R * 0.62, mixWhite(PAL.doom, fl * 0.8, 1))
        fillCircle(nvg, x - R * 0.2, y - R * 0.05, R * 0.13, col(e.kind == "imp" and PAL.luck or PAL.bad))
        fillCircle(nvg, x + R * 0.2, y - R * 0.05, R * 0.13, col(e.kind == "imp" and PAL.luck or PAL.bad))
    elseif e.kind == "swarm" then
        fillCircle(nvg, x - R * 0.48, y - R * 0.25, R * 0.34, mixWhite(PAL.luck, 0.2 + fl, 0.55))
        fillCircle(nvg, x + R * 0.48, y - R * 0.25, R * 0.34, mixWhite(PAL.luck, 0.2 + fl, 0.55))
        fillCircle(nvg, x, y, R * 0.56, mixWhite(PAL.doom, fl * 0.7, 1))
        eyes(nvg, x, y - R * 0.08, R * 0.16, R * 0.24, col(PAL.luck))
    elseif e.kind == "armored" then
        nvgBeginPath(nvg); nvgRoundedRect(nvg, x - R * 0.72, y - R * 0.75, R * 1.44, R * 1.5, R * 0.22)
        nvgFillColor(nvg, nvgRGBA(clamp255(95 + fl * 120), clamp255(108 + fl * 120), clamp255(128 + fl * 110), 255)); nvgFill(nvg)
        nvgStrokeColor(nvg, nvgRGBA(205, 220, 240, 230)); nvgStrokeWidth(nvg, max(1, R * 0.12)); nvgStroke(nvg)
        nvgBeginPath(nvg); nvgRect(nvg, x - R * 0.42, y - R * 0.24, R * 0.84, R * 0.18)
        nvgFillColor(nvg, col(PAL.doom, 1, 1.3)); nvgFill(nvg)
    elseif e.kind == "drake" then
        local flap = sin(t * 9 + (e.phase or 0)) * R * 0.22
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, x, y); nvgLineTo(nvg, x - R * 1.15, y - R * 0.55 + flap); nvgLineTo(nvg, x - R * 0.65, y + R * 0.35)
        nvgMoveTo(nvg, x, y); nvgLineTo(nvg, x + R * 1.15, y - R * 0.55 + flap); nvgLineTo(nvg, x + R * 0.65, y + R * 0.35)
        nvgFillColor(nvg, mixWhite(PAL.doom, fl * 0.5, 0.92)); nvgFill(nvg)
        fillCircle(nvg, x, y - R * 0.1, R * 0.58, mixWhite(PAL.doomDark, fl * 0.7, 1))
        eyes(nvg, x, y - R * 0.18, R * 0.16, R * 0.25, col(PAL.luck))
    elseif e.kind == "burrower" then
        fillCircle(nvg, x, y + R * 0.18, R * 0.62, mixWhite(PAL.doomDark, fl * 0.7, 1))
        fillCircle(nvg, x, y - R * 0.26, R * 0.54, mixWhite(PAL.bad, fl * 0.6, 1))
        eyes(nvg, x, y - R * 0.32, R * 0.16, R * 0.24, col(PAL.luck))
    elseif e.kind == "boss" then
        nvgBeginPath(nvg); nvgRoundedRect(nvg, x - R, y - R, R * 2, R * 2, R * 0.3)
        nvgFillColor(nvg, col(PAL.doomDark, 1, 0.9 + fl)); nvgFill(nvg)
        fillCircle(nvg, x, y, R * 0.42, nvgRGBA(255, 240, 220, 255))
        fillCircle(nvg, x, y, R * 0.22, col(PAL.bad))
    end
end

local BADGE_AIR_TEXT   = { 170, 240, 255, 255 }
local BADGE_ARMOR_TEXT = { 220, 232, 248, 255 }
local BADGE_DIVER_TEXT = { 255, 196, 196, 255 }

function Art.DrawEnemy(nvg, e, x, y, s, t)
    local R = e.radius * s
    local w = (ENEMY_CARD_W[e.kind] or 44) * s
    local h = w * 1.38
    local fl = (e.flash and e.flash > 0) and min(1, e.flash / 0.12) or 0
    local k = e.atkAnim and e.atkAnim / 0.18 or 0
    local lunge = k > 0 and sin(k * pi) or 0                     -- 扑击：整张卡往前撞
    local fly = e.flying and true or false
    local wob = e.isBoss and sin(t * 2) * 0.03 or (fly and sin(t * 14 + e.phase) * 0.07 or sin(t * 6 + e.phase) * 0.035)
    local dx = fl > 0 and sin(t * 80) * 3 * s * fl or 0          -- 受击抖动
    local dy = lunge * 9 * s - (fly and sin(t * 4 + e.phase) * 3 * s or 0)
    local by = y + R * 0.9                                       -- 卡牌底边落在原来的身体下缘

    -- 落影：飞行单位离桌面更高，影子更远更淡
    if fly then softShadow(nvg, x + 7 * s, by + 9 * s, w * 0.5, w * 0.16, 0.55)
    else softShadow(nvg, x + 2 * s, by + 2 * s, w * 0.6, w * 0.2, 1) end

    if e.isBoss then
        local aura = 0.5 + 0.5 * sin(t * 3)
        nvgBeginPath(nvg); nvgCircle(nvg, x, by - h * 0.5, h * 0.72)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, x, by - h * 0.5, h * 0.3, h * 0.72, col(PAL.doom, 0.5 * aura), col(PAL.doom, 0)))
        nvgFill(nvg)
    end

    nvgSave(nvg)
    nvgTranslate(nvg, x + dx, by + dy)
    nvgRotate(nvg, wob)
    nvgScale(nvg, 1 + fl * 0.06, 1 + lunge * 0.05)
    drawCardPlate(nvg, w, h, FRAME_DARK_BOTTOM)
    drawCardPortrait(nvg, "enemy_" .. e.kind, w, h, ENEMY_WIN, ENEMY_FIT[e.kind] or 1,
        col(PAL.doom, 1, 0.75), col(FRAME_DARK_BOTTOM), fl, function(wx, wy, ww, wh)
            drawEnemyShape(nvg, e, wx + ww / 2, wy + wh * 0.58, min(ww, wh) * 0.46, t, fl)
        end)
    if not Assets.Draw(nvg, "card_frame_enemy", -w / 2, -h, w, h, 1) then
        drawCardFrameFallback(nvg, w, h, ENEMY_WIN, true)
    end
    if e.ai == "siege" or e.ai == "air" or fly then
        local gp = 0.55 + 0.45 * sin(t * 5.2 + (e.phase or 0))
        local cy = -h * 0.50
        local auraR = w * 0.42
        local cr, cg, cb = fly and 110 or 255, fly and 220 or 108, fly and 255 or 54
        nvgBeginPath(nvg); nvgCircle(nvg, 0, cy, auraR)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, 0, cy, auraR * 0.08, auraR,
            nvgRGBA(cr, cg, cb, floor(96 * gp)), nvgRGBA(cr, cg, cb, 0)))
        nvgFill(nvg)
        local dr = w * (0.17 + 0.035 * gp)
        local ir = dr * 0.34
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, 0, cy - dr); nvgLineTo(nvg, ir, cy - ir)
        nvgLineTo(nvg, dr, cy);     nvgLineTo(nvg, ir, cy + ir)
        nvgLineTo(nvg, 0, cy + dr); nvgLineTo(nvg, -ir, cy + ir)
        nvgLineTo(nvg, -dr, cy);    nvgLineTo(nvg, -ir, cy - ir)
        nvgClosePath(nvg)
        nvgFillColor(nvg, nvgRGBA(255, 244, 210, floor(150 * gp))); nvgFill(nvg)
        nvgStrokeColor(nvg, nvgRGBA(cr, cg, cb, floor(220 * gp))); nvgStrokeWidth(nvg, max(1, s)); nvgStroke(nvg)
        fillCircle(nvg, 0, cy, dr * 0.24, nvgRGBA(255, 255, 240, floor(210 * gp)))
    end
    if e.isBoss then
        Art.DrawStars(nvg, 3, 0, -h * 0.055, w * 0.095, 1, true)
    else
        local pw, ph = 15 * s, 11 * s
        if fly then
            local px, py = -w / 2 + 1.5 * s, -h + 1.5 * s
            nvgBeginPath(nvg); nvgRoundedRect(nvg, px, py, pw, ph, ph / 2)
            nvgFillColor(nvg, nvgRGBA(20, 74, 108, 232)); nvgFill(nvg)
            nvgStrokeColor(nvg, nvgRGBA(120, 224, 255, 240)); nvgStrokeWidth(nvg, 1.1 * s); nvgStroke(nvg)
            Art.Text(nvg, px + pw / 2, py + ph / 2, "空", 8.5 * s, BADGE_AIR_TEXT, 1)
        end
        local ry = -h + 1.5 * s
        if (e.armor or 0) > 0 then
            local px = w / 2 - pw - 1.5 * s
            nvgBeginPath(nvg); nvgRoundedRect(nvg, px, ry, pw, ph, ph / 2)
            nvgFillColor(nvg, nvgRGBA(58, 72, 98, 235)); nvgFill(nvg)
            nvgStrokeColor(nvg, nvgRGBA(186, 212, 245, 240)); nvgStrokeWidth(nvg, 1.1 * s); nvgStroke(nvg)
            Art.Text(nvg, px + pw / 2, ry + ph / 2, "甲", 8.5 * s, BADGE_ARMOR_TEXT, 1)
            ry = ry + ph + 1.5 * s
        end
        if e.backlineDiver then
            local px = w / 2 - pw - 1.5 * s
            nvgBeginPath(nvg); nvgRoundedRect(nvg, px, ry, pw, ph, ph / 2)
            nvgFillColor(nvg, nvgRGBA(135, 32, 42, 235)); nvgFill(nvg)
            nvgStrokeColor(nvg, nvgRGBA(255, 134, 128, 240)); nvgStrokeWidth(nvg, 1.1 * s); nvgStroke(nvg)
            Art.Text(nvg, px + pw / 2, ry + ph / 2, "突", 8.5 * s, BADGE_DIVER_TEXT, 1)
        end
    end
    nvgRestore(nvg)

    if not e.isBoss and e.hp < e.maxHp then
        local barH = 3.5 * s
        Art.HpBar(nvg, x + dx, by + dy - h - barH - 3.5 * s, w * 0.78, barH, e.hp / e.maxHp, PAL.bad)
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
    assassin     = "unit_assassin",
    cannon       = "unit_cannon",
    necro        = "unit_necro",
    priest       = "unit_priest",
    bard         = "unit_bard",
    plague       = "unit_plague",
    smith        = "unit_smith",
    oracle       = "unit_oracle",
    lich         = "unit_lich",
    myth_paladin     = "unit_myth_paladin",
    myth_frostbow    = "unit_myth_frostbow",
    myth_shadowblade = "unit_myth_shadowblade",
    myth_hellforge   = "unit_myth_hellforge",
    minion       = "unit_minion",
    frost_field  = "field_frost",
    war_forge    = "field_forge",
    spike_trap   = "field_spike",
    arrow_tower  = "field_tower",
    venom_mire   = "field_venom",
    aegis_sanctum= "field_aegis",
    sniper_perch = "field_perch",
    storm_altar  = "field_storm",
    blood_altar  = "field_blood",
    crypt_altar  = "field_crypt",
    field_frost  = "field_frost",
    field_forge  = "field_forge",
    field_spike           = "field_spike",
    field_tower           = "field_tower",
    field_venom           = "field_venom",
    field_aegis           = "field_aegis",
    field_perch           = "field_perch",
    field_storm           = "field_storm",
    field_blood           = "field_blood",
    field_crypt           = "field_crypt",
    equip_blood_blade     = "equip_blood_blade",
    equip_swift_feather   = "equip_swift_feather",
    equip_titan_armor     = "equip_titan_armor",
    equip_crit_dagger     = "equip_crit_dagger",
    equip_arcane_tome     = "equip_arcane_tome",
    equip_thorns_crown    = "equip_thorns_crown",
    equip_venom_blade     = "equip_venom_blade",
    equip_frost_core      = "equip_frost_core",
    equip_storm_coil      = "equip_storm_coil",
    relic_crimson_edge    = "relic_crimson_edge",
    relic_chrono_tome     = "relic_chrono_tome",
    relic_aegis_crown     = "relic_aegis_crown",
    relic_titan_cleaver   = "relic_titan_cleaver",
    relic_gale_fang       = "relic_gale_fang",
    relic_soul_scepter    = "relic_soul_scepter",
    relic_plague_furnace  = "relic_plague_furnace",
    relic_winter_heart    = "relic_winter_heart",
    relic_thunder_wrath   = "relic_thunder_wrath",
    mount_warhorse        = "mount_warhorse",
    mount_bonedragon      = "mount_bonedragon",
    mount_griffin         = "mount_griffin",
    mount_goldcat         = "mount_goldcat",
    mount_tortoise        = "mount_tortoise",
    mount_frostwolf       = "mount_frostwolf",
    mount_pegasus         = "mount_pegasus",
    mount_bloodbear       = "mount_bloodbear",
    mystery_box           = "icon_mystery_box",
    mystery_box_open      = "icon_mystery_box_open",
    equip_bag             = "icon_equip_bag",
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
    guide_book   = "icon_guide_book",
    tutorial_clap = "icon_tutorial_clap",
    music_note   = "icon_music_note",
    sfx_horn     = "icon_sfx_horn",
    haptic_tap   = "icon_haptic_tap",
    cloud_sync   = "icon_cloud_sync",
    gift_box     = "icon_gift_box",
    notice_scroll = "icon_notice_scroll",
    home_house   = "icon_home_house",
    title_swords = "icon_title_swords",
    title_cards  = "icon_title_cards",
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
    elseif type(kind) == "string" and kind:sub(1, 6) == "relic_" then
        fillCircle(nvg, cx, cy, r * 0.84, nvgRGBA(168, 36, 46, clamp255(255 * a)))
        nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, r * 0.84)
        nvgStrokeColor(nvg, col(PAL.luck, a)); nvgStrokeWidth(nvg, max(1.4, r * 0.14)); nvgStroke(nvg)
        starPath(nvg, cx, cy, r * 0.52, 0.45); nvgFillColor(nvg, col(PAL.luck, a)); nvgFill(nvg)
    elseif type(kind) == "string" and kind:sub(1, 6) == "mount_" then
        local m = Config.MOUNTS and Config.MOUNTS[kind]
        fillCircle(nvg, cx, cy, r * 0.84, col((m and m.col) or PAL.brass, a))
        nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, r * 0.84)
        nvgStrokeColor(nvg, col(PAL.ink, a)); nvgStrokeWidth(nvg, max(1.2, r * 0.14)); nvgStroke(nvg)
        nvgBeginPath(nvg); nvgMoveTo(nvg, cx - r * 0.45, cy + r * 0.25); nvgLineTo(nvg, cx, cy - r * 0.5); nvgLineTo(nvg, cx + r * 0.45, cy + r * 0.25); nvgClosePath(nvg)
        nvgFillColor(nvg, col(PAL.text, a)); nvgFill(nvg)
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

local RANK_LABEL = {
    J = "J", Q = "Q", K = "K", A = "A", S = "S", G = "G", N = "N", P = "P", B = "B",
    TF = "冰", TW = "焰", TS = "刺", TT = "弩", W = "王",
}
function Art.MiniCard(nvg, cx, cy, w, rank, suit, tilt)
    local h = w * 1.4
    local rk = Config.RANKS[rank]
    nvgSave(nvg); nvgTranslate(nvg, cx, cy); nvgRotate(nvg, tilt or 0)
    if rk and rk.field then
        local fc = Config.FACES[rk.field] and Config.FACES[rk.field].color or PAL.brass
        nvgBeginPath(nvg); nvgRoundedRect(nvg, -w / 2, -h / 2, w, h, w * 0.14)
        nvgFillColor(nvg, col(fc, 1, 0.35)); nvgFill(nvg)
        nvgStrokeColor(nvg, col(fc)); nvgStrokeWidth(nvg, 1.4); nvgStroke(nvg)
        Art.DrawIcon(nvg, rk.field, 0, h * 0.08, w * 0.34, 1)
    elseif rk and rk.unit then
        local uc = Config.FACES[rk.unit] and Config.FACES[rk.unit].color or PAL.brass
        nvgBeginPath(nvg); nvgRoundedRect(nvg, -w / 2, -h / 2, w, h, w * 0.14)
        nvgFillColor(nvg, col(PAL.ivory)); nvgFill(nvg)
        nvgBeginPath(nvg); nvgRoundedRect(nvg, -w / 2 + 1.5, -h / 2 + 1.5, w - 3, h - 3, w * 0.1)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, 0, h * 0.08, w * 0.1, h * 0.55, col(uc, 0.32), col(uc, 0.06)))
        nvgFill(nvg)
        nvgStrokeColor(nvg, nvgRGBA(186, 146, 84, 255)); nvgStrokeWidth(nvg, 1.1); nvgStroke(nvg)
        local bw = w * 0.90
        if not Assets.Draw(nvg, "unit_" .. rk.unit, -bw / 2 + w * 0.04, h / 2 - bw - 1.5, bw, bw, 1) then
            Art.DrawIcon(nvg, rk.unit, 0, h * 0.14, w * 0.42, 1)
        end
    elseif not Assets.Draw(nvg, "card_" .. (rank or "J"), -w / 2, -h / 2, w, h, 1, w * 0.12) then
        nvgBeginPath(nvg); nvgRoundedRect(nvg, -w / 2, -h / 2, w, h, w * 0.14)
        nvgFillColor(nvg, col(PAL.ivory)); nvgFill(nvg)
        nvgStrokeColor(nvg, nvgRGBA(120, 96, 70, 255)); nvgStrokeWidth(nvg, 1); nvgStroke(nvg)
    end
    local red = Config.SUITS[suit] and Config.SUITS[suit].red
    nvgFontFace(nvg, Art.FONT_BOLD); nvgFontSize(nvg, w * 0.42)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, (rk and rk.field) and col(PAL.text) or (red and col(PAL.suitRed) or col(PAL.suitBlack)))
    nvgText(nvg, -w * 0.26, -h * 0.32, RANK_LABEL[rank] or "?")
    Art.Suit(nvg, suit, w * 0.24, -h * 0.32, w * 0.13, 1)
    nvgRestore(nvg)
end

local GLYPHS = {
    normal_die  = { { "d", 3 } },
    lead_die    = { { "d", 5 } },
    gold_die    = { { "d", 6 } },
    double_die  = { { "d", 4 }, { "d", 2 } },
    haste_die   = { { "d", 2 }, { "d", 6 } },
    doom_die    = { { "d", 1 } },
    mystery_six = { { "d", 6 } },
    coin_boost  = { { "d", 5 }, { "d", 5 } },
    loose       = { { "d", 1 }, { "d", 3 }, { "d", 6 } },
    pair        = { { "d", 5 }, { "d", 5 } },
    straight    = { { "d", 3 }, { "d", 4 }, { "d", 5 } },
    leopard     = { { "d", 4 }, { "d", 4 }, { "d", 4 } },
    run4        = { { "d", 2 }, { "d", 3 }, { "d", 4 }, { "d", 5 } },
    four        = { { "d", 6 }, { "d", 6 }, { "d", 6 }, { "d", 6 } },
    run5        = { { "d", 1 }, { "d", 2 }, { "d", 3 }, { "d", 4 }, { "d", 5 } },
    five        = { { "d", 5 }, { "d", 5 }, { "d", 5 }, { "d", 5 }, { "d", 5 } },
    lucky       = { { "d", 6 } },
    run6        = { { "d", 1 }, { "d", 2 }, { "d", 3 }, { "d", 4 }, { "d", 5 }, { "d", 6 } },
    sixkind     = { { "d", 6 }, { "d", 6 }, { "d", 6 }, { "d", 6 }, { "d", 6 }, { "d", 6 } },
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

-- 城墙血条文字缓存（仅在血量变化时格式化，渲染零分配）
local lastWallHp, lastWallMax, lastWallTxt = nil, nil, "20 / 20"

--- 城墙血条：直观画在底部城门城墙上
function Art.DrawWallBar(nvg, ox, oy, sx, sy, W, H, wallHp, wallMax)
    local s = min(sx, sy)
    local cur = max(0, floor((wallHp or 0) + 0.5))
    local mx = max(1, floor((wallMax or 1) + 0.5))
    if cur ~= lastWallHp or mx ~= lastWallMax then
        lastWallHp, lastWallMax = cur, mx
        lastWallTxt = cur .. " / " .. mx
    end
    local cx = ox + W * 0.5 * sx
    local cy = oy + (H - 19) * sy
    local barW = W * 0.56 * sx
    local barH = 14 * s
    local x0, y0 = cx - barW * 0.5, cy - barH * 0.5
    local rad = barH * 0.45

    nvgBeginPath(nvg); nvgRoundedRect(nvg, x0 - 2 * s, y0 - 2 * s, barW + 4 * s, barH + 4 * s, rad + 2 * s)
    nvgFillColor(nvg, nvgRGBA(18, 12, 22, 232)); nvgFill(nvg)
    nvgStrokeColor(nvg, col(PAL.brass)); nvgStrokeWidth(nvg, 1.5 * s); nvgStroke(nvg)

    local k = max(0, min(1, (wallHp or 0) / mx))
    if k > 0 then
        local fc = k > 0.5 and PAL.good or (k > 0.25 and PAL.luck or PAL.bad)
        nvgBeginPath(nvg); nvgRoundedRect(nvg, x0, y0, barW * k, barH, rad)
        nvgFillColor(nvg, col(fc)); nvgFill(nvg)
        nvgBeginPath(nvg); nvgRoundedRect(nvg, x0 + 1 * s, y0 + 1 * s, max(0, barW * k - 2 * s), barH * 0.36, rad * 0.6)
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, 58)); nvgFill(nvg)
    end
    Art.DrawIcon(nvg, "heart", x0 - 11 * s, cy, 8.5 * s, 1)
    Art.Text(nvg, cx, cy, lastWallTxt, 11 * s, PAL.text, 1, PAL.ink)
end

-- 地形牌战场变化：一次性预生成的粒子种子（雪花 / 余烬），渲染时只读，零分配
local SNOW, EMBER = {}, {}
do
    local seed = 7
    local function rnd()
        seed = (seed * 1103515245 + 12345) % 2147483648
        return seed / 2147483648
    end
    for i = 1, 42 do SNOW[i] = { x = rnd(), ph = rnd(), sp = 0.55 + rnd() * 0.6, r = 1.2 + rnd() * 1.8, sw = 6 + rnd() * 10 } end
    for i = 1, 34 do EMBER[i] = { x = rnd(), ph = rnd(), sp = 0.45 + rnd() * 0.7, r = 1.0 + rnd() * 1.8, sw = 4 + rnd() * 8 } end
end
local FIELD_CHIP_TEXT = {}   -- [type][level] = "冰原 Lv2"，首次用到时生成一次
local FIELD_SHORT = {
    frost_field   = "冰原", war_forge     = "战阵", spike_trap  = "地刺", arrow_tower = "连弩",
    venom_mire    = "毒沼", aegis_sanctum = "圣坛", sniper_perch= "狙台",
    storm_altar   = "雷坛", blood_altar   = "血坛", crypt_altar = "亡灵",
}

local function fieldChipText(ft, lv)
    local t = FIELD_CHIP_TEXT[ft]
    if not t then t = {}; FIELD_CHIP_TEXT[ft] = t end
    local s = t[lv]
    if not s then s = (FIELD_SHORT[ft] or "地形") .. " Lv" .. lv; t[lv] = s end
    return s
end

--- 寒冰沼泽：全场冷色调 + 冰面车道 + 冰晶边缘 + 飘雪 + 两侧霜冻暗角
local function drawFrostField(nvg, f, ox, oy, sx, sy, s, t)
    local W, H = 360, 420
    local lv = math.min(3, f.level or 1)
    local k = 0.75 + 0.25 * lv
    local fc = Config.FACES.frost_field.color
    -- ① 全场冷色调
    nvgBeginPath(nvg); nvgRect(nvg, ox, oy, W * sx, H * sy)
    nvgFillColor(nvg, nvgRGBA(110, 180, 255, floor(34 * k))); nvgFill(nvg)
    -- ② 冰面车道（敌军必经区）
    local y1, y2 = oy + 75 * sy, oy + 265 * sy
    nvgBeginPath(nvg); nvgRect(nvg, ox, y1, W * sx, y2 - y1)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, ox, y1, ox, y2, nvgRGBA(200, 236, 255, floor(46 * k)), col(fc, 0.30 * k)))
    nvgFill(nvg)
    -- 冰面高光斜纹
    for i = 0, 6 do
        local x0 = ox + ((i * 62 + t * 8) % 420 - 40) * sx
        nvgBeginPath(nvg); nvgMoveTo(nvg, x0, y2); nvgLineTo(nvg, x0 + 38 * sx, y1)
        nvgStrokeColor(nvg, nvgRGBA(235, 248, 255, floor(26 * k))); nvgStrokeWidth(nvg, 6 * s); nvgStroke(nvg)
    end
    -- ③ 冰晶锯齿边缘
    for edge = 0, 1 do
        local ey = edge == 0 and y1 or y2
        local dir = edge == 0 and -1 or 1
        nvgBeginPath(nvg)
        for i = 0, 24 do
            local x = ox + i * 15 * sx
            local hgt = (5 + ((i * 7) % 5) * 2) * s * dir
            if i == 0 then nvgMoveTo(nvg, x, ey) end
            nvgLineTo(nvg, x + 7.5 * sx, ey + hgt)
            nvgLineTo(nvg, x + 15 * sx, ey)
        end
        nvgFillColor(nvg, nvgRGBA(225, 245, 255, floor(150 * k))); nvgFill(nvg)
    end
    -- ④ 两侧霜冻暗角
    local vw = 46 * sx
    nvgBeginPath(nvg); nvgRect(nvg, ox, oy, vw, H * sy)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, ox, 0, ox + vw, 0, nvgRGBA(230, 246, 255, floor(110 * k)), nvgRGBA(230, 246, 255, 0)))
    nvgFill(nvg)
    nvgBeginPath(nvg); nvgRect(nvg, ox + W * sx - vw, oy, vw, H * sy)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, ox + W * sx, 0, ox + W * sx - vw, 0, nvgRGBA(230, 246, 255, floor(110 * k)), nvgRGBA(230, 246, 255, 0)))
    nvgFill(nvg)
    -- ⑤ 飘雪
    local n = 18 + lv * 8
    for i = 1, math.min(n, #SNOW) do
        local p = SNOW[i]
        local yy = ((p.ph + t * p.sp * 0.12) % 1) * H
        local xx = p.x * W + sin(t * 1.3 + p.ph * 6.28) * p.sw
        fillCircle(nvg, ox + xx * sx, oy + yy * sy, p.r * s, nvgRGBA(255, 255, 255, 210))
    end
end

--- 烈焰战阵：全场暖色调 + 我方阵地火光 + 底部火焰光幕 + 上升余烬
local function drawWarForge(nvg, f, ox, oy, sx, sy, s, t)
    local W, H = 360, 420
    local lv = math.min(3, f.level or 1)
    local k = 0.75 + 0.25 * lv
    local fc = Config.FACES.war_forge.color
    local flick = 0.85 + 0.15 * sin(t * 9) * sin(t * 5.3)
    -- ① 全场暖色调
    nvgBeginPath(nvg); nvgRect(nvg, ox, oy, W * sx, H * sy)
    nvgFillColor(nvg, nvgRGBA(255, 120, 40, floor(26 * k))); nvgFill(nvg)
    -- ② 我方阵地火光
    local y1, y2 = oy + 225 * sy, oy + 392 * sy
    nvgBeginPath(nvg); nvgRect(nvg, ox, y1, W * sx, y2 - y1)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, ox, y1, ox, y2, col(fc, 0.0), col(fc, 0.36 * k * flick)))
    nvgFill(nvg)
    -- ③ 底部火焰光幕（波浪火舌）
    local by = oy + 392 * sy
    nvgBeginPath(nvg); nvgMoveTo(nvg, ox, by)
    for i = 0, 24 do
        local x = ox + i * 15 * sx
        local hgt = (16 + 10 * sin(t * 6 + i * 1.7) + 6 * sin(t * 3.1 + i)) * s * k
        nvgLineTo(nvg, x + 7.5 * sx, by - hgt)
        nvgLineTo(nvg, x + 15 * sx, by - hgt * 0.35)
    end
    nvgLineTo(nvg, ox + W * sx, by); nvgClosePath(nvg)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, ox, by - 30 * s, ox, by, nvgRGBA(255, 210, 90, floor(40 * k)), nvgRGBA(255, 96, 30, floor(170 * k))))
    nvgFill(nvg)
    -- ④ 上升余烬
    local n = 14 + lv * 8
    for i = 1, math.min(n, #EMBER) do
        local p = EMBER[i]
        local prog = (p.ph + t * p.sp * 0.16) % 1
        local yy = 392 - prog * 260
        local xx = p.x * W + sin(t * 2 + p.ph * 6.28) * p.sw
        local a = floor(230 * (1 - prog))
        fillCircle(nvg, ox + xx * sx, oy + yy * sy, p.r * s * (1.2 - prog * 0.5), nvgRGBA(255, 180 - floor(prog * 90), 60, a))
    end
end

--- 穿刺地刺：铁板机关带 + 铆钉 + 周期弹刺
local function drawSpikeTrap(nvg, f, b, ox, oy, sx, sy, s, t)
    local fc = Config.FACES.spike_trap.color
    local pulse = (f.anim and f.anim > 0) and (f.anim / 0.35) or 0
    local y1, y2 = oy + 190 * sy, oy + 236 * sy
    nvgBeginPath(nvg); nvgRoundedRect(nvg, ox + 8 * sx, y1, 344 * sx, y2 - y1, 4 * s)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, ox, y1, ox, y2, nvgRGBA(96, 92, 104, 200), nvgRGBA(48, 44, 56, 210)))
    nvgFill(nvg)
    nvgStrokeColor(nvg, col(fc, 0.6 + 0.4 * pulse)); nvgStrokeWidth(nvg, 2 * s); nvgStroke(nvg)
    for i = 0, 17 do
        local rx = ox + (18 + i * 19) * sx
        fillCircle(nvg, rx, y1 + 5 * sy, 1.6 * s, nvgRGBA(200, 204, 214, 220))
        fillCircle(nvg, rx, y2 - 5 * sy, 1.6 * s, nvgRGBA(200, 204, 214, 220))
    end
    if pulse > 0 then
        nvgBeginPath(nvg); nvgRect(nvg, ox + 8 * sx, y1 - 10 * s, 344 * sx, (y2 - y1) + 20 * s)
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, floor(60 * pulse))); nvgFill(nvg)
    end
    for i = 1, 5 do
        local px = ox + (36 + (i - 1) * 72) * sx
        local py = oy + 213 * sy - pulse * 7 * s
        Art.DrawIcon(nvg, "spike_trap", px, py, (15 + pulse * 4) * s, 1)
    end
end

--- 齿轮连弩：右侧机关塔 + 光环 + 瞄准扫描线
local function drawArrowTower(nvg, f, b, ox, oy, sx, sy, s, t)
    local tx = ox + (360 - 22) * sx
    local ty = oy + (b.BACK_Y - 14) * sy
    local rec = (f.anim and f.anim > 0) and (f.anim / 0.18) or 0
    local sweep = sin(t * 1.4) * 0.6 - 1.57
    nvgBeginPath(nvg); nvgMoveTo(nvg, tx, ty)
    nvgLineTo(nvg, tx + cos(sweep - 0.08) * 230 * s, ty + sin(sweep - 0.08) * 230 * s)
    nvgLineTo(nvg, tx + cos(sweep + 0.08) * 230 * s, ty + sin(sweep + 0.08) * 230 * s)
    nvgClosePath(nvg)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, tx, ty, 10 * s, 230 * s, col(PAL.luck, 0.22), col(PAL.luck, 0)))
    nvgFill(nvg)
    nvgBeginPath(nvg); nvgCircle(nvg, tx, ty, 24 * s)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, tx, ty, 4 * s, 24 * s, col(PAL.luck, 0.45), col(PAL.luck, 0)))
    nvgFill(nvg)
    Art.DrawIcon(nvg, "arrow_tower", tx, ty + rec * 3 * s, 22 * s, 1)
end

--- 左上角「生效中的地形」状态胶囊（图标 + 名称 + 等级）
local function drawFieldChips(nvg, b, ox, oy, sx, sy, s)
    local n = #(b.fields or {})
    if n == 0 then return end
    local cx, cy = ox + 6 * s, oy + 46 * sy
    for i, f in ipairs(b.fields) do
        local fc = (Config.FACES[f.type] and Config.FACES[f.type].color) or PAL.luck
        local w, h = 70 * s, 20 * s
        local y = cy + (i - 1) * (h + 4 * s)
        nvgBeginPath(nvg); nvgRoundedRect(nvg, cx, y, w, h, h / 2)
        nvgFillColor(nvg, nvgRGBA(28, 18, 12, 205)); nvgFill(nvg)
        nvgStrokeColor(nvg, col(fc, 0.95)); nvgStrokeWidth(nvg, 1.4 * s); nvgStroke(nvg)
        Art.DrawIcon(nvg, f.type, cx + h / 2 + 1 * s, y + h / 2, 7.5 * s, 1)
        Art.Text(nvg, cx + w / 2 + 8 * s, y + h / 2, fieldChipText(f.type, f.level or 1), 9.5 * s, PAL.text, 1)
    end
end

local THREAT_LABEL_CACHE = {}
--- 英雄/骸卫嘲讽光环可视化（展示实际嘲讽半径，直观辨识空挡漏怪风险）
function Art.DrawTauntRings(nvg, b, ox, oy, sx, sy, s, t)
    local fn = b and b.UnitTauntRadius
    if not fn then return end
    local pulse = 0.78 + 0.22 * sin((t or 0) * 2.6)
    for _, u in ipairs(b.units or {}) do
        if not u.dead and not u.merging then
            local r = fn(u)
            if r and r > 0 then
                local cx, cy = ox + u.x * sx, oy + (u.y - 24) * sy
                local rx, ry = r * sx, r * sy
                nvgBeginPath(nvg); nvgEllipse(nvg, cx, cy, rx, ry)
                nvgFillPaint(nvg, nvgRadialGradient(nvg, cx, cy, min(rx, ry) * 0.55, max(rx, ry),
                    nvgRGBA(110, 195, 255, 0), nvgRGBA(110, 195, 255, floor(24 * pulse))))
                nvgFill(nvg)
                nvgStrokeColor(nvg, nvgRGBA(138, 214, 255, floor(125 * pulse)))
                nvgStrokeWidth(nvg, 1.6 * s)
                nvgStroke(nvg)
            end
        end
    end
    for _, m in ipairs(b.minions or {}) do
        if not m.dead then
            local r = fn(m)
            if r and r > 0 then
                local cx, cy = ox + m.x * sx, oy + (m.y - 16) * sy
                nvgBeginPath(nvg); nvgEllipse(nvg, cx, cy, r * sx, r * sy)
                nvgStrokeColor(nvg, nvgRGBA(182, 160, 224, floor(68 * pulse)))
                nvgStrokeWidth(nvg, 1.05 * s)
                nvgStroke(nvg)
            end
        end
    end
end

--- 左上角「下波敌情预警」状态胶囊（零每帧分配）
function Art.DrawWaveThreats(nvg, wave, ox, oy, sx, sy, s)
    local threats = Config.WaveThreats and Config.WaveThreats(wave)
    if not threats or #threats == 0 then return end
    local cx, cy = ox + 6 * s, oy + 46 * sy
    local w, h = 76 * s, 20 * s
    for i = 1, #threats do
        local th = threats[i]
        local y = cy + (i - 1) * (h + 4 * s)
        local txt = THREAT_LABEL_CACHE[th.key]
        if not txt then
            txt = "本波·" .. th.label
            THREAT_LABEL_CACHE[th.key] = txt
        end
        nvgBeginPath(nvg); nvgRoundedRect(nvg, cx, y, w, h, h / 2)
        nvgFillColor(nvg, nvgRGBA(28, 18, 12, 205)); nvgFill(nvg)
        nvgStrokeColor(nvg, col(th.col, 0.95)); nvgStrokeWidth(nvg, 1.4 * s); nvgStroke(nvg)
        fillCircle(nvg, cx + 9 * s, y + h / 2, 3.5 * s, col(th.col, 1))
        Art.Text(nvg, cx + w / 2 + 5 * s, y + h / 2, txt, 9.5 * s, th.col, 1)
    end
end

--- 战场右上角：阵营羁绊进度 + 同花色翻倍提示（文字按 [阵营][人数] 缓存）
local SYN_TXT, SUIT_SYN_TXT = {}, {}
local SYN_SUITS = { "S", "H", "C", "D" }
function Art.DrawSynergyChips(nvg, b, ox, oy, sx, sy, s)
    local counts = b.factionCount
    if not counts then return end
    local W = 360
    local w, h = 86 * s, 20 * s
    local x = ox + W * sx - w - 6 * s
    local y = oy + 46 * sy
    for _, fk in ipairs(Config.FACTION_ORDER) do
        local n = counts[fk] or 0
        if n > 0 then
            local f = Config.FACTIONS[fk]
            local tier = (b.factionTier and b.factionTier[fk]) or 0
            local nextNeed
            for _, tr in ipairs(f.tiers) do if n < tr.need then nextNeed = tr.need break end end
            SYN_TXT[fk] = SYN_TXT[fk] or {}
            local txt = SYN_TXT[fk][n]
            if not txt then
                txt = f.short .. " " .. n .. "/" .. (nextNeed or f.tiers[#f.tiers].need) .. (nextNeed and "" or " 满")
                SYN_TXT[fk][n] = txt
            end
            local on = tier > 0
            nvgBeginPath(nvg); nvgRoundedRect(nvg, x, y, w, h, h / 2)
            nvgFillColor(nvg, on and col(f.col, 0.88, 0.55) or nvgRGBA(28, 18, 12, 190)); nvgFill(nvg)
            nvgStrokeColor(nvg, col(f.col, on and 1 or 0.55)); nvgStrokeWidth(nvg, (on and 1.8 or 1.2) * s); nvgStroke(nvg)
            Art.DrawIcon(nvg, f.icon, x + h / 2 + 1 * s, y + h / 2, 7.5 * s, on and 1 or 0.6)
            Art.Text(nvg, x + w / 2 + 8 * s, y + h / 2, txt, 9.5 * s, on and PAL.text or PAL.textDim, 1)
            y = y + h + 4 * s
        end
    end
    for _, sk in ipairs(SYN_SUITS) do
        if b.SuitSynergyActive and b:SuitSynergyActive(sk) then
            local sd = Config.SUITS[sk]
            SUIT_SYN_TXT[sk] = SUIT_SYN_TXT[sk] or (sd.name .. " ×2")
            nvgBeginPath(nvg); nvgRoundedRect(nvg, x, y, w, h, h / 2)
            nvgFillColor(nvg, nvgRGBA(70, 46, 20, 220)); nvgFill(nvg)
            nvgStrokeColor(nvg, col(PAL.luck)); nvgStrokeWidth(nvg, 1.6 * s); nvgStroke(nvg)
            Art.Suit(nvg, sk, x + h / 2 + 1 * s, y + h / 2, 6 * s, 1)
            Art.Text(nvg, x + w / 2 + 8 * s, y + h / 2, SUIT_SYN_TXT[sk], 9.5 * s, PAL.luck, 1)
            y = y + h + 4 * s
        end
    end
end

--- 吸收模式：献祭者红圈、可选宿主绿圈呼吸提示
function Art.DrawAbsorbTargets(nvg, b, donor, ox, oy, sx, sy, s, t)
    local p = 0.55 + 0.45 * sin(t * 7)
    for _, u in ipairs(b.units) do
        local x, y = ox + u.x * sx, oy + u.y * sy
        local isDonor = u == donor
        nvgBeginPath(nvg); nvgEllipse(nvg, x, y, 30 * s, 10 * s)
        nvgStrokeColor(nvg, isDonor and nvgRGBA(240, 70, 70, floor(255 * p)) or nvgRGBA(110, 240, 130, floor(255 * p)))
        nvgStrokeWidth(nvg, 3 * s); nvgStroke(nvg)
        if not isDonor then
            local ay = y - (Art.CARD_H or 72) * s - 10 * s - p * 4 * s
            nvgBeginPath(nvg); nvgMoveTo(nvg, x, ay + 8 * s); nvgLineTo(nvg, x - 7 * s, ay - 2 * s); nvgLineTo(nvg, x + 7 * s, ay - 2 * s); nvgClosePath(nvg)
            nvgFillColor(nvg, nvgRGBA(110, 240, 130, 240)); nvgFill(nvg)
        end
    end
end

--- 新增 6 种流派地形/祭坛视觉：按类型绘制区域光晕 + 徽记图标（零每帧表分配）
local FIELD_ZONE_STYLE = {
    venom_mire    = { y1 = 80,  y2 = 265, r = 90,  g = 215, b = 105, iconX = 28,  iconY = 175 },
    aegis_sanctum = { y1 = 262, y2 = 345, r = 105, g = 185, b = 255, iconX = 28,  iconY = 304 },
    sniper_perch  = { y1 = 335, y2 = 415, r = 248, g = 198, b = 96,  iconX = 28,  iconY = 374 },
    storm_altar   = { y1 = 75,  y2 = 265, r = 115, g = 215, b = 255, iconX = 334, iconY = 175 },
    blood_altar   = { y1 = 255, y2 = 360, r = 235, g = 75,  b = 75,  iconX = 334, iconY = 304 },
    crypt_altar   = { y1 = 255, y2 = 410, r = 175, g = 115, b = 235, iconX = 334, iconY = 374 },
}
local function drawExtraField(nvg, f, ox, oy, sx, sy, s, t)
    local st = FIELD_ZONE_STYLE[f.type]
    if not st then return end
    local lv = math.min(3, f.level or 1)
    local k = 0.72 + 0.24 * lv
    local y1, y2 = oy + st.y1 * sy, oy + st.y2 * sy
    local pulse = 0.78 + 0.22 * sin((t or 0) * 2.2)
    nvgBeginPath(nvg); nvgRect(nvg, ox, y1, 360 * sx, y2 - y1)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, ox, y1, ox, y2,
        nvgRGBA(st.r, st.g, st.b, floor(26 * k * pulse)),
        nvgRGBA(st.r, st.g, st.b, floor(10 * k))))
    nvgFill(nvg)
    nvgBeginPath(nvg); nvgMoveTo(nvg, ox + 10 * sx, y1); nvgLineTo(nvg, ox + 350 * sx, y1)
    nvgStrokeColor(nvg, nvgRGBA(st.r, st.g, st.b, floor(90 * pulse))); nvgStrokeWidth(nvg, 1.4 * s); nvgStroke(nvg)
    local ix, iy = ox + st.iconX * sx, oy + st.iconY * sy
    nvgBeginPath(nvg); nvgCircle(nvg, ix, iy, 18 * s)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, ix, iy, 3 * s, 18 * s,
        nvgRGBA(st.r, st.g, st.b, floor(80 * pulse)), nvgRGBA(st.r, st.g, st.b, 0)))
    nvgFill(nvg)
    Art.DrawIcon(nvg, f.type, ix, iy, 15 * s, 0.92)
end

function Art.DrawFieldLayer(nvg, b, ox, oy, sx, sy, s, t)
    -- 先画全场氛围（冰 / 焰 / 流派祭坛），再画机关，最后叠状态胶囊
    for _, f in ipairs(b.fields or {}) do
        if f.type == "frost_field" then drawFrostField(nvg, f, ox, oy, sx, sy, s, t) end
    end
    for _, f in ipairs(b.fields or {}) do
        if f.type == "war_forge" then drawWarForge(nvg, f, ox, oy, sx, sy, s, t) end
    end
    for _, f in ipairs(b.fields or {}) do
        if FIELD_ZONE_STYLE[f.type] then drawExtraField(nvg, f, ox, oy, sx, sy, s, t) end
    end
    for _, f in ipairs(b.fields or {}) do
        if f.type == "spike_trap" then drawSpikeTrap(nvg, f, b, ox, oy, sx, sy, s, t)
        elseif f.type == "arrow_tower" then drawArrowTower(nvg, f, b, ox, oy, sx, sy, s, t) end
    end
    drawFieldChips(nvg, b, ox, oy, sx, sy, s)
end

--- 战场合星动画：预备共鸣金圈 + 两张副卡升空旋入主卡的汇聚特效
function Art.DrawMergeAnim(nvg, b, ox, oy, sx, sy, s, t, skinId)
    local anim = b.mergeAnim
    if anim and anim.keep and anim.donors then
        local p = min(1, max(0, (anim.t or 0) / max(0.01, anim.dur or 0.48)))
        local keep = anim.keep
        local kx, ky = ox + keep.x * sx, oy + keep.y * sy
        local ringR = (p < 0.55 and (28 + p * 34) or (46.7 - (p - 0.55) * 65)) * s
        local pulse = 0.72 + 0.28 * sin(t * 16)
        nvgBeginPath(nvg); nvgEllipse(nvg, kx, ky - 28 * s, ringR, ringR * 0.48)
        nvgFillColor(nvg, nvgRGBA(255, 212, 92, floor(46 * pulse))); nvgFill(nvg)
        nvgStrokeColor(nvg, nvgRGBA(255, 228, 128, floor(225 * pulse))); nvgStrokeWidth(nvg, 2.5 * s); nvgStroke(nvg)
        for i, d in ipairs(anim.donors) do
            local dx0, dy0 = ox + d.x * sx, oy + d.y * sy
            local lift, sc, rot, cx, cy
            if p < 0.22 then
                local q = p / 0.22
                local eq = q * (2 - q)
                lift = -12 * eq * s
                sc = 1 + 0.06 * eq
                rot = ((i % 2 == 1) and -0.06 or 0.06) * eq
                cx, cy = dx0, dy0 + lift
            else
                local q = (p - 0.22) / 0.78
                local eq = q * q * (3 - 2 * q)
                local side = (dx0 <= kx) and -1 or 1
                cx = dx0 + (kx - dx0) * eq
                cy = dy0 - 12 * s * (1 - eq) + (ky - dy0) * eq - 36 * sin(q * pi) * sy
                sc = 1.06 - 0.71 * eq
                rot = side * 0.28 * eq
            end
            -- 金色汇聚光束与拖尾辉光
            local beamA = floor((1 - p * 0.35) * 215)
            nvgBeginPath(nvg); nvgMoveTo(nvg, cx, cy - 28 * sc * s); nvgLineTo(nvg, kx, ky - 32 * s)
            nvgStrokeColor(nvg, nvgRGBA(255, 224, 118, beamA)); nvgStrokeWidth(nvg, (4.2 - 2.0 * p) * s); nvgStroke(nvg)
            nvgBeginPath(nvg); nvgCircle(nvg, cx, cy - 28 * sc * s, 26 * sc * s)
            nvgFillColor(nvg, nvgRGBA(255, 216, 102, floor(80 * (1 - p * 0.4)))); nvgFill(nvg)

            nvgSave(nvg)
            nvgTranslate(nvg, cx, cy)
            nvgRotate(nvg, rot)
            nvgScale(nvg, sc, sc)
            Art.DrawUnit(nvg, d, 0, 0, s, t, false, skinId)
            nvgRestore(nvg)
        end
        return
    end
    if b.mergePending and not b.summonBusy and (b.mergeDelay or 0) > 0 then
        local need = Config.MERGE_COUNT or 3
        local matchType, matchStar
        for _, cand in ipairs(b.units) do
            local st = cand.star or 1
            if st < 3 and b:CountUnits(cand.type, st) >= need then
                matchType, matchStar = cand.type, st
                break
            end
        end
        if matchType then
            local p = 0.6 + 0.4 * sin(t * 14)
            local drawn = 0
            for _, u in ipairs(b.units) do
                if u.type == matchType and (u.star or 1) == matchStar then
                    local ux, uy = ox + u.x * sx, oy + u.y * sy
                    nvgBeginPath(nvg); nvgEllipse(nvg, ux, uy, 30 * s, 10 * s)
                    nvgStrokeColor(nvg, nvgRGBA(255, 220, 96, floor(240 * p))); nvgStrokeWidth(nvg, 2.6 * s); nvgStroke(nvg)
                    nvgBeginPath(nvg); nvgCircle(nvg, ux, uy - 34 * s, 26 * s)
                    nvgStrokeColor(nvg, nvgRGBA(255, 230, 130, floor(150 * p))); nvgStrokeWidth(nvg, 2 * s); nvgStroke(nvg)
                    drawn = drawn + 1
                    if drawn >= need then break end
                end
            end
        end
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
