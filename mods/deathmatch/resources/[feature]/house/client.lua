local owned, selected, objects = {}, false, {}
local currentBuy,lastPurchase,exitMenu,exitRequest
local pickups,lastHit,inside={},{},{}

local function rebuild()
    for _,element in ipairs(objects) do if isElement(element) then destroyElement(element) end end
    objects={}
    currentBuy=nil
    pickups,inside={},{}
    for _,id in ipairs(HouseOrder) do
        local house=Houses[id]
        -- SA property pickups: green house for sale, blue house when owned.
        local pickup=createPickup(house.buy[1],house.buy[2],house.buy[3],3,owned[id] and 1272 or 1273,0)
        objects[#objects+1]=pickup
        setElementDimension(pickup,getElementDimension(localPlayer))
        pickups[pickup]={id=id,action="buy"}
        local blip=createBlip(house.buy[1],house.buy[2],house.buy[3],owned[id] and 35 or 31,2,255,255,255,255,0,500)
        setElementData(blip,"mradar:dimensionIndependent",true,false)
        setElementData(blip,"mradar:saIcon",owned[id] and "radar_saveGame" or "radar_propertyG",false)
        objects[#objects+1]=blip
        if owned[id] then
            local save=createPickup(house.save[1],house.save[2],house.save[3],3,1277,0)
            setElementInterior(save,house.interior)
            setElementDimension(save,getElementDimension(localPlayer))
            objects[#objects+1]=save
            pickups[save]={id=id,action="save"}
        end
    end
end

local function showPurchase(id)
    if owned[id] then return end
    if not getElementData(localPlayer,"house:loggedIn",false) then
        exports.frontend:showTextBox("Log in to buy or save a property.",4000)
        return
    end
    exports.frontend:showTextBox(Houses[id].name.." costs $"..Houses[id].price..". Press E to purchase this property.",0)
end
local function purchase()
    local id=currentBuy
    if getElementData(localPlayer,"house:presentation") then return end
    if not id or owned[id] or isPedDead(localPlayer) or isPedInVehicle(localPlayer)
        or exports.frontend:isMenuVisible() then return end
    local x,y,z=getElementPosition(localPlayer)
    local point=Houses[id].buy
    if getElementInterior(localPlayer)~=0
        or (x-point[1])^2+(y-point[2])^2+(z-point[3])^2>2.5^2 then return end
    local now=getTickCount()
    if lastPurchase and now-lastPurchase<750 then return end
    lastPurchase=now
    triggerServerEvent("house:request",resourceRoot,"buy",id)
end
local exitRoutes={SFDOCK="bayshore",COMPO="compound",SAFE_BEACH="clymenus"}
function showHouseExitMenu(route)
    local id=exitRoutes[route]
    if not id or not owned[id] or not Houses[id].garage then return false end
    if exitRequest or exports.frontend:isMenuVisible() then return true end
    exitRequest={route=route,house=id}
    exports.frontend:clearMenu(exitMenu)
    exports.frontend:addMenuItem(exitMenu,"Go outside")
    exports.frontend:addMenuItem(exitMenu,"Go to garage")
    if not exports.frontend:showMenuForPlayer(exitMenu) then exitRequest=nil return false end
    exports.frontend:showTextBox("Use UP/DOWN to choose. SPACE to select. F to return.",0)
    return true
end
local function finishExit(choice)
    if not exitRequest then return end
    local request=exitRequest
    exitRequest=nil
    exports.frontend:hideMenuForPlayer(exitMenu)
    exports.frontend:showTextBox(false)
    exports.enex:completeHouseExit(request.route,choice)
    if choice=="garage" then triggerServerEvent("house:request",resourceRoot,"garage",request.house) end
end

addEvent("house:profile",true)
addEventHandler("house:profile",resourceRoot,function(homes,home)
    local changed=false
    for id in pairs(Houses) do if owned[id]~=homes[id] then changed=true break end end
    owned,selected=homes,home
    if currentBuy and owned[currentBuy] then currentBuy=nil exports.frontend:showTextBox(false) end
    if changed or #objects==0 then rebuild() end
end,false)
addEventHandler("onClientPickupHit",resourceRoot,function(player,matchingDimension)
    if player~=localPlayer or matchingDimension==false then return end
    cancelEvent()
    local pickup=pickups[source]
    if inside[source] then return end
    if getElementData(localPlayer,"house:presentation") then return end
    if not pickup or isPedDead(localPlayer) or isPedInVehicle(localPlayer) then return end
    local id,action=pickup.id,pickup.action
    local house=Houses[id]
    if getElementInterior(localPlayer)~=getElementInterior(source) or getElementDimension(localPlayer)~=getElementDimension(source) then return end
    inside[source]=true
    local now=getTickCount()
    if lastHit[id] and now-lastHit[id]<2000 then return end
    lastHit[id]=now
    if action=="save" then
        if owned[id] then triggerServerEvent("house:request",resourceRoot,"save",id) end
    elseif owned[id] then
        currentBuy=nil
    elseif not getElementData(localPlayer,"house:loggedIn",false) then
        exports.frontend:showTextBox("Log in to buy or save a property.",4000)
    else currentBuy=id showPurchase(id) end
end)
addEventHandler("onClientPickupLeave",resourceRoot,function(player)
    if player~=localPlayer then return end
    inside[source]=nil
    local pickup=pickups[source]
    if pickup and pickup.action=="buy" and currentBuy==pickup.id then currentBuy=nil exports.frontend:showTextBox(false) end
end)
addEventHandler("onClientResourceStart",resourceRoot,function()
    exitMenu=exports.frontend:createMenu("Leave house")
    addEventHandler("onPlayerSelectedMenuRow",exitMenu,function(_,row) finishExit(row==2 and "garage" or "outside") end)
    addEventHandler("onPlayerMenuExit",exitMenu,function() finishExit("cancel") end)
    addEventHandler("onPlayerMenuCancel",exitMenu,function() finishExit("cancel") end)
    bindKey("e","down",purchase)
    triggerServerEvent("house:request",resourceRoot,"profile")
end)
addEventHandler("onClientResourceStop",resourceRoot,function()
    if exitRequest then finishExit("cancel") end
    if isElement(exitMenu) then exports.frontend:destroyMenu(exitMenu) end
    exports.frontend:showTextBox(false)
    for _,element in ipairs(objects) do if isElement(element) then destroyElement(element) end end
end)

local function interrupt()
    currentBuy=nil
    inside={}
    if exitRequest then finishExit("cancel") end
    exports.frontend:showTextBox(false)
end
addEventHandler("onClientPlayerWasted",localPlayer,interrupt)
addEventHandler("frontend:playerState",root,function(state) if state=="busted" then interrupt() end end)

addEventHandler("onClientElementDimensionChange",localPlayer,function()
    for _,element in ipairs(objects) do
        if isElement(element) then setElementDimension(element,getElementDimension(localPlayer)) end
    end
end)
