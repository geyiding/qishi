-- TableArt.lua
-- 牌桌渲染（纯俯视 + 伪 3D 物体）：优先渲染正式贴图（Assets），缺失时无缝回退至程序化 NanoVG。

local Config = require("game/Config")
local Art = require("game/Art")
local Tray = require("game/Tray")
local Assets = require("game/Assets")

local TableArt = {}
local PAL = Config.PAL
local col, mixWhite = Art.col, Art.mixWhite
local P = Tray.Project
local abs, sin, cos, min, max, floor, pi = math.abs, math.sin, math.cos, math.min, math.max, math.floor, math.pi

local VX, VY, VZ = 0, 0, 1
local LX, LY, LZ = -0.38, 0.38, 0.84

local PIPS = {
    { 0, 0 },
    { -0.5, -0.5, 0.5, 0.5 },
    { -0.5, -0.5, 0, 0, 0.5, 0.5 },
    { -0.5, -0.5, 0.5, -0.5, -0.5, 0.5, 0.5, 0.5 },
    { -0.5, -0.5, 0.5, -0.5, 0, 0, -0.5, 0.5, 0.5, 0.5 },
    { -0.5, -0.55, 0.5, -0.55, -0.5, 0, 0.5, 0, -0.5, 0.55, 0.5, 0.55 },
}
local FACE_TAN = { { 2, 3 }, { 2, 3 }, { 1, 3 }, { 1, 3 }, { 1, 2 }, { 1, 2 } }

local function clamp01(v) return v < 0 and 0 or (v > 1 and 1 or v) end

local function affine(nvg, cx, cy, ax, ay, bx, by)
    nvgTransform(nvg, ax, ay, bx, by, cx, cy)
end

---------------------------------------------------------------------------
-- 桌子（纯俯视，铺满控件）
---------------------------------------------------------------------------
function TableArt.DrawTable(nvg, t)
    local VW, VH, R = Tray.VIEW_W, Tray.VIEW_H, Tray.RIM
    if Assets.DrawNineSlice(nvg, "table_bg", 0, 0, VW, VH, { 52, 52, 52, 52 }, { R + 2, R + 2, R + 2, R + 2 }, 1) then
        return
    end
    -- 程序化兜底
    nvgBeginPath(nvg); nvgRoundedRect(nvg, 0, 0, VW, VH, 12)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, 0, 0, VH, col(PAL.woodLight), col(PAL.woodDark, 1, 1.1)))
    nvgFill(nvg)
    local fx, fy, fw, fh = R, R, VW - R * 2, VH - R * 2
    nvgBeginPath(nvg); nvgRoundedRect(nvg, fx, fy, fw, fh, 6)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, VW / 2, VH / 2, fh * 0.2, fw * 0.62, col(PAL.feltCenter, 1, 1.12), col(PAL.feltEdge)))
    nvgFill(nvg)
    nvgBeginPath(nvg)
    local step = 30
    for k = -math.ceil(fh / step), math.ceil(fw / step) do
        local x0 = fx + k * step
        nvgMoveTo(nvg, x0, fy); nvgLineTo(nvg, x0 + fh, fy + fh)
        nvgMoveTo(nvg, x0 + fh, fy); nvgLineTo(nvg, x0, fy + fh)
    end
    nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, 9)); nvgStrokeWidth(nvg, 1); nvgStroke(nvg)
    Art.Clover(nvg, VW / 2, VH / 2 - 8, min(fw, fh) * 0.22, false, 0.9)
    nvgBeginPath(nvg); nvgRoundedRect(nvg, fx, fy, fw, fh, 6)
    nvgFillPaint(nvg, nvgBoxGradient(nvg, fx + 2, fy + 3, fw - 4, fh - 4, 8, 14, nvgRGBA(0, 0, 0, 0), nvgRGBA(0, 0, 0, 110)))
    nvgFill(nvg)
    nvgBeginPath(nvg); nvgRoundedRect(nvg, fx - 1, fy - 1, fw + 2, fh + 2, 7)
    nvgStrokeColor(nvg, col(PAL.brass, 0.9)); nvgStrokeWidth(nvg, 1.6); nvgStroke(nvg)
    for _, c in ipairs(TableArt.CORNERS) do
        local px, py = c[1] * VW + c[3] * R * 0.5, c[2] * VH + c[4] * R * 0.5
        nvgBeginPath(nvg); nvgCircle(nvg, px, py, R * 0.36); nvgFillColor(nvg, col(PAL.brassDark)); nvgFill(nvg)
        nvgBeginPath(nvg); nvgCircle(nvg, px - 0.6, py - 0.6, R * 0.24); nvgFillColor(nvg, col(PAL.brass)); nvgFill(nvg)
    end
end
TableArt.CORNERS = { { 0, 0, 1, 1 }, { 1, 0, -1, 1 }, { 0, 1, 1, -1 }, { 1, 1, -1, -1 } }

---------------------------------------------------------------------------
-- 落影与飞行拖尾
---------------------------------------------------------------------------
local function shadow(nvg, o, size)
    local gx, gy = P(o.x, o.y, 0)
    local lift = max(0, o.z - size * 0.5)
    local k = 1 / (1 + lift / 55)
    local rx = size * (1.05 + lift / 90)
    gx = gx + lift * 0.35
    gy = gy + lift * 0.35
    nvgBeginPath(nvg)
    nvgEllipse(nvg, gx, gy, rx * 1.25, rx * 1.15)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, gx, gy, rx * 0.3, rx * 1.25, nvgRGBA(0, 0, 0, floor(150 * k * (o.alpha or 1))), nvgRGBA(0, 0, 0, 0)))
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
-- 骰子（真 3D：每面贴图 + 侧面法线明暗）
---------------------------------------------------------------------------
local function rowOf(o, i)
    if i == 1 then return o.r11, o.r21, o.r31 elseif i == 2 then return o.r12, o.r22, o.r32 end
    return o.r13, o.r23, o.r33
end

function TableArt.DrawDie(nvg, o, t)
    local h = Tray.DIE_H
    local dType = o.src and o.src.type or "normal"
    local def = Config.DICE_TYPES[dType]
    local base = (def and def.tint) or PAL.ivory
    local glowCol = (def and def.curse) and PAL.doom or o.glow

    if glowCol then
        local gx, gy, f = P(o.x, o.y, 0)
        local p = 0.65 + 0.35 * sin((o.glowT or t) * 7)
        nvgBeginPath(nvg); nvgCircle(nvg, gx, gy, h * 2.0 * f)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, gx, gy, h * 0.9 * f, h * 2.0 * f, col(glowCol, 0.45 * p), col(glowCol, 0)))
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
            local v = o.vals[k]
            local texKey = (dType == "doom") and "die_doom" or ("die_" .. tostring(v))

            nvgSave(nvg)
            affine(nvg, cx, cy, (axp - cx) / h, (ayp - cy) / h, (bxp - cx) / h, (byp - cy) / h)

            if Assets.Draw(nvg, texKey, -h, -h, h * 2, h * 2, 1, h * 0.28) then
                if dType == "lead" then
                    nvgBeginPath(nvg); nvgRoundedRect(nvg, -h, -h, h * 2, h * 2, h * 0.30)
                    nvgFillColor(nvg, nvgRGBA(105, 115, 138, 70)); nvgFill(nvg)
                elseif dType == "gold" then
                    nvgBeginPath(nvg); nvgRoundedRect(nvg, -h, -h, h * 2, h * 2, h * 0.30)
                    nvgFillColor(nvg, nvgRGBA(255, 198, 50, 75)); nvgFill(nvg)
                end
                local shadeA = floor(clamp01(1 - light) * 160)
                if shadeA > 4 then
                    nvgBeginPath(nvg); nvgRoundedRect(nvg, -h, -h, h * 2, h * 2, h * 0.30)
                    nvgFillColor(nvg, nvgRGBA(0, 0, 0, shadeA)); nvgFill(nvg)
                end
            else
                nvgBeginPath(nvg); nvgRoundedRect(nvg, -h, -h, h * 2, h * 2, h * 0.32)
                nvgFillColor(nvg, col(base, 1, light)); nvgFill(nvg)
                nvgStrokeColor(nvg, col(base, 1, light * 0.62)); nvgStrokeWidth(nvg, 1.1); nvgStroke(nvg)
                nvgBeginPath(nvg); nvgRoundedRect(nvg, -h * 0.82, -h * 0.82, h * 1.64, h * 1.64, h * 0.26)
                nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, floor(60 * light))); nvgStrokeWidth(nvg, 1); nvgStroke(nvg)
                local pip = PIPS[v]
                local red = (v == 1 or v == 4) and dType ~= "doom"
                local pr = (v == 1) and h * 0.3 or h * 0.17
                for j = 1, #pip, 2 do
                    nvgBeginPath(nvg); nvgCircle(nvg, pip[j] * h * 1.05, pip[j + 1] * h * 1.05, pr)
                    if dType == "doom" then
                        nvgFillColor(nvg, nvgRGBA(210, 120, 255, 255))
                    elseif red then
                        nvgFillColor(nvg, nvgRGBA(floor(200 * light), 30, 40, 255))
                    else
                        nvgFillColor(nvg, nvgRGBA(floor(40 * light), floor(30 * light), floor(30 * light), 255))
                    end
                    nvgFill(nvg)
                end
            end
            nvgRestore(nvg)
        end
    end
end

---------------------------------------------------------------------------
-- 牌（正面 / 背面贴图 + 角标点数与花色）
---------------------------------------------------------------------------
local RANK_TEXT = {
    J = "J", Q = "Q", K = "K", A = "A", S = "S", G = "G", N = "N", P = "P", B = "B",
    TF = "冰", TW = "焰", TS = "刺", TT = "弩", W = "王", X = "☠",
}

local function drawCornerSuit(nvg, suit, x, y, r)
    if not Assets.Draw(nvg, "suit_" .. suit, x - r, y - r, r * 2, r * 2, 1) then
        Art.Suit(nvg, suit, x, y, r, 1)
    end
end

local function drawCardFront(nvg, o, a, b, light)
    local src = o.src
    local rank = src.rank or "J"
    local suit = src.suit or "S"
    local red = Config.SUITS[suit] and Config.SUITS[suit].red
    local rk = Config.RANKS[rank]
    local texKey = Assets.Path("card_" .. rank) and ("card_" .. rank) or nil

    if texKey and Assets.Draw(nvg, texKey, -a, -b, a * 2, b * 2, 1, a * 0.22) then
        if rank ~= "X" then
            nvgFontFace(nvg, Art.FONT_BOLD)
            nvgFontSize(nvg, a * 0.72)
            nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
            nvgFillColor(nvg, red and col(PAL.suitRed) or col(PAL.suitBlack))
            nvgText(nvg, -a * 0.62, -b * 0.68, RANK_TEXT[rank] or "?")
            drawCornerSuit(nvg, suit, -a * 0.62, -b * 0.36, a * 0.22)
            nvgSave(nvg)
            nvgRotate(nvg, pi)
            nvgText(nvg, -a * 0.62, -b * 0.68, RANK_TEXT[rank] or "?")
            drawCornerSuit(nvg, suit, -a * 0.62, -b * 0.36, a * 0.22)
            nvgRestore(nvg)
        end
        local shadeA = floor(clamp01(1 - light) * 110)
        if shadeA > 4 then
            nvgBeginPath(nvg); nvgRoundedRect(nvg, -a, -b, a * 2, b * 2, a * 0.22)
            nvgFillColor(nvg, nvgRGBA(0, 0, 0, shadeA)); nvgFill(nvg)
        end
        return
    end

    -- 扩展兵种与地形/机关牌桌面卡面（以及无贴图时程序化兜底）
    local fieldId = rk and rk.field
    local bg = (rank == "X") and PAL.doomDark or (fieldId and { 42, 34, 54, 255 } or PAL.ivory)
    local fc = (fieldId and Config.FACES[fieldId] and Config.FACES[fieldId].color) or (rk and rk.unit and Config.FACES[rk.unit] and Config.FACES[rk.unit].color)
    nvgBeginPath(nvg); nvgRoundedRect(nvg, -a, -b, a * 2, b * 2, a * 0.22)
    nvgFillColor(nvg, col(bg, 1, light)); nvgFill(nvg)
    nvgStrokeColor(nvg, rank == "X" and col(PAL.doom) or (fieldId and col(fc) or nvgRGBA(186, 146, 84, 255)))
    nvgStrokeWidth(nvg, fieldId and 1.4 or 1.2); nvgStroke(nvg)
    nvgBeginPath(nvg); nvgRoundedRect(nvg, -a * 0.84, -b * 0.86, a * 1.68, b * 1.72, a * 0.14)
    nvgStrokeColor(nvg, col(rank == "X" and PAL.doom or (fieldId and fc or PAL.brass), 0.85)); nvgStrokeWidth(nvg, 0.9); nvgStroke(nvg)
    local iconKind = (rk and (rk.unit or rk.field))
    if rk and rk.unit then
        if fc then
            nvgBeginPath(nvg); nvgRoundedRect(nvg, -a * 0.84, -b * 0.86, a * 1.68, b * 1.72, a * 0.14)
            nvgFillPaint(nvg, nvgRadialGradient(nvg, 0, b * 0.04, a * 0.12, b * 0.9, col(fc, 0.34), col(fc, 0.04)))
            nvgFill(nvg)
        end
        local bw = a * 1.68
        if not Assets.Draw(nvg, "unit_" .. rk.unit, -bw / 2 + a * 0.05, b * 0.92 - bw, bw, bw, 1) then
            Art.DrawIcon(nvg, rk.unit, 0, b * 0.08, a * 0.54, 1)
        end
    elseif iconKind then
        nvgBeginPath(nvg); nvgCircle(nvg, 0, b * 0.08, a * 0.64)
        nvgFillColor(nvg, col(fc or PAL.brass, 0.18)); nvgFill(nvg)
        Art.DrawIcon(nvg, iconKind, 0, b * 0.08, a * 0.54, 1)
    elseif rank == "X" then
        nvgBeginPath(nvg); nvgCircle(nvg, 0, 0, a * 0.52)
        nvgFillColor(nvg, col(PAL.doom, 0.8)); nvgFill(nvg)
        Art.Text(nvg, 0, 2, "☠", a * 0.9, PAL.text, 1)
    else
        Art.DrawFace(nvg, "star", 0, b * 0.08, a * 0.55, 1)
    end
    if rank ~= "X" then
        nvgFontFace(nvg, Art.FONT_BOLD)
        nvgFontSize(nvg, a * (fieldId and 0.62 or 0.72))
        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(nvg, fieldId and col(fc or PAL.luck) or (red and col(PAL.suitRed) or col(PAL.suitBlack)))
        nvgText(nvg, -a * 0.62, -b * 0.68, RANK_TEXT[rank] or "?")
        drawCornerSuit(nvg, suit, -a * 0.62, -b * 0.36, a * 0.22)
        nvgSave(nvg); nvgRotate(nvg, pi)
        nvgText(nvg, -a * 0.62, -b * 0.68, RANK_TEXT[rank] or "?")
        drawCornerSuit(nvg, suit, -a * 0.62, -b * 0.36, a * 0.22)
        nvgRestore(nvg)
    end
end

local function drawCardBack(nvg, a, b, light)
    if Assets.Draw(nvg, "card_back", -a, -b, a * 2, b * 2, 1, a * 0.22) then
        local shadeA = floor(clamp01(1 - light) * 110)
        if shadeA > 4 then
            nvgBeginPath(nvg); nvgRoundedRect(nvg, -a, -b, a * 2, b * 2, a * 0.22)
            nvgFillColor(nvg, nvgRGBA(0, 0, 0, shadeA)); nvgFill(nvg)
        end
        return
    end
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
    local glowCol = (o.src and o.src.rank == "X") and PAL.doom or o.glow
    if glowCol then
        local p = 0.6 + 0.4 * sin((o.glowT or t) * 7)
        nvgBeginPath(nvg); nvgRect(nvg, -a * 1.5, -b * 1.4, a * 3.0, b * 2.8)
        nvgFillPaint(nvg, nvgBoxGradient(nvg, -a, -b, a * 2, b * 2, a * 0.3, a * 0.45, col(glowCol, 0.6 * p), col(glowCol, 0)))
        nvgFill(nvg)
    end
    nvgBeginPath(nvg); nvgRoundedRect(nvg, -a, -b + 1.2, a * 2, b * 2, a * 0.22)
    nvgFillColor(nvg, nvgRGBA(90, 70, 50, 255)); nvgFill(nvg)
    if vis >= 0 then drawCardFront(nvg, o, a, b, light) else drawCardBack(nvg, a, b, light) end
    nvgRestore(nvg)
end

---------------------------------------------------------------------------
-- 硬币（正反贴图 + 币边厚度）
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
    elseif type == "eagle" or type == "crown" then
        Art.DrawIcon(nvg, "crown", 0, 0, r * 0.5)
    elseif type == "berserk" or type == "thunder" then
        Art.DrawIcon(nvg, "bolt", 0, 0, r * 0.55)
    elseif type == "holy" then
        Art.DrawFace(nvg, "shield", 0, 0, r * 0.5, 1)
    end
end

function TableArt.DrawCoin(nvg, o, t)
    local r = Tray.COIN_R
    local cType = o.src and o.src.type or "copper"
    local def = Config.COINS[cType] or Config.COINS.copper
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
    local th = 1.6
    for pass = 1, 2 do
        local sgn = (vis >= 0) and 1 or -1
        local off = (pass == 1) and -th * sgn or th * sgn
        local px, py, pz = o.x + nx * off, o.y + ny * off, o.z + nz * off
        local cx, cy = P(px, py, pz)
        local axp, ayp = P(px + exx * r, py + exy * r, pz + exz * r)
        local bxp, byp = P(px + eyx * r, py + eyy * r, pz + eyz * r)
        nvgSave(nvg)
        affine(nvg, cx, cy, (axp - cx) / r, (ayp - cy) / r, (bxp - cx) / r, (byp - cy) / r)
        if pass == 1 then
            nvgBeginPath(nvg); nvgCircle(nvg, 0, 0, r)
            nvgFillColor(nvg, col(c, 1, 0.45)); nvgFill(nvg)
        else
            local heads = vis >= 0
            local texKey = "coin_" .. cType .. (heads and "_h" or "_t")
            if Assets.Draw(nvg, texKey, -r, -r, r * 2, r * 2, 1, r) then
                local shadeA = floor(clamp01(1 - light) * 120)
                if shadeA > 4 then
                    nvgBeginPath(nvg); nvgCircle(nvg, 0, 0, r)
                    nvgFillColor(nvg, nvgRGBA(0, 0, 0, shadeA)); nvgFill(nvg)
                end
            else
                nvgBeginPath(nvg); nvgCircle(nvg, 0, 0, r)
                if heads then
                    nvgFillPaint(nvg, nvgLinearGradient(nvg, -r, -r, r, r, mixWhite(c, 0.35), col(c, 1, 0.8 * light)))
                else
                    nvgFillPaint(nvg, nvgLinearGradient(nvg, -r, -r, r, r, col(c, 1, 0.9 * light), col(c, 1, 0.55 * light)))
                end
                nvgFill(nvg)
                nvgBeginPath(nvg); nvgCircle(nvg, 0, 0, r * 0.8)
                nvgStrokeColor(nvg, col(c, 1, 0.5)); nvgStrokeWidth(nvg, 1); nvgStroke(nvg)
                if heads then
                    coinEmblem(nvg, cType, r, c)
                else
                    nvgBeginPath(nvg); nvgCircle(nvg, 0, 0, r * 0.45)
                    nvgStrokeColor(nvg, col(c, 1, 0.45)); nvgStrokeWidth(nvg, 1.4); nvgStroke(nvg)
                end
                nvgBeginPath(nvg); nvgArc(nvg, 0, 0, r * 0.88, pi * 1.1, pi * 1.5, NVG_CW)
                nvgStrokeColor(nvg, nvgRGBA(255, 255, 240, floor(150 * light))); nvgStrokeWidth(nvg, 1.2); nvgStroke(nvg)
            end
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
    local w = size * min(3.6, 1.0 + 0.32 * #text)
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

function TableArt.Draw(nvg, tray, t, resolveAt)
    TableArt.DrawTable(nvg, t)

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
    for i = 1, tray.count do
        local o = tray.items[order[i]]
        if o.active and o.delay <= 0 then
            local size = o.kind == "die" and Tray.DIE_H or (o.kind == "card" and Tray.CARD_A * 1.15 or Tray.COIN_R)
            if not (o.lift and o.lift > 0) then shadow(nvg, o, size) end
        end
    end

    if tray.swoosh > 0 then
        local k = tray.swoosh / 0.35
        local cx, cy = Tray.VIEW_W / 2, Tray.VIEW_H
        nvgBeginPath(nvg)
        nvgArc(nvg, cx, cy + 50, 110, pi * (1.2 + (1 - k) * 0.2), pi * (1.65 + (1 - k) * 0.2), NVG_CW)
        nvgStrokeColor(nvg, nvgRGBA(255, 250, 230, floor(120 * k))); nvgStrokeWidth(nvg, 10 * k + 1); nvgStroke(nvg)
    end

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
                local bc = (o.src and o.src.rank == "X") and PAL.bad or PAL.luck
                bubble(nvg, x, y, o.badge, 14, bc, popScale(st - resolveAt.pair - 0.25))
            end
            if o.kind == "die" and o.badge then
                local x, y = P(o.x, o.y, 28)
                bubble(nvg, x, y, o.badge, 11, PAL.doom, popScale(st - resolveAt.coins))
            end
        end
    end
end

TableArt.PopScale = popScale

function TableArt.DrawBanner(nvg, tray, cx, cy, s)
    local st = tray.showT
    if st < 0 then return end
    local cur
    for _, bn in ipairs(tray.banners) do
        if st >= bn.at and (not cur or bn.at >= cur.at) then cur = bn end
    end
    if not cur then return end
    local bt = st - cur.at
    if bt >= 1.8 then return end
    local sc = popScale(bt) * (cur.big and 1.15 or 1.0) * s
    local a = bt > 1.45 and (1.8 - bt) / 0.35 or 1
    Art.Banner(nvg, cx, cy, cur.big and 204 or 174, 40, cur.text, cur.color, sc, a)
end

return TableArt
