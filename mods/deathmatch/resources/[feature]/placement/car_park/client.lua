-- CCarGenerator::DoInternalProcessing resolves a surface before adding the
-- vehicle's height above it. Wait for both providers instead of dropping a
-- native hull through a map/model that has not streamed yet.
local submitted = setmetatable({}, {__mode = "k"})

local settling = setmetatable({}, {__mode = "k"})

local function surfaceHeight(x, y, top, bottom, vehicle)
    local hit, _, _, height, _, _, _, nz = processLineOfSight(x, y, top, x, y, bottom,
        true, false, false, true, false, false, false, false, vehicle)
    if hit and nz and nz >= 0.65 then return height end
end

local function roadHeight(x, y, z, vehicle)
    local lower = surfaceHeight(x, y, z + 0.12, z - 8, vehicle)
    if lower and math.abs(lower-z) < 0.12 then return lower end
    -- Search upwards in bands. A single downward ray from the roof can
    -- obscure the nearer, rising ramp underneath it.
    local base = z + 0.12
    for _, rise in ipairs({0.55, 1.5, 3}) do
        local top = math.min(z + rise, lower and z + math.abs(z-lower) or z + rise)
        if top <= base then break end
        local upper = surfaceHeight(x, y, top, base, vehicle)
        if upper then return upper end
        base = top
    end
    return lower
end

local function groundPose(vehicle, parking, original)
    local x, y, z, _, angle = unpack(parking)
    local kind = getVehicleType(vehicle)
    local center = roadHeight(x, y, z, vehicle)
    if kind == "Boat" or not center and (original == 278 or original == 198) then
        local water = getWaterLevel(x, y, z + 3)
        if water and math.abs(water - z) <= 8 then return water, 0.05, 0, 0 end
        return
    end
    if not center then return end
    local left, rear, bottom, right, front = getElementBoundingBox(vehicle)
    if not front or front <= rear or right <= left then return end
    local axles = exports.vcs_model:getVcsVehicleGroundGeometry(vehicle)
    local width = math.min(right, -left) * 0.78
    if kind == "Bike" or kind == "Bicycle" then width = 0 end
    local sin, cos = math.sin(math.rad(angle)), math.cos(math.rad(angle))
    local function axle(index, offset)
        local clearance = math.max(0.05, -bottom)
        if axles and axles[index] then
            offset = axles[index][1]
            if axles[index][3] then clearance = axles[index][3] - axles[index][2] end
        end
        local cx, cy = x - sin * offset, y + cos * offset
        local l = roadHeight(cx - cos * width, cy - sin * width, center, vehicle)
        local r = roadHeight(cx + cos * width, cy + sin * width, center, vehicle)
        if not l or not r or math.max(math.abs(l-center),math.abs(r-center)) >
            0.45 + math.sqrt(width^2 + offset^2) then return end
        return {offset, l + clearance, r + clearance}
    end
    local f, b = axle(1, front * 0.65), axle(2, rear * 0.65)
    if not f or not b or f[1] - b[1] < 0.1 then return end
    local slope = (f[2] + f[3] - b[2] - b[3]) / (2 * (f[1] - b[1]))
    local cross = width > 0 and (f[3] - f[2] + b[3] - b[2]) / (4 * width) or 0
    local pitch, roll = math.deg(math.atan(slope)), -math.deg(math.atan(cross))
    if math.abs(pitch) > 45 or math.abs(roll) > 45 then return end
    local height = math.max(f[2] - slope*f[1] + cross*width, f[3] - slope*f[1] - cross*width,
        b[2] - slope*b[1] + cross*width, b[3] - slope*b[1] - cross*width, center - bottom)
    return center, math.max(0.05, height - center), pitch, roll
end

local function DoInternalProcessing(vehicle)
    local parking = getElementData(vehicle, "placement:parking")
    if type(parking) ~= "table" or not isElementStreamedIn(vehicle)
        or getElementInterior(vehicle) ~= getElementInterior(localPlayer)
        or getElementDimension(vehicle) ~= getElementDimension(localPlayer) then return end
    local original = getElementData(vehicle, "vcs_vehicle:originalModel")
    if not exports.vcs_model:HasModelLoaded(original) then return end
    local x, y, z, serial = unpack(parking)
    local px, py, pz = getElementPosition(localPlayer)
    if getDistanceBetweenPoints3D(x, y, z, px, py, pz) > 100 then return end
    local now = getTickCount()
    if submitted[vehicle] and now - submitted[vehicle] < 2000 then return end
    local ground, clearance, pitch, roll = groundPose(vehicle, parking, original)
    if not ground or clearance > 8 then return end
    submitted[vehicle] = now
    triggerServerEvent("placement:placeOnRoad", resourceRoot, vehicle, serial, ground, clearance, pitch, roll)
end

setTimer(function()
    if not exports.eagleLoader:isMapLoaded("vcs") then return end
    -- The factory creates these elements in vcs_vehicle. Server reparenting
    -- does not move them into placement's client resource tree.
    for _, vehicle in ipairs(getElementsByType("vehicle", root, true)) do
        DoInternalProcessing(vehicle)
    end
end, 500, 0)

addEvent("placement:onVehiclePlaced", true)
addEventHandler("placement:onVehiclePlaced", resourceRoot, function(vehicle, x, y, z)
    if isElement(vehicle) then settling[vehicle] = {x=x, y=y, z=z, at=getTickCount()} end
end, false)

-- A late collision sector can leave a newly released chassis below its support.
-- Only the initial physics owner can lift it, while it is still on its spot.
addEventHandler("onClientPreRender", root, function()
    for vehicle, spot in pairs(settling) do
        if not isElement(vehicle) or not isElementStreamedIn(vehicle)
            or (getTickCount()-spot.at)%4294967296 > 1500 or getVehicleOccupant(vehicle) then
            settling[vehicle] = nil
        elseif not isElementFrozen(vehicle) and isElementSyncer(vehicle) then
            local x,y,z = getElementPosition(vehicle)
            local vx,vy = getElementVelocity(vehicle)
            if (x-spot.x)^2+(y-spot.y)^2 > 0.04 or vx^2+vy^2 > 0.0004 then
                settling[vehicle] = nil
            elseif z < spot.z-0.45 and getVehicleType(vehicle) ~= "Boat" then
                setElementPosition(vehicle,x,y,spot.z,false)
                settling[vehicle] = nil
            end
        end
    end
end)

addEventHandler("onClientVehicleCollision", root, function(other)
    if isElement(other) and (getElementType(other)=="vehicle" or getElementType(other)=="ped"
        or getElementType(other)=="player") then
        settling[source], settling[other] = nil, nil
    end
end)
