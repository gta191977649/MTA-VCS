-- CPlaceName::Process (SLUS_215.90, 0x23AE88) prefers the navigation
-- volumes to the world label. All six bounding faces are inclusive.
local currentLabel

local function FindSmallestZoneForPosition(x, y, z)
    for _, zone in ipairs(NavigationZones) do
        if x >= zone[2] and y >= zone[3] and z >= zone[4]
            and x <= zone[5] and y <= zone[6] and z <= zone[7] then
            return zone[1]
        end
    end
    return DefaultZoneLabel
end

local function Process()
    if isPedDead(localPlayer) or getElementInterior(localPlayer) ~= 0 then
        if currentLabel then
            exports.frontend:hideGameText("LOCATION_NAME")
            currentLabel = nil
        end
        return
    end

    local actor = getPedOccupiedVehicle(localPlayer) or localPlayer
    local label = FindSmallestZoneForPosition(getElementPosition(actor))
    if label == currentLabel then return end

    local text = exports.frontend:getVcsText(label)
    if text and exports.frontend:showGameText(text, "LOCATION_NAME") then
        currentLabel = label
    end
end

setTimer(Process, 100, 0)
addEventHandler("onClientPlayerSpawn", localPlayer, function() currentLabel = nil end)
