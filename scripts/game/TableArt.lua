-- TableArt.lua
-- 牌桌渲染（伪 3D）：透视桌面 + 真 3D 旋转骰子 + 空中翻面的牌 + 旋转的硬币 + 落影 / 尘土 / 拖尾 / 配对光线。
-- 所有坐标都在「牌桌逻辑空间」（Tray.VIEW_W × Tray.VIEW_H）里，调用方先 nvgTranslate/nvgScale 到控件。
--
-- 立体感来源（给落地贴图的 AI 参考）：
--   1. 透视：远处缩小（f = 1/(1+y/520)），桌面画成梯形
--   2. 高度：物体离桌面越高 → 越往上、落影越大越淡、与本体分离
--   3. 明暗：固定左上方光源，骰子三个可见面亮度不同；牌/币翻面时亮度随法线变化
--   4. 每个面用仿射变换（nvgTransform）贴图，牌面文字/骰点跟着透视一起变形

local Config = require("game/Config")
local Art = require("game/Art")
local Tray = require("game/Tray")

local TableArt = {}
local PAL = Config.PAL
local col, mixWhite = Art.col, Art.mixWhite
local P = Tray.Project
local abs, sqrt, sin, cos, min, max, floor, pi = math.abs, math.sqrt, math.sin, math.cos, math.min, math.max, math.floor, math.pi

-- 视线方向（指向观察者）与光源方向（单位向量）
local VX, VY, VZ = 0, -0.55, 0.835
local LX, LY, LZ = -0.36, -0.46, 0.81

-- 骰点布局（面内 [-1,1] 坐标）
local PIPS = {
    { 0, 0 },
    { -0.5, -0.5, 0.5, 0.5 },
    { -0.5, -0.5, 0, 0, 0.5, 0.5 },
    { -0.5, -0.5, 0.5, -0.5, -0.5, 0.5, 0.5, 0.5 },
    { -0.5, -0.5, 0.5, -0.5, 0, 0, -0.5, 0.5, 0.5, 0.5 },
    { -0.5, -0.55, 0.5, -0.55, -0.5, 0, 0.5, 0, -0.5, 0.55, 0.5, 0.55 },
}
-- 每个面的两条切线（局部轴下标：1=X 2=Y 3=Z）
local FACE_TAN = { { 2, 3 }, { 2, 3 }, { 1, 3 }, { 1, 3 }, { 1, 2 }, { 1, 2 } }

local function clamp01(v) return v < 0 and 0 or (v > 1 and 1 or v) end

-- 当前 nvg 变换下，设置一个「局部 2D → 屏幕」的仿射：原点 C，局部 x 轴 → (ax,ay)，局部 y 轴 → (bx,by)
local function affine(nvg, cx, cy, ax, ay, bx, by)
    nvgTransform(nvg, ax, ay, bx, by, cx, cy)
end

---------------------------------------------------------------------------
-- 桌子
---------------------------------------------------------------------------
local RIM_H = 20

function TableArt.DrawTable(nvg, t)
    local W, D = Tray.W, Tray.D
    -- 桌框外沿（木）
    local ax, ay = P(-16, -14, 0)
    local bx, by = P(W + 16, -14, 0)
    local cx2, cy2 = P(W + 16, D + 12, RIM_H)
    local dx, dy = P(-16, D + 12, RIM_H)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, ax, ay); nvgLineTo(nvg, bx, by); nvgLineTo(nvg, cx2, cy2); nvgLineTo(nvg, dx, dy)
    nvgClosePath(nvg)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, dy, 0, ay, col(PAL.woodLight, 1, 0.85), col(PAL.woodLight, 1, 1.05)))
    nvgFill(nvg)

    -- 毡布
    local f1x, f1y = P(0, 0, 0)
    local f2x, f2y = P(W, 0, 0)
    local f3x, f3y = P(W, D, 0)
    local f4x, f4y = P(0, D, 0)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, f1x, f1y); nvgLineTo(nvg, f2x, f2y); nvgLineTo(nvg, f3x, f3y); nvgLineTo(nvg, f4x, f4y)
    nvgClosePath(nvg)
    local mx, my = P(W / 2, D * 0.45, 0)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, mx, my, 20, 200, col(PAL.feltCenter, 1, 1.12), col(PAL.feltEdge)))
    nvgFill(nvg)

    -- 毡布纹理：极淡的菱形格（透视下自然收拢）
    nvgBeginPath(nvg)
    for i = 0, 8 do
        local x0 = i * W / 8
        local sx1, sy1 = P(x0, 0, 0)
        local sx2, sy2 = P(min(W, x0 + D * 0.6), min(D, (W - x0) / 0.6), 0)
        nvgMoveTo(nvg, sx1, sy1); nvgLineTo(nvg, sx2, sy2)
        local sx3, sy3 = P(max(0, x0 - D * 0.6), min(D, x0 / 0.6), 0)
        nvgMoveTo(nvg, sx1, sy1); nvgLineTo(nvg, sx3, sy3)
    end
    nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, 10)); nvgStrokeWidth(nvg, 1); nvgStroke(nvg)

    -- 四叶草水印（贴在桌面上，用仿射压扁）
    do
        local cx, cy, f = P(W / 2, D * 0.5, 0)
        local _, cy2b = P(W / 2, D * 0.5 + 10, 0)
        nvgSave(nvg)
        affine(nvg, cx, cy, f, 0, 0, (cy - cy2b) / 10)
        Art.Clover(nvg, 0, 0, 46, false, 0.9)
        nvgRestore(nvg)
    end

    -- 远边 / 左右挡板内侧（立起来的木条，投下阴影）
    local function wall(x1, y1, x2, y2, shade)
        local p1x, p1y = P(x1, y1, 0)
        local p2x, p2y = P(x2, y2, 0)
        local p3x, p3y = P(x2, y2, RIM_H)
        local p4x, p4y = P(x1, y1, RIM_H)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, p1x, p1y); nvgLineTo(nvg, p2x, p2y); nvgLineTo(nvg, p3x, p3y); nvgLineTo(nvg, p4x, p4y)
        nvgClosePath(nvg)
        nvgFillColor(nvg, col(PAL.woodDark, 1, shade)); nvgFill(nvg)
        -- 顶边黄铜包边
        nvgBeginPath(nvg); nvgMoveTo(nvg, p4x, p4y); nvgLineTo(nvg, p3x, p3y)
        nvgStrokeColor(nvg, col(PAL.brass, 0.9)); nvgStrokeWidth(nvg, 1.6); nvgStroke(nvg)
    end
    wall(0, D, W, D, 1.15)
    wall(0, 0, 0, D, 0.95)
    wall(W, 0, W, D, 1.35)
    -- 挡板在毡布上的接触阴影
    local s1x, s1y = P(0, D, 0)
    local s2x, s2y = P(W, D, 0)
    local _, s3y = P(W, D - 26, 0)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, s1x, s1y); nvgLineTo(nvg, s2x, s2y); nvgLineTo(nvg, s2x, s3y); nvgLineTo(nvg, s1x, s3y)
    nvgClosePath(nvg)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, s1y, 0, s3y, nvgRGBA(0, 0, 0, 90), nvgRGBA(0, 0, 0, 0)))
    nvgFill(nvg)

    -- 黄铜角钉
    for _, cp in ipairs(TableArt.CORNERS) do
        local px, py, f = P(cp[1], cp[2], cp[3])
        nvgBeginPath(nvg); nvgCircle(nvg, px, py, 4.5 * f); nvgFillColor(nvg, col(PAL.brassDark)); nvgFill(nvg)
        nvgBeginPath(nvg); nvgCircle(nvg, px - 0.8, py - 0.8, 3 * f); nvgFillColor(nvg, col(PAL.brass)); nvgFill(nvg)
    end
end
do
    local W, D = Tray.W, Tray.D
    TableArt.CORNERS = { { -8, -7, 0 }, { W + 8, -7, 0 }, { -8, D + 6, RIM_H }, { W + 8, D + 6, RIM_H } }
end

--- 近边（桌子前沿立面）——在物体之前画；飞在空中靠近玩家的物体会盖住它
function TableArt.DrawFrontEdge(nvg)
    local W = Tray.W
    local ax, ay = P(-16, -14, 0)
    local bx, by = P(W + 16, -14, 0)
    nvgBeginPath(nvg)
    nvgRect(nvg, ax, ay, bx - ax, 16)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, ay, 0, ay + 16, col(PAL.woodDark, 1, 1.2), col(PAL.woodDark, 1, 0.7)))
    nvgFill(nvg)
    nvgBeginPath(nvg); nvgMoveTo(nvg, ax, ay + 1); nvgLineTo(nvg, bx, by + 1)
    nvgStrokeColor(nvg, col(PAL.brass)); nvgStrokeWidth(nvg, 2); nvgStroke(nvg)
end

---------------------------------------------------------------------------
-- 落影
---------------------------------------------------------------------------
local function shadow(nvg, o, size)
    local gx, gy, f = P(o.x, max(o.y, -8), 0)
    local lift = max(0, o.z - size * 0.5)
    local k = 1 / (1 + lift / 55)
    local rx = size * f * (1.05 + lift / 90)
    local ry = rx * 0.5
    -- 光源在左上 → 影子略偏右下
    gx = gx + lift * 0.18 * f
    gy = gy + lift * 0.06 * f
    nvgBeginPath(nvg)
    nvgEllipse(nvg, gx, gy, rx * 1.3, ry * 1.3)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, gx, gy, rx * 0.3, rx * 1.3, nvgRGBA(0, 0, 0, floor(150 * k * (o.alpha or 1))), nvgRGBA(0, 0, 0, 0)))
    nvgFill(nvg)
end

local function streak(nvg, o, size)
    local sp = abs(o.vx) + abs(o.vy) + abs(o.vz)
    if o.z < 6 or sp < 260 then return end
    local x1, y1, f = P(o.x - o.vx * 0.045, o.y - o.vy * 0.045, max(0, o.z - o.vz * 0.045))
    local x2, y2 = P(o.x, o.y, o.z)
    nvgBeginPath(nvg); nvgMoveTo(nvg, x1, y1); nvgLineTo(nvg, x2, y2)
    nvgStrokeColor(nvg, nvgRGBA(255, 250, 230, floor(min(70, sp / 10))))
    nvgStrokeWidth(nvg, size * f * 0.9); nvgStroke(nvg)
end

---------------------------------------------------------------------------
-- 骰子（真 3D：6 个面按法线裁剪，每面仿射贴图）
---------------------------------------------------------------------------
local function rowOf(o, i)
    if i == 1 then return o.r11, o.r21, o.r31 elseif i == 2 then return o.r12, o.r22, o.r32 end
    return o.r13, o.r23, o.r33
end

function TableArt.DrawDie(nvg, o, t)
    local h = Tray.DIE_H
    local def = Config.DICE_TYPES[o.src and o.src.type or "normal"]
    local base = (def and def.tint) or PAL.ivory
    -- 发光（结算时）
    if o.glow then
        local gx, gy, f = P(o.x, o.y, 0)
        local p = 0.65 + 0.35 * sin(o.glowT * 7)
        nvgBeginPath(nvg); nvgCircle(nvg, gx, gy - 6 * f, h * 2.6 * f)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, gx, gy - 6 * f, h * 0.6 * f, h * 2.6 * f, col(o.glow, 0.7 * p), col(o.glow, 0)))
        nvgFill(nvg)
    end
    for k = 1, 6 do
        local nx, ny, nz = Tray.FaceNormal(o, k)
        local vis = nx * VX + ny * VY + nz * VZ
        if vis > 0.02 then
            local ti = FACE_TAN[k]
            local ux, uy, uz = rowOf(o, ti[1])
            local wx, wy, wz = rowOf(o, ti[2])
            local cxw, cyw, czw = o.x + nx * h, o.y + ny * h, o.z + nz * h
            local cx, cy = P(cxw, cyw, czw)
            local axp, ayp = P(cxw + ux * h, cyw + uy * h, czw + uz * h)
            local bxp, byp = P(cxw + wx * h, cyw + wy * h, czw + wz * h)
            local light = 0.6 + 0.42 * max(0, nx * LX + ny * LY + nz * LZ)
            nvgSave(nvg)
            affine(nvg, cx, cy, (axp - cx) / h, (ayp - cy) / h, (bxp - cx) / h, (byp - cy) / h)
            nvgBeginPath(nvg); nvgRoundedRect(nvg, -h, -h, h * 2, h * 2, h * 0.32)
            nvgFillColor(nvg, col(base, 1, light)); nvgFill(nvg)
            nvgStrokeColor(nvg, col(base, 1, light * 0.62)); nvgStrokeWidth(nvg, 1.1); nvgStroke(nvg)
            -- 内倒角高光
            nvgBeginPath(nvg); nvgRoundedRect(nvg, -h * 0.82, -h * 0.82, h * 1.64, h * 1.64, h * 0.26)
            nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, floor(60 * light))); nvgStrokeWidth(nvg, 1); nvgStroke(nvg)
            -- 点数（中式骰：1、4 点为红色）
            local v = o.vals[k]
            local pip = PIPS[v]
            local red = (v == 1 or v == 4)
            local pr = (v == 1) and h * 0.3 or h * 0.17
            for j = 1, #pip, 2 do
                nvgBeginPath(nvg); nvgCircle(nvg, pip[j] * h * 1.05, pip[j + 1] * h * 1.05, pr)
                if red then nvgFillColor(nvg, nvgRGBA(floor(200 * light), 30, 40, 255))
                else nvgFillColor(nvg, nvgRGBA(floor(40 * light), floor(30 * light), floor(30 * light), 255)) end
                nvgFill(nvg)
            end
            nvgRestore(nvg)
        end
    end
end

---------------------------------------------------------------------------
-- 牌（Rz(yaw)·Rx(flip)：局部 x = 牌宽，y = 牌长，z = 牌面法线）
---------------------------------------------------------------------------
local RANK_TEXT = { J = "J", Q = "Q", K = "K", A = "A", W = "王" }

local function drawCardFront(nvg, o, a, b, light)
    local src = o.src
    local red = Config.SUITS[src.suit or "S"] and Config.SUITS[src.suit or "S"].red
    local rk = Config.RANKS[src.rank]
    nvgBeginPath(nvg); nvgRoundedRect(nvg, -a, -b, a * 2, b * 2, a * 0.22)
    nvgFillColor(nvg, col(PAL.ivory, 1, light)); nvgFill(nvg)
    nvgStrokeColor(nvg, nvgRGBA(120, 96, 70, 255)); nvgStrokeWidth(nvg, 0.9); nvgStroke(nvg)
    nvgBeginPath(nvg); nvgRoundedRect(nvg, -a * 0.82, -b * 0.86, a * 1.64, b * 1.72, a * 0.14)
    nvgStrokeColor(nvg, col(PAL.brass, 0.85)); nvgStrokeWidth(nvg, 0.8); nvgStroke(nvg)
    -- 中央：这张牌召唤的兵种徽记
    local unit = rk and rk.unit
    if unit then
        nvgBeginPath(nvg); nvgCircle(nvg, 0, b * 0.08, a * 0.62)
        nvgFillColor(nvg, col(Config.FACES[unit].color, 0.16)); nvgFill(nvg)
        Art.DrawFace(nvg, unit, 0, b * 0.08, a * 0.5, 1)
    else
        Art.DrawFace(nvg, "star", 0, b * 0.08, a * 0.55, 1)
    end
    -- 角标：点数 + 花色
    nvgFontFace(nvg, Art.FONT_BOLD)
    nvgFontSize(nvg, a * 0.78)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, red and col(PAL.suitRed) or col(PAL.suitBlack))
    nvgText(nvg, -a * 0.58, -b * 0.66, RANK_TEXT[src.rank] or "?")
    Art.Suit(nvg, src.suit or "S", -a * 0.58, -b * 0.33, a * 0.2, 1)
    nvgSave(nvg)
    nvgRotate(nvg, pi)
    nvgText(nvg, -a * 0.58, -b * 0.66, RANK_TEXT[src.rank] or "?")
    Art.Suit(nvg, src.suit or "S", -a * 0.58, -b * 0.33, a * 0.2, 1)
    nvgRestore(nvg)
end

local function drawCardBack(nvg, a, b, light)
    nvgBeginPath(nvg); nvgRoundedRect(nvg, -a, -b, a * 2, b * 2, a * 0.22)
    nvgFillColor(nvg, col(PAL.cardBack, 1, light)); nvgFill(nvg)
    nvgBeginPath(nvg); nvgRoundedRect(nvg, -a * 0.8, -b * 0.85, a * 1.6, b * 1.7, a * 0.12)
    nvgStrokeColor(nvg, col(PAL.brass, 0.9)); nvgStrokeWidth(nvg, 1); nvgStroke(nvg)
    nvgBeginPath(nvg)
    for i = -3, 3 do
        nvgMoveTo(nvg, -a * 0.8, i * b * 0.25); nvgLineTo(nvg, a * 0.8, i * b * 0.25 + a * 0.8)
    end
    nvgStrokeColor(nvg, col(PAL.brass, 0.25)); nvgStrokeWidth(nvg, 0.8); nvgStroke(nvg)
    Art.Clover(nvg, 0, -b * 0.06, a * 0.5, true, 1)
end

function TableArt.DrawCard(nvg, o, t)
    local a, b = Tray.CARD_A, Tray.CARD_B
    local lift = o.lift or 0
    local z = o.z + lift * lift * 900
    local alpha = clamp01(1 - lift * 2.2)
    if alpha <= 0 then return end
    local cyw, syw = cos(o.yaw), sin(o.yaw)
    local cf, sf = cos(o.flip), sin(o.flip)
    -- 局部轴（世界）
    local exx, exy, exz = cyw, syw, 0
    local eyx, eyy, eyz = -syw * cf, cyw * cf, sf
    local nx, ny, nz = syw * sf, -cyw * sf, cf
    local cx, cy = P(o.x, o.y, z)
    local axp, ayp = P(o.x + exx * a, o.y + exy * a, z + exz * a)
    local bxp, byp = P(o.x + eyx * b, o.y + eyy * b, z + eyz * b)
    local vis = nx * VX + ny * VY + nz * VZ
    local light = 0.72 + 0.32 * abs(nx * LX + ny * LY + nz * LZ)

    nvgSave(nvg)
    nvgGlobalAlpha(nvg, alpha)
    affine(nvg, cx, cy, (axp - cx) / a, (ayp - cy) / a, (bxp - cx) / b, (byp - cy) / b)
    if o.glow then
        local p = 0.6 + 0.4 * sin(o.glowT * 7)
        nvgBeginPath(nvg); nvgRect(nvg, -a * 1.8, -b * 1.6, a * 3.6, b * 3.2)
        nvgFillPaint(nvg, nvgBoxGradient(nvg, -a, -b, a * 2, b * 2, a * 0.3, a * 0.7, col(o.glow, 0.85 * p), col(o.glow, 0)))
        nvgFill(nvg)
    end
    -- 厚度：先画一层略偏下的暗边
    nvgBeginPath(nvg); nvgRoundedRect(nvg, -a, -b + 1.2, a * 2, b * 2, a * 0.22)
    nvgFillColor(nvg, nvgRGBA(90, 70, 50, 255)); nvgFill(nvg)
    if vis >= 0 then drawCardFront(nvg, o, a, b, light) else drawCardBack(nvg, a, b, light) end
    nvgRestore(nvg)
end

---------------------------------------------------------------------------
-- 硬币（翻转 + 落地后陀螺式摆动）
---------------------------------------------------------------------------
local function coinEmblem(nvg, type, r, c)
    if type == "copper" then
        nvgBeginPath(nvg); nvgRect(nvg, -r * 0.24, -r * 0.24, r * 0.48, r * 0.48)
        nvgFillColor(nvg, col(c, 1, 0.5)); nvgFill(nvg)
    elseif type == "lucky" then
        Art.Clover(nvg, 0, -r * 0.08, r * 0.55, true, 1)
    elseif type == "gambler" then
        local p5 = PIPS[5]
        for j = 1, #p5, 2 do
            nvgBeginPath(nvg); nvgCircle(nvg, p5[j] * r * 0.8, p5[j + 1] * r * 0.8, r * 0.12)
            nvgFillColor(nvg, nvgRGBA(255, 240, 220, 255)); nvgFill(nvg)
        end
    elseif type == "copy" then
        nvgBeginPath(nvg); nvgRect(nvg, -r * 0.4, -r * 0.35, r * 0.5, r * 0.6)
        nvgRect(nvg, -r * 0.1, -r * 0.2, r * 0.5, r * 0.6)
        nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, 230)); nvgStrokeWidth(nvg, 1.2); nvgStroke(nvg)
    elseif type == "eagle" then
        Art.DrawIcon(nvg, "crown", 0, 0, r * 0.5)
    elseif type == "berserk" then
        Art.DrawIcon(nvg, "bolt", 0, 0, r * 0.55)
    end
end

function TableArt.DrawCoin(nvg, o, t)
    local r = Tray.COIN_R
    local def = Config.COINS[o.src.type] or Config.COINS.copper
    local c = def.color
    local flip = o.flip + (o.wob or 0) * sin(o.wobPhase or 0) * 1.0
    local yaw = o.yaw + (o.wob or 0) * cos(o.wobPhase or 0)
    local cyw, syw = cos(yaw), sin(yaw)
    local cf, sf = cos(flip), sin(flip)
    local exx, exy, exz = cyw, syw, 0
    local eyx, eyy, eyz = -syw * cf, cyw * cf, sf
    local nx, ny, nz = syw * sf, -cyw * sf, cf
    local vis = nx * VX + ny * VY + nz * VZ
    local light = 0.68 + 0.4 * abs(nx * LX + ny * LY + nz * LZ)
    local th = 1.6       -- 半厚度
    for pass = 1, 2 do
        local sgn = (vis >= 0) and 1 or -1
        local off = (pass == 1) and -th * sgn or th * sgn
        local px, py, pz = o.x + nx * off, o.y + ny * off, o.z + nz * off
        local cx, cy = P(px, py, pz)
        local axp, ayp = P(px + exx * r, py + exy * r, pz + exz * r)
        local bxp, byp = P(px + eyx * r, py + eyy * r, pz + eyz * r)
        nvgSave(nvg)
        affine(nvg, cx, cy, (axp - cx) / r, (ayp - cy) / r, (bxp - cx) / r, (byp - cy) / r)
        nvgBeginPath(nvg); nvgCircle(nvg, 0, 0, r)
        if pass == 1 then
            nvgFillColor(nvg, col(c, 1, 0.45)); nvgFill(nvg)    -- 币边
        else
            local heads = vis >= 0
            if heads then
                nvgFillPaint(nvg, nvgLinearGradient(nvg, -r, -r, r, r, mixWhite(c, 0.35), col(c, 1, 0.8 * light)))
            else
                nvgFillPaint(nvg, nvgLinearGradient(nvg, -r, -r, r, r, col(c, 1, 0.9 * light), col(c, 1, 0.55 * light)))
            end
            nvgFill(nvg)
            nvgBeginPath(nvg); nvgCircle(nvg, 0, 0, r * 0.8)
            nvgStrokeColor(nvg, col(c, 1, 0.5)); nvgStrokeWidth(nvg, 1); nvgStroke(nvg)
            if heads then
                coinEmblem(nvg, o.src.type, r, c)
            else
                nvgBeginPath(nvg); nvgCircle(nvg, 0, 0, r * 0.45)
                nvgStrokeColor(nvg, col(c, 1, 0.45)); nvgStrokeWidth(nvg, 1.4); nvgStroke(nvg)
            end
            -- 高光弧
            nvgBeginPath(nvg); nvgArc(nvg, 0, 0, r * 0.88, pi * 1.1, pi * 1.5, NVG_CW)
            nvgStrokeColor(nvg, nvgRGBA(255, 255, 240, floor(150 * light))); nvgStrokeWidth(nvg, 1.2); nvgStroke(nvg)
        end
        nvgRestore(nvg)
    end
    if o.glow then
        local gx, gy, f = P(o.x, o.y, o.z)
        local p = 0.6 + 0.4 * sin(o.glowT * 7)
        nvgBeginPath(nvg); nvgCircle(nvg, gx, gy, r * 2.2 * f)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, gx, gy, r * 0.8 * f, r * 2.2 * f, col(o.glow, 0.6 * p), col(o.glow, 0)))
        nvgFill(nvg)
    end
end

---------------------------------------------------------------------------
-- 结算演出：配对光线 / 兵数角标 / 硬币文字
---------------------------------------------------------------------------
local function pairLines(nvg, tray, k)
    for i = 1, tray.count do
        local d = tray.items[i]
        if d.kind == "die" and d.pair then
            local c = tray.items[d.pair]
            local x1, y1 = P(d.x, d.y, Tray.DIE_H * 2)
            local x2, y2 = P(c.x, c.y, 2)
            local mx, my = (x1 + x2) / 2, min(y1, y2) - 26
            -- 二次贝塞尔按进度截断：取 0..k 的点近似
            local ex = (1 - k) * (1 - k) * x1 + 2 * (1 - k) * k * mx + k * k * x2
            local ey = (1 - k) * (1 - k) * y1 + 2 * (1 - k) * k * my + k * k * y2
            local qx = x1 + (mx - x1) * k
            local qy = y1 + (my - y1) * k
            for pass = 1, 2 do
                nvgBeginPath(nvg); nvgMoveTo(nvg, x1, y1); nvgQuadTo(nvg, qx, qy, ex, ey)
                if pass == 1 then
                    nvgStrokeColor(nvg, col(PAL.luck, 0.35)); nvgStrokeWidth(nvg, 6)
                else
                    nvgStrokeColor(nvg, mixWhite(PAL.luck, 0.5, 0.95)); nvgStrokeWidth(nvg, 2)
                end
                nvgStroke(nvg)
            end
            nvgBeginPath(nvg); nvgCircle(nvg, ex, ey, 3.5)
            nvgFillColor(nvg, nvgRGBA(255, 250, 220, 255)); nvgFill(nvg)
        end
    end
end

local function bubble(nvg, x, y, text, size, c, pop)
    nvgSave(nvg)
    nvgTranslate(nvg, x, y)
    nvgScale(nvg, pop, pop)
    nvgFontFace(nvg, Art.FONT_BOLD)
    nvgFontSize(nvg, size)
    local w = size * min(3.2, 0.9 + 0.3 * #text)   -- #text 为 UTF-8 字节数，粗估宽度
    nvgBeginPath(nvg); nvgRoundedRect(nvg, -w / 2, -size * 0.62, w, size * 1.24, size * 0.62)
    nvgFillColor(nvg, col(PAL.ink, 0.88)); nvgFill(nvg)
    nvgStrokeColor(nvg, col(c)); nvgStrokeWidth(nvg, 1.5); nvgStroke(nvg)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, col(c))
    nvgText(nvg, 0, 1, text)
    nvgRestore(nvg)
end

local function popScale(t)
    if t < 0 then return 0 end
    if t < 0.15 then return t / 0.15 * 1.25 end
    if t < 0.28 then return 1.25 - (t - 0.15) / 0.13 * 0.25 end
    return 1
end

---------------------------------------------------------------------------
-- 总入口
---------------------------------------------------------------------------
function TableArt.Draw(nvg, tray, t, resolveAt)
    TableArt.DrawTable(nvg, t)

    -- 尘土（落桌时扬起的毡毛）
    for _, p in ipairs(tray.puffs) do
        if p.life > 0 then
            local k = p.life / p.max
            local px, py, f = P(p.x, p.y, 0)
            local r = (8 + (1 - k) * 18) * p.size * f
            nvgBeginPath(nvg); nvgEllipse(nvg, px, py, r, r * 0.45)
            nvgFillColor(nvg, nvgRGBA(190, 230, 200, floor(70 * k))); nvgFill(nvg)
        end
    end

    local order = tray:SortedOrder()
    -- 先画所有落影（都在桌面上）
    for i = 1, tray.count do
        local o = tray.items[order[i]]
        if o.active and o.delay <= 0 then
            local size = o.kind == "die" and Tray.DIE_H or (o.kind == "card" and Tray.CARD_A * 1.15 or Tray.COIN_R)
            if not (o.lift and o.lift > 0) then shadow(nvg, o, size) end
        end
    end
    TableArt.DrawFrontEdge(nvg)
    -- 出手的挥动弧光
    if tray.swoosh > 0 then
        local k = tray.swoosh / 0.35
        local cx, cy = P(Tray.W / 2, -20, 0)
        nvgBeginPath(nvg)
        nvgArc(nvg, cx, cy + 40, 90, pi * (1.15 + (1 - k) * 0.2), pi * (1.6 + (1 - k) * 0.25), NVG_CW)
        nvgStrokeColor(nvg, nvgRGBA(255, 250, 230, floor(120 * k))); nvgStrokeWidth(nvg, 10 * k + 1); nvgStroke(nvg)
    end
    -- 物体（远 → 近）
    for i = 1, tray.count do
        local o = tray.items[order[i]]
        if o.active and o.delay <= 0 then
            local size = o.kind == "die" and Tray.DIE_H * 2 or (o.kind == "card" and Tray.CARD_A * 1.6 or Tray.COIN_R * 1.6)
            streak(nvg, o, size)
            if o.kind == "die" then TableArt.DrawDie(nvg, o, t)
            elseif o.kind == "card" then TableArt.DrawCard(nvg, o, t)
            else TableArt.DrawCoin(nvg, o, t) end
        end
    end

    -- 结算演出
    local st = tray.showT
    if st >= 0 and resolveAt then
        local k = clamp01((st - resolveAt.pair) / 0.3)
        if k > 0 then pairLines(nvg, tray, k) end
        for i = 1, tray.count do
            local o = tray.items[i]
            if o.kind == "coin" and o.coinText then
                local x, y = P(o.x, o.y, 26)
                bubble(nvg, x, y, o.coinText, 11, o.coinGood == false and PAL.bad or PAL.luck, popScale(st - resolveAt.coins))
            end
            if o.kind == "card" and o.badge and not (o.lift and o.lift > 0.25) then
                local x, y = P(o.x, o.y, 34)
                bubble(nvg, x, y, o.badge, 14, PAL.luck, popScale(st - resolveAt.pair - 0.25))
            end
        end
        -- 横幅：同一时间只显示最新的一条（在桌子远边上方的横幅带里，不挡桌面）
        local cur
        for _, bn in ipairs(tray.banners) do
            if st >= bn.at and (not cur or bn.at >= cur.at) then cur = bn end
        end
        if cur then
            local bt = st - cur.at
            if bt < 1.8 then
                local sc = popScale(bt) * (cur.big and 1.08 or 0.92)
                local a = bt > 1.45 and (1.8 - bt) / 0.35 or 1
                Art.Banner(nvg, Tray.VIEW_W / 2, 26, cur.big and 190 or 160, 32, cur.text, cur.color, sc, a)
            end
        end
    end
end

return TableArt
