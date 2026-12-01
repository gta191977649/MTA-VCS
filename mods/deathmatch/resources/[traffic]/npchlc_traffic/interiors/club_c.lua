-- Clip lengths are in native 30 Hz frames. The SCM uses wait states 32 and 29.
local dance = {
    bank = "strip", names = {"strip_A","strip_B","strip_C","strip_D","strip_E","strip_F","strip_G"},
    lengths = {62,30,29,57,100,31,68}, once = {[5]=true,[7]=true}
}
local cheer = {
    bank = "riot", names = {"RIOT_ANGRY","RIOT_ANGRY_B","RIOT_CHANT","RIOT_PUNCHES","RIOT_shout","RIOT_challenge","RIOT_FUKU"},
    lengths = {20,19,23,73,58,70,34}, once = {[6]=true,[7]=true}
}
-- Source civilian types are matched by their VCS model name or closest role.
local floorCast = {91,42,20,42,91,44,54,60,42,20,42,60,44,54,20,54,60,42,20,42,44,60,20,60,42}
local malibu = {music="Malibu.mp3", speaker={471.5617,-70.9095,12.79447}, cast={
    {13,474.0,-72.14,9.5,310,dance}, {68,473.2,-70.90,9.5,310,dance},
    {101,472.4,-69.65,9.5,310,dance}, {11,471.6,-68.40,9.5,310,dance}, {8,470.8,-67.15,9.5,310,dance},
    -- SHIT_23524 also keeps four bouncers and a woman at the bar in free roam.
    {49,487.8,-77.3,10.446,55}, {49,490.9,-74.4,10.446,55},
    {49,463.2,-58.16,10.446,250}, {49,465.5,-51.7,14.666,134}, {42,465.25,-54.66,10.446,50}
}}
local pole = {music="Strip.mp3", speaker={82.4084,-1458.7494,13.4882}, cast={
    {19,89.8,-1456.2,9.4,287}, {74,89.15,-1461.3,9.6,48.7},
    {50,79.67,-1461.34,10.6,168,dance}, {59,79.5,-1463.1,9.6,5,cheer},
    {63,87.3,-1462.85,9.6,117}, {64,86.06,-1463.6,10.4,295,dance},
    {102,79.0,-1466.31,9.6,58}, {101,77.46,-1466.06,9.6,265},
    {66,78.07,-1465.7,10.4,168,dance}, {54,81.35,-1459.9,9.6,5,cheer},
    {67,83.4,-1458.9,9.6,60,cheer}, {60,81.45,-1457.44,10.6,210,dance},
    {42,88.6,-1450.0,9.6,325}, {29,91.44,-1455.3,9.6,128}
}}
local clubs = {[4005]=pole, [4017]=malibu}
-- A rapid room switch shares the same IFP until the resource stops.
local banks = {}
local scene

local function currentRoom()
    if not isInteriorMapRunning() then return end
    for key in pairs(clubs) do if getElementInterior(localPlayer)==exports.vcs:resolveInteriorScope(1,key) then return key end end
end

local function randomSequence(seed)
    return function()
        seed = seed * 48271 % 2147483647
        return seed / 2147483647
    end
end

local function place(element)
    setElementInterior(element, scene.interior)
    setElementDimension(element, scene.dimension)
end

local function createActor(def, slot)
    local model = getPedestrianModel(def[1])
    if not model then return false end
    local ped = createInteriorPed(model, def[2], def[3], def[4] + 1, def[5], scene.interior, scene.dimension)
    if not ped then return false end
    setElementCollisionsEnabled(ped, false)
    setElementFrozen(ped, true)
    setPedVoice(ped, "PED_TYPE_DISABLED")
    scene.peds[#scene.peds+1] = ped
    local motion = def[6]
    if not motion then return true end
    -- Reproduce the wait-state's 3-8 second repeats and finish at a clip boundary.
    -- A shared sequence allows a newly arrived player to seek directly into the set.
    local random = randomSequence(1979 + slot * 3761)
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
    scene.dancers[#scene.dancers + 1] = {ped = ped, timeline = timeline, frames = totalFrames, motion = motion,
                                          offset = math.floor(random() * totalFrames)}
    return true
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
    if next(scene.pending) and (not scene.retry or elapsed >= scene.retry) then
        scene.retry = elapsed + 1000
        for slot, def in pairs(scene.pending) do
            if createActor(def, slot) then scene.pending[slot] = nil end
        end
    end
    for _, actor in ipairs(scene.dancers) do
        local frame = (elapsed * 0.03 + actor.offset) % actor.frames
        for _, entry in ipairs(actor.timeline) do
            if frame < entry.finish then
                local clip = entry.clip
                local motion = actor.motion
                local name = motion.names[clip]
                if actor.entry ~= entry then
                    if setPedAnimation(actor.ped, "npchlc_traffic." .. motion.bank, name, -1, true,
                                       false, false, true, 180, false) then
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

local function stopShow()
    if not scene then return end
    if isTimer(scene.timer) then killTimer(scene.timer) end
    for _, ped in ipairs(scene.peds) do
        setPedAnimation(ped)
        destroyElement(ped)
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
    scene = {key=dimension,dimension=getElementDimension(localPlayer),interior=getElementInterior(localPlayer), dancers={}, peds={}, pending={}}
    scene.timer = setTimer(requestClock, 100, 0)
    requestClock()
end

addEvent("npchlc_traffic:clubClock", true)
addEventHandler("npchlc_traffic:clubClock", resourceRoot, function(elapsed, dimension)
    if not scene or scene.start or currentRoom() ~= dimension or scene.key ~= dimension then return end
    local now = getTickCount()
    local travel = ((now - scene.requested) % 4294967296) / 2
    scene.start = now - elapsed - travel
    local club = clubs[dimension]
    for _, bank in ipairs(club == pole and {"strip","riot"} or {"strip"}) do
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
    if club == malibu then
        local random = randomSequence(198601)
        for i, skin in ipairs(floorCast) do
            local x = 474 + random() * 7
            local y = -69 + random() * 8
            scene.pending[i] = {skin, x, y, 9, random() * 360, dance}
        end
    end
    for _, def in ipairs(club.cast) do scene.pending[#scene.pending+1] = def end
    updateShow()
end)

bindInteriorPopulation(updateRoom, stopShow)
