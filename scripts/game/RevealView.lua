-- RevealView.lua
-- 每把结算弹窗（一体木雕祭台）：覆盖在战场区域上，牌桌留在下面可见。按 Game.reveal 时间轴逐步演出：
--   ① 卡池：羊皮纸左侧扑克风半身像牌依次翻出
--   ② 骰子：右侧骰子亮起 → 组合月桂徽章 → 底部算式（保底 1 + 骰子加成 = 抽 ×N）
--   ③ 幸运召唤：金色三窗老虎机滚轮滚动，中心亮起并带底边金星，落子进 2×6 召唤结果木托盘
--   ④ 幸运金币加成：下方木架翻出金币与加成胶囊，托盘里新增 / 划掉 / 升星
--   ⑤ 红色绶带「召唤 ×N！」后淡出，弹窗消失后棋子逐张落地（带召唤特效）
-- 点击任意处跳过（直接到 ⑤）。所有文字在结算开始时生成一次，Render 里不拼字符串。

local UI = require("urhox-libs/UI")
local Config = require("game/Config")
local Art = require("game/Art")
local Assets = require("game/Assets")
local Game = require("game/Game")

local RevealView = UI.Widget:Extend("RevealView")
local PAL = Config.PAL
local col = Art.col
local min, max, floor, sin = math.min, math.max, math.floor, math.sin

-- 逻辑画布与一体祭台基准（rv_altar.png = 760×1081）
local VW, VH = 360, 468
local ALTAR = { x = 18, y = 0, w = 324, h = 461 }
local function AX(u) return ALTAR.x + ALTAR.w * u end
local function AY(v) return ALTAR.y + ALTAR.h * v end

-- 实测像素对齐坐标（来自 v7_debug_altar_grid.png + v7_meta.json）
local L = {
    title    = { cx = AX(0.50), cy = AY(0.064) },
    poolRib  = { cx = AX(0.215), cy = AY(0.143) },
    diceRib  = { cx = AX(0.790), cy = AY(0.142) },
    pool     = { x0 = AX(0.095), x1 = AX(0.625), cy = AY(0.222), h = 50 },
    diceBox  = { x = AX(0.660), y = AY(0.165), w = ALTAR.w * 0.250, h = ALTAR.h * 0.114 },
    badge    = { cx = AX(0.785), cy = AY(0.259) },
    formula  = { cy = AY(0.299), maxW = ALTAR.w * 0.80 },
    slotRib  = { cx = AX(0.50), cy = AY(0.351) },
    slotWin  = {
        { 0.1724, 0.3959, 0.2026, 0.1526 },
        { 0.3987, 0.3959, 0.2013, 0.1526 },
        { 0.6237, 0.3959, 0.2013, 0.1536 },
    },
    resRib   = { cx = AX(0.50), cy = AY(0.591) },
    res      = { perRow = 6, cell = 33, gap = 5, row1 = AY(0.658), row2 = AY(0.742) },
    coinRib  = { cx = AX(0.50), cy = AY(0.818) },
    coins    = { x0 = AX(0.105), x1 = AX(0.705), cy = AY(0.888), pillX = AX(0.805), pillW = ALTAR.w * 0.175 },
    skip     = { cx = 180, cy = 456, w = 132, h = 24 },
    banner   = { cx = 180, cy = AY(0.472), w = 304 },
}

function RevealView:Init(props)
    props = props or {}
    UI.Widget.Init(self, props)
    self.prepFor = nil
    self.prep = nil
    self.inspectInfo = nil
    self.hits = {
        confirm = { x = 86, y = 434, w = 188, h = 32 },
        items = {},
        nItems = 0,
    }
end

local function pushHit(hits, x, y, w, h, info)
    if not info then return end
    local idx = hits.nItems + 1
    hits.nItems = idx
    local slot = hits.items[idx]
    if not slot then
        slot = {}
        hits.items[idx] = slot
    end
    slot.x, slot.y, slot.w, slot.h, slot.info = x, y, w, h, info
end

local function wrapLines(str, maxChars)
    if not str or str == "" then return {} end
    local lines, cur, cnt = {}, {}, 0
    for _, cp in utf8.codes(str) do
        local ch = utf8.char(cp)
        local w = (cp < 128) and 0.55 or 1.0
        if cnt + w > maxChars and #cur > 0 then
            lines[#lines + 1] = table.concat(cur)
            cur, cnt = { ch }, w
        else
            cur[#cur + 1] = ch
            cnt = cnt + w
        end
    end
    if #cur > 0 then lines[#lines + 1] = table.concat(cur) end
    return lines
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
    local P = {
        addedAt = {}, removedAt = {}, starAt = {}, coins = {}, moreText = {},
        cardInfo = {}, dieInfo = {}, resInfo = {}, coinInfo = {},
    }
    local badgeTxt = "无骰子"
    if #out.dice == 0 then
        P.formulaLeft = "无骰子保底 ="
    else
        local parts = { "骰点 " .. tostring(out.diePips or out.draws or 1) }
        if (out.dieExtraDraws or 0) > 0 then
            parts[#parts + 1] = "骰效 +" .. out.dieExtraDraws
        end
        if out.dieFxText then
            badgeTxt = out.dieFxText
        else
            local d1 = out.dice[1]
            local dt = d1 and Config.DICE_TYPES[d1.type or "normal"]
            badgeTxt = (dt and dt.name or "普通骰") .. " · " .. tostring(d1 and d1.value or out.draws) .. "点"
        end
        P.formulaLeft = table.concat(parts, " + ") .. " ="
    end
    P.formulaW = utf8Width(P.formulaLeft, 12.5) * 0.90
    P.combo = { text = badgeTxt, at = S.lines, key = "die" }
    P.totalText = "抽 ×" .. (#out.pool > 0 and out.draws or 0)
    P.noPool = #out.pool == 0
    local nFields = #(out.fields or {})
    P.noPoolText = nFields > 0 and "无兵种卡 · 已部署地形/机关" or "没抓到兵种牌 · 本把无法召唤"
    if out.total > 0 and nFields > 0 then
        P.finalText = string.format("召唤 ×%d · 地形×%d", out.total, nFields)
    elseif out.total > 0 then
        P.finalText = "召唤 ×" .. out.total .. "！"
    elseif nFields > 0 then
        P.finalText = "部署 " .. nFields .. " 处地形！"
    else
        P.finalText = "本把没有召唤"
    end
    if out.total > 0 and nFields > 0 then
        P.confirmBtnText = string.format("立即召唤 ×%d · 地形", out.total)
    elseif out.total > 0 then
        P.confirmBtnText = "立即召唤 ×" .. out.total
    elseif nFields > 0 then
        P.confirmBtnText = "确认部署地形"
    else
        P.confirmBtnText = "确认继续"
    end
    P.legion = out.total >= 8

    -- 预生成可点击查看的详情文本（渲染零分配）
    local nPool, nFieldC = #out.pool, #(out.fieldCards or {})
    for i = 1, nPool do
        local tk = out.pool[i]
        local u = Config.UNITS[tk.unit]
        local sd = Config.SUITS[tk.suit or "S"]
        local desc = (u and u.counterTag or "") .. (u and u.weaknessTag and ("｜弱点：" .. u.weaknessTag) or "")
        P.cardInfo[i] = {
            title = (u and u.name or tk.unit) .. " · " .. (sd and sd.name or ""),
            tag = (u and u.role or "英雄") .. (tk.wild and " · 万能签" or ""),
            lines = wrapLines((sd and sd.desc or "") .. "。" .. desc, 23),
        }
    end
    for i = 1, nFieldC do
        local fc = out.fieldCards[i]
        local fd = Config.FIELDS[fc.fieldType]
        P.cardInfo[nPool + i] = {
            title = fd and fd.name or fc.fieldType,
            tag = "地形/机关",
            lines = wrapLines(fd and fd.desc or "战场地形生效", 23),
        }
    end
    for i = 1, #out.curseIdx do
        P.cardInfo[nPool + nFieldC + i] = {
            title = "骷髅诅咒",
            tag = "厄运牌",
            lines = wrapLines("抓到无法召唤且令城墙 -1，可在备战阶段花金币净化。", 23),
        }
    end
    for i, d in ipairs(out.dice) do
        local dt = Config.DICE_TYPES[d.type or "normal"]
        P.dieInfo[i] = {
            title = dt and dt.name or "骰子",
            tag = tostring(d.value) .. " 点",
            lines = wrapLines(dt and dt.desc or "掷出几点就抽几次召唤几名英雄", 23),
        }
    end
    for j, r in ipairs(out.results or {}) do
        local u = Config.UNITS[r.unit]
        local sd = Config.SUITS[r.suit or "S"]
        local st = Config.HeroStarStats and Config.HeroStarStats(r.unit, r.star or 1)
        local statTxt = st and string.format("生命 %d / 攻击 %d。", st.hp, st.atk) or ""
        P.resInfo[j] = {
            title = (u and u.name or r.unit) .. " · " .. tostring(r.star or 1) .. "★",
            tag = (sd and sd.name or "") .. " · " .. (u and u.role or ""),
            lines = wrapLines(statTxt .. (u and u.counterTag or u and u.desc or ""), 23),
        }
    end
    for k, c in ipairs(out.coinOrder or {}) do
        local cd = Config.COINS[c.coinType]
        local sideTxt = c.heads and "【本次正面】" or "【本次反面】"
        local body = sideTxt .. "正面：" .. (cd and cd.heads or "无") .. "；反面：" .. (cd and cd.tails or "无")
        P.coinInfo[k] = {
            title = cd and cd.name or c.coinType,
            tag = c.text or "",
            lines = wrapLines(body, 23),
        }
    end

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

    local goodCnt, starUp = 0, 0
    for k, c in ipairs(out.coinOrder) do
        if c.good then goodCnt = goodCnt + 1 end
        if c.op == "crown" and #c.changed > 0 then starUp = starUp + #c.changed end
        P.coins[k] = {
            c = c, at = S.coinAt[k], text = c.text, good = c.good,
            key = "coin_" .. c.coinType .. (c.heads and "_h" or "_t"), icon = "coin_" .. c.coinType,
        }
        for _, j in ipairs(c.changed) do
            if c.op == "half" then P.removedAt[j] = S.coinAt[k]
            elseif c.op == "crown" then P.starAt[j] = S.coinAt[k]
            else P.addedAt[j] = S.coinAt[k] end
        end
    end
    local deltaSummon = out.total - #out.slots
    if starUp > 0 then
        P.coinSummary = "升星×" .. starUp
    elseif deltaSummon > 0 then
        P.coinSummary = "多抽+" .. deltaSummon
    elseif deltaSummon < 0 then
        P.coinSummary = tostring(deltaSummon)
    elseif goodCnt > 0 then
        P.coinSummary = "加成×" .. goodCnt
    elseif #out.coinOrder > 0 then
        P.coinSummary = "生效" .. #out.coinOrder
    else
        P.coinSummary = "+0"
    end

    P.cardAt, P.dieAt = {}, {}
    local nc = #out.pool + #(out.fieldCards or {}) + #out.curseIdx
    for i = 1, nc do P.cardAt[i] = S.cards + Game.REVEAL.cardStep * (i - 1) end
    for i = 1, #out.dice do P.dieAt[i] = S.dice + Game.REVEAL.dieStep * (i - 1) end
    return P
end

---------------------------------------------------------------------------
-- 绘制小部件
---------------------------------------------------------------------------
local function pop(t)          -- 0→1.14→1 弹出缩放
    if t <= 0 then return 0 end
    if t < 0.14 then return t / 0.14 * 1.14 end
    if t < 0.26 then return 1.14 - (t - 0.14) / 0.12 * 0.14 end
    return 1
end

local function label(nvg, x, y, text, size, c, a, align)
    nvgFontFace(nvg, Art.FONT_BOLD)
    nvgFontSize(nvg, size)
    nvgTextAlign(nvg, (align or NVG_ALIGN_LEFT) + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, col(c, a))
    nvgText(nvg, x, y, text)
end

local INK_BROWN = { 82, 42, 18, 255 }
local GOLD_TEXT = { 255, 220, 102, 255 }
local RIBBON_INK = { 96, 14, 14, 255 }
local CONFIRM_TEXT_COL = { 255, 232, 124, 255 }
local CONFIRM_STROKE_COL = { 62, 24, 6, 255 }
local SLICE_BTN = { 26, 66, 26, 66 }
local SLICE_BTN_DST = { 7, 16, 7, 16 }
local SLICE_PANEL = { 64, 64, 64, 64 }
local SLICE_PANEL_DST = { 18, 18, 18, 18 }
local TIP_HINT_COL = { 244, 216, 158, 255 }
local TIP_HINT_STROKE = { 34, 16, 6, 235 }

local function inRect(r, x, y)
    return r and x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h
end

--- 结算界面点击处理：演播中点任意处直达总览；等待确认时仅点「立即召唤」触发召唤，点卡牌/骰子/硬币查看详情
function RevealView:HandleClick(e)
    if Game.resolveT < 0 or not Game.reveal then return end
    if Game.resolveT < Game.reveal.summon then
        self.inspectInfo = nil
        Game.SkipReveal()
        return
    end
    if not Game.IsWaitingRevealConfirm() then return end
    if not e or not e.x or not e.y then
        self.inspectInfo = nil
        Game.ConfirmReveal()
        return
    end
    local anchor = self.props.anchor and self.props.anchor()
    if not anchor then return end
    local l = anchor:GetAbsoluteLayout()
    if l.w <= 0 or l.h <= 0 then return end
    local s = min(l.w / VW, l.h / VH)
    local ox = l.x + (l.w - VW * s) / 2
    local oy = l.y + (l.h - VH * s) / 2
    local vx, vy = (e.x - ox) / s, (e.y - oy) / s

    if inRect(self.hits.confirm, vx, vy) then
        self.inspectInfo = nil
        Game.ConfirmReveal()
        return
    end
    for i = self.hits.nItems, 1, -1 do
        local h = self.hits.items[i]
        if inRect(h, vx, vy) then
            if self.inspectInfo == h.info then
                self.inspectInfo = nil
            else
                self.inspectInfo = h.info
            end
            Game.Emit("click")
            return
        end
    end
    if self.inspectInfo then
        self.inspectInfo = nil
        Game.Emit("click")
    end
end

local function imgW(nvg, key, cx, cy, w, a)
    local iw, ih = Assets.GetSize(nvg, key)
    if iw <= 0 then return nil end
    local h = w * ih / iw
    Assets.Draw(nvg, key, cx - w / 2, cy - h / 2, w, h, a or 1)
    return h
end

--- 半身像（铺满窗口底部对齐），缺图时画程序徽记
local function portrait(nvg, unit, x, y, w, h, a, r, star)
    local fc = Config.FACES[unit] and Config.FACES[unit].color or PAL.brass
    nvgBeginPath(nvg); nvgRoundedRect(nvg, x, y, w, h, r)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, x, y, x, y + h, Art.mixWhite(fc, 0.22, a), col(fc, a, 0.48)))
    nvgFill(nvg)
    nvgBeginPath(nvg); nvgRoundedRect(nvg, x, y, w, h, r)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, x + w * 0.5, y + h * 0.45, w * 0.08, max(w, h) * 0.72, nvgRGBA(255, 250, 232, floor(95 * a)), nvgRGBA(0, 0, 0, 0)))
    nvgFill(nvg)
    local key = "unit_" .. tostring(unit or "sword")
    if (star or 1) >= 3 and Assets.Path(key .. "_awaken") then key = key .. "_awaken" end
    local sz = max(w, h) * 1.02
    nvgSave(nvg)
    ;(nvgIntersectScissor or nvgScissor)(nvg, x, y, w, h)
    if not Assets.Draw(nvg, key, x + (w - sz) / 2, y + h - sz + sz * 0.02, sz, sz, a) then
        Art.DrawFace(nvg, unit, x + w / 2, y + h / 2, min(w, h) * 0.3, a)
    end
    nvgRestore(nvg)
end

--- 卡池里的英雄牌：仿参考图扑克白边 + 左上角花色 + 半身像铺满 + 金框
local function heroCard(nvg, tk, cx, cy, w, h, a, glow)
    if glow then
        nvgBeginPath(nvg); nvgRoundedRect(nvg, cx - w / 2 - 3, cy - h / 2 - 3, w + 6, h + 6, 7)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, cx, cy, min(w, h) * 0.4, max(w, h) * 0.72, col(PAL.luck, 0.7 * a), col(PAL.luck, 0)))
        nvgFill(nvg)
    end
    nvgBeginPath(nvg); nvgRoundedRect(nvg, cx - w / 2, cy - h / 2, w, h, 4.5)
    nvgFillColor(nvg, col(PAL.ivory, a)); nvgFill(nvg)
    portrait(nvg, tk.unit, cx - w / 2 + 2.2, cy - h / 2 + 2.2, w - 4.4, h - 4.4, a, 3.2, 1)
    nvgBeginPath(nvg); nvgRoundedRect(nvg, cx - w / 2, cy - h / 2, w, h, 4.5)
    nvgStrokeColor(nvg, col(PAL.brassDark, a)); nvgStrokeWidth(nvg, 1.4); nvgStroke(nvg)
    if tk.suit then
        local sx, sy = cx - w / 2 + 7.2, cy - h / 2 + 7.5
        nvgBeginPath(nvg); nvgCircle(nvg, sx, sy, 5.2)
        nvgFillColor(nvg, col(PAL.ivory, 0.94 * a)); nvgFill(nvg)
        Art.Suit(nvg, tk.suit, sx, sy, 4.1, a)
    end
end

--- 结果托盘里的头像格：职业衬底 + 半身像 + 镂空金框罩面 + 底边金星
local function resultCell(nvg, r, star, cx, cy, size, a, glow, removed)
    if glow then
        nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, size * 0.85)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, cx, cy, size * 0.3, size * 0.85, col(PAL.luck, 0.6 * a), col(PAL.luck, 0)))
        nvgFill(nvg)
    end
    local inner = size * 0.84
    portrait(nvg, r.unit, cx - inner / 2, cy - inner / 2, inner, inner, removed and 0.32 * a or a, 3, star)
    if not Assets.Draw(nvg, "rv_cell_frame", cx - size / 2, cy - size / 2, size, size, a) then
        nvgBeginPath(nvg); nvgRoundedRect(nvg, cx - size / 2, cy - size / 2, size, size, 4)
        nvgStrokeColor(nvg, col(PAL.brass, a)); nvgStrokeWidth(nvg, 2.2); nvgStroke(nvg)
    end
    if star and star > 0 then
        Art.DrawStars(nvg, star, cx, cy + size * 0.44, size * 0.138, a, false)
    end
    if removed then
        nvgBeginPath(nvg); nvgMoveTo(nvg, cx - size * 0.38, cy - size * 0.38); nvgLineTo(nvg, cx + size * 0.38, cy + size * 0.38)
        nvgStrokeColor(nvg, col(PAL.bad, a)); nvgStrokeWidth(nvg, 2.4); nvgStroke(nvg)
    end
end

local function easeOutCubic(k) k = 1 - k; return 1 - k * k * k end

---------------------------------------------------------------------------
-- 渲染（五层合成，零浮动断层）
---------------------------------------------------------------------------
function RevealView:Render(nvg)
    local out, S = Game.outcome, Game.reveal
    if not out or not S or Game.resolveT < 0 then return end
    if self.prepFor ~= out then
        self.prep = prepare(out, S)
        self.prepFor = out
        self.inspectInfo = nil
    end
    self.hits.nItems = 0
    local P = self.prep
    local t = Game.resolveT
    local anchor = self.props.anchor and self.props.anchor()
    if not anchor then return end
    local l = anchor:GetAbsoluteLayout()
    if l.w <= 0 or l.h <= 0 then return end

    local fade = min(1, t / 0.2)
    if Game.revealConfirmed and t > S.close - 0.38 then fade = max(0, (S.close - t) / 0.38) end
    if fade <= 0 then return end

    nvgSave(nvg)
    nvgScissor(nvg, l.x, l.y, l.w, l.h)
    nvgGlobalAlpha(nvg, fade)
    nvgBeginPath(nvg); nvgRect(nvg, l.x, l.y, l.w, l.h)
    nvgFillColor(nvg, nvgRGBA(12, 7, 18, 165)); nvgFill(nvg)

    local s = min(l.w / VW, l.h / VH)
    nvgTranslate(nvg, l.x + (l.w - VW * s) / 2, l.y + (l.h - VH * s) / 2)
    nvgScale(nvg, s, s)

    -- 祭台背后暖烛光晕
    nvgBeginPath(nvg); nvgCircle(nvg, 180, 220, 210)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, 180, 220, 60, 210, nvgRGBA(255, 190, 90, 52), nvgRGBA(0, 0, 0, 0)))
    nvgFill(nvg)

    ---------------- 层 2：老虎机滚轮内芯（垫在一体祭台镂空窗后面） ----------------
    local slotA = (t >= S.slot - 0.25) and min(1, (t - S.slot + 0.25) / 0.2) or 0.45
    local pos, spinning = 0, false
    for _, rr in ipairs(P.reel) do
        if t >= rr.start then
            if t >= rr.stop then pos = rr.p1
            else
                pos = rr.p0 + (rr.p1 - rr.p0) * easeOutCubic((t - rr.start) / (rr.stop - rr.start))
                spinning = true
            end
        end
    end
    local wins = {}
    for i, w in ipairs(L.slotWin) do
        wins[i] = { x = AX(w[1]), y = AY(w[2]), w = ALTAR.w * w[3], h = ALTAR.h * w[4] }
    end
    local pitch = (wins[3].x + wins[3].w / 2) - (wins[2].x + wins[2].w / 2)
    local isc = nvgIntersectScissor or nvgScissor
    for i, wr in ipairs(wins) do
        nvgBeginPath(nvg); nvgRect(nvg, wr.x - 1, wr.y - 1, wr.w + 2, wr.h + 2)
        nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, wr.y, 0, wr.y + wr.h, nvgRGBA(255, 248, 226, 255), nvgRGBA(218, 192, 148, 255)))
        nvgFill(nvg)
        if not P.noPool then
            nvgSave(nvg)
            isc(nvg, wr.x, wr.y, wr.w, wr.h)
            local base = floor(pos)
            local frac = pos - base
            local centerX = wins[2].x + wins[2].w / 2
            local pw, ph = wr.w * 0.90, wr.h * 0.90
            for j = -3, 3 do
                local ti = ((base + j) % P.n) + 1
                local tk = out.pool[ti]
                local cx = centerX + (j - frac) * pitch
                if cx > wr.x - pw and cx < wr.x + wr.w + pw then
                    local dim = (i == 2) and 1 or 0.52
                    portrait(nvg, tk.unit, cx - pw / 2, wr.y + (wr.h - ph) / 2, pw, ph, slotA * dim, 3, 1)
                    if tk.suit then
                        local sx, sy = cx - pw / 2 + 6, wr.y + (wr.h - ph) / 2 + 6
                        nvgBeginPath(nvg); nvgCircle(nvg, sx, sy, 4.2)
                        nvgFillColor(nvg, col(PAL.ivory, 0.9 * slotA * dim)); nvgFill(nvg)
                        Art.Suit(nvg, tk.suit, sx, sy, 3.2, slotA * dim)
                    end
                end
            end
            -- 滚筒上下微弧暗影，强化圆柱立体感
            nvgBeginPath(nvg); nvgRect(nvg, wr.x, wr.y, wr.w, wr.h * 0.18)
            nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, wr.y, 0, wr.y + wr.h * 0.18, nvgRGBA(50, 24, 8, 95), nvgRGBA(0, 0, 0, 0)))
            nvgFill(nvg)
            nvgBeginPath(nvg); nvgRect(nvg, wr.x, wr.y + wr.h * 0.80, wr.w, wr.h * 0.20)
            nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, wr.y + wr.h * 0.80, 0, wr.y + wr.h, nvgRGBA(0, 0, 0, 0), nvgRGBA(50, 24, 8, 105)))
            nvgFill(nvg)
            if spinning then
                nvgBeginPath(nvg); nvgRect(nvg, wr.x, wr.y, wr.w, wr.h)
                nvgFillColor(nvg, nvgRGBA(255, 250, 232, 65)); nvgFill(nvg)
            elseif t < S.slot then
                nvgBeginPath(nvg); nvgRect(nvg, wr.x, wr.y, wr.w, wr.h)
                nvgFillColor(nvg, nvgRGBA(20, 12, 8, 70)); nvgFill(nvg)
            end
            nvgRestore(nvg)
        end
    end

    ---------------- 层 3：一体木雕祭台主体 ----------------
    if not Assets.Draw(nvg, "rv_altar", ALTAR.x, ALTAR.y, ALTAR.w, ALTAR.h, 1) then
        nvgBeginPath(nvg); nvgRoundedRect(nvg, ALTAR.x, ALTAR.y + 8, ALTAR.w, ALTAR.h - 16, 12)
        nvgFillColor(nvg, col(PAL.woodDark)); nvgFill(nvg)
        nvgStrokeColor(nvg, col(PAL.brass)); nvgStrokeWidth(nvg, 3); nvgStroke(nvg)
    end

    -- 中窗停稳高亮金边 + 底边亮星
    if P.noPool then
        Art.Text(nvg, wins[2].x + wins[2].w / 2, wins[2].y + wins[2].h / 2, "无牌", 14, PAL.bad, 1)
    elseif not spinning and t >= S.slot then
        local w2 = wins[2]
        local pulse = 0.65 + 0.35 * sin(Game.clock * 10)
        nvgBeginPath(nvg); nvgRoundedRect(nvg, w2.x - 1, w2.y - 1, w2.w + 2, w2.h + 2, 3)
        nvgStrokeColor(nvg, col(PAL.luck, pulse)); nvgStrokeWidth(nvg, 2.2); nvgStroke(nvg)
        Art.DrawStars(nvg, 1, w2.x + w2.w / 2, w2.y + w2.h - 6.5, 4.8, slotA, false)
    end

    ---------------- 层 4：祭台内各区文字、卡牌、骰子、托盘与金币 ----------------
    Art.Text(nvg, L.title.cx, L.title.cy, "本把结算", 16.5, GOLD_TEXT, 1, { 68, 28, 8, 255 })
    if Game.lucky then
        nvgBeginPath(nvg); nvgRoundedRect(nvg, 14, L.title.cy - 10, 46, 20, 10)
        nvgFillColor(nvg, nvgRGBA(74, 40, 22, 235)); nvgFill(nvg)
        nvgStrokeColor(nvg, col(PAL.brass)); nvgStrokeWidth(nvg, 1.2); nvgStroke(nvg)
        label(nvg, 37, L.title.cy, "转运！", 10.5, PAL.luck, 1, NVG_ALIGN_CENTER)
    end

    -- ① 卡池标题与牌列
    Art.Text(nvg, L.poolRib.cx, L.poolRib.cy, "① 牌定卡池", 8.4, PAL.ivory, min(1, t / 0.2), RIBBON_INK)
    local nPool = #out.pool
    local nFieldC = #(out.fieldCards or {})
    local nCards = nPool + nFieldC + #out.curseIdx
    local po = L.pool
    if nCards == 0 then
        label(nvg, (po.x0 + po.x1) / 2, po.cy, "没抓到牌", 13, PAL.bad, min(1, t / 0.3), NVG_ALIGN_CENTER)
    else
        local avail = po.x1 - po.x0
        local cw = min(37, avail / nCards - 3.5)
        local ch = min(po.h, cw * 1.35)
        local gap = cw + 3.5
        local x0 = (po.x0 + po.x1) / 2 - (nCards - 1) * gap / 2
        for i = 1, nCards do
            local at = P.cardAt[i]
            local sc = pop(t - at)
            if sc > 0 then
                local cx = x0 + (i - 1) * gap
                pushHit(self.hits, cx - cw / 2 - 2, po.cy - ch / 2 - 2, cw + 4, ch + 4, P.cardInfo[i])
                nvgSave(nvg); nvgTranslate(nvg, cx, po.cy); nvgScale(nvg, sc, sc)
                if i <= nPool then
                    local tk = out.pool[i]
                    heroCard(nvg, tk, 0, 0, cw, ch, 1, t - at < 0.6)
                    if tk.wild then Art.Text(nvg, 0, ch / 2 + 3, "万能", 8.5, PAL.luck, 1) end
                elseif i <= nPool + nFieldC then
                    local fc = out.fieldCards[i - nPool]
                    local fcol = Config.FACES[fc.fieldType] and Config.FACES[fc.fieldType].color or PAL.luck
                    nvgBeginPath(nvg); nvgRoundedRect(nvg, -cw / 2, -ch / 2, cw, ch, 4.5)
                    nvgFillColor(nvg, col(fcol, 1, 0.45)); nvgFill(nvg)
                    nvgStrokeColor(nvg, col(PAL.brass)); nvgStrokeWidth(nvg, 1.4); nvgStroke(nvg)
                    Art.DrawIcon(nvg, fc.fieldType, 0, -3, cw * 0.38, 1)
                    local fd = Config.FIELDS[fc.fieldType]
                    Art.Text(nvg, 0, ch / 2 - 7, fd and fd.label or "地", 8.5, PAL.ivory, 1)
                else
                    nvgBeginPath(nvg); nvgRoundedRect(nvg, -cw / 2, -ch / 2, cw, ch, 4.5)
                    nvgFillColor(nvg, col(PAL.doomDark)); nvgFill(nvg)
                    nvgStrokeColor(nvg, col(PAL.bad)); nvgStrokeWidth(nvg, 1.4); nvgStroke(nvg)
                    Art.DrawIcon(nvg, "skull", 0, -3, cw * 0.36, 1)
                    Art.Text(nvg, 0, ch / 2 - 7, "城墙-1", 7.5, PAL.bad, 1)
                end
                nvgRestore(nvg)
            end
        end
    end

    -- ② 骰子区
    local diceA = (t >= S.dice - 0.1) and min(1, (t - S.dice + 0.1) / 0.2) or 0
    Art.Text(nvg, L.diceRib.cx, L.diceRib.cy, "② 骰点数", 9.5, PAL.ivory, max(0.4, diceA), RIBBON_INK)
    local db = L.diceBox
    if diceA > 0 then
        local nd = #out.dice
        if nd == 0 then
            label(nvg, db.x + db.w / 2, db.y + 18, "没抓到骰子", 10, INK_BROWN, diceA, NVG_ALIGN_CENTER)
        else
            local perRow = nd <= 3 and nd or 3
            local size = nd <= 3 and 24 or 18
            local gap = size + 4
            for i, d in ipairs(out.dice) do
                local sc = pop(t - P.dieAt[i])
                if sc > 0 then
                    local row = floor((i - 1) / perRow)
                    local inRow = min(perRow, nd - row * perRow)
                    local ci = (i - 1) % perRow
                    local cx = db.x + db.w / 2 - (inRow - 1) * gap / 2 + ci * gap
                    local cy = db.y + (nd <= 3 and 16 or 11) + row * (size + 3)
                    pushHit(self.hits, cx - size / 2 - 4, cy - size / 2 - 4, size + 8, size + 8, P.dieInfo[i])
                    nvgSave(nvg); nvgTranslate(nvg, cx, cy); nvgScale(nvg, sc, sc)
                    Art.MiniDie(nvg, 0, 0, size, d.value, 0)
                    if d.curse then
                        nvgBeginPath(nvg); nvgRoundedRect(nvg, -size / 2, -size / 2, size, size, size * 0.2)
                        nvgFillColor(nvg, col(PAL.doom, 0.55)); nvgFill(nvg)
                    elseif Config.DICE_TYPES[d.type] and Config.DICE_TYPES[d.type].goldPips then
                        nvgBeginPath(nvg); nvgRoundedRect(nvg, -size / 2, -size / 2, size, size, size * 0.2)
                        nvgStrokeColor(nvg, col(PAL.luck)); nvgStrokeWidth(nvg, 1.8); nvgStroke(nvg)
                    end
                    nvgRestore(nvg)
                end
            end
        end
        local bsc = pop(t - P.combo.at)
        if bsc > 0 then
            nvgSave(nvg); nvgTranslate(nvg, L.badge.cx, L.badge.cy); nvgScale(nvg, bsc, bsc)
            if not imgW(nvg, "rv_badge", 0, 0, 74, 1) then
                nvgBeginPath(nvg); nvgRoundedRect(nvg, -34, -10, 68, 20, 8)
                nvgFillColor(nvg, col({ 86, 50, 28, 255 })); nvgFill(nvg)
            end
            label(nvg, 0, -0.5, P.combo.text, 9.5, GOLD_TEXT, 1, NVG_ALIGN_CENTER)
            nvgRestore(nvg)
        end
    end

    -- 羊皮纸底部算式（清晰居中于卡池与骰子徽章正下方，绝无重叠）
    if t >= S.lines - 0.1 then
        local fm = L.formula
        local totalBox = 48
        local rowW = P.formulaW + totalBox + 8
        local k = min(1, fm.maxW / rowW)
        local leftA = min(1, (t - S.lines + 0.1) / 0.2)
        nvgSave(nvg)
        nvgTranslate(nvg, VW / 2, fm.cy); nvgScale(nvg, k, k)
        local lx = -rowW / 2
        label(nvg, lx, 0, P.formulaLeft, 12.5, INK_BROWN, leftA, NVG_ALIGN_LEFT)
        local tsc = pop(t - S.total)
        if tsc > 0 then
            local rx = lx + P.formulaW + 6 + totalBox / 2
            nvgSave(nvg); nvgTranslate(nvg, rx, -0.5); nvgScale(nvg, tsc, tsc)
            Art.Text(nvg, 0, 0, P.totalText, 15.5, { 255, 208, 44, 255 }, 1, { 72, 26, 4, 255 })
            nvgRestore(nvg)
        end
        nvgRestore(nvg)
    end

    -- ③ 木雕匾额文字与 2×6 召唤结果托盘
    Art.Text(nvg, L.slotRib.cx, L.slotRib.cy, "③ 老虎机抽兵", 10.5, GOLD_TEXT, 1, { 70, 28, 8, 255 })
    Art.Text(nvg, L.resRib.cx, L.resRib.cy, "召唤结果", 10.5, GOLD_TEXT, 1, { 70, 28, 8, 255 })
    local R = L.res
    if P.noPool then
        Art.Text(nvg, VW / 2, (R.row1 + R.row2) / 2, P.noPoolText, 11.5, PAL.ivory, min(1, max(0, t - S.slot) / 0.3))
    else
        local res = out.results
        local idx = 0
        local rowW = R.perRow * R.cell + (R.perRow - 1) * R.gap
        local rx0 = VW / 2 - rowW / 2 + R.cell / 2
        for j = 1, #res do
            local r = res[j]
            local at
            if r.from == "slot" then
                at = P.reel[j] and P.reel[j].stop or S.slotEnd
            else
                at = P.addedAt[j] or S.coins
            end
            if t >= at then
                idx = idx + 1
                if idx <= R.perRow * 2 then
                    local row = floor((idx - 1) / R.perRow)
                    local ci = (idx - 1) % R.perRow
                    local cx = rx0 + ci * (R.cell + R.gap)
                    local cy = row == 0 and R.row1 or R.row2
                    local sc = pop(t - at)
                    local removed = P.removedAt[j] and t >= P.removedAt[j]
                    local starNow = (P.starAt[j] and t < P.starAt[j]) and math.max(1, (r.star or 1) - 1) or (r.star or 1)
                    pushHit(self.hits, cx - R.cell / 2, cy - R.cell / 2, R.cell, R.cell, P.resInfo[j])
                    nvgSave(nvg); nvgTranslate(nvg, cx, cy); nvgScale(nvg, sc, sc)
                    resultCell(nvg, r, starNow, 0, 0, R.cell, 1, (t - at < 0.5), removed)
                    nvgRestore(nvg)
                end
            end
        end
        if idx > R.perRow * 2 then
            local more = idx - R.perRow * 2
            P.moreText[more] = P.moreText[more] or ("+" .. more)
            Art.Text(nvg, AX(0.87), R.row2, P.moreText[more], 12, GOLD_TEXT, 1)
        end
        for e = idx + 1, R.perRow * 2 do
            local row = floor((e - 1) / R.perRow)
            local ci = (e - 1) % R.perRow
            local cx = rx0 + ci * (R.cell + R.gap)
            local cy = row == 0 and R.row1 or R.row2
            nvgBeginPath(nvg); nvgRoundedRect(nvg, cx - R.cell / 2 + 2, cy - R.cell / 2 + 2, R.cell - 4, R.cell - 4, 3.5)
            nvgFillColor(nvg, nvgRGBA(24, 12, 8, 110)); nvgFill(nvg)
            nvgStrokeColor(nvg, nvgRGBA(182, 132, 68, 95)); nvgStrokeWidth(nvg, 1); nvgStroke(nvg)
        end
    end

    -- ④ 底部幸运金币加成木架
    Art.Text(nvg, L.coinRib.cx, L.coinRib.cy, "④ 硬币修正", 10, GOLD_TEXT, 1, { 70, 28, 8, 255 })
    local co = L.coins
    if #out.coinOrder > 0 and t >= S.coins - 0.1 then
        local ca = min(1, (t - S.coins + 0.1) / 0.2)
        local n = min(5, #out.coinOrder)
        local availW = co.x1 - co.x0
        local slotW = min(44, availW / n)
        local cx0 = (co.x0 + co.x1) / 2 - (n - 1) * slotW / 2
        for k = 1, n do
            local cv = P.coins[k]
            local sc = pop(t - cv.at)
            if sc > 0 then
                local cx, cy = cx0 + (k - 1) * slotW, co.cy - 5
                pushHit(self.hits, cx - 18, cy - 16, 36, 36, P.coinInfo[k])
                nvgSave(nvg); nvgTranslate(nvg, cx, cy); nvgScale(nvg, sc, sc)
                if cv.good then
                    nvgBeginPath(nvg); nvgCircle(nvg, 0, 0, 16)
                    nvgFillPaint(nvg, nvgRadialGradient(nvg, 0, 0, 5, 16, col(PAL.luck, 0.55 * ca), col(PAL.luck, 0)))
                    nvgFill(nvg)
                end
                if not Assets.Draw(nvg, cv.key, -12, -12, 24, 24, ca) then
                    Art.DrawIcon(nvg, cv.icon, 0, 0, 11, cv.c.heads and ca or 0.6 * ca)
                end
                local tc = cv.good == false and PAL.bad or (cv.good and { 255, 236, 166, 255 } or PAL.ivory)
                Art.Text(nvg, 0, 16, cv.text, 9.2, tc, ca, { 34, 14, 6, 255 })
                nvgRestore(nvg)
            end
        end
        -- 右侧红色金边效果汇总胶囊（仿参考图 +50 胶囊）
        local px, py, pw, ph = co.pillX - co.pillW / 2, co.cy - 12, co.pillW, 24
        nvgBeginPath(nvg); nvgRoundedRect(nvg, px, py, pw, ph, 12)
        nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, py, 0, py + ph, nvgRGBA(186, 44, 38, floor(245 * ca)), nvgRGBA(122, 20, 22, floor(245 * ca))))
        nvgFill(nvg)
        nvgStrokeColor(nvg, col(PAL.brass, ca)); nvgStrokeWidth(nvg, 1.5); nvgStroke(nvg)
        Art.Text(nvg, co.pillX, co.cy, P.coinSummary, 9.5, GOLD_TEXT, ca)
    else
        label(nvg, VW / 2, co.cy, #out.coinOrder == 0 and "本把未抓到幸运硬币" or "等待硬币翻面…", 9.5, { 236, 208, 158, 205 }, 1, NVG_ALIGN_CENTER)
    end

    -- 底部动作区：演出中「点击看总览」，总览停住后统一使用「藏宝阁」风木金雕框按钮「立即召唤 ×N」
    local sk = L.skip
    local waiting = t >= S.summon and not Game.revealConfirmed
    local pulse = 0.72 + 0.28 * sin(Game.clock * (waiting and 5 or 4))
    if waiting then
        local c = self.hits.confirm
        nvgBeginPath(nvg); nvgRoundedRect(nvg, c.x - 3, c.y - 3, c.w + 6, c.h + 6, 11)
        nvgFillColor(nvg, nvgRGBA(255, 214, 78, floor(48 * pulse))); nvgFill(nvg)
        if not Assets.DrawNineSlice(nvg, "ui_btn_secondary", c.x, c.y, c.w, c.h, SLICE_BTN, SLICE_BTN_DST, 1) then
            nvgBeginPath(nvg); nvgRoundedRect(nvg, c.x, c.y, c.w, c.h, 10)
            nvgFillColor(nvg, col(PAL.woodDark)); nvgFill(nvg)
        end
        nvgBeginPath(nvg); nvgRoundedRect(nvg, c.x, c.y, c.w, c.h, 10)
        nvgStrokeColor(nvg, nvgRGBA(255, 218, 96, floor(195 + 60 * pulse))); nvgStrokeWidth(nvg, 1.4); nvgStroke(nvg)
        Art.Text(nvg, c.x + c.w / 2, c.y + c.h / 2, P.confirmBtnText, 12.2, CONFIRM_TEXT_COL, 1, CONFIRM_STROKE_COL)
    else
        if not Assets.Draw(nvg, "rv_skip", sk.cx - sk.w / 2, sk.cy - sk.h / 2, sk.w, sk.h, 1) then
            nvgBeginPath(nvg); nvgRoundedRect(nvg, sk.cx - sk.w / 2, sk.cy - sk.h / 2, sk.w, sk.h, 8)
            nvgFillColor(nvg, col(PAL.woodDark)); nvgFill(nvg)
            nvgStrokeColor(nvg, col(PAL.brass)); nvgStrokeWidth(nvg, 1.5); nvgStroke(nvg)
        end
        label(nvg, sk.cx, sk.cy, "◆ 点击看总览 ◆", 9.5, PAL.ivory, pulse, NVG_ALIGN_CENTER)
    end

    -- 浮层查看卡片（点击卡/骰/币时展示效果，绝不误触召唤）
    local info = waiting and self.inspectInfo or nil
    if info then
        local tx, ty, tw, th = 24, 276, 312, 112
        nvgBeginPath(nvg); nvgRoundedRect(nvg, tx + 2, ty + 4, tw, th, 12)
        nvgFillColor(nvg, nvgRGBA(8, 4, 12, 145)); nvgFill(nvg)
        if not Assets.DrawNineSlice(nvg, "ui_panel", tx, ty, tw, th, SLICE_PANEL, SLICE_PANEL_DST, 1) then
            nvgBeginPath(nvg); nvgRoundedRect(nvg, tx, ty, tw, th, 10)
            nvgFillColor(nvg, col(PAL.woodDark)); nvgFill(nvg)
            nvgStrokeColor(nvg, col(PAL.brass)); nvgStrokeWidth(nvg, 2); nvgStroke(nvg)
        end
        nvgBeginPath(nvg); nvgRoundedRect(nvg, tx + 10, ty + 10, tw - 20, 22, 5)
        nvgFillColor(nvg, nvgRGBA(44, 24, 12, 235)); nvgFill(nvg)
        label(nvg, tx + 16, ty + 21, info.title, 12.2, GOLD_TEXT, 1, NVG_ALIGN_LEFT)
        label(nvg, tx + tw - 16, ty + 21, info.tag or "", 10.2, PAL.good, 1, NVG_ALIGN_RIGHT)
        for li = 1, min(3, #(info.lines or {})) do
            label(nvg, tx + 16, ty + 43 + (li - 1) * 16, info.lines[li], 10.6, PAL.ivory, 1, NVG_ALIGN_LEFT)
        end
        Art.Text(nvg, tx + tw / 2, ty + th - 19, "点任意空白关闭 · 点下方「立即召唤」出战", 9.2, TIP_HINT_COL, 1, TIP_HINT_STROKE)
    end

    ---------------- 层 5：召唤庆典绶带 ----------------
    local fsc = (Game.revealConfirmed and t >= S.summon) and pop(t - S.summon) or 0
    if fsc > 0 then
        local bn = L.banner
        local bw = bn.w * (P.legion and 1.08 or 1)
        nvgSave(nvg); nvgTranslate(nvg, bn.cx, bn.cy); nvgScale(nvg, fsc, fsc)
        local bh = imgW(nvg, "rv_banner", 0, 0, bw, 1)
        if not bh then
            Art.Banner(nvg, 0, 0, bw * 0.7, 40, "", PAL.luck, 1, 1)
        end
        local good = out.total > 0 or #(out.fields or {}) > 0
        local size = utf8Width(P.finalText, 1) > 7 and 20 or 26
        Art.Text(nvg, 0, -8, P.finalText, size, good and { 255, 232, 110, 255 } or PAL.ivory, 1, { 110, 16, 10, 255 })
        nvgRestore(nvg)
    end

    nvgRestore(nvg)
end

return RevealView
