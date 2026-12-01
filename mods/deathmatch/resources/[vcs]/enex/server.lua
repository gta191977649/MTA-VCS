addEventHandler("onResourceStart", resourceRoot, function()
    -- The mall's PS2 interior is below SA's underworld warp threshold.
    if isWorldSpecialPropertyEnabled("underworldwarp")
        and not setWorldSpecialPropertyEnabled("underworldwarp", false) then
        outputDebugString("ENEX: could not disable underworld warp for below-map interiors.", 1)
    end
end)

-- ENEX previews destination collision on the client. Authorize at the source
-- door, then publish the successful landing's world to server-side resources.
local routes
local pending={}
local stadiumDay, previousHour

local function updateStadiumDay()
    local hour = getTime()
    if not stadiumDay then
        stadiumDay = tonumber(getElementData(root, "enex:lastStadiumDay")) or 0
        previousHour = tonumber(getElementData(root, "enex:lastStadiumHour"))
    end
    if previousHour and previousHour >= 18 and hour < 6 then stadiumDay = (stadiumDay + 1) % 3 end
    if hour ~= previousHour then
        previousHour = hour
        setElementData(root, "enex:lastStadiumHour", hour, "local", "deny")
        setElementData(root, "enex:lastStadiumDay", stadiumDay, "local", "deny")
    end
    if getElementData(resourceRoot, "enex:stadiumDay") ~= stadiumDay then
        setElementData(resourceRoot, "enex:stadiumDay", stadiumDay, "broadcast", "deny")
    end
end

addEventHandler("onResourceStart", resourceRoot, function()
    updateStadiumDay()
    setTimer(updateStadiumDay, 1000, 0)
end)

local attributes = {"x", "y", "z", "width", "depth", "dimension", "interior", "spawnX", "spawnY", "floorZ", "heading"}

local function readPassageRoutes(catalog, path)
    -- This copy of vcs/portals.xml is packaged with enex so authorization
    -- also works when the running map resource cannot reload.
    local document = xmlLoadFile(path, true)
    if not document then
        outputDebugString("ENEX: could not read " .. path, 1)
        return
    end

    for _, pair in ipairs(xmlNodeGetChildren(document)) do
        local id = xmlNodeGetAttribute(pair, "id")
        local nodes = xmlNodeGetChildren(pair)
        if id and #nodes == 2 then
            local endpoints = {}
            for i, node in ipairs(nodes) do
                local endpoint = {}
                for _, key in ipairs(attributes) do
                    endpoint[key] = tonumber(xmlNodeGetAttribute(node, key))
                end
                endpoints[i] = endpoint
            end
            catalog[id] = endpoints
        end
    end
    xmlUnloadFile(document)
    return catalog
end

local function loadPassageRoutes()
    local catalog = readPassageRoutes({}, "passage_routes.xml")
    if not catalog then return end
    local map = getResourceFromName("vcs")
    if map and getResourceState(map) == "running" then
        local imported = exports.vcs:getInteriorPassages()
        for id, pair in pairs(imported or {}) do
            for i = 1, 2 do
                for _, key in ipairs(attributes) do pair[i][key] = tonumber(pair[i][key]) end
            end
            catalog[id] = pair
        end
    end
    for _,pair in pairs(catalog) do
        for i=1,2 do
            pair[i].interior=assert(exports.vcs:resolveInteriorScope(pair[i].interior,pair[i].dimension),"Unknown portal scene")
        end
    end
    return catalog
end

addEventHandler("onResourceStart", root, function(resource)
    if getResourceName(resource) == "vcs" then routes = nil end
end)

addEvent("enex:requestPassage",true)
addEventHandler("enex:requestPassage",resourceRoot,function(id,entering,serial)
    if not client or type(id)~="string" or type(entering)~="boolean" or type(serial)~="number" then return end
    local map=getResourceFromName("vcs")
    if not map or getResourceState(map)~="running" then return end
    if not routes then
        routes=loadPassageRoutes()
        if not routes then return end
    end
    local pair=routes[id]
    if not pair or isPedDead(client) or getElementData(client,"house:presentation") then return end
    if entering and pair.stadiumDay and pair.stadiumDay ~= stadiumDay then return end
    local homes={ARMYH="barracks",SFDOCK="bayshore",COMPO="compound",SAFE_BEACH="clymenus",SAFE_BEACH_ROOF="clymenus",VC_HOTEL="ocean_view",VC_HOTELSUITE="ocean_view",VC_STANDING_VICE_POINT="standing_vice_point"}
    local home=homes[id]
    local homeResource=getResourceFromName("house")
    if entering and home and (not homeResource or getResourceState(homeResource)~="running"
        or not call(homeResource,"isPlayerSafeHouseOwner",client,home)) then return end
    local door=pair[entering and 1 or 2]
    local x,y,z=getElementPosition(client)
    if door.interior~=getElementInterior(client)
        or math.abs(z-door.z)>4 or (x-door.x)^2+(y-door.y)^2>(math.max(door.width,door.depth)+3)^2 then return end
    local vehicle = getPedOccupiedVehicle(client)
    if vehicle then
        if id ~= "VC_TOWER" or getVehicleType(vehicle) ~= "Bike"
            or getVehicleController(vehicle) ~= client then return end
        local target = pair[entering and 2 or 1]
        setElementVelocity(vehicle, 0, 0, 0)
        setElementAngularVelocity(vehicle, 0, 0, 0)
        setElementRotation(vehicle, 0, 0, target.heading)
        setElementPosition(vehicle, target.spawnX, target.spawnY, target.floorZ + 0.8)
        triggerClientEvent(client, "enex:bikeLanded", resourceRoot, serial)
        return
    end
    pending[client]={serial=serial,target=pair[entering and 2 or 1],dimension=getElementDimension(client),started=getTickCount()}
    triggerClientEvent(client,"enex:passageReady",resourceRoot,serial)
end,false)

addEvent("enex:landed",true)
addEventHandler("enex:landed",resourceRoot,function(serial,x,y,z)
    local pass=pending[client]
    if not pass or pass.serial~=serial then return end
    pending[client]=nil
    if getElementDimension(client)~=pass.dimension or (getTickCount()-pass.started)%4294967296>15000 or isPedDead(client) or isPedInVehicle(client) then return end
    local target=pass.target
    if type(x)~="number" or type(y)~="number" or type(z)~="number"
        or not ((x-target.spawnX)^2+(y-target.spawnY)^2<=0.5^2 and math.abs(z-target.floorZ-0.85)<=0.65) then return end
    setElementInterior(client,target.interior)
    setElementPosition(client,x,y,z)
end,false)
addEventHandler("onPlayerQuit",root,function() pending[source]=nil end)
addEventHandler("onPlayerWasted",root,function() pending[source]=nil end)

addEventHandler("onResourceStop",root,function(stopped)
    if getResourceName(stopped)=="vcs" then
        pending={}
        routes=nil
    end
end)
