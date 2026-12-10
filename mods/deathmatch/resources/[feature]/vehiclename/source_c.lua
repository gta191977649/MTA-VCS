local currentName
local gameText = {}
-- The legacy model pack uses these spawn codes for meshes whose PS2
-- model-info record has a different GXT key.
local legacyModels = {
    WASHING = 276, ENFORCR = 234, WLDTOY = 242, QUAD = 230, FBIRANC = 268,
    CUBJET = 258, BLISTAC = 177, BOXVILL = 235, SPEED2 = 185, PHOENIX = 256,
}

local function GetGameText(key)
    if gameText[key] == nil then gameText[key] = exports.frontend:getVcsText(key) end
    return gameText[key]
end

local function GetVehicleName(vehicle)
    local originalId = getElementData(vehicle, "vcs_vehicle:originalModel", false)
        or getElementData(vehicle, "npchlc_traffic:originalModel", false)
    local legacyKey = getElementData(vehicle, "mod.model", false)
    local key = VehicleGameNames[tonumber(originalId) or legacyModels[legacyKey]]
    if key then
        -- Three original models have no entry in the shipped MAIN text table.
        return GetGameText(key)
    end
    return legacyKey and GetGameText(legacyKey) or getVehicleName(vehicle)
end

-- Poll the occupied seat to cover scripted warps, seat transfers and model
-- bindings that arrive after entry. Only changes submit a frontend message.
local function Process()
    local vehicle = getPedOccupiedVehicle(localPlayer)
    local name = vehicle and GetVehicleName(vehicle) or false
    if name == currentName then return end
    if name then
        if exports.frontend:showGameText(name, "VEHICLE_NAME") then currentName = name end
    else
        if currentName then exports.frontend:hideGameText("VEHICLE_NAME") end
        currentName = false
    end
end

setTimer(Process, 100, 0)
