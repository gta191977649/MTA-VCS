local zonesByScope = {}
local mutedByPlaylist = {}
local mapResource
local activeZone, activeScope, trackIndex, entry
local sound, soundPath, soundVolume
local waterSound, pendingSeek, clockRequest, serverOffset

local function scope(interior, dimension)
    return interior
end

local function stopSound()
    if isElement(sound) then destroyElement(sound) end
    sound, soundPath, soundVolume = nil, nil, nil
end

local function bindZone(key, zone)
    local zones = zonesByScope[key] or {}
    zones[#zones + 1] = zone
    zonesByScope[key] = zones
end

local function readBox(node)
    local box = {}
    for index, attribute in ipairs({ "minX", "minY", "minZ", "maxX", "maxY", "maxZ" }) do
        box[index] = tonumber(xmlNodeGetAttribute(node, attribute))
        if not box[index] then return nil end
    end
    if box[1] > box[4] or box[2] > box[5] or box[3] > box[6] then return nil end
    return box
end

local function loadZones(mapStopping)
    zonesByScope = {}
    if mapStopping then return end
    local config = xmlLoadFile("zones.xml", true)
    if not config then return end
    local portalPath = xmlNodeGetAttribute(config, "portals") or ""
    mapResource = portalPath:match("^:([^/]+)/")
    local map = mapResource and getResourceFromName(mapResource)
    if not map or getResourceState(map) ~= "running" then xmlUnloadFile(config) return end
    local portals = portalPath ~= "" and xmlLoadFile(portalPath, true)

    local playlists = {}
    local nodes = xmlNodeGetChildren(config)
    for _, node in ipairs(nodes) do
        if xmlNodeGetName(node) == "playlist" then
            local id = xmlNodeGetAttribute(node, "id")
            local gain = tonumber(xmlNodeGetAttribute(node, "gain"))
            local tracks = {}
            for _, child in ipairs(xmlNodeGetChildren(node)) do
                local path = xmlNodeGetAttribute(child, "file")
                if path and fileExists(path) then tracks[#tracks + 1] = path end
            end
            if id and gain and gain >= 0 and gain <= 127 and #tracks > 0 then
                playlists[id] = { id = id, gain = gain, tracks = tracks }
            end
        end
    end

    local endpoints = {}
    if portals then
        for _, pair in ipairs(xmlNodeGetChildren(portals)) do
            local id = xmlNodeGetAttribute(pair, "id")
            for _, portal in ipairs(xmlNodeGetChildren(pair)) do
                local interior = tonumber(xmlNodeGetAttribute(portal, "interior"))
                local dimension = tonumber(xmlNodeGetAttribute(portal, "dimension"))
                if id and interior and dimension and (interior ~= 0 or dimension ~= 0) then
                    endpoints[#endpoints + 1] = { id = id, scope = scope(assert(exports.vcs:resolveInteriorScope(interior,dimension)), dimension) }
                end
            end
        end
        xmlUnloadFile(portals)
    end

    for _, node in ipairs(nodes) do
        if xmlNodeGetName(node) == "zone" then
            local playlist = playlists[xmlNodeGetAttribute(node, "playlist")]
            if playlist then
                local radius = tonumber(xmlNodeGetAttribute(node, "radius"))
                local zone = {
                    playlist = playlist,
                    fallback = playlists[xmlNodeGetAttribute(node, "fallback")],
                    radius = radius and radius > 0 and radius or nil,
                }
                local scopes = {}
                for _, child in ipairs(xmlNodeGetChildren(node)) do
                    local kind = xmlNodeGetName(child)
                    if kind == "box" then
                        zone.box = readBox(child)
                    elseif kind == "speaker" then
                        local speaker = {}
                        for i, name in ipairs({"x","y","z","minDistance","maxDistance"}) do
                            speaker[i] = tonumber(xmlNodeGetAttribute(child, name))
                        end
                        if speaker[1] and speaker[2] and speaker[3] and speaker[4] and speaker[5]
                            and speaker[4] >= 0 and speaker[5] > speaker[4] then zone.speaker = speaker end
                    elseif kind == "water" then
                        local range = tonumber(xmlNodeGetAttribute(child, "range"))
                        local layer = playlists[xmlNodeGetAttribute(child, "playlist")]
                        if range and range > 0 and layer then zone.water, zone.waterRange = layer, range end
                    elseif kind == "scope" then
                        local interior = tonumber(xmlNodeGetAttribute(child, "interior"))
                        local dimension = tonumber(xmlNodeGetAttribute(child, "dimension"))
                        if interior and dimension then
                            scopes[scope(assert(exports.vcs:resolveInteriorScope(interior,dimension)), dimension)] = true
                        end
                    elseif kind == "portal" then
                        local id = xmlNodeGetAttribute(child, "id")
                        local prefix = xmlNodeGetAttribute(child, "prefix")
                        for _, endpoint in ipairs(endpoints) do
                            if endpoint.id == id or prefix and endpoint.id:sub(1, #prefix) == prefix then
                                scopes[endpoint.scope] = true
                            end
                        end
                    end
                end
                for key in pairs(scopes) do bindZone(key, zone) end
            end
        end
    end
    xmlUnloadFile(config)
end

local function stopWater()
    if isElement(waterSound) then destroyElement(waterSound) end
    waterSound = nil
end

local function mixWater(zone, x, y, z)
    local distance = exports.vcs:getVcsWaterDistance(x,y,z)
    local weight = distance and math.max(0, 1 - distance / zone.waterRange) or 0
    if weight > 0 then
        if not isElement(waterSound) then waterSound = playSound(zone.water.tracks[1], true) end
        if isElement(waterSound) then setSoundVolume(waterSound, zone.water.gain * weight / 127) end
    else
        stopWater()
    end
    return 1 - weight
end

addEvent("audiozone:clock", true)
addEventHandler("audiozone:clock", resourceRoot, function(serverTick)
    if clockRequest then
        local now = getTickCount()
        serverOffset = serverTick + ((now-clockRequest) % 4294967296)/2 - now
        clockRequest = nil
    end
end)

local function syncSpeaker()
    if not serverOffset then
        local now = getTickCount()
        if not clockRequest or (now-clockRequest) % 4294967296 > 2000 then
            clockRequest = now
            triggerServerEvent("audiozone:requestClock",resourceRoot)
        end
    elseif pendingSeek then
        local length = getSoundLength(sound)
        if length and length > 0 then
            pendingSeek = not setSoundPosition(sound, ((getTickCount()+serverOffset) % 4294967296)/1000 % length)
        end
    end
end

local function refresh()
    local playerScope = scope(getElementInterior(localPlayer), getElementDimension(localPlayer))
    local zones = zonesByScope[playerScope]
    local zone
    local x, y, z
    if zones and not isPedDead(localPlayer) then
        x, y, z = getElementPosition(localPlayer)
        for _, candidate in ipairs(zones) do
            local box = candidate.box
            if not box or x >= box[1] and y >= box[2] and z >= box[3]
                and x <= box[4] and y <= box[5] and z <= box[6] then
                zone = candidate
                break
            end
        end
    end
    if zone ~= activeZone or playerScope ~= activeScope then
        stopSound()
        stopWater()
        activeZone, activeScope = zone, playerScope
        trackIndex, entry = nil, nil
        if zone then
            local tracks = zone.playlist.tracks
            trackIndex = math.random(#tracks)
            entry = { x, y, z }
        end
    end
    if not zone then
        stopSound()
        return
    end

    local playlist = zone.playlist
    local path, gain = playlist.tracks[trackIndex], playlist.gain
    local cameraX, cameraY, cameraZ = getCameraMatrix()
    local ambient = not zone.radius and not zone.speaker
    if zone.water then gain = gain * mixWater(zone,cameraX,cameraY,cameraZ) end
    if zone.radius then
        local distance = getDistanceBetweenPoints3D(cameraX, cameraY, cameraZ, unpack(entry))
        if distance < zone.radius then
            gain = gain * (1 - distance / zone.radius)
        elseif zone.fallback then
            playlist = zone.fallback
            path, gain = playlist.tracks[1], playlist.gain
            ambient = true
        else
            gain = 0
        end
    end

    if ambient then
        gain = gain * math.max(0, math.min(1, (90 - cameraZ) / 70))
    end

    local volume = mutedByPlaylist[playlist.id] and 0 or math.floor(gain) / 127
    if path ~= soundPath or not isElement(sound) then
        stopSound()
        soundPath = path
        local looped = path ~= zone.playlist.tracks[trackIndex] or #zone.playlist.tracks == 1
        local speaker = zone.speaker
        if speaker then
            sound = playSound3D(path,speaker[1],speaker[2],speaker[3],looped,false)
            if sound then
                setElementInterior(sound,playerScope)
                setSoundMinDistance(sound,speaker[4])
                setSoundMaxDistance(sound,speaker[5])
                pendingSeek = true
            end
        else
            sound = playSound(path, looped)
        end
        if not sound then outputDebugString("Audio zones: could not play " .. path, 2) end
    end
    if zone.speaker and isElement(sound) then
        local dimension = getElementDimension(localPlayer)
        if getElementDimension(sound) ~= dimension then setElementDimension(sound,dimension) end
        syncSpeaker()
    end
    if isElement(sound) and volume ~= soundVolume then
        setSoundVolume(sound, volume)
        soundVolume = volume
    end
end

-- Muting changes the mix only. The playlist continues advancing under the film.
function setPlaylistMuted(id, muted)
    if type(id)~="string" or type(muted)~="boolean" or not sourceResource then return false end
    local owners=mutedByPlaylist[id] or {}
    owners[sourceResource]=muted or nil
    mutedByPlaylist[id]=next(owners) and owners or nil
    refresh()
    return true
end

addEventHandler("onClientSoundStopped", root, function(reason)
    if source ~= sound or reason ~= "finished" or not activeZone then return end
    local tracks = activeZone.playlist.tracks
    if #tracks <= 1 or soundPath ~= tracks[trackIndex] then return end
    trackIndex = trackIndex % #tracks + 1
    stopSound()
    refresh()
end)

addEventHandler("onClientElementDimensionChange", localPlayer, refresh, false)
addEventHandler("onClientElementInteriorChange", localPlayer, refresh, false)
addEventHandler("onClientPlayerWasted", localPlayer, refresh, false)
addEventHandler("onClientResourceStart", root, function(resource)
    if resource == getThisResource() or getResourceName(resource) == mapResource then
        loadZones()
        refresh()
    end
end)
addEventHandler("onClientResourceStop", root, function(resource)
    for id,owners in pairs(mutedByPlaylist) do
        owners[resource]=nil
        if not next(owners) then mutedByPlaylist[id]=nil end
    end
    if resource == getThisResource() then
        stopWater()
        stopSound()
    elseif getResourceName(resource) == mapResource then
        loadZones(true)
        refresh()
    end
end)
setTimer(refresh, 150, 0)
