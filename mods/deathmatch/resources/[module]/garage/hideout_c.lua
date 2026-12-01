local session,menu
-- Dynamic vehicle receivers for the four fluorescent banks in coastal_workshop.
-- The room carries its own baked day/night colors and native fixture coronas.
local function createBayLights(scene, dimension)
    local x,y,z = unpack(scene.position)
    local lights = {}
    for _,dx in ipairs({-1.36,1.36}) do
        for _,dy in ipairs({-1.39,1.39}) do
            local nearSide = dy < 0
            local light = createLight(0,x+dx,y+dy,z-.88+3.55,
                nearSide and 6.8 or 5.8,nearSide and 255 or 218,nearSide and 230 or 238,nearSide and 200 or 255)
            if light then
                setElementInterior(light,scene.interior)
                setElementDimension(light,dimension)
                lights[#lights+1] = light
            end
        end
    end
    return lights
end
local function stopTimer(s,key)
    if isTimer(s[key]) then killTimer(s[key]) end
    s[key]=nil
end
local function close(interrupted)
    local s=session
    session=nil
    if s then
        stopTimer(s,"timer") stopTimer(s,"fadeTimer")
        for _,light in ipairs(s.lights or {}) do if isElement(light) then destroyElement(light) end end
    end
    if isElement(menu) then exports.frontend:hideMenuForPlayer(menu) end
    exports.frontend:showTextBox(false)
    if not interrupted then
        setCameraInterior(getElementInterior(localPlayer))
        setCameraTarget(localPlayer)
        fadeCamera(true,.3)
    end
end
local function request(action,row)
    local s=session
    if not s or s.busy then return end
    if action~="preview" then s.busy=true end
    local car=s.cars[row or 0]
    triggerServerEvent("garage:sceneAction",resourceRoot,s.token,action,car and car.id)
end
local function fade(s,kind)
    s.busy=true
    exports.frontend:hideMenuForPlayer(menu)
    exports.frontend:showTextBox(false)
    stopTimer(s,"timer") stopTimer(s,"fadeTimer")
    fadeCamera(false,.3)
    s.fadeTimer=setTimer(function()
        s.fadeTimer=nil
        if session==s and not isPedDead(localPlayer) then
            triggerServerEvent("garage:fadeReady",resourceRoot,s.token,kind)
        end
    end,350,1)
end
addEvent("garage:scenePrepare",true)
addEventHandler("garage:scenePrepare",resourceRoot,function(token,dimension,cars,scene)
    if session then close(true) end
    session={token=token,dimension=dimension,cars=cars,scene=scene,lights={}}
    fade(session,"enter")
end,false)
addEvent("garage:sceneLoad",true)
addEventHandler("garage:sceneLoad",resourceRoot,function(token)
    local s=session
    if not s or token~=s.token then return end
    local scene=s.scene
    s.lights=createBayLights(scene,s.dimension)
    local x,y,z=unpack(scene.position)
    setCameraInterior(scene.interior)
    setCameraMatrix(x-5,y-5,z+1.3,x,y,z+.25)
    s.started=getTickCount()
    s.timer=setTimer(function()
        if session~=s then return end
        local hit,_,_,floor,object,_,_,normal=processLineOfSight(x,y,z+1.5,x,y,z-2,true,false,false,true,true,false,false,false,localPlayer)
        local valid=hit and normal and normal>.5 and math.abs(floor-(z-.88))<.75
            and isElement(object) and getElementInterior(object)==scene.interior
            and (getElementDimension(object)==-1 or getElementDimension(object)==s.dimension)
        if valid or getTickCount()-s.started>16000 then
            stopTimer(s,"timer")
            triggerServerEvent("garage:sceneReady",resourceRoot,token,valid==true)
        end
    end,200,0)
end,false)
addEvent("garage:scenePreview",true)
addEventHandler("garage:scenePreview",resourceRoot,function(token,id,vehicle)
    local s=session
    if not s or token~=s.token or s.exiting then return end
    s.preview=vehicle
    if not s.ready then
        s.ready=true s.busy=false
        exports.frontend:clearMenu(menu)
        for _,car in ipairs(s.cars) do exports.frontend:addMenuItem(menu,exports.personal_vehicle:getPersonalVehicleName(car.model)) end
        exports.frontend:showMenuForPlayer(menu)
        exports.frontend:showTextBox("UP/DOWN: choose vehicle. SPACE: drive outside. F: return.",0)
        fadeCamera(true,.3)
    end
end,false)
addEvent("garage:sceneFade",true)
addEventHandler("garage:sceneFade",resourceRoot,function(token,kind)
    local s=session
    if not s or token~=s.token or isPedDead(localPlayer) then return end
    s.exiting=true
    fade(s,kind)
end,false)
addEvent("garage:sceneRetry",true)
addEventHandler("garage:sceneRetry",resourceRoot,function(token)
    if session and session.token==token and not session.exiting then session.busy=false end
end,false)
addEvent("garage:sceneLand",true)
addEventHandler("garage:sceneLand",resourceRoot,function(token,point,vehicle)
    local s=session
    if not s or token~=s.token or isPedDead(localPlayer) then return end
    s.busy=true s.exiting=true
    stopTimer(s,"timer") stopTimer(s,"fadeTimer")
    -- The fade completed before the server moved the actor. Reset the camera
    -- while black and keep both pedestrian and vehicle frozen until collision.
    fadeCamera(false,0)
    setCameraInterior(0)
    setCameraTarget(localPlayer)
    s.timer=setTimer(function()
        if session~=s or isPedDead(localPlayer) then return end
        local x,y,z=unpack(point)
        local ignore=isElement(vehicle) and vehicle or localPlayer
        local hit,_,_,floor,object,_,_,normal=processLineOfSight(x,y,z+3,x,y,z-5,true,false,false,true,true,false,false,false,ignore)
        local valid=hit and normal and normal>.5 and isElement(object) and getElementInterior(object)==0
            and (getElementType(object)=="building" or getElementDimension(object)==-1 or getElementDimension(object)==getElementDimension(localPlayer))
        local offset=0
        if isElement(vehicle) then
            local _,_,bottom=getElementBoundingBox(vehicle)
            valid=valid and bottom~=nil and isElementStreamedIn(vehicle)
            offset=bottom and math.max(0,-bottom+.12) or 0
        end
        if valid then
            stopTimer(s,"timer")
            triggerServerEvent("garage:exitReady",resourceRoot,token,floor,offset)
        end
    end,100,0)
end,false)
addEvent("garage:sceneFinished",true)
addEventHandler("garage:sceneFinished",resourceRoot,function(token,interrupted)
    if session and token==session.token then close(interrupted or isPedDead(localPlayer)) end
end,false)
addEventHandler("onClientResourceStart",resourceRoot,function()
    menu=exports.frontend:createMenu("Garage")
    addEventHandler("onPlayerMenuItemChange",menu,function(_,previous,row) if session and session.ready then request("preview",row) end end)
    addEventHandler("onPlayerSelectedMenuRow",menu,function(_,row) if session and session.ready then request("confirm",row) end end)
    addEventHandler("onPlayerMenuCancel",menu,function(_,reason)
        if reason=="wasted" or reason=="busted" then close(true)
        else request("cancel") end
    end)
end)
addEventHandler("onClientPlayerWasted",localPlayer,function() if session then close(true) end end)
addEventHandler("onClientResourceStop",root,function(resource)
    local name=getResourceName(resource)
    if resource==getThisResource() or name=="personal_vehicle" or name=="vcs" or name=="frontend" then
        if session then close(isPedDead(localPlayer)) end
        if resource==getThisResource() and isElement(menu) then exports.frontend:destroyMenu(menu) end
    end
end)
addEventHandler("frontend:playerState",root,function(state)
    if state=="busted" and session then close(true) end
end)
