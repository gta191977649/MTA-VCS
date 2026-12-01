local session,menu,nearby
local function running(name)
    local r=getResourceFromName(name) return r and getResourceState(r)=="running"
end
local function request(action,model)
    if session then triggerServerEvent("carshop:request",resourceRoot,action,session.token,model) end
end
local function hide()
    if isElement(menu) and running("frontend") then exports.frontend:hideMenuForPlayer(menu) end
end
local function close(interrupted)
    local s=session session=nil
    if s and isTimer(s.timer) then killTimer(s.timer) end
    if s and isTimer(s.fadeTimer) then killTimer(s.fadeTimer) end
    hide()
    if running("frontend") then exports.frontend:hideVehicleMissionHud() exports.frontend:hideCaptionForPlayer(true) exports.frontend:showTextBox(false) end
    if not interrupted then setCameraInterior(getElementInterior(localPlayer)) setCameraTarget(localPlayer) fadeCamera(true,.3) end
end
local function vehicleName(model) return exports.personal_vehicle:getPersonalVehicleName(model) end
local function models(category)
    local result={}
    for model,offer in pairs(ShopOffers) do if offer.category==category then result[#result+1]=model end end
    table.sort(result,function(a,b)
        if ShopOffers[a].price~=ShopOffers[b].price then return ShopOffers[a].price<ShopOffers[b].price end
        return vehicleName(a)<vehicleName(b)
    end)
    return result
end
local function preview(model)
    if not session then return end
    session.queued=model
    if session.busy or session.model==model then return end
    session.busy=true session.target=model session.queued=nil request("preview",model)
end
local function show(screen,selected)
    if not session or isPedDead(localPlayer) then return end
    hide()
    local s=session s.screen=screen
    exports.frontend:clearMenu(menu)
    exports.frontend:setMenuHeader(menu,screen=="categories" and "Sunshine Autos" or vehicleName(s.model))
    if screen=="categories" then
        for _,name in ipairs(ShopCategories) do exports.frontend:addMenuItem(menu,name) end
    elseif screen=="list" then
        s.rows=models(s.category)
        for _,model in ipairs(s.rows) do exports.frontend:addMenuItem(menu,vehicleName(model),s.owned[model] and "Owned" or "$"..ShopOffers[model].price) end
        for index,model in ipairs(s.rows) do if model==s.model then selected=index break end end
    elseif screen=="action" then
        exports.frontend:addMenuItem(menu,s.owned[s.model] and "Owned" or "Buy",s.owned[s.model] and "" or "$"..ShopOffers[s.model].price)
        exports.frontend:setMenuItemEnabled(menu,1,not s.owned[s.model])
        exports.frontend:addMenuItem(menu,"Test drive") exports.frontend:addMenuItem(menu,"Back")
    elseif screen=="confirm" then
        exports.frontend:addMenuItem(menu,"Buy for $"..ShopOffers[s.model].price)
        exports.frontend:addMenuItem(menu,"Cancel") selected=2
    elseif screen=="delivery" then
        exports.frontend:addMenuItem(menu,"Drive away") exports.frontend:addMenuItem(menu,"Keep in garage")
    end
    if not exports.frontend:showMenuForPlayer(menu) then request("cancel") close(true) return end
    exports.frontend:setMenuSelectedItem(menu,selected or 1,false)
    exports.frontend:showTextBox("Use UP/DOWN to choose. SPACE to select. F to return.",0,false)
end
local function camera(vehicle)
    return CShopping.ProcessCamera(vehicle)
end
local function loadVehicle(vehicle,kind)
    local s=session
    if not s or not isElement(vehicle) then return end
    s.busy=true
    if isTimer(s.timer) then killTimer(s.timer) end
    if not camera(vehicle) then
        local x,y,z=getElementPosition(vehicle)
        setCameraInterior(0)
        setCameraMatrix(x,y-3,z+12,x,y,z,0,55)
    end
    local started=getTickCount()
    s.timer=setTimer(function()
        if session~=s then return end
        if not isElement(vehicle) then request("cancel") close() return end
        local p=kind=="preview" and CarShop.display or CarShop.delivery
        local hit,_,_,z,_,_,_,nz=processLineOfSight(p[1],p[2],p[3]+5,p[1],p[2],p[3]-8,true,false,false,true,true,false,false,false,vehicle)
        local _,_,bottom=getElementBoundingBox(vehicle)
        local valid=hit and nz and nz>.45 and bottom~=nil and math.abs(z-p[3])<4
        if valid or getTickCount()-started>15000 then
            killTimer(s.timer) s.timer=nil
            triggerServerEvent("carshop:ready",resourceRoot,s.token,vehicle,valid and z-bottom+.12 or 0,valid==true)
        end
    end,150,0)
end
addEvent("carshop:opened",true)
addEventHandler("carshop:opened",resourceRoot,function(token,dimension,cars)
    if session then close() end
    fadeCamera(false,0)
    session={token=token,dimension=dimension,owned={},category=1,screen="categories",busy=true}
    for _,car in ipairs(cars) do session.owned[car.model]=true end
end,false)
addEvent("carshop:preview",true)
addEventHandler("carshop:preview",resourceRoot,function(token,model,vehicle)
    if not session or token~=session.token then return end
    session.model=model session.phase="preview" session.leaveSecond=nil exports.frontend:hideVehicleMissionHud() exports.frontend:hideCaptionForPlayer(true)
    loadVehicle(vehicle,"preview")
end,false)
addEvent("carshop:previewReady",true)
addEventHandler("carshop:previewReady",resourceRoot,function(token,model,vehicle)
    if not session or token~=session.token then return end
    local s=session s.model=model s.busy=false
    if not camera(vehicle) then
        exports.frontend:showTextBox("The showroom view is obstructed. Please try again.",4500)
        request("cancel") close() return
    end
    fadeCamera(true,.35)
    if s.queued and s.queued~=model then local nextModel=s.queued s.queued=nil preview(nextModel) return end
    show(s.screen,s.screen=="categories" and s.category or nil)
end,false)
addEvent("carshop:retry",true)
addEventHandler("carshop:retry",resourceRoot,function(token)
    if session and token==session.token then
        session.busy=false
        local target=session.queued or session.target
        if target then setTimer(function() if session then preview(target) end end,150,1) end
    end
end,false)
addEvent("carshop:fade",true)
addEventHandler("carshop:fade",resourceRoot,function(token,kind)
    local s=session
    if not s or token~=s.token or isPedDead(localPlayer) then return end
    s.busy=true
    hide()
    exports.frontend:showTextBox(false)
    exports.frontend:hideCaptionForPlayer(true)
    exports.frontend:hideVehicleMissionHud()
    fadeCamera(false,.35)
    if isTimer(s.fadeTimer) then killTimer(s.fadeTimer) end
    s.fadeTimer=setTimer(function()
        s.fadeTimer=nil
        if session==s and not isPedDead(localPlayer) then triggerServerEvent("carshop:fadeReady",resourceRoot,token,kind) end
    end,400,1)
end,false)
addEvent("carshop:trialPrepare",true)
addEventHandler("carshop:trialPrepare",resourceRoot,function(token,vehicle)
    if not session or token~=session.token then return end
    if not exports.frontend:showVehicleMissionHud(CarShop.duration,false,false,false,false,false,true) then request("cancel") close() return end
    session.screen="action" session.phase="trialload" loadVehicle(vehicle,"trial")
end,false)
addEvent("carshop:trialStarted",true)
addEventHandler("carshop:trialStarted",resourceRoot,function(token)
    if not session or token~=session.token then return end
    hide() session.busy=false session.phase="trial"
    exports.frontend:showTextBox("Return to Sunshine Autos to finish your test drive.",6500,false)
    setCameraTarget(localPlayer) fadeCamera(true,.3)
end,false)
addEvent("carshop:time",true)
addEventHandler("carshop:time",resourceRoot,function(token,seconds,leave)
    if not session or token~=session.token then return end
    exports.frontend:showVehicleMissionHud(seconds,false,false,false,false,false,true)
    if leave then
        if session.leaveSecond~=leave then
            exports.frontend:showTextBox(false)
            exports.frontend:showCaptionForPlayer(("You have %d seconds to get back in your ~b~test vehicle~w~."):format(leave),0)
        end
    elseif session.leaveSecond then exports.frontend:hideCaptionForPlayer(true) end
    session.leaveSecond=leave
end,false)
addEvent("carshop:purchased",true)
addEventHandler("carshop:purchased",resourceRoot,function(token,id,model)
    if not session or token~=session.token then return end
    session.busy=false session.owned[model]=true session.bought=id show("delivery")
    exports.frontend:showTextBox("Vehicle purchased. It is now available in your garage.",4500)
end,false)
addEvent("carshop:purchaseFailed",true)
addEventHandler("carshop:purchaseFailed",resourceRoot,function(token,message)
    if session and token==session.token then session.busy=false show("action") exports.frontend:showTextBox(message,4500) end
end,false)
addEvent("carshop:deliveryPrepare",true)
addEventHandler("carshop:deliveryPrepare",resourceRoot,function(token,vehicle)
    if not session or token~=session.token then return end
    hide()
    loadVehicle(vehicle,"delivery")
end,false)
addEvent("carshop:finished",true)
addEventHandler("carshop:finished",resourceRoot,function(token,interrupted) if session and token==session.token then close(interrupted) end end,false)
addEventHandler("onClientResourceStart",resourceRoot,function()
    menu=exports.frontend:createMenu("Sunshine Autos")
    addEventHandler("onPlayerMenuItemChange",menu,function(_,_,row)
        if not session then return end
        if session.screen=="categories" then session.category=row preview(models(row)[1])
        elseif session.screen=="list" then preview(session.rows[row]) end
    end)
    addEventHandler("onPlayerSelectedMenuRow",menu,function(_,row)
        local s=session if not s or s.busy then return end
        if s.screen=="categories" then show("list") preview(s.rows[1])
        elseif s.screen=="list" then show("action")
        elseif s.screen=="action" then
            if row==1 and not s.owned[s.model] then show("confirm")
            elseif row==2 then s.busy=true request("trial")
            else show("list") end
        elseif s.screen=="confirm" then
            if row==1 then s.busy=true request("buy",s.model) else show("action") end
        elseif s.screen=="delivery" then
            if row==1 then request("deliver") else request("cancel") end
        end
    end)
    addEventHandler("onPlayerMenuCancel",menu,function(_,reason)
        local s=session if not s then return end
        if reason~="cancel" then request("cancel") close(reason=="wasted" or reason=="busted") return end
        if s.busy then request("cancel") close() return end
        if s.screen=="confirm" then show("action")
        elseif s.screen=="action" then show("list")
        elseif s.screen=="list" then show("categories",s.category)
        else request("cancel") end
    end)
    bindKey("e","down",function()
        if not running("frontend") or session or not nearby or isPedDead(localPlayer) or isPedInVehicle(localPlayer) or exports.frontend:isMenuVisible() then return end
        triggerServerEvent("carshop:request",resourceRoot,"open")
    end)
end)
setTimer(function()
    if not running("frontend") then nearby=false return end
    if session then nearby=false return end
    local x,y,z=getElementPosition(localPlayer) local p=CarShop.entrance
    local near=getElementInterior(localPlayer)==0 and not isPedDead(localPlayer) and not isPedInVehicle(localPlayer)
        and (x-p[1])^2+(y-p[2])^2+(z-p[3])^2<3^2
    if near~=nearby then nearby=near exports.frontend:showTextBox(near and "Press E to browse vehicles." or false,0,false) end
end,250,0)
addEventHandler("onClientPlayerWasted",localPlayer,function() if session then close(true) end end)
addEventHandler("frontend:playerState",root,function(state) if state=="busted" and session then close(true) end end)
addEventHandler("onClientResourceStop",root,function(resource)
    local name=getResourceName(resource)
    if resource==getThisResource() or name=="frontend" or name=="personal_vehicle" or name=="vcs" or name=="eagleLoader" then
        if session then request("cancel") close(isPedDead(localPlayer)) end
        if resource==getThisResource() and isElement(menu) and running("frontend") then exports.frontend:destroyMenu(menu) end
    end
end)

addEvent("carshop:result",true)
addEventHandler("carshop:result",resourceRoot,function(charge,required)
    exports.frontend:showVehicleMissionResult(false,
        ("You wrecked the test vehicle. Damage charge: $%d."):format(charge),
        {title="Test Drive Ended",subtitle=true})
end,false)
