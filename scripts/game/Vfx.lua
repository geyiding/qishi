-- scripts/game/Vfx.lua
-- 通用特效播放器：序列帧特效（3×2 图集 6 帧，帧间交叉淡入 + 高光叠加）、飞行道具精灵、职业特效预设。
-- 资源与音效在 require 时自动注册到 Assets / Audio，新角色只需配置 fxPreset 即可复用整套表现。

local Catalog = require("data/VfxCatalog")
local Assets = require("game/Assets")
local Audio = require("game/Audio")

local Vfx = {}
Vfx.Catalog = Catalog
Vfx.GLOW = true                       -- 峰值帧额外叠加一层 NVG_LIGHTER 高光，让光效更通透炫目

local floor, sin, cos, pi = math.floor, math.sin, math.cos, math.pi
local FRAMES = Catalog.FRAMES
local COLS, ROWS = Catalog.SHEET_COLS, Catalog.SHEET_ROWS

for id in pairs(Catalog.EFFECTS) do
    Assets.PATHS["fx_" .. id] = "image/vfx/fx_" .. id .. ".png"
end
for id in pairs(Catalog.PROJECTILES) do
    Assets.PATHS["proj_" .. id] = "image/vfx/proj_" .. id .. ".png"
end
for _, key in ipairs(Catalog.SFX) do
    Audio.SFX["vfx_" .. key] = "audio/sfx/vfx_" .. key .. ".mp3"
end

-- 兜底配色（贴图缺失时的程序化光晕，仅作加载失败保护）
local CAT_COLOR = {
    attack = { 255, 236, 180 }, skill = { 255, 150, 70 }, support = { 120, 240, 150 },
    status = { 190, 150, 255 }, misc = { 255, 220, 120 },
}

function Vfx.Def(id) return Catalog.EFFECTS[id] end

function Vfx.Duration(id)
    local d = Catalog.EFFECTS[id]
    return d and (FRAMES / d.fps) or 0.4
end

function Vfx.Preset(name)
    return name and Catalog.PRESETS[name] or nil
end

--- 根据兵种配置（Config.UNITS[type].fxPreset）取职业特效预设
function Vfx.PresetFor(unitDef)
    return unitDef and Catalog.PRESETS[unitDef.fxPreset or ""] or nil
end

local function drawFrame(nvg, key, fi, w, h, alpha)
    local img = Assets.Get(nvg, key)
    if img <= 0 or type(nvgImagePattern) ~= "function" then return false end
    local col = fi % COLS
    local row = floor(fi / COLS)
    local x0, y0 = -w / 2, -h / 2
    local paint = nvgImagePattern(nvg, x0 - col * w, y0 - row * h, w * COLS, h * ROWS, 0, img, alpha)
    nvgBeginPath(nvg)
    nvgRect(nvg, x0, y0, w, h)
    nvgFillPaint(nvg, paint)
    nvgFill(nvg)
    return true
end

local function drawFallback(nvg, def, k, size, alpha)
    local c = CAT_COLOR[def.cat] or CAT_COLOR.misc
    local r = size * (0.22 + 0.28 * k)
    local a = math.max(0, math.min(255, floor(220 * alpha * (1 - k * 0.8))))
    nvgBeginPath(nvg)
    nvgCircle(nvg, 0, 0, r)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, 0, 0, r * 0.1, r, nvgRGBA(255, 255, 255, a), nvgRGBA(c[1], c[2], c[3], 0)))
    nvgFill(nvg)
end

--- 在屏幕坐标 (x, y) 处绘制特效 id 在播放时刻 t 的画面
--- opts: rot（弧度）、flip、alpha、loop（强制循环）、glow（false 关闭高光）
function Vfx.DrawAt(nvg, id, t, x, y, size, opts)
    local def = Catalog.EFFECTS[id]
    if not def or t < 0 or size <= 0 then return false end
    opts = opts or {}
    local loop = def.loop or opts.loop
    local f = t * def.fps
    if loop then
        f = f % FRAMES
    elseif f >= FRAMES then
        return false
    end
    local i = floor(f)
    local frac = f - i
    local alpha = opts.alpha or 1
    if not loop and i == FRAMES - 1 then alpha = alpha * (1 - frac) end
    if alpha <= 0.01 then return false end

    nvgSave(nvg)
    nvgTranslate(nvg, x, y)
    if opts.rot and opts.rot ~= 0 then nvgRotate(nvg, opts.rot) end
    if opts.flip then nvgScale(nvg, -1, 1) end
    local key = "fx_" .. id
    if drawFrame(nvg, key, i, size, size, alpha) then
        local j = i + 1
        if j >= FRAMES then j = loop and 0 or nil end
        if j and frac > 0.02 then drawFrame(nvg, key, j, size, size, alpha * frac * 0.85) end
        if Vfx.GLOW and opts.glow ~= false and def.blend == "add" and i >= 1 and i <= 3
            and type(nvgGlobalCompositeOperation) == "function" and NVG_LIGHTER then
            nvgGlobalCompositeOperation(nvg, NVG_LIGHTER)
            drawFrame(nvg, key, i, size, size, alpha * 0.32)
        end
    else
        drawFallback(nvg, def, f / FRAMES, size, alpha)
    end
    nvgRestore(nvg)
    return true
end

--- 绘制飞行道具精灵：头部对准 (x, y)，沿 ang 方向飞行
function Vfx.DrawProjectile(nvg, pid, x, y, ang, len, alpha)
    if not pid or not Catalog.PROJECTILES[pid] then return false end
    local img = Assets.Get(nvg, "proj_" .. pid)
    if img <= 0 or type(nvgImagePattern) ~= "function" then return false end
    local w, h = len, len * 0.5
    nvgSave(nvg)
    nvgTranslate(nvg, x, y)
    nvgRotate(nvg, ang)
    local x0, y0 = -w * 0.78, -h / 2
    local paint = nvgImagePattern(nvg, x0, y0, w, h, 0, img, alpha or 1)
    nvgBeginPath(nvg)
    nvgRect(nvg, x0, y0, w, h)
    nvgFillPaint(nvg, paint)
    nvgFill(nvg)
    nvgRestore(nvg)
    return true
end

return Vfx
