---@diagnostic disable: undefined-global

-- 骰子骑士 · 正式版入口
-- 方案文档：docs/GDD.md

local UI = require("urhox-libs/UI")
local Save = require("game/Save")
local Audio = require("game/Audio")
local Game = require("game/Game")
local Views = require("game/Views")
local Screens = require("game/Screens")

local function collectSaveData()
    return {
        meta = Game.ExportMeta(),
        run = Game.ExportRun(),
        prefs = Save.ExportPrefs(),
    }
end

function Start()
    print("=== [DiceKnight] Start() ===")
    math.randomseed(os.time())

    UI.Init({
        fonts = {
            { family = "sans", weights = {
                normal = "Fonts/MiSans-Regular.ttf",
                bold = "Fonts/NotoSansSC-Bold.ttf",
            } },
        },
        scale = UI.Scale.DEFAULT,
    })

    Save.LoadPrefs()
    Audio.Init(Save.prefs)
    Views.Init()
    Game.Init()
    Game.EnterTitle()

    UI.SetRoot(Screens.Build())
    Screens.StartCloudCheck()

    SubscribeToEvent("Update", "HandleUpdate")
    SubscribeToEvent("AppPause", "HandlePause")
    SubscribeToEvent("AppResume", "HandleResume")
    print("=== [DiceKnight] Start() complete ===")
end

function HandleUpdate(eventType, eventData)
    local dt = math.min(math.max(eventData["TimeStep"]:GetFloat(), 0), 0.05)
    Audio.Update(dt)
    Game.Update(dt)
    local inActiveRun = (Game.state == "prep" or Game.state == "battle" or Game.state == "reward") and not Game.paused
    Save.Update(dt, inActiveRun, collectSaveData)
    Screens.Refresh(dt)
end

function HandlePause()
    Audio.PauseMusic()
    if Game.state ~= "title" then
        Save.Commit(collectSaveData, true)
    end
end

function HandleResume()
    Audio.ResumeMusic()
end

function Stop()
    if Game.state ~= "title" and not Save.overwriteBlocked then
        Save.Commit(collectSaveData, true)
    end
    Audio.Shutdown()
    print("[DiceKnight] Stop")
end
