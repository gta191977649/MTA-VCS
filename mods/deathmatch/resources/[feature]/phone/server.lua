local markers, lastRequest = {}, {}
local arrivalRadius = 12

local function clearMarker(player)
    if isElement(markers[player]) then destroyElement(markers[player]) end
    markers[player] = nil
end

local function hasArrived(player, vehicle)
    if getElementInterior(player) ~= getElementInterior(vehicle)
        or getElementDimension(player) ~= getElementDimension(vehicle) then return false end
    local x,y,z = getElementPosition(player)
    return getDistanceBetweenPoints3D(x,y,z,getElementPosition(vehicle)) <= arrivalRadius
end

local function markVehicle(player, vehicle)
    if hasArrived(player, vehicle) then clearMarker(player); return "arrived" end
    if isElement(markers[player]) and getElementAttachedTo(markers[player]) == vehicle then return "located" end
    clearMarker(player)
    local x,y,z = getElementPosition(vehicle)
    local marker = exports.marker:createMarker(x,y,z,"arrow",1.5,45,145,255,255,player)
    if not marker then return "locatorFailed" end
    setElementInterior(marker,getElementInterior(vehicle))
    setElementDimension(marker,getElementDimension(vehicle))
    if not attachElements(marker,vehicle) or not exports.marker:setMarkerBlipVisible(marker,true) then
        destroyElement(marker)
        return "locatorFailed"
    end
    markers[player] = marker
    return "located"
end

setTimer(function()
    for player,marker in pairs(markers) do
        local vehicle = isElement(marker) and getElementAttachedTo(marker)
        if not vehicle or hasArrived(player,vehicle) then clearMarker(player)
        else
            local interior,dimension = getElementInterior(vehicle),getElementDimension(vehicle)
            if getElementInterior(marker) ~= interior then setElementInterior(marker,interior) end
            if getElementDimension(marker) ~= dimension then setElementDimension(marker,dimension) end
        end
    end
end,200,0)

local function clearPlayer()
    clearMarker(source)
    lastRequest[source] = nil
end
addEventHandler("onPlayerQuit", root, clearPlayer)
addEventHandler("onPlayerLogout", root, clearPlayer)
addEventHandler("onResourceStop", resourceRoot, function()
    for player in pairs(markers) do clearMarker(player) end
end)

local function findDeliveryPoint(player)
    if getElementInterior(player) ~= 0 then return end
    local x, y, z = getElementPosition(player)
    local dimension = getElementDimension(player)
    local best, nearest = nil, 120
    for index = 0, 7 do
        local angle = index * math.pi / 4
        local rx, ry, rz, heading = exports.npchlc_traffic:getMissionTrafficRoad(
            x + 28 * math.cos(angle), y + 28 * math.sin(angle), z)
        if rx and math.abs(rz - z) < 12 then
            local distance = getDistanceBetweenPoints3D(x, y, z, rx, ry, rz)
            if distance > arrivalRadius and distance < nearest
                and #getElementsWithinRange(rx, ry, rz, 8, "vehicle", 0, dimension) == 0
                and #getElementsWithinRange(rx, ry, rz, 6, "player", 0, dimension) == 0
                and #getElementsWithinRange(rx, ry, rz, 6, "ped", 0, dimension) == 0 then
                best, nearest = {rx, ry, rz + 1, heading}, distance
            end
        end
    end
    return best
end

local function deliver(player, id)
    local owned = false
    for _, record in ipairs(exports.personal_vehicle:getPlayerPersonalVehicles(player) or {}) do
        if record.id == id then owned = true break end
    end
    if not owned then return "unavailable" end
    local active = exports.personal_vehicle:getSpawnedPersonalVehicle(player)
    if active then
        for _, occupant in pairs(getVehicleOccupants(active)) do
            if occupant ~= player then return "occupied" end
        end
        local x, y, z = getElementPosition(player)
        if getElementDimension(active) == getElementDimension(player)
            and getElementInterior(active) == getElementInterior(player)
            and getDistanceBetweenPoints3D(x, y, z, getElementPosition(active)) < 100 then
            markVehicle(player,active)
            return "nearby"
        end
    end
    local pos = findDeliveryPoint(player)
    if not pos then return "noRoad" end
    local vehicle = exports.personal_vehicle:spawnPersonalVehicle(player, id, pos[1], pos[2], pos[3], pos[4],
        0, getElementDimension(player), false)
    if not vehicle then return "failed" end
    markVehicle(player, vehicle)
    return "delivered"
end

addEvent("phone:service", true)
addEventHandler("phone:service", resourceRoot, function(serial, service, id)
    local player = client
    if not player or isGuestAccount(getPlayerAccount(player)) or type(serial) ~= "number" then return end
    local now = getTickCount()
    local result
    if lastRequest[player] and now - lastRequest[player] < 500 then
        result = "busy"
    elseif service == "locate" then
        lastRequest[player] = now
        local vehicle = exports.personal_vehicle:getSpawnedPersonalVehicle(player)
        result = vehicle and markVehicle(player, vehicle) or "missing"
    elseif service == "deliver" and type(id) == "number" and id % 1 == 0 then
        lastRequest[player] = now
        local session = exports.personal_vehicle:beginPersonalVehicleSession(player)
        if session then
            result = deliver(player, id)
            exports.personal_vehicle:endPersonalVehicleSession(player, session)
        else
            result = "busy"
        end
    else
        return
    end
    triggerClientEvent(player, "phone:result", resourceRoot, serial, result)
end, false)

function pushNotification(player, message, kind)
    if not isElement(player) or getElementType(player) ~= "player" or type(message) ~= "string"
        or isGuestAccount(getPlayerAccount(player)) or message == "" or (kind and kind ~= "net") then return false end
    return triggerClientEvent(player, "phone:notification", resourceRoot, message, kind)
end
