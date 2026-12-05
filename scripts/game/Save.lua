-- scripts/game/Save.lua
-- 双端存档系统：
--   · 独立偏好文件 (prefs.json)：音乐 / 音效 / 振动，独立持久，标题页和任何存档下实时生效
--   · 本地主存档 (save.json + .bak)：原子写 (.tmp 校验 + .bak 备份)，每 30 秒自动保存
--   · 云端主存档 (clientCloud 三键 BatchSet)：dk_has_save / dk_save_meta / dk_save_body，每 120 秒自动保存
--   · 启动领先对比 (savedAt -> saveSeq -> progress)，云回写本地保留原时间戳 (keepTimestamp=true)
--   · 换设备云读取失败防覆盖弹窗：无本地档且云读失败/超时时禁止静默建新档或自动保存
--   · 所有云请求配 10 秒客户端看门狗与递增 requestId 防迟到串台

local Save = {}

local cjson = rawget(_G, "cjson")
if not cjson then
    local ok, mod = pcall(require, "cjson")
    if ok and type(mod) == "table" then cjson = mod end
end

Save.VERSION = 1
Save.LOCAL_INTERVAL = 30
Save.CLOUD_INTERVAL = 120
Save.CLOUD_TIMEOUT = 10

Save.prefs = { music = true, sfx = true, vibrate = true, updatedAt = 0 }
Save.localTime = nil
Save.cloudTime = nil
Save.localFail = false
Save.cloudFail = false
Save.cloudState = "off"        -- off | checking | ready | failed
Save.readOnly = false
Save.overwriteBlocked = false  -- 换设备云读失败未决期间锁死盲目覆盖
Save.seq = 0
Save.envelope = nil
Save.timers = { localT = 0, cloudT = 0 }
Save.pending = nil
Save.reqId = 0

-- 允许测试注入自定义读写/云后端
Save.backend = nil

local function serverNow()
    local c = rawget(_G, "common")
    if c and type(c.get_server_time) == "function" then
        local ok, ts = pcall(c.get_server_time)
        if ok and type(ts) == "number" and ts > 0 then return math.floor(ts) end
    end
    return os.time()
end

local function encode(t)
    if not cjson then return nil end
    local ok, s = pcall(cjson.encode, t)
    return ok and s or nil
end

local function decode(s)
    if not cjson or type(s) ~= "string" or s == "" then return nil end
    local ok, t = pcall(cjson.decode, s)
    return ok and type(t) == "table" and t or nil
end

local function baseDir()
    if Save.backend and Save.backend.dir then return Save.backend.dir end
    local fs = rawget(_G, "fileSystem")
    if fs and fs.GetAppPreferencesDir then
        local ok, dir = pcall(function() return fs:GetAppPreferencesDir("taptap", "dice_knight") end)
        if ok and type(dir) == "string" and dir ~= "" then
            if dir:sub(-1) ~= "/" and dir:sub(-1) ~= "\\" then dir = dir .. "/" end
            if fs.CreateDir then pcall(function() fs:CreateDir(dir) end) end
            return dir
        end
    end
    if fs and fs.CreateDir then pcall(function() fs:CreateDir("saves") end) end
    return "saves/"
end

local function pathOf(name)
    return baseDir() .. name
end

local function readRaw(name)
    if Save.backend and Save.backend.read then
        return Save.backend.read(name)
    end
    local F = rawget(_G, "File")
    local fs = rawget(_G, "fileSystem")
    if not F or not fs then return nil end
    local p = pathOf(name)
    if not fs:FileExists(p) then return nil end
    local f = F(p, FILE_READ)
    if not f or not f:IsOpen() then return nil end
    local s = f:ReadString()
    f:Close()
    return s
end

local function writeRaw(name, content)
    if not content then return false end
    if Save.backend and Save.backend.write then
        return Save.backend.write(name, content)
    end
    local F = rawget(_G, "File")
    local fs = rawget(_G, "fileSystem")
    if not F or not fs then return false end
    local p = pathOf(name)
    local tmp = p .. ".tmp"
    local bak = p .. ".bak"
    -- 1. 写入 .tmp 并回读校验
    local ft = F(tmp, FILE_WRITE)
    if not ft or not ft:IsOpen() then return false end
    local okWrite = ft:WriteString(content)
    if ft.Flush then ft:Flush() end
    ft:Close()
    if okWrite == false then return false end

    local verifyF = F(tmp, FILE_READ)
    if not verifyF or not verifyF:IsOpen() then return false end
    local verifyStr = verifyF:ReadString()
    verifyF:Close()
    if verifyStr ~= content then return false end

    -- 2. 旧文件备份至 .bak
    if fs:FileExists(p) then
        local oldF = F(p, FILE_READ)
        if oldF and oldF:IsOpen() then
            local oldStr = oldF:ReadString()
            oldF:Close()
            if oldStr and oldStr ~= "" then
                local fb = F(bak, FILE_WRITE)
                if fb and fb:IsOpen() then
                    fb:WriteString(oldStr)
                    if fb.Flush then fb:Flush() end
                    fb:Close()
                end
            end
        end
    end

    -- 3. 写入正式文件
    local fp = F(p, FILE_WRITE)
    if not fp or not fp:IsOpen() then return false end
    local okMain = fp:WriteString(content)
    if fp.Flush then fp:Flush() end
    fp:Close()
    return okMain ~= false
end

local function readWithBackup(name)
    local t = decode(readRaw(name))
    if t then return t end
    return decode(readRaw(name .. ".bak"))
end

---------------------------------------------------------------------------
-- 偏好（独立文件 + 云端 dk_prefs 同步，随时即时生效）
---------------------------------------------------------------------------
function Save.ExportPrefs()
    return {
        music = Save.prefs.music ~= false,
        sfx = Save.prefs.sfx ~= false,
        vibrate = Save.prefs.vibrate ~= false,
        updatedAt = tonumber(Save.prefs.updatedAt) or 0,
    }
end

function Save.LoadPrefs()
    local t = readWithBackup("dk_prefs.json")
    if t then
        if t.music ~= nil then Save.prefs.music = t.music == true end
        if t.sfx ~= nil then Save.prefs.sfx = t.sfx == true end
        if t.vibrate ~= nil then Save.prefs.vibrate = t.vibrate == true end
        if t.updatedAt ~= nil then Save.prefs.updatedAt = tonumber(t.updatedAt) or 0 end
    end
    return Save.prefs
end

local function cloudObj()
    if Save.backend and Save.backend.cloud ~= nil then
        return Save.backend.cloud or nil
    end
    return rawget(_G, "clientCloud")
end

local function cloudAvailable()
    local c = cloudObj()
    if not c then return false end
    if c.userId ~= nil and tonumber(c.userId) == 0 then return false end
    return type(c.BatchGet) == "function" and type(c.BatchSet) == "function"
end

local function pushCloudPrefs()
    if not cloudAvailable() then return end
    local s = encode(Save.ExportPrefs())
    if not s then return end
    local c = cloudObj()
    pcall(function()
        c:BatchSet()
            :Set("dk_prefs", s)
            :Save("prefs", {
                ok = function() end,
                error = function() end,
            })
    end)
end

function Save.SavePrefs(skipCloud)
    if not skipCloud then
        Save.prefs.updatedAt = math.max(serverNow(), (tonumber(Save.prefs.updatedAt) or 0) + 1)
    end
    local s = encode(Save.ExportPrefs())
    local okLocal = s and writeRaw("dk_prefs.json", s) or false
    if not skipCloud then
        pushCloudPrefs()
    end
    return okLocal
end

function Save.ApplyCloudPrefs(raw)
    local t = type(raw) == "string" and decode(raw) or raw
    if type(t) ~= "table" then return false end
    local localAt = tonumber(Save.prefs.updatedAt) or 0
    local cloudAt = tonumber(t.updatedAt) or 0
    if localAt > 0 and cloudAt <= localAt then
        return false
    end
    if t.music ~= nil then Save.prefs.music = t.music ~= false end
    if t.sfx ~= nil then Save.prefs.sfx = t.sfx ~= false end
    if t.vibrate ~= nil then Save.prefs.vibrate = t.vibrate ~= false end
    Save.prefs.updatedAt = cloudAt > 0 and cloudAt or serverNow()
    Save.SavePrefs(true)
    return true
end

---------------------------------------------------------------------------
-- 存档信封与迁移
---------------------------------------------------------------------------
Save.migrate = {}

function Save.NormalizeEnvelope(env)
    if type(env) ~= "table" or type(env.body) ~= "table" then return nil end
    local v = tonumber(env.version) or 1
    if v > Save.VERSION then
        Save.readOnly = true
        return env
    end
    while v < Save.VERSION do
        local fn = Save.migrate[v]
        if not fn then
            Save.readOnly = true
            return env
        end
        env = fn(env)
        v = tonumber(env.version) or (v + 1)
    end
    return env
end

local function progressOf(env)
    local body = env and env.body
    local m = body and body.meta
    local r = body and body.run
    local metaScore = m and ((m.best or 0) * 1000 + (m.runsPlayed or 0) * 10 + (m.medals or 0)) or 0
    local runScore = r and (r.wave or 0) or 0
    return metaScore + runScore
end

local function leads(a, b)
    if not b then return a ~= nil end
    if not a then return false end
    if (a.savedAt or 0) ~= (b.savedAt or 0) then return (a.savedAt or 0) > (b.savedAt or 0) end
    if (a.saveSeq or 0) ~= (b.saveSeq or 0) then return (a.saveSeq or 0) > (b.saveSeq or 0) end
    return progressOf(a) > progressOf(b)
end

local function makeEnvelope(body, opts)
    opts = opts or {}
    local ts = opts.savedAt or serverNow()
    if not opts.keepSeq then Save.seq = Save.seq + 1 end
    return {
        version = Save.VERSION,
        savedAt = ts,
        saveSeq = opts.saveSeq or Save.seq,
        summary = {
            savedAt = ts,
            saveSeq = opts.saveSeq or Save.seq,
            version = Save.VERSION,
            progress = progressOf({ body = body }),
            best = body.meta and body.meta.best or 0,
            wave = body.run and body.run.wave or 0,
            inRun = body.run ~= nil,
        },
        body = body,
    }
end

function Save.LoadLocal()
    local raw = readWithBackup("dk_save.json")
    return Save.NormalizeEnvelope(raw)
end

function Save.WriteLocal(env, opts)
    if Save.readOnly or Save.overwriteBlocked then return false end
    local s = encode(env)
    if not s then
        Save.localFail = true
        return false
    end
    local ok = writeRaw("dk_save.json", s)
    Save.localFail = not ok
    if ok and not (opts and opts.keepTimestamp) then
        Save.localTime = env.savedAt or serverNow()
    end
    return ok
end

---------------------------------------------------------------------------
-- 云端同步（clientCloud 三键 + dk_prefs）
---------------------------------------------------------------------------
local function newRequest(onTimeout)
    local prev = Save.pending
    Save.reqId = Save.reqId + 1
    Save.pending = { id = Save.reqId, t = 0, onTimeout = onTimeout }
    if prev and prev.onTimeout then prev.onTimeout() end
    return Save.reqId
end

local function finishRequest(id)
    if Save.pending and Save.pending.id == id then
        Save.pending = nil
        return true
    end
    return false
end

function Save.Startup(cb)
    Save.readOnly = false
    Save.overwriteBlocked = false
    local localEnv = Save.LoadLocal()
    if localEnv then
        Save.seq = localEnv.saveSeq or 0
        Save.localTime = localEnv.savedAt
    end
    if not cloudAvailable() then
        Save.cloudState = "off"
        Save.envelope = localEnv
        if cb and cb.onReady then cb.onReady(localEnv) end
        return
    end

    Save.cloudState = "checking"
    local id = newRequest(function()
        Save.cloudState = "failed"
        Save.cloudFail = true
        if localEnv then
            Save.envelope = localEnv
            if cb and cb.onReady then cb.onReady(localEnv) end
        else
            Save.overwriteBlocked = true
            if cb and cb.onCloudFail then cb.onCloudFail() end
        end
    end)

    local c = cloudObj()
    local okCall = pcall(function()
        c:BatchGet()
            :Key("dk_has_save")
            :Key("dk_save_meta")
            :Key("dk_save_body")
            :Key("dk_prefs")
            :Fetch({
                ok = function(values, iscores)
                    if not finishRequest(id) then return end
                    local has = iscores and iscores.dk_has_save or 0
                    local cloudEnv = nil
                    if has == 1 or (values and values.dk_save_body ~= nil) then
                        local rawBody = values and values.dk_save_body
                        if type(rawBody) == "string" then rawBody = decode(rawBody) end
                        cloudEnv = Save.NormalizeEnvelope(rawBody)
                        if not cloudEnv then
                            Save.cloudState = "failed"
                            Save.cloudFail = true
                            Save.ApplyCloudPrefs(values and values.dk_prefs)
                            if localEnv then
                                Save.envelope = localEnv
                                if cb and cb.onReady then cb.onReady(localEnv) end
                            else
                                Save.overwriteBlocked = true
                                if cb and cb.onCloudFail then cb.onCloudFail() end
                            end
                            return
                        end
                        Save.cloudTime = cloudEnv.savedAt
                    end
                    Save.cloudState = "ready"
                    Save.cloudFail = false
                    local pick = localEnv
                    if leads(cloudEnv, localEnv) then
                        pick = cloudEnv
                        Save.seq = math.max(Save.seq, cloudEnv.saveSeq or 0)
                        Save.WriteLocal(cloudEnv, { keepTimestamp = true })
                        Save.localTime = cloudEnv.savedAt
                    end
                    local rawPrefs = values and values.dk_prefs or (pick and pick.body and pick.body.prefs)
                    Save.ApplyCloudPrefs(rawPrefs)
                    if not (values and values.dk_prefs) and (tonumber(Save.prefs.updatedAt) or 0) > 0 then
                        pushCloudPrefs()
                    end
                    Save.envelope = pick
                    if cb and cb.onReady then cb.onReady(pick) end
                end,
                error = function()
                    if not finishRequest(id) then return end
                    Save.cloudState = "failed"
                    Save.cloudFail = true
                    if localEnv then
                        Save.envelope = localEnv
                        if cb and cb.onReady then cb.onReady(localEnv) end
                    else
                        Save.overwriteBlocked = true
                        if cb and cb.onCloudFail then cb.onCloudFail() end
                    end
                end,
            })
    end)
    if not okCall and finishRequest(id) then
        Save.cloudState = "failed"
        Save.cloudFail = true
        if localEnv then
            Save.envelope = localEnv
            if cb and cb.onReady then cb.onReady(localEnv) end
        else
            Save.overwriteBlocked = true
            if cb and cb.onCloudFail then cb.onCloudFail() end
        end
    end
end

function Save.ConfirmNewProfile()
    Save.readOnly = false
    Save.overwriteBlocked = false
    Save.cloudState = cloudAvailable() and "ready" or "off"
end

function Save.WriteCloud(env, done)
    if Save.readOnly or Save.overwriteBlocked or not cloudAvailable() then
        Save.cloudFail = cloudAvailable()
        if done then done(false) end
        return
    end
    local bodyStr = encode(env)
    if not bodyStr or #bodyStr > 920000 then
        Save.cloudFail = true
        if done then done(false) end
        return
    end
    local id = newRequest(function()
        Save.cloudFail = true
        if done then done(false) end
    end)
    local c = cloudObj()
    local prefsStr = (tonumber(Save.prefs.updatedAt) or 0) > 0 and encode(Save.ExportPrefs()) or nil
    local okCall = pcall(function()
        local batch = c:BatchSet()
            :SetInt("dk_has_save", 1)
            :Set("dk_save_meta", env.summary)
            :Set("dk_save_body", bodyStr)
        if prefsStr then
            batch:Set("dk_prefs", prefsStr)
        end
        batch:Save("autosave", {
                ok = function()
                    if not finishRequest(id) then return end
                    Save.cloudState = "ready"
                    Save.cloudFail = false
                    Save.cloudTime = env.savedAt or serverNow()
                    if done then done(true) end
                end,
                error = function()
                    if not finishRequest(id) then return end
                    Save.cloudFail = true
                    if done then done(false) end
                end,
            })
    end)
    if not okCall and finishRequest(id) then
        Save.cloudFail = true
        if done then done(false) end
    end
end

function Save.FetchCloud(done)
    if not cloudAvailable() then
        if done then done(false, nil) end
        return
    end
    local id = newRequest(function()
        Save.cloudFail = true
        if done then done(false, nil) end
    end)
    local c = cloudObj()
    local okCall = pcall(function()
        c:BatchGet()
            :Key("dk_has_save")
            :Key("dk_save_meta")
            :Key("dk_save_body")
            :Key("dk_prefs")
            :Fetch({
                ok = function(values, iscores)
                    if not finishRequest(id) then return end
                    local has = iscores and iscores.dk_has_save or 0
                    if has ~= 1 and not (values and values.dk_save_body) then
                        Save.ApplyCloudPrefs(values and values.dk_prefs)
                        if done then done(true, nil) end
                        return
                    end
                    local rawBody = values and values.dk_save_body
                    if type(rawBody) == "string" then rawBody = decode(rawBody) end
                    local env = Save.NormalizeEnvelope(rawBody)
                    if not env then
                        Save.cloudFail = true
                        Save.ApplyCloudPrefs(values and values.dk_prefs)
                        if done then done(false, nil) end
                        return
                    end
                    Save.ApplyCloudPrefs(values and values.dk_prefs or (env.body and env.body.prefs))
                    Save.cloudState = "ready"
                    Save.cloudFail = false
                    Save.cloudTime = env.savedAt
                    if done then done(true, env) end
                end,
                error = function()
                    if not finishRequest(id) then return end
                    Save.cloudFail = true
                    if done then done(false, nil) end
                end,
            })
    end)
    if not okCall and finishRequest(id) then
        Save.cloudFail = true
        if done then done(false, nil) end
    end
end

function Save.Commit(collect, toCloud, done)
    if Save.readOnly or Save.overwriteBlocked then
        if done then done(false, false) end
        return false
    end
    local env = makeEnvelope(collect())
    Save.envelope = env
    local okL = Save.WriteLocal(env)
    Save.timers.localT = 0
    if toCloud then
        Save.timers.cloudT = 0
        Save.WriteCloud(env, function(okC)
            if done then done(okL, okC) end
        end)
    elseif done then
        done(okL, nil)
    end
    return okL
end

function Save.Update(dt, active, collect)
    dt = math.min(math.max(dt or 0, 0), 0.05)
    if Save.pending then
        Save.pending.t = Save.pending.t + dt
        if Save.pending.t >= Save.CLOUD_TIMEOUT then
            local p = Save.pending
            Save.pending = nil
            if p.onTimeout then p.onTimeout() end
        end
    end
    if not active or Save.readOnly or Save.overwriteBlocked or Save.cloudState == "checking" then return end
    local T = Save.timers
    T.localT = T.localT + dt
    T.cloudT = T.cloudT + dt
    if T.localT >= Save.LOCAL_INTERVAL then
        T.localT = 0
        local env = makeEnvelope(collect())
        Save.envelope = env
        Save.WriteLocal(env)
        if T.cloudT >= Save.CLOUD_INTERVAL then
            T.cloudT = 0
            if Save.cloudState == "ready" and not Save.pending then
                Save.WriteCloud(env)
            end
        end
    end
end

function Save.FormatTime(t)
    if not t then return "尚未保存" end
    return os.date("%m-%d %H:%M:%S", t)
end

function Save.ResetForTest()
    Save.prefs = { music = true, sfx = true, vibrate = true, updatedAt = 0 }
    Save.localTime, Save.cloudTime = nil, nil
    Save.localFail, Save.cloudFail = false, false
    Save.cloudState = "off"
    Save.readOnly = false
    Save.overwriteBlocked = false
    Save.seq = 0
    Save.envelope = nil
    Save.timers = { localT = 0, cloudT = 0 }
    Save.pending = nil
    Save.reqId = 0
end

return Save
