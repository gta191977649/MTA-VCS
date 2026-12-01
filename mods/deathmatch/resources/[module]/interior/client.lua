-- PS2 SCM 0313 selects a fixed hour from weather table 6.
-- Expose it as MTA's active weather while the room's timecycle is applied.
local EXTRA_COLOURS = 6
local DEFAULT_COLOUR = 0
local CHANGE_EVENT = "onClientInteriorChanged"
local rooms = {}
local streetViews = {}
local worldRooms = {}
local area, dimension, colour, streetView
local outdoorWeather, outdoorTarget
local refreshPending = true

addEvent(CHANGE_EVENT, false)

local function scope(interior, dim)
    return interior
end

function getInteriorState()
    return area, dimension, colour and EXTRA_COLOURS, colour, streetView
end

function getOutdoorWeather()
    if outdoorWeather then return outdoorWeather, outdoorTarget end
    return getWeather()
end

local function applyWeather(weather, target)
    if not setWeather(weather) then return false end
    if target and target ~= weather then return setWeatherBlended(target) end
    return true
end

function setOutdoorWeather(weather, target)
    if type(weather) ~= "number" or weather < 0 or weather > 255 or weather % 1 ~= 0 then return false end
    if target ~= nil and (type(target) ~= "number" or target < 0 or target > 255 or target % 1 ~= 0) then
        return false
    end
    if outdoorWeather then
        outdoorWeather, outdoorTarget = weather, target
        return true
    end
    return applyWeather(weather, target)
end

local function refresh()
    local nextArea, nextDimension = getElementInterior(localPlayer), getElementDimension(localPlayer)
    if not refreshPending and area == nextArea and dimension == nextDimension then return end
    refreshPending = false
    local nextColour = rooms[scope(nextArea, nextDimension)]
    if nextArea == 0 then
        for shape, row in pairs(worldRooms) do
            if isElementWithinColShape(localPlayer, shape) then
                nextColour = row
                break
            end
        end
    end
    if nextColour == nil and nextArea ~= 0 then nextColour = DEFAULT_COLOUR end
    local nextView = streetViews[scope(nextArea, nextDimension)]
    if area == nextArea and dimension == nextDimension and colour == nextColour and streetView == nextView then return end

    if nextColour and not outdoorWeather then
        outdoorWeather, outdoorTarget = getWeather()
        setWeather(EXTRA_COLOURS)
    elseif not nextColour and outdoorWeather then
        applyWeather(outdoorWeather, outdoorTarget)
        outdoorWeather, outdoorTarget = nil, nil
    end
    area, dimension, colour, streetView = nextArea, nextDimension, nextColour, nextView
    triggerEvent(CHANGE_EVENT, localPlayer, getInteriorState())
end

local function scheduleRefresh()
    -- Scripts can change both values before the next render.
    refreshPending = true
end

local function clearRooms()
    rooms = {}
    streetViews = {}
    for shape in pairs(worldRooms) do destroyElement(shape) end
    worldRooms = {}
end

local function refreshPlayer(element)
    if element == localPlayer then scheduleRefresh() end
end

local function readRooms(path)
    if not fileExists(path) then return end
    local xml = xmlLoadFile(path, true)
    if not xml then return end
    for _, pair in ipairs(xmlNodeGetChildren(xml)) do
        for _, endpoint in ipairs(xmlNodeGetChildren(pair)) do
            local interior = tonumber(xmlNodeGetAttribute(endpoint, "interior"))
            local dim = tonumber(xmlNodeGetAttribute(endpoint, "dimension"))
            local row = tonumber(xmlNodeGetAttribute(endpoint, "timecycle"))
            if interior and dim then interior=exports.vcs:resolveInteriorScope(interior,dim) end
            if interior and dim and (interior ~= 0 or dim ~= 0) and row and row >= 0 and row < 24 then
                rooms[scope(interior, dim)] = row
                if xmlNodeGetAttribute(endpoint, "streetView") == "true" then streetViews[scope(interior, dim)] = true end
            elseif interior == 0 and dim == 0 and row and row >= 0 and row < 24 then
                local values = {}
                for value in (xmlNodeGetAttribute(endpoint, "timecycleBounds") or ""):gmatch("%S+") do
                    values[#values+1] = tonumber(value)
                end
                if #values == 6 then
                    local x, y, z, maxX, maxY, maxZ = unpack(values)
                    local shape = createColCuboid(x, y, z, maxX - x, maxY - y, maxZ - z)
                    if shape then
                        worldRooms[shape] = row
                        addEventHandler("onClientColShapeHit", shape, refreshPlayer, false)
                        addEventHandler("onClientColShapeLeave", shape, refreshPlayer, false)
                    end
                end
            end
        end
    end
    xmlUnloadFile(xml)
end

local function loadRooms(stopping)
    clearRooms()
    local map = getResourceFromName("vcs")
    if map and map ~= stopping and getResourceState(map) == "running" then
        readRooms(":vcs/portals.xml")
        readRooms(":vcs/zones/interiors/portals.xml")
    end
    scheduleRefresh()
end

addEventHandler("onClientElementInteriorChange", localPlayer, scheduleRefresh, false)
addEventHandler("onClientElementDimensionChange", localPlayer, scheduleRefresh, false)
addEventHandler("onClientPlayerSpawn", localPlayer, scheduleRefresh, false)
addEventHandler("onClientPreRender", root, refresh, false, "high+1")
addEventHandler("onClientResourceStart", root, function(resource)
    local name = getResourceName(resource)
    if resource == getThisResource() or name == "vcs" then
        loadRooms()
    end
end)
addEventHandler("onClientResourceStop", root, function(resource)
    if resource == getThisResource() then
        if outdoorWeather then applyWeather(outdoorWeather, outdoorTarget) end
    elseif getResourceName(resource) == "vcs" then
        loadRooms(resource)
    end
end)
