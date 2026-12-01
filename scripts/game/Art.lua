-- Art.lua
-- 美术定调：全部用 NanoVG 程序化绘制（Demo 不依赖任何外部贴图）。
--
-- Style Bible「桌游奇幻 · 转运」
--   * 我方 = 涂装木质/锡兵棋子：黄铜底座 + 兵种色身体 + 奶油色圆脸，Q 版 2.5 头身
--   * 敌方 = 「厄运」：紫黑色系、发光紫眼；Boss 是一颗长着独眼的黑骰子
--   * 战场 = 棋盘格草地（像摊开的桌游地图），顶部厄运紫雾，底部石砌城墙 + 金色四叶草旗
--   * 骰盘 = 木框 + 黄铜铆钉 + 墨绿毡布；骰子是象牙色圆角骰，骰面是彩色「印章」符号
--   * 颜色语义：金 = 好运/奖励，紫 = 厄运/敌人，绿 = 增益，红 = 损失；兵种色 剑红/弓绿/盾蓝/法青
--   * 描边统一用深棕墨色（PAL.ink），圆角统一偏大，阴影统一右下方
-- 其它 AI 替换为正式贴图时：保持上面的配色、比例和阴影方向即可无缝衔接。

local Config = require("game/Config")

local Art = {}
Art.STRICT = false               -- 测试时打开：颜色表为 nil 直接报错；运行期兜底不崩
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

--- 颜色表 → NVGcolor；k = 亮度倍率，a = 透明度倍率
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
-- 文本（带描边，保证在任何底色上可读）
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
-- 骰面符号（印章风格），s = 符号半径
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
        -- 剑身
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, 0, -s * 1.05)
        nvgLineTo(nvg, s * 0.17, -s * 0.8)
        nvgLineTo(nvg, s * 0.17, s * 0.32)
        nvgLineTo(nvg, -s * 0.17, s * 0.32)
        nvgLineTo(nvg, -s * 0.17, -s * 0.8)
        nvgClosePath(nvg)
        nvgFillColor(nvg, mixWhite(c, 0.25, a)); nvgFill(nvg)
        nvgStrokeColor(nvg, dark); nvgStroke(nvg)
        -- 护手 + 握柄 + 剑首
        nvgBeginPath(nvg); nvgRoundedRect(nvg, -s * 0.5, s * 0.3, s * 1.0, s * 0.17, s * 0.06)
        nvgFillColor(nvg, col(c, a)); nvgFill(nvg)
        nvgBeginPath(nvg); nvgRect(nvg, -s * 0.08, s * 0.45, s * 0.16, s * 0.38)
        nvgFillColor(nvg, dark); nvgFill(nvg)
        fillCircle(nvg, 0, s * 0.9, s * 0.13, col(c, a))
        nvgRestore(nvg)
    elseif face == "bow" then
        local ox = cx - s * 0.35
        nvgBeginPath(nvg)
        nvgArc(nvg, ox, cy, s * 0.85, -1.1, 1.1, NVG_CW)
        nvgStrokeColor(nvg, col(c, a)); nvgStrokeWidth(nvg, s * 0.2); nvgStroke(nvg)
        local ex = ox + s * 0.85 * cos(1.1)
        local ey = s * 0.85 * sin(1.1)
        nvgBeginPath(nvg); nvgMoveTo(nvg, ex, cy - ey); nvgLineTo(nvg, ex, cy + ey)
        nvgStrokeColor(nvg, dark); nvgStrokeWidth(nvg, max(1, s * 0.06)); nvgStroke(nvg)
        -- 箭
        nvgBeginPath(nvg); nvgMoveTo(nvg, cx - s * 0.75, cy); nvgLineTo(nvg, cx + s * 0.6, cy)
        nvgStrokeColor(nvg, dark); nvgStrokeWidth(nvg, s * 0.09); nvgStroke(nvg)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx + s * 0.95, cy)
        nvgLineTo(nvg, cx + s * 0.55, cy - s * 0.22)
        nvgLineTo(nvg, cx + s * 0.55, cy + s * 0.22)
        nvgClosePath(nvg)
        nvgFillColor(nvg, dark); nvgFill(nvg)
    elseif face == "shield" then
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx - s * 0.72, cy - s * 0.78)
        nvgLineTo(nvg, cx + s * 0.72, cy - s * 0.78)
        nvgLineTo(nvg, cx + s * 0.72, cy - s * 0.05)
        nvgBezierTo(nvg, cx + s * 0.72, cy + s * 0.5, cx + s * 0.3, cy + s * 0.75, cx, cy + s * 0.95)
        nvgBezierTo(nvg, cx - s * 0.3, cy + s * 0.75, cx - s * 0.72, cy + s * 0.5, cx - s * 0.72, cy - s * 0.05)
        nvgClosePath(nvg)
        nvgFillColor(nvg, col(c, a)); nvgFill(nvg)
        nvgStrokeColor(nvg, dark); nvgStroke(nvg)
        nvgBeginPath(nvg); nvgRect(nvg, cx - s * 0.12, cy - s * 0.7, s * 0.24, s * 1.45)
        nvgFillColor(nvg, mixWhite(c, 0.6, a)); nvgFill(nvg)
        nvgBeginPath(nvg); nvgRect(nvg, cx - s * 0.64, cy - s * 0.3, s * 1.28, s * 0.22)
        nvgFillColor(nvg, mixWhite(c, 0.6, a)); nvgFill(nvg)
    elseif face == "mage" then
        -- 法杖 + 法球
        nvgBeginPath(nvg); nvgMoveTo(nvg, cx - s * 0.6, cy + s * 0.9); nvgLineTo(nvg, cx + s * 0.15, cy - s * 0.2)
        nvgStrokeColor(nvg, nvgRGBA(120, 78, 44, clamp255(255 * a))); nvgStrokeWidth(nvg, s * 0.18); nvgStroke(nvg)
        fillCircle(nvg, cx + s * 0.3, cy - s * 0.42, s * 0.46, col(c, a))
        fillCircle(nvg, cx + s * 0.3, cy - s * 0.42, s * 0.28, mixWhite(c, 0.45, a))
        fillCircle(nvg, cx + s * 0.18, cy - s * 0.55, s * 0.1, nvgRGBA(255, 255, 255, clamp255(230 * a)))
        starPath(nvg, cx - s * 0.55, cy - s * 0.55, s * 0.22, 0.4)
        nvgFillColor(nvg, col(c, a)); nvgFill(nvg)
    elseif face == "gold" then
        -- 铜钱：外圆 + 内方孔（刻痕），东方「招财」气质
        fillCircle(nvg, cx, cy, s * 0.85, col(c, a))
        nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, s * 0.66)
        nvgStrokeColor(nvg, col(c, a, 0.7)); nvgStrokeWidth(nvg, s * 0.08); nvgStroke(nvg)
        nvgBeginPath(nvg); nvgRect(nvg, cx - s * 0.22, cy - s * 0.22, s * 0.44, s * 0.44)
        nvgFillColor(nvg, col(c, a, 0.55)); nvgFill(nvg)
        nvgBeginPath(nvg); nvgArc(nvg, cx, cy, s * 0.72, pi * 1.1, pi * 1.45, NVG_CW)
        nvgStrokeColor(nvg, nvgRGBA(255, 250, 210, clamp255(200 * a))); nvgStrokeWidth(nvg, s * 0.1); nvgStroke(nvg)
    elseif face == "star" then
        starPath(nvg, cx, cy + s * 0.05, s * 1.0, 0.46)
        nvgFillColor(nvg, col(c, a)); nvgFill(nvg)
        nvgStrokeColor(nvg, dark); nvgStroke(nvg)
        starPath(nvg, cx - s * 0.08, cy - s * 0.06, s * 0.42, 0.46)
        nvgFillColor(nvg, nvgRGBA(255, 236, 160, clamp255(230 * a))); nvgFill(nvg)
    end
end

---------------------------------------------------------------------------
-- 骰子
---------------------------------------------------------------------------
function Art.DrawDie(nvg, cx, cy, size, angle, face, glow, glowT, pop)
    local h = size * 0.5 * (pop or 1)
    local r = size * 0.22 * (pop or 1)
    -- 落地阴影（不随骰子旋转）
    nvgBeginPath(nvg)
    nvgRect(nvg, cx - h * 1.6, cy - h * 1.3, h * 3.4, h * 3.4)
    nvgFillPaint(nvg, nvgBoxGradient(nvg, cx - h + h * 0.18, cy - h + h * 0.3, h * 2, h * 2, r, h * 0.5,
        nvgRGBA(0, 0, 0, 120), nvgRGBA(0, 0, 0, 0)))
    nvgFill(nvg)
    -- 组合发光
    if glow then
        local pulse = 0.6 + 0.4 * sin((glowT or 0) * 6)
        local f = h * 0.9
        nvgBeginPath(nvg)
        nvgRect(nvg, cx - h - f, cy - h - f, (h + f) * 2, (h + f) * 2)
        nvgFillPaint(nvg, nvgBoxGradient(nvg, cx - h, cy - h, h * 2, h * 2, r, f, col(glow, 0.9 * pulse), col(glow, 0)))
        nvgFill(nvg)
    end
    nvgSave(nvg)
    nvgTranslate(nvg, cx, cy)
    nvgRotate(nvg, angle)
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, -h, -h, h * 2, h * 2, r)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, -h, 0, h, col(PAL.ivory), col(PAL.ivoryShade)))
    nvgFill(nvg)
    nvgStrokeColor(nvg, glow and col(glow) or nvgRGBA(150, 128, 100, 255))
    nvgStrokeWidth(nvg, glow and max(2, h * 0.1) or max(1, h * 0.05))
    nvgStroke(nvg)
    -- 顶部高光
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, -h * 0.82, -h * 0.86, h * 1.64, h * 0.6, r * 0.7)
    nvgFillColor(nvg, nvgRGBA(255, 255, 255, 70))
    nvgFill(nvg)
    Art.DrawFace(nvg, face, 0, 0, h * 0.62, 1)
    nvgRestore(nvg)
end

---------------------------------------------------------------------------
-- 扑克花色（程序化绘制，不依赖字体字形）
---------------------------------------------------------------------------
function Art.Suit(nvg, suit, cx, cy, r, a)
    a = a or 1
    local def = Config.SUITS[suit]
    local c = (def and def.red) and PAL.suitRed or PAL.suitBlack
    nvgBeginPath(nvg)
    if suit == "H" then
        nvgMoveTo(nvg, cx, cy + r * 0.9)
        nvgBezierTo(nvg, cx - r * 1.25, cy, cx - r * 0.75, cy - r * 1.0, cx, cy - r * 0.38)
        nvgBezierTo(nvg, cx + r * 0.75, cy - r * 1.0, cx + r * 1.25, cy, cx, cy + r * 0.9)
    elseif suit == "D" then
        nvgMoveTo(nvg, cx, cy - r); nvgLineTo(nvg, cx + r * 0.72, cy)
        nvgLineTo(nvg, cx, cy + r); nvgLineTo(nvg, cx - r * 0.72, cy)
        nvgClosePath(nvg)
    elseif suit == "S" then
        nvgMoveTo(nvg, cx, cy - r * 0.95)
        nvgBezierTo(nvg, cx + r * 1.25, cy - r * 0.05, cx + r * 0.75, cy + r * 0.85, cx, cy + r * 0.3)
        nvgBezierTo(nvg, cx - r * 0.75, cy + r * 0.85, cx - r * 1.25, cy - r * 0.05, cx, cy - r * 0.95)
        nvgMoveTo(nvg, cx, cy + r * 0.2); nvgLineTo(nvg, cx + r * 0.32, cy + r); nvgLineTo(nvg, cx - r * 0.32, cy + r)
        nvgClosePath(nvg)
    else -- C
        nvgCircle(nvg, cx, cy - r * 0.45, r * 0.4)
        nvgCircle(nvg, cx - r * 0.47, cy + r * 0.12, r * 0.4)
        nvgCircle(nvg, cx + r * 0.47, cy + r * 0.12, r * 0.4)
        nvgMoveTo(nvg, cx, cy); nvgLineTo(nvg, cx + r * 0.3, cy + r); nvgLineTo(nvg, cx - r * 0.3, cy + r)
        nvgClosePath(nvg)
    end
    nvgFillColor(nvg, col(c, a)); nvgFill(nvg)
end

---------------------------------------------------------------------------
-- 我方棋子（桌游锡兵 / 木棋子）
-- (x, y) = 底座中心；s = 缩放；t = 时间
---------------------------------------------------------------------------
local SKIN = { 252, 224, 192, 255 }
local STEEL = { 196, 204, 214, 255 }
local bone = { 236, 228, 214, 255 }

function Art.DrawUnit(nvg, u, x, y, s, t, rally)
    local c = Config.FACES[u.type].color
    local R = 15 * s * (1 + 0.12 * (u.star - 1))
    local a = u.dead and 0.35 or 1
    local pop = 1
    if u.summonT and u.summonT < 0.35 then
        local k = u.summonT / 0.35
        pop = k < 0.7 and (k / 0.7) * 1.15 or 1.15 - (k - 0.7) / 0.3 * 0.15
    end
    local bob = u.dead and 0 or sin(t * 3 + u.slot * 1.7) * 1.2 * s
    local lunge = (u.atkAnim and u.atkAnim > 0) and -5 * s * (u.atkAnim / 0.2) or 0
    local fl = (u.flash and u.flash > 0) and 0.7 or 0

    softShadow(nvg, x + 2 * s, y + 2 * s, R * 1.2, R * 0.42, a)

    -- 鼓舞光环
    if rally and not u.dead then
        local p = 0.5 + 0.5 * sin(t * 8)
        nvgBeginPath(nvg); nvgEllipse(nvg, x, y, R * (1.25 + 0.15 * p), R * (0.5 + 0.06 * p))
        nvgStrokeColor(nvg, col(PAL.luck, 0.8)); nvgStrokeWidth(nvg, 2 * s); nvgStroke(nvg)
    end

    nvgSave(nvg)
    nvgTranslate(nvg, x, y + lunge)
    nvgScale(nvg, pop, pop)
    if u.dead then nvgGlobalAlpha(nvg, 0.4) end

    -- 底座：黄铜 + 兵种色边
    nvgBeginPath(nvg); nvgEllipse(nvg, 0, 0, R * 1.02, R * 0.4)
    nvgFillColor(nvg, col(c, 1, 0.7)); nvgFill(nvg)
    nvgBeginPath(nvg); nvgEllipse(nvg, 0, -R * 0.1, R * 0.92, R * 0.34)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, -R * 0.45, 0, R * 0.2, col(PAL.brass), col(PAL.brassDark)))
    nvgFill(nvg)

    -- 底座前沿的花色徽记
    if u.suit then
        fillCircle(nvg, 0, R * 0.12, R * 0.3, col(PAL.ivory))
        Art.Suit(nvg, u.suit, 0, R * 0.12, R * 0.2, 1)
    end

    local by = -R * 0.15 + bob
    -- 身体（梯形 + 圆肩）
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, -R * 0.62, by)
    nvgLineTo(nvg, R * 0.62, by)
    nvgLineTo(nvg, R * 0.46, by - R * 1.05)
    nvgQuadTo(nvg, 0, by - R * 1.32, -R * 0.46, by - R * 1.05)
    nvgClosePath(nvg)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, by - R * 1.2, 0, by, mixWhite(c, 0.25 + fl), col(c, 1, 0.8 + fl)))
    nvgFill(nvg)
    nvgStrokeColor(nvg, col(PAL.ink, 0.8)); nvgStrokeWidth(nvg, max(1, R * 0.07)); nvgStroke(nvg)
    -- 腰带
    nvgBeginPath(nvg); nvgRect(nvg, -R * 0.55, by - R * 0.42, R * 1.1, R * 0.14)
    nvgFillColor(nvg, col(PAL.brassDark)); nvgFill(nvg)

    -- 头
    local hy = by - R * 1.55
    fillCircle(nvg, 0, hy, R * 0.56, mixWhite(SKIN, fl))
    nvgBeginPath(nvg); nvgCircle(nvg, 0, hy, R * 0.56)
    nvgStrokeColor(nvg, col(PAL.ink, 0.8)); nvgStroke(nvg)
    -- 眼睛 + 腮红
    fillCircle(nvg, -R * 0.2, hy + R * 0.06, R * 0.075, col(PAL.ink))
    fillCircle(nvg, R * 0.2, hy + R * 0.06, R * 0.075, col(PAL.ink))
    fillCircle(nvg, -R * 0.32, hy + R * 0.24, R * 0.08, nvgRGBA(240, 140, 130, 150))
    fillCircle(nvg, R * 0.32, hy + R * 0.24, R * 0.08, nvgRGBA(240, 140, 130, 150))

    local typ = u.type
    if typ == "sword" then
        -- 钢盔 + 红缨
        nvgBeginPath(nvg); nvgArc(nvg, 0, hy - R * 0.02, R * 0.6, pi, 0, NVG_CW); nvgClosePath(nvg)
        nvgFillColor(nvg, col(STEEL)); nvgFill(nvg)
        nvgStrokeColor(nvg, col(PAL.ink, 0.8)); nvgStroke(nvg)
        nvgBeginPath(nvg); nvgEllipse(nvg, 0, hy - R * 0.72, R * 0.16, R * 0.3)
        nvgFillColor(nvg, col(c)); nvgFill(nvg)
        -- 剑（右手举起）
        nvgSave(nvg); nvgTranslate(nvg, R * 0.75, by - R * 0.6); nvgRotate(nvg, -0.35)
        nvgBeginPath(nvg); nvgRect(nvg, -R * 0.08, -R * 1.25, R * 0.16, R * 1.05)
        nvgFillColor(nvg, col(STEEL)); nvgFill(nvg)
        nvgBeginPath(nvg); nvgRect(nvg, -R * 0.28, -R * 0.22, R * 0.56, R * 0.12)
        nvgFillColor(nvg, col(PAL.brass)); nvgFill(nvg)
        nvgRestore(nvg)
    elseif typ == "shield" then
        -- 全盔 + 大盾
        nvgBeginPath(nvg); nvgArc(nvg, 0, hy, R * 0.62, pi * 1.05, pi * 1.95, NVG_CW); nvgClosePath(nvg)
        nvgFillColor(nvg, col(c, 1, 0.85)); nvgFill(nvg)
        Art.DrawFace(nvg, "shield", -R * 0.45, by - R * 0.55, R * 0.62, 1)
    elseif typ == "bow" then
        -- 兜帽 + 长弓
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, -R * 0.62, hy + R * 0.1)
        nvgQuadTo(nvg, -R * 0.5, hy - R * 0.75, R * 0.25, hy - R * 0.85)
        nvgLineTo(nvg, R * 0.62, hy + R * 0.1)
        nvgQuadTo(nvg, 0, hy - R * 0.45, -R * 0.62, hy + R * 0.1)
        nvgFillColor(nvg, col(c, 1, 0.75)); nvgFill(nvg)
        nvgBeginPath(nvg); nvgArc(nvg, R * 0.45, by - R * 0.6, R * 0.75, -1.2, 1.2, NVG_CW)
        nvgStrokeColor(nvg, nvgRGBA(140, 92, 50, 255)); nvgStrokeWidth(nvg, R * 0.14); nvgStroke(nvg)
    elseif typ == "mage" then
        -- 尖顶法师帽 + 法杖
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, -R * 0.78, hy - R * 0.22)
        nvgLineTo(nvg, R * 0.78, hy - R * 0.22)
        nvgLineTo(nvg, R * 0.2, hy - R * 1.35)
        nvgClosePath(nvg)
        nvgFillColor(nvg, col(c, 1, 0.75)); nvgFill(nvg)
        starPath(nvg, R * 0.05, hy - R * 0.6, R * 0.16, 0.45)
        nvgFillColor(nvg, col(PAL.luck)); nvgFill(nvg)
        nvgBeginPath(nvg); nvgMoveTo(nvg, R * 0.8, by); nvgLineTo(nvg, R * 0.8, by - R * 1.7)
        nvgStrokeColor(nvg, nvgRGBA(130, 86, 48, 255)); nvgStrokeWidth(nvg, R * 0.13); nvgStroke(nvg)
        local gp = 0.7 + 0.3 * sin(t * 5)
        nvgBeginPath(nvg); nvgCircle(nvg, R * 0.8, by - R * 1.8, R * 0.6)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, R * 0.8, by - R * 1.8, R * 0.1, R * 0.6, col(c, gp), col(c, 0)))
        nvgFill(nvg)
        fillCircle(nvg, R * 0.8, by - R * 1.8, R * 0.2, mixWhite(c, 0.5))
    end
    nvgRestore(nvg)

    -- 星级：1~2★ 小星星，3★ 金冠
    local sy = y + (hy - R * 1.0) * pop + lunge
    if u.star >= 3 then
        Art.DrawIcon(nvg, "crown", x, sy - R * 0.2, R * 0.55)
    else
        for i = 1, u.star do
            local sx = x + (i - (u.star + 1) / 2) * R * 0.55
            starPath(nvg, sx, sy, R * 0.26, 0.45)
            nvgFillColor(nvg, col(PAL.luck, a)); nvgFill(nvg)
            nvgStrokeColor(nvg, col(PAL.ink, a)); nvgStrokeWidth(nvg, 1); nvgStroke(nvg)
        end
    end
    -- 血条（受伤才显示）
    if not u.dead and u.hp < u.maxHp then
        Art.HpBar(nvg, x, y + R * 0.62, R * 1.7, 3.5 * s, u.hp / u.maxHp, PAL.good)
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
-- 厄运军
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

    if e.kind == "slime" then
        local w = 1 + 0.08 * sin(t * 6 + e.phase)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, x - R * w, y + R * 0.7)
        nvgBezierTo(nvg, x - R * w * 1.1, y - R * 0.4, x - R * 0.5, y - R * 1.05 / w + hitDip, x, y - R * 1.05 / w + hitDip)
        nvgBezierTo(nvg, x + R * 0.5, y - R * 1.05 / w + hitDip, x + R * w * 1.1, y - R * 0.4, x + R * w, y + R * 0.7)
        nvgClosePath(nvg)
        nvgFillPaint(nvg, nvgLinearGradient(nvg, x, y - R, x, y + R * 0.7, mixWhite(doom, 0.25 + fl), col(doom, 1, 0.65 + fl)))
        nvgFill(nvg)
        nvgStrokeColor(nvg, col(PAL.doomDark)); nvgStrokeWidth(nvg, max(1, R * 0.1)); nvgStroke(nvg)
        fillCircle(nvg, x - R * 0.4, y - R * 0.55, R * 0.18, nvgRGBA(255, 255, 255, 120))
        eyes(nvg, x, y - R * 0.1, R * 0.22, R * 0.34)
        -- 怒眉
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, x - R * 0.6, y - R * 0.48); nvgLineTo(nvg, x - R * 0.15, y - R * 0.32)
        nvgMoveTo(nvg, x + R * 0.6, y - R * 0.48); nvgLineTo(nvg, x + R * 0.15, y - R * 0.32)
        nvgStrokeColor(nvg, col(PAL.doomDark)); nvgStrokeWidth(nvg, max(1, R * 0.1)); nvgStroke(nvg)
    elseif e.kind == "skeleton" then
        -- 身体（肋骨）
        nvgBeginPath(nvg); nvgRoundedRect(nvg, x - R * 0.5, y - R * 0.2, R, R * 0.9, R * 0.2)
        nvgFillColor(nvg, col(PAL.doomDark)); nvgFill(nvg)
        for i = 0, 2 do
            nvgBeginPath(nvg); nvgRect(nvg, x - R * 0.42, y - R * 0.05 + i * R * 0.25, R * 0.84, R * 0.1)
            nvgFillColor(nvg, mixWhite(bone, fl)); nvgFill(nvg)
        end
        -- 头骨
        fillCircle(nvg, x, y - R * 0.65 + hitDip, R * 0.62, mixWhite(bone, fl))
        nvgBeginPath(nvg); nvgRect(nvg, x - R * 0.3, y - R * 0.25 + hitDip, R * 0.6, R * 0.25)
        nvgFillColor(nvg, mixWhite(bone, fl)); nvgFill(nvg)
        local gl = 0.7 + 0.3 * sin(t * 7 + e.phase)
        fillCircle(nvg, x - R * 0.24, y - R * 0.68 + hitDip, R * 0.17, col(PAL.doom, gl, 1.4))
        fillCircle(nvg, x + R * 0.24, y - R * 0.68 + hitDip, R * 0.17, col(PAL.doom, gl, 1.4))
        -- 锈刀
        nvgBeginPath(nvg); nvgMoveTo(nvg, x + R * 0.6, y + R * 0.3); nvgLineTo(nvg, x + R * 1.1, y - R * 0.6)
        nvgStrokeColor(nvg, nvgRGBA(150, 120, 100, 255)); nvgStrokeWidth(nvg, R * 0.16); nvgStroke(nvg)
    elseif e.kind == "bat" then
        local flap = sin(t * 18 + e.phase)
        for side = -1, 1, 2 do
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, x + side * R * 0.3, y - R * 0.2)
            nvgLineTo(nvg, x + side * R * 1.6, y - R * (0.6 + 0.5 * flap))
            nvgLineTo(nvg, x + side * R * 1.2, y + R * 0.1)
            nvgLineTo(nvg, x + side * R * 0.8, y - R * 0.05)
            nvgLineTo(nvg, x + side * R * 0.5, y + R * 0.35)
            nvgClosePath(nvg)
            nvgFillColor(nvg, col(PAL.doomDark, 1, 1 + fl * 2)); nvgFill(nvg)
        end
        fillCircle(nvg, x, y, R * 0.6, mixWhite(PAL.doom, fl * 0.8, 1))
        fillCircle(nvg, x - R * 0.2, y - R * 0.05, R * 0.12, col(PAL.bad))
        fillCircle(nvg, x + R * 0.2, y - R * 0.05, R * 0.12, col(PAL.bad))
    elseif e.kind == "boss" then
        -- 厄运骰魔：黑紫骰子 + 独眼（骰子的「1 点」是一只眼）
        local wob = sin(t * 2) * 0.08
        local aura = 0.5 + 0.5 * sin(t * 3)
        nvgBeginPath(nvg); nvgCircle(nvg, x, y, R * 1.8)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, x, y, R * 0.6, R * 1.8, col(PAL.doom, 0.55 * aura), col(PAL.doom, 0)))
        nvgFill(nvg)
        nvgSave(nvg); nvgTranslate(nvg, x, y + hitDip); nvgRotate(nvg, wob)
        -- 角
        for side = -1, 1, 2 do
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, side * R * 0.5, -R * 0.85)
            nvgQuadTo(nvg, side * R * 1.1, -R * 1.4, side * R * 0.95, -R * 1.75)
            nvgLineTo(nvg, side * R * 0.2, -R * 0.9)
            nvgClosePath(nvg)
            nvgFillColor(nvg, nvgRGBA(60, 40, 50, 255)); nvgFill(nvg)
        end
        nvgBeginPath(nvg); nvgRoundedRect(nvg, -R, -R, R * 2, R * 2, R * 0.3)
        nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, -R, 0, R, mixWhite(PAL.doomDark, 0.15 + fl), col(PAL.doomDark, 1, 0.6 + fl)))
        nvgFill(nvg)
        nvgStrokeColor(nvg, col(PAL.doom, 1, 1.3)); nvgStrokeWidth(nvg, max(2, R * 0.08)); nvgStroke(nvg)
        -- 四角小点（骰子点数）
        for ix = -1, 1, 2 do for iy = -1, 1, 2 do
            fillCircle(nvg, ix * R * 0.6, iy * R * 0.6, R * 0.11, col(PAL.doom, 0.9, 1.3))
        end end
        -- 独眼
        fillCircle(nvg, 0, 0, R * 0.42, nvgRGBA(255, 240, 220, 255))
        local look = sin(t * 1.3) * R * 0.12
        fillCircle(nvg, look, R * 0.04, R * 0.22, col(PAL.bad))
        fillCircle(nvg, look, R * 0.04, R * 0.1, nvgRGBA(20, 0, 10, 255))
        nvgRestore(nvg)
    end

    if not e.isBoss and e.hp < e.maxHp then
        Art.HpBar(nvg, x, y - R * 1.45, R * 1.8, 3 * s, e.hp / e.maxHp, PAL.bad)
    end
end

---------------------------------------------------------------------------
-- 图标（HUD / 奖励 / 组合表）
---------------------------------------------------------------------------
function Art.Clover(nvg, cx, cy, r, filled, a)
    a = a or 1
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
        fillCircle(nvg, cx - r * 0.38, cy - r * 0.35, r * 0.16, nvgRGBA(255, 255, 255, clamp255(150 * a)))
    elseif kind == "flag" then
        nvgBeginPath(nvg); nvgMoveTo(nvg, cx - r * 0.6, cy + r * 0.9); nvgLineTo(nvg, cx - r * 0.6, cy - r * 0.9)
        nvgStrokeColor(nvg, col(PAL.textDim, a)); nvgStrokeWidth(nvg, max(1, r * 0.16)); nvgStroke(nvg)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx - r * 0.55, cy - r * 0.85)
        nvgLineTo(nvg, cx + r * 0.85, cy - r * 0.55)
        nvgLineTo(nvg, cx - r * 0.55, cy - r * 0.05)
        nvgClosePath(nvg)
        nvgFillColor(nvg, col(PAL.doom, a, 1.3)); nvgFill(nvg)
    elseif kind == "bolt" then
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx + r * 0.2, cy - r)
        nvgLineTo(nvg, cx - r * 0.55, cy + r * 0.15)
        nvgLineTo(nvg, cx - r * 0.02, cy + r * 0.15)
        nvgLineTo(nvg, cx - r * 0.25, cy + r)
        nvgLineTo(nvg, cx + r * 0.6, cy - r * 0.2)
        nvgLineTo(nvg, cx + r * 0.05, cy - r * 0.2)
        nvgClosePath(nvg)
        nvgFillColor(nvg, col(PAL.luck, a)); nvgFill(nvg)
        nvgStrokeColor(nvg, col(PAL.ink, a)); nvgStrokeWidth(nvg, max(1, r * 0.08)); nvgStroke(nvg)
    elseif kind == "die" then
        Art.MiniDie(nvg, cx, cy, r * 1.5, 5, -0.15)
    elseif kind == "clover" then
        Art.Clover(nvg, cx, cy - r * 0.15, r * 0.9, true, a)
    elseif kind == "crown" then
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx - r, cy + r * 0.5)
        nvgLineTo(nvg, cx - r, cy - r * 0.4)
        nvgLineTo(nvg, cx - r * 0.5, cy + r * 0.05)
        nvgLineTo(nvg, cx, cy - r * 0.7)
        nvgLineTo(nvg, cx + r * 0.5, cy + r * 0.05)
        nvgLineTo(nvg, cx + r, cy - r * 0.4)
        nvgLineTo(nvg, cx + r, cy + r * 0.5)
        nvgClosePath(nvg)
        nvgFillColor(nvg, col(PAL.luck, a)); nvgFill(nvg)
        nvgStrokeColor(nvg, col(PAL.ink, a)); nvgStrokeWidth(nvg, max(1, r * 0.1)); nvgStroke(nvg)
    elseif kind == "close" then
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx - r * 0.55, cy - r * 0.55); nvgLineTo(nvg, cx + r * 0.55, cy + r * 0.55)
        nvgMoveTo(nvg, cx + r * 0.55, cy - r * 0.55); nvgLineTo(nvg, cx - r * 0.55, cy + r * 0.55)
        nvgStrokeColor(nvg, col(PAL.text, a)); nvgStrokeWidth(nvg, max(2, r * 0.22)); nvgStroke(nvg)
    end
end

--- 勋章底：用于奖励卡大图（黄铜圈 + 深色底），图标撑满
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
    Art.DrawIcon(nvg, kind, cx, cy, r * 0.58, 1)
end

---------------------------------------------------------------------------
-- 迷你牌 / 迷你骰（平面版，用于组合表、图标）
---------------------------------------------------------------------------
local MINI_PIPS = {
    { 0, 0 }, { -1, -1, 1, 1 }, { -1, -1, 0, 0, 1, 1 }, { -1, -1, 1, -1, -1, 1, 1, 1 },
    { -1, -1, 1, -1, 0, 0, -1, 1, 1, 1 }, { -1, -1, 1, -1, -1, 0, 1, 0, -1, 1, 1, 1 },
}
function Art.MiniDie(nvg, cx, cy, size, v, tilt)
    local h = size / 2
    nvgSave(nvg); nvgTranslate(nvg, cx, cy); nvgRotate(nvg, tilt or 0)
    nvgBeginPath(nvg); nvgRoundedRect(nvg, -h + 1, -h + 2, size, size, h * 0.3)
    nvgFillColor(nvg, nvgRGBA(0, 0, 0, 70)); nvgFill(nvg)
    nvgBeginPath(nvg); nvgRoundedRect(nvg, -h, -h, size, size, h * 0.3)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, -h, 0, h, col(PAL.ivory), col(PAL.ivoryShade)))
    nvgFill(nvg)
    nvgStrokeColor(nvg, nvgRGBA(150, 128, 100, 255)); nvgStrokeWidth(nvg, 1); nvgStroke(nvg)
    local p = MINI_PIPS[v] or MINI_PIPS[1]
    local red = v == 1 or v == 4
    for j = 1, #p, 2 do
        nvgBeginPath(nvg); nvgCircle(nvg, p[j] * h * 0.5, p[j + 1] * h * 0.5, v == 1 and h * 0.3 or h * 0.17)
        nvgFillColor(nvg, red and nvgRGBA(200, 30, 40, 255) or col(PAL.ink)); nvgFill(nvg)
    end
    nvgRestore(nvg)
end

local RANK_LABEL = { J = "J", Q = "Q", K = "K", A = "A", W = "王" }
function Art.MiniCard(nvg, cx, cy, w, rank, suit, tilt)
    local h = w * 1.4
    nvgSave(nvg); nvgTranslate(nvg, cx, cy); nvgRotate(nvg, tilt or 0)
    nvgBeginPath(nvg); nvgRoundedRect(nvg, -w / 2 + 1, -h / 2 + 2, w, h, w * 0.14)
    nvgFillColor(nvg, nvgRGBA(0, 0, 0, 70)); nvgFill(nvg)
    nvgBeginPath(nvg); nvgRoundedRect(nvg, -w / 2, -h / 2, w, h, w * 0.14)
    nvgFillColor(nvg, col(PAL.ivory)); nvgFill(nvg)
    nvgStrokeColor(nvg, nvgRGBA(120, 96, 70, 255)); nvgStrokeWidth(nvg, 1); nvgStroke(nvg)
    local red = Config.SUITS[suit] and Config.SUITS[suit].red
    local rk = Config.RANKS[rank]
    if rk and rk.unit then Art.DrawFace(nvg, rk.unit, 0, h * 0.1, w * 0.3, 1) end
    nvgFontFace(nvg, Art.FONT_BOLD); nvgFontSize(nvg, w * 0.42)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, red and col(PAL.suitRed) or col(PAL.suitBlack))
    nvgText(nvg, -w * 0.26, -h * 0.32, RANK_LABEL[rank] or "?")
    Art.Suit(nvg, suit, w * 0.24, -h * 0.32, w * 0.13, 1)
    nvgRestore(nvg)
end

---------------------------------------------------------------------------
-- 组合示意（组合表格子主图）：用迷你牌 / 迷你骰摆出组合
-- 每项：{ "c"|"d", rank|value, suit }
---------------------------------------------------------------------------
local GLYPHS = {
    pair_card  = { { "c", "J", "S" }, { "c", "J", "H" } },
    trips_card = { { "c", "K", "S" }, { "c", "K", "H" }, { "c", "K", "D" } },
    flush      = { { "c", "J", "H" }, { "c", "Q", "H" }, { "c", "A", "H" } },
    royal      = { { "c", "J", "S" }, { "c", "Q", "H" }, { "c", "K", "D" } },
    pair_dice  = { { "d", 5 }, { "d", 5 } },
    leopard    = { { "d", 3 }, { "d", 3 }, { "d", 3 } },
    straight   = { { "d", 4 }, { "d", 5 }, { "d", 6 } },
    six        = { { "d", 6 }, { "d", 6 }, { "d", 6 } },
    lucky      = { { "d", 6 }, { "d", 6 } },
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
-- 场景：战场背景（桌游棋盘草地 + 厄运雾 + 城墙）
---------------------------------------------------------------------------
-- 静态装饰点（模块加载时生成一次，不在每帧分配）
local DECOR = {}
local FLAG_X = { 0.25, 0.75 }
local CORNERS = { { 0.5, 0.5, 0, 0 }, { -0.5, 0.5, 1, 0 }, { 0.5, -0.5, 0, 1 }, { -0.5, -0.5, 1, 1 } }
do
    local seed = 7
    local function rnd() seed = (seed * 16807) % 2147483647; return seed / 2147483647 end
    for i = 1, 26 do DECOR[i] = { x = rnd() * 360, y = 40 + rnd() * 270, k = rnd() } end
end

function Art.DrawField(nvg, ox, oy, sx, sy, W, H, t, wallK)
    local tw, th = W / 8, (H - 40) / 9
    for row = 0, 8 do
        for c = 0, 7 do
            nvgBeginPath(nvg)
            nvgRect(nvg, ox + c * tw * sx, oy + row * th * sy, tw * sx + 1, th * sy + 1)
            nvgFillColor(nvg, col((row + c) % 2 == 0 and PAL.grassA or PAL.grassB))
            nvgFill(nvg)
        end
    end
    -- 棋盘细格线
    nvgBeginPath(nvg)
    for c = 1, 7 do nvgMoveTo(nvg, ox + c * tw * sx, oy); nvgLineTo(nvg, ox + c * tw * sx, oy + (H - 40) * sy) end
    nvgStrokeColor(nvg, nvgRGBA(60, 90, 40, 40)); nvgStrokeWidth(nvg, 1); nvgStroke(nvg)
    -- 小花小草
    local s = min(sx, sy)
    for _, d in ipairs(DECOR) do
        local x, y = ox + d.x * sx, oy + d.y * sy
        if d.k < 0.5 then
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, x - 3 * s, y); nvgLineTo(nvg, x - 1 * s, y - 6 * s)
            nvgMoveTo(nvg, x, y); nvgLineTo(nvg, x + 1 * s, y - 7 * s)
            nvgMoveTo(nvg, x + 3 * s, y); nvgLineTo(nvg, x + 4 * s, y - 5 * s)
            nvgStrokeColor(nvg, nvgRGBA(70, 120, 50, 160)); nvgStrokeWidth(nvg, max(1, 1.4 * s)); nvgStroke(nvg)
        else
            fillCircle(nvg, x, y, 2.2 * s, d.k > 0.8 and nvgRGBA(255, 236, 150, 220) or nvgRGBA(255, 255, 255, 200))
        end
    end
    -- 顶部厄运紫雾（敌人从这里出来）
    nvgBeginPath(nvg)
    nvgRect(nvg, ox, oy, W * sx, H * 0.3 * sy)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, ox, oy, ox, oy + H * 0.3 * sy, col(PAL.doomDark, 0.92), col(PAL.doomDark, 0)))
    nvgFill(nvg)
    for i = 0, 4 do
        local fx = ox + (i * 90 + sin(t * 0.5 + i) * 20) * sx
        nvgBeginPath(nvg); nvgCircle(nvg, fx, oy + 8 * sy, 44 * s)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, fx, oy + 8 * sy, 6 * s, 44 * s, col(PAL.doom, 0.35), col(PAL.doom, 0)))
        nvgFill(nvg)
    end
    -- 城墙（受损时颜色变暗 + 裂纹）
    local wy = oy + (H - 34) * sy
    local wh = 34 * sy
    nvgBeginPath(nvg); nvgRect(nvg, ox, wy, W * sx, wh)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, ox, wy, ox, wy + wh, col(PAL.wallStone), col(PAL.wallDark)))
    nvgFill(nvg)
    -- 垛口
    local mw = W / 12
    for i = 0, 11, 2 do
        nvgBeginPath(nvg); nvgRect(nvg, ox + i * mw * sx, wy - 8 * sy, mw * sx, 8 * sy + 1)
        nvgFillColor(nvg, col(PAL.wallStone)); nvgFill(nvg)
    end
    -- 砖缝
    nvgBeginPath(nvg)
    for r = 1, 2 do
        local ly = wy + r * wh / 3
        nvgMoveTo(nvg, ox, ly); nvgLineTo(nvg, ox + W * sx, ly)
        for c = 0, 8 do
            local bx = ox + (c * 45 + (r % 2) * 22) * sx
            nvgMoveTo(nvg, bx, ly - wh / 3); nvgLineTo(nvg, bx, ly)
        end
    end
    nvgStrokeColor(nvg, nvgRGBA(70, 64, 60, 120)); nvgStrokeWidth(nvg, 1); nvgStroke(nvg)
    -- 城墙破损提示：血越少越红
    if wallK < 1 then
        nvgBeginPath(nvg); nvgRect(nvg, ox, wy - 8 * sy, W * sx, wh + 8 * sy)
        nvgFillColor(nvg, col(PAL.bad, (1 - wallK) * 0.35)); nvgFill(nvg)
    end
    -- 金色四叶草旗
    for _, fx in ipairs(FLAG_X) do
        local bx, byy = ox + W * fx * sx, wy + 2 * sy
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, bx - 9 * s, byy); nvgLineTo(nvg, bx + 9 * s, byy)
        nvgLineTo(nvg, bx + 9 * s, byy + 26 * sy); nvgLineTo(nvg, bx, byy + 20 * sy); nvgLineTo(nvg, bx - 9 * s, byy + 26 * sy)
        nvgClosePath(nvg)
        nvgFillColor(nvg, col(PAL.luck, 1, 0.9)); nvgFill(nvg)
        Art.Clover(nvg, bx, byy + 9 * sy, 5 * s, true, 1)
    end
end

---------------------------------------------------------------------------
-- 场景：骰盘（木框 + 黄铜铆钉 + 墨绿毡布）
---------------------------------------------------------------------------
function Art.DrawTray(nvg, x, y, w, h, m)
    -- 木框
    nvgBeginPath(nvg); nvgRoundedRect(nvg, x, y, w, h, 16)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, x, y, x, y + h, col(PAL.woodLight), col(PAL.woodDark)))
    nvgFill(nvg)
    nvgStrokeColor(nvg, col(PAL.ink)); nvgStrokeWidth(nvg, 2); nvgStroke(nvg)
    -- 木纹
    nvgBeginPath(nvg)
    for i = 1, 3 do
        local ly = y + i * m / 4
        nvgMoveTo(nvg, x + 14, ly); nvgBezierTo(nvg, x + w * 0.3, ly - 2, x + w * 0.6, ly + 2, x + w - 14, ly)
        local by = y + h - i * m / 4
        nvgMoveTo(nvg, x + 14, by); nvgBezierTo(nvg, x + w * 0.4, by + 2, x + w * 0.7, by - 2, x + w - 14, by)
    end
    nvgStrokeColor(nvg, nvgRGBA(60, 34, 18, 70)); nvgStrokeWidth(nvg, 1); nvgStroke(nvg)
    -- 毡布
    local fx, fy, fw, fh = x + m, y + m, w - m * 2, h - m * 2
    nvgBeginPath(nvg); nvgRoundedRect(nvg, fx, fy, fw, fh, 10)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, fx + fw / 2, fy + fh / 2, fh * 0.2, fw * 0.62, col(PAL.feltCenter), col(PAL.feltEdge)))
    nvgFill(nvg)
    -- 毡布内阴影（顶部）
    nvgBeginPath(nvg); nvgRoundedRect(nvg, fx, fy, fw, fh, 10)
    nvgFillPaint(nvg, nvgBoxGradient(nvg, fx, fy + 4, fw, fh - 4, 10, 12, nvgRGBA(0, 0, 0, 0), nvgRGBA(0, 0, 0, 90)))
    nvgFill(nvg)
    -- 中央四叶草水印（转运）
    Art.Clover(nvg, fx + fw / 2, fy + fh / 2 - 6, min(fw, fh) * 0.28, false, 1)
    -- 黄铜铆钉
    for _, cr in ipairs(CORNERS) do
        local px, py = x + w * cr[3] + m * cr[1], y + h * cr[4] + m * cr[2]
        fillCircle(nvg, px, py, m * 0.32, col(PAL.brassDark))
        fillCircle(nvg, px - 1, py - 1, m * 0.22, col(PAL.brass))
    end
end

--- 组合横幅（金色缎带）
function Art.Banner(nvg, cx, cy, w, h, text, c, scale, a)
    nvgSave(nvg)
    nvgTranslate(nvg, cx, cy)
    nvgScale(nvg, scale, scale)
    nvgGlobalAlpha(nvg, a)
    local hw, hh = w / 2, h / 2
    -- 缎带尾巴
    for side = -1, 1, 2 do
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, side * (hw - 10), -hh + 6)
        nvgLineTo(nvg, side * (hw + 22), -hh + 6)
        nvgLineTo(nvg, side * (hw + 10), 4)
        nvgLineTo(nvg, side * (hw + 22), hh + 6)
        nvgLineTo(nvg, side * (hw - 10), hh + 6)
        nvgClosePath(nvg)
        nvgFillColor(nvg, col(c, 1, 0.65)); nvgFill(nvg)
    end
    nvgBeginPath(nvg); nvgRoundedRect(nvg, -hw, -hh, w, h, 8)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, -hh, 0, hh, mixWhite(c, 0.35), col(c, 1, 0.85)))
    nvgFill(nvg)
    nvgStrokeColor(nvg, col(PAL.ink)); nvgStrokeWidth(nvg, 2); nvgStroke(nvg)
    Art.Text(nvg, 0, 1, text, h * 0.62, PAL.text, 1, PAL.ink)
    nvgRestore(nvg)
end

return Art
