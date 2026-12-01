-- Screens.lua
-- 整棵 UI 树只在 Build() 里建一次；之后只通过 Refresh()/OnState() 改属性（SetText/SetDisabled/SetVisible/SetStyle）。
--
-- 竖屏布局（360×667 验算）：
--   ┌ HUD 44（右侧留 110 给平台胶囊）─────────┐
--   │ BattleView  flexGrow=1（≈ 330~530）     │  战场
--   ├ 底部操作区（拇指热区）──────────────────┤
--   │ TrayView 176（点击即掷骰）              │
--   │ [组合] [加注·5] [   掷骰×3   ]          │  次左主右，主按钮 2 倍宽
--   └─────────────────────────────────────────┘
-- 浮层：奖励三选一 / 组合表 / 结算，绝对定位叠在最上层，遮罩 Alpha 120（≈47%）

local UI = require("urhox-libs/UI")
local Config = require("game/Config")
local Game = require("game/Game")
local Views = require("game/Views")

local Screens = {}
local PAL = Config.PAL
local refs = {}
local shown = {}

local OVERLAY_BG = { 16, 10, 24, 120 }
local CARD_BG = { 58, 40, 34, 255 }
local CELL_BG = { 40, 28, 34, 255 }
local CELL_SEL = { 228, 184, 92, 255 }
local CELL_IDLE = { 90, 66, 52, 255 }

---------------------------------------------------------------------------
-- 按钮：按压缩放反馈 + 主次配色
---------------------------------------------------------------------------
local BTN = {
    primary   = { bg = { 236, 172, 44, 255 }, hover = { 246, 188, 64, 255 }, press = { 206, 146, 28, 255 }, fg = PAL.ink },
    secondary = { bg = { 92, 62, 46, 255 }, hover = { 108, 74, 56, 255 }, press = { 72, 48, 36, 255 }, fg = PAL.text },
}

local function GameButton(opts)
    local c = BTN[opts.variant or "secondary"]
    return UI.Button {
        text = opts.text,
        variant = opts.variant or "secondary",
        fontSize = opts.fontSize or 17,
        minHeight = opts.minHeight or 52,
        flexGrow = opts.grow or 0,
        flexBasis = opts.grow and 0 or "auto",
        flexShrink = opts.grow and 1 or 0,
        width = opts.width,
        minWidth = opts.minWidth,
        alignSelf = opts.alignSelf,
        paddingHorizontal = 8,
        borderRadius = 14,
        backgroundColor = c.bg,
        hoverBackgroundColor = c.hover,
        pressedBackgroundColor = c.press,
        textColor = c.fg,
        transition = "scale 0.1s easeOut",
        onPointerDown = function(e, w) w:SetStyle({ scale = 0.94 }) end,
        onPointerUp = function(e, w) w:SetStyle({ scale = 1.0 }) end,
        onPointerLeave = function(e, w) w:SetStyle({ scale = 1.0 }) end,
        onClick = function(w, e) opts.onClick(w, e) end,
    }
end

local function Stat(kind, label)
    return UI.Row {
        alignItems = "center", gap = 4, flexShrink = 0,
        children = { Views.Icon { kind = kind, size = 22 }, label },
    }
end

local function NumLabel(size, color)
    return UI.Label { text = "0", fontSize = size or 18, fontWeight = "bold", fontColor = color or PAL.text }
end

local function Overlay(card, onClickOutside)
    local ov = UI.Panel {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        backgroundColor = OVERLAY_BG,
        justifyContent = "center", alignItems = "center",
        children = { card },
        onClick = function(w, e)
            if not onClickOutside then return end
            -- 只有点到卡片外的遮罩才关闭（不依赖事件冒泡语义）
            local l = card:GetAbsoluteLayout()
            if e and e.x and (e.x < l.x or e.x > l.x + l.w or e.y < l.y or e.y > l.y + l.h) then
                onClickOutside()
            end
        end,
    }
    return ov
end

local function Card(height, children)
    return UI.Panel {
        width = "90%", height = height,
        flexDirection = "column", gap = 10, padding = 16,
        backgroundColor = CARD_BG, borderRadius = 18,
        borderWidth = 2, borderColor = PAL.brass,
        onClick = function() end,      -- 卡片本体吞掉点击
        children = children,
    }
end

---------------------------------------------------------------------------
-- 奖励三选一（网格 + 底部固定高度详情 + 居中主按钮）
---------------------------------------------------------------------------
local rewardSel = 1

local function SelectReward(i)
    rewardSel = i
    local r = Game.rewardOptions[i]
    for k, cell in ipairs(refs.rewardCells) do
        local on = k == i
        cell.panel:SetStyle({ borderColor = on and CELL_SEL or CELL_IDLE })
        cell.icon.props.selected = on
    end
    if r then
        refs.rewardDetailIcon.props.kind = r.icon
        refs.rewardDetailName:SetText(r.name)
        refs.rewardDetailDesc:SetText(r.desc)
    end
end

local function BuildReward()
    refs.rewardCells = {}
    local cells = {}
    for i = 1, 3 do
        local icon = Views.Icon { kind = "die", medal = true, width = "100%", height = 76 }
        local name = UI.Label { text = "", fontSize = 15, fontWeight = "bold", fontColor = PAL.text,
            width = "100%", textAlign = "center", maxLines = 1 }
        local tag = UI.Label { text = "", fontSize = 14, fontWeight = "bold", fontColor = PAL.luck,
            width = "100%", textAlign = "center", maxLines = 1 }
        local panel = UI.Panel {
            height = 128, flexDirection = "column", alignItems = "center", justifyContent = "center",
            gap = 2, padding = 6, borderRadius = 12,
            backgroundColor = CELL_BG, borderWidth = 2, borderColor = CELL_IDLE,
            onClick = function() SelectReward(i) end,
            children = { icon, name, tag },
        }
        refs.rewardCells[i] = { panel = panel, icon = icon, name = name, tag = tag }
        cells[i] = panel
    end
    refs.rewardDetailIcon = Views.Icon { kind = "die", size = 60 }
    refs.rewardDetailName = UI.Label { text = "", fontSize = 17, fontWeight = "bold", fontColor = PAL.luck, maxLines = 1 }
    refs.rewardDetailDesc = UI.Label { text = "", fontSize = 14, fontColor = PAL.text, whiteSpace = "normal",
        maxLines = 2, width = "100%" }
    refs.rewardTitle = UI.Label { text = "幸运奖励", fontSize = 22, fontWeight = "bold", fontColor = PAL.luck }

    refs.rewardBtn = GameButton { text = "选择", variant = "primary", width = "56%", minWidth = 148, alignSelf = "center",
        fontSize = 19, onClick = function(w)
            w:SetDisabled(true)                          -- 防连点；下次打开时解锁
            Game.PickReward(rewardSel)
        end }

    local card = Card(372, {
        UI.Row { width = "100%", height = 34, flexShrink = 0, alignItems = "center", justifyContent = "center", gap = 8,
            children = { Views.Icon { kind = "clover", size = 28 }, refs.rewardTitle } },
        UI.SimpleGrid { columns = 3, gap = 10, width = "100%", children = cells },
        UI.Row {                                         -- 固定高度详情区：切换选项弹窗 0 抖动
            width = "100%", height = 92, flexShrink = 0, alignItems = "center", gap = 10,
            padding = 10, borderRadius = 12, backgroundColor = { 32, 22, 28, 255 },
            children = {
                refs.rewardDetailIcon,
                UI.Column { flexGrow = 1, flexBasis = 0, flexShrink = 1, minWidth = 0, gap = 4,
                    children = { refs.rewardDetailName, refs.rewardDetailDesc } },
            },
        },
        refs.rewardBtn,
    })
    refs.rewardOverlay = Overlay(card, nil)          -- 必须选一个，点遮罩不关
    return refs.rewardOverlay
end

local function OpenReward()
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
    SelectReward(1)
    refs.rewardOverlay:Show()
end

---------------------------------------------------------------------------
-- 组合表（3×3 网格 + 底部固定高度详情；右上角 ×，点遮罩可关）
---------------------------------------------------------------------------
local function SelectCombo(i)
    local key = Config.COMBO_ORDER[i]
    for k, cell in ipairs(refs.comboCells) do
        cell:SetStyle({ borderColor = k == i and CELL_SEL or CELL_IDLE })
    end
    refs.comboDetailGlyph.props.combo = key
    refs.comboDetailName:SetText(Config.COMBOS[key].name)
    refs.comboDetailDesc:SetText(Config.COMBOS[key].desc)
end

local function BuildCombos()
    refs.comboCells = {}
    local cells = {}
    for i, key in ipairs(Config.COMBO_ORDER) do
        local info = Config.COMBOS[key]
        local cell = UI.Panel {
            height = 92, flexDirection = "column", alignItems = "center", justifyContent = "center",
            gap = 1, padding = 4, borderRadius = 10,
            backgroundColor = CELL_BG, borderWidth = 2, borderColor = CELL_IDLE,
            onClick = function() SelectCombo(i) end,
            children = {
                Views.ComboGlyph { combo = key, width = "100%", height = 54 },
                UI.Label { text = info.name, fontSize = 15, fontWeight = "bold", fontColor = PAL.text,
                    width = "100%", textAlign = "center", maxLines = 1 },
                UI.Label { text = info.short, fontSize = 12, fontColor = PAL.luck,
                    width = "100%", textAlign = "center", maxLines = 1 },
            },
        }
        refs.comboCells[i] = cell
        cells[i] = cell
    end
    refs.comboDetailGlyph = Views.ComboGlyph { combo = "pair_card", width = 72, height = 72 }
    refs.comboDetailName = UI.Label { text = "", fontSize = 17, fontWeight = "bold", fontColor = PAL.luck, maxLines = 1 }
    refs.comboDetailDesc = UI.Label { text = "", fontSize = 13, fontColor = PAL.text, whiteSpace = "normal",
        maxLines = 3, width = "100%" }

    local close
    local card = Card(492, {
        UI.Row { width = "100%", height = 44, flexShrink = 0, alignItems = "center",
            children = {
                UI.Label { text = "组合表", fontSize = 22, fontWeight = "bold", fontColor = PAL.luck },
                UI.Spacer(),
                UI.Panel { width = 44, height = 44, borderRadius = 22, backgroundColor = { 92, 62, 46, 255 },
                    justifyContent = "center", alignItems = "center",
                    onClick = function() close() end,
                    children = { Views.Icon { kind = "close", size = 22 } } },
            } },
        UI.SimpleGrid { columns = 3, gap = 8, width = "100%", children = cells },
        UI.Row { width = "100%", height = 98, flexShrink = 0, alignItems = "center", gap = 10,
            padding = 10, borderRadius = 12, backgroundColor = { 32, 22, 28, 255 },
            children = {
                refs.comboDetailGlyph,
                UI.Column { flexGrow = 1, flexBasis = 0, flexShrink = 1, minWidth = 0, gap = 4,
                    children = { refs.comboDetailName, refs.comboDetailDesc } },
            } },
    })
    close = function()
        refs.comboOverlay:Hide()
        Game.paused = false
        Game.dirty = true
    end
    refs.comboOverlay = Overlay(card, close)
    return refs.comboOverlay
end

local function OpenCombos()
    SelectCombo(1)
    Game.paused = true          -- 看说明时暂停战斗，不偷玩家时间
    Game.dirty = true
    refs.comboOverlay:Show()
end

---------------------------------------------------------------------------
-- 结算
---------------------------------------------------------------------------
local function BuildOver()
    refs.overWave = UI.Label { text = "", fontSize = 26, fontWeight = "bold", fontColor = PAL.text }
    refs.overBest = UI.Label { text = "", fontSize = 26, fontWeight = "bold", fontColor = PAL.luck }
    refs.overTitle = UI.Label { text = "城破了", fontSize = 26, fontWeight = "bold", fontColor = PAL.bad,
        width = "100%", textAlign = "center" }
    local card = Card(300, {
        UI.Row { width = "100%", height = 72, flexShrink = 0, justifyContent = "center", alignItems = "center",
            children = { Views.Icon { kind = "heart", size = 64 } } },
        refs.overTitle,
        UI.Row { width = "100%", height = 48, flexShrink = 0, justifyContent = "center", alignItems = "center", gap = 28,
            children = { Stat("flag", refs.overWave), Stat("crown", refs.overBest) } },
        UI.Spacer(),
        GameButton { text = "再来", variant = "primary", width = "56%", minWidth = 148, alignSelf = "center",
            fontSize = 20, onClick = function()
                refs.overOverlay:Hide()
                Game.Reset()
            end },
    })
    refs.overOverlay = Overlay(card, nil)
    return refs.overOverlay
end

---------------------------------------------------------------------------
-- 主界面
---------------------------------------------------------------------------
function Screens.Build()
    refs.wave = NumLabel(18)
    refs.wall = NumLabel(18)
    refs.gold = NumLabel(18, PAL.luck)

    local hud = UI.Row {
        width = "100%", height = 44, flexShrink = 0, alignItems = "center",
        paddingLeft = 12, paddingRight = 110, gap = 14,   -- 右侧 110 留给小游戏平台胶囊
        backgroundColor = { 34, 24, 44, 255 },
        children = { Stat("flag", refs.wave), Stat("heart", refs.wall), Stat("coin", refs.gold) },
    }

    refs.battle = Views.BattleView { width = "100%", flexGrow = 1, flexBasis = 0 }
    refs.tray = Views.TrayView { width = "100%", height = 236, flexShrink = 0,
        onClick = function() Game.Throw() end }

    -- 主按钮三态：抓一把×N → 开战 → 战斗中（禁用）
    refs.throwBtn = GameButton { text = "抓一把", variant = "primary", grow = 2, fontSize = 19,
        onClick = function()
            if Game.state == "prep" and Game.throwsLeft <= 0 then Game.StartBattle() else Game.Throw() end
        end }
    refs.raiseBtn = GameButton { text = "加注·" .. Config.RAISE_COST, grow = 1,
        onClick = function() Game.Raise() end }
    local comboBtn = GameButton { text = "组合", grow = 1, onClick = function() OpenCombos() end }

    local bottom = UI.Panel {
        width = "100%", flexShrink = 0, flexDirection = "column", gap = 8,
        paddingHorizontal = 8, paddingTop = 8, paddingBottom = 12,
        backgroundColor = PAL.woodDark,
        children = {
            refs.tray,
            UI.Row { width = "100%", gap = 10, children = { comboBtn, refs.raiseBtn, refs.throwBtn } },
        },
    }

    local main = UI.Panel {
        width = "100%", height = "100%", flexDirection = "column",
        children = { hud, refs.battle, bottom },
    }

    local root = UI.SafeAreaView {
        width = "100%", height = "100%", backgroundColor = PAL.bgDeep,
        children = { main, BuildReward(), BuildCombos(), BuildOver() },
    }
    refs.rewardOverlay:Hide()
    refs.comboOverlay:Hide()
    refs.overOverlay:Hide()

    Game.listeners.state = Screens.OnState
    Game.dirty = true
    print("[Screens] UI tree built")
    return root
end

-- 状态切换：只做 Show/Hide 与填数据
function Screens.OnState()
    if Game.state == "reward" then
        OpenReward()
    elseif Game.state == "over" or Game.state == "win" then
        local win = Game.state == "win"
        refs.overTitle:SetText(win and "大胜！" or "城破了")
        refs.overTitle:SetFontColor(win and PAL.luck or PAL.bad)
        refs.overWave:SetText("第" .. Game.wave .. "波")
        refs.overBest:SetText("最佳" .. Game.best)
        refs.rewardOverlay:Hide()
        refs.overOverlay:Show()
    else
        refs.rewardOverlay:Hide()
    end
end

-- 只在数据变脏时调用；值没变就不 set
local function setText(key, w, v)
    if shown[key] ~= v then shown[key] = v; w:SetText(v) end
end
local function setDisabled(key, w, v)
    if shown[key] ~= v then shown[key] = v; w:SetDisabled(v) end
end

function Screens.Refresh()
    if not Game.dirty then return end
    Game.dirty = false
    local b = Game.battle
    if shown.waveN ~= Game.wave then shown.waveN = Game.wave; setText("wave", refs.wave, tostring(Game.wave)) end
    if shown.wallHp ~= b.wallHp or shown.wallMax ~= b.wallMax then
        shown.wallHp, shown.wallMax = b.wallHp, b.wallMax
        setText("wall", refs.wall, b.wallHp .. "/" .. b.wallMax)
    end
    if shown.goldN ~= Game.gold then
        shown.goldN = Game.gold
        local g = Game.gold
        setText("gold", refs.gold, g >= 10000 and string.format("%.1f万", g / 10000) or tostring(g))
    end
    local mode, n = Game.state, Game.throwsLeft
    if mode == "prep" and n <= 0 then mode = "start" end
    if shown.throwMode ~= mode or shown.throwN ~= n then
        shown.throwMode, shown.throwN = mode, n
        if mode == "prep" then setText("throw", refs.throwBtn, "抓一把×" .. n)
        elseif mode == "start" then setText("throw", refs.throwBtn, "开战")
        else setText("throw", refs.throwBtn, "战斗中") end
    end
    local throwDisabled
    if mode == "prep" then throwDisabled = not Game.CanThrow()
    elseif mode == "start" then throwDisabled = not Game.CanStartBattle()
    else throwDisabled = true end
    setDisabled("throwDis", refs.throwBtn, throwDisabled)
    local cost = Game.RaiseCost()
    if shown.raiseCost ~= cost then shown.raiseCost = cost; setText("raise", refs.raiseBtn, "加注·" .. cost) end
    setDisabled("raiseDis", refs.raiseBtn, not Game.CanRaise())
end

return Screens
