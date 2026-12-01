-- A viewing room keeps its stable interior ID, with a private multiplayer scope.
local rooms, dimensions = {}, {}
local changing = {}

local function release(player, restore)
    local room = rooms[player]
    if not room then return end
    rooms[player],dimensions[room.dimension] = nil,nil
    if restore and isElement(player) and getElementDimension(player)==room.dimension then
        changing[player] = true
        setElementDimension(player,room.origin)
        changing[player] = nil
    end
end

local function enter(player)
    if rooms[player] or changing[player] or isPedDead(player)
        or getElementInterior(player)~=getInteriorId("VC_STANDING_VICE_POINT") then return end
    local occupied = {}
    for _,element in ipairs(getElementsByType("player")) do occupied[getElementDimension(element)]=true end
    for _,element in ipairs(getElementsByType("vehicle")) do occupied[getElementDimension(element)]=true end
    -- Garages reserve 50000..59999; carshop reserves 60000..64999.
    -- 65533/65534 are also used by the loader to park timed placements.
    for dimension=65000,65532 do
        if not dimensions[dimension] and not occupied[dimension] then
            rooms[player] = {origin=getElementDimension(player),dimension=dimension}
            dimensions[dimension] = true
            changing[player] = true
            setElementDimension(player,dimension)
            changing[player] = nil
            return
        end
    end
    outputDebugString("Standing Vice Point: no private room dimension available",1)
end

addEventHandler("onElementInteriorChange",root,function()
    if getElementType(source)~="player" then return end
    if getElementInterior(source)==getInteriorId("VC_STANDING_VICE_POINT") then enter(source)
    else release(source,true) end
end)
addEventHandler("onPlayerSpawn",root,function() enter(source) end)
addEventHandler("onPlayerWasted",root,function() release(source,true) end,true,"high+100")
addEventHandler("onPlayerQuit",root,function() release(source,false) changing[source]=nil end)
addEventHandler("onElementDimensionChange",root,function()
    if changing[source] then return end
    local room = rooms[source]
    if room and getElementDimension(source)~=room.dimension then release(source,false) end
end)
addEventHandler("onResourceStart",resourceRoot,function()
    for _,player in ipairs(getElementsByType("player")) do enter(player) end
end)
addEventHandler("onResourceStop",resourceRoot,function()
    local players = {}
    for player in pairs(rooms) do players[#players+1]=player end
    for _,player in ipairs(players) do release(player,true) end
end)
