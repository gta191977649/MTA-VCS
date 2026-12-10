local clubs = ClubPopulation.rooms
-- A rapid room switch shares the same IFP until the resource stops.
local banks = {}
local scene

local function currentRoom()
    if not isInteriorMapRunning() then return end
    for key in pairs(clubs) do if getElementInterior(localPlayer)==exports.vcs:resolveInteriorScope(1,key) then return key end end
end

local function place(element)
    setElementInterior(element, scene.interior)
    setElementDimension(element, scene.dimension)
end

local function bindDancer(ped, motion, slot)
    -- Reproduce the wait-state's 3-8 second repeats and finish at a clip boundary.
    -- A shared sequence allows a newly arrived player to seek directly into the set.
    local random = ClubPopulation.randomSequence(1979 + slot * 3761)
    local timeline, totalFrames, previous = {}, 0, nil
    for i = 1, 32 do
        local clip = math.floor(random() * 7) + 1
        if clip == previous then clip = clip % 7 + 1 end
        if i == 32 and clip == timeline[1].clip then
            repeat clip = clip % 7 + 1 until clip ~= previous and clip ~= timeline[1].clip
        end
        local duration = motion.lengths[clip]
        if not motion.once[clip] then
            duration = math.ceil((90 + 150 * random()) / duration) * duration
        end
        timeline[i] = {clip = clip, start = totalFrames, finish = totalFrames + duration}
        totalFrames = totalFrames + duration
        previous = clip
    end
    scene.dancers[ped] = {ped = ped, timeline = timeline, frames = totalFrames, motion = motion,
                                          offset = math.floor(random() * totalFrames)}
end

local function updateShow()
    if not scene or not scene.start then return end
    local elapsed = (getTickCount() - scene.start) % 4294967296
    if scene.seekAudio and isElement(scene.music) then
        local duration = getSoundLength(scene.music)
        if duration and duration > 0 then
            scene.seekAudio = not setSoundPosition(scene.music, elapsed / 1000 % duration)
        end
    end
    if not scene.scan or elapsed - scene.scan >= 500 then
        scene.scan = elapsed
        for _, ped in ipairs(getElementsByType("ped", resourceRoot, true)) do
            if not scene.dancers[ped] and getElementInterior(ped) == scene.interior
                and getElementDimension(ped) == scene.dimension and not isPedDead(ped) then
                local slot = getElementData(ped, "npchlc_traffic:clubDance", false)
                local def = clubs[scene.key].cast[slot]
                if def and def[6] then bindDancer(ped, def[6], slot) end
            end
        end
    end
    for ped, actor in pairs(scene.dancers) do
        if not isElement(ped) or not isElementStreamedIn(ped) or isPedDead(ped)
            or not getElementData(ped, "npchlc_traffic:clubDance", false) then
            if isElement(ped) and not isPedDead(ped) and getPedAnimation(ped) == "npchlc_traffic." .. actor.motion.bank then
                setPedAnimation(ped)
            end
            scene.dancers[ped] = nil
        else
            local frame = (elapsed * 0.03 + actor.offset) % actor.frames
            for _, entry in ipairs(actor.timeline) do
                if frame < entry.finish then
                    local clip = entry.clip
                    local motion = actor.motion
                    local name = motion.names[clip]
                    if actor.entry ~= entry then
                        if setPedAnimation(actor.ped, "npchlc_traffic." .. motion.bank, name, -1, true,
                                           false, true, false, 180, false) then
                            actor.entry, actor.seek = entry, true
                        end
                    end
                    if actor.seek then
                        local progress = ((frame - entry.start) % motion.lengths[clip]) / motion.lengths[clip]
                        actor.seek = not setPedAnimationProgress(actor.ped, name, progress)
                    end
                    break
                end
            end
        end
    end
end

local function stopShow()
    if not scene then return end
    if isTimer(scene.timer) then killTimer(scene.timer) end
    for ped, actor in pairs(scene.dancers) do
        if isElement(ped) and getPedAnimation(ped) == "npchlc_traffic." .. actor.motion.bank then setPedAnimation(ped) end
    end
    if isElement(scene.music) then destroyElement(scene.music) end
    scene = nil
end

local function requestClock()
    if scene.start then return updateShow() end
    if not scene.requested or (getTickCount() - scene.requested) % 4294967296 >= 2000 then
        scene.requested = getTickCount()
        triggerServerEvent("npchlc_traffic:requestClubClock", resourceRoot)
    end
end

local function updateRoom()
    local dimension = currentRoom()
    if scene and (scene.key ~= dimension or scene.dimension~=getElementDimension(localPlayer)) then stopShow() end
    if scene or not dimension then return end
    scene = {key=dimension,dimension=getElementDimension(localPlayer),interior=getElementInterior(localPlayer), dancers={}}
    scene.timer = setTimer(requestClock, 100, 0)
    requestClock()
end

addEvent("npchlc_traffic:clubClock", true)
addEventHandler("npchlc_traffic:clubClock", resourceRoot, function(elapsed, dimension, world)
    if not scene or scene.start or scene.dimension ~= world or currentRoom() ~= dimension or scene.key ~= dimension then return end
    local now = getTickCount()
    local travel = ((now - scene.requested) % 4294967296) / 2
    scene.start = now - elapsed - travel
    local club = clubs[dimension]
    for _, bank in ipairs(dimension == 4005 and {"strip","riot"} or {"strip"}) do
        if not isElement(banks[bank]) then
            banks[bank] = engineLoadIFP("interiors/animations/"..bank..".ifp", "npchlc_traffic."..bank)
        end
    end
    scene.music = playSound3D("interiors/audio/"..club.music, club.speaker[1], club.speaker[2], club.speaker[3], true, false)
    if scene.music then
        place(scene.music)
        setSoundMinDistance(scene.music, 5)
        setSoundMaxDistance(scene.music, 80)
        scene.seekAudio = true
    end
    updateShow()
end)

bindInteriorPopulation(updateRoom, stopShow)
