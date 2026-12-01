-- scripts/game/Audio.lua
-- 音频管理（独立音乐/音效开关，50ms 防叠音节流，首次手势解锁）。
-- 在纯 Lua 无头测试环境下自动安全降级，不依赖 Scene/Audio 全局对象。

local Audio = {}

Audio.MUSIC_PATH = "audio/bgm_tabletop.wav"
Audio.SFX = {
    click    = "audio/sfx_click.wav",
    throw    = "audio/sfx_throw.wav",
    bounce   = "audio/sfx_bounce.wav",
    coin     = "audio/sfx_coin.wav",
    combo    = "audio/sfx_combo.wav",
    summon   = "audio/sfx_summon.wav",
    merge    = "audio/sfx_merge.wav",
    hit      = "audio/sfx_hit.wav",
    wall_hit = "audio/sfx_wall_hit.wav",
    curse    = "audio/sfx_curse.wav",
    purify   = "audio/sfx_purify.wav",
    win      = "audio/sfx_win.wav",
    lose     = "audio/sfx_lose.wav",
}

local scene_ = nil
local musicSource_ = nil
local effectSource_ = nil
local settings_ = { music = true, sfx = true, vibrate = true }
local unlocked_ = false
local lastPlayAt_ = {}
local now_ = 0

local THROTTLE = {
    hit      = 0.065,
    bounce   = 0.055,
    summon   = 0.055,
    coin     = 0.055,
    click    = 0.04,
}

local function ensureSources()
    if scene_ then return true end
    if type(Scene) ~= "function" then return false end
    local ok, s = pcall(Scene)
    if not ok or not s then return false end
    scene_ = s
    local musicNode = scene_:CreateChild("DiceKnightMusic")
    local effectNode = scene_:CreateChild("DiceKnightEffects")
    musicSource_ = musicNode:CreateComponent("SoundSource")
    effectSource_ = effectNode:CreateComponent("SoundSource")
    if musicSource_ and SOUND_MUSIC then musicSource_:SetSoundType(SOUND_MUSIC) end
    if effectSource_ and SOUND_EFFECT then effectSource_:SetSoundType(SOUND_EFFECT) end
    return true
end

function Audio.ApplySettings(prefs)
    if prefs then
        settings_.music = prefs.music ~= false
        settings_.sfx = prefs.sfx ~= false
        settings_.vibrate = prefs.vibrate ~= false
    end
    local a = audio
    if a then
        if SOUND_MUSIC then a:SetMasterGain(SOUND_MUSIC, settings_.music and 1.0 or 0.0) end
        if SOUND_EFFECT then a:SetMasterGain(SOUND_EFFECT, settings_.sfx and 1.0 or 0.0) end
    end
    if not settings_.music and musicSource_ then
        pcall(function() musicSource_:SetGain(0.0) end)
    elseif settings_.music and musicSource_ then
        pcall(function() musicSource_:SetGain(0.42) end)
        if unlocked_ and musicSource_.IsPlaying and not musicSource_:IsPlaying() then
            Audio.PlayMusic()
        end
    end
end

function Audio.Init(prefs)
    Audio.ApplySettings(prefs)
end

function Audio.Unlock()
    if unlocked_ then return end
    unlocked_ = true
    if settings_.music then
        Audio.PlayMusic()
    end
end

function Audio.PlayMusic()
    if not settings_.music then return false end
    local c = cache
    if not c or not ensureSources() then return false end
    local sound = c:GetResource("Sound", Audio.MUSIC_PATH)
    if not sound then return false end
    if sound.SetLooped then sound:SetLooped(true) end
    if musicSource_ then
        if musicSource_.IsPlaying and musicSource_:IsPlaying() then return true end
        musicSource_:Play(sound, 0, 0.42)
        return true
    end
    return false
end

function Audio.PauseMusic()
    if musicSource_ and musicSource_.SetGain then
        pcall(function() musicSource_:SetGain(0.0) end)
    end
end

function Audio.ResumeMusic()
    if settings_.music and musicSource_ and musicSource_.SetGain then
        pcall(function() musicSource_:SetGain(0.42) end)
    end
end

function Audio.Play(kind, gain)
    if not settings_.sfx then return false end
    local path = Audio.SFX[kind]
    if not path then return false end
    local minGap = THROTTLE[kind] or 0.05
    if (now_ - (lastPlayAt_[kind] or -10)) < minGap then
        return false
    end
    lastPlayAt_[kind] = now_

    local c = cache
    if not c or not ensureSources() then return false end
    local sound = c:GetResource("Sound", path)
    if not sound then return false end
    if sound.SetLooped then sound:SetLooped(false) end
    if effectSource_ then
        effectSource_:Play(sound, 0, math.max(0, math.min(1, gain or 0.65)))
        return true
    end
    return false
end

function Audio.Vibrate(ms)
    if not settings_.vibrate then return false end
    if input and input.Vibrate then
        pcall(function() input:Vibrate(ms or 18) end)
        return true
    end
    return false
end

function Audio.Update(dt)
    now_ = now_ + (dt or 0)
end

function Audio.Shutdown()
    if musicSource_ then pcall(function() musicSource_:StopImmediate() end) end
    if effectSource_ then pcall(function() effectSource_:StopImmediate() end) end
    musicSource_, effectSource_ = nil, nil
    if scene_ then pcall(function() scene_:Dispose() end); scene_ = nil end
    unlocked_ = false
end

return Audio
