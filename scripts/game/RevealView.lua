-- RevealView.lua
-- 每把结算弹窗（覆盖在战场区域上，牌桌留在下面可见）。按 Game.reveal 时间轴逐步演出：
--   ① 卡池：这把的人头牌依次亮起 → 卡池里出现对应召唤物图标
--   ② 骰子：骰子依次亮起 → 显示点数 → 奖励明细（保底 1 + 对子 +2 …）→「抽 ×N」
--   ③ 老虎机：滚轮在卡池召唤物之间转动，每停一次落下一个召唤物到结果栏
--   ④ 硬币：依次翻出加成，结果栏里新增 / 划掉 / 升星
--   ⑤「召唤 ×N！」后淡出，棋子飞上战场
-- 点击任意处跳过（直接到 ⑤）。所有文字在结算开始时生成一次，Render 里不拼字符串。

local UI = require("urhox-libs/UI")
local Config = require("game/Config")
local Art = require("game/Art")
local Assets = require("game/Assets")
local Game = require("game/Game")

local RevealView = UI.Widget:Extend("RevealView")
local PAL = Config.PAL
local col, mixWhite = Art.col, Art.mixWhite
local min, max, floor, sin, pi = math.min, math.max, math.floor, math.sin, math.pi

-- 逻辑画布（按战场区域等比缩放）
local VW, VH = 360, 468
local PANEL_SLICE = { 48, 48, 48, 48 }     -- ui_panel 贴图九宫格切边（源像素）
local PANEL_DST = { 26, 26, 26, 26 }       -- 画到弹窗上的边宽
local SEC = {                      -- 各区块的 y 起点与高度
    header = { 8, 30 },
    pool   = { 44, 80 },
    dice   = { 130, 98 },
    slot   = { 234, 160 },
    coins  = { 400, 60 },
}

function RevealView:Init(props)
    props = props or {}
    UI.Widget.Init(self, props)
    self.prepFor = nil
    self.prep = nil
end

---------------------------------------------------------------------------
-- 预处理：把一把的结算结果整理成「只读」的显示数据（每把一次）
---------------------------------------------------------------------------
local function utf8Width(s, size)
    local w = 0
    for _, cp in utf8.codes(s) do w = w + (cp < 128 and 0.58 or 1.0) end
    return w * size
end

local function prepare(out, S)
    local P = { chips = {}, addedAt = {}, removedAt = {}, starAt = {}, coins = {} }
    -- 骰子奖励 chip：保底 + 各组合
    P.chips[1] = { text = "保底 " .. out.base, color = PAL.textDim, at = S.lines - 0.05 }
    if #out.dice == 0 then
        P.chips[2] = { text = "没抓到骰子", color = PAL.textDim, at = S.lines }
    else
        for i, l in ipairs(out.lines) do
            local info = Config.COMBOS[l.key]
            P.chips[#P.chips + 1] = {
                text = (info and info.name or l.key) .. " +" .. l.bonus,
                color = l.key == "loose" and PAL.text or PAL.luck,
                at = S.lines + Game.REVEAL.lineStep * (i - 1),
                big = l.key ~= "loose",
            }
        end
    end
    for _, c in ipairs(P.chips) do c.w = utf8Width(c.text, 13) + 18 end
    P.totalText = "抽 ×" .. (#out.pool > 0 and out.draws or 0)
    P.noPool = #out.pool == 0
    local nFields = #(out.fields or {})
    P.noPoolText = nFields > 0 and "无兵种卡 · 已部署地形/机关" or "没抓到兵种牌 · 本把无法召唤"
    if out.total > 0 and nFields > 0 then
        P.finalText = string.format("召唤 ×%d · 地形×%d", out.total, nFields)
    elseif out.total > 0 then
        P.finalText = "召唤 ×" .. out.total .. "！"
    elseif nFields > 0 then
        P.finalText = "已部署 " .. nFields .. " 处地形/机关！"
    else
        P.finalText = "本把没有召唤"
    end
    P.legion = out.total >= 8
    P.moreText = {}
    -- 老虎机滚轮位置（每次停在目标签上，至少转 2 圈）
    local n = max(1, #out.pool)
    P.reel = {}
    local p = 0
    for k, sl in ipairs(out.slots) do
        local cur = p % n
        local target = sl.ticket - 1
        local delta = (target - cur) % n
        local loops = (k == 1) and 3 or 2
        local p1 = p + loops * n + delta
        P.reel[k] = { p0 = p, p1 = p1, start = S.spins[k].start, stop = S.spins[k].stop }
        p = p1
    end
    P.n = n
    -- 硬币修改了结果栏的哪些格子
    for k, c in ipairs(out.coinOrder) do
        P.coins[k] = { c = c, at = S.coinAt[k], text = c.text, good = c.good,
            key = "coin_" .. c.coinType .. (c.heads and "_h" or "_t"), icon = "coin_" .. c.coinType }
        for _, j in ipairs(c.changed) do
            if c.op == "half" then P.removedAt[j] = S.coinAt[k]
            elseif c.op == "crown" then P.starAt[j] = S.coinAt[k]
            else P.addedAt[j] = S.coinAt[k] end
        end
    end
    -- 卡池 / 地形 / 骰子出现时间
    P.cardAt, P.dieAt = {}, {}
    local nc = #out.pool + #(out.fieldCards or {}) + #out.curseIdx
    for i = 1, nc do P.cardAt[i] = S.cards + Game.REVEAL.cardStep * (i - 1) end
    for i = 1, #out.dice do P.dieAt[i] = S.dice + Game.REVEAL.dieStep * (i - 1) end
    return P
end

---------------------------------------------------------------------------
-- 小部件
---------------------------------------------------------------------------
local function pop(t)          -- 0→1.15→1 的弹出缩放
    if t <= 0 then return 0 end
    if t < 0.14 then return t / 0.14 * 1.15 end
    if t < 0.26 then return 1.15 - (t - 0.14) / 0.12 * 0.15 end
    return 1
end

local function label(nvg, x, y, text, size, c, a, align)
    nvgFontFace(nvg, Art.FONT_BOLD)
    nvgFontSize(nvg, size)
    nvgTextAlign(nvg, (align or NVG_ALIGN_LEFT) + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, col(c, a))
    nvgText(nvg, x, y, text)
end

--- 召唤物圆章：兵种立绘（无贴图时画兵种徽记）+ 花色角标 + 星级
local function token(nvg, unit, suit, star, cx, cy, r, a, glow)
    if a <= 0 then return end
    local fc = Config.FACES[unit] and Config.FACES[unit].color or PAL.brass
    if glow then
        nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, r * 1.6)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, cx, cy, r * 0.8, r * 1.6, col(glow, 0.55 * a), col(glow, 0)))
        nvgFill(nvg)
    end
    nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, r)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, cx, cy - r, cx, cy + r, col(fc, a, 0.75), col(fc, a, 0.4)))
    nvgFill(nvg)
    local texKey = "unit_" .. tostring(unit or "sword")
    if not Assets.Draw(nvg, texKey, cx - r * 0.95, cy - r * 0.98, r * 1.9, r * 1.9, a, r * 0.95) then
        Art.DrawFace(nvg, unit, cx, cy, r * 0.58, a)
    end
    nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, r)
    nvgStrokeColor(nvg, col(PAL.brass, a)); nvgStrokeWidth(nvg, max(1.5, r * 0.12)); nvgStroke(nvg)
    if suit then
        local sx, sy, sr = cx + r * 0.72, cy + r * 0.72, r * 0.36
        nvgBeginPath(nvg); nvgCircle(nvg, sx, sy, sr); nvgFillColor(nvg, col(PAL.ivory, a)); nvgFill(nvg)
        Art.Suit(nvg, suit, sx, sy, sr * 0.68, a)
    end
    if star and star > 1 then
        for i = 1, star do
            local px = cx + (i - (star + 1) / 2) * r * 0.55
            Art.StarPath(nvg, px, cy - r * 1.05, r * 0.3, 0.45)
            nvgFillColor(nvg, col(PAL.luck, a)); nvgFill(nvg)
            nvgStrokeColor(nvg, col(PAL.ink, a)); nvgStrokeWidth(nvg, 1); nvgStroke(nvg)
        end
    end
end

local function skullToken(nvg, cx, cy, r, a)
    nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, r)
    nvgFillColor(nvg, col(PAL.doomDark, a)); nvgFill(nvg)
    nvgStrokeColor(nvg, col(PAL.bad, a)); nvgStrokeWidth(nvg, 2); nvgStroke(nvg)
    Art.DrawIcon(nvg, "skull", cx, cy, r * 0.7, a)
end

local function sectionTitle(nvg, y, text, a)
    label(nvg, 16, y, text, 13, PAL.luck, a)
end

local function chip(nvg, x, y, w, h, text, c, a, scale)
    if a <= 0 or scale <= 0 then return end
    nvgSave(nvg)
    nvgTranslate(nvg, x + w / 2, y); nvgScale(nvg, scale, scale)
    nvgBeginPath(nvg); nvgRoundedRect(nvg, -w / 2, -h / 2, w, h, h / 2)
    nvgFillColor(nvg, col(PAL.ink, 0.85 * a)); nvgFill(nvg)
    nvgStrokeColor(nvg, col(c, a)); nvgStrokeWidth(nvg, 1.5); nvgStroke(nvg)
    label(nvg, 0, 0, text, 13, c, a, NVG_ALIGN_CENTER)
    nvgRestore(nvg)
end

local function easeOutCubic(k) k = 1 - k; return 1 - k * k * k end

---------------------------------------------------------------------------
-- 渲染
---------------------------------------------------------------------------
function RevealView:Render(nvg)
    local out, S = Game.outcome, Game.reveal
    if not out or not S or Game.resolveT < 0 then return end
    if self.prepFor ~= out then self.prep = prepare(out, S); self.prepFor = out end
    local P = self.prep
    local t = Game.resolveT
    local anchor = self.props.anchor and self.props.anchor()
    if not anchor then return end
    local l = anchor:GetAbsoluteLayout()
    if l.w <= 0 or l.h <= 0 then return end

    -- 整体淡入 / 召唤后淡出
    local fade = min(1, t / 0.2)
    if t > S.summon + 0.3 then fade = max(0, 1 - (t - S.summon - 0.3) / (S.close - S.summon - 0.3)) end
    if fade <= 0 then return end

    nvgSave(nvg)
    nvgScissor(nvg, l.x, l.y, l.w, l.h)
    nvgGlobalAlpha(nvg, fade)
    -- 半透明遮罩（Alpha 125 ≈ 49%，下层战场仍可见）
    nvgBeginPath(nvg); nvgRect(nvg, l.x, l.y, l.w, l.h)
    nvgFillColor(nvg, nvgRGBA(16, 10, 24, 125)); nvgFill(nvg)

    local s = min(l.w / VW, l.h / VH)
    nvgTranslate(nvg, l.x + (l.w - VW * s) / 2, l.y + (l.h - VH * s) / 2)
    nvgScale(nvg, s, s)

    -- 面板
    if not Assets.DrawNineSlice(nvg, "ui_panel", 4, 2, VW - 8, VH - 4, PANEL_SLICE, PANEL_DST, 1) then
        nvgBeginPath(nvg); nvgRoundedRect(nvg, 4, 2, VW - 8, VH - 4, 16)
        nvgFillColor(nvg, nvgRGBA(58, 40, 34, 245)); nvgFill(nvg)
        nvgStrokeColor(nvg, col(PAL.brass)); nvgStrokeWidth(nvg, 2); nvgStroke(nvg)
    end

    -- 标题
    local hy = SEC.header[1] + SEC.header[2] / 2
    label(nvg, VW / 2, hy, "本把结算", 18, PAL.text, 1, NVG_ALIGN_CENTER)
    label(nvg, VW - 18, hy, "点击跳过", 11, PAL.textDim, 0.55 + 0.45 * sin(Game.clock * 4), NVG_ALIGN_RIGHT)
    if Game.lucky then chip(nvg, 14, hy, 64, 22, "转运！", PAL.luck, 1, 1) end

    ---------------- ① 卡池 ----------------
    local py = SEC.pool[1]
    sectionTitle(nvg, py + 8, "① 卡池 · 牌决定召唤与地形", min(1, t / 0.2))
    local nPool = #out.pool
    local nFieldC = #(out.fieldCards or {})
    local nCards = nPool + nFieldC + #out.curseIdx
    if nCards == 0 then
        label(nvg, VW / 2, py + 46, "没抓到牌", 15, PAL.bad, min(1, t / 0.3), NVG_ALIGN_CENTER)
    else
        local r = min(22, (VW - 40) / nCards / 2 - 4)
        local gap = r * 2 + 8
        local x0 = VW / 2 - (nCards - 1) * gap / 2
        for i = 1, nCards do
            local at = P.cardAt[i]
            local sc = pop(t - at)
            if sc > 0 then
                local cx, cy = x0 + (i - 1) * gap, py + 48
                nvgSave(nvg); nvgTranslate(nvg, cx, cy); nvgScale(nvg, sc, sc)
                if i <= nPool then
                    local tk = out.pool[i]
                    token(nvg, tk.unit, tk.suit, 1, 0, 0, r, 1, (t - at < 0.6) and PAL.luck or nil)
                    if tk.wild then label(nvg, 0, r + 9, "万能", 10, PAL.luck, 1, NVG_ALIGN_CENTER) end
                elseif i <= nPool + nFieldC then
                    local fc = out.fieldCards[i - nPool]
                    local fd = Config.FIELDS[fc.fieldType]
                    local fcol = Config.FACES[fc.fieldType] and Config.FACES[fc.fieldType].color or PAL.luck
                    nvgBeginPath(nvg); nvgCircle(nvg, 0, 0, r)
                    nvgFillColor(nvg, col(fcol, 0.32)); nvgFill(nvg)
                    nvgStrokeColor(nvg, col(fcol, 0.95)); nvgStrokeWidth(nvg, 2); nvgStroke(nvg)
                    Art.DrawIcon(nvg, fc.fieldType, 0, 0, r * 0.78, 1)
                    label(nvg, 0, r + 9, fd and fd.name or "地形", 9, fcol, 1, NVG_ALIGN_CENTER)
                else
                    skullToken(nvg, 0, 0, r, 1)
                    label(nvg, 0, r + 9, "城墙-1", 10, PAL.bad, 1, NVG_ALIGN_CENTER)
                end
                nvgRestore(nvg)
            end
        end
    end

    ---------------- ② 骰子 ----------------
    local dy = SEC.dice[1]
    if t >= S.dice - 0.1 then
        sectionTitle(nvg, dy + 8, "② 骰子 · 决定抽几次", min(1, (t - S.dice + 0.1) / 0.2))
        local nd = #out.dice
        if nd > 0 then
            local size = min(30, (VW - 40) / nd - 6)
            local gap = size + 8
            local x0 = VW / 2 - (nd - 1) * gap / 2
            for i, d in ipairs(out.dice) do
                local sc = pop(t - P.dieAt[i])
                if sc > 0 then
                    local cx, cy = x0 + (i - 1) * gap, dy + 38
                    nvgSave(nvg); nvgTranslate(nvg, cx, cy); nvgScale(nvg, sc, sc)
                    Art.MiniDie(nvg, 0, 0, size, d.value, 0)
                    if d.curse then
                        nvgBeginPath(nvg); nvgRoundedRect(nvg, -size / 2, -size / 2, size, size, size * 0.2)
                        nvgFillColor(nvg, col(PAL.doom, 0.55)); nvgFill(nvg)
                        label(nvg, 0, size * 0.5 + 8, "给敌人", 9, PAL.bad, 1, NVG_ALIGN_CENTER)
                    elseif Config.DICE_TYPES[d.type] and Config.DICE_TYPES[d.type].goldPips then
                        nvgBeginPath(nvg); nvgRoundedRect(nvg, -size / 2, -size / 2, size, size, size * 0.2)
                        nvgStrokeColor(nvg, col(PAL.luck)); nvgStrokeWidth(nvg, 2); nvgStroke(nvg)
                    end
                    nvgRestore(nvg)
                end
            end
        end
        -- 奖励明细 chips：保底 1 + 对子 +2 + … = 抽 ×N
        local cy = dy + 76
        local totalW = 0
        for _, c in ipairs(P.chips) do totalW = totalW + c.w + 6 end
        local totalBox = 74
        -- 组合很多时整行等比缩小，保证不出面板
        local rowW = totalW + totalBox + 12
        local k = min(1, (VW - 24) / rowW)
        nvgSave(nvg)
        nvgTranslate(nvg, VW / 2, cy); nvgScale(nvg, k, k); nvgTranslate(nvg, -VW / 2, -cy)
        local x = VW / 2 - rowW / 2
        for i, c in ipairs(P.chips) do
            local sc = pop(t - c.at) * (c.big and 1.06 or 1)
            if i > 1 and sc > 0 then label(nvg, x - 4, cy, "+", 13, PAL.textDim, 1, NVG_ALIGN_CENTER) end
            chip(nvg, x + 2, cy, c.w, 22, c.text, c.color, 1, sc)
            x = x + c.w + 6
        end
        local tsc = pop(t - S.total)
        if tsc > 0 then
            label(nvg, x + 4, cy, "=", 15, PAL.text, 1, NVG_ALIGN_CENTER)
            nvgSave(nvg); nvgTranslate(nvg, x + 12 + totalBox / 2, cy); nvgScale(nvg, tsc * 1.1, tsc * 1.1)
            Art.Text(nvg, 0, 0, P.totalText, 19, PAL.luck, 1)
            nvgRestore(nvg)
        end
        nvgRestore(nvg)
    end

    ---------------- ③ 老虎机 ----------------
    local sy = SEC.slot[1]
    if t >= S.slot - 0.15 then
        local a = min(1, (t - S.slot + 0.15) / 0.2)
        sectionTitle(nvg, sy + 8, "③ 抽取 · 老虎机从卡池里抽", a)
        -- 机身
        local mx, my, mw, mh = VW / 2 - 64, sy + 20, 128, 74
        nvgBeginPath(nvg); nvgRoundedRect(nvg, mx - 10, my - 6, mw + 20, mh + 12, 14)
        nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, my - 6, 0, my + mh + 6, col(PAL.woodLight, a), col(PAL.woodDark, a)))
        nvgFill(nvg)
        nvgStrokeColor(nvg, col(PAL.brass, a)); nvgStrokeWidth(nvg, 2.5); nvgStroke(nvg)
        -- 跑马灯
        for i = 0, 7 do
            local on = (floor(Game.clock * 8) + i) % 2 == 0
            local lx = mx - 4 + i * (mw + 8) / 7
            nvgBeginPath(nvg); nvgCircle(nvg, lx, my - 6, 3)
            nvgFillColor(nvg, on and col(PAL.luck, a) or col(PAL.brassDark, a)); nvgFill(nvg)
            nvgBeginPath(nvg); nvgCircle(nvg, lx, my + mh + 6, 3)
            nvgFillColor(nvg, (not on) and col(PAL.luck, a) or col(PAL.brassDark, a)); nvgFill(nvg)
        end
        -- 拉杆
        local pulled = 0
        for k, rr in ipairs(P.reel) do if t >= rr.start and t < rr.start + 0.18 then pulled = 1 - (t - rr.start) / 0.18 end end
        nvgBeginPath(nvg); nvgMoveTo(nvg, mx + mw + 10, my + mh * 0.6); nvgLineTo(nvg, mx + mw + 22, my + mh * 0.6 - 30 + pulled * 26)
        nvgStrokeColor(nvg, col(PAL.textDim, a)); nvgStrokeWidth(nvg, 3); nvgStroke(nvg)
        nvgBeginPath(nvg); nvgCircle(nvg, mx + mw + 22, my + mh * 0.6 - 30 + pulled * 26, 6)
        nvgFillColor(nvg, col(PAL.bad, a)); nvgFill(nvg)
        -- 窗口
        local wx, wy, ww, wh = mx + 18, my + 6, mw - 36, mh - 12
        nvgBeginPath(nvg); nvgRoundedRect(nvg, wx, wy, ww, wh, 8)
        nvgFillColor(nvg, col(PAL.ivory, a)); nvgFill(nvg)
        if P.noPool then
            label(nvg, VW / 2, wy + wh / 2, "无牌", 16, PAL.bad, a, NVG_ALIGN_CENTER)
            label(nvg, VW / 2, my + mh + 22, P.noPoolText, 12, PAL.bad, a, NVG_ALIGN_CENTER)
        else
            -- 当前滚轮位置
            local pos, spinning = 0, false
            for k, rr in ipairs(P.reel) do
                if t >= rr.start then
                    if t >= rr.stop then pos = rr.p1
                    else
                        local kk = (t - rr.start) / (rr.stop - rr.start)
                        pos = rr.p0 + (rr.p1 - rr.p0) * easeOutCubic(kk)
                        spinning = true
                    end
                end
            end
            nvgSave(nvg)
            nvgScissor(nvg, wx, wy, ww, wh)
            local cellH = wh * 0.95
            local base = floor(pos)
            local frac = pos - base
            for j = -1, 1 do
                local ti = ((base + j) % P.n) + 1
                local tk = out.pool[ti]
                local cy = wy + wh / 2 + (j - frac) * cellH
                token(nvg, tk.unit, tk.suit, 1, wx + ww / 2, cy, wh * 0.38, a, nil)
            end
            nvgRestore(nvg)
            -- 窗口上下渐隐 + 中线
            nvgBeginPath(nvg); nvgRoundedRect(nvg, wx, wy, ww, wh, 8)
            nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, wy, 0, wy + wh * 0.3, nvgRGBA(40, 26, 20, floor(150 * a)), nvgRGBA(40, 26, 20, 0)))
            nvgFill(nvg)
            nvgBeginPath(nvg); nvgRoundedRect(nvg, wx, wy, ww, wh, 8)
            nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, wy + wh * 0.7, 0, wy + wh, nvgRGBA(40, 26, 20, 0), nvgRGBA(40, 26, 20, floor(150 * a))))
            nvgFill(nvg)
            if not spinning and t >= S.slot then
                nvgBeginPath(nvg); nvgRoundedRect(nvg, wx - 2, wy - 2, ww + 4, wh + 4, 9)
                nvgStrokeColor(nvg, col(PAL.luck, a * (0.6 + 0.4 * sin(Game.clock * 10)))); nvgStrokeWidth(nvg, 3); nvgStroke(nvg)
            end
        end
        nvgBeginPath(nvg); nvgRoundedRect(nvg, wx, wy, ww, wh, 8)
        nvgStrokeColor(nvg, col(PAL.brassDark, a)); nvgStrokeWidth(nvg, 2); nvgStroke(nvg)

        -- 结果栏
        if not P.noPool then
            local res = out.results
            local nShow = #res
            local perRow = 12
            local rr = min(12, (VW - 30) / perRow / 2 - 1)
            local gap = rr * 2 + 3
            local rowY = my + mh + 22
            local idx = 0
            for j = 1, nShow do
                local r = res[j]
                local at
                if r.from == "slot" then
                    at = P.reel[j] and P.reel[j].stop or S.slotEnd
                else
                    at = P.addedAt[j] or S.coins
                end
                if t >= at then
                    idx = idx + 1
                    if idx <= perRow * 2 then
                        local row = floor((idx - 1) / perRow)
                        local colI = (idx - 1) % perRow
                        local cx = VW / 2 - (min(nShow, perRow) - 1) * gap / 2 + colI * gap
                        local cy = rowY + row * (gap + 4)
                        local sc = pop(t - at)
                        local removed = P.removedAt[j] and t >= P.removedAt[j]
                        local starNow = (P.starAt[j] and t >= P.starAt[j]) and r.star or 1
                        nvgSave(nvg); nvgTranslate(nvg, cx, cy); nvgScale(nvg, sc, sc)
                        token(nvg, r.unit, r.suit, starNow, 0, 0, rr, removed and 0.3 or 1, (r.from ~= "slot" and t - at < 0.5) and PAL.luck or nil)
                        if removed then
                            nvgBeginPath(nvg); nvgMoveTo(nvg, -rr, -rr); nvgLineTo(nvg, rr, rr)
                            nvgStrokeColor(nvg, col(PAL.bad)); nvgStrokeWidth(nvg, 2.5); nvgStroke(nvg)
                        end
                        nvgRestore(nvg)
                    end
                end
            end
            if idx > perRow * 2 then
                local more = idx - perRow * 2
                P.moreText[more] = P.moreText[more] or ("+" .. more)   -- 每个数字只生成一次
                label(nvg, VW - 18, rowY + gap + 4, P.moreText[more], 12, PAL.luck, 1, NVG_ALIGN_RIGHT)
            end
        end
    end

    ---------------- ④ 硬币 ----------------
    local cyy = SEC.coins[1]
    if #out.coinOrder > 0 and t >= S.coins - 0.1 then
        sectionTitle(nvg, cyy + 4, "④ 硬币加成", min(1, (t - S.coins + 0.1) / 0.2))
        local n = #out.coinOrder
        local slotW = min(84, (VW - 30) / n)
        local x0 = VW / 2 - (n - 1) * slotW / 2
        for k, cv in ipairs(P.coins) do
            local sc = pop(t - cv.at)
            if sc > 0 then
                local cx, cy = x0 + (k - 1) * slotW, cyy + 30
                nvgSave(nvg); nvgTranslate(nvg, cx, cy); nvgScale(nvg, sc, sc)
                if not Assets.Draw(nvg, cv.key, -14, -14, 28, 28, 1) then
                    Art.DrawIcon(nvg, cv.icon, 0, 0, 14, cv.c.heads and 1 or 0.6)
                end
                local tc = cv.good == false and PAL.bad or (cv.good and PAL.luck or PAL.textDim)
                label(nvg, 0, 22, cv.text, 11, tc, 1, NVG_ALIGN_CENTER)
                label(nvg, 0, -20, cv.c.heads and "正" or "反", 9, PAL.textDim, 1, NVG_ALIGN_CENTER)
                nvgRestore(nvg)
            end
        end
    end

    ---------------- ⑤ 召唤 ----------------
    local fsc = pop(t - S.summon)
    if fsc > 0 then
        Art.Banner(nvg, VW / 2, SEC.slot[1] + 58, P.legion and 220 or 190, 40, P.finalText,
            (out.total > 0 or #(out.fields or {}) > 0) and PAL.luck or PAL.textDim, fsc * (P.legion and 1.12 or 1), 1)
    end

    nvgRestore(nvg)
end

return RevealView
