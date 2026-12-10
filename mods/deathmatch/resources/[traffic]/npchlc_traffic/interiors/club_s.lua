local rooms = {}
local actors = {}
local guards = setmetatable({}, {__mode="k"})
local mallGuards = {
    {99,382,1246.2,-200.866,180,guard=true},
    {100,446.5,1007.1,-200.866,0,guard=true},
    {99,467.5,1125.5,-200.866,90,guard=true},
    {100,360.7,1122.8,-200.866,270,guard=true}
}

function ClubPopulation.armGuard(ped, brain)
    if not PedWeapons.giveServiceFirearm(ped, 22, 25001, true) then return end
    brain.tasks.originalWeapon, brain.tasks.hostWeapon = 19, 22
    guards[ped] = true
end

function ClubPopulation.reportMallCrime(player)
    local room = rooms[getElementInterior(player).."/"..getElementDimension(player)]
    if room and room.cast == mallGuards and getPlayerWantedLevel(player) == 0 then
        exports.wanted:raisePlayerWanted(player, 1, "mallCrime")
    end
end

function ClubPopulation.reportAssault(victim, attacker, weapon)
    if not isElement(attacker) or getElementType(attacker) ~= "player" or attacker == victim then return end
    local interior, dimension = getElementInterior(victim), getElementDimension(victim)
    if interior ~= getElementInterior(attacker) or dimension ~= getElementDimension(attacker) then return end
    local room = rooms[interior.."/"..dimension]
    if not room then return end
    ClubPopulation.reportMallCrime(attacker)
    for ped in pairs(guards) do
        if isElement(ped) and not isPedDead(ped) and getElementInterior(ped)==interior and getElementDimension(ped)==dimension then
            local brain = PedAI.brain(ped)
            if brain and brain:react("guard", attacker, weapon or 0, "fight", "run", 0) then
                PedSpecial.interrupt(ped)
            end
        end
    end
end

addEventHandler("onPlayerDamage", root, function(attacker, weapon)
    ClubPopulation.reportAssault(source, attacker, weapon)
end)

-- A lethal first hit can reach the death event before the traffic damage report.
local function onDeath(_, attacker, weapon)
    ClubPopulation.reportAssault(source, attacker, weapon)
end
addEventHandler("onPlayerWasted", root, onDeath)
addEventHandler("onPedWasted", root, onDeath)

local function spawnActor(room, slot, def)
    local model = TrafficAmbient.getPedestrianModel(def[1])
    if not model then return end
    local ped = createPed(model, def[2], def[3], def[4] + 1, def[5])
    if not ped then return end
    setElementInterior(ped, room.interior)
    setElementDimension(ped, room.dimension)
    if not exports.npc_hlc:enableHLCForNPC(ped, "walk") then
        destroyElement(ped)
        return
    end
    TrafficModelBindings.tag(ped, def[1], false)
    TrafficVisibility.track(ped, "pedestrian")
    local brain = PedAI.attach(ped, def[1])
    if def.guard then ClubPopulation.armGuard(ped, brain) end
    actors[ped] = true
    room.peds[slot] = ped
    if def[6] then setElementData(ped, "npchlc_traffic:clubDance", slot, "broadcast", "deny") end
end

local function updateActor(ped, def, slot)
    if isPedDead(ped) then return end
    PedAI.sampleHealth(ped)
    local brain = PedAI.brain(ped)
    local busy = PedAI.busy(ped) or brain.wait or brain.scriptOwner
    if def[6] then
        local x,y,z = getElementPosition(ped)
        local atStage = (x-def[2])^2 + (y-def[3])^2 < 0.64 and math.abs(z-def[4]-1) < 1.5
        local dance = not busy and atStage and slot or false
        if getElementData(ped, "npchlc_traffic:clubDance", false) ~= dance then
            setElementData(ped, "npchlc_traffic:clubDance", dance, "broadcast", "deny")
        end
    end
    -- Club interiors have local collision geometry and no street path nodes.
    if busy then PedAI.update(ped, nil) end
end

local function closeRoom(id, room)
    rooms[id] = nil
    for _,ped in pairs(room.peds) do
        if isElement(ped) then destroyElement(ped) end
    end
end

setTimer(function()
    local map = getResourceFromName("vcs")
    if not map or getResourceState(map) ~= "running" then return end
    local mallInterior = exports.vcs:getInteriorId("MALL1")
    local occupied = {}
    for _,player in ipairs(getElementsByType("player")) do
        local interior, dimension = getElementInterior(player), getElementDimension(player)
        local id = interior.."/"..dimension
        occupied[id] = true
        if interior == mallInterior and not rooms[id] then
            rooms[id] = {cast=mallGuards, interior=interior, dimension=dimension, peds={}}
        end
    end
    for id,room in pairs(rooms) do
        if not occupied[id] then
            closeRoom(id, room)
        elseif PedAI.graph then
            for slot,def in ipairs(room.cast) do
                local ped = room.peds[slot]
                if ped == nil then
                    spawnActor(room, slot, def)
                elseif isElement(ped) then
                    updateActor(ped, def, slot)
                end
            end
        end
    end
end, 250, 0)

addEventHandler("onPedDamage", resourceRoot, function(loss)
    if actors[source] then PedAI.damaged(source, loss) end
end)
addEventHandler("onElementDestroy", resourceRoot, function() actors[source], guards[source] = nil, nil end)
addEventHandler("onResourceStop", root, function(resource)
    if getResourceName(resource) == "vcs" then
        for id,room in pairs(rooms) do closeRoom(id, room) end
    end
end)

addEvent("npchlc_traffic:requestClubClock", true)
addEventHandler("npchlc_traffic:requestClubClock", resourceRoot, function()
    if source ~= resourceRoot or not client then return end
    local map = getResourceFromName("vcs")
    if not map or getResourceState(map) ~= "running" then return end
    local interior,dimension = getElementInterior(client),getElementDimension(client)
    for key,club in pairs(ClubPopulation.rooms) do
        if interior == exports.vcs:resolveInteriorScope(1,key) then
            local id = interior.."/"..dimension
            rooms[id] = rooms[id] or {cast=club.cast, interior=interior, dimension=dimension, peds={}}
            triggerClientEvent(client,"npchlc_traffic:clubClock",resourceRoot,getTickCount()%4294967296,key,dimension)
            return
        end
    end
end)
