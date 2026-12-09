local movie

-- Native Update begins a one-second fade at these scene-specific lead times.
local fadeLead = {RENIC4 = 1.4, MARA2 = 5}

local function loadScene(entry)
    local file = fileOpen(entry.data, true)
    if not file then return false end
    local bytes = fileRead(file, fileGetSize(file))
    fileClose(file)
    local scene = bytes and fromJSON(bytes)
    if not scene or not scene.camera or not scene.offset or not scene.subtitles then return false end
    for track = 1, 4 do
        if not scene.camera[track] or #scene.camera[track] < 2 then return false end
    end
    return scene
end

-- Scalar and vector keys store the value, incoming handle and outgoing handle.
-- Adjacent camera keys within 75 ms mark a cut in the PS2 fly-by camera.
local function sampleTrack(state, trackIndex, seconds, dimensions)
    local track = state.scene.camera[trackIndex]
    local index = state.markers[trackIndex]
    while index < #track and (seconds >= track[index][1] or track[index][1] - track[index - 1][1] < 0.076) do
        index = index + 1
    end
    state.markers[trackIndex] = index
    local first, last = track[index - 1], track[index]
    local interval = last[1] - first[1]
    local t = interval > 0 and math.min(1, math.max(0, (seconds - first[1]) / interval)) or 1
    local u = 1 - t
    local sample = state.samples[trackIndex]
    local linear = true
    for axis = 1, dimensions do
        if first[axis+1] ~= first[axis+1+2*dimensions] then linear = false break end
    end
    for axis = 1, dimensions do
        if linear then
            sample[axis] = first[axis+1] + t * (last[axis+1] - first[axis+1])
        else
            sample[axis] = u*u*u*first[axis+1] + 3*t*u*u*first[axis+1+2*dimensions]
                + 3*t*t*u*last[axis+1+dimensions] + t*t*t*last[axis+1]
        end
    end
    return sample
end

local function updateCamera(state, seconds)
    local eye = sampleTrack(state, 3, seconds, 3)
    local aim = sampleTrack(state, 4, seconds, 3)
    local roll = sampleTrack(state, 2, seconds, 1)[1]
    local fov = sampleTrack(state, 1, seconds, 1)[1]
    local origin = state.scene.offset
    if roll ~= 0 then
        -- CCam::Process_FlyBy builds its up vector in the world XZ plane.
        -- setCameraMatrix takes a roll about the current viewing direction.
        local dx, dy, dz = aim[1]-eye[1], aim[2]-eye[2], aim[3]-eye[3]
        local horizontal = dx*dx + dy*dy
        local angle = math.rad(roll)
        if horizontal > 1e-12 then
            roll = math.deg(math.atan2(math.sin(angle)*dy*math.sqrt(horizontal+dz*dz),
                math.sin(angle)*dx*dz + math.cos(angle)*horizontal))
        else
            roll = angle > 0 and 90 or -90
        end
    end
    setCameraMatrix(origin[1]+eye[1], origin[2]+eye[2], origin[3]+eye[3],
        origin[1]+aim[1], origin[2]+aim[2], origin[3]+aim[3], roll, fov)
end

local function updateSubtitles(state, time)
    local cues = state.scene.subtitles
    local index = state.cue
    while cues[index + 1] and cues[index + 1].start <= time do index = index + 1 end
    state.cue = index
    local cue = cues[index]
    if cue and time >= cue.finish then cue = nil end
    if state.caption == cue then return end
    state.caption = cue
    if cue then
        local text = exports.frontend:getVcsText(cue.key, cue.table or state.entry.textTable) or cue.text
        exports.frontend:showCaptionForPlayer(text, 0)
    else
        exports.frontend:hideCaptionForPlayer(true)
    end
end

function IsCutsceneRunning()
    return movie ~= nil
end

function StopCutscene(reason)
    local state = movie
    if not state then return false end
    movie = nil
    if isElement(state.sound) then stopSound(state.sound) end
    DeleteCutsceneObjects()
    if state.staged then CutsceneScenery.DeleteCutsceneData() end
    local ui = getResourceFromName("frontend")
    if ui and getResourceState(ui) == "running" then
        exports.frontend:hideCaptionForPlayer(true)
        exports.frontend:setCinematicPresentation(false)
    end
    setNearClipDistance(state.nearClip)
    setCameraInterior(state.previousInterior)
    if isElement(state.target) then setCameraTarget(state.target)
    else setCameraMatrix(unpack(state.matrix)) end
    fadeCamera(true, 0)
    if state.finished then state.finished(reason or "cancelled") end
    return true
end

function StartCutscene(entry, finished)
    if movie then return false, "A movie is already playing." end
    local scene = loadScene(entry)
    if not scene then return false, "Cannot read " .. entry.data end
    local source = scene.camera[3]
    movie = {
        entry = entry, scene = scene, finished = finished,
        previousInterior = getCameraInterior(), nearClip = getNearClipDistance(),
        target = getCameraTarget(), matrix = {getCameraMatrix()}, fadeStarted = getTickCount(),
        markers = {2, 2, 2, 2}, samples = {{}, {}, {}, {}}, cue = 0,
        length = source[#source][1],
    }
    exports.frontend:setCinematicPresentation(true)
    fadeCamera(false, 0.5)
    return true
end

local function beginPlayback(state)
    local offset = state.scene.offset
    local dimension = getElementDimension(localPlayer)
    state.staged = true
    local interior, errorMessage = CutsceneScenery.SetupCutscene(state.entry, dimension)
    if not interior then return false, errorMessage end
    setCameraInterior(interior)
    updateCamera(state, 0)
    if enginePreloadWorldArea then enginePreloadWorldArea(offset[1], offset[2], offset[3], "all") end
    local created, message = CreateCutsceneObjects(state.entry.name, offset[1], offset[2], offset[3],
        interior, dimension, state.scene)
    if not created then return false, message or "Cannot create cutscene objects." end
    local sound = playSound(state.entry.audio, false)
    if not sound then return false, "Cannot play " .. state.entry.audio end
    state.sound = sound
    state.updatedAt = getTickCount()
    state.seconds = 0
    setNearClipDistance(state.entry.nearClip)
    fadeCamera(true, 1)
    return true
end

-- A sound buffer can report the same position for several drawn frames.
-- Interpolate the root paths and camera every frame, with the soundtrack
-- governing long-term timing. Only a discontinuity should seek a native IFP.
local function playbackTime(state, now)
    local dt = math.max(0, now - state.updatedAt) / 1000
    state.updatedAt = now
    local speed, audio = 1, nil
    if isElement(state.sound) then
        speed = isSoundPaused(state.sound) and 0 or (getSoundSpeed(state.sound) or 1)
        audio = getSoundPosition(state.sound)
    end
    local step = dt * speed
    local seconds = state.seconds + step
    local seek = false
    if audio and audio >= 0 then
        if audio ~= state.audioPosition then
            if state.audioAt then
                local advanced = audio - state.audioPosition
                local expected = (now - state.audioAt) * (state.audioSpeed or speed) / 1000
                seek = advanced < -0.1 or math.abs(advanced - expected) > 0.3 and math.abs(audio - seconds) > 0.3
            end
            state.audioPosition, state.audioAt, state.audioSpeed = audio, now, speed
        end
        if seek then
            seconds = audio
        else
            local correction = math.max(-0.1, math.min(0.1, (audio - seconds) * 4))
            seconds = math.max(state.seconds, math.min(audio + 0.08 * speed, seconds + step * correction))
        end
    end
    if seconds < state.seconds then
        state.markers = {2, 2, 2, 2}
        state.cue = 0
    end
    state.seconds = seconds
    return seconds, speed, seek or dt > 0.3
end

addEventHandler("onClientPreRender", root, function()
    local state = movie
    if not state or state.paused then return end
    local now = getTickCount()
    if not state.updatedAt then
        if now - state.fadeStarted < 500 then return end
        local called, ok, message = pcall(beginPlayback, state)
        if not called or not ok then
            outputDebugString("cutscene: " .. tostring(called and message or ok), 2)
            StopCutscene("error")
        end
        return
    end
    local elapsed, speed, seek = playbackTime(state, now)
    if state.resumed then seek, state.resumed = true, nil end
    if elapsed >= state.length then
        StopCutscene("finished")
        return
    end
    if not state.fadingOut and elapsed >= state.length - (fadeLead[state.entry.name] or 1) then
        state.fadingOut = true
        fadeCamera(false, 1)
    end
    updateCamera(state, elapsed)
    UpdateCutsceneObjects(elapsed, speed, seek)
    updateSubtitles(state, elapsed * 1000)
end, false, "high")

addEventHandler("onClientMinimize", root, function()
    if movie and not movie.paused then
        movie.paused = getTickCount()
        if isElement(movie.sound) then setSoundPaused(movie.sound, true) end
    end
end)
addEventHandler("onClientRestore", root, function()
    if movie and movie.paused then
        local duration = getTickCount() - movie.paused
        movie.fadeStarted = movie.fadeStarted + duration
        if movie.updatedAt then movie.updatedAt = getTickCount() end
        movie.audioAt, movie.audioPosition = nil, nil
        movie.resumed = true
        movie.paused = nil
        if isElement(movie.sound) then setSoundPaused(movie.sound, false) end
    end
end)
