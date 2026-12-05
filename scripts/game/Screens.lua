-- Screens.lua
-- 整棵 UI 树只在 Build() 里建一次；之后只通过 Refresh()/OnState() 改属性。
-- 严格遵守：
--   · SafeAreaView nativeMenuInset = false（仅避让硬件安全区，顶栏右侧局部避让胶囊）
--   · 全套 9-slice 雕花材质框体（NineSliceFrame + Button backgroundSlice）
--   · 弹窗半透明微暗遮罩（Alpha 120），卡本体吞掉点击防误关
--   · 同弹窗/多页签尺寸恒定，固定高度详情区 + ScrollView 零抖动

local UI = require("urhox-libs/UI")
local Config = require("game/Config")
local Combo = require("game/Combo")
local Battle = require("game/Battle")
local Game = require("game/Game")
local Views = require("game/Views")
local RevealView = require("game/RevealView")
local Assets = require("game/Assets")
local Audio = require("game/Audio")
local Save = require("game/Save")
local UpdateNotes = require("data/UpdateNotes")
local RedeemCodes = require("data/RedeemCodes")
local TutorialScript = require("data/TutorialScript")
local Lineups = require("data/Lineups")

local Screens = {}
local PAL = Config.PAL
local refs = {}
local shown = {}
local OpenHeroDetail
local OpenReward, refreshShopModal, OpenShop

local OVERLAY_BG = { 16, 10, 24, 120 }
local TRANSPARENT = { 0, 0, 0, 0 }
local CAPTION_BG = { 22, 12, 8, 212 }
local BADGE_BG   = { 24, 14, 10, 224 }
local SLICE_PANEL     = { 64, 64, 64, 64 }
local SLICE_PANEL_DST = { 20, 20, 20, 20 }
local SLICE_CELL      = { 46, 46, 46, 46 }
local SLICE_CELL_DST  = { 8, 8, 8, 8 }
local SLICE_PILL      = { 24, 54, 24, 54 }
local SLICE_PILL_DST  = { 8, 18, 8, 18 }
local SLICE_PARCH     = { 28, 44, 28, 44 }
local SLICE_PARCH_DST = { 7, 12, 7, 12 }
local SLICE_BTN       = { 26, 66, 26, 66 }
local SLICE_BTN_DST   = { 8, 16, 8, 16 }
local SLICE_HUD       = { 26, 68, 26, 68 }
local SLICE_HUD_DST   = { 10, 24, 10, 24 }

local DST_BY_SRC = {
    [SLICE_PANEL] = SLICE_PANEL_DST,
    [SLICE_CELL]  = SLICE_CELL_DST,
    [SLICE_PILL]  = SLICE_PILL_DST,
    [SLICE_PARCH] = SLICE_PARCH_DST,
    [SLICE_BTN]   = SLICE_BTN_DST,
    [SLICE_HUD]   = SLICE_HUD_DST,
}

local PARCH_INK  = { 82, 42, 18, 255 }
local PARCH_DIM  = { 132, 90, 52, 255 }
local PARCH_GOOD = { 32, 134, 56, 255 }
local PARCH_BAD  = { 196, 46, 42, 255 }
local PARCH_WARN = { 176, 102, 14, 255 }

local BTN_COLORS = {
    primary   = { bg = { 92, 62, 46, 255 }, hover = { 108, 74, 56, 255 }, press = { 72, 48, 36, 255 }, fg = { 255, 224, 112, 255 }, tex = "ui_btn_secondary" },
    secondary = { bg = { 92, 62, 46, 255 }, hover = { 108, 74, 56, 255 }, press = { 72, 48, 36, 255 }, fg = { 255, 244, 220, 255 }, tex = "ui_btn_secondary" },
    green     = { bg = { 92, 62, 46, 255 }, hover = { 108, 74, 56, 255 }, press = { 72, 48, 36, 255 }, fg = { 134, 242, 152, 255 }, tex = "ui_btn_secondary" },
    danger    = { bg = { 92, 62, 46, 255 }, hover = { 108, 74, 56, 255 }, press = { 72, 48, 36, 255 }, fg = { 255, 146, 138, 255 }, tex = "ui_btn_secondary" },
    hero_cta  = { bg = { 186, 36, 34, 255 }, hover = { 208, 52, 46, 255 }, press = { 148, 26, 24, 255 }, fg = { 255, 234, 146, 255 }, tex = "ui_btn_hero_cta" },
}

local function clickSfx()
    Audio.Unlock()
    Audio.Play("click")
    Audio.Vibrate(12)
end

local function applyBtnVariant(btn, variant)
    if not btn then return end
    local c = BTN_COLORS[variant] or BTN_COLORS.secondary
    if btn._nsFrame and btn._lbl then
        btn._nsFrame.props.variant = c.tex
        btn._lbl:SetFontColor(c.fg)
        return
    end
    local texPath = Assets.Path(c.tex)
    local bg = texPath and TRANSPARENT or c.bg
    local hv = texPath and TRANSPARENT or c.hover
    local pr = texPath and TRANSPARENT or c.press
    btn.props.variant = variant == "green" and "success" or (variant == "danger" and "danger" or variant)
    btn.props.backgroundImage = texPath
    btn.props.hoverBackgroundImage = texPath
    btn.props.pressedBackgroundImage = texPath
    btn.props.disabledBackgroundImage = texPath
    btn.props.backgroundFit = texPath and "sliced" or nil
    btn.props.backgroundSlice = texPath and SLICE_BTN or nil
    btn.props.backgroundColor = bg
    btn.props.hoverBackgroundColor = hv
    btn.props.pressedBackgroundColor = pr
    btn.props.textColor = c.fg
    btn:SetStyle({
        backgroundImage = texPath,
        backgroundColor = bg,
        textColor = c.fg,
        opacity = 1.0,
    })
end

local function GameButton(opts)
    local variant = opts.variant or "secondary"
    local c = BTN_COLORS[variant] or BTN_COLORS.secondary
    local frame = Views.NineSliceFrame { variant = c.tex, slice = SLICE_BTN, dstSlice = SLICE_BTN_DST, radius = 12 }
    local lbl = UI.Label {
        text = opts.text or "", fontSize = opts.fontSize or 16, fontWeight = "bold",
        fontColor = c.fg, textAlign = "center",
        textStroke = variant == "primary" and { width = 1.5, color = "#3A1806" } or nil,
    }
    local ch = { frame }
    if opts.icon then
        ch[#ch + 1] = Views.Icon { kind = opts.icon, size = opts.iconSize or 16 }
    end
    ch[#ch + 1] = lbl
    for _, ec in ipairs(opts.children or {}) do ch[#ch + 1] = ec end
    local disabled = false
    local p = {
        fontSize = opts.fontSize or 16,
        minHeight = opts.minHeight or 44,
        height = opts.height,
        flexGrow = opts.grow or 0,
        flexBasis = opts.grow and 0 or "auto",
        flexShrink = opts.grow and 1 or 0,
        width = opts.width,
        minWidth = opts.minWidth ~= nil and opts.minWidth or (opts.grow and 0 or nil),
        alignSelf = opts.alignSelf,
        paddingHorizontal = opts.padH or 14,
        paddingVertical = opts.padV or 4,
        flexDirection = "row",
        justifyContent = "center",
        alignItems = "center",
        gap = opts.gap or 4,
        borderRadius = 12,
        borderWidth = 0,
        backgroundColor = TRANSPARENT,
        overflow = opts.overflow or "hidden",
        transition = "scale 0.1s easeOut",
        onPointerDown = function(e, w) if not disabled then w:SetStyle({ scale = 0.94 }) end end,
        onPointerUp = function(e, w) w:SetStyle({ scale = 1.0 }) end,
        onPointerLeave = function(e, w) w:SetStyle({ scale = 1.0 }) end,
        onClick = function(w, e)
            if disabled then return end
            clickSfx()
            if opts.onClick then opts.onClick(w, e) end
        end,
        children = ch,
    }
    local btn = UI.Panel(p)
    btn._nsFrame = frame
    btn._lbl = lbl
    function btn:SetText(s) lbl:SetText(tostring(s or "")) end
    function btn:SetDisabled(b)
        disabled = b and true or false
        btn:SetStyle({ opacity = disabled and 0.65 or 1.0 })
    end
    return btn
end

local function Stat(kind, label)
    return UI.Row {
        alignItems = "center", gap = 3, flexShrink = 0,
        children = { Views.Icon { kind = kind, size = 20 }, label },
    }
end

local function NumLabel(size, color)
    return UI.Label { text = "0", fontSize = size or 16, fontWeight = "bold", fontColor = color or PAL.text }
end

local function FramedBox(variant, slice, radius, style, children)
    local list = { Views.NineSliceFrame { variant = variant, slice = slice, dstSlice = DST_BY_SRC[slice], radius = radius or 12 } }
    for _, ch in ipairs(children or {}) do list[#list + 1] = ch end
    local props = {
        borderWidth = 0,
        backgroundColor = TRANSPARENT,
        children = list,
    }
    for k, v in pairs(style or {}) do props[k] = v end
    return UI.Panel(props)
end

local function CellFrame(radius)
    return Views.NineSliceFrame { variant = "ui_cell", slice = SLICE_CELL, dstSlice = SLICE_CELL_DST, radius = radius or 10 }
end

--- 带奇幻左图标或整图底纹的按钮面板（零动态分配，兼容 SetText / SetDisabled）
local function IconActionBtn(opts)
    local variant = opts.variant or "secondary"
    local c = BTN_COLORS[variant] or BTN_COLORS.secondary
    local bgNode = opts.fullImage
        and Views.ImageBackdrop { key = c.tex, fit = "contain", fallbackColor = c.bg }
        or Views.NineSliceFrame { variant = c.tex, slice = SLICE_BTN, dstSlice = SLICE_BTN_DST, radius = 12 }
    local lbl = UI.Label {
        text = opts.text or "", fontSize = opts.fontSize or 15, fontWeight = "bold",
        fontColor = opts.textColor or c.fg, textAlign = "center",
        textStroke = opts.textStroke or (variant == "hero_cta" and { width = 2, color = "#4A1208" } or nil),
    }
    local ch = { bgNode }
    if opts.icon then
        ch[#ch + 1] = Views.Icon { kind = opts.icon, size = opts.iconSize or 18 }
    end
    ch[#ch + 1] = lbl
    if opts.extra then ch[#ch + 1] = opts.extra end
    local disabled = false
    local p = {
        width = opts.width, height = opts.height or 44, minHeight = opts.minHeight,
        flexGrow = opts.grow, flexShrink = opts.grow and 1 or 0,
        alignSelf = opts.alignSelf, paddingHorizontal = opts.padH or 10,
        paddingTop = opts.padTop or opts.padV or 4,
        paddingBottom = opts.padBottom or opts.padV or 4,
        flexDirection = "row", justifyContent = "center", alignItems = "center", gap = opts.gap or 5,
        borderWidth = 0, backgroundColor = TRANSPARENT, overflow = opts.overflow or "hidden",
        transition = "scale 0.1s easeOut",
        onPointerDown = function(e, w) if not disabled then w:SetStyle({ scale = 0.94 }) end end,
        onPointerUp = function(e, w) w:SetStyle({ scale = 1.0 }) end,
        onPointerLeave = function(e, w) w:SetStyle({ scale = 1.0 }) end,
        onClick = function(w, e)
            if disabled then return end
            clickSfx()
            if opts.onClick then opts.onClick(w, e) end
        end,
        children = ch,
    }
    local btn = UI.Panel(p)
    function btn:SetText(s) lbl:SetText(tostring(s or "")) end
    function btn:SetDisabled(b)
        disabled = b and true or false
        btn:SetStyle({ opacity = disabled and 0.65 or 1.0 })
    end
    return btn
end

--- 圆形木雕金边图标按钮（标题页右上角音乐 / 音效 / 设置）
local function RoundIconBtn(opts)
    local size = opts.size or 40
    local mutedLine = UI.Panel {
        position = "absolute", width = size * 0.68, height = 2.5, borderRadius = 2,
        backgroundColor = { 236, 74, 62, 235 },
    }
    mutedLine:SetVisible(false)
    local ch = {
        Views.ImageBackdrop { key = "ui_round_btn", fit = "contain", radius = size / 2, fallbackColor = { 76, 44, 24, 245 } },
        Views.Icon { kind = opts.icon, size = opts.iconSize or math.floor(size * 0.56) },
        mutedLine,
    }
    if opts.extra then ch[#ch + 1] = opts.extra end
    local btn = UI.Panel {
        width = size, height = size, flexShrink = 0, borderWidth = 0, backgroundColor = TRANSPARENT,
        justifyContent = "center", alignItems = "center", overflow = opts.overflow or "visible",
        transition = "scale 0.1s easeOut",
        onPointerDown = function(e, w) w:SetStyle({ scale = 0.92 }) end,
        onPointerUp = function(e, w) w:SetStyle({ scale = 1.0 }) end,
        onPointerLeave = function(e, w) w:SetStyle({ scale = 1.0 }) end,
        onClick = function(w, e) clickSfx(); if opts.onClick then opts.onClick(w, e) end end,
        children = ch,
    }
    function btn:SetMuted(m)
        mutedLine:SetVisible(m and true or false)
        btn:SetStyle({ opacity = m and 0.68 or 1.0 })
    end
    return btn
end

local function FixedGrid(columns, gap, cells)
    local rows = {}
    local pct = columns == 3 and "31.8%" or (columns == 4 and "23.8%" or "48.8%")
    local i = 1
    while i <= #cells do
        local rowChildren = {}
        for c = 1, columns do
            local cell = cells[i + c - 1]
            if cell then
                cell:SetStyle({ width = pct, flexShrink = 0 })
                rowChildren[#rowChildren + 1] = cell
            else
                rowChildren[#rowChildren + 1] = UI.Panel {
                    width = pct, flexShrink = 0, height = 1,
                    backgroundColor = TRANSPARENT, borderWidth = 0,
                }
            end
        end
        local marginTop = (#rows > 0) and gap or 0
        rows[#rows + 1] = UI.Row { width = "100%", marginTop = marginTop, justifyContent = "space-between", flexShrink = 0, children = rowChildren }
        i = i + columns
    end
    return UI.Column { width = "100%", flexShrink = 0, children = rows }, rows
end

local function DetailBox(height, iconWidget, headerChildren, descWidget)
    local iconSize = height - 18
    local colHeight = height - 16
    local headerH = 28
    local scrollH = math.max(36, colHeight - headerH - 3)
    local scroll = UI.ScrollView {
        width = "100%", height = scrollH, flexShrink = 0, scrollY = true, overflow = "hidden",
        children = { descWidget },
    }
    local box = FramedBox("ui_cell", SLICE_CELL, 10, {
        width = "100%", height = height, flexShrink = 0,
        flexDirection = "row", alignItems = "center", gap = 10, paddingHorizontal = 10, paddingVertical = 8, overflow = "hidden",
    }, {
        FramedBox("ui_cell_selected", SLICE_CELL, 8, {
            width = iconSize, height = iconSize, flexShrink = 0, justifyContent = "center", alignItems = "center", padding = 4,
        }, { iconWidget }),
        UI.Column {
            flexGrow = 1, flexBasis = 0, minWidth = 0, height = colHeight, gap = 3, overflow = "hidden",
            children = {
                UI.Row { width = "100%", height = headerH, flexShrink = 0, alignItems = "center", gap = 6, children = headerChildren },
                scroll,
            },
        },
    })
    return box, scroll
end

local function Overlay(card, onClickOutside)
    return UI.Panel {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        backgroundColor = OVERLAY_BG,
        justifyContent = "center", alignItems = "center",
        children = { card },
        onClick = function(w, e)
            if not onClickOutside then return end
            local l = card:GetAbsoluteLayout()
            if e and e.x and (e.x < l.x or e.x > l.x + l.w or e.y < l.y or e.y > l.y + l.h) then
                clickSfx()
                onClickOutside()
            end
        end,
    }
end

local function ModalCard(height, children)
    return FramedBox("ui_panel", SLICE_PANEL, 16, {
        width = "92%", height = height,
        flexDirection = "column", gap = 10, paddingTop = 24, paddingBottom = 22, paddingHorizontal = 22,
        onClick = function() end,
    }, children)
end

local function CloseBtn(onClose)
    return UI.Panel {
        width = 36, height = 36, borderRadius = 18, flexShrink = 0,
        justifyContent = "center", alignItems = "center",
        backgroundColor = TRANSPARENT,
        onClick = function() clickSfx(); onClose() end,
        children = { Views.Icon { kind = "close", size = 30 } },
    }
end

local toastTimer = 0
function Screens.ShowToast(msg, good)
    if not refs.toastBar then return end
    refs.toastLabel:SetText(tostring(msg or ""))
    refs.toastLabel:SetFontColor(good ~= false and PAL.luck or PAL.bad)
    refs.toastBar:Show()
    toastTimer = 2.4
end

local function refreshUnreadDots()
    local has = UpdateNotes.HasUnread(Game.meta)
    for _, dot in ipairs(refs.unreadDots or {}) do
        dot:SetVisible(has)
    end
end

local function syncSettingsViews()
    if refs.toggleMusic then refs.toggleMusic:SetValue(Save.prefs.music) end
    if refs.toggleSfx then refs.toggleSfx:SetValue(Save.prefs.sfx) end
    if refs.toggleVib then refs.toggleVib:SetValue(Save.prefs.vibrate) end

    if refs.saveLocalStatus then
        if Save.localFail then
            refs.saveLocalStatus:SetText("保存失败")
            refs.saveLocalStatus:SetFontColor(PARCH_BAD)
        else
            refs.saveLocalStatus:SetText(Save.FormatTime(Save.localTime))
            refs.saveLocalStatus:SetFontColor(PARCH_GOOD)
        end
    end
    if refs.saveCloudStatus then
        if Save.cloudState == "off" then
            refs.saveCloudStatus:SetText("未登录云端")
            refs.saveCloudStatus:SetFontColor(PARCH_DIM)
        elseif Save.cloudFail then
            refs.saveCloudStatus:SetText("保存失败")
            refs.saveCloudStatus:SetFontColor(PARCH_BAD)
        elseif Save.cloudState == "checking" then
            refs.saveCloudStatus:SetText("同步中…")
            refs.saveCloudStatus:SetFontColor(PARCH_WARN)
        else
            refs.saveCloudStatus:SetText(Save.FormatTime(Save.cloudTime))
            refs.saveCloudStatus:SetFontColor(PARCH_GOOD)
        end
    end
    refreshUnreadDots()
end

local function collectSnapshot()
    return {
        meta = Game.ExportMeta(),
        run = Game.ExportRun(),
        prefs = Save.ExportPrefs(),
    }
end

local PAUSE_MODAL_KEYS = {
    "bagOverlay", "equipOverlay", "boxOverlay", "comboOverlay", "codexOverlay",
    "settingsOverlay", "guideOverlay", "notesOverlay", "heroDetailOverlay",
    "mythicOverlay", "promoOverlay", "imprintOverlay", "lineupsOverlay",
}

local function syncModalPause()
    local shouldPause = Game.absorbDonor ~= nil
    if not shouldPause then
        for _, key in ipairs(PAUSE_MODAL_KEYS) do
            if refs[key] and refs[key]:IsVisible() then
                shouldPause = true
                break
            end
        end
    end
    if Game.state == "prep" or Game.state == "battle" then
        Game.paused = shouldPause
        Game.dirty = true
    end
end

local function triggerSave(toCloud, done)
    Save.Commit(collectSnapshot, toCloud, function(okL, okC)
        syncSettingsViews()
        if done then done(okL, okC) end
    end)
end

---------------------------------------------------------------------------
-- 1. 奖励三选一（网格 + 固定两行详情区 + 精简/选择按钮）
---------------------------------------------------------------------------
local rewardSel = 1

local function SelectReward(i)
    rewardSel = i
    local r = Game.rewardOptions[i]
    for k, cell in ipairs(refs.rewardCells) do
        local on = k == i
        cell.frame.props.variant = on and "ui_cell_selected" or "ui_cell"
        cell.icon.props.selected = on
    end
    if r then
        refs.rewardDetailIcon.props.kind = r.icon
        refs.rewardDetailName:SetText(r.name)
        refs.rewardDetailTag:SetText(r.tag or "")
        local descTxt = r.desc or ""
        local rk = r.item and r.item.kind == "card" and Config.RANKS and Config.RANKS[r.item.rank]
        local uKey = rk and rk.unit
        if uKey and Config.HeroStarStats then
            local s1 = Config.HeroStarStats(uKey, 1)
            local s2 = Config.HeroStarStats(uKey, 2)
            local s3 = Config.HeroStarStats(uKey, 3)
            if s1 and s2 and s3 then
                descTxt = string.format("伤害 %d/%d/%d · 生命 %d/%d/%d\n%s",
                    s1.atk, s2.atk, s3.atk, s1.hp, s2.hp, s3.hp, descTxt)
            end
        elseif r.slot == "heal" then
            local injured, total = 0, 0
            for _, u in ipairs((Game.battle and Game.battle.units) or {}) do
                if not u.dead and (u.hp or 0) > 0 then
                    total = total + 1
                    if (u.hp or u.maxHp or 1) < (u.maxHp or 1) then injured = injured + 1 end
                end
            end
            descTxt = descTxt .. string.format("\n当前场上受伤英雄：%d/%d 名", injured, total)
        end
        refs.rewardDetailDesc:SetText(descTxt)
        if refs.rewardDetailScroll then refs.rewardDetailScroll:ScrollToTop() end
    end
end

local function OpenBagModal(mode)
    refs.bagMode = mode or "prep"
    local isDel = refs.bagMode == "shop_delete"
    refs.bagTitle:SetText(isDel and ("商店删卡 · " .. tostring(Game.gold or 0) .. "G") or "我的卡组")

    local cards, dice, coins, curses = 0, 0, 0, 0
    for i, slot in ipairs(refs.bagSlots) do
        local it = Game.bag[i]
        slot.panel:SetVisible(true)
        if it then
            slot.panel:SetStyle({ opacity = 1, pointerEvents = "auto" })
            local isCurse = Combo.IsCurseItem(it)
            local iconKind, shortName, badge = "coin", "", ""
            if it.kind == "card" then
                if isCurse then
                    curses = curses + 1
                    iconKind, shortName, badge = "skull", "骷髅牌", "诅咒"
                else
                    cards = cards + 1
                    local rk = Config.RANKS[it.rank]
                    iconKind = rk and (rk.unit or rk.field) or "star"
                    shortName = rk and rk.name or "牌"
                    local sDef = Config.SUITS[it.suit or "S"]
                    badge = (rk and rk.label or "?") .. "·" .. (sDef and sDef.name or "")
                end
            elseif it.kind == "die" then
                if isCurse then
                    curses = curses + 1
                    iconKind, shortName, badge = "doom_die", "黑骰", "厄运"
                else
                    dice = dice + 1
                    local dt = Config.DICE_TYPES[it.type or "normal"]
                    iconKind = "die"
                    shortName = dt and dt.name or "骰子"
                    badge = it.type == "lead" and "4~6" or (it.type == "gold" and "生金" or (it.type == "double" and "抽+2" or (it.type == "haste" and "速+25%" or "1~6")))
                end
            else
                coins = coins + 1
                local cd = Config.COINS[it.type or "copper"]
                iconKind = "coin_" .. (it.type or "copper")
                shortName = cd and cd.name or "硬币"
                badge = "硬币"
            end
            slot.icon.props.kind = iconKind
            slot.name:SetText(shortName)
            slot.tag:SetText(badge)
            local isRedSuit = it.kind == "card" and not isCurse and Config.SUITS[it.suit or "S"] and Config.SUITS[it.suit or "S"].red
            slot.tag:SetFontColor(isCurse and PAL.bad or (isRedSuit and { 255, 146, 128, 255 } or PAL.luck))
        else
            slot.panel:SetStyle({ opacity = 0, pointerEvents = "none" })
            slot.name:SetText("")
            slot.tag:SetText("")
        end
    end
    for r, row in ipairs(refs.bagRows or {}) do
        local base = (r - 1) * 3
        local hasAny = (Game.bag[base + 1] or Game.bag[base + 2] or Game.bag[base + 3]) ~= nil
        row:SetVisible(hasAny)
    end
    refs.bagSummary:SetText(string.format("牌币池 %d（牌%d/币%d）· 骰子池 %d 颗 · 诅咒 %d", cards + coins, cards, coins, dice, curses))
    refs.selectBagSlot(1)
    refs.bagOverlay:Show()
    syncModalPause()
end

local function BuildReward()
    refs.rewardCells = {}
    local cells = {}
    for i = 1, 3 do
        local icon = Views.Icon { kind = "die", fill = true, position = "absolute", top = 12, left = 4, right = 4, bottom = 28 }
        local name = UI.Label { text = "", fontSize = 12, fontWeight = "bold", fontColor = PAL.text,
            width = "100%", textAlign = "center" }
        local tag = UI.Label { text = "", fontSize = 10, fontWeight = "bold", fontColor = PAL.luck,
            textAlign = "center" }
        local frame = CellFrame(12)
        local panel = UI.Panel {
            height = 148, backgroundColor = TRANSPARENT, borderWidth = 0, overflow = "hidden",
            onClick = function() clickSfx(); SelectReward(i) end,
            children = {
                frame,
                icon,
                UI.Panel {
                    position = "absolute", top = 5, right = 5,
                    backgroundColor = BADGE_BG, borderRadius = 5, borderWidth = 0,
                    paddingHorizontal = 5, paddingVertical = 2,
                    justifyContent = "center", alignItems = "center",
                    children = { tag },
                },
                UI.Panel {
                    position = "absolute", left = 4, right = 4, bottom = 5, height = 24,
                    backgroundColor = CAPTION_BG, borderRadius = 5, borderWidth = 0,
                    paddingHorizontal = 4, justifyContent = "center", alignItems = "center",
                    children = { name },
                },
            },
        }
        refs.rewardCells[i] = { panel = panel, frame = frame, icon = icon, name = name, tag = tag }
        cells[i] = panel
    end
    refs.rewardDetailIcon = Views.Icon { kind = "die", fill = true, width = "100%", height = "100%" }
    refs.rewardDetailName = UI.Label { text = "", fontSize = 15, fontWeight = "bold", fontColor = PAL.luck }
    refs.rewardDetailTag = UI.Label { text = "", fontSize = 12, fontWeight = "bold", fontColor = PAL.good, flexShrink = 0 }
    refs.rewardDetailDesc = UI.Label { text = "", fontSize = 13, fontColor = PAL.text, whiteSpace = "normal",
        lineHeight = 1.32, width = "100%" }
    local detailBox, detailScroll = DetailBox(112, refs.rewardDetailIcon, {
        UI.Panel { flexGrow = 1, flexBasis = 0, minWidth = 0, overflow = "hidden", children = { refs.rewardDetailName } },
        refs.rewardDetailTag,
    }, refs.rewardDetailDesc)
    refs.rewardDetailScroll = detailScroll
    refs.rewardTitle = UI.Label { text = "幸运奖励", fontSize = 20, fontWeight = "bold", fontColor = PAL.luck }

    refs.rewardRerollBtn = GameButton { text = "重随·6G", variant = "secondary", grow = 1.0, height = 46, fontSize = 14, padH = 8,
        onClick = function()
            if Game.RerollRewards() then
                OpenReward()
            else
                Game.ShowToast("金币不足", false)
            end
        end }
    refs.rewardBtn = GameButton { text = "确认选择", variant = "primary", grow = 1.8, height = 46, fontSize = 16, padH = 10,
        onClick = function(w)
            w:SetDisabled(true)
            Game.PickReward(rewardSel)
        end }

    local grid = FixedGrid(3, 8, cells)
    local card = ModalCard(458, {
        UI.Row { width = "100%", height = 40, flexShrink = 0, alignItems = "center", justifyContent = "center", gap = 8,
            children = { Views.Icon { kind = "clover", size = 26 }, refs.rewardTitle } },
        grid,
        detailBox,
        UI.Row { width = "100%", height = 46, flexShrink = 0, gap = 10, children = { refs.rewardRerollBtn, refs.rewardBtn } },
    })
    refs.rewardOverlay = Overlay(card, nil)
    return refs.rewardOverlay
end

OpenReward = function()
    for i, cell in ipairs(refs.rewardCells) do
        local r = Game.rewardOptions[i]
        cell.panel:SetVisible(r ~= nil)
        if r then
            cell.icon.props.kind = r.icon
            cell.name:SetText(r.name)
            cell.tag:SetText(r.tag)
        end
    end
    refs.rewardTitle:SetText("第" .. Game.wave .. "波 胜利")
    refs.rewardBtn:SetDisabled(false)
    if refs.rewardRerollBtn then
        refs.rewardRerollBtn:SetText("重随·" .. tostring(Game.RewardRerollCost()) .. "G")
        refs.rewardRerollBtn:SetDisabled(not Game.CanRerollRewards())
    end
    SelectReward(1)
    refs.rewardOverlay:Show()
end

---------------------------------------------------------------------------
-- 1b. 战间商店（购英雄 / 地形骰币 / 装备红装 / 坐骑 / 删卡 / 刷新）
---------------------------------------------------------------------------
local shopSel = 1

refreshShopModal = function()
    if not refs.shopOverlay then return end
    local items = Game.shopItems or {}
    if not items[shopSel] then shopSel = 1 end
    local gold = Game.gold or 0
    refs.shopTitle:SetText("战间商店 · 第" .. tostring(Game.wave or 1) .. "波后")
    refs.shopGoldLbl:SetText(tostring(gold))

    for i, cell in ipairs(refs.shopCells) do
        local it = items[i]
        cell.panel:SetVisible(it ~= nil)
        if it then
            local selected = (i == shopSel)
            cell.frame.props.variant = selected and "ui_cell_selected" or "ui_cell"
            cell.icon.props.kind = it.icon or "coin"
            cell.icon.props.dimmed = it.sold == true
            cell.name:SetText(it.name or "")
            cell.cat:SetText(it.cat or "")
            if it.sold then
                cell.price:SetText("已售")
                cell.price:SetFontColor(PAL.textDim)
            else
                local canPay = gold >= (it.price or 0)
                cell.price:SetText(tostring(it.price or 0) .. "G")
                cell.price:SetFontColor(canPay and PAL.luck or PAL.bad)
            end
        end
    end

    local cur = items[shopSel]
    if cur then
        refs.shopDetailIcon.props.kind = cur.icon or "coin"
        refs.shopDetailIcon.props.dimmed = cur.sold == true
        refs.shopDetailName:SetText(cur.name or "")
        refs.shopDetailTag:SetText(cur.sold and "已购买" or ((cur.cat or "") .. "·" .. tostring(cur.price or 0) .. "G"))
        refs.shopDetailTag:SetFontColor(cur.sold and PAL.textDim or PAL.good)
        local descTxt = cur.desc or ""
        if cur.unitKey and Config.HeroStarStats then
            local s1 = Config.HeroStarStats(cur.unitKey, 1)
            local s2 = Config.HeroStarStats(cur.unitKey, 2)
            local s3 = Config.HeroStarStats(cur.unitKey, 3)
            if s1 and s2 and s3 then
                descTxt = string.format("伤害 %d/%d/%d · 生命 %d/%d/%d\n%s",
                    s1.atk or 0, s2.atk or 0, s3.atk or 0,
                    s1.hp or 0, s2.hp or 0, s3.hp or 0,
                    descTxt)
            end
        end
        refs.shopDetailDesc:SetText(descTxt)
        if refs.shopDetailScroll then refs.shopDetailScroll:ScrollToTop() end
        if cur.sold then
            refs.shopBuyBtn:SetText("已售罄")
            refs.shopBuyBtn:SetDisabled(true)
        else
            refs.shopBuyBtn:SetText("购买·" .. tostring(cur.price or 0) .. "G")
            refs.shopBuyBtn:SetDisabled(gold < (cur.price or 0))
        end
    else
        refs.shopBuyBtn:SetText("暂无商品")
        refs.shopBuyBtn:SetDisabled(true)
    end

    refs.shopRefreshBtn:SetText("刷新·" .. tostring(Game.ShopRefreshCost()) .. "G")
    refs.shopRefreshBtn:SetDisabled(not Game.CanRefreshShop())
    refs.shopDelBtn:SetText("删卡·" .. tostring(Game.ShopDeleteCost()) .. "G")
    refs.shopDelBtn:SetDisabled(gold < Game.ShopDeleteCost())
end

OpenShop = function()
    shopSel = 1
    refreshShopModal()
    refs.shopOverlay:Show()
end

local function BuildShopModal()
    refs.shopCells = {}
    local cells = {}
    for i = 1, 6 do
        local frame = CellFrame(10)
        local icon = Views.Icon { kind = "coin", fill = true, position = "absolute", top = 6, left = 6, right = 6, bottom = 22 }
        local cat = UI.Label { text = "", fontSize = 9, fontWeight = "bold", fontColor = PAL.text }
        local price = UI.Label { text = "", fontSize = 10, fontWeight = "bold", fontColor = PAL.luck }
        local name = UI.Label { text = "", fontSize = 11, fontWeight = "bold", fontColor = PAL.text, width = "100%", textAlign = "center" }
        local panel = UI.Panel {
            height = 98, backgroundColor = TRANSPARENT, borderWidth = 0, overflow = "hidden",
            onClick = function() clickSfx(); shopSel = i; refreshShopModal() end,
            children = {
                frame,
                icon,
                UI.Panel {
                    position = "absolute", top = 5, left = 5,
                    backgroundColor = BADGE_BG, borderRadius = 5, borderWidth = 0,
                    paddingHorizontal = 5, paddingVertical = 2,
                    children = { cat },
                },
                UI.Panel {
                    position = "absolute", top = 5, right = 5,
                    backgroundColor = BADGE_BG, borderRadius = 5, borderWidth = 0,
                    paddingHorizontal = 5, paddingVertical = 2,
                    children = { price },
                },
                UI.Panel {
                    position = "absolute", left = 4, right = 4, bottom = 4, height = 22,
                    backgroundColor = CAPTION_BG, borderRadius = 5, borderWidth = 0,
                    paddingHorizontal = 4, justifyContent = "center", alignItems = "center",
                    children = { name },
                },
            },
        }
        refs.shopCells[i] = { panel = panel, frame = frame, icon = icon, cat = cat, price = price, name = name }
        cells[i] = panel
    end

    refs.shopTitle = UI.Label { text = "战间商店", fontSize = 17, fontWeight = "bold", fontColor = PAL.luck, width = "100%" }
    refs.shopGoldLbl = NumLabel(14, PAL.luck)
    refs.shopDetailIcon = Views.Icon { kind = "coin", fill = true, width = "100%", height = "100%" }
    refs.shopDetailName = UI.Label { text = "", fontSize = 15, fontWeight = "bold", fontColor = PAL.luck }
    refs.shopDetailTag = UI.Label { text = "", fontSize = 11, fontWeight = "bold", fontColor = PAL.good, flexShrink = 0 }
    refs.shopDetailDesc = UI.Label { text = "", fontSize = 12, fontColor = PAL.text, whiteSpace = "normal", lineHeight = 1.3, width = "100%" }

    local detailBox, detailScroll = DetailBox(106, refs.shopDetailIcon, {
        UI.Panel { flexGrow = 1, flexBasis = 0, minWidth = 0, overflow = "hidden", children = { refs.shopDetailName } },
        refs.shopDetailTag,
    }, refs.shopDetailDesc)
    refs.shopDetailScroll = detailScroll

    refs.shopRefreshBtn = GameButton { text = "刷新·6G", variant = "secondary", grow = 0.9, height = 44, fontSize = 13, padH = 4,
        onClick = function()
            local ok, msg = Game.RefreshShop()
            if ok then refreshShopModal() else Screens.ShowToast(msg or "金币不足", false) end
        end }
    refs.shopDelBtn = GameButton { text = "删卡·8G", variant = "secondary", grow = 0.9, height = 44, fontSize = 13, padH = 4,
        onClick = function() OpenBagModal("shop_delete") end }
    refs.shopBuyBtn = GameButton { text = "购买·10G", variant = "primary", grow = 1.3, height = 44, fontSize = 14, padH = 6,
        onClick = function()
            local ok, msg = Game.ShopBuyItem(shopSel)
            if ok then refreshShopModal() else Screens.ShowToast(msg or "购买失败", false) end
        end }
    refs.shopNextBtn = GameButton { text = "进入下一波 ›", variant = "primary", width = "100%", height = 46, fontSize = 16,
        onClick = function(w)
            w:SetDisabled(true)
            Game.LeaveShop()
            w:SetDisabled(false)
        end }

    local grid = FixedGrid(3, 8, cells)
    local card = ModalCard(574, {
        UI.Row { width = "100%", height = 38, flexShrink = 0, alignItems = "center", gap = 6, children = {
            Views.Icon { kind = "equip_bag", size = 24 },
            UI.Panel { flexGrow = 1, flexBasis = 0, minWidth = 0, overflow = "hidden", children = { refs.shopTitle } },
            FramedBox("ui_cell", SLICE_CELL, 10, { height = 30, flexShrink = 0, paddingHorizontal = 10, flexDirection = "row", alignItems = "center", gap = 4 }, {
                Views.Icon { kind = "coin", size = 16 }, refs.shopGoldLbl,
            }),
        } },
        grid,
        detailBox,
        UI.Row { width = "100%", height = 44, flexShrink = 0, gap = 6, children = { refs.shopRefreshBtn, refs.shopDelBtn, refs.shopBuyBtn } },
        refs.shopNextBtn,
    })
    refs.shopOverlay = Overlay(card, nil)
    return refs.shopOverlay
end

---------------------------------------------------------------------------
-- 2. 卡组 / 净化 / 精简弹窗（预建 36 格，固定详情区）
---------------------------------------------------------------------------
local MAX_BAG_SLOTS = 36
local bagSel = 1

local function itemDetail(it)
    if not it then return "icon_bag", "空位", "" end
    if it.kind == "card" then
        if Combo.IsCurseItem(it) then
            return "skull", "骷髅诅咒", "抓到此牌时无法召唤棋子，且城墙 -1。可在备战阶段花费金币净化。"
        end
        local rk = Config.RANKS[it.rank]
        local sDef = Config.SUITS[it.suit or "S"]
        local fDef = rk and rk.field and Config.FIELDS[rk.field]
        local uDef = rk and rk.unit and Config.UNITS[rk.unit]
        local detailTxt = (it.rank == "W" and "万能牌：变成本把最多的兵种牌。")
            or (fDef and (fDef.desc .. "（附带花色属性：" .. (sDef and sDef.name or "") .. "）"))
            or (uDef and (uDef.role .. " · " .. (uDef.desc or "") .. "｜花色：" .. (sDef and sDef.desc or "")))
            or ("花色「" .. (sDef and sDef.name or "") .. "」：" .. (sDef and sDef.desc or ""))
        return rk and (rk.unit or rk.field) or "star", (rk and rk.name or "牌") .. " · " .. (sDef and sDef.name or ""), detailTxt
    elseif it.kind == "die" then
        local dt = Config.DICE_TYPES[it.type or "normal"]
        if Combo.IsCurseItem(it) then
            return "doom_die", "厄运黑骰", "从骰子池抽出时令召唤数 -1（至少 1），且每点使敌军+3%。可在备战阶段净化。"
        end
        return "die", dt and dt.name or "骰子",
            (dt and dt.desc) or "加入独立骰子池：每次随机投 1 颗，掷出几点就召唤几个英雄。"
    else
        local cd = Config.COINS[it.type or "copper"]
        return "coin_" .. (it.type or "copper"), cd and cd.name or "硬币",
            "正面：" .. (cd and cd.heads or "") .. "；反面：" .. (cd and cd.tails or "")
    end
end

local function BuildBagModal()
    refs.bagSlots = {}
    local cells = {}
    local function selectSlot(idx)
        bagSel = idx
        local it = Game.bag[idx]
        for k, s in ipairs(refs.bagSlots) do
            s.frame.props.variant = (k == idx) and "ui_cell_selected" or "ui_cell"
        end
        local iconKind, title, desc = itemDetail(it)
        refs.bagDetailIcon.props.kind = iconKind
        refs.bagDetailName:SetText(title)
        refs.bagDetailDesc:SetText(desc)
        local isDel = refs.bagMode == "shop_delete"
        if isDel then
            local ok, reason = it and Game.CanShopDelete(idx)
            refs.bagActionBtn:SetText("删卡·" .. tostring(Game.ShopDeleteCost()) .. "G")
            refs.bagActionBtn:SetDisabled(not ok)
            refs.bagActionBtn:SetVisible(true)
            if not ok and it and reason and desc ~= "" then
                refs.bagDetailDesc:SetText(desc .. "（" .. reason .. "）")
            end
        else
            local isCurse = Combo.IsCurseItem(it)
            if isCurse then
                refs.bagActionBtn:SetText("净化·" .. Game.PurifyCost())
                refs.bagActionBtn:SetDisabled(Game.state ~= "prep" or Game.gold < Game.PurifyCost())
                refs.bagActionBtn:SetVisible(true)
            else
                refs.bagActionBtn:SetText("备战可净化诅咒")
                refs.bagActionBtn:SetDisabled(true)
                refs.bagActionBtn:SetVisible(true)
            end
        end
    end
    refs.selectBagSlot = selectSlot

    for i = 1, MAX_BAG_SLOTS do
        local icon = Views.Icon { kind = "die", fill = true, position = "absolute", top = 5, left = 5, right = 5, bottom = 22 }
        local name = UI.Label { text = "", fontSize = 11, fontWeight = "bold", fontColor = PAL.text, width = "100%", textAlign = "center" }
        local tag = UI.Label { text = "", fontSize = 10, fontWeight = "bold", fontColor = PAL.luck, textAlign = "center" }
        local frame = CellFrame(10)
        local panel = UI.Panel {
            height = 104, backgroundColor = TRANSPARENT, borderWidth = 0, overflow = "hidden",
            onClick = function() clickSfx(); selectSlot(i) end,
            children = {
                frame,
                icon,
                UI.Panel {
                    position = "absolute", top = 5, right = 5,
                    backgroundColor = BADGE_BG, borderRadius = 5, borderWidth = 0,
                    paddingHorizontal = 5, paddingVertical = 2,
                    justifyContent = "center", alignItems = "center",
                    children = { tag },
                },
                UI.Panel {
                    position = "absolute", left = 4, right = 4, bottom = 4, height = 22,
                    backgroundColor = CAPTION_BG, borderRadius = 5, borderWidth = 0,
                    paddingHorizontal = 4, justifyContent = "center", alignItems = "center",
                    children = { name },
                },
            },
        }
        refs.bagSlots[i] = { panel = panel, frame = frame, icon = icon, name = name, tag = tag }
        cells[i] = panel
    end

    refs.bagTitle = UI.Label { text = "我的卡组", fontSize = 20, fontWeight = "bold", fontColor = PAL.luck }
    refs.bagSummary = UI.Label { text = "", fontSize = 13, fontColor = PAL.text, width = "100%", textAlign = "center" }
    refs.bagDetailIcon = Views.Icon { kind = "bag", fill = true, width = "100%", height = "100%" }
    refs.bagDetailName = UI.Label { text = "", fontSize = 15, fontWeight = "bold", fontColor = PAL.luck }
    refs.bagDetailDesc = UI.Label { text = "", fontSize = 12, fontColor = PAL.text, whiteSpace = "normal", lineHeight = 1.32, width = "100%" }

    local close = function()
        refs.bagOverlay:Hide()
        syncModalPause()
    end
    refs.bagActionBtn = GameButton { text = "净化", variant = "primary", grow = 2, height = 46, fontSize = 15,
        onClick = function()
            if refs.bagMode == "shop_delete" then
                local ok, msg = Game.ShopRemoveBagItem(bagSel)
                if ok then
                    OpenBagModal("shop_delete")
                    refreshShopModal()
                else
                    Screens.ShowToast(msg, false)
                end
            else
                local ok, msg = Game.PurifyItem(bagSel)
                if ok then
                    OpenBagModal("prep")
                else
                    Screens.ShowToast(msg, false)
                end
            end
        end }

    local bagGrid, bagRows = FixedGrid(3, 8, cells)
    refs.bagRows = bagRows

    local bagDetailBox = DetailBox(100, refs.bagDetailIcon, {
        UI.Panel { flexGrow = 1, flexBasis = 0, minWidth = 0, overflow = "hidden", children = { refs.bagDetailName } },
    }, refs.bagDetailDesc)

    local card = ModalCard(600, {
        UI.Row { width = "100%", height = 40, flexShrink = 0, alignItems = "center", children = {
            refs.bagTitle, UI.Spacer(), CloseBtn(close),
        } },
        FramedBox("ui_cell", SLICE_CELL, 10, { width = "100%", height = 34, flexShrink = 0, justifyContent = "center", alignItems = "center", paddingHorizontal = 12 }, {
            refs.bagSummary,
        }),
        UI.ScrollView {
            width = "100%", height = 268, flexShrink = 0, scrollY = true, overflow = "hidden",
            children = { UI.Column { width = "100%", flexShrink = 0, allowOverflow = true, children = { bagGrid } } },
        },
        bagDetailBox,
        UI.Row { width = "100%", height = 46, flexShrink = 0, gap = 10, children = {
            GameButton { text = "关闭", variant = "secondary", grow = 1, height = 46, fontSize = 15, onClick = close },
            refs.bagActionBtn,
        } },
    })
    refs.bagOverlay = Overlay(card, close)
    return refs.bagOverlay
end

---------------------------------------------------------------------------
-- 2B. 英雄装备行囊（装备佩戴 / 圣物锻造 / 战魂坐骑）& 惊喜盲盒
---------------------------------------------------------------------------
local OpenEquipModal, OpenMysteryBox, OpenMythicModal
local MAX_EQ_SLOTS = 12
local MAX_HERO_SLOTS = 12
local MAX_MOUNT_SLOTS = 12
local equipTab = "equip"
local eqSelIdx = 1
local relicSelIdx = 1
local mountSelIdx = 1

local function heroStarStr(star)
    star = star or 1
    if star >= 4 then return "✦4★" end
    if star == 3 then return "★★★" end
    if star == 2 then return "★★" end
    return "★"
end

local function refreshEquipModal()
    if not refs.equipOverlay then return end
    local isEq = equipTab == "equip"
    local isRelic = equipTab == "relic"
    local isMount = equipTab == "mount"
    applyBtnVariant(refs.eqTabEqBtn, isEq and "primary" or "secondary")
    applyBtnVariant(refs.eqTabRelicBtn, isRelic and "primary" or "secondary")
    applyBtnVariant(refs.eqTabMountBtn, isMount and "primary" or "secondary")
    refs.eqTabEquipBox:SetVisible(isEq)
    refs.eqTabRelicBox:SetVisible(isRelic)
    refs.eqTabMountBox:SetVisible(isMount)

    local inv = Game.equipInventory or {}
    local mInv = Game.mountInventory or {}
    local units = Game.battle.units or {}

    if isEq then
        if #inv == 0 then eqSelIdx = 0 elseif eqSelIdx < 1 or eqSelIdx > #inv then eqSelIdx = 1 end
        local hasInv = #inv > 0
        refs.equipEmptyBox:SetVisible(not hasInv)
        refs.equipScroll:SetVisible(hasInv)
        refs.equipInvTitle:SetText(string.format("1. 装备行囊（共 %d 件，红装仅占 1 格）", #inv))

        for i = 1, MAX_EQ_SLOTS do
            local cell = refs.equipCells[i]
            local eid = inv[i]
            cell.panel:SetVisible(eid ~= nil)
            if eid then
                local eq = Config.EQUIPS[eid]
                cell.frame.props.variant = (i == eqSelIdx) and "ui_cell_selected" or "ui_cell"
                cell.icon.props.kind = eq.icon or eid
                cell.name:SetText(eq.name)
                cell.tag:SetText(eq.tier == "relic" and "红装" or eq.tag)
                cell.tag:SetFontColor(eq.col or PAL.luck)
            end
        end
        for rIdx, row in ipairs(refs.equipRows or {}) do
            row:SetVisible(((rIdx - 1) * 3 + 1) <= #inv)
        end

        local selId = inv[eqSelIdx]
        local selEq = selId and Config.EQUIPS[selId]
        if selEq then
            refs.equipDetailIcon.props.kind = selEq.icon or selId
            refs.equipDetailName:SetText(selEq.name .. " · " .. selEq.tag)
            refs.equipDetailName:SetFontColor(selEq.col or PAL.luck)
            refs.equipDetailDesc:SetText(selEq.desc .. "\n→ 点选下方未满槽英雄即可佩戴")
        else
            refs.equipDetailIcon.props.kind = "equip_bag"
            refs.equipDetailName:SetText("暂无闲置装备牌")
            refs.equipDetailName:SetFontColor(PAL.textDim)
            refs.equipDetailDesc:SetText("开启【惊喜盲盒】即可抽装备与坐骑；2件基础装备可在「圣物锻造」合成红装！")
        end

        refs.equipHeroTitle:SetText(string.format("2. 场上英雄卡牌（%d 名，每名最多佩戴 %d 件）", #units, Config.MAX_UNIT_EQUIPS or 2))
        refs.equipNoHeroBox:SetVisible(#units == 0)
        refs.heroScroll:SetVisible(#units > 0)
        for i = 1, MAX_HERO_SLOTS do
            local hc = refs.heroCells[i]
            local u = units[i]
            hc.panel:SetVisible(u ~= nil)
            if u then
                local uDef = Config.UNITS[u.type]
                local maxSlots = Config.MAX_UNIT_EQUIPS or 2
                local cnt = #(u.equips or {})
                local full = cnt >= maxSlots
                hc.frame.props.variant = (hasInv and not full) and "ui_cell_selected" or "ui_cell"
                hc.icon.props.kind = u.type
                hc.star:SetText(heroStarStr(u.star))
                hc.star:SetFontColor((u.star or 1) >= 4 and { 255, 118, 96, 255 } or ((u.star or 1) >= 3 and PAL.luck or (u.star == 2 and { 255, 214, 118, 255 } or PAL.text)))
                hc.name:SetText((uDef and uDef.name or u.type) .. (u.dead and "(倒)" or ""))
                for sIdx = 1, 2 do
                    local eid = u.equips and u.equips[sIdx]
                    local badge = hc.badges[sIdx]
                    badge:SetVisible(eid ~= nil)
                    if eid then
                        local eq = Config.EQUIPS[eid]
                        badge.props.kind = (eq and eq.icon) or eid
                    end
                end
                hc.slotHint:SetText(full and "已满" or (cnt .. "/" .. maxSlots))
                hc.slotHint:SetFontColor(full and PAL.bad or PAL.good)
            end
        end
        for rIdx, row in ipairs(refs.heroRows or {}) do
            row:SetVisible(((rIdx - 1) * 3 + 1) <= #units)
        end
        refs.equipGoBoxBtn:SetText("惊喜盲盒·" .. tostring(Game.mysteryBoxes or 0))
        refs.equipGoBoxBtn:SetDisabled(false)
        applyBtnVariant(refs.equipGoBoxBtn, "primary")

    elseif isRelic then
        local recipes = Config.RELIC_RECIPES or {}
        if relicSelIdx < 1 or relicSelIdx > #recipes then relicSelIdx = 1 end
        local counts = {}
        for _, eid in ipairs(inv) do counts[eid] = (counts[eid] or 0) + 1 end
        for i, rec in ipairs(recipes) do
            local row = refs.relicRows[i]
            local relic = Config.EQUIPS[rec.id]
            local eqA, eqB = Config.EQUIPS[rec.a], Config.EQUIPS[rec.b]
            local ready = (counts[rec.a] or 0) >= 1 and (counts[rec.b] or 0) >= 1
            if row.panel.children and row.panel.children[1] then
                row.panel.children[1].props.variant = (i == relicSelIdx) and "ui_cell_selected" or "ui_cell"
            end
            row.iconA.props.kind = (eqA and eqA.icon) or rec.a
            row.iconB.props.kind = (eqB and eqB.icon) or rec.b
            row.iconR.props.kind = (relic and relic.icon) or rec.id
            row.name:SetText(relic and relic.name or rec.id)
            row.mats:SetText(string.format("%s(%d/1) + %s(%d/1)", eqA and eqA.name or "", math.min(1, counts[rec.a] or 0), eqB and eqB.name or "", math.min(1, counts[rec.b] or 0)))
            row.status:SetText(ready and "可锻造" or "缺材料")
            row.status:SetFontColor(ready and PAL.good or PAL.textDim)
        end
        local selRec = recipes[relicSelIdx]
        local selRelic = selRec and Config.EQUIPS[selRec.id]
        local canCraft = selRec and Game.CanCraftRelic(selRec.id)
        if selRelic then
            refs.equipDetailIcon.props.kind = selRelic.icon or selRec.id
            refs.equipDetailName:SetText(selRelic.name .. " · 传世红装")
            refs.equipDetailName:SetFontColor(selRelic.col or PAL.bad)
            refs.equipDetailDesc:SetText(selRelic.desc)
        end
        refs.equipGoBoxBtn:SetText(canCraft and "一键锻造圣物" or "材料不足")
        refs.equipGoBoxBtn:SetDisabled(not canCraft)
        applyBtnVariant(refs.equipGoBoxBtn, canCraft and "green" or "secondary")

    else
        if #mInv == 0 then mountSelIdx = 0 elseif mountSelIdx < 1 or mountSelIdx > #mInv then mountSelIdx = 1 end
        local hasM = #mInv > 0
        refs.mountEmptyBox:SetVisible(not hasM)
        refs.mountScroll:SetVisible(hasM)
        refs.mountInvTitle:SetText(string.format("1. 战魂坐骑栏（共 %d 只，仅 3★ / 4★ 英雄可骑乘）", #mInv))
        for i = 1, MAX_MOUNT_SLOTS do
            local cell = refs.mountCells[i]
            local mid = mInv[i]
            cell.panel:SetVisible(mid ~= nil)
            if mid then
                local m = Config.MOUNTS[mid]
                cell.frame.props.variant = (i == mountSelIdx) and "ui_cell_selected" or "ui_cell"
                cell.icon.props.kind = (m and m.icon) or mid
                cell.name:SetText(m and m.name or mid)
                cell.tag:SetText(m and m.tag or "坐骑")
                cell.tag:SetFontColor((m and m.col) or PAL.luck)
            end
        end
        for rIdx, row in ipairs(refs.mountRows or {}) do
            row:SetVisible(((rIdx - 1) * 3 + 1) <= #mInv)
        end

        local selMid = mInv[mountSelIdx]
        local selM = selMid and Config.MOUNTS[selMid]
        if selM then
            refs.equipDetailIcon.props.kind = selM.icon or selMid
            refs.equipDetailName:SetText(selM.name .. " · " .. selM.tag)
            refs.equipDetailName:SetFontColor(selM.col or PAL.luck)
            refs.equipDetailDesc:SetText(selM.desc .. "\n→ 点选下方 3★ / 4★ 英雄即可骑乘或替换")
        else
            refs.equipDetailIcon.props.kind = "mount_warhorse"
            refs.equipDetailName:SetText("暂无闲置战魂坐骑")
            refs.equipDetailName:SetFontColor(PAL.textDim)
            refs.equipDetailDesc:SetText("第 4 / 8 波凯旋必掉坐骑，开启【惊喜盲盒】亦有概率抽出；不占装备槽，可随时替换！")
        end

        refs.mountHeroTitle:SetText(string.format("2. 点选 3★ / 4★ 英雄骑乘（场上 %d 名）", #units))
        refs.mountNoHeroBox:SetVisible(#units == 0)
        refs.mountHeroScroll:SetVisible(#units > 0)
        for i = 1, MAX_HERO_SLOTS do
            local hc = refs.mountHeroCells[i]
            local u = units[i]
            hc.panel:SetVisible(u ~= nil)
            if u then
                local uDef = Config.UNITS[u.type]
                local canRide = (u.star or 1) >= 3
                local hasRide = u.mount and Config.MOUNTS[u.mount]
                hc.frame.props.variant = (hasM and canRide) and "ui_cell_selected" or "ui_cell"
                hc.icon.props.kind = u.type
                hc.star:SetText(heroStarStr(u.star))
                hc.star:SetFontColor((u.star or 1) >= 4 and { 255, 118, 96, 255 } or ((u.star or 1) >= 3 and PAL.luck or PAL.textDim))
                hc.name:SetText((uDef and uDef.name or u.type))
                hc.mountBadge:SetVisible(hasRide ~= nil)
                if hasRide then hc.mountBadge.props.kind = hasRide.icon or u.mount end
                hc.slotHint:SetText(hasRide and "已骑乘" or (canRide and "可骑乘" or "需3★"))
                hc.slotHint:SetFontColor(hasRide and PAL.luck or (canRide and PAL.good or PAL.textDim))
            end
        end
        for rIdx, row in ipairs(refs.mountHeroRows or {}) do
            row:SetVisible(((rIdx - 1) * 3 + 1) <= #units)
        end
        refs.equipGoBoxBtn:SetText("惊喜盲盒·" .. tostring(Game.mysteryBoxes or 0))
        refs.equipGoBoxBtn:SetDisabled(false)
        applyBtnVariant(refs.equipGoBoxBtn, "primary")
    end
end

OpenEquipModal = function(tab)
    if not refs.equipOverlay then return end
    if tab then equipTab = tab end
    refreshEquipModal()
    refs.equipOverlay:Show()
    syncModalPause()
end

local function BuildEquipModal()
    refs.equipInvTitle = UI.Label { text = "", fontSize = 12, fontWeight = "bold", fontColor = PAL.luck, width = "100%", height = 20 }
    refs.equipHeroTitle = UI.Label { text = "", fontSize = 12, fontWeight = "bold", fontColor = PAL.luck, width = "100%", height = 20 }
    refs.mountInvTitle = UI.Label { text = "", fontSize = 12, fontWeight = "bold", fontColor = PAL.luck, width = "100%", height = 20 }
    refs.mountHeroTitle = UI.Label { text = "", fontSize = 12, fontWeight = "bold", fontColor = PAL.luck, width = "100%", height = 20 }

    refs.eqTabEqBtn = GameButton { text = "装备佩戴", variant = "primary", width = "31.8%", minHeight = 34, height = 36, padH = 4, fontSize = 13,
        onClick = function() equipTab = "equip"; refreshEquipModal() end }
    refs.eqTabRelicBtn = GameButton { text = "圣物锻造", variant = "secondary", width = "31.8%", minHeight = 34, height = 36, padH = 4, fontSize = 13,
        onClick = function() equipTab = "relic"; refreshEquipModal() end }
    refs.eqTabMountBtn = GameButton { text = "战魂坐骑", variant = "secondary", width = "31.8%", minHeight = 34, height = 36, padH = 4, fontSize = 13,
        onClick = function() equipTab = "mount"; refreshEquipModal() end }

    refs.equipCells = {}
    local eqPanels = {}
    for i = 1, MAX_EQ_SLOTS do
        local frame = CellFrame(10)
        local icon = Views.Icon { kind = "equip_blood_blade", fill = true, position = "absolute", top = 5, left = 5, right = 5, bottom = 22 }
        local name = UI.Label { text = "", fontSize = 11, fontWeight = "bold", fontColor = PAL.text, width = "100%", textAlign = "center" }
        local tag = UI.Label { text = "", fontSize = 10, fontWeight = "bold", fontColor = PAL.luck, textAlign = "center" }
        local panel = UI.Panel {
            height = 96, backgroundColor = TRANSPARENT, borderWidth = 0, overflow = "hidden",
            onClick = function() clickSfx(); eqSelIdx = i; refreshEquipModal() end,
            children = {
                frame,
                icon,
                UI.Panel {
                    position = "absolute", top = 5, right = 5,
                    backgroundColor = BADGE_BG, borderRadius = 5, borderWidth = 0,
                    paddingHorizontal = 5, paddingVertical = 2,
                    justifyContent = "center", alignItems = "center",
                    children = { tag },
                },
                UI.Panel {
                    position = "absolute", left = 4, right = 4, bottom = 4, height = 22,
                    backgroundColor = CAPTION_BG, borderRadius = 5, borderWidth = 0,
                    paddingHorizontal = 4, justifyContent = "center", alignItems = "center",
                    children = { name },
                },
            },
        }
        refs.equipCells[i] = { panel = panel, frame = frame, icon = icon, name = name, tag = tag }
        eqPanels[i] = panel
    end
    local eqGrid, eqRows = FixedGrid(3, 6, eqPanels)
    refs.equipRows = eqRows
    refs.equipScroll = UI.ScrollView {
        width = "100%", height = 100, flexShrink = 0, scrollY = true, overflow = "hidden",
        children = { UI.Column { width = "100%", flexShrink = 0, allowOverflow = true, children = { eqGrid } } },
    }
    refs.equipEmptyBox = FramedBox("ui_cell", SLICE_CELL, 8, {
        width = "100%", height = 100, flexShrink = 0, justifyContent = "center", alignItems = "center", paddingHorizontal = 12,
    }, {
        UI.Label { text = "装备行囊暂无闲置装备，开启【惊喜盲盒】即可抽取（装备绝不占卡组！）",
            fontSize = 12, fontColor = PAL.textDim, whiteSpace = "normal", textAlign = "center", width = "100%" },
    })

    refs.heroCells = {}
    local heroPanels = {}
    for i = 1, MAX_HERO_SLOTS do
        local frame = CellFrame(10)
        local icon = Views.Icon { kind = "sword", fill = true, position = "absolute", top = 4, left = 4, right = 4, bottom = 22 }
        local star = UI.Label { text = "★", fontSize = 10, fontWeight = "bold", fontColor = PAL.luck }
        local name = UI.Label { text = "", fontSize = 11, fontWeight = "bold", fontColor = PAL.text }
        local b1 = Views.Icon { kind = "equip_blood_blade", size = 18 }
        local b2 = Views.Icon { kind = "equip_titan_armor", size = 18 }
        local slotHint = UI.Label { text = "0/2", fontSize = 10, fontWeight = "bold", fontColor = PAL.good, flexShrink = 0 }
        local panel = UI.Panel {
            height = 102, backgroundColor = TRANSPARENT, borderWidth = 0, overflow = "hidden",
            onClick = function()
                clickSfx()
                if eqSelIdx < 1 or not (Game.equipInventory and Game.equipInventory[eqSelIdx]) then
                    local u = Game.battle and Game.battle.units and Game.battle.units[i]
                    if u then
                        OpenHeroDetail(u.type, u.star, u)
                    else
                        Screens.ShowToast("请先从上方或盲盒获取装备牌", false)
                    end
                    return
                end
                local ok, msg = Game.EquipFromInventory(eqSelIdx, i)
                if ok then refreshEquipModal() else Screens.ShowToast(msg, false) end
            end,
            children = {
                frame,
                icon,
                UI.Panel {
                    position = "absolute", top = 5, left = 5,
                    backgroundColor = BADGE_BG, borderRadius = 5, borderWidth = 0,
                    paddingHorizontal = 4, paddingVertical = 2,
                    justifyContent = "center", alignItems = "center",
                    children = { star },
                },
                UI.Row {
                    position = "absolute", top = 5, right = 5, gap = 2, alignItems = "center",
                    children = { b1, b2 },
                },
                UI.Panel {
                    position = "absolute", left = 4, right = 4, bottom = 4, height = 22,
                    backgroundColor = CAPTION_BG, borderRadius = 5, borderWidth = 0,
                    flexDirection = "row", justifyContent = "space-between", alignItems = "center", paddingHorizontal = 5,
                    children = {
                        UI.Panel { flexGrow = 1, flexBasis = 0, minWidth = 0, overflow = "hidden", children = { name } },
                        slotHint,
                    },
                },
            },
        }
        refs.heroCells[i] = { panel = panel, frame = frame, icon = icon, star = star, name = name, badges = { b1, b2 }, slotHint = slotHint }
        heroPanels[i] = panel
    end
    local heroGrid, heroRows = FixedGrid(3, 6, heroPanels)
    refs.heroRows = heroRows
    refs.heroScroll = UI.ScrollView {
        width = "100%", height = 106, flexShrink = 0, scrollY = true, overflow = "hidden",
        children = { UI.Column { width = "100%", flexShrink = 0, allowOverflow = true, children = { heroGrid } } },
    }
    refs.equipNoHeroBox = FramedBox("ui_cell", SLICE_CELL, 8, {
        width = "100%", height = 106, flexShrink = 0, justifyContent = "center", alignItems = "center", paddingHorizontal = 12,
    }, {
        UI.Label { text = "当前战场暂无上阵英雄，先「抓一把」召唤战友再佩戴装备吧！",
            fontSize = 12, fontColor = PAL.textDim, whiteSpace = "normal", textAlign = "center", width = "100%" },
    })

    refs.eqTabEquipBox = UI.Column {
        width = "100%", flexShrink = 0, gap = 5,
        children = {
            refs.equipInvTitle, refs.equipScroll, refs.equipEmptyBox,
            refs.equipHeroTitle, refs.heroScroll, refs.equipNoHeroBox,
        },
    }

    -- 圣物锻造页签（6 张红装配方）
    refs.relicRows = {}
    local rRowWidgets = {}
    for i = 1, #(Config.RELIC_RECIPES or {}) do
        local rec = Config.RELIC_RECIPES[i]
        local relic = Config.EQUIPS[rec.id]
        local eqA, eqB = Config.EQUIPS[rec.a], Config.EQUIPS[rec.b]
        local iconA = Views.Icon { kind = (eqA and eqA.icon) or rec.a, size = 28, flexShrink = 0 }
        local iconB = Views.Icon { kind = (eqB and eqB.icon) or rec.b, size = 28, flexShrink = 0 }
        local iconR = Views.Icon { kind = (relic and relic.icon) or rec.id, size = 40, flexShrink = 0 }
        local rName = UI.Label { text = relic and relic.name or rec.id, fontSize = 13, fontWeight = "bold", fontColor = (relic and relic.col) or PAL.bad, height = 18 }
        local rMats = UI.Label { text = "", fontSize = 11, fontColor = PAL.textDim, height = 16 }
        local rStatus = UI.Label { text = "缺材料", fontSize = 11, fontWeight = "bold", fontColor = PAL.textDim, flexShrink = 0 }
        local row = FramedBox("ui_cell", SLICE_CELL, 10, {
            width = "100%", height = 62, flexShrink = 0, flexDirection = "row", alignItems = "center", gap = 6, paddingHorizontal = 8,
            onClick = function()
                clickSfx()
                relicSelIdx = i
                refreshEquipModal()
            end,
        }, {
            iconA,
            UI.Label { text = "+", fontSize = 12, fontWeight = "bold", fontColor = PAL.textDim, flexShrink = 0 },
            iconB,
            UI.Label { text = "→", fontSize = 12, fontWeight = "bold", fontColor = PAL.luck, flexShrink = 0 },
            iconR,
            UI.Column { flexGrow = 1, flexBasis = 0, minWidth = 0, gap = 2, children = { rName, rMats } },
            rStatus,
        })
        refs.relicRows[i] = { panel = row, iconA = iconA, iconB = iconB, iconR = iconR, name = rName, mats = rMats, status = rStatus }
        rRowWidgets[i] = row
    end
    refs.relicScroll = UI.ScrollView {
        width = "100%", height = 250, flexShrink = 0, scrollY = true, overflow = "hidden",
        children = { UI.Column { width = "100%", flexShrink = 0, allowOverflow = true, gap = 5, children = rRowWidgets } },
    }
    refs.eqTabRelicBox = UI.Column {
        width = "100%", flexShrink = 0, gap = 5,
        children = {
            UI.Label { text = "2件基础装备合1件传世红装（占1格，带质变词条）", fontSize = 11.5, fontWeight = "bold", fontColor = PAL.luck, width = "100%", height = 20 },
            refs.relicScroll,
        },
    }
    refs.eqTabRelicBox:Hide()

    -- 战魂坐骑页签（仅 3★ / 4★ 英雄可骑乘）
    refs.mountCells = {}
    local mPanels = {}
    for i = 1, MAX_MOUNT_SLOTS do
        local frame = CellFrame(10)
        local icon = Views.Icon { kind = "mount_warhorse", fill = true, position = "absolute", top = 5, left = 5, right = 5, bottom = 22 }
        local name = UI.Label { text = "", fontSize = 11, fontWeight = "bold", fontColor = PAL.text, width = "100%", textAlign = "center" }
        local tag = UI.Label { text = "", fontSize = 10, fontWeight = "bold", fontColor = PAL.luck, textAlign = "center" }
        local panel = UI.Panel {
            height = 96, backgroundColor = TRANSPARENT, borderWidth = 0, overflow = "hidden",
            onClick = function() clickSfx(); mountSelIdx = i; refreshEquipModal() end,
            children = {
                frame,
                icon,
                UI.Panel {
                    position = "absolute", top = 5, right = 5,
                    backgroundColor = BADGE_BG, borderRadius = 5, borderWidth = 0,
                    paddingHorizontal = 5, paddingVertical = 2,
                    justifyContent = "center", alignItems = "center",
                    children = { tag },
                },
                UI.Panel {
                    position = "absolute", left = 4, right = 4, bottom = 4, height = 22,
                    backgroundColor = CAPTION_BG, borderRadius = 5, borderWidth = 0,
                    paddingHorizontal = 4, justifyContent = "center", alignItems = "center",
                    children = { name },
                },
            },
        }
        refs.mountCells[i] = { panel = panel, frame = frame, icon = icon, name = name, tag = tag }
        mPanels[i] = panel
    end
    local mountGrid, mountRows = FixedGrid(3, 6, mPanels)
    refs.mountRows = mountRows
    refs.mountScroll = UI.ScrollView {
        width = "100%", height = 100, flexShrink = 0, scrollY = true, overflow = "hidden",
        children = { UI.Column { width = "100%", flexShrink = 0, allowOverflow = true, children = { mountGrid } } },
    }
    refs.mountEmptyBox = FramedBox("ui_cell", SLICE_CELL, 8, {
        width = "100%", height = 100, flexShrink = 0, justifyContent = "center", alignItems = "center", paddingHorizontal = 12,
    }, {
        UI.Label { text = "暂无闲置战魂坐骑 · 第 4/8 波凯旋或开启盲盒均有概率获得！",
            fontSize = 12, fontColor = PAL.textDim, whiteSpace = "normal", textAlign = "center", width = "100%" },
    })

    refs.mountHeroCells = {}
    local mHeroPanels = {}
    for i = 1, MAX_HERO_SLOTS do
        local frame = CellFrame(10)
        local icon = Views.Icon { kind = "sword", fill = true, position = "absolute", top = 4, left = 4, right = 4, bottom = 22 }
        local star = UI.Label { text = "★", fontSize = 10, fontWeight = "bold", fontColor = PAL.luck }
        local name = UI.Label { text = "", fontSize = 11, fontWeight = "bold", fontColor = PAL.text }
        local mountBadge = Views.Icon { kind = "mount_warhorse", size = 20, position = "absolute", top = 5, right = 5 }
        mountBadge:Hide()
        local slotHint = UI.Label { text = "需3★", fontSize = 10, fontWeight = "bold", fontColor = PAL.textDim, flexShrink = 0 }
        local panel = UI.Panel {
            height = 102, backgroundColor = TRANSPARENT, borderWidth = 0, overflow = "hidden",
            onClick = function()
                clickSfx()
                if mountSelIdx < 1 or not (Game.mountInventory and Game.mountInventory[mountSelIdx]) then
                    Screens.ShowToast("请先从上方选择一只战魂坐骑", false)
                    return
                end
                local ok, msg = Game.EquipMount(mountSelIdx, i)
                if ok then refreshEquipModal() else Screens.ShowToast(msg, false) end
            end,
            children = {
                frame,
                icon,
                UI.Panel {
                    position = "absolute", top = 5, left = 5,
                    backgroundColor = BADGE_BG, borderRadius = 5, borderWidth = 0,
                    paddingHorizontal = 4, paddingVertical = 2,
                    justifyContent = "center", alignItems = "center",
                    children = { star },
                },
                mountBadge,
                UI.Panel {
                    position = "absolute", left = 4, right = 4, bottom = 4, height = 22,
                    backgroundColor = CAPTION_BG, borderRadius = 5, borderWidth = 0,
                    flexDirection = "row", justifyContent = "space-between", alignItems = "center", paddingHorizontal = 5,
                    children = {
                        UI.Panel { flexGrow = 1, flexBasis = 0, minWidth = 0, overflow = "hidden", children = { name } },
                        slotHint,
                    },
                },
            },
        }
        refs.mountHeroCells[i] = { panel = panel, frame = frame, icon = icon, star = star, name = name, mountBadge = mountBadge, slotHint = slotHint }
        mHeroPanels[i] = panel
    end
    local mHeroGrid, mHeroRows = FixedGrid(3, 6, mHeroPanels)
    refs.mountHeroRows = mHeroRows
    refs.mountHeroScroll = UI.ScrollView {
        width = "100%", height = 106, flexShrink = 0, scrollY = true, overflow = "hidden",
        children = { UI.Column { width = "100%", flexShrink = 0, allowOverflow = true, children = { mHeroGrid } } },
    }
    refs.mountNoHeroBox = FramedBox("ui_cell", SLICE_CELL, 8, {
        width = "100%", height = 106, flexShrink = 0, justifyContent = "center", alignItems = "center", paddingHorizontal = 12,
    }, {
        UI.Label { text = "当前战场暂无上阵英雄，先召唤英雄并升至 3★ 即可骑乘战魂！",
            fontSize = 12, fontColor = PAL.textDim, whiteSpace = "normal", textAlign = "center", width = "100%" },
    })

    refs.eqTabMountBox = UI.Column {
        width = "100%", flexShrink = 0, gap = 5,
        children = {
            refs.mountInvTitle, refs.mountScroll, refs.mountEmptyBox,
            refs.mountHeroTitle, refs.mountHeroScroll, refs.mountNoHeroBox,
        },
    }
    refs.eqTabMountBox:Hide()

    refs.equipDetailIcon = Views.Icon { kind = "equip_bag", fill = true, width = "100%", height = "100%" }
    refs.equipDetailName = UI.Label { text = "", fontSize = 15, fontWeight = "bold", fontColor = PAL.luck }
    refs.equipDetailDesc = UI.Label { text = "", fontSize = 12, fontColor = PAL.text, whiteSpace = "normal", lineHeight = 1.28, width = "100%" }

    local close = function()
        refs.equipOverlay:Hide()
        syncModalPause()
    end
    refs.equipGoBoxBtn = GameButton { text = "惊喜盲盒·0", variant = "primary", grow = 2, height = 44, fontSize = 14,
        onClick = function()
            if equipTab == "relic" then
                local rec = Config.RELIC_RECIPES and Config.RELIC_RECIPES[relicSelIdx]
                if rec then
                    local ok, msg = Game.CraftRelic(rec.id)
                    if ok then refreshEquipModal() else Screens.ShowToast(msg or "缺少材料", false) end
                end
                return
            end
            close(); OpenMysteryBox()
        end }

    local equipDetailBox = DetailBox(102, refs.equipDetailIcon, {
        UI.Panel { flexGrow = 1, flexBasis = 0, minWidth = 0, overflow = "hidden", children = { refs.equipDetailName } },
    }, refs.equipDetailDesc)

    local card = ModalCard(622, {
        UI.Row { width = "100%", height = 38, flexShrink = 0, alignItems = "center", gap = 8, children = {
            Views.Icon { kind = "equip_bag", size = 26 },
            UI.Label { text = "军械行囊 · 圣物与坐骑", fontSize = 18, fontWeight = "bold", fontColor = PAL.luck },
            UI.Spacer(),
            CloseBtn(close),
        } },
        UI.Row { width = "100%", height = 36, flexShrink = 0, justifyContent = "space-between", alignItems = "center", children = {
            refs.eqTabEqBtn, refs.eqTabRelicBtn, refs.eqTabMountBtn,
        } },
        UI.Panel { width = "100%", height = 282, flexShrink = 0, overflow = "hidden", children = {
            refs.eqTabEquipBox, refs.eqTabRelicBox, refs.eqTabMountBox,
        } },
        equipDetailBox,
        UI.Row { width = "100%", height = 44, flexShrink = 0, gap = 10, children = {
            GameButton { text = "关闭", variant = "secondary", grow = 1, height = 44, fontSize = 14, onClick = close },
            refs.equipGoBoxBtn,
        } },
    })
    refs.equipOverlay = Overlay(card, close)
    return refs.equipOverlay
end

local function refreshBoxModal()
    if not refs.boxOverlay then return end
    local cnt = Game.mysteryBoxes or 0
    local cost = Game.BoxBuyCost()
    refs.boxSummary:SetText(string.format("待开盲盒：%d 个", cnt))
    local prize = Game.lastBoxPrize
    if prize then
        refs.boxStageIcon.props.kind = prize.icon or "mystery_box_open"
        refs.boxStageBadge.props.kind = "mystery_box_open"
        refs.boxStageBadge:SetVisible(true)
        refs.boxStageTag:SetText("【" .. (prize.tag or "惊喜奖励") .. "】")
        refs.boxStageTag:SetFontColor(prize.col or PAL.luck)
        refs.boxStageTitle:SetText(prize.title or "")
        local noteTxt = (prize.note and prize.note ~= "") and ("\n" .. prize.note) or ""
        refs.boxStageDesc:SetText((prize.sub or "") .. noteTxt)
    else
        refs.boxStageIcon.props.kind = "mystery_box"
        refs.boxStageBadge:SetVisible(false)
        refs.boxStageTag:SetText(cnt > 0 and "盲盒已就绪 · 点击右侧开启" or "掷出 6 点大吉 / 特定波次必掉盲盒")
        refs.boxStageTag:SetFontColor(cnt > 0 and PAL.luck or PAL.textDim)
        refs.boxStageTitle:SetText("45%装备 · 12%坐骑 · 18%英雄 · 15%地形 · 10%大奖")
        refs.boxStageDesc:SetText("装备自动入行囊随时佩戴；英雄/地形直接进卡组扩充战力")
    end
    if refs.boxDescScroll then refs.boxDescScroll:ScrollToTop() end
    refs.boxOpenBtn:SetText(cnt > 0 and ("开启盲盒 (" .. cnt .. ")") or "暂无盲盒")
    refs.boxOpenBtn:SetDisabled(cnt < 1)
    refs.boxBuyBtn:SetText(Game.isTutorial and "教学禁用" or ("购盒 · " .. cost .. "G"))
    refs.boxBuyBtn:SetDisabled(not Game.CanBuyMysteryBox())
    refs.boxGoEquipBtn:SetText("行囊·" .. tostring(#(Game.equipInventory or {})) .. " ›")
end

OpenMysteryBox = function(keepLastPrize)
    if not refs.boxOverlay then return end
    if not keepLastPrize then Game.lastBoxPrize = nil end
    refreshBoxModal()
    refs.boxOverlay:Show()
    syncModalPause()
end

local function BuildMysteryBoxModal()
    refs.boxSummary = UI.Label { text = "", fontSize = 13, fontWeight = "bold", fontColor = PAL.text }
    refs.boxStageIcon = Views.Icon { kind = "mystery_box", fill = true, size = 136 }
    refs.boxStageBadge = Views.Icon { kind = "mystery_box_open", size = 30, position = "absolute", top = 4, right = 8 }
    refs.boxStageTag = UI.Label { text = "", fontSize = 13, fontWeight = "bold", fontColor = PAL.luck, width = "100%", height = 20, textAlign = "center" }
    refs.boxStageTitle = UI.Label { text = "", fontSize = 14, fontWeight = "bold", fontColor = PAL.text, width = "100%", height = 22, textAlign = "center" }
    refs.boxStageDesc = UI.Label { text = "", fontSize = 11, fontColor = PAL.textDim, width = "100%", textAlign = "center", whiteSpace = "normal", lineHeight = 1.24 }
    refs.boxDescScroll = UI.ScrollView {
        width = "100%", height = 60, flexShrink = 0, scrollY = true, overflow = "hidden",
        children = { refs.boxStageDesc },
    }

    local close = function()
        refs.boxOverlay:Hide()
        syncModalPause()
    end
    refs.boxGoEquipBtn = GameButton { text = "行囊·0 ›", variant = "secondary", width = 104, minHeight = 30, height = 30, padH = 8, padV = 2, fontSize = 12,
        onClick = function() close(); OpenEquipModal() end }
    refs.boxBuyBtn = GameButton { text = "购盒 · 15G", variant = "green", grow = 1, height = 46, padH = 6, fontSize = 14,
        onClick = function()
            local ok, msg = Game.BuyMysteryBox()
            if ok then
                Game.lastBoxPrize = nil
                refreshBoxModal()
            else
                Screens.ShowToast(msg, false)
            end
        end }
    refs.boxOpenBtn = GameButton { text = "开启盲盒 (1)", variant = "primary", grow = 1, height = 46, padH = 6, fontSize = 14,
        onClick = function()
            local ok, res = Game.OpenMysteryBox()
            if ok then
                Audio.Play("combo")
                refreshBoxModal()
            else
                Screens.ShowToast(res, false)
            end
        end }

    local card = ModalCard(498, {
        UI.Row { width = "100%", height = 38, flexShrink = 0, alignItems = "center", gap = 8, children = {
            Views.Icon { kind = "mystery_box", size = 26 },
            UI.Label { text = "惊喜盲盒 · 随机开宝", fontSize = 19, fontWeight = "bold", fontColor = PAL.luck },
            UI.Spacer(),
            CloseBtn(close),
        } },
        FramedBox("ui_cell", SLICE_CELL, 10, {
            width = "100%", height = 42, flexShrink = 0,
            flexDirection = "row", alignItems = "center", justifyContent = "space-between", paddingHorizontal = 10,
        }, {
            refs.boxSummary,
            refs.boxGoEquipBtn,
        }),
        FramedBox("ui_cell_selected", SLICE_CELL, 12, {
            width = "100%", height = 292, flexShrink = 0,
            flexDirection = "column", alignItems = "center", justifyContent = "space-between", gap = 6, paddingHorizontal = 8, paddingVertical = 8, overflow = "hidden",
        }, {
            UI.Panel {
                width = "100%", height = 146, flexShrink = 0,
                justifyContent = "center", alignItems = "center", backgroundColor = TRANSPARENT, borderWidth = 0,
                children = { refs.boxStageIcon, refs.boxStageBadge },
            },
            UI.Column {
                width = "100%", height = 122, flexShrink = 0,
                backgroundColor = CAPTION_BG, borderRadius = 8, paddingHorizontal = 10, paddingVertical = 7,
                justifyContent = "flex-start", alignItems = "center", gap = 3, overflow = "hidden",
                children = {
                    refs.boxStageTag,
                    refs.boxStageTitle,
                    refs.boxDescScroll,
                },
            },
        }),
        UI.Row { width = "100%", height = 46, flexShrink = 0, gap = 10, children = {
            refs.boxBuyBtn,
            refs.boxOpenBtn,
        } },
    })
    refs.boxOverlay = Overlay(card, close)
    return refs.boxOverlay
end

---------------------------------------------------------------------------
-- 3. 图鉴百科（双页签：骰型组合 3×3 / 英雄数值 3×3 + 1~3★详情直达）
---------------------------------------------------------------------------
local combosTab = "combos"
local comboSelIdx = 1
local comboHeroSelIdx = 1
local comboHeroPage = 1
local HERO_PAGE_SIZE = 9

local function refreshCombosModal()
    if not refs.comboOverlay then return end
    local isCombos = combosTab == "combos"
    refs.comboGrid:SetVisible(isCombos)
    refs.comboHeroWrap:SetVisible(not isCombos)
    applyBtnVariant(refs.comboTabCombos, isCombos and "primary" or "secondary")
    applyBtnVariant(refs.comboTabHeroes, isCombos and "secondary" or "primary")
    refs.comboDetailGlyph:SetVisible(isCombos)
    refs.comboDetailHeroIcon:SetVisible(not isCombos)
    refs.comboDetailTag:SetVisible(isCombos)
    refs.comboHeroMoreBtn:SetVisible(not isCombos)

    if isCombos then
        local key = Config.COMBO_ORDER[comboSelIdx]
        for k, cell in ipairs(refs.comboCells) do
            cell.frame.props.variant = (k == comboSelIdx) and "ui_cell_selected" or "ui_cell"
        end
        refs.comboDetailGlyph.props.combo = key
        refs.comboDetailName:SetText(Config.COMBOS[key].name)
        refs.comboDetailTag:SetText(Config.COMBOS[key].short)
        refs.comboDetailDesc:SetText(Config.COMBOS[key].desc)
    else
        local totalH = #Config.UNIT_RANK_ORDER
        local totalPages = math.max(1, math.ceil(totalH / HERO_PAGE_SIZE))
        comboHeroPage = math.max(1, math.min(totalPages, comboHeroPage))
        local rKey = Config.UNIT_RANK_ORDER[comboHeroSelIdx]
        local rk = Config.RANKS[rKey]
        local uKey = rk and rk.unit or "sword"
        local u = Config.UNITS[uKey]
        local s = Config.HeroStarStats(uKey, 1)
        for slot = 1, HERO_PAGE_SIZE do
            local realIdx = (comboHeroPage - 1) * HERO_PAGE_SIZE + slot
            local cell = refs.comboHeroCells[slot]
            local rr = Config.UNIT_RANK_ORDER[realIdx]
            local rkSlot = rr and Config.RANKS[rr]
            local ukSlot = rkSlot and rkSlot.unit
            local uSlot = ukSlot and Config.UNITS[ukSlot]
            if uSlot then
                cell.icon.props.kind = ukSlot
                cell.rank:SetText(rr)
                cell.name:SetText(uSlot.name)
                cell.frame.props.variant = (realIdx == comboHeroSelIdx) and "ui_cell_selected" or "ui_cell"
                cell.panel:SetStyle({ opacity = 1, pointerEvents = "auto" })
            else
                cell.panel:SetStyle({ opacity = 0, pointerEvents = "none" })
            end
        end
        refs.comboHeroPageLbl:SetText(string.format("第 %d/%d 页（共%d位）", comboHeroPage, totalPages, totalH))
        refs.comboHeroPrevBtn:SetDisabled(comboHeroPage <= 1)
        refs.comboHeroNextBtn:SetDisabled(comboHeroPage >= totalPages)
        refs.comboDetailHeroIcon.props.kind = uKey
        refs.comboDetailName:SetText((u.name or "") .. " · " .. (u.archetype or ""))
        refs.comboDetailDesc:SetText(string.format("牌 %s · 1★ HP %d / ATK %d / %.2f/s｜%s",
            rKey, s and s.hp or 0, s and s.atk or 0, s and s.aps or 0, u.skillDesc or u.desc or ""))
    end
end

local function BuildCombos()
    refs.comboCells = {}
    local cells = {}
    for i, key in ipairs(Config.COMBO_ORDER) do
        local info = Config.COMBOS[key]
        local frame = CellFrame(10)
        local panel = UI.Panel {
            height = 104, backgroundColor = TRANSPARENT, borderWidth = 0, overflow = "hidden",
            onClick = function() clickSfx(); comboSelIdx = i; refreshCombosModal() end,
            children = {
                frame,
                Views.ComboGlyph { combo = key, position = "absolute", top = 16, left = 6, right = 6, bottom = 24 },
                UI.Panel {
                    position = "absolute", top = 5, right = 5,
                    backgroundColor = BADGE_BG, borderRadius = 5, borderWidth = 0,
                    paddingHorizontal = 5, paddingVertical = 2,
                    justifyContent = "center", alignItems = "center",
                    children = { UI.Label { text = info.short, fontSize = 10, fontWeight = "bold", fontColor = PAL.luck, textAlign = "center" } },
                },
                UI.Panel {
                    position = "absolute", left = 4, right = 4, bottom = 4, height = 22,
                    backgroundColor = CAPTION_BG, borderRadius = 5, borderWidth = 0,
                    paddingHorizontal = 4, justifyContent = "center", alignItems = "center",
                    children = { UI.Label { text = info.name, fontSize = 11, fontWeight = "bold", fontColor = PAL.text, width = "100%", textAlign = "center" } },
                },
            },
        }
        refs.comboCells[i] = { panel = panel, frame = frame }
        cells[i] = panel
    end
    refs.comboGrid = FixedGrid(3, 8, cells)

    refs.comboHeroCells = {}
    local hCells = {}
    for slot = 1, HERO_PAGE_SIZE do
        local frame = CellFrame(10)
        local icon = Views.Icon { kind = "sword", fill = true, position = "absolute", top = 5, left = 5, right = 5, bottom = 22 }
        local rankLbl = UI.Label { text = "", fontSize = 10, fontWeight = "bold", fontColor = PAL.luck, textAlign = "center" }
        local nameLbl = UI.Label { text = "", fontSize = 11, fontWeight = "bold", fontColor = PAL.text, width = "100%", textAlign = "center" }
        local panel = UI.Panel {
            height = 90, backgroundColor = TRANSPARENT, borderWidth = 0, overflow = "hidden",
            onClick = function()
                local realIdx = (comboHeroPage - 1) * HERO_PAGE_SIZE + slot
                if realIdx <= #Config.UNIT_RANK_ORDER then
                    clickSfx()
                    comboHeroSelIdx = realIdx
                    refreshCombosModal()
                end
            end,
            children = {
                frame,
                icon,
                UI.Panel {
                    position = "absolute", top = 5, right = 5,
                    backgroundColor = BADGE_BG, borderRadius = 5, borderWidth = 0,
                    paddingHorizontal = 5, paddingVertical = 2,
                    justifyContent = "center", alignItems = "center",
                    children = { rankLbl },
                },
                UI.Panel {
                    position = "absolute", left = 4, right = 4, bottom = 4, height = 22,
                    backgroundColor = CAPTION_BG, borderRadius = 5, borderWidth = 0,
                    paddingHorizontal = 4, justifyContent = "center", alignItems = "center",
                    children = { nameLbl },
                },
            },
        }
        refs.comboHeroCells[slot] = { panel = panel, frame = frame, icon = icon, rank = rankLbl, name = nameLbl }
        hCells[slot] = panel
    end
    local comboHeroGrid = FixedGrid(3, 8, hCells)
    refs.comboHeroPrevBtn = GameButton { text = "‹ 上页", variant = "secondary", width = 74, minHeight = 30, height = 30, padH = 6, fontSize = 12,
        onClick = function()
            if comboHeroPage > 1 then
                comboHeroPage = comboHeroPage - 1
                comboHeroSelIdx = (comboHeroPage - 1) * HERO_PAGE_SIZE + 1
                refreshCombosModal()
            end
        end }
    refs.comboHeroPageLbl = UI.Label { text = "第 1/2 页", fontSize = 12, fontWeight = "bold", fontColor = PAL.luck, flexGrow = 1, textAlign = "center" }
    refs.comboHeroNextBtn = GameButton { text = "下页 ›", variant = "secondary", width = 74, minHeight = 30, height = 30, padH = 6, fontSize = 12,
        onClick = function()
            local maxP = math.max(1, math.ceil(#Config.UNIT_RANK_ORDER / HERO_PAGE_SIZE))
            if comboHeroPage < maxP then
                comboHeroPage = comboHeroPage + 1
                comboHeroSelIdx = (comboHeroPage - 1) * HERO_PAGE_SIZE + 1
                refreshCombosModal()
            end
        end }
    refs.comboHeroWrap = UI.Column {
        width = "100%", height = 328, gap = 8,
        children = {
            comboHeroGrid,
            UI.Row { width = "100%", height = 30, alignItems = "center", gap = 8, children = {
                refs.comboHeroPrevBtn, refs.comboHeroPageLbl, refs.comboHeroNextBtn,
            } },
        },
    }
    refs.comboHeroWrap:Hide()

    refs.comboTabCombos = GameButton { text = "骰型组合", variant = "primary", width = "48.8%", minHeight = 38, height = 40, fontSize = 14,
        onClick = function() combosTab = "combos"; refreshCombosModal() end }
    refs.comboTabHeroes = GameButton { text = "英雄数值", variant = "secondary", width = "48.8%", minHeight = 38, height = 40, fontSize = 14,
        onClick = function() combosTab = "heroes"; refreshCombosModal() end }

    refs.comboDetailGlyph = Views.ComboGlyph { combo = "pair", width = "100%", height = "100%" }
    refs.comboDetailHeroIcon = Views.Icon { kind = "sword", fill = true, width = "100%", height = "100%" }
    refs.comboDetailHeroIcon:Hide()
    local detailArtWrap = UI.Panel {
        width = "100%", height = "100%", borderWidth = 0, backgroundColor = TRANSPARENT,
        justifyContent = "center", alignItems = "center",
        children = { refs.comboDetailGlyph, refs.comboDetailHeroIcon },
    }
    refs.comboDetailName = UI.Label { text = "", fontSize = 14, fontWeight = "bold", fontColor = PAL.luck }
    refs.comboDetailTag = UI.Label { text = "", fontSize = 12, fontWeight = "bold", fontColor = PAL.good, flexShrink = 0 }
    refs.comboHeroMoreBtn = GameButton {
        text = "1~3★详情 ›", variant = "primary", width = 94, minHeight = 26, height = 26, padH = 6, padV = 2, fontSize = 11,
        onClick = function()
            local rKey = Config.UNIT_RANK_ORDER[comboHeroSelIdx]
            local rk = Config.RANKS[rKey]
            OpenHeroDetail(rk and rk.unit or "sword", 1)
        end,
    }
    refs.comboHeroMoreBtn:Hide()
    refs.comboDetailDesc = UI.Label { text = "", fontSize = 12, fontColor = PAL.text, whiteSpace = "normal", lineHeight = 1.3, width = "100%" }

    local close = function()
        refs.comboOverlay:Hide()
        syncModalPause()
    end
    local comboDetailBox = DetailBox(112, detailArtWrap, {
        UI.Panel { flexGrow = 1, flexBasis = 0, minWidth = 0, overflow = "hidden", children = { refs.comboDetailName } },
        refs.comboDetailTag,
        refs.comboHeroMoreBtn,
    }, refs.comboDetailDesc)
    local card = ModalCard(618, {
        UI.Row { width = "100%", height = 40, flexShrink = 0, alignItems = "center", children = {
            UI.Label { text = "图鉴百科", fontSize = 20, fontWeight = "bold", fontColor = PAL.luck },
            UI.Spacer(),
            CloseBtn(close),
        } },
        UI.Row { width = "100%", height = 40, flexShrink = 0, justifyContent = "space-between", alignItems = "center", children = {
            refs.comboTabCombos, refs.comboTabHeroes,
        } },
        UI.Panel { width = "100%", height = 328, flexShrink = 0, children = { refs.comboGrid, refs.comboHeroWrap } },
        comboDetailBox,
    })
    refs.comboOverlay = Overlay(card, close)
    return refs.comboOverlay
end

local function OpenCombos(tab)
    combosTab = tab or "combos"
    refreshCombosModal()
    if Game.state == "prep" or Game.state == "battle" then
        Game.paused = true
        Game.dirty = true
    end
    refs.comboOverlay:Show()
end

---------------------------------------------------------------------------
-- 4. 藏宝阁（3 页签：英雄图鉴 3×3 / 硬币图鉴 3×3 / 棋子外观 3 选，同窗尺寸恒定）
---------------------------------------------------------------------------
local codexTab = "heroes"
local heroCodexSelIdx = 1
local heroCodexPage = 1
local coinSelIdx = 1
local skinSelIdx = 1

local function refreshCodex()
    refs.codexMedals:SetText(tostring(Game.meta.medals or 0))
    local isHeroes = codexTab == "heroes"
    local isCoins = codexTab == "coins"
    local isSkins = codexTab == "skins"
    refs.codexHeroesWrap:SetVisible(isHeroes)
    refs.codexCoinsGrid:SetVisible(isCoins)
    refs.codexSkinsGrid:SetVisible(isSkins)
    applyBtnVariant(refs.codexTabHeroes, isHeroes and "primary" or "secondary")
    applyBtnVariant(refs.codexTabCoins, isCoins and "primary" or "secondary")
    applyBtnVariant(refs.codexTabSkins, isSkins and "primary" or "secondary")

    if isHeroes then
        local totalH = #Config.UNIT_RANK_ORDER
        local totalPages = math.max(1, math.ceil(totalH / HERO_PAGE_SIZE))
        heroCodexPage = math.max(1, math.min(totalPages, heroCodexPage))
        local rKey = Config.UNIT_RANK_ORDER[heroCodexSelIdx]
        local rk = Config.RANKS[rKey]
        local uKey = rk and rk.unit or "sword"
        local u = Config.UNITS[uKey]
        local s = Config.HeroStarStats(uKey, 1)
        for slot = 1, HERO_PAGE_SIZE do
            local realIdx = (heroCodexPage - 1) * HERO_PAGE_SIZE + slot
            local c = refs.codexHeroCells[slot]
            local rr = Config.UNIT_RANK_ORDER[realIdx]
            local rkSlot = rr and Config.RANKS[rr]
            local ukSlot = rkSlot and rkSlot.unit
            local uSlot = ukSlot and Config.UNITS[ukSlot]
            if uSlot then
                c.icon.props.kind = ukSlot
                c.rank:SetText(rr)
                c.name:SetText(uSlot.name)
                c.frame.props.variant = (realIdx == heroCodexSelIdx) and "ui_cell_selected" or "ui_cell"
                c.panel:SetStyle({ opacity = 1, pointerEvents = "auto" })
            else
                c.panel:SetStyle({ opacity = 0, pointerEvents = "none" })
            end
        end
        refs.codexHeroPageLbl:SetText(string.format("第 %d/%d 页（共%d位）", heroCodexPage, totalPages, totalH))
        refs.codexHeroPrevBtn:SetDisabled(heroCodexPage <= 1)
        refs.codexHeroNextBtn:SetDisabled(heroCodexPage >= totalPages)
        refs.codexDetailIcon.props.kind = uKey
        refs.codexDetailIcon.props.dimmed = false
        refs.codexDetailName:SetText((u.name or "") .. " · " .. (u.archetype or ""))
        refs.codexDetailTag:SetText(rKey .. " · " .. (u.starter and "初始" or "进货"))
        refs.codexDetailDesc:SetText(string.format("1★ HP %d / ATK %d / %.2f/s｜%s",
            s and s.hp or 0, s and s.atk or 0, s and s.aps or 0, u.skillDesc or u.desc or ""))
        refs.codexActionBtn:SetText("1★~3★ 数值技能")
        refs.codexActionBtn:SetDisabled(false)
    elseif isCoins then
        for i, key in ipairs(Config.COIN_ORDER) do
            local def = Config.COINS[key]
            local unlocked = Game.meta.unlockedCoins[key] == true
            local c = refs.coinCells[i]
            c.frame.props.variant = (i == coinSelIdx) and "ui_cell_selected" or "ui_cell"
            c.icon.props.dimmed = not unlocked
            c.status:SetText(unlocked and "已解锁" or ((def.unlockCost or 0) .. "徽章"))
            c.status:SetFontColor(unlocked and PAL.good or PAL.luck)
        end
        local key = Config.COIN_ORDER[coinSelIdx]
        local def = Config.COINS[key]
        local unlocked = Game.meta.unlockedCoins[key] == true
        local cnt = Game.meta.coinCounts[key] or 0
        refs.codexDetailIcon.props.kind = "coin_" .. key
        refs.codexDetailIcon.props.dimmed = not unlocked
        refs.codexDetailName:SetText(def.name)
        refs.codexDetailTag:SetText(unlocked and ("投出" .. cnt .. "次") or "未解锁")
        refs.codexDetailDesc:SetText("正面：" .. def.heads .. " · 反面：" .. def.tails .. (def.desc and ("。" .. def.desc) or ""))
        if unlocked then
            refs.codexActionBtn:SetText("已加入奖池")
            refs.codexActionBtn:SetDisabled(true)
        else
            refs.codexActionBtn:SetText("解锁·" .. (def.unlockCost or 0))
            refs.codexActionBtn:SetDisabled((Game.meta.medals or 0) < (def.unlockCost or 0))
        end
    else
        for i, sk in ipairs(Config.SKINS) do
            local owned = Game.meta.unlockedSkins[sk.id] == true
            local active = Game.meta.activeSkin == sk.id
            local c = refs.skinCells[i]
            c.frame.props.variant = (i == skinSelIdx) and "ui_cell_selected" or "ui_cell"
            c.status:SetText(active and "使用中" or (owned and "已拥有" or (sk.cost .. "徽章")))
            c.status:SetFontColor(active and PAL.luck or (owned and PAL.good or PAL.textDim))
        end
        local sk = Config.SKINS[skinSelIdx]
        local owned = Game.meta.unlockedSkins[sk.id] == true
        local active = Game.meta.activeSkin == sk.id
        refs.codexDetailIcon.props.kind = (skinSelIdx == 1) and "sword" or (skinSelIdx == 2 and "unit_sword_awaken" or "unit_mage_awaken")
        refs.codexDetailIcon.props.dimmed = false
        refs.codexDetailName:SetText(sk.name)
        refs.codexDetailTag:SetText(active and "已装备" or (owned and "可装备" or "未解锁"))
        refs.codexDetailDesc:SetText(sk.desc)
        if active then
            refs.codexActionBtn:SetText("当前已装备")
            refs.codexActionBtn:SetDisabled(true)
        elseif owned then
            refs.codexActionBtn:SetText("装备外观")
            refs.codexActionBtn:SetDisabled(false)
        else
            refs.codexActionBtn:SetText("解锁·" .. sk.cost)
            refs.codexActionBtn:SetDisabled((Game.meta.medals or 0) < sk.cost)
        end
    end
end

local function BuildCodex()
    refs.codexHeroCells = {}
    local hCells = {}
    for slot = 1, HERO_PAGE_SIZE do
        local frame = CellFrame(10)
        local icon = Views.Icon { kind = "sword", fill = true, position = "absolute", top = 5, left = 5, right = 5, bottom = 22 }
        local rankLbl = UI.Label { text = "", fontSize = 10, fontWeight = "bold", fontColor = PAL.luck, textAlign = "center" }
        local nameLbl = UI.Label { text = "", fontSize = 11, fontWeight = "bold", fontColor = PAL.text, width = "100%", textAlign = "center" }
        local panel = UI.Panel {
            height = 88, backgroundColor = TRANSPARENT, borderWidth = 0, overflow = "hidden",
            onClick = function()
                local realIdx = (heroCodexPage - 1) * HERO_PAGE_SIZE + slot
                if realIdx <= #Config.UNIT_RANK_ORDER then
                    clickSfx(); heroCodexSelIdx = realIdx; refreshCodex()
                end
            end,
            children = {
                frame,
                icon,
                UI.Panel {
                    position = "absolute", top = 5, right = 5,
                    backgroundColor = BADGE_BG, borderRadius = 5, borderWidth = 0,
                    paddingHorizontal = 5, paddingVertical = 2,
                    justifyContent = "center", alignItems = "center",
                    children = { rankLbl },
                },
                UI.Panel {
                    position = "absolute", left = 4, right = 4, bottom = 4, height = 22,
                    backgroundColor = CAPTION_BG, borderRadius = 5, borderWidth = 0,
                    paddingHorizontal = 4, justifyContent = "center", alignItems = "center",
                    children = { nameLbl },
                },
            },
        }
        refs.codexHeroCells[slot] = { panel = panel, frame = frame, icon = icon, rank = rankLbl, name = nameLbl }
        hCells[slot] = panel
    end
    local codexHeroesGrid = FixedGrid(3, 8, hCells)
    refs.codexHeroPrevBtn = GameButton { text = "‹ 上页", variant = "secondary", width = 74, minHeight = 30, height = 30, padH = 6, fontSize = 12,
        onClick = function()
            if heroCodexPage > 1 then
                heroCodexPage = heroCodexPage - 1
                heroCodexSelIdx = (heroCodexPage - 1) * HERO_PAGE_SIZE + 1
                refreshCodex()
            end
        end }
    refs.codexHeroPageLbl = UI.Label { text = "第 1/2 页", fontSize = 12, fontWeight = "bold", fontColor = PAL.luck, flexGrow = 1, textAlign = "center" }
    refs.codexHeroNextBtn = GameButton { text = "下页 ›", variant = "secondary", width = 74, minHeight = 30, height = 30, padH = 6, fontSize = 12,
        onClick = function()
            local maxP = math.max(1, math.ceil(#Config.UNIT_RANK_ORDER / HERO_PAGE_SIZE))
            if heroCodexPage < maxP then
                heroCodexPage = heroCodexPage + 1
                heroCodexSelIdx = (heroCodexPage - 1) * HERO_PAGE_SIZE + 1
                refreshCodex()
            end
        end }
    refs.codexHeroesWrap = UI.Column {
        width = "100%", height = 322, gap = 8,
        children = {
            codexHeroesGrid,
            UI.Row { width = "100%", height = 30, alignItems = "center", gap = 8, children = {
                refs.codexHeroPrevBtn, refs.codexHeroPageLbl, refs.codexHeroNextBtn,
            } },
        },
    }

    refs.coinCells = {}
    local cCells = {}
    for i, key in ipairs(Config.COIN_ORDER) do
        local def = Config.COINS[key]
        local frame = CellFrame(10)
        local icon = Views.Icon { kind = "coin_" .. key, fill = true, position = "absolute", top = 5, left = 5, right = 5, bottom = 22 }
        local name = UI.Label { text = def.name, fontSize = 11, fontWeight = "bold", fontColor = PAL.text, width = "100%", textAlign = "center" }
        local status = UI.Label { text = "", fontSize = 10, fontWeight = "bold", fontColor = PAL.good, textAlign = "center" }
        local panel = UI.Panel {
            height = 102, backgroundColor = TRANSPARENT, borderWidth = 0, overflow = "hidden",
            onClick = function() clickSfx(); coinSelIdx = i; refreshCodex() end,
            children = {
                frame,
                icon,
                UI.Panel {
                    position = "absolute", top = 5, right = 5,
                    backgroundColor = BADGE_BG, borderRadius = 5, borderWidth = 0,
                    paddingHorizontal = 5, paddingVertical = 2,
                    justifyContent = "center", alignItems = "center",
                    children = { status },
                },
                UI.Panel {
                    position = "absolute", left = 4, right = 4, bottom = 4, height = 22,
                    backgroundColor = CAPTION_BG, borderRadius = 5, borderWidth = 0,
                    paddingHorizontal = 4, justifyContent = "center", alignItems = "center",
                    children = { name },
                },
            },
        }
        refs.coinCells[i] = { panel = panel, frame = frame, icon = icon, status = status }
        cCells[i] = panel
    end
    refs.codexCoinsGrid = FixedGrid(3, 8, cCells)
    refs.codexCoinsGrid:Hide()

    refs.skinCells = {}
    local sCells = {}
    local previewIcons = { "sword", "unit_sword_awaken", "unit_mage_awaken" }
    for i, sk in ipairs(Config.SKINS) do
        local frame = CellFrame(12)
        local icon = Views.Icon { kind = previewIcons[i], fill = true, position = "absolute", top = 12, left = 4, right = 4, bottom = 28 }
        local name = UI.Label { text = sk.name, fontSize = 12, fontWeight = "bold", fontColor = PAL.text, width = "100%", textAlign = "center" }
        local status = UI.Label { text = "", fontSize = 10, fontWeight = "bold", fontColor = PAL.luck, textAlign = "center" }
        local panel = UI.Panel {
            height = 174, backgroundColor = TRANSPARENT, borderWidth = 0, overflow = "hidden",
            onClick = function() clickSfx(); skinSelIdx = i; refreshCodex() end,
            children = {
                frame,
                icon,
                UI.Panel {
                    position = "absolute", top = 5, right = 5,
                    backgroundColor = BADGE_BG, borderRadius = 5, borderWidth = 0,
                    paddingHorizontal = 5, paddingVertical = 2,
                    justifyContent = "center", alignItems = "center",
                    children = { status },
                },
                UI.Panel {
                    position = "absolute", left = 4, right = 4, bottom = 5, height = 24,
                    backgroundColor = CAPTION_BG, borderRadius = 5, borderWidth = 0,
                    paddingHorizontal = 4, justifyContent = "center", alignItems = "center",
                    children = { name },
                },
            },
        }
        refs.skinCells[i] = { panel = panel, frame = frame, status = status }
        sCells[i] = panel
    end
    local skinsGrid = FixedGrid(3, 8, sCells)
    refs.codexSkinsGrid = UI.Panel {
        width = "100%", height = 322, justifyContent = "center", alignItems = "center",
        children = { skinsGrid },
    }
    refs.codexSkinsGrid:Hide()

    refs.codexMedals = NumLabel(15, PAL.luck)
    refs.codexTabHeroes = GameButton { text = "英雄图鉴", variant = "primary", width = "31.8%", minHeight = 38, height = 40, padH = 4, fontSize = 13,
        onClick = function() codexTab = "heroes"; refreshCodex() end }
    refs.codexTabCoins = GameButton { text = "硬币图鉴", variant = "secondary", width = "31.8%", minHeight = 38, height = 40, padH = 4, fontSize = 13,
        onClick = function() codexTab = "coins"; refreshCodex() end }
    refs.codexTabSkins = GameButton { text = "棋子外观", variant = "secondary", width = "31.8%", minHeight = 38, height = 40, padH = 4, fontSize = 13,
        onClick = function() codexTab = "skins"; refreshCodex() end }

    refs.codexDetailIcon = Views.Icon { kind = "sword", fill = true, width = "100%", height = "100%" }
    refs.codexDetailName = UI.Label { text = "", fontSize = 15, fontWeight = "bold", fontColor = PAL.luck }
    refs.codexDetailTag = UI.Label { text = "", fontSize = 12, fontWeight = "bold", fontColor = PAL.good, flexShrink = 0 }
    refs.codexDetailDesc = UI.Label { text = "", fontSize = 12, fontColor = PAL.text, whiteSpace = "normal", lineHeight = 1.3, width = "100%" }

    refs.codexActionBtn = GameButton { text = "1★~3★ 数值技能", variant = "primary", grow = 2, height = 46, fontSize = 14,
        onClick = function()
            if codexTab == "heroes" then
                local rKey = Config.UNIT_RANK_ORDER[heroCodexSelIdx]
                local rk = Config.RANKS[rKey]
                OpenHeroDetail(rk and rk.unit or "sword", 1)
                return
            elseif codexTab == "coins" then
                local ok, msg = Game.UnlockCoin(Config.COIN_ORDER[coinSelIdx])
                Screens.ShowToast(msg, ok)
            else
                local ok, msg = Game.SelectSkin(Config.SKINS[skinSelIdx].id)
                Screens.ShowToast(msg, ok)
            end
            refreshCodex()
        end }

    local close = function()
        refs.codexOverlay:Hide()
        syncModalPause()
    end
    local codexDetailBox = DetailBox(102, refs.codexDetailIcon, {
        UI.Panel { flexGrow = 1, flexBasis = 0, minWidth = 0, overflow = "hidden", children = { refs.codexDetailName } },
        refs.codexDetailTag,
    }, refs.codexDetailDesc)
    local card = ModalCard(644, {
        UI.Row { width = "100%", height = 40, flexShrink = 0, alignItems = "center", children = {
            UI.Label { text = "藏宝阁", fontSize = 20, fontWeight = "bold", fontColor = PAL.luck },
            UI.Spacer(),
            FramedBox("ui_cell", SLICE_CELL, 10, { height = 32, marginRight = 8, paddingHorizontal = 12, flexDirection = "row", alignItems = "center", gap = 4 }, {
                Views.Icon { kind = "star", size = 18 }, refs.codexMedals,
            }),
            CloseBtn(close),
        } },
        UI.Row { width = "100%", height = 42, flexShrink = 0, justifyContent = "space-between", alignItems = "center", children = {
            refs.codexTabHeroes, refs.codexTabCoins, refs.codexTabSkins,
        } },
        UI.Panel { width = "100%", height = 322, flexShrink = 0, children = {
            refs.codexHeroesWrap, refs.codexCoinsGrid, refs.codexSkinsGrid,
        } },
        codexDetailBox,
        UI.Row { width = "100%", height = 46, flexShrink = 0, gap = 10, children = {
            GameButton { text = "返回", variant = "secondary", grow = 1, height = 46, fontSize = 15, onClick = close },
            refs.codexActionBtn,
        } },
    })
    refs.codexOverlay = Overlay(card, close)
    return refs.codexOverlay
end

local function OpenCodex(tab)
    if tab then codexTab = tab end
    refreshCodex()
    refs.codexOverlay:Show()
end

---------------------------------------------------------------------------
-- 5. 更新公告弹窗（倒序卡片 + 最新高亮 + 点击消红点）
---------------------------------------------------------------------------
local function BuildUpdateNotes()
    local cards = {}
    for idx, entry in ipairs(UpdateNotes.entries) do
        local isLatest = idx == 1
        local rows = {}
        for _, txt in ipairs(entry.items or {}) do
            rows[#rows + 1] = UI.Row {
                width = "100%", alignItems = "flex-start", gap = 6,
                children = {
                    UI.Label { text = "•", fontSize = 14, fontColor = isLatest and PAL.luck or PAL.textDim, flexShrink = 0 },
                    UI.Panel { flexGrow = 1, flexBasis = 0, flexShrink = 1, minWidth = 0, children = {
                        UI.Label { text = txt, fontSize = 14, fontColor = PAL.text, whiteSpace = "normal", lineHeight = 1.32, width = "100%" },
                    } },
                },
            }
        end
        local headerChildren = {
            UI.Label { text = entry.date or "", fontSize = 13, fontWeight = "bold", fontColor = isLatest and PAL.luck or PAL.textDim, flexShrink = 0 },
            UI.Panel { flexGrow = 1, flexBasis = 0, minWidth = 0, overflow = "hidden", children = {
                UI.Label { text = entry.title or "", fontSize = 15, fontWeight = "bold", fontColor = PAL.text, width = "100%" },
            } },
        }
        if isLatest then
            headerChildren[#headerChildren + 1] = UI.Label { text = "最新", fontSize = 12, fontWeight = "bold", fontColor = PAL.luck, flexShrink = 0 }
        end
        cards[#cards + 1] = FramedBox(isLatest and "ui_cell_selected" or "ui_cell", SLICE_CELL, 10, {
            width = "100%", flexDirection = "column", gap = 6, padding = 12,
        }, {
            UI.Row { width = "100%", alignItems = "center", gap = 8, children = headerChildren },
            UI.Panel { width = "100%", height = 1, backgroundColor = { 228, 184, 92, 60 } },
            UI.Column { width = "100%", gap = 4, paddingVertical = 1, children = rows },
        })
    end

    local latest = UpdateNotes.Latest()
    local summaryText = latest and ("最新更新 · " .. (latest.date or "")) or "暂无更新记录"
    local close = function()
        refs.notesOverlay:Hide()
        syncModalPause()
    end
    refs.notesScroll = UI.ScrollView {
        width = "100%", height = 436, flexShrink = 0, scrollY = true, overflow = "hidden",
        children = { UI.Column { width = "100%", gap = 10, children = cards } },
    }

    local card = ModalCard(630, {
        UI.Row { width = "100%", height = 40, flexShrink = 0, alignItems = "center", children = {
            UI.Label { text = "更新公告", fontSize = 20, fontWeight = "bold", fontColor = PAL.luck },
            UI.Spacer(),
            CloseBtn(close),
        } },
        FramedBox("ui_cell", SLICE_CELL, 10, {
            width = "100%", height = 34, flexShrink = 0, flexDirection = "row", alignItems = "center", paddingHorizontal = 16,
        }, {
            UI.Label { text = summaryText, fontSize = 13, fontColor = PAL.text },
            UI.Spacer(),
            UI.Label { text = "共 " .. #UpdateNotes.entries .. " 期", fontSize = 13, fontWeight = "bold", fontColor = PAL.luck },
        }),
        refs.notesScroll,
        GameButton { text = "知道了", variant = "primary", width = "54%", minWidth = 148, height = 46, alignSelf = "center", onClick = close },
    })
    refs.notesOverlay = Overlay(card, close)
    return refs.notesOverlay
end

---------------------------------------------------------------------------
-- 5b. 经典阵容推荐弹窗（7 套成型体系：核心英雄 / 地形 / 装备红装 / 坐骑 / 平替）
---------------------------------------------------------------------------
local lineupSelIdx = 1
local LINEUP_TAB_LABELS = {
    dot_blast = "毒火核爆", aegis_thorns = "铁桶反伤", backline_carry = "后排四保",
    frost_shatter = "极寒碎冰", storm_chain = "感电电链", blood_berserk = "控血狂战", undead_swarm = "亡灵人海",
}

local function refreshLineupsModal()
    if not refs.lineupsOverlay then return end
    local l = Lineups.LIST[lineupSelIdx] or Lineups.LIST[1]
    if not l then return end
    for i, tab in ipairs(refs.lineupTabs or {}) do
        local active = (i == lineupSelIdx)
        tab.frame.props.variant = active and "ui_cell_selected" or "ui_cell"
        tab.lbl:SetFontColor(active and PAL.luck or PAL.text)
    end
    refs.lineupTitle:SetText(l.name)
    refs.lineupTag:SetText(l.tag or "经典成型")
    refs.lineupSummary:SetText(l.summary or "")

    for i = 1, 4 do
        local slot = refs.lineupHeroSlots[i]
        local uk = l.coreUnits and l.coreUnits[i]
        local u = uk and Config.UNITS[uk]
        slot.panel:SetVisible(u ~= nil)
        if u then
            slot.icon.props.kind = uk
            slot.rank:SetText(u.rank or "")
            slot.name:SetText(u.name or uk)
        end
    end

    local gears = {}
    for _, fid in ipairs(l.fields or {}) do
        local f = Config.FIELDS[fid]
        if f then gears[#gears + 1] = { icon = fid, cat = "地形", name = f.name, col = { 112, 214, 168, 255 } } end
    end
    for _, eid in ipairs(l.equips or {}) do
        local eq = Config.EQUIPS[eid]
        if eq then
            local isRelic = eq.tier == "relic"
            gears[#gears + 1] = { icon = eq.icon or eid, cat = isRelic and "红装" or "装备", name = eq.name, col = isRelic and { 255, 118, 96, 255 } or PAL.luck }
        end
    end
    for _, mid in ipairs(l.mounts or {}) do
        local mt = Config.MOUNTS[mid]
        if mt then gears[#gears + 1] = { icon = mt.icon or mid, cat = "坐骑", name = mt.name, col = { 130, 216, 255, 255 } } end
    end
    for i = 1, 8 do
        local slot = refs.lineupGearSlots[i]
        local g = gears[i]
        slot.panel:SetVisible(g ~= nil)
        if g then
            slot.icon.props.kind = g.icon
            slot.cat:SetText(g.cat)
            slot.cat:SetFontColor(g.col)
            slot.name:SetText(g.name)
        end
    end
    if refs.lineupGearRow2 then refs.lineupGearRow2:SetVisible(#gears > 4) end

    refs.lineupSubs:SetText(l.substitutes or "")
    refs.lineupTips:SetText(l.tips or "")
    if refs.lineupScroll and refs.lineupScroll.ScrollToTop then
        refs.lineupScroll:ScrollToTop()
    end
end

local function OpenLineups(idx)
    if idx and Lineups.LIST[idx] then lineupSelIdx = idx end
    refreshLineupsModal()
    refs.lineupsOverlay:Show()
    syncModalPause()
end

local function BuildLineupsModal()
    refs.lineupTabs = {}
    local row1, row2 = {}, {}
    for i, l in ipairs(Lineups.LIST) do
        local frame = CellFrame(8)
        local lbl = UI.Label { text = LINEUP_TAB_LABELS[l.id] or l.tag or l.name, fontSize = 10, fontWeight = "bold", fontColor = PAL.text, flexShrink = 1 }
        local panel = UI.Panel {
            width = (i <= 4) and "23.8%" or "32.2%", height = 32, flexShrink = 0,
            backgroundColor = TRANSPARENT, borderWidth = 0,
            flexDirection = "row", alignItems = "center", justifyContent = "center",
            paddingHorizontal = 3, gap = 2, overflow = "hidden",
            onClick = function() clickSfx(); lineupSelIdx = i; refreshLineupsModal() end,
            children = {
                frame,
                Views.Icon { kind = (l.coreUnits and l.coreUnits[1]) or "sword", size = 16 },
                lbl,
            },
        }
        refs.lineupTabs[i] = { panel = panel, frame = frame, lbl = lbl }
        if i <= 4 then row1[#row1 + 1] = panel else row2[#row2 + 1] = panel end
    end

    refs.lineupTitle = UI.Label { text = "", fontSize = 16, fontWeight = "bold", fontColor = PAL.luck }
    refs.lineupTag = UI.Label { text = "", fontSize = 11, fontWeight = "bold", fontColor = PAL.good, flexShrink = 0 }
    refs.lineupSummary = UI.Label { text = "", fontSize = 12, fontColor = PAL.text, whiteSpace = "normal", lineHeight = 1.3, width = "100%" }

    refs.lineupHeroSlots = {}
    local heroTiles = {}
    for i = 1, 4 do
        local frame = CellFrame(8)
        local icon = Views.Icon { kind = "sword", fill = true, position = "absolute", top = 4, left = 6, right = 6, bottom = 22 }
        local rank = UI.Label { text = "", fontSize = 9, fontWeight = "bold", fontColor = PAL.luck }
        local name = UI.Label { text = "", fontSize = 10, fontWeight = "bold", fontColor = PAL.text, width = "100%", textAlign = "center" }
        local panel = UI.Panel {
            width = "23.6%", height = 74, flexShrink = 0,
            backgroundColor = TRANSPARENT, borderWidth = 0, overflow = "hidden",
            children = {
                frame, icon,
                UI.Panel {
                    position = "absolute", top = 3, right = 3,
                    backgroundColor = BADGE_BG, borderRadius = 4, borderWidth = 0,
                    paddingHorizontal = 4, paddingVertical = 1,
                    children = { rank },
                },
                UI.Panel {
                    position = "absolute", left = 3, right = 3, bottom = 3, height = 20,
                    backgroundColor = CAPTION_BG, borderRadius = 4, borderWidth = 0,
                    paddingHorizontal = 2, justifyContent = "center", alignItems = "center",
                    children = { name },
                },
            },
        }
        refs.lineupHeroSlots[i] = { panel = panel, icon = icon, rank = rank, name = name }
        heroTiles[i] = panel
    end

    refs.lineupGearSlots = {}
    local gearR1, gearR2 = {}, {}
    for i = 1, 8 do
        local frame = CellFrame(8)
        local icon = Views.Icon { kind = "field_frost", fill = true, position = "absolute", top = 4, left = 6, right = 6, bottom = 22 }
        local cat = UI.Label { text = "", fontSize = 9, fontWeight = "bold", fontColor = PAL.luck }
        local name = UI.Label { text = "", fontSize = 10, fontWeight = "bold", fontColor = PAL.text, width = "100%", textAlign = "center" }
        local panel = UI.Panel {
            width = "23.6%", height = 68, flexShrink = 0,
            backgroundColor = TRANSPARENT, borderWidth = 0, overflow = "hidden",
            children = {
                frame, icon,
                UI.Panel {
                    position = "absolute", top = 3, right = 3,
                    backgroundColor = BADGE_BG, borderRadius = 4, borderWidth = 0,
                    paddingHorizontal = 4, paddingVertical = 1,
                    children = { cat },
                },
                UI.Panel {
                    position = "absolute", left = 3, right = 3, bottom = 3, height = 20,
                    backgroundColor = CAPTION_BG, borderRadius = 4, borderWidth = 0,
                    paddingHorizontal = 2, justifyContent = "center", alignItems = "center",
                    children = { name },
                },
            },
        }
        refs.lineupGearSlots[i] = { panel = panel, icon = icon, cat = cat, name = name }
        if i <= 4 then gearR1[#gearR1 + 1] = panel else gearR2[#gearR2 + 1] = panel end
    end
    refs.lineupGearRow2 = UI.Row { width = "100%", height = 70, flexShrink = 0, gap = 5, children = gearR2 }

    refs.lineupSubs = UI.Label { text = "", fontSize = 12, fontColor = PAL.text, whiteSpace = "normal", lineHeight = 1.34, width = "100%" }
    refs.lineupTips = UI.Label { text = "", fontSize = 12, fontColor = PAL.text, whiteSpace = "normal", lineHeight = 1.34, width = "100%" }

    local bodyCol = UI.Column {
        width = "100%", gap = 8, paddingBottom = 4,
        children = {
            FramedBox("ui_cell", SLICE_CELL, 10, { width = "100%", flexDirection = "column", gap = 4, padding = 10 }, {
                UI.Row { width = "100%", alignItems = "center", justifyContent = "space-between", gap = 6, children = {
                    UI.Panel { flexGrow = 1, flexBasis = 0, minWidth = 0, overflow = "hidden", children = { refs.lineupTitle } },
                    UI.Panel {
                        backgroundColor = BADGE_BG, borderRadius = 6, borderWidth = 0,
                        paddingHorizontal = 7, paddingVertical = 2,
                        children = { refs.lineupTag },
                    },
                } },
                refs.lineupSummary,
            }),
            UI.Label { text = "核心英雄组合", fontSize = 12, fontWeight = "bold", fontColor = PAL.luck },
            UI.Row { width = "100%", height = 76, flexShrink = 0, gap = 5, children = heroTiles },
            UI.Label { text = "核心地形 · 装备 · 坐骑", fontSize = 12, fontWeight = "bold", fontColor = PAL.luck },
            UI.Row { width = "100%", height = 70, flexShrink = 0, gap = 5, children = gearR1 },
            refs.lineupGearRow2,
            FramedBox("ui_cell", SLICE_CELL, 10, { width = "100%", flexDirection = "column", gap = 4, padding = 10 }, {
                UI.Label { text = "缺卡跨层平替方案", fontSize = 12, fontWeight = "bold", fontColor = PAL.good },
                refs.lineupSubs,
            }),
            FramedBox("ui_cell", SLICE_CELL, 10, { width = "100%", flexDirection = "column", gap = 4, padding = 10 }, {
                UI.Label { text = "运营站位要点", fontSize = 12, fontWeight = "bold", fontColor = PAL.luck },
                refs.lineupTips,
            }),
        },
    }
    refs.lineupScroll = UI.ScrollView { width = "100%", height = 380, flexShrink = 0, scrollY = true, overflow = "hidden", children = { bodyCol } }

    local close = function()
        refs.lineupsOverlay:Hide()
        syncModalPause()
    end
    local card = ModalCard(584, {
        UI.Row { width = "100%", height = 38, flexShrink = 0, alignItems = "center", children = {
            Views.Icon { kind = "crown", size = 22 },
            UI.Label { text = " 经典最优阵容", fontSize = 19, fontWeight = "bold", fontColor = PAL.luck },
            UI.Spacer(),
            CloseBtn(close),
        } },
        UI.Row { width = "100%", height = 32, flexShrink = 0, justifyContent = "space-between", children = row1 },
        UI.Row { width = "100%", height = 32, flexShrink = 0, justifyContent = "space-between", children = row2 },
        refs.lineupScroll,
        GameButton { text = "返回", variant = "secondary", width = "100%", height = 42, fontSize = 15, onClick = close },
    })
    refs.lineupsOverlay = Overlay(card, close)
    return refs.lineupsOverlay
end

local function OpenUpdateNotes()
    if UpdateNotes.MarkRead(Game.meta) then
        triggerSave(false)
    end
    refreshUnreadDots()
    if refs.notesScroll and refs.notesScroll.ScrollToTop then
        refs.notesScroll:ScrollToTop()
    end
    refs.notesOverlay:Show()
end

---------------------------------------------------------------------------
-- 6. 总设置弹窗（木雕羊皮纸弹窗 + 手绘黄铜绿宝石开关 + 双端存档 + 礼包兑换）
---------------------------------------------------------------------------
local function BuildSettings()
    refs.toggleMusic = Views.FantasyToggle {
        value = Save.prefs.music,
        onChange = function(_, val)
            clickSfx()
            Save.prefs.music = val
            Save.SavePrefs()
            Audio.ApplySettings(Save.prefs)
            syncSettingsViews()
        end,
    }
    refs.toggleSfx = Views.FantasyToggle {
        value = Save.prefs.sfx,
        onChange = function(_, val)
            Save.prefs.sfx = val
            Save.SavePrefs()
            Audio.ApplySettings(Save.prefs)
            if val then clickSfx() end
            syncSettingsViews()
        end,
    }
    refs.toggleVib = Views.FantasyToggle {
        value = Save.prefs.vibrate,
        onChange = function(_, val)
            clickSfx()
            Save.prefs.vibrate = val
            Save.SavePrefs()
            Audio.ApplySettings(Save.prefs)
            syncSettingsViews()
        end,
    }

    refs.saveLocalStatus = UI.Label { text = "尚未保存", fontSize = 11, fontWeight = "bold", fontColor = PARCH_GOOD }
    refs.saveCloudStatus = UI.Label { text = "尚未保存", fontSize = 11, fontWeight = "bold", fontColor = PARCH_GOOD }
    refs.saveNowBtn = GameButton { text = "保存游戏", variant = "secondary",
        width = "100%", height = 30, minHeight = 30, fontSize = 12, padH = 8,
        onClick = function(w)
            w:SetDisabled(true)
            refs.saveCloudStatus:SetText("正在保存…")
            refs.saveCloudStatus:SetFontColor(PARCH_WARN)
            triggerSave(true, function(okL, okC)
                w:SetDisabled(false)
                if okL then
                    if okC == true then
                        Screens.ShowToast("存档已保存", true)
                    elseif Save.cloudState == "off" then
                        Screens.ShowToast("本地存档已保存（未登录云端）", true)
                    else
                        Screens.ShowToast("本地已存，云端保存失败", false)
                    end
                else
                    Screens.ShowToast("本地保存失败", false)
                end
            end)
        end }
    refs.loadCloudBtn = GameButton { text = "读取云档", variant = "secondary",
        width = "100%", height = 30, minHeight = 30, fontSize = 12, padH = 8,
        onClick = function(w)
            w:SetDisabled(true)
            Save.FetchCloud(function(ok, env)
                w:SetDisabled(false)
                if not ok or not env then
                    Screens.ShowToast(ok and "云端暂无存档" or "云档读取失败", false)
                    syncSettingsViews()
                    return
                end
                if env.body then
                    if env.body.meta then Game.ImportMeta(env.body.meta) end
                    if env.body.run then
                        Game.ImportRun(env.body.run)
                    else
                        Game.Reset({ title = true })
                    end
                    Audio.ApplySettings(Save.prefs)
                    Save.WriteLocal(env, { keepTimestamp = true })
                    Save.localTime = env.savedAt
                    refs.settingsOverlay:Hide()
                    Game.paused = false
                    Screens.OnState()
                    Game.dirty = true
                    Screens.ShowToast("已应用云端存档", true)
                end
                syncSettingsViews()
            end)
        end }

    refs.redeemInput = UI.TextField {
        placeholder = "DICE2026 / LUCKY666",
        placeholderColor = PARCH_DIM,
        textColor = PARCH_INK,
        fontSize = 12,
        height = 30,
        width = "100%",
        flexShrink = 0,
        backgroundColor = { 252, 245, 226, 255 },
        borderColor = { 192, 146, 86, 255 },
        borderWidth = 1,
        borderRadius = 7,
    }
    refs.redeemFeedback = UI.Label { text = "填写口令领幸运礼物", fontSize = 10, fontColor = PARCH_DIM, whiteSpace = "normal", width = "100%" }
    local redeemBtn = GameButton { text = "兑换", variant = "green", width = 72, minHeight = 36, height = 36, padH = 8, fontSize = 13,
        onClick = function()
            local code = refs.redeemInput.GetText and refs.redeemInput:GetText() or (refs.redeemInput.props.text or "")
            local ok, msg = RedeemCodes.Redeem(Game.meta, code)
            refs.redeemFeedback:SetText(msg)
            refs.redeemFeedback:SetFontColor(ok and PARCH_GOOD or PARCH_BAD)
            if ok then
                if refs.redeemInput.SetText then refs.redeemInput:SetText("") end
                Audio.Play("coin")
                triggerSave(true)
                if Game.state == "title" then Screens.OnState() end
                Game.dirty = true
            end
        end }

    local notesDot = Views.RedDot { position = "absolute", top = 1, right = 5, size = 12 }
    refs.unreadDots = refs.unreadDots or {}
    refs.unreadDots[#refs.unreadDots + 1] = notesDot
    local notesBtn = IconActionBtn {
        icon = "notice_scroll", iconSize = 17, text = "更新公告", variant = "secondary",
        width = "48.8%", height = 40, fontSize = 13, padH = 8, overflow = "visible", extra = notesDot,
        onClick = OpenUpdateNotes,
    }
    refs.notesBtn = notesBtn
    refs.backTitleBtn = IconActionBtn {
        icon = "home_house", iconSize = 17, text = "保存回标题", variant = "secondary",
        width = "48.8%", height = 40, fontSize = 13, padH = 8,
        onClick = function()
            triggerSave(true)
            refs.settingsOverlay:Hide()
            Game.paused = false
            Game.EnterTitle()
        end,
    }
    refs.resetGameBtn = IconActionBtn {
        icon = "skull", iconSize = 17, text = "重置游戏进度", variant = "danger",
        width = "100%", height = 38, fontSize = 13, padH = 8,
        onClick = function()
            if refs.resetConfirmOverlay then refs.resetConfirmOverlay:Show() end
        end,
    }

    local close = function()
        refs.settingsOverlay:Hide()
        syncModalPause()
    end

    local function ParchStrip(iconKind, titleText, onTap)
        return FramedBox("ui_parch_row", SLICE_PARCH, 8, {
            width = "100%", height = 38, flexShrink = 0,
            flexDirection = "row", alignItems = "center", paddingHorizontal = 10, gap = 8,
            onClick = function() clickSfx(); onTap() end,
        }, {
            Views.Icon { kind = iconKind, size = 24 },
            UI.Label { text = titleText, fontSize = 14, fontWeight = "bold", fontColor = PARCH_INK },
            UI.Spacer(),
            UI.Label { text = "›", fontSize = 18, fontWeight = "bold", fontColor = PARCH_DIM },
        })
    end

    local function ToggleRow(iconKind, labelText, toggleWidget)
        return UI.Row {
            width = "100%", height = 30, flexShrink = 0, alignItems = "center", paddingHorizontal = 4, gap = 8,
            children = {
                Views.Icon { kind = iconKind, size = 24 },
                UI.Label { text = labelText, fontSize = 14, fontWeight = "bold", fontColor = PARCH_INK },
                UI.Spacer(),
                toggleWidget,
            },
        }
    end

    local function ParchDivider()
        return UI.Panel { width = "96%", height = 1, alignSelf = "center", flexShrink = 0, backgroundColor = { 196, 152, 92, 165 }, borderWidth = 0 }
    end

    local sections = UI.Column { width = "100%", flexShrink = 0, allowOverflow = true, gap = 6, children = {
        ParchStrip("crown", "经典阵容", function() refs.settingsOverlay:Hide(); Screens.OpenLineups() end),
        ParchStrip("guide_book", "图文教程", function() if refs.openGuide then refs.openGuide("rules") end end),
        ParchStrip("tutorial_clap", "重温教学关", function() refs.settingsOverlay:Hide(); Game.StartTutorial() end),
        ParchDivider(),
        ToggleRow("music_note", "背景音乐", refs.toggleMusic),
        ToggleRow("sfx_horn", "游戏音效", refs.toggleSfx),
        ToggleRow("haptic_tap", "触感反馈", refs.toggleVib),
        ParchDivider(),
        UI.Row {
            width = "100%", flexShrink = 0, alignItems = "center", paddingHorizontal = 4, gap = 8,
            children = {
                Views.Icon { kind = "cloud_sync", size = 34 },
                UI.Column {
                    flexGrow = 1, flexBasis = 0, flexShrink = 1, gap = 1,
                    children = {
                        UI.Label { text = "本地30s · 云120s", fontSize = 12, fontWeight = "bold", fontColor = PARCH_INK },
                        UI.Row { width = "100%", alignItems = "center", gap = 4, children = {
                            UI.Label { text = "本地:", fontSize = 11, fontColor = PARCH_DIM }, refs.saveLocalStatus,
                        } },
                        UI.Row { width = "100%", alignItems = "center", gap = 4, children = {
                            UI.Label { text = "云端:", fontSize = 11, fontColor = PARCH_DIM }, refs.saveCloudStatus,
                        } },
                    },
                },
                UI.Column { width = 98, flexShrink = 0, gap = 4, children = { refs.loadCloudBtn, refs.saveNowBtn } },
            },
        },
        FramedBox("ui_parch_row", SLICE_PARCH, 8, {
            width = "100%", flexShrink = 0, flexDirection = "row", alignItems = "center", paddingHorizontal = 8, paddingVertical = 6, gap = 6,
        }, {
            Views.Icon { kind = "gift_box", size = 34 },
            UI.Column { flexGrow = 1, flexBasis = 0, flexShrink = 1, gap = 2, children = {
                UI.Label { text = "输入兑换码", fontSize = 12, fontWeight = "bold", fontColor = PARCH_INK },
                refs.redeemInput,
                refs.redeemFeedback,
            } },
            redeemBtn,
        }),
        UI.Row { width = "100%", height = 40, flexShrink = 0, justifyContent = "space-between", overflow = "visible", children = { notesBtn, refs.backTitleBtn } },
        refs.resetGameBtn,
    } }

    local closeBtn = CloseBtn(close)
    closeBtn:SetStyle({ position = "absolute", top = 16, right = 12 })

    local card = UI.Panel {
        width = "92%", maxWidth = 368, height = 584,
        borderWidth = 0, backgroundColor = TRANSPARENT,
        position = "relative", overflow = "visible",
        onClick = function() end,
        children = {
            Views.NineSliceFrame { variant = "ui_panel_parchment_body", slice = SLICE_PANEL, dstSlice = SLICE_PANEL_DST, radius = 14 },
            UI.Panel {
                position = "absolute", top = -28, left = 0, width = "100%", height = 74,
                borderWidth = 0, backgroundColor = TRANSPARENT, pointerEvents = "none",
                justifyContent = "center", alignItems = "center",
                children = {
                    Views.ImageBackdrop { key = "ui_panel_parchment_header", fit = "contain" },
                },
            },
            UI.Panel {
                position = "absolute", top = 0, left = 0, width = "100%", height = 42,
                borderWidth = 0, backgroundColor = TRANSPARENT, pointerEvents = "none",
                justifyContent = "center", alignItems = "center",
                children = {
                    UI.Label {
                        text = "系统设置", fontSize = 18, fontWeight = "bold",
                        fontColor = { 255, 226, 120, 255 }, textStroke = { width = 2.5, color = "#2C1206" },
                    },
                },
            },
            closeBtn,
            UI.Panel {
                position = "absolute", top = 56, bottom = 26, left = 26, right = 26,
                borderWidth = 0, backgroundColor = TRANSPARENT, overflow = "hidden",
                children = {
                    UI.ScrollView { width = "100%", height = "100%", scrollY = true, overflow = "hidden", children = { sections } },
                },
            },
        },
    }
    refs.settingsOverlay = Overlay(card, close)
    return refs.settingsOverlay
end

local function OpenSettings()
    syncSettingsViews()
    local isTitle = Game.state == "title"
    refs.backTitleBtn:SetVisible(not isTitle)
    if refs.notesBtn then refs.notesBtn:SetStyle({ width = isTitle and "100%" or "48.8%" }) end
    if Game.state == "prep" or Game.state == "battle" then
        Game.paused = true
        Game.dirty = true
    end
    refs.settingsOverlay:Show()
end

local function BuildResetConfirmModal()
    local cancel = function() refs.resetConfirmOverlay:Hide() end
    local card = ModalCard(246, {
        UI.Row { width = "100%", height = 38, flexShrink = 0, alignItems = "center", gap = 8, children = {
            Views.Icon { kind = "skull", size = 24 },
            UI.Label { text = "重置游戏进度", fontSize = 18, fontWeight = "bold", fontColor = PAL.bad },
            UI.Spacer(),
            CloseBtn(cancel),
        } },
        FramedBox("ui_cell", SLICE_CELL, 10, {
            width = "100%", height = 104, flexShrink = 0,
            justifyContent = "center", alignItems = "center", paddingHorizontal = 12, paddingVertical = 8,
        }, {
            UI.Label {
                text = "确认清空全部进度并重新开始？\n将重置当前战局、最高波次、幸运徽章、图鉴解锁与教学进度。",
                fontSize = 13, fontColor = PAL.text, width = "100%", textAlign = "center", whiteSpace = "normal", lineHeight = 1.35,
            },
        }),
        UI.Row { width = "100%", height = 44, flexShrink = 0, gap = 10, children = {
            GameButton { text = "取消", variant = "secondary", grow = 1, height = 44, fontSize = 15, onClick = cancel },
            GameButton { text = "确认重置", variant = "danger", grow = 1, height = 44, fontSize = 15,
                onClick = function()
                    refs.resetConfirmOverlay:Hide()
                    refs.settingsOverlay:Hide()
                    Game.ResetAllProgress()
                    syncSettingsViews()
                    triggerSave(true)
                end },
        } },
    })
    refs.resetConfirmOverlay = Overlay(card, cancel)
    return refs.resetConfirmOverlay
end

---------------------------------------------------------------------------
-- 6A-2. 英雄全星级数值与技能详情弹窗（1★ / 2★ / 3★ 切换 + 上/下一位）
---------------------------------------------------------------------------
local heroDetailKey = "sword"
local heroDetailStar = 1
local heroDetailLive = nil
local heroDetailMode = "codex"

local function heroStarStars(st)
    return st >= 4 and "✦4★神话" or (st == 3 and "★★★觉醒" or (st == 2 and "★★进阶" or "★基础"))
end

local function refreshHeroDetail()
    local u = Config.UNITS[heroDetailKey]
    if not u or not refs.heroDetailOverlay then return end
    local st = u.mythic and 4 or math.max(1, math.min(4, math.floor(tonumber(heroDetailStar) or 1)))
    heroDetailStar = st
    local s = Config.HeroStarStats(heroDetailKey, st)
    if not s then return end

    if refs.heroDetailEmblem then refs.heroDetailEmblem.props.kind = heroDetailKey end
    refs.heroDetailTitle:SetText(string.format("%s · %s", u.name or "", u.archetype or u.role or ""))
    local useAwaken = st >= 3 and Assets.Path("unit_" .. heroDetailKey .. "_awaken") ~= nil
    refs.heroDetailArt.props.kind = useAwaken and ("unit_" .. heroDetailKey .. "_awaken") or heroDetailKey
    refs.heroDetailStarBadge:SetText(heroStarStars(st))
    refs.heroDetailStarBadge:SetFontColor(st >= 4 and { 255, 118, 96, 255 } or (st == 3 and PAL.luck or (st == 2 and { 255, 224, 130, 255 } or PAL.text)))

    local fk = Config.UNIT_FACTION[heroDetailKey]
    local fDef = fk and Config.FACTIONS[fk]
    if refs.heroFactionIcon then
        refs.heroFactionIcon.props.kind = (fDef and fDef.icon) or heroDetailKey
        refs.heroFactionIcon.props.emblem = not (fDef and fDef.icon)
    end
    if refs.heroFactionLbl then
        refs.heroFactionLbl:SetText(fDef and fDef.name or (u.starter and "初始卡池" or "战后进货"))
    end

    local live = heroDetailLive and heroDetailLive.type == heroDetailKey and heroDetailLive or nil
    local liveHpStr, liveAtk, liveAps, liveDps
    local hpSub, atkSub, apsSub, dpsSub = "", "", "", ""

    if live then
        local sk = live.suit or "S"
        local sDef = Config.SUITS[sk]
        local sSyn = Game.battle and Game.battle.SuitSynergyActive and Game.battle:SuitSynergyActive(sk)
        if refs.heroSuitIcon then
            refs.heroSuitIcon.props.suit = sk
            refs.heroSuitIcon:Show()
        end
        if refs.heroSuitLbl then
            local suitStr = (sDef and sDef.name or "") .. (sSyn and "×2" or "")
            if live.gilded and live.suit2 then
                local sDef2 = Config.SUITS[live.suit2]
                local sSyn2 = Game.battle and Game.battle.SuitSynergyActive and Game.battle:SuitSynergyActive(live.suit2)
                suitStr = suitStr .. " + " .. (sDef2 and (sDef2.glyph .. sDef2.name) or live.suit2) .. (sSyn2 and "×2" or "") .. " · 镀金"
            else
                local sEff = (sk == "S" and (sSyn and "攻+50%(×2)" or "攻+25%"))
                    or (sk == "H" and (sSyn and "回血8%/s(×2)" or "回血4%/s"))
                    or (sk == "C" and (sSyn and "毒翻倍(×2)" or "附毒"))
                    or (sk == "D" and (sSyn and "击杀+2金(×2)" or "击杀+1金")) or ""
                suitStr = (sDef and sDef.name or "") .. " " .. sEff
            end
            refs.heroSuitLbl:SetText(suitStr)
            refs.heroSuitLbl:Show()
        end

        local statusParts = { string.format("当前 %s · 射程 %d", (live.star or 1) >= 4 and "4★神话" or ((live.star or 1) .. "★"), s.range) }
        if (live.shield or 0) > 0 then statusParts[#statusParts + 1] = "护盾 " .. math.floor(live.shield + 0.5) end
        if live.mount and Config.MOUNTS[live.mount] then
            statusParts[#statusParts + 1] = "坐骑「" .. Config.MOUNTS[live.mount].name .. "」"
        elseif live.promo and Config.PROMO_BY_ID[live.promo] then
            statusParts[#statusParts + 1] = "转职「" .. Config.PROMO_BY_ID[live.promo].name .. "」"
        end
        refs.heroDetailLiveLbl:SetText(table.concat(statusParts, " · "))

        if st == (live.star or 1) and Game.battle and Game.battle.GetUnitStats then
            local maxHp, atk = Game.battle:GetUnitStats(live)
            local curHp = math.floor((live.hp or maxHp) + 0.5)
            local liveMaxHp = math.floor(maxHp + 0.5)
            liveAtk = math.floor(atk + 0.5)
            local spdMul = Game.battle.GetUnitSpeedMul and Game.battle:GetUnitSpeedMul(live) or 1
            liveAps = spdMul / math.max(0.1, u.cd or 1)
            local eb = Battle.UnitBonuses and Battle.UnitBonuses(live) or {}
            local critFactor = 1 + (eb.critChance or 0) * math.max(0, (eb.critMul or 1) - 1)
            liveDps = math.floor(atk * liveAps * critFactor + 0.5)
            liveHpStr = curHp < liveMaxHp and string.format("%d/%d", curHp, liveMaxHp) or tostring(liveMaxHp)

            local absHp = math.floor((live.absorbHp or 0) + 0.5)
            local absAtk = math.floor((live.absorbAtk or 0) + 0.5)
            if absHp > 0 then hpSub = "吸+" .. absHp end
            if absAtk > 0 then atkSub = "吸+" .. absAtk end
            if (eb.spdPct or 0) > 0 then apsSub = string.format("+%d%%速", math.floor(eb.spdPct * 100 + 0.5)) end
            if (eb.critChance or 0) > 0 then dpsSub = string.format("暴%d%%", math.floor(eb.critChance * 100 + 0.5)) end
        end
    else
        if refs.heroSuitIcon then refs.heroSuitIcon:Hide() end
        if refs.heroSuitLbl then refs.heroSuitLbl:Hide() end
        refs.heroDetailLiveLbl:SetText(string.format("射程 %d · 3 名同星自动升星", s.range))
    end

    heroDetailMode = live and "live" or "codex"
    if refs.heroNavPrev then
        if live then
            local canAbs = Game.CanAbsorb()
            refs.heroNavPrev:SetText(canAbs and "献祭吸收" or "备战可吸收")
            refs.heroNavPrev:SetDisabled(not canAbs)
            applyBtnVariant(refs.heroNavPrev, "danger")
            refs.heroNavNext:SetText("确定")
            if refs.heroGildBtn then
                local showGild = (live.star or 1) >= 3 and not live.gilded
                refs.heroGildBtn:SetVisible(showGild)
                if showGild then
                    local canGild = Game.CanGildUnit(live)
                    refs.heroGildBtn:SetText("镀金·" .. (Config.GILD_COST or 18) .. "G")
                    refs.heroGildBtn:SetDisabled(not canGild)
                    applyBtnVariant(refs.heroGildBtn, canGild and "green" or "secondary")
                end
            end
        else
            refs.heroNavPrev:SetText("‹ 上一位")
            refs.heroNavPrev:SetDisabled(false)
            applyBtnVariant(refs.heroNavPrev, "secondary")
            refs.heroNavNext:SetText("下一位 ›")
            if refs.heroGildBtn then refs.heroGildBtn:Hide() end
        end
    end

    if refs.heroStarTabRow and refs.heroMythicBanner then
        local isMyth = u.mythic == true or st >= 4
        refs.heroStarTabRow:SetVisible(not isMyth)
        refs.heroMythicBanner:SetVisible(isMyth)
    end
    for i = 1, 3 do
        applyBtnVariant(refs.heroStarTabs[i], i == st and "primary" or "secondary")
    end

    local baseDps = math.floor(s.atk * s.aps + 0.5)
    refs.heroStatVals[1]:SetText(liveHpStr or tostring(s.hp))
    refs.heroStatVals[2]:SetText(tostring(liveAtk or s.atk))
    refs.heroStatVals[3]:SetText(string.format("%.2f/s", liveAps or s.aps))
    refs.heroStatVals[4]:SetText(tostring(liveDps or baseDps))
    if refs.heroStatSubs then
        refs.heroStatSubs[1]:SetText(hpSub)
        refs.heroStatSubs[2]:SetText(atkSub)
        refs.heroStatSubs[3]:SetText(apsSub)
        refs.heroStatSubs[4]:SetText(dpsSub)
    end

    local sum = Config.HeroSkillSummary and Config.HeroSkillSummary(heroDetailKey, st)
        or { skill = u.skillDesc or u.desc or "", passive = "" }
    local skTxt = sum.skill or ""
    if string.sub(skTxt, 1, #"【") ~= "【" then skTxt = "【技能】" .. skTxt end
    if u.counterTag then
        local rolePrefix = "【定位】" .. u.counterTag
        if u.weaknessTag then rolePrefix = rolePrefix .. " · 弱点：" .. u.weaknessTag end
        skTxt = rolePrefix .. "\n" .. skTxt
    end
    refs.heroSkillMechLbl:SetText(skTxt)
    local psTxt = sum.passive or ""
    if psTxt ~= "" and string.sub(psTxt, 1, #"【") ~= "【" then psTxt = "【机制】" .. psTxt end
    local pParts = { psTxt }
    if live and live.promo and Config.PROMO_BY_ID[live.promo] then
        local pr = Config.PROMO_BY_ID[live.promo]
        pParts[#pParts + 1] = "【晋升·" .. pr.name .. "】" .. pr.desc
    elseif st >= 3 then
        local pt = {}
        for i, p in ipairs(Config.PROMOTIONS[heroDetailKey] or {}) do pt[i] = p.name .. "(" .. p.desc .. ")" end
        if #pt > 0 then pParts[#pParts + 1] = "【3★ 转职】" .. table.concat(pt, " / ") end
    end
    refs.heroPassiveLbl:SetText(table.concat(pParts, "\n"))
    if refs.heroSkillScroll and refs.heroSkillScroll.ScrollToTop then
        refs.heroSkillScroll:ScrollToTop()
    end

    -- 已吸收属性与装备效果区（纯 20% 生命/攻击吸收，不附加印记特效）
    if live then
        refs.heroAbsorbHeader:SetText("已吸收属性与装备效果")
        local absLv = live.absorbLv or 0
        local absHp = math.floor((live.absorbHp or 0) + 0.5)
        local absAtk = math.floor((live.absorbAtk or 0) + 0.5)
        refs.heroAbsorbTag:SetText(absLv > 0 and string.format("Lv%d · +%dHP +%dATK", absLv, absHp, absAtk) or "未吸收")
        refs.heroAbsorbTag:SetFontColor(absLv > 0 and PAL.luck or PAL.textDim)

        local equips = live.equips or {}
        local mountDef = live.mount and Config.MOUNTS and Config.MOUNTS[live.mount]
        local showSummaryLbl = (#equips == 0 and mountDef == nil)
        refs.heroAbsorbEmptyLbl:SetVisible(showSummaryLbl)
        if showSummaryLbl then
            if absLv > 0 then
                refs.heroAbsorbEmptyLbl:SetText(string.format("【纯属性吸收】累计 Lv%d：永久生命 +%d、攻击 +%d（无额外印记特效）", absLv, absHp, absAtk))
            else
                refs.heroAbsorbEmptyLbl:SetText("尚未吸收或佩戴装备；点下方「献祭吸收」可永久吸收队友 20% 生命与攻击")
            end
        end
        for _, row in ipairs(refs.heroImprintRows) do
            row.panel:SetVisible(false)
        end
        if #equips > 0 then
            local eqDesc = {}
            for i, eid in ipairs(equips) do
                local eq = Config.EQUIPS[eid]
                eqDesc[i] = eq and ((eq.tier == "relic" and "[红]" or "") .. eq.name .. "（" .. eq.desc .. "）") or eid
            end
            refs.heroEquipRow:SetText("【装备】" .. table.concat(eqDesc, "；"))
            refs.heroEquipRow:Show()
        else
            refs.heroEquipRow:Hide()
        end
        if refs.heroMountRow then
            if mountDef then
                refs.heroMountRow:SetText("【战魂】" .. mountDef.name .. "（" .. mountDef.desc .. "）")
                refs.heroMountRow:Show()
            else
                refs.heroMountRow:Hide()
            end
        end
    else
        if refs.heroMountRow then refs.heroMountRow:Hide() end
        refs.heroAbsorbHeader:SetText("献祭吸收规则")
        refs.heroAbsorbTag:SetText("纯属性 +20%")
        refs.heroAbsorbTag:SetFontColor(PAL.luck)
        refs.heroAbsorbEmptyLbl:SetVisible(true)
        refs.heroAbsorbEmptyLbl:SetText("备战阶段献祭场上任意队友，令宿主永久吸收其 20% 当前生命与攻击（无额外印记特效，装备与坐骑无损继承/返还）")
        for _, row in ipairs(refs.heroImprintRows) do
            row.panel:SetVisible(false)
        end
        refs.heroEquipRow:Hide()
    end
    if refs.heroAbsorbScroll and refs.heroAbsorbScroll.ScrollToTop then
        refs.heroAbsorbScroll:ScrollToTop()
    end
end

local function stepHeroDetail(delta)
    local order = Config.UNIT_RANK_ORDER
    local curIdx = 1
    for i, rKey in ipairs(order) do
        local rk = Config.RANKS[rKey]
        if rk and rk.unit == heroDetailKey then curIdx = i break end
    end
    local nextIdx = ((curIdx - 1 + delta) % #order) + 1
    local rk = Config.RANKS[order[nextIdx]]
    if rk and rk.unit then
        heroDetailKey = rk.unit
        heroDetailLive = nil
        refreshHeroDetail()
    end
end

OpenHeroDetail = function(unitKey, star, liveUnit)
    if not refs.heroDetailOverlay then return end
    heroDetailKey = (unitKey and Config.UNITS[unitKey]) and unitKey or "sword"
    heroDetailStar = star or 1
    heroDetailLive = liveUnit
    refreshHeroDetail()
    if Game.state == "prep" or Game.state == "battle" then
        Game.paused = true
        Game.dirty = true
    end
    refs.heroDetailOverlay:Show()
end

local function BuildHeroDetailModal()
    refs.heroDetailEmblem = Views.Icon { kind = "sword", emblem = true, size = 24 }
    refs.heroDetailTitle = UI.Label { text = "红锋罗兰 · 剑卫", fontSize = 17, fontWeight = "bold", fontColor = PAL.luck }
    refs.heroDetailArt = Views.Icon { kind = "sword", fill = true, position = "absolute", top = 3, left = 3, right = 3, bottom = 20 }
    refs.heroDetailStarBadge = UI.Label { text = "★ 基础", fontSize = 10, fontWeight = "bold", fontColor = PAL.text, textAlign = "center" }
    refs.heroFactionIcon = Views.Icon { kind = "shield", size = 16, flexShrink = 0 }
    refs.heroFactionLbl = UI.Label { text = "", fontSize = 12, fontWeight = "bold", fontColor = PAL.text, flexShrink = 0 }
    refs.heroSuitIcon = Views.SuitIcon { suit = "S", size = 14, flexShrink = 0 }
    refs.heroSuitLbl = UI.Label { text = "", fontSize = 11, fontWeight = "bold", fontColor = PAL.luck, flexGrow = 1, flexBasis = 0, minWidth = 0 }
    refs.heroDetailLiveLbl = UI.Label { text = "", fontSize = 11, fontWeight = "bold", fontColor = PAL.text, whiteSpace = "normal", lineHeight = 1.25, width = "100%" }

    refs.heroStarTabs = {
        GameButton { text = "1★ 基础", variant = "primary", width = "31.8%", minHeight = 32, height = 34, padH = 4, padV = 2, fontSize = 13,
            onClick = function() heroDetailStar = 1; refreshHeroDetail() end },
        GameButton { text = "2★ 进阶", variant = "secondary", width = "31.8%", minHeight = 32, height = 34, padH = 4, padV = 2, fontSize = 13,
            onClick = function() heroDetailStar = 2; refreshHeroDetail() end },
        GameButton { text = "3★ 觉醒", variant = "secondary", width = "31.8%", minHeight = 32, height = 34, padH = 4, padV = 2, fontSize = 13,
            onClick = function() heroDetailStar = 3; refreshHeroDetail() end },
    }

    refs.heroStatVals = {}
    refs.heroStatSubs = {}
    local statLabels = { "生命 HP", "攻击 ATK", "攻速", "秒伤 DPS" }
    local statBoxes = {}
    for i = 1, 4 do
        local val = UI.Label { text = "0", fontSize = 14, fontWeight = "bold",
            fontColor = (i == 4 and PAL.luck) or (i == 2 and { 255, 224, 130, 255 }) or PAL.text,
            width = "100%", height = 18, textAlign = "center" }
        local sub = UI.Label { text = "", fontSize = 10, fontColor = PAL.good, width = "100%", height = 13, textAlign = "center" }
        refs.heroStatVals[i] = val
        refs.heroStatSubs[i] = sub
        statBoxes[i] = FramedBox("ui_cell", SLICE_CELL, 8, {
            width = "23.8%", height = 58, flexDirection = "column", alignItems = "center", justifyContent = "center", gap = 1, padding = 3,
        }, {
            UI.Label { text = statLabels[i], fontSize = 10, fontColor = PAL.textDim, width = "100%", height = 14, textAlign = "center" },
            val,
            sub,
        })
    end

    refs.heroSkillMechLbl = UI.Label { text = "", fontSize = 11.5, fontColor = PAL.text, whiteSpace = "normal", lineHeight = 1.28, width = "100%" }
    refs.heroPassiveLbl = UI.Label { text = "", fontSize = 11.5, fontColor = { 214, 240, 200, 255 }, whiteSpace = "normal", lineHeight = 1.28, width = "100%" }
    refs.heroSkillScroll = UI.ScrollView {
        width = "100%", height = 88, flexShrink = 0, scrollY = true, overflow = "hidden",
        children = {
            UI.Column { width = "100%", flexShrink = 0, allowOverflow = true, gap = 3, children = {
                refs.heroSkillMechLbl,
                refs.heroPassiveLbl,
            } },
        },
    }

    refs.heroAbsorbHeader = UI.Label { text = "已吸收与装备效果", fontSize = 11.5, fontWeight = "bold", fontColor = PAL.luck, flexGrow = 1, flexBasis = 0, minWidth = 0 }
    refs.heroAbsorbTag = UI.Label { text = "", fontSize = 10.5, fontWeight = "bold", fontColor = PAL.luck, flexShrink = 0 }
    refs.heroAbsorbEmptyLbl = UI.Label { text = "", fontSize = 11, fontColor = PAL.textDim, whiteSpace = "normal", lineHeight = 1.25, width = "100%" }
    refs.heroImprintRows = {}
    local absorbChildren = { refs.heroAbsorbEmptyLbl }
    for i = 1, (Config.MAX_IMPRINTS or 3) do
        local ic = Views.Icon { kind = "sword", emblem = true, size = 18, flexShrink = 0 }
        local nm = UI.Label { text = "", fontSize = 11.5, fontWeight = "bold", fontColor = PAL.luck, flexShrink = 0 }
        local ds = UI.Label { text = "", fontSize = 11, fontColor = PAL.text, flexGrow = 1, flexBasis = 0, minWidth = 0 }
        local row = UI.Row {
            width = "100%", height = 22, flexShrink = 0, alignItems = "center", gap = 5,
            backgroundColor = { 28, 16, 12, 160 }, borderRadius = 5, paddingHorizontal = 6,
            children = { ic, nm, ds },
        }
        refs.heroImprintRows[i] = { panel = row, icon = ic, name = nm, desc = ds }
        absorbChildren[#absorbChildren + 1] = row
    end
    refs.heroEquipRow = UI.Label { text = "", fontSize = 11, fontColor = { 170, 226, 255, 255 }, whiteSpace = "normal", lineHeight = 1.25, width = "100%" }
    refs.heroMountRow = UI.Label { text = "", fontSize = 11, fontColor = { 255, 214, 130, 255 }, whiteSpace = "normal", lineHeight = 1.25, width = "100%" }
    absorbChildren[#absorbChildren + 1] = refs.heroEquipRow
    absorbChildren[#absorbChildren + 1] = refs.heroMountRow
    refs.heroAbsorbScroll = UI.ScrollView {
        width = "100%", height = 60, flexShrink = 0, scrollY = true, overflow = "hidden",
        children = {
            UI.Column { width = "100%", flexShrink = 0, allowOverflow = true, gap = 3, children = absorbChildren },
        },
    }

    local close = function()
        refs.heroDetailOverlay:Hide()
        syncModalPause()
    end

    refs.heroNavPrev = GameButton { text = "‹ 上一位", variant = "secondary", grow = 1, minHeight = 40, height = 42, padH = 6, padV = 2, fontSize = 13,
        onClick = function()
            if heroDetailMode == "live" and heroDetailLive then
                if refs.beginAbsorb then refs.beginAbsorb(heroDetailLive) end
            else
                stepHeroDetail(-1)
            end
        end }
    refs.heroGildBtn = GameButton { text = "镀金·18G", variant = "green", grow = 1, minHeight = 40, height = 42, padH = 4, padV = 2, fontSize = 13,
        onClick = function()
            if heroDetailLive then
                local ok, msg = Game.GildUnit(heroDetailLive)
                if ok then refreshHeroDetail() else Screens.ShowToast(msg or "无法镀金", false) end
            end
        end }
    refs.heroGildBtn:Hide()
    refs.heroNavNext = GameButton { text = "下一位 ›", variant = "primary", grow = 1, minHeight = 40, height = 42, padH = 6, padV = 2, fontSize = 13,
        onClick = function()
            if heroDetailMode == "live" then close() else stepHeroDetail(1) end
        end }

    refs.heroStarTabRow = UI.Row { width = "100%", height = 36, flexShrink = 0, justifyContent = "space-between", alignItems = "center", children = refs.heroStarTabs }
    refs.heroMythicBanner = FramedBox("ui_cell_selected", SLICE_CELL, 8, {
        width = "100%", height = 36, flexShrink = 0, justifyContent = "center", alignItems = "center", paddingHorizontal = 10,
    }, {
        UI.Label { text = "★ 皇冠 4★ 唯一神话 · 双核被动与神级必杀已就绪", fontSize = 12, fontWeight = "bold", fontColor = { 255, 198, 96, 255 }, textAlign = "center", width = "100%" },
    })
    refs.heroMythicBanner:Hide()

    local card = ModalCard(608, {
        UI.Row { width = "100%", height = 38, flexShrink = 0, alignItems = "center", gap = 8, children = {
            FramedBox("ui_cell_selected", SLICE_CELL, 8, {
                width = 30, height = 30, flexShrink = 0, justifyContent = "center", alignItems = "center",
            }, { refs.heroDetailEmblem }),
            UI.Panel { flexGrow = 1, flexBasis = 0, minWidth = 0, overflow = "hidden", children = { refs.heroDetailTitle } },
            CloseBtn(close),
        } },
        FramedBox("ui_cell_selected", SLICE_CELL, 12, {
            width = "100%", height = 94, flexShrink = 0, flexDirection = "row", alignItems = "center", gap = 10, padding = 6,
        }, {
            FramedBox("ui_cell", SLICE_CELL, 10, {
                width = 80, height = 82, flexShrink = 0, overflow = "hidden",
            }, {
                refs.heroDetailArt,
                UI.Panel {
                    position = "absolute", left = 3, right = 3, bottom = 2, height = 19,
                    backgroundColor = CAPTION_BG, borderRadius = 5, borderWidth = 0,
                    justifyContent = "center", alignItems = "center", paddingHorizontal = 3,
                    children = { refs.heroDetailStarBadge },
                },
            }),
            UI.Column {
                flexGrow = 1, flexBasis = 0, minWidth = 0, height = 82, justifyContent = "center", gap = 5,
                children = {
                    UI.Panel {
                        width = "100%", borderRadius = 6, backgroundColor = { 34, 20, 14, 210 },
                        paddingHorizontal = 8, paddingVertical = 4, flexDirection = "row", alignItems = "center", gap = 5, overflow = "hidden",
                        children = { refs.heroFactionIcon, refs.heroFactionLbl, refs.heroSuitIcon, refs.heroSuitLbl },
                    },
                    UI.Panel {
                        width = "100%", borderRadius = 6, backgroundColor = { 34, 20, 14, 210 },
                        paddingHorizontal = 8, paddingVertical = 4,
                        children = { refs.heroDetailLiveLbl },
                    },
                },
            },
        }),
        refs.heroStarTabRow,
        refs.heroMythicBanner,
        UI.Row { width = "100%", height = 58, flexShrink = 0, justifyContent = "space-between", alignItems = "center", children = statBoxes },
        FramedBox("ui_cell", SLICE_CELL, 10, {
            width = "100%", height = 128, flexShrink = 0, flexDirection = "column", gap = 4, padding = 8, overflow = "hidden",
        }, {
            UI.Label { text = "技能与被动", fontSize = 12, fontWeight = "bold", fontColor = PAL.luck, height = 20 },
            refs.heroSkillScroll,
        }),
        FramedBox("ui_cell", SLICE_CELL, 10, {
            width = "100%", height = 104, flexShrink = 0, flexDirection = "column", gap = 4, padding = 8, overflow = "hidden",
        }, {
            UI.Row { width = "100%", height = 24, flexShrink = 0, alignItems = "center", gap = 6, children = {
                refs.heroAbsorbHeader,
                refs.heroAbsorbTag,
            } },
            refs.heroAbsorbScroll,
        }),
        UI.Row { width = "100%", height = 44, flexShrink = 0, alignItems = "center", gap = 6, children = {
            refs.heroNavPrev,
            refs.heroGildBtn,
            refs.heroNavNext,
        } },
    })
    refs.heroDetailOverlay = Overlay(card, close)
    return refs.heroDetailOverlay
end

---------------------------------------------------------------------------
-- 6A-3. 流派养成：献祭吸收选择条 / 印记三选一 / 3★ 晋升二选一
---------------------------------------------------------------------------
local promoUnit = nil

local function endAbsorbMode(keepPaused)
    Game.absorbDonor = nil
    if refs.absorbBar then refs.absorbBar:Hide() end
    if not keepPaused then
        syncModalPause()
    end
end

local function OpenImprintPick()
    local pi = Game.pendingImprint
    if not pi or not refs.imprintOverlay then return end
    local dDef = pi.donorType and Config.UNITS[pi.donorType]
    local tier = pi.tier or pi.donorStar or 1
    local tierName = (Config.IMPRINT_TIER_NAME and Config.IMPRINT_TIER_NAME[tier]) or "普通"
    refs.imprintHostLbl:SetText(string.format("已吸收 %d★ %s（HP +%d · ATK +%d）· %s印记",
        pi.donorStar or 1, dDef and dDef.name or "",
        math.floor((pi.gainHp or 0) + 0.5), math.floor((pi.gainAtk or 0) + 0.5), tierName))
    for i = 1, 3 do
        local cell = refs.imprintCells[i]
        local iid = pi.offers[i]
        local im = iid and (Config.ImprintScaled and Config.ImprintScaled(iid, tier) or Config.IMPRINTS[iid])
        cell.panel:SetVisible(im ~= nil)
        if im then
            cell.icon.props.kind = im.icon or "star"
            cell.icon.props.emblem = true
            cell.name:SetText(tier > 1 and ("「" .. im.name .. " · " .. tierName .. "」") or ("「" .. im.name .. "」"))
            cell.name:SetFontColor(tier > 1 and (im.tierCol or im.col or PAL.luck) or (im.col or PAL.luck))
            cell.desc:SetText(im.desc)
        end
    end
    if refs.imprintConvertBtn then
        refs.imprintConvertBtn:SetText(string.format("放弃印记 · 改为额外 HP +%d / ATK +%d",
            math.floor((pi.convertHp or 0) + 0.5), math.floor((pi.convertAtk or 0) + 0.5)))
    end
    Game.paused = true
    Game.dirty = true
    refs.imprintOverlay:Show()
end

local function OpenPromotion(u)
    if not u or not refs.promoOverlay then return end
    promoUnit = u
    local def = Config.UNITS[u.type]
    refs.promoHostLbl:SetText((def and def.name or "") .. " 已升至 3★ · 选择转职方向（不可更改）")
    for i = 1, 2 do
        local p = Config.PROMOTIONS[u.type] and Config.PROMOTIONS[u.type][i]
        local cell = refs.promoCells[i]
        if p then
            local awaken = "unit_" .. u.type .. "_awaken"
            cell.icon.props.kind = Assets.Path(awaken) and awaken or u.type
            cell.name:SetText(p.name)
            cell.desc:SetText(p.desc)
        end
    end
    Game.paused = true
    Game.dirty = true
    refs.promoOverlay:Show()
end

refs.beginAbsorb = function(donor)
    local ok, why = Game.CanAbsorb()
    if not ok then Screens.ShowToast(why, false); return end
    if refs.heroDetailOverlay then refs.heroDetailOverlay:Hide() end
    Game.absorbDonor = donor
    local def = Config.UNITS[donor.type]
    refs.absorbBarLbl:SetText("点选宿主：献祭「" .. (def and def.name or "") .. "」")
    refs.absorbBar:Show()
    Game.paused = true
    Game.dirty = true
end

--- 战场点击（吸收模式下）：选中宿主执行献祭
local function tryAbsorbOnto(host)
    local donor = Game.absorbDonor
    if not donor then return end
    if host == donor then
        Screens.ShowToast("请选择另一名英雄作为吸收宿主", false)
        return
    end
    local di, hi
    for i, u in ipairs(Game.battle.units) do
        if u == donor then di = i end
        if u == host then hi = i end
    end
    if not di or not hi then endAbsorbMode(); return end
    local ok, msg, needImprint = Game.AbsorbUnit(di, hi)
    if not ok then
        Screens.ShowToast(msg or "无法吸收", false)
        return
    end
    endAbsorbMode(needImprint)
    if needImprint then OpenImprintPick() end
end
refs.tryAbsorbOnto = tryAbsorbOnto

local function BuildAbsorbBar()
    refs.absorbBarLbl = UI.Label { text = "", fontSize = 13, fontWeight = "bold", fontColor = PAL.luck }
    refs.absorbBar = FramedBox("ui_cell_selected", SLICE_CELL, 10, {
        position = "absolute", top = 50, left = 10, right = 10, height = 46,
        flexDirection = "row", alignItems = "center", gap = 8, paddingHorizontal = 10,
    }, {
        Views.Icon { kind = "skull", size = 22 },
        UI.Panel { flexGrow = 1, flexBasis = 0, minWidth = 0, overflow = "hidden", children = { refs.absorbBarLbl } },
        GameButton { text = "取消", variant = "secondary", width = 64, minHeight = 32, height = 32, padH = 6, padV = 2, fontSize = 13,
            onClick = function() endAbsorbMode() end },
    })
    refs.absorbBar:Hide()
    return refs.absorbBar
end

local function BuildImprintModal()
    refs.imprintHostLbl = UI.Label { text = "", fontSize = 11.5, fontWeight = "bold", fontColor = PAL.luck, width = "100%", whiteSpace = "normal", lineHeight = 1.2 }
    refs.imprintCells = {}
    local rows = {}
    for i = 1, 3 do
        local icon = Views.Icon { kind = "sword", fill = true, width = "100%", height = "100%" }
        local name = UI.Label { text = "", fontSize = 15, fontWeight = "bold", fontColor = PAL.luck, width = "100%", height = 22 }
        local desc = UI.Label { text = "", fontSize = 12, fontColor = PAL.text, whiteSpace = "normal", lineHeight = 1.25, width = "100%" }
        local panel = FramedBox("ui_cell", SLICE_CELL, 10, {
            width = "100%", height = 80, flexShrink = 0, flexDirection = "row", alignItems = "center", gap = 10, paddingHorizontal = 10,
            onClick = function()
                clickSfx()
                refs.imprintOverlay:Hide()
                Game.PickImprint(i)
                Game.paused = false
                Game.dirty = true
            end,
        }, {
            FramedBox("ui_cell_selected", SLICE_CELL, 8, {
                width = 62, height = 62, flexShrink = 0, justifyContent = "center", alignItems = "center", padding = 4,
            }, { icon }),
            UI.Column { flexGrow = 1, flexBasis = 0, minWidth = 0, gap = 2, children = { name, desc } },
        })
        refs.imprintCells[i] = { panel = panel, icon = icon, name = name, desc = desc }
        rows[i] = panel
    end
    refs.imprintConvertBtn = GameButton { text = "放弃印记 · 改为额外属性 +20%", variant = "secondary", width = "100%", height = 44, fontSize = 14,
        onClick = function()
            refs.imprintOverlay:Hide()
            Game.PickImprint("convert")
            Game.paused = false
            Game.dirty = true
        end }
    local card = ModalCard(452, {
        UI.Row { width = "100%", height = 38, flexShrink = 0, alignItems = "center", gap = 8, children = {
            Views.Icon { kind = "crown", size = 24 },
            UI.Label { text = "吸收印记 · 三选一", fontSize = 19, fontWeight = "bold", fontColor = PAL.luck },
        } },
        refs.imprintHostLbl,
        rows[1], rows[2], rows[3],
        refs.imprintConvertBtn,
    })
    refs.imprintOverlay = Overlay(card, nil)
    return refs.imprintOverlay
end

local function BuildPromoModal()
    refs.promoHostLbl = UI.Label { text = "", fontSize = 12, fontColor = PAL.textDim, width = "100%", height = 20 }
    refs.promoCells = {}
    local cards = {}
    for i = 1, 2 do
        local icon = Views.Icon { kind = "sword", fill = true, position = "absolute", top = 8, left = 8, right = 8, bottom = 124 }
        local name = UI.Label { text = "", fontSize = 15, fontWeight = "bold", fontColor = PAL.luck, width = "100%", height = 22, flexShrink = 0, textAlign = "center" }
        local desc = UI.Label { text = "", fontSize = 11.5, fontColor = PAL.text, whiteSpace = "normal", lineHeight = 1.30, width = "100%", flexGrow = 1, flexBasis = 0, textAlign = "center" }
        local panel = UI.Panel {
            width = "48.6%", height = 296, backgroundColor = TRANSPARENT, borderWidth = 0, overflow = "hidden",
            onClick = function()
                clickSfx()
                refs.promoOverlay:Hide()
                if promoUnit then Game.PromoteUnit(promoUnit, i) end
                promoUnit = nil
                syncModalPause()
            end,
            children = {
                CellFrame(12),
                icon,
                UI.Column {
                    position = "absolute", left = 6, right = 6, bottom = 6, height = 114,
                    backgroundColor = CAPTION_BG, borderRadius = 8, paddingHorizontal = 7, paddingVertical = 6,
                    justifyContent = "flex-start", alignItems = "center", gap = 4, overflow = "hidden",
                    children = { name, desc },
                },
            },
        }
        refs.promoCells[i] = { panel = panel, icon = icon, name = name, desc = desc }
        cards[i] = panel
    end
    local card = ModalCard(436, {
        UI.Row { width = "100%", height = 38, flexShrink = 0, alignItems = "center", gap = 8, children = {
            Views.Icon { kind = "crown", size = 24 },
            UI.Label { text = "3★ 晋升 · 二选一", fontSize = 19, fontWeight = "bold", fontColor = PAL.luck },
        } },
        refs.promoHostLbl,
        UI.Row { width = "100%", height = 296, flexShrink = 0, justifyContent = "space-between", children = cards },
    })
    refs.promoOverlay = Overlay(card, nil)
    return refs.promoOverlay
end

local function refreshMythicModal()
    if not refs.mythicOverlay then return end
    local cnt = (Game.battle and Game.battle.CountMythics) and Game.battle:CountMythics() or 0
    local cap = Config.MYTHIC_CAP or 2
    refs.mythicSubLbl:SetText(string.format("已融合 %d/%d · 继承双亲装备、坐骑与吸收属性", cnt, cap))
    local readyMap = {}
    for _, f in ipairs((Game.battle and Game.battle.FindAvailableFusions) and Game.battle:FindAvailableFusions() or {}) do
        readyMap[f.recipe.id] = true
    end
    local count3 = {}
    for _, u in ipairs((Game.battle and Game.battle.units) or {}) do
        if not u.dead and (u.star or 1) == 3 then count3[u.type] = (count3[u.type] or 0) + 1 end
    end
    for i, rec in ipairs(Config.MYTHIC_RECIPES or {}) do
        local row = refs.mythicRows[i]
        local def = Config.UNITS[rec.id]
        local ult = Config.HERO_ULTIMATES and Config.HERO_ULTIMATES[rec.id]
        local rdy = readyMap[rec.id] == true and cnt < cap
        if row.panel.children and row.panel.children[1] then
            row.panel.children[1].props.variant = rdy and "ui_cell_selected" or "ui_cell"
        end
        row.name:SetText((def and def.name or rec.id) .. "（4★神话）")
        row.desc:SetText((rec.desc or "") .. (ult and ("\n必杀「" .. ult.name .. "」：" .. ult.desc) or ""))
        if rdy then
            row.status:SetText("融合!")
            row.status:SetFontColor(PAL.luck)
        elseif cnt >= cap then
            row.status:SetText("已满额")
            row.status:SetFontColor(PAL.bad)
        else
            local hasA, hasB = (count3[rec.a] or 0) >= 1, (count3[rec.b] or 0) >= 1
            row.status:SetText((hasA and "1/2" or (hasB and "1/2" or "需3★")))
            row.status:SetFontColor(PAL.textDim)
        end
    end
end

OpenMythicModal = function()
    if not refs.mythicOverlay then return end
    refreshMythicModal()
    Game.paused = true
    Game.dirty = true
    refs.mythicOverlay:Show()
end

local function BuildMythicModal()
    refs.mythicSubLbl = UI.Label { text = "", fontSize = 12, fontColor = PAL.textDim, width = "100%", height = 20 }
    refs.mythicRows = {}
    local rows = {}
    for i, rec in ipairs(Config.MYTHIC_RECIPES or {}) do
        local def = Config.UNITS[rec.id]
        local icA = Views.Icon { kind = rec.a, size = 30, flexShrink = 0 }
        local icB = Views.Icon { kind = rec.b, size = 30, flexShrink = 0 }
        local icM = Views.Icon { kind = rec.id, size = 50, flexShrink = 0 }
        local nm = UI.Label { text = def and def.name or rec.id, fontSize = 13, fontWeight = "bold", fontColor = PAL.luck, width = "100%", height = 18 }
        local ds = UI.Label { text = rec.desc or "", fontSize = 10.5, fontColor = PAL.text, whiteSpace = "normal", lineHeight = 1.2, width = "100%" }
        local st = UI.Label { text = "需3★", fontSize = 12, fontWeight = "bold", fontColor = PAL.textDim, flexShrink = 0 }
        local panel = FramedBox("ui_cell", SLICE_CELL, 10, {
            width = "100%", height = 96, flexShrink = 0, flexDirection = "row", alignItems = "center", gap = 6, paddingHorizontal = 8, paddingVertical = 6,
            onClick = function()
                clickSfx()
                local ok, msg = Game.FuseMythic(rec.id)
                if ok then
                    refs.mythicOverlay:Hide()
                    syncModalPause()
                else
                    Screens.ShowToast(msg or "暂不满足融合条件", false)
                end
            end,
        }, {
            UI.Column { width = 76, flexShrink = 0, alignItems = "center", gap = 2, children = {
                UI.Row { alignItems = "center", gap = 3, children = {
                    icA, UI.Label { text = "+", fontSize = 11, fontColor = PAL.luck }, icB,
                } },
                UI.Label { text = "3★ + 3★", fontSize = 10, fontColor = PAL.textDim, textAlign = "center" },
            } },
            icM,
            UI.Column { flexGrow = 1, flexBasis = 0, minWidth = 0, justifyContent = "center", gap = 2, overflow = "hidden", children = { nm, ds } },
            st,
        })
        refs.mythicRows[i] = { panel = panel, name = nm, desc = ds, status = st }
        rows[i] = panel
    end
    local close = function()
        refs.mythicOverlay:Hide()
        syncModalPause()
    end
    refs.mythicScroll = UI.ScrollView {
        width = "100%", height = 406, flexShrink = 0, scrollY = true, overflow = "hidden",
        children = { UI.Column { width = "100%", flexShrink = 0, allowOverflow = true, gap = 6, children = rows } },
    }
    local card = ModalCard(580, {
        UI.Row { width = "100%", height = 38, flexShrink = 0, alignItems = "center", gap = 8, children = {
            Views.Icon { kind = "crown", size = 24 },
            UI.Label { text = "4★ 神话融合 · 双核王牌", fontSize = 18, fontWeight = "bold", fontColor = PAL.luck },
            UI.Spacer(),
            CloseBtn(close),
        } },
        refs.mythicSubLbl,
        refs.mythicScroll,
        GameButton { text = "关闭", variant = "secondary", width = "100%", height = 44, fontSize = 14, onClick = close },
    })
    refs.mythicOverlay = Overlay(card, close)
    return refs.mythicOverlay
end

---------------------------------------------------------------------------
-- 6B. 图文教程弹窗（3页签：牌骰规则 / 牌型组合 / 硬币图解）
---------------------------------------------------------------------------
local guideTab = "rules"

local function refreshGuideTab()
    local isRules = guideTab == "rules"
    local isCombos = guideTab == "combos"
    local isCoins = guideTab == "coins"
    refs.guidePageRules:SetVisible(isRules)
    refs.guidePageCombos:SetVisible(isCombos)
    refs.guidePageCoins:SetVisible(isCoins)
    applyBtnVariant(refs.guideTabRules, isRules and "primary" or "secondary")
    applyBtnVariant(refs.guideTabCombos, isCombos and "primary" or "secondary")
    applyBtnVariant(refs.guideTabCoins, isCoins and "primary" or "secondary")
    if refs.guideScroll and refs.guideScroll.ScrollToTop then
        refs.guideScroll:ScrollToTop()
    end
end

local function OpenGuide(tab)
    guideTab = tab or "rules"
    refreshGuideTab()
    if refs.settingsOverlay then refs.settingsOverlay:Hide() end
    if Game.state == "prep" or Game.state == "battle" then
        Game.paused = true
        Game.dirty = true
    end
    refs.guideOverlay:Show()
end
refs.openGuide = OpenGuide

local function BuildGuideModal()
    -- 页签 1：牌骰规则（大图标占主视觉 + 右上角标 + 底部说明条 + 点击直达英雄星级详情）
    local cardCells = {}
    for i, rKey in ipairs(Config.UNIT_RANK_ORDER) do
        local rk = Config.RANKS[rKey]
        local uKey = rk and rk.unit or "sword"
        local u = Config.UNITS[uKey]
        cardCells[i] = FramedBox("ui_cell", SLICE_CELL, 8, {
            height = 108, justifyContent = "center", alignItems = "center", padding = 4, overflow = "hidden",
            onClick = function() clickSfx(); OpenHeroDetail(uKey, 1) end,
        }, {
            Views.MiniCard { width = 62, height = 84, rank = rKey, suit = "S", marginBottom = 14 },
            UI.Panel {
                position = "absolute", top = 4, right = 4, height = 18,
                paddingHorizontal = 5, paddingVertical = 1, borderRadius = 5, borderWidth = 0,
                backgroundColor = BADGE_BG, justifyContent = "center", alignItems = "center",
                children = {
                    UI.Label { text = u.starter and "初始" or "进货", fontSize = 10, fontWeight = "bold", fontColor = u.starter and PAL.good or PAL.luck },
                },
            },
            UI.Panel {
                position = "absolute", bottom = 3, left = 3, right = 3, height = 22,
                borderRadius = 5, borderWidth = 0, backgroundColor = CAPTION_BG,
                justifyContent = "center", alignItems = "center", paddingHorizontal = 2,
                children = {
                    UI.Label { text = u.name, fontSize = 11, fontWeight = "bold", fontColor = PAL.text, textAlign = "center" },
                },
            },
        })
    end
    local rankGrid = FixedGrid(3, 6, cardCells)

    local fieldCells = {}
    for i, rKey in ipairs(Config.FIELD_RANK_ORDER) do
        local rk = Config.RANKS[rKey]
        local fd = Config.FIELDS[rk.field]
        fieldCells[i] = FramedBox("ui_cell", SLICE_CELL, 8, {
            height = 108, justifyContent = "center", alignItems = "center", padding = 4, overflow = "hidden",
        }, {
            Views.Icon { kind = rk.field, size = 76, marginBottom = 14 },
            UI.Panel {
                position = "absolute", top = 5, right = 5, height = 18,
                paddingHorizontal = 6, paddingVertical = 1, borderRadius = 5, borderWidth = 0,
                backgroundColor = BADGE_BG, justifyContent = "center", alignItems = "center",
                children = {
                    UI.Label { text = fd.category == "terrain" and "地形" or "机关", fontSize = 10, fontWeight = "bold", fontColor = PAL.luck },
                },
            },
            UI.Panel {
                position = "absolute", bottom = 4, left = 4, right = 4, height = 22,
                borderRadius = 5, borderWidth = 0, backgroundColor = CAPTION_BG,
                justifyContent = "center", alignItems = "center", paddingHorizontal = 4,
                children = {
                    UI.Label { text = fd.name, fontSize = 12, fontWeight = "bold", fontColor = PAL.text, textAlign = "center" },
                },
            },
        })
    end
    local fieldGrid = FixedGrid(2, 6, fieldCells)

    local function buildDieCell(title, badge, badgeCol, artWidget)
        return FramedBox("ui_cell", SLICE_CELL, 8, {
            height = 104, justifyContent = "center", alignItems = "center", padding = 4, overflow = "hidden",
        }, {
            artWidget,
            UI.Panel {
                position = "absolute", top = 4, right = 4, height = 18,
                paddingHorizontal = 5, paddingVertical = 1, borderRadius = 5, borderWidth = 0,
                backgroundColor = BADGE_BG, justifyContent = "center", alignItems = "center",
                children = {
                    UI.Label { text = badge, fontSize = 10, fontWeight = "bold", fontColor = badgeCol },
                },
            },
            UI.Panel {
                position = "absolute", bottom = 3, left = 3, right = 3, height = 22,
                borderRadius = 5, borderWidth = 0, backgroundColor = CAPTION_BG,
                justifyContent = "center", alignItems = "center",
                children = {
                    UI.Label { text = title, fontSize = 12, fontWeight = "bold", fontColor = PAL.text, textAlign = "center" },
                },
            },
        })
    end

    local dieCells = {
        buildDieCell("普通骰", "1~6点", PAL.good, Views.MiniDie { width = 52, height = 52, val = 6, marginBottom = 14 }),
        buildDieCell("灌铅骰", "4~6点", PAL.luck, Views.MiniDie { width = 52, height = 52, val = 5, marginBottom = 14 }),
        buildDieCell("狂欢骰", "点数+2抽", PAL.luck, Views.MiniDie { width = 52, height = 52, val = 4, marginBottom = 14 }),
    }
    local dieGrid = FixedGrid(3, 6, dieCells)

    local suitCells = {}
    for i, sk in ipairs({ "S", "H", "C", "D" }) do
        local sDef = Config.SUITS[sk]
        suitCells[i] = FramedBox("ui_cell", SLICE_CELL, 8, {
            height = 68, flexDirection = "row", alignItems = "center", gap = 8, paddingHorizontal = 8,
        }, {
            FramedBox("ui_cell_selected", SLICE_CELL, 8, {
                width = 46, height = 46, flexShrink = 0, justifyContent = "center", alignItems = "center", padding = 2,
            }, {
                Views.SuitIcon { suit = sk, size = 36 },
            }),
            UI.Column { flexGrow = 1, flexBasis = 0, minWidth = 0, gap = 1, children = {
                UI.Label { text = sDef.name, fontSize = 13, fontWeight = "bold", fontColor = PAL.text, width = "100%" },
                UI.Label { text = sDef.desc, fontSize = 11, fontColor = sDef.red and { 255, 146, 128, 255 } or PAL.luck, width = "100%" },
            } },
        })
    end
    local suitGrid = FixedGrid(2, 6, suitCells)

    local function guideRuleStrip(iconKind, text, col)
        return UI.Row { width = "100%", minHeight = 46, alignItems = "center", children = {
            FramedBox("ui_cell_selected", SLICE_CELL, 8, {
                width = 42, height = 42, flexShrink = 0, marginRight = 10, justifyContent = "center", alignItems = "center", padding = 4,
            }, {
                Views.Icon { kind = iconKind, size = 30 },
            }),
            UI.Panel { flexGrow = 1, flexBasis = 0, minWidth = 0, paddingVertical = 2, children = {
                UI.Label { text = text, fontSize = 12, fontColor = col or PAL.text, whiteSpace = "normal", width = "100%" },
            } },
        } }
    end

    refs.guidePageRules = UI.Column { width = "100%", flexShrink = 0, allowOverflow = true, gap = 8, paddingVertical = 2, children = {
        FramedBox("ui_cell", SLICE_CELL, 10, { width = "100%", flexDirection = "column", gap = 6, padding = 10 }, {
            UI.Label { text = "1. 英雄卡池 · 点选可查 1★~3★ 数值技能", fontSize = 13, fontWeight = "bold", fontColor = PAL.luck },
            rankGrid,
            UI.Row { width = "100%", minHeight = 64, alignItems = "center", children = {
                Views.MiniCard { width = 44, height = 62, rank = "W", suit = "S", marginRight = 10, flexShrink = 0 },
                UI.Panel { flexGrow = 1, flexBasis = 0, minWidth = 0, children = {
                    UI.Label { text = "大王（万能牌）：自动变成本把数量最多的人头牌", fontSize = 12, fontColor = PAL.text, whiteSpace = "normal", width = "100%" },
                } },
            } },
        }),
        FramedBox("ui_cell", SLICE_CELL, 10, { width = "100%", flexDirection = "column", gap = 6, padding = 10 }, {
            UI.Label { text = "2. 地形与机关牌 · 抓到即刻部署本波战场", fontSize = 13, fontWeight = "bold", fontColor = PAL.luck },
            fieldGrid,
        }),
        FramedBox("ui_cell", SLICE_CELL, 10, { width = "100%", flexDirection = "column", gap = 6, padding = 10 }, {
            UI.Label { text = "3. 独立骰子池 · 每把固定投出 1 颗骰子", fontSize = 13, fontWeight = "bold", fontColor = PAL.luck },
            dieGrid,
            UI.Label { text = "每把从骰子池抽取 1 颗骰子投出，掷出几点就抽几次（点数即召唤数），再叠加狂欢/迅捷/生金等骰子效果与硬币修正；其余手牌优先从牌币池抓满且保底 ≥1 张牌。",
                fontSize = 12, fontColor = PAL.text, whiteSpace = "normal", lineHeight = 1.3, width = "100%" },
        }),
        FramedBox("ui_cell", SLICE_CELL, 10, { width = "100%", flexDirection = "column", gap = 6, padding = 10 }, {
            UI.Label { text = "4. 四花色被动 & 合星净化", fontSize = 13, fontWeight = "bold", fontColor = PAL.luck },
            suitGrid,
            guideRuleStrip("crown", "相同兵种同星集齐 3 个自动升星（最高 3★），残血合星回满血", PAL.text),
            guideRuleStrip("skull", "4/6/8 波Boss注入骷髅/黑骰诅咒，备战进【卡组】花金币净化", PAL.bad),
        }),
        FramedBox("ui_cell", SLICE_CELL, 10, { width = "100%", flexDirection = "column", gap = 6, padding = 10 }, {
            UI.Label { text = "5. 星级跃迁 · 装备与惊喜盲盒", fontSize = 13, fontWeight = "bold", fontColor = PAL.luck },
            guideRuleStrip("crown", "2★ 大于 3 个 1★（3.4×基础战力 + 15% 攻速），3★ 大于 3 个 2★（11.2×基础战力 + 35% 攻速 + 技能质变）", PAL.text),
            guideRuleStrip("equip_bag", "装备牌绝不进入卡组，打开【装备】直接贴给场上英雄（每名最多 2 件），合星与阵亡返还", PAL.good),
            guideRuleStrip("mystery_box", "惊喜盲盒：掷出 6 点大吉或通关 2/4/5/6/8 波必掉，点顶栏盲盒图标开启或金币购盒", PAL.luck),
        }),
        FramedBox("ui_cell", SLICE_CELL, 10, { width = "100%", flexDirection = "column", gap = 6, padding = 10 }, {
            UI.Label { text = "6. 流派养成 · 吸收 / 羁绊 / 晋升", fontSize = 13, fontWeight = "bold", fontColor = PAL.luck },
            guideRuleStrip("skull", "献祭吸收：备战时点场上英雄 →「献祭吸收」→ 点宿主。宿主永久吸收 20% 生命与攻击（纯数值强化）", PAL.text),
            guideRuleStrip("shield", "阵营羁绊：骑士团（罗兰/亚瑟/里奥）、游侠（希尔/凯尔/巴林）、秘社（薇拉/莉丝/艾琳）场上 2/4/6 名激活全队增益", PAL.good),
            guideRuleStrip("crown", "3★ 晋升：英雄升到 3★ 时二选一转职，例如罗兰 → 狂战剑圣 / 守誓骑士；同花色场上 ≥3 名时花色效果翻倍", PAL.luck),
        }),
    } }

    -- 页签 2：牌型与骰型组合（带真实牌骰图解）
    local comboCards = {}
    for i, key in ipairs(Config.COMBO_ORDER) do
        local info = Config.COMBOS[key]
        comboCards[i] = FramedBox("ui_cell", SLICE_CELL, 10, {
            width = "100%", flexDirection = "row", alignItems = "center", gap = 10, padding = 8,
        }, {
            FramedBox("ui_cell_selected", SLICE_CELL, 8, {
                width = 108, height = 72, flexShrink = 0, justifyContent = "center", alignItems = "center", padding = 4,
            }, {
                Views.ComboGlyph { combo = key, width = 96, height = 60 },
            }),
            UI.Column { flexGrow = 1, flexBasis = 0, minWidth = 0, gap = 3, paddingVertical = 2, children = {
                UI.Row { width = "100%", height = 30, flexShrink = 0, alignItems = "center", justifyContent = "space-between", children = {
                    UI.Label { text = info.name, fontSize = 14, fontWeight = "bold", fontColor = PAL.luck },
                    UI.Label { text = info.short, fontSize = 12, fontWeight = "bold", fontColor = PAL.good, flexShrink = 0 },
                } },
                UI.Label { text = info.desc, fontSize = 12, fontColor = PAL.text, whiteSpace = "normal", lineHeight = 1.3, width = "100%" },
            } },
        })
    end
    refs.guidePageCombos = UI.Column { width = "100%", flexShrink = 0, allowOverflow = true, gap = 8, paddingVertical = 2, children = comboCards }
    refs.guidePageCombos:Hide()

    -- 页签 3：硬币图解（9 枚硬币立绘 + 正反效果）
    local coinCards = {}
    for i, key in ipairs(Config.COIN_ORDER) do
        local def = Config.COINS[key]
        local tagTxt = def.starter and "初始可用" or ("藏宝阁 " .. (def.unlockCost or 0) .. " 徽章")
        coinCards[i] = FramedBox("ui_cell", SLICE_CELL, 10, {
            width = "100%", flexDirection = "row", alignItems = "center", gap = 10, padding = 8,
        }, {
            FramedBox("ui_cell_selected", SLICE_CELL, 8, {
                width = 72, height = 72, flexShrink = 0, justifyContent = "center", alignItems = "center", padding = 4,
            }, {
                Views.Icon { kind = "coin_" .. key, fill = true, width = "100%", height = "100%" },
            }),
            UI.Column { flexGrow = 1, flexBasis = 0, minWidth = 0, gap = 3, paddingVertical = 2, children = {
                UI.Row { width = "100%", height = 30, flexShrink = 0, alignItems = "center", justifyContent = "space-between", children = {
                    UI.Label { text = def.name, fontSize = 14, fontWeight = "bold", fontColor = PAL.luck },
                    UI.Label { text = tagTxt, fontSize = 11, fontWeight = "bold", fontColor = def.starter and PAL.good or PAL.textDim, flexShrink = 0 },
                } },
                UI.Label { text = "正面：" .. def.heads, fontSize = 12, fontColor = PAL.good, whiteSpace = "normal", width = "100%" },
                UI.Label { text = "反面：" .. def.tails, fontSize = 12, fontColor = PAL.text, whiteSpace = "normal", width = "100%" },
            } },
        })
    end
    refs.guidePageCoins = UI.Column { width = "100%", flexShrink = 0, allowOverflow = true, gap = 8, paddingVertical = 2, children = coinCards }
    refs.guidePageCoins:Hide()

    refs.guideTabRules = GameButton { text = "牌骰规则", variant = "primary", width = "31.8%", minHeight = 40, height = 40, fontSize = 14,
        onClick = function() guideTab = "rules"; refreshGuideTab() end }
    refs.guideTabCombos = GameButton { text = "牌型组合", variant = "secondary", width = "31.8%", minHeight = 40, height = 40, fontSize = 14,
        onClick = function() guideTab = "combos"; refreshGuideTab() end }
    refs.guideTabCoins = GameButton { text = "硬币图解", variant = "secondary", width = "31.8%", minHeight = 40, height = 40, fontSize = 14,
        onClick = function() guideTab = "coins"; refreshGuideTab() end }

    refs.guideScroll = UI.ScrollView {
        width = "100%", height = 408, flexShrink = 0, scrollY = true, overflow = "hidden",
        children = { refs.guidePageRules, refs.guidePageCombos, refs.guidePageCoins },
    }

    local close = function()
        refs.guideOverlay:Hide()
        syncModalPause()
    end

    local card = ModalCard(620, {
        UI.Row { width = "100%", height = 40, flexShrink = 0, alignItems = "center", children = {
            UI.Label { text = "图文教程", fontSize = 20, fontWeight = "bold", fontColor = PAL.luck },
            UI.Spacer(),
            CloseBtn(close),
        } },
        UI.Row { width = "100%", height = 42, flexShrink = 0, justifyContent = "space-between", alignItems = "center", children = {
            refs.guideTabRules, refs.guideTabCombos, refs.guideTabCoins,
        } },
        refs.guideScroll,
        UI.Row { width = "100%", height = 46, flexShrink = 0, justifyContent = "space-between", children = {
            GameButton { text = "重温教学关", variant = "secondary", width = "44%", height = 46, fontSize = 14,
                onClick = function()
                    refs.guideOverlay:Hide()
                    Game.StartTutorial()
                end },
            GameButton { text = "我知道了", variant = "primary", width = "52%", height = 46, fontSize = 16, onClick = close },
        } },
    })
    refs.guideOverlay = Overlay(card, close)
    return refs.guideOverlay
end

---------------------------------------------------------------------------
-- 7. 换设备云存档读取失败防覆盖弹窗（不可点遮罩关闭）
---------------------------------------------------------------------------
local function BuildCloudFailModal()
    local card = ModalCard(256, {
        UI.Label { text = "云存档读取失败", fontSize = 20, fontWeight = "bold", fontColor = PAL.bad, width = "100%", textAlign = "center" },
        UI.Label {
            text = "未能获取云端存档。为防止覆盖您的历史进度，请选择重试读取或明确开始新档。",
            fontSize = 14, fontColor = PAL.text, whiteSpace = "normal", lineHeight = 1.35, width = "100%", textAlign = "center",
        },
        UI.Spacer(),
        UI.Row { width = "100%", gap = 10, children = {
            GameButton { text = "开始新档", variant = "danger", grow = 1, fontSize = 15,
                onClick = function()
                    Save.ConfirmNewProfile()
                    refs.cloudFailOverlay:Hide()
                    Game.StartNewRun()
                end },
            GameButton { text = "重试读取", variant = "primary", grow = 1, fontSize = 15,
                onClick = function()
                    refs.cloudFailOverlay:Hide()
                    Screens.StartCloudCheck()
                end },
        } },
    })
    refs.cloudFailOverlay = Overlay(card, nil)
    return refs.cloudFailOverlay
end

---------------------------------------------------------------------------
-- 8. 结算弹窗
---------------------------------------------------------------------------
local function BuildOver()
    refs.overWave = UI.Label { text = "0", fontSize = 20, fontWeight = "bold", fontColor = PAL.text }
    refs.overBest = UI.Label { text = "0", fontSize = 20, fontWeight = "bold", fontColor = PAL.luck }
    refs.overMedals = UI.Label { text = "+0", fontSize = 20, fontWeight = "bold", fontColor = PAL.good }
    refs.overIcon = Views.Icon { kind = "crown", size = 60 }
    refs.overTitle = UI.Label { text = "城墙失守", fontSize = 23, fontWeight = "bold", fontColor = PAL.bad, width = "100%", textAlign = "center" }
    refs.overSub = UI.Label { text = "", fontSize = 12, fontColor = PAL.textDim, whiteSpace = "normal", lineHeight = 1.28, width = "100%", height = 34, textAlign = "center" }

    refs.overDefaultRow = UI.Row { width = "100%", height = 44, flexShrink = 0, gap = 8, children = {
        GameButton { text = "藏宝阁", variant = "secondary", grow = 1, fontSize = 14, onClick = OpenCodex },
        GameButton { text = "回标题", variant = "secondary", grow = 1, fontSize = 14,
            onClick = function() refs.overOverlay:Hide(); Game.EnterTitle() end },
        GameButton { text = "再来一局", variant = "primary", grow = 2, fontSize = 16,
            onClick = function() refs.overOverlay:Hide(); Game.StartNewRun() end },
    } }
    refs.overEndlessRow = UI.Row { width = "100%", height = 46, flexShrink = 0, gap = 8, children = {
        GameButton { text = "见好就收·2×徽章", variant = "primary", grow = 1, minWidth = 0, padH = 6, fontSize = 13,
            onClick = function() clickSfx(); Game.ClaimDoubleVictory() end },
        GameButton { text = "深入无尽魔潮 ›", variant = "green", grow = 1, minWidth = 0, padH = 6, fontSize = 13,
            onClick = function() clickSfx(); refs.overOverlay:Hide(); Game.EnterEndless() end },
    } }
    refs.overEndlessRow:Hide()

    local card = ModalCard(416, {
        FramedBox("ui_shrine", { 22, 22, 22, 22 }, 14, { width = 88, height = 88, alignSelf = "center", justifyContent = "center", alignItems = "center" }, {
            refs.overIcon,
        }),
        refs.overTitle,
        refs.overSub,
        UI.Row { width = "100%", height = 40, flexShrink = 0, justifyContent = "center", alignItems = "center", gap = 14, children = {
            Stat("flag", refs.overWave), Stat("crown", refs.overBest), Stat("star", refs.overMedals),
        } },
        UI.Spacer(),
        refs.overDefaultRow,
        refs.overEndlessRow,
    })
    refs.overOverlay = Overlay(card, nil)
    return refs.overOverlay
end

---------------------------------------------------------------------------
-- 9. 标题页 & 主游戏页（严格复刻概念图构图：阳光庭院 + 浮雕金字 + 红金主战钮）
---------------------------------------------------------------------------
local function BuildTitlePage()
    local dot = Views.RedDot { position = "absolute", top = -2, right = -2, size = 12 }
    refs.unreadDots = refs.unreadDots or {}
    refs.unreadDots[#refs.unreadDots + 1] = dot

    local titleBanner = UI.Panel {
        width = "100%", maxWidth = 420, height = 148, alignSelf = "center",
        borderWidth = 0, backgroundColor = TRANSPARENT,
        children = {
            Views.ImageBackdrop { key = "title_logo", fit = "contain", fallbackColor = { 188, 128, 34, 235 } },
        },
    }

    refs.titleStatLabel = UI.Label { text = "最高第 1 波 · 幸运徽章 0", fontSize = 14, fontWeight = "bold", fontColor = { 255, 232, 148, 255 }, textAlign = "center" }
    local recordPill = FramedBox("ui_pill", SLICE_PILL, 12, {
        height = 32, paddingHorizontal = 24, marginTop = 2, alignSelf = "center",
        flexDirection = "row", justifyContent = "center", alignItems = "center", gap = 6,
    }, {
        Views.Icon { kind = "star", size = 16 },
        refs.titleStatLabel,
    })

    refs.titleStartBtn = IconActionBtn {
        text = "开始冒险", variant = "hero_cta", fullImage = true,
        width = 244, height = 80, minHeight = 80, padTop = 18, padBottom = 6, fontSize = 18, alignSelf = "center",
        onClick = function()
            if Save.overwriteBlocked then
                refs.cloudFailOverlay:Show()
                return
            end
            Game.ContinueOrStartRun()
        end,
    }
    refs.titleNewRunBtn = IconActionBtn {
        icon = "title_swords", iconSize = 14, text = "新开局", variant = "secondary",
        width = "23.8%", height = 42, fontSize = 12, padH = 4, gap = 3,
        onClick = function()
            if Save.overwriteBlocked then
                refs.cloudFailOverlay:Show()
                return
            end
            Game.StartNewRun()
        end,
    }
    refs.titleCodexBtn = IconActionBtn {
        icon = "mystery_box", iconSize = 14, text = "藏宝阁", variant = "secondary",
        width = "23.8%", height = 42, fontSize = 12, padH = 4, gap = 3, onClick = OpenCodex,
    }
    refs.titleComboBtn = IconActionBtn {
        icon = "title_cards", iconSize = 14, text = "组合表", variant = "secondary",
        width = "23.8%", height = 42, fontSize = 12, padH = 4, gap = 3, onClick = OpenCombos,
    }
    refs.titleSetBtn = IconActionBtn {
        icon = "gear", iconSize = 14, text = "设置", variant = "secondary",
        width = "23.8%", height = 42, fontSize = 12, padH = 4, gap = 3, overflow = "visible", extra = dot,
        onClick = OpenSettings,
    }

    local bottomCta = UI.Column {
        width = "100%", flexShrink = 0, alignItems = "center", gap = 6,
        children = {
            refs.titleStartBtn,
            UI.Row { width = "100%", height = 44, flexShrink = 0, justifyContent = "space-between", overflow = "visible", children = {
                refs.titleNewRunBtn,
                refs.titleCodexBtn,
                refs.titleComboBtn,
                refs.titleSetBtn,
            } },
        },
    }

    refs.titlePage = UI.Panel {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        flexDirection = "column", paddingTop = 26, paddingBottom = 14, paddingHorizontal = 8,
        backgroundColor = PAL.bgDeep,
        children = {
            Views.ImageBackdrop { key = "title_bg", fit = "cover", fallbackColor = PAL.bgDeep },
            titleBanner,
            recordPill,
            UI.Panel { width = "100%", flexGrow = 4.5, flexBasis = 0, backgroundColor = TRANSPARENT, borderWidth = 0, pointerEvents = "none" },
            bottomCta,
            UI.Panel { width = "100%", flexGrow = 1.0, flexBasis = 0, backgroundColor = TRANSPARENT, borderWidth = 0, pointerEvents = "none" },
        },
    }
    return refs.titlePage
end

local function BuildGamePage()
    refs.wave = NumLabel(12, PAL.text)
    refs.gold = NumLabel(12, PAL.luck)
    refs.wall = nil

    local function HudChip(iconKind, lbl, onTap, extra)
        local ch = { Views.Icon { kind = iconKind, size = 14 }, lbl }
        if extra then ch[#ch + 1] = extra end
        return UI.Panel {
            height = 28, paddingHorizontal = 6, borderRadius = 8, flexShrink = 0,
            flexDirection = "row", alignItems = "center", gap = 3, overflow = "visible",
            backgroundColor = { 42, 24, 14, 238 }, borderWidth = 1.2, borderColor = { 216, 168, 76, 235 },
            onClick = onTap,
            children = ch,
        }
    end

    local hudDot = Views.RedDot { position = "absolute", top = -3, right = -3, size = 11 }
    refs.unreadDots = refs.unreadDots or {}
    refs.unreadDots[#refs.unreadDots + 1] = hudDot
    local hudSetBtn = GameButton {
        text = "设置", variant = "secondary",
        width = 76, minHeight = 30, height = 30, padH = 8, padV = 2, fontSize = 13,
        overflow = "visible", children = { hudDot },
        onClick = OpenSettings,
    }

    refs.hudBoxLabel = NumLabel(12, PAL.luck)
    refs.hudBoxDot = Views.RedDot { position = "absolute", top = -3, right = -3, size = 10 }
    refs.hudBoxDot:Hide()
    local hudWaveChip = HudChip("flag", refs.wave)
    local hudGoldChip = HudChip("coin", refs.gold)
    refs.hudBoxBtn = HudChip("mystery_box", refs.hudBoxLabel, function() clickSfx(); OpenMysteryBox() end, refs.hudBoxDot)

    local hud = UI.Row {
        width = "100%", height = 44, flexShrink = 0, alignItems = "center",
        paddingLeft = 6, paddingRight = 76, gap = 3, overflow = "visible",
        backgroundColor = TRANSPARENT,
        children = {
            Views.NineSliceFrame { variant = "ui_hud_bar", slice = SLICE_HUD, dstSlice = SLICE_HUD_DST, radius = 8 },
            hudWaveChip, hudGoldChip, refs.hudBoxBtn, UI.Spacer(), hudSetBtn,
        },
    }

    refs.battle = Views.BattleView {
        width = "100%", flexGrow = 1, flexBasis = 0,
        onClick = function(w, e)
            if not e or not e.x or not e.y then return end
            if Game.resolveT >= 0 or (Game.state ~= "prep" and Game.state ~= "battle") then return end
            local l = w:GetAbsoluteLayout()
            if not l or l.w <= 0 or l.h <= 0 then return end
            local bx = (e.x - l.x) * (Battle.W / l.w)
            local by = (e.y - l.y) * (Battle.H / l.h)
            local bestU, bestD = nil, 1e9
            for _, u in ipairs(Game.battle.units or {}) do
                local starScale = ((u.star or 1) >= 3 and 1.12) or (u.star == 2 and 1.05) or 1
                local cy = u.y - Battle.CARD_H * 0.5 * starScale
                if math.abs(bx - u.x) <= 31 * starScale and math.abs(by - cy) <= 44 * starScale then
                    local d = (bx - u.x) ^ 2 + (by - cy) ^ 2
                    if d < bestD then bestU, bestD = u, d end
                end
            end
            if bestU then
                clickSfx()
                if Game.absorbDonor then
                    refs.tryAbsorbOnto(bestU)
                else
                    OpenHeroDetail(bestU.type, bestU.star, bestU)
                end
            end
        end,
    }

    refs.speedBtn = GameButton { text = "1×速", variant = "secondary", grow = 1, minHeight = 34, height = 34, padH = 4, padV = 2, fontSize = 13, minWidth = 0,
        onClick = function() Game.ToggleSpeed() end }
    refs.autoBtn = GameButton { text = "自动:关", variant = "secondary", grow = 1, minHeight = 34, height = 34, padH = 4, padV = 2, fontSize = 13, minWidth = 0,
        onClick = function() Game.ToggleAuto() end }
    refs.bagBtn = GameButton { text = "卡组·10", variant = "secondary", grow = 1, minHeight = 34, height = 34, padH = 4, padV = 2, fontSize = 13, minWidth = 0,
        onClick = function() OpenBagModal("prep") end }
    refs.equipBtn = GameButton { text = "装备·0", variant = "secondary", grow = 1, minHeight = 34, height = 34, padH = 4, padV = 2, fontSize = 13, minWidth = 0,
        onClick = function() OpenEquipModal() end }

    local toolStrip = UI.Row {
        width = "100%", height = 36, flexShrink = 0, gap = 4,
        children = { refs.speedBtn, refs.autoBtn, refs.bagBtn, refs.equipBtn },
    }

    refs.tray = Views.TrayView { width = "100%", height = 196, flexShrink = 0,
        onClick = function() clickSfx(); Game.Throw() end }

    refs.throwBtn = GameButton { text = "抓一把", variant = "primary", grow = 2, minHeight = 46, fontSize = 18,
        onClick = function()
            if Game.state == "prep" and Game.throwsLeft <= 0 then Game.StartBattle() else Game.Throw() end
        end }
    local comboBtn = GameButton { text = "图鉴", grow = 1, minHeight = 46, fontSize = 15, onClick = OpenCombos }

    refs.actionRow = UI.Row { width = "100%", gap = 8, children = { comboBtn, refs.throwBtn } }
    local bottom = UI.Panel {
        width = "100%", flexShrink = 0, flexDirection = "column", gap = 6,
        paddingHorizontal = 8, paddingTop = 6, paddingBottom = 10,
        backgroundColor = PAL.woodDark,
        children = { toolStrip, refs.tray, refs.actionRow },
    }

    -- 每把结算弹窗：画在战场区域上（牌桌留在下面可见），全屏接收点击 = 跳过
    refs.reveal = RevealView {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        anchor = function() return refs.battle end,
        onClick = function(w, e)
            if w and w.HandleClick then w:HandleClick(e) else Game.SkipReveal() end
        end,
    }
    refs.reveal:Hide()

    refs.fusionPill = FramedBox("ui_cell_selected", SLICE_CELL, 10, {
        position = "absolute", top = 80, left = 68, right = 68, height = 32,
        paddingHorizontal = 10, flexDirection = "row", justifyContent = "center", alignItems = "center", gap = 5,
        onClick = function() clickSfx(); OpenMythicModal() end,
    }, {
        Views.Icon { kind = "crown", size = 18 },
        UI.Label { text = "4★神话可融合 · 点击降临", fontSize = 12, fontWeight = "bold", fontColor = PAL.luck },
    })
    refs.fusionPill:Hide()

    refs.gamePage = UI.Panel {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        flexDirection = "column",
        children = { hud, refs.battle, bottom, refs.reveal, refs.fusionPill },
    }
    return refs.gamePage
end

---------------------------------------------------------------------------
-- 9B. 交互式教学气泡与挖空高亮层（第一关前固定教学关）
---------------------------------------------------------------------------
local function getTutorialHole()
    if not Game.isTutorial then return nil end
    local st = TutorialScript.GetStep(Game.tutorialStep)
    if not st or not st.target then return nil end
    if st.target == "tray_and_throw" and refs.tray and refs.actionRow then
        local tl = refs.tray:GetAbsoluteLayout()
        local al = refs.actionRow:GetAbsoluteLayout()
        if tl.w > 0 and al.w > 0 then
            return { x = tl.x, y = tl.y, w = tl.w, h = (al.y + al.h) - tl.y }
        end
    elseif st.target == "throw_btn" and refs.throwBtn then
        local l = refs.throwBtn:GetAbsoluteLayout()
        if l.w > 0 and l.h > 0 then return l end
    elseif st.target == "battle" and refs.battle then
        local bl = refs.battle:GetAbsoluteLayout()
        if bl.w > 0 and bl.h > 0 then
            return {
                x = bl.x + 8,
                y = bl.y + math.floor(bl.h * 0.46),
                w = bl.w - 16,
                h = math.floor(bl.h * 0.52),
            }
        end
    end
    return nil
end

local function onTutorialHoleClick()
    if not Game.isTutorial then return end
    local st = TutorialScript.GetStep(Game.tutorialStep)
    if not st then return end
    clickSfx()
    if st.mode == "wait_throw" then
        Game.Throw()
    elseif st.mode == "wait_battle" then
        Game.StartBattle()
    elseif st.mode == "explain" then
        Game.AdvanceTutorial()
    end
end

local function BuildTutorialLayer()
    refs.tutSpotlight = Views.TutorialSpotlight {
        getHole = getTutorialHole,
        onHoleClick = onTutorialHoleClick,
        hideScrim = false,
        showArrow = true,
    }

    refs.tutTitle = UI.Label { text = "", fontSize = 15, fontWeight = "bold", fontColor = PAL.luck, width = "100%" }
    refs.tutBody = UI.Label { text = "", fontSize = 13, fontColor = PAL.text, whiteSpace = "normal", lineHeight = 1.35, width = "100%" }
    refs.tutSkipBtn = GameButton {
        text = "跳过教学", variant = "secondary", width = 94, minHeight = 32, height = 32, padH = 12, padV = 2, fontSize = 11, marginLeft = 8,
        onClick = function() Game.SkipTutorial() end,
    }

    refs.tutChips = {}
    local chipPanels = {}
    for i = 1, 3 do
        local wCard = Views.MiniCard { width = 26, height = 36, rank = "J", suit = "S" }
        local wDie = Views.MiniDie { width = 30, height = 30, val = 6 }
        local wIcon = Views.Icon { kind = "coin_copper", size = 30 }
        local wCombo = Views.ComboGlyph { combo = "pair", width = 38, height = 30 }
        wCard:Hide(); wDie:Hide(); wIcon:Hide(); wCombo:Hide()
        local lbl = UI.Label { text = "", fontSize = 11, fontWeight = "bold", fontColor = PAL.text, whiteSpace = "normal", width = "100%" }
        local panel = FramedBox("ui_cell", SLICE_CELL, 8, {
            width = "31.8%", height = 46, flexShrink = 0, flexDirection = "row", alignItems = "center", gap = 4, paddingHorizontal = 6,
        }, {
            UI.Panel { width = 36, height = 36, flexShrink = 0, justifyContent = "center", alignItems = "center",
                children = { wCard, wDie, wIcon, wCombo } },
            UI.Panel { flexGrow = 1, flexBasis = 0, minWidth = 0, children = { lbl } },
        })
        refs.tutChips[i] = { panel = panel, card = wCard, die = wDie, icon = wIcon, combo = wCombo, label = lbl }
        chipPanels[i] = panel
    end
    refs.tutVisualRow = UI.Row {
        width = "100%", height = 46, flexShrink = 0, justifyContent = "space-between",
        children = chipPanels,
    }
    refs.tutVisualRow:Hide()

    refs.tutNextBtn = GameButton {
        text = "继续 →", variant = "primary", width = "100%", minHeight = 40, height = 40, fontSize = 15,
        onClick = function() Game.AdvanceTutorial() end,
    }
    refs.tutNextBtn:Hide()

    refs.tutBubble = FramedBox("ui_panel", SLICE_PANEL, 14, {
        width = "100%", flexShrink = 0, flexDirection = "column", gap = 8,
        paddingTop = 24, paddingBottom = 20, paddingHorizontal = 20,
        onClick = function() end,
    }, {
        UI.Row { width = "100%", height = 34, flexShrink = 0, alignItems = "center", children = {
            Views.Icon { kind = "sword", size = 26, marginRight = 8, flexShrink = 0 },
            UI.Panel { flexGrow = 1, flexBasis = 0, minWidth = 0, overflow = "hidden", children = { refs.tutTitle } },
            refs.tutSkipBtn,
        } },
        refs.tutBody,
        refs.tutVisualRow,
        refs.tutNextBtn,
    })

    refs.tutLayer = UI.Panel {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        flexDirection = "column", justifyContent = "flex-end", paddingHorizontal = 12, paddingTop = 52, paddingBottom = 276,
        pointerEvents = "box-none",
        children = { refs.tutSpotlight, refs.tutBubble },
    }
    refs.tutLayer:Hide()
    return refs.tutLayer
end

---------------------------------------------------------------------------
-- 公开入口：Build / StartCloudCheck / OnState / Refresh / Update
---------------------------------------------------------------------------
function Screens.Build()
    refs.unreadDots = {}
    refs.toastLabel = UI.Label { text = "", fontSize = 14, fontWeight = "bold", fontColor = PAL.luck, textAlign = "center" }
    refs.toastBar = FramedBox("ui_pill", SLICE_PILL, 12, {
        position = "absolute", top = 54, alignSelf = "center", paddingHorizontal = 16, paddingVertical = 8,
        pointerEvents = "none",
    }, { refs.toastLabel })
    refs.toastBar:Hide()

    local root = UI.SafeAreaView {
        width = "100%", height = "100%", nativeMenuInset = false, backgroundColor = PAL.bgDeep,
        children = {
            BuildGamePage(),
            BuildTutorialLayer(),
            BuildTitlePage(),
            BuildReward(),
            BuildShopModal(),
            BuildCombos(),
            BuildOver(),
            BuildBagModal(),
            BuildEquipModal(),
            BuildMysteryBoxModal(),
            BuildCodex(),
            BuildSettings(),
            BuildLineupsModal(),
            BuildResetConfirmModal(),
            BuildGuideModal(),
            BuildUpdateNotes(),
            BuildHeroDetailModal(),
            BuildImprintModal(),
            BuildPromoModal(),
            BuildMythicModal(),
            BuildAbsorbBar(),
            BuildCloudFailModal(),
            refs.toastBar,
        },
    }
    refs.rewardOverlay:Hide()
    refs.shopOverlay:Hide()
    refs.bagOverlay:Hide()
    refs.equipOverlay:Hide()
    refs.boxOverlay:Hide()
    refs.comboOverlay:Hide()
    refs.codexOverlay:Hide()
    refs.settingsOverlay:Hide()
    refs.lineupsOverlay:Hide()
    refs.resetConfirmOverlay:Hide()
    refs.guideOverlay:Hide()
    refs.notesOverlay:Hide()
    refs.heroDetailOverlay:Hide()
    refs.imprintOverlay:Hide()
    refs.promoOverlay:Hide()
    refs.mythicOverlay:Hide()
    refs.overOverlay:Hide()
    refs.cloudFailOverlay:Hide()

    Game.listeners.state = Screens.OnState
    Game.listeners.toast = Screens.ShowToast
    Game.listeners.save = function() triggerSave(false) end
    Game.listeners.throw = function() Audio.Unlock(); Audio.Play("throw"); Audio.Vibrate(14) end
    Game.listeners.bounce = function() Audio.Play("bounce") end
    Game.listeners.coin = function() Audio.Play("coin") end
    Game.listeners.combo = function() Audio.Play("combo"); Audio.Vibrate(22) end
    Game.listeners.summon = function() Audio.Play("summon") end
    Game.listeners.merge = function() Audio.Play("merge"); Audio.Vibrate(24) end
    Game.listeners.equip = function() Audio.Play("merge"); Audio.Vibrate(14) end
    Game.listeners.hit = function() Audio.Play("hit", 0.32) end
    Game.listeners.vfx = function(key, gain) Audio.PlayVfx(key, gain) end
    Game.listeners.wall_hit = function() Audio.Play("wall_hit"); Audio.Vibrate(20) end
    Game.listeners.curse = function() Audio.Play("curse"); Audio.Vibrate(26) end
    Game.listeners.purify = function() Audio.Play("purify"); Audio.Vibrate(18) end
    Game.listeners.win = function() Audio.Play("win"); Audio.Vibrate(35) end
    Game.listeners.boss_die = function() Audio.Play("win"); Audio.Vibrate(35) end
    Game.listeners.lose = function() Audio.Play("lose"); Audio.Vibrate(40) end
    Game.listeners.click = function() Audio.Play("click") end
    Game.listeners.slot_tick = function() Audio.Play("slot_tick", 0.52) end
    Game.listeners.slot_stop = function() Audio.Play("slot_stop", 0.72) end
    Game.listeners.siege_warn = function() Audio.Play("siege_warn", 0.68) end

    Screens.OnState()
    syncSettingsViews()
    Game.dirty = true
    return root
end

function Screens.StartCloudCheck()
    Save.Startup({
        onReady = function(env)
            if env and env.body then
                if env.body.meta then Game.ImportMeta(env.body.meta) end
                if env.body.run then Game.ImportRun(env.body.run) end
            end
            Audio.ApplySettings(Save.prefs)
            syncSettingsViews()
            Game.dirty = true
        end,
        onCloudFail = function()
            syncSettingsViews()
            if refs.cloudFailOverlay then refs.cloudFailOverlay:Show() end
        end,
    })
end

function Screens.OnState()
    if not refs.gamePage then return end
    local isTitle = Game.state == "title"
    refs.titlePage:SetVisible(isTitle)
    refs.gamePage:SetVisible(not isTitle)
    if isTitle then
        refs.rewardOverlay:Hide()
        if refs.shopOverlay then refs.shopOverlay:Hide() end
        refs.overOverlay:Hide()
        if refs.equipOverlay then refs.equipOverlay:Hide() end
        if refs.boxOverlay then refs.boxOverlay:Hide() end
        if refs.heroDetailOverlay then refs.heroDetailOverlay:Hide() end
        local hasRun = Game.HasActiveRun()
        refs.titleStartBtn:SetText(hasRun and ("继续征战 · 第" .. Game.wave .. "波") or "开始冒险")
        refs.titleNewRunBtn:SetVisible(hasRun)
        local bw = hasRun and "23.8%" or "31.8%"
        refs.titleNewRunBtn:SetStyle({ width = bw })
        refs.titleCodexBtn:SetStyle({ width = bw })
        refs.titleComboBtn:SetStyle({ width = bw })
        refs.titleSetBtn:SetStyle({ width = bw })
        refs.titleStatLabel:SetText(string.format("最高第 %d 波 · 幸运徽章 %d", Game.meta.best or 0, Game.meta.medals or 0))
    elseif Game.state == "reward" then
        if refs.shopOverlay then refs.shopOverlay:Hide() end
        if refs.bagOverlay then refs.bagOverlay:Hide() end
        if refs.equipOverlay then refs.equipOverlay:Hide() end
        if refs.boxOverlay then refs.boxOverlay:Hide() end
        if refs.heroDetailOverlay then refs.heroDetailOverlay:Hide() end
        OpenReward()
    elseif Game.state == "shop" then
        refs.rewardOverlay:Hide()
        if refs.equipOverlay then refs.equipOverlay:Hide() end
        if refs.boxOverlay then refs.boxOverlay:Hide() end
        if refs.heroDetailOverlay then refs.heroDetailOverlay:Hide() end
        OpenShop()
    elseif Game.state == "over" or Game.state == "win" then
        if refs.bagOverlay then refs.bagOverlay:Hide() end
        local win = Game.state == "win"
        local offerEndless = win and Game.canContinueEndless == true
        if offerEndless then
            refs.overTitle:SetText("第 " .. Game.wave .. " 波通关！")
            refs.overSub:SetText("选择【见好就收】领取双倍徽章凯旋，或携全部神装挑战无尽魔潮！")
            refs.overSub:SetFontColor(PAL.luck)
        elseif win then
            refs.overTitle:SetText("双倍凯旋！")
            refs.overSub:SetText("已锁定双倍幸运徽章奖励 · 荣耀满载而归")
            refs.overSub:SetFontColor(PAL.good)
        elseif Game.endless then
            refs.overTitle:SetText("无尽魔潮 · 止步第 " .. Game.wave .. " 波")
            refs.overSub:SetText("历史最高第 " .. (Game.meta.best or Game.wave) .. " 波 · 幸运徽章已结算")
            refs.overSub:SetFontColor(PAL.textDim)
        else
            refs.overTitle:SetText("城墙失守")
            refs.overSub:SetText("强化卡组与站位后再次挑战厄运军团吧")
            refs.overSub:SetFontColor(PAL.textDim)
        end
        refs.overTitle:SetFontColor(win and PAL.luck or PAL.bad)
        refs.overIcon.props.kind = win and "crown" or "heart"
        refs.overWave:SetText("第" .. Game.wave .. "波")
        refs.overBest:SetText("最佳" .. (Game.meta.best or Game.best or 1))
        refs.overMedals:SetText("+" .. (Game.lastRunMedals or 0))
        refs.overDefaultRow:SetVisible(not offerEndless)
        refs.overEndlessRow:SetVisible(offerEndless)
        refs.rewardOverlay:Hide()
        if refs.shopOverlay then refs.shopOverlay:Hide() end
        if refs.equipOverlay then refs.equipOverlay:Hide() end
        if refs.boxOverlay then refs.boxOverlay:Hide() end
        if refs.heroDetailOverlay then refs.heroDetailOverlay:Hide() end
        if refs.mythicOverlay then refs.mythicOverlay:Hide() end
        refs.overOverlay:Show()
    else
        refs.rewardOverlay:Hide()
        if refs.shopOverlay then refs.shopOverlay:Hide() end
        refs.overOverlay:Hide()
    end
    refreshUnreadDots()
end

local function setText(key, w, v)
    if shown[key] ~= v then shown[key] = v; w:SetText(v) end
end
local function setDisabled(key, w, v)
    if shown[key] ~= v then shown[key] = v; w:SetDisabled(v) end
end

local function syncTutorialLayer()
    if not refs.tutLayer then return end
    local st = Game.isTutorial and Game.state ~= "title" and not Game.tutorialWaitingResolve and not Game.Busy()
        and TutorialScript.GetStep(Game.tutorialStep) or nil
    if not st then
        refs.tutLayer:Hide()
        return
    end
    refs.tutLayer:Show()
    refs.tutTitle:SetText(st.title or "")
    refs.tutBody:SetText(st.text or "")

    local isWatch = st.mode == "battle_watch"
    refs.tutSpotlight.props.hideScrim = isWatch
    refs.tutSpotlight.props.showArrow = (st.target ~= nil)
    refs.tutSpotlight.props.pointerEvents = isWatch and "none" or "auto"
    refs.tutSkipBtn:SetVisible(st.mode ~= "complete")

    if st.bubblePos == "bottom_of_battle" then
        refs.tutLayer:SetStyle({ justifyContent = "flex-start", paddingTop = 54, paddingBottom = 20 })
    elseif st.bubblePos == "top_hud" then
        refs.tutLayer:SetStyle({ justifyContent = "flex-end", paddingTop = 52, paddingBottom = 24 })
    elseif st.bubblePos == "center" then
        refs.tutLayer:SetStyle({ justifyContent = "center", paddingTop = 44, paddingBottom = 44 })
    else
        refs.tutLayer:SetStyle({ justifyContent = "flex-end", paddingTop = 52, paddingBottom = 276 })
    end

    local vis = st.visual
    if vis and #vis > 0 then
        refs.tutVisualRow:Show()
        local pct = (#vis == 2) and "48.8%" or "31.8%"
        for i, chip in ipairs(refs.tutChips) do
            local item = vis[i]
            chip.panel:SetVisible(item ~= nil)
            if item then
                chip.panel:SetStyle({ width = pct })
                chip.label:SetText(item.label or "")
                chip.card:SetVisible(item.kind == "card")
                chip.die:SetVisible(item.kind == "die")
                chip.icon:SetVisible(item.kind == "coin")
                chip.combo:SetVisible(item.kind == "combo")
                if item.kind == "card" then
                    chip.card.props.rank = item.rank
                    chip.card.props.suit = item.suit
                elseif item.kind == "die" then
                    chip.die.props.val = item.val
                elseif item.kind == "coin" then
                    chip.icon.props.kind = "coin_" .. (item.coinType or "copper")
                elseif item.kind == "combo" then
                    chip.combo.props.combo = item.key
                end
            end
        end
    else
        refs.tutVisualRow:Hide()
    end

    if st.nextText then
        refs.tutNextBtn:SetText(st.nextText)
        refs.tutNextBtn:Show()
    else
        refs.tutNextBtn:Hide()
    end
end

local MODAL_KEYS = { "rewardOverlay", "shopOverlay", "bagOverlay", "equipOverlay", "boxOverlay", "comboOverlay", "codexOverlay",
    "settingsOverlay", "lineupsOverlay", "guideOverlay", "notesOverlay", "heroDetailOverlay", "mythicOverlay", "cloudFailOverlay", "resetConfirmOverlay" }

function Screens.Refresh(dt)
    -- 背景音乐按状态切换：标题 → 酒馆主题；Boss 波（备战/战斗）→ 骰魔主题；其余 → 战斗主题
    local track = "battle"
    if Game.state == "title" then
        track = "title"
    elseif not Game.isTutorial and Config.BOSS_EVERY and Game.wave > 0 and Game.wave % Config.BOSS_EVERY == 0
        and (Game.state == "battle" or Game.state == "prep") then
        track = "boss"
    end
    if shown.musicTrack ~= track then
        shown.musicTrack = track
        Audio.SetMusicTrack(track)
    end

    -- 流派养成：离开备战自动退出吸收模式；备战空闲时自动弹出 3★ 晋升二选一
    if Game.absorbDonor and (Game.state ~= "prep" or Game.resolveT >= 0) then
        Game.absorbDonor = nil
        if refs.absorbBar then refs.absorbBar:Hide() end
    end
    if Game.state == "prep" and Game.resolveT < 0 and not Game.absorbDonor and refs.promoOverlay
        and not refs.promoOverlay:IsVisible() and not refs.imprintOverlay:IsVisible()
        and (Game.summonIdx or 1) > #(Game.summonQ or {})
        and not (Game.battle and Game.battle.HasPendingMerge and Game.battle:HasPendingMerge()) then
        local busyModal = false
        for _, key in ipairs(MODAL_KEYS) do
            if refs[key] and refs[key]:IsVisible() then busyModal = true break end
        end
        if not busyModal and not Game.isTutorial then
            local pu = Game.NextPendingPromotion()
            if pu then OpenPromotion(pu) end
        end
    end

    -- 结算弹窗显隐（只在状态变化时切换）
    local revealOn = Game.resolveT >= 0 and Game.outcome ~= nil and Game.state == "prep"
        and (not Game.reveal or Game.resolveT < Game.reveal.close)
    if refs.reveal and shown.revealOn ~= revealOn then
        shown.revealOn = revealOn
        refs.reveal:SetVisible(revealOn)
    end
    if toastTimer > 0 then
        toastTimer = toastTimer - (dt or 0)
        if toastTimer <= 0 and refs.toastBar then refs.toastBar:Hide() end
    end
    if not Game.dirty then return end
    Game.dirty = false

    local b = Game.battle
    local waveStr = Game.isTutorial and "教学关"
        or (Game.endless and ("无尽" .. tostring(Game.wave) .. "波")
            or (tostring(Game.wave) .. "/" .. tostring(Config.RUN_WAVES or 10) .. "波"))
    if shown.waveStr ~= waveStr then shown.waveStr = waveStr; setText("wave", refs.wave, waveStr) end
    if shown.goldN ~= Game.gold then
        shown.goldN = Game.gold
        local g = Game.gold
        local goldStr = g >= 10000 and string.format("金%.1f万", g / 10000) or ("金" .. tostring(g))
        setText("gold", refs.gold, goldStr)
    end

    local mode, n = Game.state, Game.throwsLeft
    if mode == "prep" and n <= 0 then mode = "start" end
    if shown.throwMode ~= mode or shown.throwN ~= n then
        shown.throwMode, shown.throwN = mode, n
        if mode == "prep" then setText("throw", refs.throwBtn, n > 1 and ("抓一把×" .. n) or "抓一把")
        elseif mode == "start" then setText("throw", refs.throwBtn, "开战")
        else setText("throw", refs.throwBtn, "战斗中") end
    end
    local throwDisabled = (mode == "prep" and not Game.CanThrow()) or (mode == "start" and not Game.CanStartBattle()) or (mode ~= "prep" and mode ~= "start")
    setDisabled("throwDis", refs.throwBtn, throwDisabled)

    setText("speed", refs.speedBtn, Game.speed == 2 and "2×速" or "1×速")
    setText("auto", refs.autoBtn, Game.autoMode and "自动:开" or "自动:关")
    local curses = Game.CountCurses()
    local bagLabel = curses > 0 and ("卡组·" .. #Game.bag .. "!") or ("卡组·" .. #Game.bag)
    setText("bag", refs.bagBtn, bagLabel)
    local eqCnt = #(Game.equipInventory or {})
    local mCnt = #(Game.mountInventory or {})
    setText("equip", refs.equipBtn, mCnt > 0 and ("装" .. eqCnt .. "·骑" .. mCnt) or ("装备·" .. eqCnt))
    if refs.fusionPill then
        local canFuse = Game.state == "prep" and not Game.isTutorial and not Game.absorbDonor
            and Game.resolveT < 0
            and #( (Game.battle and Game.battle.FindAvailableFusions) and Game.battle:FindAvailableFusions() or {} ) > 0
        refs.fusionPill:SetVisible(canFuse)
    end
    local boxCnt = Game.mysteryBoxes or 0
    if shown.boxCnt ~= boxCnt then
        shown.boxCnt = boxCnt
        setText("hudBox", refs.hudBoxLabel, "盲盒" .. tostring(boxCnt))
        if refs.hudBoxDot then refs.hudBoxDot:SetVisible(boxCnt > 0) end
    end

    if Game.state == "title" then
        local hasRun = Game.HasActiveRun()
        setText("tStart", refs.titleStartBtn, hasRun and ("继续征战 · 第" .. Game.wave .. "波") or "开始冒险")
        refs.titleNewRunBtn:SetVisible(hasRun)
        local bw = hasRun and "23.8%" or "31.8%"
        refs.titleNewRunBtn:SetStyle({ width = bw })
        refs.titleCodexBtn:SetStyle({ width = bw })
        refs.titleComboBtn:SetStyle({ width = bw })
        refs.titleSetBtn:SetStyle({ width = bw })
        setText("tStat", refs.titleStatLabel, string.format("最高第 %d 波 · 幸运徽章 %d", Game.meta.best or 0, Game.meta.medals or 0))
    end

    syncTutorialLayer()
end

-- 供 QA / 自动化截屏受控切页用
Screens.Refs = refs
Screens.OpenBagModal = OpenBagModal
Screens.OpenShop = OpenShop
Screens.OpenEquipModal = OpenEquipModal
Screens.OpenMysteryBox = OpenMysteryBox
Screens.OpenCombos = OpenCombos
Screens.OpenCodex = OpenCodex
Screens.OpenSettings = OpenSettings
Screens.OpenLineups = OpenLineups
Screens.OpenResetConfirm = function() if refs.resetConfirmOverlay then refs.resetConfirmOverlay:Show() end end
Screens.OpenGuide = OpenGuide
Screens.OpenUpdateNotes = OpenUpdateNotes
Screens.SetCodexTab = function(t) codexTab = t; refreshCodex() end
Screens.SetCodexHeroPage = function(p)
    local maxP = math.max(1, math.ceil(#Config.UNIT_RANK_ORDER / HERO_PAGE_SIZE))
    heroCodexPage = math.max(1, math.min(maxP, tonumber(p) or 1))
    heroCodexSelIdx = (heroCodexPage - 1) * HERO_PAGE_SIZE + 1
    refreshCodex()
end
Screens.SetCombosTab = function(t) combosTab = t; refreshCombosModal() end
Screens.SetCombosHeroPage = function(p)
    local maxP = math.max(1, math.ceil(#Config.UNIT_RANK_ORDER / HERO_PAGE_SIZE))
    comboHeroPage = math.max(1, math.min(maxP, tonumber(p) or 1))
    comboHeroSelIdx = (comboHeroPage - 1) * HERO_PAGE_SIZE + 1
    refreshCombosModal()
end
Screens.SetEquipTab = function(t) equipTab = t; refreshEquipModal() end
Screens.OpenMythicModal = OpenMythicModal
Screens.OpenHeroDetail = OpenHeroDetail
Screens.OpenImprintPick = OpenImprintPick
Screens.OpenPromotion = OpenPromotion
Screens.BeginAbsorb = function(u) refs.beginAbsorb(u) end

return Screens
