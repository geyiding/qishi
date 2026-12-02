-- tests/stubs.lua
-- 纯 Lua 环境下的轻量 NanoVG / UrhoX UI / cjson 桩。

local Stubs = {}

local saveDepth = 0
Stubs.calls = 0

local function isColor(v) return type(v) == "table" and v.__nvgColor end
local function isPaint(v) return type(v) == "table" and v.__nvgPaint end

local function checkNum(fname, i, v)
    if type(v) ~= "number" then
        error(string.format("%s: arg #%d expected number, got %s", fname, i, type(v)), 3)
    end
    if v ~= v or v == math.huge or v == -math.huge then
        error(string.format("%s: arg #%d is NaN/inf", fname, i), 3)
    end
end

local SIG = {
    nvgBeginPath = 0, nvgClosePath = 0, nvgFill = 0, nvgStroke = 0, nvgResetScissor = 0,
    nvgMoveTo = 2, nvgLineTo = 2, nvgQuadTo = 4, nvgBezierTo = 6,
    nvgRect = 4, nvgRoundedRect = 5, nvgCircle = 3, nvgEllipse = 4, nvgArc = 6,
    nvgStrokeWidth = 1, nvgTranslate = 2, nvgRotate = 1, nvgScale = 2, nvgScissor = 4, nvgIntersectScissor = 4,
    nvgGlobalAlpha = 1, nvgFontSize = 1, nvgTextAlign = 1, nvgTransform = 6,
}

local function ctxCheck(fname, ctx)
    if ctx == nil then error(fname .. ": ctx is nil", 3) end
end

for name, n in pairs(SIG) do
    _G[name] = function(ctx, ...)
        ctxCheck(name, ctx)
        local args = { ... }
        for i = 1, n do checkNum(name, i, args[i]) end
        Stubs.calls = Stubs.calls + 1
    end
end

function nvgSave(ctx) ctxCheck("nvgSave", ctx); saveDepth = saveDepth + 1 end
function nvgRestore(ctx)
    ctxCheck("nvgRestore", ctx)
    saveDepth = saveDepth - 1
    if saveDepth < 0 then error("nvgRestore without nvgSave", 2) end
end

function nvgRGBA(r, g, b, a)
    for i, v in ipairs({ r, g, b, a }) do
        checkNum("nvgRGBA", i, v)
        if v < 0 or v > 255 or math.floor(v) ~= v then error("nvgRGBA: component out of range / non-integer: " .. tostring(v), 2) end
    end
    return { __nvgColor = true }
end
function nvgRGBAf(r, g, b, a)
    for i, v in ipairs({ r, g, b, a }) do checkNum("nvgRGBAf", i, v) end
    return { __nvgColor = true }
end

function nvgFillColor(ctx, c) ctxCheck("nvgFillColor", ctx); if not isColor(c) then error("nvgFillColor: not a color", 2) end end
function nvgStrokeColor(ctx, c) ctxCheck("nvgStrokeColor", ctx); if not isColor(c) then error("nvgStrokeColor: not a color", 2) end end
function nvgFillPaint(ctx, p) ctxCheck("nvgFillPaint", ctx); if not isPaint(p) then error("nvgFillPaint: not a paint", 2) end end

local function gradient(name, nNum)
    return function(ctx, ...)
        ctxCheck(name, ctx)
        local args = { ... }
        for i = 1, nNum do checkNum(name, i, args[i]) end
        if not isColor(args[nNum + 1]) or not isColor(args[nNum + 2]) then error(name .. ": colors required", 2) end
        return { __nvgPaint = true }
    end
end
nvgLinearGradient = gradient("nvgLinearGradient", 4)
nvgRadialGradient = gradient("nvgRadialGradient", 4)
nvgBoxGradient = gradient("nvgBoxGradient", 6)

Stubs.mockImages = false
function nvgCreateImage(ctx, path, flags)
    ctxCheck("nvgCreateImage", ctx)
    if Stubs.mockImages then return 42 end
    return 0
end
function nvgImageSize(ctx, id)
    ctxCheck("nvgImageSize", ctx)
    return 128, 128
end
function nvgImagePattern(ctx, ox, oy, ex, ey, angle, img, alpha)
    ctxCheck("nvgImagePattern", ctx)
    checkNum("nvgImagePattern", 1, ox); checkNum("nvgImagePattern", 2, oy)
    checkNum("nvgImagePattern", 3, ex); checkNum("nvgImagePattern", 4, ey)
    checkNum("nvgImagePattern", 5, angle); checkNum("nvgImagePattern", 6, img); checkNum("nvgImagePattern", 7, alpha)
    return { __nvgPaint = true }
end

function nvgFontFace(ctx, name)
    ctxCheck("nvgFontFace", ctx)
    if type(name) ~= "string" then error("nvgFontFace: name must be string", 2) end
end
function nvgText(ctx, x, y, s)
    ctxCheck("nvgText", ctx); checkNum("nvgText", 1, x); checkNum("nvgText", 2, y)
    if type(s) ~= "string" then error("nvgText: text must be string, got " .. type(s), 2) end
end

NVG_ALIGN_LEFT, NVG_ALIGN_CENTER, NVG_ALIGN_RIGHT = 1, 2, 4
NVG_ALIGN_TOP, NVG_ALIGN_MIDDLE, NVG_ALIGN_BOTTOM = 8, 16, 32
NVG_CW, NVG_CCW = 2, 1

function Stubs.CheckBalanced()
    if saveDepth ~= 0 then error("nvgSave/nvgRestore unbalanced: depth=" .. saveDepth) end
end

---------------------------------------------------------------------------
-- 简易 JSON 桩（用于纯 Lua Save 测试）
---------------------------------------------------------------------------
local function jsonEncode(val)
    local t = type(val)
    if t == "nil" then return "null"
    elseif t == "boolean" then return val and "true" or "false"
    elseif t == "number" then return tostring(val)
    elseif t == "string" then
        return '"' .. val:gsub('\\', '\\\\'):gsub('"', '\\"'):gsub('\n', '\\n') .. '"'
    elseif t == "table" then
        local isArr = true
        local n = #val
        for k in pairs(val) do
            if type(k) ~= "number" or k < 1 or k > n or math.floor(k) ~= k then isArr = false break end
        end
        local parts = {}
        if isArr and n > 0 then
            for i = 1, n do parts[i] = jsonEncode(val[i]) end
            return "[" .. table.concat(parts, ",") .. "]"
        else
            for k, v in pairs(val) do
                parts[#parts + 1] = jsonEncode(tostring(k)) .. ":" .. jsonEncode(v)
            end
            return "{" .. table.concat(parts, ",") .. "}"
        end
    end
    return "null"
end

if not package.preload["cjson"] then
    package.preload["cjson"] = function()
        return {
            encode = jsonEncode,
            decode = function(s)
                if type(s) ~= "string" or s == "" then return nil end
                local luaStr = s:gsub('(".-")', function(q) return q end)
                    :gsub("%[", "{"):gsub("%]", "}")
                    :gsub('"([^"]+)":', '["%1"]=')
                    :gsub(":null", "=nil")
                local fn = load("return " .. luaStr)
                if not fn then return nil end
                local ok, res = pcall(fn)
                return ok and res or nil
            end,
        }
    end
end

---------------------------------------------------------------------------
-- UrhoX UI 桩
---------------------------------------------------------------------------
local Widget = {}
Widget.__index = Widget
Widget.__name = "Widget"

function Widget:Init(props)
    self.props = props or {}
    self.children = {}
    self.visible = true
    self.layout = { x = 0, y = 0, w = 360, h = 400 }
    for _, c in ipairs(self.props.children or {}) do self:AddChild(c) end
end
function Widget:AddChild(c)
    assert(type(c) == "table" and c.props, "AddChild: child must be a widget")
    self.children[#self.children + 1] = c
    c.parent = self
end
function Widget:GetChildAt(i) return self.children[i] end
function Widget:GetAbsoluteLayout() return self.layout end
function Widget:SetText(t)
    assert(type(t) == "string", "SetText expects string, got " .. type(t))
    self.props.text = t
    Stubs.setTextCount = (Stubs.setTextCount or 0) + 1
end
function Widget:GetText() return self.props.text or "" end
function Widget:SetValue(v) self.props.value = v end
function Widget:GetValue() return self.props.value end
function Widget:SetDisabled(v) self.props.disabled = v end
function Widget:SetFontColor(c) self.props.fontColor = c end
function Widget:SetVisible(v) self.visible = v end
function Widget:Show() self.visible = true end
function Widget:Hide() self.visible = false end
function Widget:IsVisible() return self.visible end
function Widget:SetStyle(st) for k, v in pairs(st) do self.props[k] = v end end
function Widget:ScrollToTop() end
function Widget:Destroy() Stubs.destroyed = (Stubs.destroyed or 0) + 1 end
function Widget:ClearChildren() error("ClearChildren is forbidden in this project (UI 只建一次)") end

local function makeClass(base, name)
    local cls = setmetatable({}, { __index = base, __call = function(c, props)
        local o = setmetatable({}, c)
        o:Init(props or {})
        Stubs.created = (Stubs.created or 0) + 1
        return o
    end })
    cls.__index = cls
    cls.__name = name
    cls.Extend = function(self, n) return makeClass(self, n) end
    return cls
end
Widget.Extend = function(self, n) return makeClass(self, n) end
setmetatable(Widget, { __call = function(c, props) local o = setmetatable({}, c); o:Init(props or {}); return o end })

local UI = { Widget = Widget, Scale = { DEFAULT = 1 } }
for _, n in ipairs({ "Panel", "Label", "Button", "Row", "Column", "SafeAreaView", "SimpleGrid", "ScrollView", "Modal", "Toggle", "TextField" }) do
    UI[n] = makeClass(Widget, n)
end
UI.Spacer = function() return UI.Panel { flexGrow = 1 } end
UI.Theme = { FontFace = function(family, weight) return family .. "-" .. weight end }
UI.Init = function() end
UI.SetRoot = function(r) UI.root = r end
Stubs.UI = UI

package.preload["urhox-libs/UI"] = function() return UI end

function Stubs.Walk(w, fn)
    fn(w)
    for _, c in ipairs(w.children or {}) do Stubs.Walk(c, fn) end
end

return Stubs
