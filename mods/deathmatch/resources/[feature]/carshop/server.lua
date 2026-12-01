-- CShopping owns temporary showroom/test-drive sessions; CStoredCar owns purchases.
local sessions,dimensions={},{}
local trialVehicles=setmetatable({},{__mode="k"})
local results={}
local serial=0
local entrance
local stopping=false
addEventHandler("onResourceStart",resourceRoot,function()
    entrance=exports.marker:createMarker(CarShop.entrance[1],CarShop.entrance[2],CarShop.entrance[3]-.9,"cylinder",1.4)
    exports.marker:setMarkerDimensionIndependent(entrance,true)
    exports.marker:setMarkerBlipVisible(entrance,true,255)
    local blip=exports.marker:getMarkerBlip(entrance)
    if isElement(blip) then
        setBlipIcon(blip,55)
        setBlipVisibleDistance(blip,350)
        setElementData(blip,"mradar:shortRange",true,"broadcast","deny")
        setElementData(blip,"mradar:saIcon","radar_impound",true)
    end
end,false)
local function notify(player,text) exports.frontend:showTextBox(player,text,4500) end
local function send(player,event,...) triggerClientEvent(player,"carshop:"..event,resourceRoot,...) end
local function running(name)
    local resource=getResourceFromName(name)
    return resource and getResourceState(resource)=="running"
end
local function account(player)
    local a=getPlayerAccount(player)
    return a and not isGuestAccount(a) and getAccountName(a) or false
end
local function clearObjective(s)
    if isElement(s.objective) then destroyElement(s.objective) end
    s.objective=nil
end
local function destroyTemporary(s)
    clearObjective(s)
    local vehicle=s.vehicle s.vehicle=nil
    if vehicle then trialVehicles[vehicle]=nil end
    if isElement(vehicle) then
        for _,ped in pairs(getVehicleOccupants(vehicle)) do removePedFromVehicle(ped) end
        destroyElement(vehicle)
    end
end
local function finish(player,interrupted,delivered)
    local s=sessions[player]
    if not s then return end
    sessions[player]=nil dimensions[s.dimension]=nil
    destroyTemporary(s)
    if isElement(s.marker) then destroyElement(s.marker) end
    if running("personal_vehicle") then
        exports.personal_vehicle:endPersonalVehicleSession(player,s.lock)
        if s.delivery and not delivered then exports.personal_vehicle:despawnPersonalVehicles(player) end
    end
    if isElement(player) then
        setElementDimension(player,s.originDimension) setElementInterior(player,0)
        setElementFrozen(player,false)
        if not interrupted and not isPedDead(player) then
            if not delivered then
                if isPedInVehicle(player) then removePedFromVehicle(player) end
                setElementPosition(player,unpack(s.position))
                setElementRotation(player,0,0,s.heading)
            end
            setCameraTarget(player,player) fadeCamera(player,true,.3)
        end
        if not stopping then send(player,"finished",s.token,interrupted==true) end
    end
end
local function dimension()
    local occupied={}
    for _,kind in ipairs({"player","vehicle"}) do
        for _,element in ipairs(getElementsByType(kind)) do occupied[getElementDimension(element)]=true end
    end
    for d=60000,64999 do if not dimensions[d] and not occupied[d] then dimensions[d]=true return d end end
end
local function temporary(player,s,point,trial)
    destroyTemporary(s)
    local v=exports.vcs_vehicle:createVcsVehicle(s.model,point[1],point[2],point[3]+1.5,0,0,point[4])
    if not v then return false end
    s.vehicle=v
    setElementInterior(v,0) setElementDimension(v,s.dimension)
    setVehicleColor(v,unpack(ShopOffers[s.model].color))
    setElementFrozen(v,true) setVehicleDamageProof(v,not trial)
    setVehicleEngineState(v,false) setVehicleLocked(v,not trial)
    setElementCollisionsEnabled(v,trial==true)
    setElementData(v,"carshop:temporary",player,"broadcast","deny")
    return v
end
local function preview(player,s,model)
    if not ShopOffers[model] then return false end
    s.model,s.phase,s.started=model,"loading",getTickCount()
    setElementFrozen(player,true)
    local p=CarShop.returnPoint
    if isPedInVehicle(player) then removePedFromVehicle(player) end
    setElementPosition(player,p[1],p[2],p[3])
    if isElement(s.marker) then destroyElement(s.marker) s.marker=nil end
    s.leave=nil
    local v=temporary(player,s,CarShop.display,false)
    if not v then notify(player,"This vehicle could not be loaded.") finish(player) return false end
    send(player,"preview",s.token,model,v)
    return true
end
local function returnFromTrial(player,s)
    if s.phase~="trial" then return end
    s.phase,s.started="returnfade",getTickCount()
    clearObjective(s)
    if isElement(s.vehicle) then setElementFrozen(s.vehicle,true) end
    setElementFrozen(player,true)
    send(player,"fade",s.token,"return")
end
local function publishResult(player,row)
    if not isElement(player) or results[player]~=row or account(player)~=row.account or isPedDead(player) then return end
    results[player]=nil
    send(player,"result",row.charge,row.required)
end
local function settleWreck(player,s)
    if s.wrecked or not isElement(player) or account(player)~=s.account then return end
    s.wrecked=true
    local required=math.max(100,math.floor(ShopOffers[s.model].price*.1))
    local charge=math.min(required,math.max(0,getPlayerMoney(player)))
    if charge>0 and not takePlayerMoney(player,charge) then charge=0 end
    results[player]={account=s.account,charge=charge,required=required}
end
local function failTrial(player,s)
    if s.phase~="trial" and s.phase~="deathpending" then return end
    settleWreck(player,s)
    if isPedDead(player) then
        if s.phase=="trial" and running("wasted") then exports.wasted:setPlayerRestartDimension(player,s.originDimension) end
        finish(player,true)
        return
    end
    s.phase,s.started="failurefade",getTickCount()
    destroyTemporary(s)
    if isElement(s.marker) then destroyElement(s.marker) s.marker=nil end
    setElementFrozen(player,true)
    send(player,"fade",s.token,"failure")
end
addEventHandler("onVehicleExplode",root,function()
    local entry=trialVehicles[source]
    if entry and sessions[entry.player]==entry.session then failTrial(entry.player,entry.session) end
end,true,"high+30")
addEventHandler("onPlayerSpawn",root,function()
    local row=results[source]
    if not row then return end
    row.spawn=(row.spawn or 0)+1
    local generation,player=row.spawn,source
    setTimer(function() if results[player]==row and row.spawn==generation then publishResult(player,row) end end,3500,1)
end)
local function nearEntrance(player)
    local x,y,z=getElementPosition(player) local p=CarShop.entrance
    return getElementInterior(player)==0 and (x-p[1])^2+(y-p[2])^2+(z-p[3])^2<3.5^2
end
local function enter(player)
    if sessions[player] or not nearEntrance(player) or isPedDead(player) or isPedInVehicle(player) or isElementFrozen(player) then return end
    if not account(player) then notify(player,"Log in to purchase or test drive vehicles.") return end
    if getPlayerWantedLevel(player)>0 then notify(player,"Lose your wanted level before visiting Sunshine Autos.") return end
    local cars=exports.personal_vehicle:getPlayerPersonalVehicles(player)
    if not cars then notify(player,"Your personal vehicles could not be loaded.") return end
    local d=dimension()
    if not d then notify(player,"The showroom is busy. Try again shortly.") return end
    local lock=exports.personal_vehicle:beginPersonalVehicleSession(player)
    if not lock then dimensions[d]=nil notify(player,"Your account is already using a vehicle service.") return end
    serial=serial+1
    local _,_,heading=getElementRotation(player)
    local s={token=serial,lock=lock,account=account(player),dimension=d,originDimension=getElementDimension(player),position={getElementPosition(player)},heading=heading,phase="loading"}
    sessions[player]=s
    fadeCamera(player,false,.15) setElementFrozen(player,true) setElementDimension(player,d)
    send(player,"opened",s.token,d,cars)
    preview(player,s,201)
end
local function clearDelivery(player,ignore)
    local namespace=sessions[player] and sessions[player].originDimension or getElementDimension(player)
    local p=CarShop.delivery
    for _,kind in ipairs({"player","ped","vehicle"}) do
        for _,element in ipairs(getElementsByType(kind)) do
            if element~=player and element~=ignore and getElementDimension(element)==namespace and getElementInterior(element)==0 then
                local x,y,z=getElementPosition(element)
                if (x-p[1])^2+(y-p[2])^2<9^2 and math.abs(z-p[3])<5 then return false end
            end
        end
    end
    return true
end
local errors={owned="You already own this vehicle.",funds="You do not have enough money.",database="The purchase could not be saved. Your money has been returned.",invalid="This purchase is no longer available."}
addEvent("carshop:request",true)
addEventHandler("carshop:request",resourceRoot,function(action,token,model)
    if not client or type(action)~="string" then return end
    if action=="open" then enter(client) return end
    local s=sessions[client]
    if not s or token~=s.token or s.account~=account(client) or isPedDead(client) then return end
    if action=="cancel" then finish(client) return end
    if getElementInterior(client)~=0 or getElementDimension(client)~=(s.phase=="deliveryload" and s.originDimension or s.dimension) then return end
    if action=="preview" and s.phase=="browse" and ShopOffers[model] then
        if s.lastPreview and getTickCount()-s.lastPreview<100 then send(client,"retry",s.token) return end
        s.lastPreview=getTickCount() preview(client,s,model)
    elseif action=="trial" and s.phase=="browse" then
        s.phase,s.started="trialfade",getTickCount()
        send(client,"fade",s.token,"trial")
    elseif action=="buy" and s.phase=="browse" and s.model==model then
        local offer=ShopOffers[s.model]
        local id,reason=exports.personal_vehicle:purchasePersonalVehicle(client,s.model,offer.price,{color=offer.color},s.lock)
        if not id then notify(client,errors[reason] or errors.invalid) send(client,"purchaseFailed",s.token,errors[reason] or errors.invalid) return end
        s.bought=id
        notify(client,"Vehicle purchased. It is now available in your garage.")
        send(client,"purchased",s.token,id,s.model)
    elseif action=="deliver" and s.phase=="browse" and s.bought then
        if not clearDelivery(client) then notify(client,"The delivery bay is blocked. Your vehicle is safely stored in your garage.") return end
        local old=exports.personal_vehicle:getSpawnedPersonalVehicle(client)
        if isElement(old) then
            for _,ped in pairs(getVehicleOccupants(old)) do
                if ped~=client then notify(client,"Your current personal vehicle is in use. Collect your new vehicle later.") return end
            end
        end
        local p=CarShop.delivery
        local v=exports.personal_vehicle:spawnPersonalVehicle(client,s.bought,p[1],p[2],p[3]+1.5,p[4],0,s.originDimension,false)
        if not v then notify(client,"Delivery is unavailable. Your purchase is safely stored in your garage.") return end
        s.delivery=v s.phase="deliveryload" s.started=getTickCount()
        destroyTemporary(s) setElementFrozen(v,true) setVehicleLocked(v,true)
        setElementDimension(client,s.originDimension) setElementPosition(client,unpack(s.position))
        send(client,"deliveryPrepare",s.token,v)
    elseif action=="return" and s.phase=="trial" then returnFromTrial(client,s) end
end,false)
addEvent("carshop:fadeReady",true)
addEventHandler("carshop:fadeReady",resourceRoot,function(token,kind)
    local s=client and sessions[client]
    if not s or token~=s.token or s.account~=account(client) or isPedDead(client)
        or getElementInterior(client)~=0 or getElementDimension(client)~=s.dimension or getTickCount()-s.started<300 then return end
    if kind=="trial" and s.phase=="trialfade" then
        s.phase,s.started="trialload",getTickCount()
        local v=temporary(client,s,CarShop.delivery,true)
        if not v then notify(client,"The test vehicle could not be created.") preview(client,s,s.model) return end
        send(client,"trialPrepare",s.token,v)
    elseif kind=="return" and s.phase=="returnfade" then preview(client,s,s.model)
    elseif kind=="failure" and s.phase=="failurefade" then
        local row=results[client]
        local player=client
        finish(player)
        if row then setTimer(function() publishResult(player,row) end,350,1) end
    end
end,false)
addEvent("carshop:ready",true)
addEventHandler("carshop:ready",resourceRoot,function(token,vehicle,z,valid)
    local s=client and sessions[client]
    if not s or token~=s.token or s.account~=account(client) or isPedDead(client) then return end
    local delivering=s.phase=="deliveryload"
    if s.phase~="loading" and s.phase~="trialload" and not delivering then return end
    if vehicle~=(delivering and s.delivery or s.vehicle) or not isElement(vehicle) then return end
    local p=s.phase=="loading" and CarShop.display or CarShop.delivery
    if valid~=true or type(z)~="number" or z~=z or math.abs(z-p[3])>5 then notify(client,"The scene could not be loaded. Your owned vehicles are safe.") finish(client) return end
    setElementPosition(vehicle,p[1],p[2],z)
    if delivering then
        if not clearDelivery(client,vehicle) then notify(client,"The delivery bay became blocked. Your vehicle remains in your garage.") finish(client) return end
        -- The new delivery vehicle itself is excluded from the bay test below.
        setVehicleLocked(vehicle,false)
        if not warpPedIntoVehicle(client,vehicle,0) then finish(client) return end
        setElementFrozen(vehicle,false) finish(client,false,true)
    elseif s.phase=="trialload" then
        s.phase,s.deadline="trial",getTickCount()+CarShop.duration*1000
        trialVehicles[vehicle]={player=client,session=s}
        if not warpPedIntoVehicle(client,vehicle,0) then finish(client) return end
        setVehicleEngineState(vehicle,true) setElementFrozen(vehicle,false) setElementFrozen(client,false)
        local e=CarShop.entrance
        s.marker=exports.marker:createMarker(e[1],e[2],e[3]-.8,"cylinder",3,237,130,180,180,client)
        setElementDimension(s.marker,s.dimension)
        send(client,"trialStarted",s.token,CarShop.duration)
    else
        s.phase="browse" send(client,"previewReady",s.token,s.model,vehicle)
    end
end,false)
addEventHandler("onMarkerHit",resourceRoot,function(player,matching)
    local s=sessions[player]
    if matching and s and s.marker==source and s.phase=="trial" and getPedOccupiedVehicle(player)==s.vehicle then returnFromTrial(player,s) end
end)
setTimer(function()
    local now=getTickCount()
    for player,s in pairs(sessions) do
        if not isElement(player) or s.account~=account(player) then finish(player,true)
        elseif isPedDead(player) then
            if s.phase~="deathpending" then finish(player,true) end
        elseif getElementDimension(player)~=(s.phase=="deliveryload" and s.originDimension or s.dimension) or getElementInterior(player)~=0 or getPlayerWantedLevel(player)>0 then finish(player)
        elseif s.phase=="trial" then
            local vehicle=s.vehicle
            if isElement(vehicle) and isVehicleBlown(vehicle) then failTrial(player,s)
            elseif not isElement(vehicle) or isElementInWater(vehicle) then returnFromTrial(player,s)
            elseif now>=s.deadline then returnFromTrial(player,s)
            else
                if getPedOccupiedVehicle(player)==vehicle then
                    s.leave=nil clearObjective(s)
                else
                    s.leave=s.leave or now+10000
                    if not isElement(s.objective) then
                        local x,y,z=getElementPosition(vehicle)
                        s.objective=exports.marker:createMarker(x,y,z+1,"arrow",1.5,0,0,255,255,player)
                        setElementDimension(s.objective,s.dimension)
                        attachElements(s.objective,vehicle,0,0,1)
                        exports.marker:setMarkerBlipVisible(s.objective,true,255)
                    end
                end
                if s.leave and now>=s.leave then returnFromTrial(player,s)
                else send(player,"time",s.token,math.max(0,math.ceil((s.deadline-now)/1000)),s.leave and math.max(0,math.ceil((s.leave-now)/1000)) or false) end
            end
        elseif s.phase~="browse" and now-s.started>18000 then notify(player,"The scene timed out. Please try again.") finish(player) end
    end
end,250,0)
addEventHandler("onPlayerWasted",root,function()
    local player,s=source,sessions[source]
    if not s then return end
    if running("wasted") then exports.wasted:setPlayerRestartDimension(player,s.originDimension) end
    if s.phase=="trial" or s.phase=="deathpending" then
        s.phase="deathpending"
        clearObjective(s)
        if isElement(s.marker) then destroyElement(s.marker) s.marker=nil end
        send(player,"finished",s.token,true)
        local vehicle=s.vehicle
        -- Keep the association until the explosion/death callback chain completes.
        setTimer(function()
            if sessions[player]~=s then return end
            if isElement(vehicle) and isVehicleBlown(vehicle) then settleWreck(player,s) end
            finish(player,true)
        end,50,1)
    else finish(player,true) end
end,true,"high+30")
addEvent("traffic:onPlayerBusted",false)
addEventHandler("traffic:onPlayerBusted",root,function() finish(source,true) end,true,"high+20")
for _,event in ipairs({"onPlayerLogout","onPlayerQuit"}) do
    addEventHandler(event,root,function() results[source]=nil finish(source,isPedDead(source)) end,true,"high+20")
end
addEventHandler("onResourceStop",root,function(resource)
    local name=getResourceName(resource)
    if resource==getThisResource() then stopping=true end
    if resource==getThisResource() or name=="frontend" or name=="personal_vehicle" or name=="eagleLoader" or name=="vcs" or name=="vcs_vehicle" then
        for player in pairs(sessions) do finish(player,isPedDead(player)) end
    end
end)
