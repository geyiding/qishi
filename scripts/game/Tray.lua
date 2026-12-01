-- Tray.lua
-- 骰盘模拟（纯逻辑 + 轻量 2D 物理），坐标是逻辑空间 TRAY_W × TRAY_H，渲染时再缩放。
-- 结果在投掷瞬间已经决定（final），翻滚只是表演：保证可控、可做保底、可回放。

local Config = require("game/Config")

local Tray = {}
Tray.__index = Tray

Tray.W = 360
Tray.H = 170
Tray.DIE = 46            -- 骰子边长（逻辑像素）
Tray.MARGIN = 14         -- 毡布内边距（木框厚度）

local FACE_CYCLE = 0.07  -- 翻滚时每 0.07 秒换一次显示面
local SETTLE_SPEED = 45
local MIN_ROLL = 0.5

function Tray.New()
    local self = setmetatable({}, Tray)
    self.dice = {}
    for i = 1, Config.MAX_DICE do
        self.dice[i] = {
            x = 0, y = 0, vx = 0, vy = 0, a = 0, va = 0,
            shown = "sword", final = "sword", faces = nil,
            settled = true, settleT = 0, cycleT = 0,
            glow = nil, glowT = 0, active = false,
        }
    end
    self.count = 0
    self.rolling = false
    self.t = 0
    self.justSettled = false
    self.banner = nil        -- { key = 组合 key, text, color, t = 已显示时间 }
    self.lastResults = {}
    return self
end

--- 投掷
-- @param results string[]   每颗骰子的最终面（已经决定好）
-- @param faceSets table[]   每颗骰子的 6 个面（翻滚时随机显示用）
function Tray:Throw(results, faceSets)
    local n = #results
    self.count = n
    self.rolling = true
    self.justSettled = false
    self.t = 0
    self.banner = nil
    local W, H, D = Tray.W, Tray.H, Tray.DIE
    for i = 1, #self.dice do
        local d = self.dice[i]
        d.active = i <= n
        if d.active then
            -- 从骰盘左下角「撒」出去，彼此错开，速度略随机
            d.x = Tray.MARGIN + D * 0.6 + (i - 1) % 3 * 16
            d.y = H - Tray.MARGIN - D * 0.6 - math.floor((i - 1) / 3) * 18
            d.vx = 420 + math.random() * 260
            d.vy = -(160 + math.random() * 260)
            d.a = math.random() * math.pi * 2
            d.va = (math.random() < 0.5 and -1 or 1) * (9 + math.random() * 8)
            d.final = results[i]
            d.faces = faceSets[i]
            d.shown = d.faces[math.random(#d.faces)]
            d.settled = false
            d.settleT = 0
            d.cycleT = 0
            d.glow = nil
            d.glowT = 0
        end
        self.lastResults[i] = results[i]
    end
    for i = n + 1, #self.lastResults do self.lastResults[i] = nil end
    print(string.format("[Tray] Throw %d dice", n))
end

local function settle(d)
    d.settled = true
    d.settleT = 0
    d.vx, d.vy = 0, 0
    d.shown = d.final
end

function Tray:Update(dt)
    self.justSettled = false
    for i = 1, self.count do
        local d = self.dice[i]
        if d.settled then
            d.settleT = d.settleT + dt
            -- 落定后角度缓动到「接近摆正 + 一点点歪」，像真骰子
            local target = math.floor(d.a / (math.pi / 2) + 0.5) * (math.pi / 2) + 0.08 * ((i % 3) - 1)
            d.a = d.a + (target - d.a) * math.min(1, dt * 10)
        end
        if d.glow then d.glowT = d.glowT + dt end
    end
    if self.banner then self.banner.t = self.banner.t + dt end
    if not self.rolling then return end

    self.t = self.t + dt
    local W, H, D, M = Tray.W, Tray.H, Tray.DIE, Tray.MARGIN
    local half = D * 0.5
    local minX, maxX = M + half, W - M - half
    local minY, maxY = M + half, H - M - half
    local fric = math.max(0, 1 - 2.2 * dt)
    local allSettled = true

    for i = 1, self.count do
        local d = self.dice[i]
        if not d.settled then
            d.vx, d.vy = d.vx * fric, d.vy * fric
            d.x, d.y = d.x + d.vx * dt, d.y + d.vy * dt
            d.a = d.a + d.va * dt
            d.va = d.va * fric
            if d.x < minX then d.x = minX; d.vx = -d.vx * 0.62; d.va = d.va + d.vy * 0.01 end
            if d.x > maxX then d.x = maxX; d.vx = -d.vx * 0.62; d.va = d.va - d.vy * 0.01 end
            if d.y < minY then d.y = minY; d.vy = -d.vy * 0.62; d.va = d.va - d.vx * 0.01 end
            if d.y > maxY then d.y = maxY; d.vy = -d.vy * 0.62; d.va = d.va + d.vx * 0.01 end
            d.cycleT = d.cycleT + dt
            if d.cycleT >= FACE_CYCLE then
                d.cycleT = 0
                d.shown = d.faces[math.random(#d.faces)]
            end
            local sp = math.abs(d.vx) + math.abs(d.vy)
            if (self.t > MIN_ROLL and sp < SETTLE_SPEED) or self.t > Config.ROLL_MAX_TIME then
                settle(d)
            else
                allSettled = false
            end
        end
    end

    -- 骰子之间互相推开（n ≤ 7，O(n²) 可忽略）
    local minDist = D * 0.98
    for i = 1, self.count do
        local a = self.dice[i]
        for j = i + 1, self.count do
            local b = self.dice[j]
            local dx, dy = b.x - a.x, b.y - a.y
            local dist2 = dx * dx + dy * dy
            if dist2 < minDist * minDist then
                local dist = math.sqrt(dist2)
                if dist < 0.001 then dx, dy, dist = 1, 0, 1 end
                local push = (minDist - dist) * 0.5
                local nx, ny = dx / dist, dy / dist
                a.x, a.y = a.x - nx * push, a.y - ny * push
                b.x, b.y = b.x + nx * push, b.y + ny * push
                if not a.settled then a.vx, a.vy = a.vx - nx * 30, a.vy - ny * 30 end
                if not b.settled then b.vx, b.vy = b.vx + nx * 30, b.vy + ny * 30 end
            end
        end
    end
    -- 推开后再夹回边界
    for i = 1, self.count do
        local d = self.dice[i]
        d.x = math.max(minX, math.min(maxX, d.x))
        d.y = math.max(minY, math.min(maxY, d.y))
    end

    if allSettled then
        self.rolling = false
        self.justSettled = true
        print(string.format("[Tray] Settled after %.2fs", self.t))
    end
end

--- 结算后给参与组合的骰子上发光色
function Tray:SetGlow(index, color)
    local d = self.dice[index]
    if d then d.glow = color; d.glowT = 0 end
end

--- 组合横幅；text/color 在结算时算好一次，渲染时只读
function Tray:ShowBanner(key, text, color)
    self.banner = { key = key, text = text, color = color, t = 0 }
end

return Tray
