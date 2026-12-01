-- preview/recorder.lua
-- 把 NanoVG 调用录制成 JSON 指令流，交给 replay.html 在浏览器 Canvas 上回放截图。
-- 只用于离线预览美术效果（引擎里不会加载这个文件）。

local R = { ops = {}, n = 0 }

local fmt = string.format
local function num(v)
    if type(v) ~= "number" or v ~= v then error("recorder: bad number " .. tostring(v), 3) end
    if v == math.floor(v) and math.abs(v) < 1e9 then return tostring(math.floor(v)) end
    return fmt("%.2f", v)
end

local function push(s)
    R.n = R.n + 1
    R.ops[R.n] = s
end

local function esc(s)
    return (s:gsub('[%c"\\]', function(c)
        if c == '"' then return '\\"' elseif c == "\\" then return "\\\\" end
        return fmt("\\u%04x", c:byte())
    end))
end

local function simple(name, nNum)
    return function(ctx, ...)
        local a = { ... }
        local parts = { '["' .. name .. '"' }
        for i = 1, nNum do parts[#parts + 1] = num(a[i]) end
        push(table.concat(parts, ",") .. "]")
    end
end

local SIG = {
    nvgBeginPath = 0, nvgClosePath = 0, nvgFill = 0, nvgStroke = 0, nvgResetScissor = 0,
    nvgMoveTo = 2, nvgLineTo = 2, nvgQuadTo = 4, nvgBezierTo = 6,
    nvgRect = 4, nvgRoundedRect = 5, nvgCircle = 3, nvgEllipse = 4, nvgArc = 6,
    nvgStrokeWidth = 1, nvgTranslate = 2, nvgRotate = 1, nvgScale = 2, nvgScissor = 4,
    nvgGlobalAlpha = 1, nvgFontSize = 1, nvgTextAlign = 1, nvgTransform = 6,
    nvgSave = 0, nvgRestore = 0,
}
for name, n in pairs(SIG) do _G[name] = simple(name:sub(4), n) end

local function clamp(v) return math.max(0, math.min(255, v)) end
function nvgRGBA(r, g, b, a) return { r = clamp(r), g = clamp(g), b = clamp(b), a = clamp(a) / 255 } end
function nvgRGBAf(r, g, b, a) return { r = clamp(r * 255), g = clamp(g * 255), b = clamp(b * 255), a = math.max(0, math.min(1, a)) } end

local function colStr(c)
    return fmt("%d,%d,%d,%.3f", math.floor(c.r), math.floor(c.g), math.floor(c.b), c.a)
end

function nvgFillColor(ctx, c) push('["FillColor",' .. colStr(c) .. ']') end
function nvgStrokeColor(ctx, c) push('["StrokeColor",' .. colStr(c) .. ']') end

local function paint(kind, n)
    return function(ctx, ...)
        local a = { ... }
        local nums = {}
        for i = 1, n do nums[i] = num(a[i]) end
        return { s = '"' .. kind .. '",' .. table.concat(nums, ",") .. "," .. colStr(a[n + 1]) .. "," .. colStr(a[n + 2]) }
    end
end
nvgLinearGradient = paint("linear", 4)
nvgRadialGradient = paint("radial", 4)
nvgBoxGradient = paint("box", 6)
function nvgFillPaint(ctx, p) push('["FillPaint",' .. p.s .. ']') end

function nvgFontFace(ctx, name) push('["FontFace","' .. esc(name) .. '"]') end
function nvgText(ctx, x, y, s) push('["Text",' .. num(x) .. "," .. num(y) .. ',"' .. esc(s) .. '"]') end

NVG_ALIGN_LEFT, NVG_ALIGN_CENTER, NVG_ALIGN_RIGHT = 1, 2, 4
NVG_ALIGN_TOP, NVG_ALIGN_MIDDLE, NVG_ALIGN_BOTTOM = 8, 16, 32
NVG_CW, NVG_CCW = 2, 1

function R.Begin() R.ops = {}; R.n = 0 end
function R.Json() return "[" .. table.concat(R.ops, ",", 1, R.n) .. "]" end

return R
