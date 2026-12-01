-- Residential garage doors and account-owned vehicle selection. Legacy hideouts.db is intentionally unused.
local garages,configurations={},{}
local sessions,accounts,dimensions,cooldown={},{},{},{}
local beginExit
local stopping=false
local serial=0
for _,config in ipairs(VCS_GARAGES) do configurations[config.id]=config end

local function notify(player,message) exports.frontend:showTextBox(player,message,4500) end
local function authorized(garage,player)
    return isElement(player) and not isPedDead(player) and garageInWorld(garage.config,player)
        and getResourceState(garage.resource)=="running" and call(garage.resource,garage.handler,player,garage.house)==true
end
local function near(garage,player,distance)
    if not authorized(garage,player) then return false end
    local x,y,z=getElementPosition(player)
    local dx,dy,dz=unpack(garage.config.doorPosition)
    return (x-dx)^2+(y-dy)^2+(z-dz)^2<distance^2
end
local function opening(garage,now)
    local progress=garage.duration>0 and math.min(1,(now-garage.start)/garage.duration) or 1
    return garage.from+(garage.target-garage.from)*progress
end
local function move(garage,target)
    if garage.target==target then return end
    local now=getTickCount()
    garage.from=opening(garage,now)
    garage.target,garage.start=target,now
    -- 50 Hz original timestep: 0.035/0.04 m per tick, half-speed swing motion.
    local speed=(target==1 and 1.75 or 2)*(garage.config.doorKind=="swing" and .5 or 1)
    garage.duration=math.ceil(math.abs(target-garage.from)*garage.config.lift*1000/speed)
    triggerClientEvent(root,"garage:door",resourceRoot,garage.config.id,garage.from,target,garage.duration,0)
end

function isHideOutGarageRegistered(id) return garages[id]~=nil end
function sendHideOutGarageDoors(player)
    local now=getTickCount()
    for id,garage in pairs(garages) do
        local left=math.max(0,garage.start+garage.duration-now)
        triggerClientEvent(player,"garage:door",resourceRoot,id,opening(garage,now),garage.target,left,left>0 and now-garage.start or nil)
    end
end
function registerHideOutGarage(id,house,handler,inside)
    local config=configurations[id]
    if not sourceResource or not config or not config.capacity or not config.door or type(house)~="string" or type(handler)~="string" then return false end
    if garages[id] then return garages[id].resource==sourceResource and garages[id].house==house end
    garages[id]={config=config,house=house,handler=handler,resource=sourceResource,inside=inside,from=0,target=0,start=0,duration=0}
    local marker=exports.marker:createMarker(config.centerX,config.centerY,config.floor-.3,"cylinder",2.4,237,130,180,0)
    exports.marker:setMarkerDimensionIndependent(marker,true)
    garages[id].marker=marker
    garages[id].viewers={}
    addEventHandler("onMarkerHit",marker,function(element,matchingDimension)
        if not matchingDimension then return end
        local player=element
        if getElementType(element)=="vehicle" then player=getVehicleOccupant(element,0) end
        if isElement(player) and getElementType(player)=="player" then enterHideOutGarage(player,id,false) end
    end)
    setElementData(resourceRoot,garageTypeKey(config.kind),true,"broadcast","deny")
    triggerClientEvent(root,"garage:door",resourceRoot,id,0,0,0)
    return true
end


local function currentOwner(player)
    local account=getPlayerAccount(player)
    return account and not isGuestAccount(account) and "account/"..getAccountName(account) or false
end
local function personalRunning()
    local resource=getResourceFromName("personal_vehicle")
    return resource and getResourceState(resource)=="running"
end
local function landing(config)
    local dx,dy=unpack(config.doorPosition)
    local nx,ny=dx-config.centerX,dy-config.centerY
    local length=math.sqrt(nx*nx+ny*ny)
    nx,ny=nx/length,ny/length
    return {dx+nx*7,dy+ny*7,config.floor+.85,math.deg(math.atan2(-nx,ny))}
end
local function finishSession(player,vehicle,interrupted,landed)
    local session=sessions[player]
    if not session then return end
    if not interrupted and not landed and not stopping and not isPedDead(player) then
        beginExit(player)
        return
    end
    sessions[player]=nil
    if isElement(player) and not isPedDead(player) then
        setElementFrozen(player,true)
        if isPedInVehicle(player) and not vehicle then removePedFromVehicle(player) end
    end
    if personalRunning() then
        exports.personal_vehicle:destroyPersonalVehiclePreview(player)
        exports.personal_vehicle:endPersonalVehicleSession(player,session.lock)
    elseif isElement(session.preview) then destroyElement(session.preview) end
    accounts[session.owner],dimensions[session.dimension]=nil,nil
    if isTimer(session.timer) then killTimer(session.timer) end
    if isElement(session.entryVehicle) then setElementFrozen(session.entryVehicle,session.entryFrozen) end
    if interrupted and isElement(session.delivery) and personalRunning() then
        exports.personal_vehicle:despawnPersonalVehicles(player)
    end
    if isElement(player) then
        if not landed and getElementDimension(player)==session.dimension then
            setElementInterior(player,0)
            setElementDimension(player,session.originDimension)
            if not isPedDead(player) then
                local point=landing(session.garage.config)
                setElementPosition(player,unpack(point,1,3))
                setElementRotation(player,0,0,point[4])
            end
        end
        setElementFrozen(player,false)
        triggerClientEvent(player,"garage:sceneFinished",resourceRoot,session.token,interrupted==true)
    end
    cooldown[player]=getTickCount()+3000
end
beginExit=function(player,id)
    local session=sessions[player]
    if not session or session.exiting then return end
    session.exiting={phase="fade",id=id,started=getTickCount()}
    if isTimer(session.timer) then killTimer(session.timer) session.timer=nil end
    setElementFrozen(player,true)
    if isElement(session.preview) then setElementFrozen(session.preview,true) end
    triggerClientEvent(player,"garage:sceneFade",resourceRoot,session.token,"exit")
end
local function allocateDimension()
    local occupied={}
    for _,element in ipairs(getElementsByType("player")) do occupied[getElementDimension(element)]=true end
    for dimension=50000,59999 do
        if not dimensions[dimension] and not occupied[dimension] then dimensions[dimension]=true return dimension end
    end
    return false
end
local function validSession(player,token)
    local session=sessions[player]
    if not session or session.token~=token or (session.owner~=currentOwner(player) and not session.closing) or isPedDead(player) then return false end
    local interior,dimension=2,session.dimension
    if session.entering then interior,dimension=session.originInterior,session.originDimension end
    if session.exiting and session.exiting.phase=="land" then interior,dimension=0,session.originDimension end
    if getElementInterior(player)~=interior or getElementDimension(player)~=dimension then return false end
    return session
end
local function preview(player,session,id)
    if not session.ids[id] then return false end
    setElementFrozen(player,true)
    if isPedInVehicle(player) then removePedFromVehicle(player) end
    local vehicle=exports.personal_vehicle:createPersonalVehiclePreview(player,id,session.dimension)
    if not vehicle then notify(player,"The vehicle model could not be loaded.") return false end
    session.preview,session.selected=vehicle,id
    setElementCollisionsEnabled(vehicle,false)
    warpPedIntoVehicle(player,vehicle,0)
    setElementFrozen(player,false)
    triggerClientEvent(player,"garage:scenePreview",resourceRoot,session.token,id,vehicle)
    return true
end
local function clearExit(config,dimension)
    local point=landing(config)
    for _,kind in ipairs({"vehicle","player","ped"}) do
        for _,element in ipairs(getElementsByType(kind)) do
            if garageInWorld(config,element) and getElementDimension(element)==dimension then
                local x,y,z=getElementPosition(element)
                if math.abs(z-point[3])<5 and (x-point[1])^2+(y-point[2])^2<5^2 then return false end
            end
        end
    end
    return true
end
function enterHideOutGarage(player,id,fromInside)
    local garage=garages[id]
    if not garage or not isElement(player) or isPedDead(player) or getElementData(player,"house:presentation") or sessions[player]
        or not personalRunning() or cooldown[player] and getTickCount()<cooldown[player] then return false end
    local owner=currentOwner(player)
    if not owner then notify(player,"Log in to use your personal vehicles.") return false end
    if accounts[owner] then notify(player,"Your account is already using a garage.") return false end
    if call(garage.resource,garage.handler,player,garage.house)~=true then return false end
    local x,y,z=getElementPosition(player)
    if fromInside then
        if not sourceResource or sourceResource~=garage.resource or not garage.inside then return false end
        local inside=garage.inside
        local point=inside.position
        if getElementInterior(player)~=inside.interior
            or (x-point[1])^2+(y-point[2])^2+(z-point[3])^2>3.5^2 then return false end
    elseif not garageInWorld(garage.config,player) or not garageContainsXY(garage.config,x,y,.05)
        or math.abs(z-garage.config.floor)>4 then return false end
    local vehicle=getPedOccupiedVehicle(player)
    if vehicle and (getVehicleOccupant(vehicle,0)~=player or not exports.personal_vehicle:isPlayerPersonalVehicle(player,vehicle)) then
        cooldown[player]=getTickCount()+3000
        notify(player,"Only your purchased personal vehicles can be returned here.")
        return false
    end
    local active=exports.personal_vehicle:getSpawnedPersonalVehicle(player)
    if isElement(active) then
        for _,occupant in pairs(getVehicleOccupants(active)) do
            if occupant~=player then notify(player,"Your personal vehicle is currently in use.") return false end
        end
    end
    local cars=exports.personal_vehicle:getPlayerPersonalVehicles(player)
    if not cars then notify(player,"Your vehicles could not be loaded.") return false end
    if #cars==0 then notify(player,"You do not own any personal vehicles yet.") cooldown[player]=getTickCount()+3000 return false end
    local dimension=allocateDimension()
    if not dimension then notify(player,"No garage room is available. Try again shortly.") return false end
    local lock=exports.personal_vehicle:beginPersonalVehicleSession(player)
    if not lock then dimensions[dimension]=nil notify(player,"Your account is already using a vehicle service.") return false end
    serial=serial+1
    local session={garage=garage,owner=owner,dimension=dimension,originDimension=getElementDimension(player),
        originInterior=getElementInterior(player),token=serial,lock=lock,ids={},cars=cars,entering=true,started=getTickCount()}
    for _,car in ipairs(cars) do session.ids[car.id]=true end
    sessions[player],accounts[owner]=session,player
    if isElement(vehicle) then
        session.entryVehicle,session.entryFrozen=vehicle,isElementFrozen(vehicle)
        setElementFrozen(vehicle,true)
    end
    setElementFrozen(player,true)
    triggerClientEvent(player,"garage:scenePrepare",resourceRoot,session.token,dimension,cars,exports.personal_vehicle:getGarageScene())
    move(garage,1)
    return true
end

addEvent("garage:sceneReady",true)
addEventHandler("garage:sceneReady",resourceRoot,function(token,ready)
    if not client then return end
    local session=validSession(client,token)
    if not session or session.ready or session.entering or session.exiting then return end
    if ready~=true then finishSession(client) return end
    if isTimer(session.timer) then killTimer(session.timer) end
    session.ready=true
    if not preview(client,session,session.cars[1].id) then finishSession(client) end
end,false)
addEvent("garage:sceneAction",true)
addEventHandler("garage:sceneAction",resourceRoot,function(token,action,id)
    if not client then return end
    local session=validSession(client,token)
    if not session then return end
    if session.exiting or session.entering or session.closing then return end
    if action=="cancel" then finishSession(client) return end
    if not session.ready or type(id)~="number" or not session.ids[id] then return end
    local now=getTickCount()
    if action=="preview" then
        if session.lastPreview and now-session.lastPreview<100 then return end
        session.lastPreview=now
        preview(client,session,id)
    elseif action=="confirm" then
        if session.lastConfirm and now-session.lastConfirm<500 then return end
        session.lastConfirm=now
        local config=session.garage.config
        if not clearExit(config,session.originDimension) then
            notify(client,"The garage exit is blocked. Clear it before collecting your car.")
            triggerClientEvent(client,"garage:sceneRetry",resourceRoot,token)
            return
        end
        beginExit(client,id)
    end
end,false)

addEvent("garage:fadeReady",true)
addEventHandler("garage:fadeReady",resourceRoot,function(token,kind)
    if not client then return end
    local session=validSession(client,token)
    if not session then return end
    if kind=="enter" and session.entering and not session.closing and not session.exiting and getTickCount()-session.started>=300 then
        if not exports.personal_vehicle:despawnPersonalVehicles(client) then finishSession(client) return end
        session.entryVehicle=nil
        session.entering=nil
        local scene=exports.personal_vehicle:getGarageScene()
        setElementInterior(client,scene.interior)
        setElementDimension(client,session.dimension)
        setElementPosition(client,scene.position[1],scene.position[2],scene.position[3]+1)
        setElementFrozen(client,true)
        local player=client
        session.timer=setTimer(function()
            if sessions[player]==session then finishSession(player) end
        end,18000,1)
        triggerClientEvent(client,"garage:sceneLoad",resourceRoot,token)
    elseif kind=="exit" and session.exiting and session.exiting.phase=="fade" and getTickCount()-session.exiting.started>=300 then
        session.entering=nil
        local point=landing(session.garage.config)
        local vehicle
        if session.exiting.id and clearExit(session.garage.config,session.originDimension) then
            vehicle=exports.personal_vehicle:spawnPersonalVehicle(client,session.exiting.id,point[1],point[2],point[3]+1,point[4],0,session.originDimension,false)
            if vehicle then setElementFrozen(vehicle,true) end
            if not vehicle then notify(client,"Your vehicle could not be collected. It remains stored in your garage.") end
        elseif session.exiting.id then
            notify(client,"The garage exit is blocked. Your vehicle remains stored.")
        end
        setElementFrozen(client,true)
        if isPedInVehicle(client) then removePedFromVehicle(client) end
        exports.personal_vehicle:destroyPersonalVehiclePreview(client)
        session.preview=nil
        setElementInterior(client,0)
        setElementDimension(client,session.originDimension)
        setElementPosition(client,point[1],point[2],point[3]+1)
        setElementRotation(client,0,0,point[4])
        if isElement(vehicle) then warpPedIntoVehicle(client,vehicle,0) end
        setElementFrozen(client,true)
        session.delivery=vehicle
        session.exiting.phase,session.exiting.started="land",getTickCount()
        triggerClientEvent(client,"garage:sceneLand",resourceRoot,token,point,vehicle)
    end
end,false)

addEvent("garage:exitReady",true)
addEventHandler("garage:exitReady",resourceRoot,function(token,floor,offset)
    if not client then return end
    local session=validSession(client,token)
    if not session or not session.exiting or session.exiting.phase~="land" then return end
    if type(floor)~="number" or floor~=floor or math.abs(floor-session.garage.config.floor)>4 then return end
    local point=landing(session.garage.config)
    local vehicle=session.delivery
    if isElement(vehicle) then
        if getPedOccupiedVehicle(client)~=vehicle or type(offset)~="number" or offset~=offset or offset<0 or offset>4 then return end
        setElementPosition(vehicle,point[1],point[2],floor+offset)
        setElementVelocity(vehicle,0,0,0)
        setElementFrozen(vehicle,false)
    else
        setElementPosition(client,point[1],point[2],floor+.95)
        setElementVelocity(client,0,0,0)
    end
    finishSession(client,vehicle,false,true)
end,false)

setTimer(function()
    for player,session in pairs(sessions) do
        if not isElement(player) or not validSession(player,session.token) then finishSession(player,false,true)
        elseif session.entering and getTickCount()-session.started>18000 then finishSession(player)
        elseif session.exiting and getTickCount()-session.exiting.started>18000 then
            -- Keep the actor frozen and black until the floor can be retried.
            if session.exiting.phase=="land" then
                notify(player,"Loading the garage exit. Please wait.")
                session.exiting.started=getTickCount()
                triggerClientEvent(player,"garage:sceneLand",resourceRoot,session.token,landing(session.garage.config),session.delivery)
            else finishSession(player,false,true) end
        end
    end
    for _,garage in pairs(garages) do
        local open=false
        for _,session in pairs(sessions) do if session.garage==garage then open=true break end end
        for _,player in ipairs(getElementsByType("player")) do
            local owns=call(garage.resource,garage.handler,player,garage.house)==true
            if garage.viewers[player]~=owns then
                exports.marker:setMarkerVisibleTo(garage.marker,player,owns)
                garage.viewers[player]=owns
            end
            if owns and near(garage,player,12) then open=true end
        end
        local dx,dy,dz=unpack(garage.config.doorPosition)
        for _,kind in ipairs({"player","ped","vehicle"}) do
            for _,element in ipairs(getElementsByType(kind)) do
                if garageInWorld(garage.config,element) then
                    local x,y,z=getElementPosition(element)
                    if (x-dx)^2+(y-dy)^2<5^2 and math.abs(z-dz)<4 then open=true break end
                end
            end
        end
        move(garage,open and 1 or 0)
    end
end,250,0)
for _,event in ipairs({"onPlayerLogin","onPlayerLogout","onPlayerWasted"}) do
    addEventHandler(event,root,function()
        local session=sessions[source]
        local restart=getResourceFromName("wasted")
        if session and isPedDead(source) and restart and getResourceState(restart)=="running" then
            exports.wasted:setPlayerRestartDimension(source,session.originDimension)
        end
        if session and not isPedDead(source) then
            session.closing=true
            if session.exiting then session.exiting.id=nil end
        end
        finishSession(source,false,isPedDead(source))
    end,true,"high+20")
end
addEventHandler("onPlayerQuit",root,function()
    finishSession(source,false,true)
    cooldown[source]=nil
    for _,garage in pairs(garages) do garage.viewers[source]=nil end
end)
addEventHandler("onResourceStop",root,function(resource)
    local name=getResourceName(resource)
    if resource==getThisResource() then stopping=true end
    for player,session in pairs(sessions) do
        if resource==getThisResource() or resource==session.garage.resource or name=="personal_vehicle" or name=="vcs" or name=="frontend" then finishSession(player,false,resource~=getThisResource()) end
    end
    for id,garage in pairs(garages) do
        if garage.resource==resource then
            triggerClientEvent(root,"garage:door",resourceRoot,id,0,0,0)
            if isElement(garage.marker) then destroyElement(garage.marker) end
            garages[id]=nil
        elseif name=="vcs" then garage.from,garage.target,garage.start,garage.duration=0,0,0,0 end
    end
end)

addEvent("traffic:onPlayerBusted",false)
addEventHandler("traffic:onPlayerBusted",root,function() finishSession(source,false,true) end,true,"high+10")
