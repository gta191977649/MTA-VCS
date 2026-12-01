local pending,ready={},{}
local serial=0
local defaultSpawn={-711,957,12.4,90}
local initialized="play_vcs:initialized"

local function finish(player,ok)
    local state=pending[player]
    if not state then return end
    pending[player]=nil
    if isTimer(state.timer) then killTimer(state.timer) end
    if not isElement(player) then return end
    if not ok then
        spawnPlayer(player,defaultSpawn[1],defaultSpawn[2],defaultSpawn[3],defaultSpawn[4],getElementModel(player),0,0,getPlayerTeam(player) or nil)
        exports.frontend:showTextBox(player,"Your home could not be loaded. You have been placed at the default location.",5000)
    end
    setElementFrozen(player,false)
    setCameraTarget(player,player)
    fadeCamera(player,true,0.5)
    setElementData(player,initialized,true,"local","deny")
    triggerClientEvent(player,"play_vcs:finished",resourceRoot,state.serial)
    triggerEvent("onPlayerSafeHouseSpawn",player,state.house,ok)
end

local function spawn(player,id,point,interior,dimension)
    if not ready[player] or pending[player] or not isElement(player) then return false end
    serial=serial+1
    fadeCamera(player,false,0)
    local skin=getElementData(player,initialized,false) and getElementModel(player) or 0
    if not spawnPlayer(player,point[1],point[2],point[3],point[4],skin,interior,dimension) then
        fadeCamera(player,true)
        return false
    end
    setElementFrozen(player,true)
    setCameraTarget(player,player)
    pending[player]={serial=serial,house=id}
    pending[player].timer=setTimer(function() finish(player,false) end,20000,1)
    triggerClientEvent(player,"play_vcs:prepare",resourceRoot,serial,point,interior,dimension)
    return true
end

function spawnPlayerAtSafeHouse(player,id,point,interior,dimension)
    if not sourceResource or getResourceName(sourceResource)~="house" then return false end
    return spawn(player,id,point,interior,dimension)
end

local function begin(player)
    if not isElement(player) or not ready[player] then return end
    if pending[player] then
        local state=pending[player]
        if isTimer(state.timer) then killTimer(state.timer) end
        pending[player]=nil
        triggerClientEvent(player,"play_vcs:finished",resourceRoot,state.serial)
    end
    exports.personal_vehicle:loadPersonalVehicle(player)
    exports.house:loadPlayerSafeHouse(player)
    if not exports.house:checkAndSpawnPlayerInsideHouse(player) then spawn(player,false,defaultSpawn,0,getElementDimension(player)) end
end

addEvent("onPlayerSafeHouseSpawn",false)
addEvent("play_vcs:ready",true)
addEventHandler("play_vcs:ready",resourceRoot,function()
    if not client or ready[client] then return end
    ready[client]=true
    if not getElementData(client,initialized,false) then begin(client) end
end,false)
addEvent("play_vcs:landed",true)
addEventHandler("play_vcs:landed",resourceRoot,function(token,ok)
    if not client or type(ok)~="boolean" then return end
    local state=pending[client]
    if state and token==state.serial then finish(client,ok) end
end,false)
for _,event in ipairs({"onPlayerLogin","onPlayerLogout"}) do
    addEventHandler(event,root,function()
        local player=source
        setTimer(function() begin(player) end,100,1)
    end)
end
addEventHandler("onPlayerWasted",root,function()
    local state=pending[source]
    if state then
        if isTimer(state.timer) then killTimer(state.timer) end
        pending[source]=nil
        setElementFrozen(source,false)
        triggerClientEvent(source,"play_vcs:finished",resourceRoot,state.serial)
    end
end)
addEventHandler("onPlayerQuit",root,function()
    local state=pending[source]
    if state and isTimer(state.timer) then killTimer(state.timer) end
    pending[source],ready[source]=nil,nil
end)
addEventHandler("onResourceStart",resourceRoot,function() setGameType("Vice City Stories") end)
addEventHandler("onResourceStop",resourceRoot,function()
    for player,state in pairs(pending) do
        if isTimer(state.timer) then killTimer(state.timer) end
        if isElement(player) then setElementFrozen(player,false) fadeCamera(player,true) setCameraTarget(player,player) end
    end
end)
