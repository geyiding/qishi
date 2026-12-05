-- scripts/game/Audio.lua
-- 音频管理（独立音乐/音效开关，50ms 防叠音节流，首次手势解锁）。
-- 在纯 Lua 无头测试环境下自动安全降级，不依赖 Scene/Audio 全局对象。

local Audio = {}

Audio.MUSIC = {
    title  = "audio/bgm_title.mp3",    -- 四叶草酒馆 · 标题主题
    battle = "audio/bgm_battle.mp3",   -- 幸运骰战斗主题（备战 / 普通波次）
    boss   = "audio/bgm_boss.mp3",     -- 厄运骰魔 Boss 主题
}
Audio.MUSIC_GAIN = 0.42
Audio.SFX = {
    click    = "audio/sfx/core_click.mp3",
    throw    = "audio/sfx/core_throw.mp3",
    bounce   = "audio/sfx/core_bounce.mp3",
    coin     = "audio/sfx/core_coin.mp3",
    combo    = "audio/sfx/core_combo.mp3",
    summon   = "audio/sfx/core_summon.mp3",
    merge    = "audio/sfx/core_merge.mp3",
    hit      = "audio/sfx/core_hit.mp3",
    wall_hit = "audio/sfx/core_wall_hit.mp3",
    curse    = "audio/sfx/core_curse.mp3",
    purify   = "audio/sfx/core_purify.mp3",
    win       = "audio/sfx/core_win.mp3",
    lose      = "audio/sfx/core_lose.mp3",
    slot_tick  = "audio/sfx/core_slot_tick.mp3",
    slot_stop  = "audio/sfx/core_slot_stop.mp3",
    siege_warn = "audio/sfx/core_siege_warn.mp3",
}

local scene_ = nil
local musicSource_ = nil
local effectSource_ = nil
local fxPool_ = {}                 -- 特效音效发声池：多个 SoundSource 轮转，避免新音效掐断上一个
local fxPoolIdx_ = 0
local FX_POOL_SIZE = 8
local fxRecent_ = {}               -- 最近 0.12 秒内播放的特效音效时间戳（全局并发上限，防止糊成一片）
local FX_WINDOW, FX_MAX_IN_WINDOW, FX_KEY_GAP = 0.12, 3, 0.09
local settings_ = { music = true, sfx = true, vibrate = true }
local unlocked_ = false
local lastPlayAt_ = {}
local now_ = 0
local musicKey_ = "title"          -- 期望播放的曲目
local playingKey_ = nil            -- 当前实际在播的曲目
local musicGain_ = 0               -- 当前音乐增益（用于淡入淡出）
local fadeDir_ = 0                 -- -1 淡出旧曲 / +1 淡入新曲 / 0 稳定
local musicPaused_ = false
local loopCheckT_ = 0.5
local FADE_OUT, FADE_IN = 0.6, 0.9

local THROTTLE = {
    hit      = 0.065,
    bounce   = 0.055,
    summon   = 0.055,
    coin     = 0.055,
    click     = 0.04,
    slot_tick  = 0.045,
    slot_stop  = 0.05,
    siege_warn = 1.8,
}

local function ensureSources()
    if scene_ then return true end
    -- UrhoX 中 Scene 是可调用的类表（table + __call），旧代码只认 function 导致音频节点从未创建、全程无声
    local st = type(Scene)
    if st ~= "function" and st ~= "table" and st ~= "userdata" then return false end
    local ok, s = pcall(function() return Scene() end)
    if (not ok or not s) and st == "table" and Scene.new then
        ok, s = pcall(function() return Scene:new() end)
    end
    if not ok or not s then return false end
    scene_ = s
    local musicNode = scene_:CreateChild("DiceKnightMusic")
    local effectNode = scene_:CreateChild("DiceKnightEffects")
    musicSource_ = musicNode:CreateComponent("SoundSource")
    effectSource_ = effectNode:CreateComponent("SoundSource")
    if musicSource_ and SOUND_MUSIC then musicSource_:SetSoundType(SOUND_MUSIC) end
    if effectSource_ and SOUND_EFFECT then effectSource_:SetSoundType(SOUND_EFFECT) end
    for i = 1, FX_POOL_SIZE do
        local src = effectNode:CreateComponent("SoundSource")
        if src and SOUND_EFFECT then src:SetSoundType(SOUND_EFFECT) end
        fxPool_[i] = src
    end
    return true
end

local function applyMusicGain()
    if not musicSource_ or not musicSource_.SetGain then return end
    local g = (settings_.music and not musicPaused_) and musicGain_ or 0
    pcall(function() musicSource_:SetGain(g) end)
end

--- 立即开始播放 key 对应曲目（从 startGain 起），循环播放
local function startTrack(key, startGain)
    local c = cache
    if not c or not ensureSources() or not musicSource_ then return false end
    local path = Audio.MUSIC[key] or Audio.MUSIC.title
    local sound = c:GetResource("Sound", path)
    if not sound then return false end
    if sound.SetLooped then sound:SetLooped(true) end
    musicGain_ = startGain or Audio.MUSIC_GAIN
    musicSource_:Play(sound, 0, (settings_.music and not musicPaused_) and musicGain_ or 0)
    playingKey_ = key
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
    if not settings_.sfx then
        if effectSource_ and effectSource_.Stop then pcall(function() effectSource_:Stop() end) end
        for i = 1, #fxPool_ do
            local src = fxPool_[i]
            if src and src.Stop then pcall(function() src:Stop() end) end
        end
    end
    if musicSource_ then
        if settings_.music then
            if fadeDir_ == 0 then musicGain_ = Audio.MUSIC_GAIN end
            applyMusicGain()
            if unlocked_ and (playingKey_ ~= musicKey_ or (musicSource_.IsPlaying and not musicSource_:IsPlaying())) then
                Audio.PlayMusic()
            end
        else
            fadeDir_ = 0
            applyMusicGain()
        end
    elseif settings_.music and unlocked_ then
        Audio.PlayMusic()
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

--- 播放当前期望曲目（已在播同一首则保持）
function Audio.PlayMusic()
    if not settings_.music then return false end
    if musicSource_ and playingKey_ == musicKey_ and musicSource_.IsPlaying and musicSource_:IsPlaying() then
        return true
    end
    fadeDir_ = 1
    return startTrack(musicKey_, 0)
end

--- 按游戏状态切换曲目（title / battle / boss），带淡出淡入；同曲重复调用零开销
function Audio.SetMusicTrack(key)
    if not Audio.MUSIC[key] or musicKey_ == key then return end
    musicKey_ = key
    if not unlocked_ or not settings_.music then return end
    if playingKey_ and musicSource_ and musicSource_.IsPlaying and musicSource_:IsPlaying() then
        fadeDir_ = -1
    else
        Audio.PlayMusic()
    end
end

function Audio.CurrentTrack()
    return musicKey_, playingKey_, fadeDir_, musicGain_, now_
end

-- 仅供自动化 QA：模拟曲目自然播完 / 查询是否在播
function Audio._DebugStopMusic()
    if musicSource_ then pcall(function() musicSource_:Stop() end) end
end
function Audio._DebugIsMusicPlaying()
    return musicSource_ ~= nil and musicSource_.IsPlaying ~= nil and musicSource_:IsPlaying()
end

function Audio.PauseMusic()
    musicPaused_ = true
    applyMusicGain()
end

function Audio.ResumeMusic()
    musicPaused_ = false
    applyMusicGain()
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

--- 播放特效配套音效（key 不含 "vfx_" 前缀）。走独立发声池，带单键间隔与全局并发窗口节流。
function Audio.PlayVfx(key, gain)
    if not settings_.sfx or not key then return false end
    local kind = "vfx_" .. key
    local path = Audio.SFX[kind]
    if not path then return false end
    if (now_ - (lastPlayAt_[kind] or -10)) < FX_KEY_GAP then return false end
    local n = 0
    for i = #fxRecent_, 1, -1 do
        if now_ - fxRecent_[i] > FX_WINDOW then table.remove(fxRecent_, i) else n = n + 1 end
    end
    if n >= FX_MAX_IN_WINDOW then return false end
    lastPlayAt_[kind] = now_
    fxRecent_[#fxRecent_ + 1] = now_

    local c = cache
    if not c or not ensureSources() then return false end
    local sound = c:GetResource("Sound", path)
    if not sound then return false end
    if sound.SetLooped then sound:SetLooped(false) end
    fxPoolIdx_ = fxPoolIdx_ % FX_POOL_SIZE + 1
    local src = fxPool_[fxPoolIdx_] or effectSource_
    if src then
        src:Play(sound, 0, math.max(0, math.min(1, gain or 0.55)))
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
    dt = dt or 0
    now_ = now_ + dt
    -- 循环看门狗：部分平台（Web 端 mp3 流式解码）会忽略 SetLooped，曲目播完就停；
    -- 每 0.5 秒检查一次，发现停播立即从头淡入续播，保证背景音乐永不中断
    loopCheckT_ = loopCheckT_ - dt
    if loopCheckT_ <= 0 then
        loopCheckT_ = 0.5
        if unlocked_ and settings_.music and fadeDir_ == 0 and playingKey_
            and musicSource_ and musicSource_.IsPlaying and not musicSource_:IsPlaying() then
            fadeDir_ = 1
            if not startTrack(musicKey_, 0) then fadeDir_ = 0 end
        end
    end
    if fadeDir_ == -1 then
        musicGain_ = musicGain_ - Audio.MUSIC_GAIN * dt / FADE_OUT
        if musicGain_ <= 0 then
            musicGain_ = 0
            fadeDir_ = 1
            if not startTrack(musicKey_, 0) then fadeDir_ = 0 end
        else
            applyMusicGain()
        end
    elseif fadeDir_ == 1 then
        musicGain_ = math.min(Audio.MUSIC_GAIN, musicGain_ + Audio.MUSIC_GAIN * dt / FADE_IN)
        applyMusicGain()
        if musicGain_ >= Audio.MUSIC_GAIN then fadeDir_ = 0 end
    end
end

function Audio.Shutdown()
    if musicSource_ then pcall(function() musicSource_:StopImmediate() end) end
    if effectSource_ then pcall(function() effectSource_:StopImmediate() end) end
    for i, src in ipairs(fxPool_) do
        pcall(function() src:StopImmediate() end)
        fxPool_[i] = nil
    end
    musicSource_, effectSource_ = nil, nil
    if scene_ then pcall(function() scene_:Dispose() end); scene_ = nil end
    unlocked_ = false
    playingKey_, fadeDir_, musicGain_ = nil, 0, 0
end

return Audio
