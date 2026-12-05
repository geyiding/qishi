-- Tray.lua
-- 「牌桌」伪 3D 物理：抓一把（牌 / 骰子 / 硬币）往前丢 → 空中翻转 → 落桌弹跳 → 惯性滚动 → 摩擦停下。
-- 纯逻辑，不依赖引擎；渲染见 TableArt.lua。
--
-- 世界坐标（单位：逻辑像素）：
--   x ∈ [0, W] 左→右；y ∈ [0, D] 近→远（玩家在 y<0 一侧往前扔）；z ≥ 0 离桌面高度
--   纯俯视：桌面铺满整个投掷区，相机在正上方
--   ┌──────────── 上边（y=D）────────────┐
--   │  ▲ 扔出方向                        │   高度感：离桌越高 → 越大、落影越远越淡
--   │                                    │
--   └──────────── 下边（y=0）────────────┘
--                 ✋ 出手点（屏幕下方外侧，y≈-30, z≈60）
--
-- 结果：骰子点数 = 物理停下后朝上的面（真实物理结果）；硬币正反在出手时决定、落地收敛到该面；
--       牌永远正面朝上（避免挫败感）。转运保底通过「落定前重新标注骰面」实现。

local Config = require("game/Config")

local Tray = {}
Tray.__index = Tray

Tray.RIM = 10             -- 木框厚度（控件逻辑像素）
Tray.VIEW_W = 360         -- 控件逻辑宽（投影空间）
Tray.VIEW_H = 144         -- 控件逻辑高（匹配竖屏 196px 牌桌默认宽高比，并随 SetAspect 自适应）
Tray.W = Tray.VIEW_W - Tray.RIM * 2   -- 桌面宽（填满控件）
Tray.D = Tray.VIEW_H - Tray.RIM * 2   -- 桌面纵深
Tray.WALL = 10            -- 碰撞边界内缩
Tray.CAM = 520            -- 纯俯视相机高度：物体离桌面 z 越高，画面上越大（f = CAM/(CAM-z)）

Tray.DIE_H = 16           -- 骰子半边长
Tray.CARD_A = 19          -- 牌半宽
Tray.CARD_B = 27          -- 牌半长
Tray.COIN_R = 14          -- 硬币半径
Tray.THROW_VY = { 120, 120 }   -- 往前扔的速度（最小值, 随机幅度）
Tray.THROW_VZ = { 130, 90 }    -- 向上抛的速度

local G = 980             -- 重力
local MAX_ITEMS = 8
local abs, sqrt, sin, cos, min, max, floor, pi = math.abs, math.sqrt, math.sin, math.cos, math.min, math.max, math.floor, math.pi

-- 标准骰：局部 6 个面的法线顺序 +X -X +Y -Y +Z -Z，对面点数之和为 7
local FACE_AXIS = { { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } }
Tray.FACE_AXIS = FACE_AXIS
local STD_VALUES = { 3, 4, 2, 5, 1, 6 }

---------------------------------------------------------------------------
-- 投影（纯俯视）：世界 (x,y,z) → 控件逻辑坐标 (sx, sy) + 缩放 f
-- 相机在桌面正上方，y 轴朝屏幕上方（往前扔 = 往屏幕上方飞）；离桌面越高越大，越靠近相机。
---------------------------------------------------------------------------
function Tray.Project(x, y, z)
    local f = Tray.CAM / (Tray.CAM - math.min(z, Tray.CAM * 0.6))
    local sx = Tray.VIEW_W * 0.5 + (x - Tray.W * 0.5) * f
    local sy = Tray.VIEW_H * 0.5 - (y - Tray.D * 0.5) * f
    return sx, sy, f
end

--- 让桌面铺满控件：按控件宽高比重设逻辑高度与桌面纵深（宽固定 360）
function Tray.SetAspect(aspect)
    local vh = math.floor(Tray.VIEW_W * aspect + 0.5)
    if vh == Tray.VIEW_H or vh < 120 then return false end
    Tray.VIEW_H = vh
    Tray.D = vh - Tray.RIM * 2
    return true
end

---------------------------------------------------------------------------
-- 旋转矩阵工具（字段 r11..r33 存在 item 上，避免分配）
---------------------------------------------------------------------------
local function setIdentity(o)
    o.r11, o.r12, o.r13 = 1, 0, 0
    o.r21, o.r22, o.r23 = 0, 1, 0
    o.r31, o.r32, o.r33 = 0, 0, 1
end

-- 左乘绕世界轴 (ax,ay,az)（单位向量）旋转 ang 弧度
local function rotateWorld(o, ax, ay, az, ang)
    local c, s = cos(ang), sin(ang)
    local t = 1 - c
    local m11, m12, m13 = t * ax * ax + c, t * ax * ay - s * az, t * ax * az + s * ay
    local m21, m22, m23 = t * ax * ay + s * az, t * ay * ay + c, t * ay * az - s * ax
    local m31, m32, m33 = t * ax * az - s * ay, t * ay * az + s * ax, t * az * az + c
    local a11, a12, a13 = o.r11, o.r12, o.r13
    local a21, a22, a23 = o.r21, o.r22, o.r23
    local a31, a32, a33 = o.r31, o.r32, o.r33
    o.r11, o.r12, o.r13 = m11 * a11 + m12 * a21 + m13 * a31, m11 * a12 + m12 * a22 + m13 * a32, m11 * a13 + m12 * a23 + m13 * a33
    o.r21, o.r22, o.r23 = m21 * a11 + m22 * a21 + m23 * a31, m21 * a12 + m22 * a22 + m23 * a32, m21 * a13 + m22 * a23 + m23 * a33
    o.r31, o.r32, o.r33 = m31 * a11 + m32 * a21 + m33 * a31, m31 * a12 + m32 * a22 + m33 * a32, m31 * a13 + m32 * a23 + m33 * a33
end

-- Gram-Schmidt 重新正交化（列向量）
local function orthonormalize(o)
    local x1, x2, x3 = o.r11, o.r21, o.r31
    local l = sqrt(x1 * x1 + x2 * x2 + x3 * x3)
    x1, x2, x3 = x1 / l, x2 / l, x3 / l
    local y1, y2, y3 = o.r12, o.r22, o.r32
    local d = x1 * y1 + x2 * y2 + x3 * y3
    y1, y2, y3 = y1 - d * x1, y2 - d * x2, y3 - d * x3
    l = sqrt(y1 * y1 + y2 * y2 + y3 * y3)
    y1, y2, y3 = y1 / l, y2 / l, y3 / l
    o.r11, o.r21, o.r31 = x1, x2, x3
    o.r12, o.r22, o.r32 = y1, y2, y3
    o.r13, o.r23, o.r33 = x2 * y3 - x3 * y2, x3 * y1 - x1 * y3, x1 * y2 - x2 * y1
end

--- 第 k 个面的法线（世界）
function Tray.FaceNormal(o, k)
    local a = FACE_AXIS[k]
    return o.r11 * a[1] + o.r12 * a[2] + o.r13 * a[3],
           o.r21 * a[1] + o.r22 * a[2] + o.r23 * a[3],
           o.r31 * a[1] + o.r32 * a[2] + o.r33 * a[3]
end

--- 当前朝上的面下标
local function topFace(o)
    local best, bestZ = 1, -2
    for k = 1, 6 do
        local _, _, nz = Tray.FaceNormal(o, k)
        if nz > bestZ then best, bestZ = k, nz end
    end
    return best, bestZ
end
Tray.TopFace = topFace

---------------------------------------------------------------------------
-- 构造
---------------------------------------------------------------------------
function Tray.New()
    local self = setmetatable({}, Tray)
    self.items = {}
    self.order = {}
    for i = 1, MAX_ITEMS do
        local o = { active = false, kind = "die", vals = { 1, 2, 3, 4, 5, 6 } }
        setIdentity(o)
        self.items[i] = o
        self.order[i] = i
    end
    self.puffs = {}
    for i = 1, 24 do self.puffs[i] = { life = 0, x = 0, y = 0, max = 1, size = 1 } end
    self.count = 0
    self.rolling = false
    self.justSettled = false
    self.t = 0
    self.swoosh = 0
    self.banners = {}       -- 结算演出队列（Game 填）
    self.showT = 0          -- 结算演出时钟
    return self
end

local function puff(self, x, y, size)
    for _, p in ipairs(self.puffs) do
        if p.life <= 0 then
            p.x, p.y, p.size, p.life, p.max = x, y, size, 0.35, 0.35
            return
        end
    end
end

---------------------------------------------------------------------------
-- 抛掷
-- @param hand table[]  卡组里抓出的物品 { kind, rank/suit | type }
-- @param coinHeads table  每件硬币的正反结果（下标对齐 hand）
---------------------------------------------------------------------------
function Tray:Throw(hand, coinHeads)
    local n = min(#hand, MAX_ITEMS)
    self.count = n
    self.rolling = true
    self.justSettled = false
    self.t = 0
    self.swoosh = 0.35
    self.showT = -1
    for i = #self.banners, 1, -1 do self.banners[i] = nil end
    local W = Tray.W
    for i = 1, MAX_ITEMS do
        local o = self.items[i]
        o.active = i <= n
        if o.active then
            local it = hand[i]
            o.src = it
            o.kind = it.kind
            o.delay = (i - 1) * 0.035                       -- 一把撒出，轻微先后
            -- 出手点：近边下方中间，像从手里撒出去
            o.x = W * 0.5 + (math.random() - 0.5) * 50
            o.y = -12 - math.random() * 8
            o.z = 55 + math.random() * 15
            local tx = 40 + math.random() * (W - 80)         -- 想落的横向位置
            o.vx = (tx - o.x) * (0.9 + math.random() * 0.4)
            o.vy = (Tray.THROW_VY[1] + math.random() * Tray.THROW_VY[2]) * (Tray.D / 230)   -- 按桌面纵深缩放
            o.vz = Tray.THROW_VZ[1] + math.random() * Tray.THROW_VZ[2]
            o.settled, o.settleT, o.snapping, o.landed = false, 0, false, false
            o.glow, o.glowT, o.lift, o.alpha = nil, 0, 0, 1
            o.pair, o.badge, o.badgeT = nil, nil, 0
            o.bounces = 0
            o.inside, o.flipTarget, o.rigTo = false, nil, nil
            if o.kind == "die" then
                setIdentity(o)
                rotateWorld(o, 1, 0, 0, math.random() * pi * 2)
                rotateWorld(o, 0, 0, 1, math.random() * pi * 2)
                local ax, ay = math.random() - 0.5, math.random() - 0.5
                local l = sqrt(ax * ax + ay * ay) + 0.001
                local sp = 16 + math.random() * 10
                o.wx, o.wy, o.wz = ax / l * sp, ay / l * sp, (math.random() - 0.5) * 8
                local def = Config.DICE_TYPES[it.type]
                for k = 1, 6 do
                    -- 普通骰用标准排布（对面和为 7）；特殊骰按面表填
                    o.vals[k] = (def and it.type ~= "normal") and def.faces[k] or STD_VALUES[k]
                end
                o.radius = Tray.DIE_H * 1.25
                o.rest, o.mu = 0.42, 5.0
                o.value = nil
            elseif o.kind == "card" then
                o.yaw = math.random() * pi * 2
                o.yawV = (math.random() - 0.5) * 10
                o.flip = 0
                o.flipV = (math.random() < 0.5 and -1 or 1) * (9 + math.random() * 7)
                o.radius = Tray.CARD_A * 1.15
                o.rest, o.mu = 0.12, 8.0
            else -- coin
                o.yaw = math.random() * pi * 2
                o.yawV = (math.random() - 0.5) * 6
                o.flip = 0
                o.flipV = 26 + math.random() * 12
                o.heads = coinHeads[i]
                o.radius = Tray.COIN_R
                o.rest, o.mu = 0.3, 6.0
                o.wob, o.wobPhase = 0, 0
            end
        end
    end
    print(string.format("[Tray] Throw %d items", n))
end

--- 物体的最低点到中心的高度（决定何时触桌）
local function groundOffset(o)
    if o.kind == "die" then
        local h = Tray.DIE_H
        return h * (abs(o.r31) + abs(o.r32) + abs(o.r33))
    elseif o.kind == "card" then
        return 1 + Tray.CARD_B * abs(sin(o.flip))
    else
        return 1.5 + Tray.COIN_R * abs(sin(o.flip))
    end
end

-- 让角度收敛到「最近的 period*k + offset」
local function settleAngle(a, period, offset)
    local k = floor((a - offset) / period + 0.5)
    return k * period + offset
end

local function stepItem(self, o, dt)
    if o.delay > 0 then o.delay = o.delay - dt; return false end
    if o.settled then return true end
    local W, D, M = Tray.W, Tray.D, Tray.WALL

    -- 飞行
    o.vz = o.vz - G * dt
    o.x, o.y, o.z = o.x + o.vx * dt, o.y + o.vy * dt, o.z + o.vz * dt

    -- 桌边（三面围挡；近边只在物体已进入桌面后生效）
    local r = o.radius
    if o.x < M + r then o.x = M + r; o.vx = abs(o.vx) * 0.5 end
    if o.x > W - M - r then o.x = W - M - r; o.vx = -abs(o.vx) * 0.5 end
    if o.y > D - M - r then o.y = D - M - r; o.vy = -abs(o.vy) * 0.45; if o.kind == "die" then o.wx = o.wx + 6 end end
    if o.y >= r + 4 then o.inside = true end
    if o.inside and o.y < r then o.y = r; o.vy = abs(o.vy) * 0.4 end

    -- 落桌 / 弹跳
    local zmin = groundOffset(o)
    local onGround = false
    if o.z <= zmin and o.y > -4 then
        o.z = zmin
        if o.vz < -70 then
            local impact = -o.vz
            o.vz = impact * o.rest
            o.vx, o.vy = o.vx * 0.74, o.vy * 0.74
            o.bounces = o.bounces + 1
            if impact > 160 then puff(self, o.x, o.y, min(1.6, impact / 300)) end
            if o.kind == "die" then
                -- 磕到桌面：随机加一点翻滚
                o.wx = o.wx + (math.random() - 0.5) * impact * 0.04
                o.wy = o.wy + (math.random() - 0.5) * impact * 0.04
            end
            if not o.landed then
                o.landed = true
                if o.kind == "card" then o.flipTarget = settleAngle(o.flip, 2 * pi, 0) end
                if o.kind == "coin" then
                    o.flipTarget = settleAngle(o.flip, 2 * pi, o.heads and 0 or pi)
                    o.wob = 0.45
                end
            end
        else
            o.vz = 0
            onGround = true
        end
    end

    -- 地面摩擦（滑动/滚动）
    if onGround then
        local k = max(0, 1 - o.mu * dt)
        o.vx, o.vy = o.vx * k, o.vy * k
    end

    local speed = abs(o.vx) + abs(o.vy)
    if o.kind == "die" then
        if onGround and not o.snapping then
            -- 滚动不打滑：ω → (ẑ × v) / h
            local h = Tray.DIE_H
            local tx, ty = -o.vy / h, o.vx / h
            local blend = min(1, dt * 10)
            o.wx = o.wx + (tx - o.wx) * blend
            o.wy = o.wy + (ty - o.wy) * blend
            o.wz = o.wz * max(0, 1 - 3 * dt)
        else
            o.wx, o.wy, o.wz = o.wx * (1 - 0.3 * dt), o.wy * (1 - 0.3 * dt), o.wz * (1 - 0.3 * dt)
        end
        local w = sqrt(o.wx * o.wx + o.wy * o.wy + o.wz * o.wz)
        if w > 0.0001 then rotateWorld(o, o.wx / w, o.wy / w, o.wz / w, w * dt) end
        orthonormalize(o)

        -- 慢下来后「躺平」：把最接近朝上的面转到正上方
        if onGround and (speed < 50 or self.t > 2.6) then
            o.snapping = true
            o.wx, o.wy, o.wz = 0, 0, 0
            local k = topFace(o)
            if not o.value then
                if o.rigTo then
                    -- 转运保底：把朝上的面标成目标点数（与原本是该点数的面互换）
                    for j = 1, 6 do
                        if o.vals[j] == o.rigTo and j ~= k then o.vals[j], o.vals[k] = o.vals[k], o.vals[j] break end
                    end
                    o.vals[k] = o.rigTo
                end
                o.value = o.vals[k]
            end
            local nx, ny, nz = Tray.FaceNormal(o, k)
            -- 旋转轴 = n × up
            local ax, ay = ny, -nx
            local s = sqrt(ax * ax + ay * ay)
            if s > 0.002 then
                local ang = math.atan(s, nz)
                rotateWorld(o, ax / s, ay / s, 0, ang * min(1, dt * 14))
            end
            if s < 0.012 and speed < 14 then
                o.settled = true
                o.vx, o.vy, o.vz = 0, 0, 0
            end
        end
    else
        o.yaw = o.yaw + o.yawV * dt
        if onGround then o.yawV = o.yawV * max(0, 1 - 4 * dt) end
        if o.flipTarget then
            o.flip = o.flip + (o.flipTarget - o.flip) * min(1, dt * 16)
        else
            o.flip = o.flip + o.flipV * dt
        end
        if o.kind == "coin" and o.wob > 0 then
            o.wob = o.wob * max(0, 1 - 3.6 * dt)
            o.wobPhase = o.wobPhase + (10 + 60 * (0.45 - o.wob)) * dt
            if o.wob < 0.015 then o.wob = 0 end
        end
        if onGround and speed < 6 and o.flipTarget and abs(o.flip - o.flipTarget) < 0.02 and (o.kind ~= "coin" or o.wob == 0) then
            o.settled = true
            o.flip = o.flipTarget
            o.vx, o.vy, o.vz = 0, 0, 0
        end
    end
    -- 兜底：最长 4 秒强制落定
    if self.t > 4.0 and not o.settled then
        o.settled = true
        o.z = groundOffset(o)
        if o.kind == "die" then
            if not o.value then
                local k = topFace(o)
                if o.rigTo then
                    for j = 1, 6 do
                        if o.vals[j] == o.rigTo and j ~= k then o.vals[j], o.vals[k] = o.vals[k], o.vals[j] break end
                    end
                    o.vals[k] = o.rigTo
                end
                o.value = o.vals[k]
            end
        end
        if o.flipTarget then o.flip = o.flipTarget end
    end
    return o.settled
end

function Tray:Update(dt)
    self.justSettled = false
    if self.swoosh > 0 then self.swoosh = self.swoosh - dt end
    for _, p in ipairs(self.puffs) do if p.life > 0 then p.life = p.life - dt end end
    for i = 1, self.count do
        local o = self.items[i]
        if o.glow then o.glowT = o.glowT + dt end
        if o.badge then o.badgeT = o.badgeT + dt end
    end
    if self.showT >= 0 then self.showT = self.showT + dt end

    if not self.rolling then return end
    self.t = self.t + dt
    -- 子步进，保证高速弹跳稳定
    local steps = dt > 1 / 90 and 2 or 1
    local h = dt / steps
    local all = true
    for _ = 1, steps do
        all = true
        for i = 1, self.count do
            if not stepItem(self, self.items[i], h) then all = false end
        end
        -- 物体互相推开（只在贴近桌面时，n ≤ 8）
        for i = 1, self.count do
            local a = self.items[i]
            if a.delay <= 0 and a.z < 30 then
                for j = i + 1, self.count do
                    local b = self.items[j]
                    if b.delay <= 0 and b.z < 30 then
                        local dx, dy = b.x - a.x, b.y - a.y
                        local rr = a.radius + b.radius
                        local d2 = dx * dx + dy * dy
                        if d2 < rr * rr then
                            local d = sqrt(d2)
                            if d < 0.001 then dx, dy, d = 1, 0, 1 end
                            local nx, ny = dx / d, dy / d
                            local push = (rr - d) * 0.5
                            a.x, a.y = a.x - nx * push, a.y - ny * push
                            b.x, b.y = b.x + nx * push, b.y + ny * push
                            -- 速度交换（弹性 0.5）
                            local rel = (b.vx - a.vx) * nx + (b.vy - a.vy) * ny
                            if rel < 0 then
                                local imp = -rel * 0.75
                                a.vx, a.vy = a.vx - nx * imp, a.vy - ny * imp
                                b.vx, b.vy = b.vx + nx * imp, b.vy + ny * imp
                                if a.settled and imp > 20 then a.settled = false; a.snapping = false; a.value = nil end
                                if b.settled and imp > 20 then b.settled = false; b.snapping = false; b.value = nil end
                            end
                        end
                    end
                end
            end
        end
    end
    if all then
        self.rolling = false
        self.justSettled = true
        self.showT = 0
        print(string.format("[Tray] Settled after %.2fs", self.t))
    end
end

--- 绘制顺序：远的先画（y 大），同 y 低的先画；插入排序，不分配
function Tray:SortedOrder()
    local order, items = self.order, self.items
    for i = 1, self.count do order[i] = i end
    for i = 2, self.count do
        local v = order[i]
        local o = items[v]
        local key = o.y - o.z * 0.2
        local j = i - 1
        while j >= 1 do
            local p = items[order[j]]
            if p.y - p.z * 0.2 >= key then break end
            order[j + 1] = order[j]
            j = j - 1
        end
        order[j + 1] = v
    end
    return order
end

--- 骰子就近配对：每颗正常骰子归属离它最近的正常人头牌（跳过骷髅牌与黑骰）
function Tray:PairDice()
    for i = 1, self.count do
        local d = self.items[i]
        local dDef = d.kind == "die" and Config.DICE_TYPES[d.src and d.src.type or "normal"]
        if d.kind == "die" and not (dDef and dDef.curse) then
            local best, bestD = nil, 1e9
            for j = 1, self.count do
                local c = self.items[j]
                if c.kind == "card" and not (c.src and (c.src.rank == "X" or c.src.curse)) then
                    local dx, dy = c.x - d.x, c.y - d.y
                    local dd = dx * dx + dy * dy
                    if dd < bestD then best, bestD = j, dd end
                end
            end
            d.pair = best
        else
            d.pair = nil
        end
    end
end

function Tray:AddBanner(at, text, color, big)
    self.banners[#self.banners + 1] = { at = at, text = text, color = color, big = big }
end

return Tray
