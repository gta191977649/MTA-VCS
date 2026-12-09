local cast
local floor, sqrt = math.floor, math.sqrt

local function readFile(path)
    local file = fileOpen(path, true)
    if not file then return false end
    local bytes = fileRead(file, fileGetSize(file))
    fileClose(file)
    return bytes
end

local function word(bytes, index)
    local a, b = bytes:byte(index, index + 1)
    return a + 256*b
end

local halves = setmetatable({}, {__index = function(values, bits)
    local exponent = floor(bits/1024) % 32
    local fraction = bits % 1024
    local value = exponent == 0 and fraction*2^-24 or (1024+fraction)*2^(exponent-25)
    if bits >= 32768 then value = -value end
    values[bits] = value
    return value
end})

-- Native IFP plays the skeleton. MTA's custom ped animation has world
-- translation disabled, so only the PS2 root path is sampled here.
local function readRoots(path)
    local data = readFile(path)
    if not data or #data < 6 or data:sub(1, 4) ~= "CSM1" then return false end
    local roots, cursor = {}, 7
    for i = 1, word(data, 5) do
        local stop = data:find("\0", cursor, true)
        if not stop or stop+7 > #data or word(data, stop+1) ~= 1 then return false end
        local tag, count, stride = word(data, stop+3), word(data, stop+5), data:byte(stop+7)
        if tag ~= 0 or count == 0 or (stride ~= 16 and stride ~= 10) then return false end
        local first, last = stop+8, stop+8+(count-1)*stride
        if last+stride-1 > #data then return false end
        roots[data:sub(cursor, stop-1)] = {
            data = data, first = first, last = last, stride = stride,
            endTime = word(data, last)/120,
        }
        cursor = last + stride
    end
    return roots
end

local function readRootKey(track, offset, key, rotation)
    local d = track.data
    key.time = word(d, offset)
    key.x, key.y, key.z = 0, 0, 0
    if track.stride == 16 then
        key.x, key.y, key.z = halves[word(d,offset+10)], halves[word(d,offset+12)], halves[word(d,offset+14)]
    end
    if rotation then
        key.qx, key.qy, key.qz, key.qw = halves[word(d,offset+2)], halves[word(d,offset+4)],
            halves[word(d,offset+6)], halves[word(d,offset+8)]
    end
end

local function sampleRoot(actor, seconds)
    local track, tick = actor.track, seconds*120
    local a, b = actor.firstKey, actor.nextKey
    if not a.time or tick < a.time or (actor.key < track.last and tick >= b.time) then
        local index = a.time and tick >= a.time and actor.key or track.first
        while index < track.last and word(track.data, index+track.stride) <= tick do index = index+track.stride end
        actor.key = index
        local rotation = actor.kind == "object"
        readRootKey(track, index, a, rotation)
        readRootKey(track, math.min(index+track.stride, track.last), b, rotation)
        if rotation and a.qx*b.qx+a.qy*b.qy+a.qz*b.qz+a.qw*b.qw < 0 then
            b.qx,b.qy,b.qz,b.qw = -b.qx,-b.qy,-b.qz,-b.qw
        end
    end
    local span = b.time-a.time
    local f = span > 0 and math.max(0, math.min(1, (tick-a.time)/span)) or 0
    local x,y,z = a.x+f*(b.x-a.x), a.y+f*(b.y-a.y), a.z+f*(b.z-a.z)
    if actor.kind == "ped" then return x,y,z end
    return x,y,z, a.qx+f*(b.qx-a.qx), a.qy+f*(b.qy-a.qy), a.qz+f*(b.qz-a.qz), a.qw+f*(b.qw-a.qw)
end

local function placeObject(element, x,y,z, qx,qy,qz,qw)
    local unit = sqrt(qx*qx+qy*qy+qz*qz+qw*qw)
    if unit == 0 then qx,qy,qz,qw = 0,0,0,1 else qx,qy,qz,qw = qx/unit,qy/unit,qz/unit,qw/unit end
    setElementMatrix(element, {
        {1-2*(qy*qy+qz*qz), 2*(qx*qy+qz*qw), 2*(qx*qz-qy*qw), 0},
        {2*(qx*qy-qz*qw), 1-2*(qx*qx+qz*qz), 2*(qy*qz+qx*qw), 0},
        {2*(qx*qz+qy*qw), 2*(qy*qz-qx*qw), 1-2*(qx*qx+qy*qy), 0},
        {x,y,z,1},
    })
end

function DeleteCutsceneObjects()
    if not cast then return end
    for _, actor in ipairs(cast.actors) do
        if isElement(actor.element) then destroyElement(actor.element) end
    end
    if isElement(cast.ifp) then destroyElement(cast.ifp) end
    for _, binding in pairs(cast.models) do
        if binding.id then engineRestoreModel(binding.id) end
        if isElement(binding.dff) then destroyElement(binding.dff) end
        if isElement(binding.txd) then destroyElement(binding.txd) end
        if binding.id then engineFreeModel(binding.id) end
    end
    cast = nil
end

local function loadModel(name)
    if cast.models[name] then return cast.models[name] end
    local prefix = "actors/model/" .. name
    local bytes = readFile(prefix .. ".json")
    local binding = bytes and fromJSON(bytes)
    if not binding or (binding.kind ~= "ped" and binding.kind ~= "object") then return false end
    cast.models[name] = binding
    binding.id = engineRequestModel(binding.kind)
    if not binding.id then return false end
    binding.txd = engineLoadTXD(prefix .. ".txd")
    if not binding.txd or not engineImportTXD(binding.txd, binding.id) then return false end
    binding.dff = engineLoadDFF(prefix .. ".dff")
    if not binding.dff or not engineReplaceModel(binding.dff, binding.id, true) then return false end
    if binding.kind == "object" then engineSetModelLODDistance(binding.id, 300) end
    return binding
end

local function startAnimation(actor)
    return setPedAnimation(actor.element, cast.block, actor.name, -1,
        false, false, false, true, 0, false)
end

function UpdateCutsceneObjects(seconds, speed, seek)
    if not cast then return end
    speed = speed or 1
    for _, actor in ipairs(cast.actors) do
        local element = actor.element
        local x,y,z,qx,qy,qz,qw = sampleRoot(actor, seconds)
        x,y,z = cast.x+x, cast.y+y, cast.z+z
        if actor.kind == "ped" then
            setElementPosition(element, x, y, z, false)
            setElementVelocity(element, 0, 0, 0)
            if actor.streamedIn then
                actor.streamedIn, actor.seek, actor.speed = false, true, nil
                -- getPedAnimation can report MTA's gateway task for a custom
                -- IFP. Rebind the actual clip once when the GTA ped returns.
                startAnimation(actor)
            end
            if actor.speed ~= speed and setPedAnimationSpeed(element, actor.name, speed) then
                actor.speed = speed
            end
            if seek then actor.seek = true end
            if actor.seek then
                local progress = actor.track.endTime > 0 and math.min(0.9999, seconds/actor.track.endTime) or 0
                if setPedAnimationProgress(element, actor.name, progress) then actor.seek = false end
            end
        else
            placeObject(element, x,y,z, qx,qy,qz,qw)
        end
    end
end

function CreateCutsceneObjects(name, x,y,z, interior, dimension, scene)
    DeleteCutsceneObjects()
    local base = "actors/motion/" .. name:lower()
    local roots = readRoots(base .. ".bin")
    if not roots then return false, "Cannot read root motion for " .. name end
    -- SetupCutsceneToStart (US PS2 00428200) raises only the actors by 1 m.
    cast = {x=x, y=y, z=z+1, block="cutscene."..name:lower(), actors={}, models={}}
    cast.ifp = engineLoadIFP(base .. ".ifp", cast.block)
    if not cast.ifp then return false, "Cannot load animation bank for "..name end
    for _, item in ipairs(scene.models) do
        local model, clip = item.model:lower(), item.animation:lower()
        local binding, track = loadModel(model), roots[clip]
        if not binding or not track then return false, "Cannot load cutscene actor "..model.."/"..clip end
        local actor = {kind=binding.kind, track=track, name=clip, key=track.first, firstKey={}, nextKey={}, speed=1}
        local px,py,pz = sampleRoot(actor, 0)
        local spawn = binding.kind == "ped" and createPed or createObject
        actor.element = spawn(binding.id, x+px, y+py, cast.z+pz)
        if not actor.element then return false, "Cannot create cutscene actor "..model end
        cast.actors[#cast.actors+1] = actor
        setElementInterior(actor.element, interior)
        setElementDimension(actor.element, dimension)
        setElementCollisionsEnabled(actor.element, false)
        setElementStreamable(actor.element, false)
        if actor.kind == "ped" then
            if not startAnimation(actor) then return false, "Cannot start native cutscene animation "..clip end
            addEventHandler("onClientElementStreamIn", actor.element, function()
                actor.streamedIn = true
            end, false)
        end
    end
    UpdateCutsceneObjects(0)
    return true
end

addEventHandler("onClientResourceStop", resourceRoot, DeleteCutsceneObjects, false)
