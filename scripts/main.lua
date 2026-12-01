---@diagnostic disable: undefined-global

-- 骰子骑士 · Demo 入口
-- 上半屏：自动战斗（棋子 vs 厄运军）；下半屏：骰盘（点一下掷骰 → 组合 → 召唤/强化/升星）
-- 方案文档：docs/GDD.md

local UI = require("urhox-libs/UI")
local Game = require("game/Game")
local Views = require("game/Views")
local Screens = require("game/Screens")

function Start()
    print("=== [DiceKnight] Start() ===")
    math.randomseed(os.time())

    UI.Init({
        fonts = {
            { family = "sans", weights = {
                normal = "Fonts/MiSans-Regular.ttf",
                bold = "Fonts/MiSans-Bold.ttf",
            } },
        },
        scale = UI.Scale.DEFAULT,
    })
    print("[DiceKnight] UI initialized")

    Views.Init()
    Game.Init()
    UI.SetRoot(Screens.Build())

    SubscribeToEvent("Update", "HandleUpdate")
    print("=== [DiceKnight] Start() complete ===")
end

function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()
    Game.Update(dt)
    Screens.Refresh()
end

function Stop()
    print("[DiceKnight] Stop")
end
