local shot
local controls={"forwards","backwards","left","right","jump","sprint","crouch","fire","aim_weapon","enter_exit"}
local function frontendRunning()
    local resource=getResourceFromName("frontend")
    return resource and getResourceState(resource)=="running"
end
local function finish(interrupted,notify)
    local s=shot
    if not s then return end
    shot=nil
    if isTimer(s.timer) then killTimer(s.timer) end
    for name,enabled in pairs(s.controls) do toggleControl(name,enabled) end
    if frontendRunning() then exports.frontend:clearPropertyBought() end
    if not interrupted then
        setCameraInterior(getElementInterior(localPlayer))
        setCameraTarget(localPlayer)
        fadeCamera(true,.3)
    end
    if notify~=false then triggerServerEvent("house:purchaseComplete",resourceRoot,s.token) end
end
local function clearView(position,target)
    local hit,x,y,z=processLineOfSight(position[1],position[2],position[3],target[1],target[2],target[3],true,false,false,true,false,false,false,false)
    return not hit or getDistanceBetweenPoints3D(x,y,z,unpack(target))<12
end
local function render()
    local s=shot
    if not s or not s.started then return end
    if isPedDead(localPlayer) then finish(true) return end
    if s.last and not s.playerView then
        local x,y,z=getCameraMatrix()
        if getCameraTarget() or getDistanceBetweenPoints3D(x,y,z,unpack(s.last))>.25 then finish(true) return end
    end
    local t=math.min(1,(getTickCount()-s.started)/8000)
    local weight=t*t*(3-2*t)
    local p={}
    for i=1,3 do p[i]=s.path.from[i]+(s.path.to[i]-s.path.from[i])*weight end
    if not clearView(p,s.path.target) then p=s.path.fallback end
    if not clearView(p,s.path.target) then
        s.playerView=true
        setCameraTarget(localPlayer)
    end
    if not s.playerView then
        setCameraMatrix(p[1],p[2],p[3],unpack(s.path.target))
        s.last=p
    end
    if t>=1 then
        s.started=nil
        fadeCamera(false,.3)
        s.timer=setTimer(function() if shot==s then finish(false) end end,350,1)
    end
end
addEventHandler("onClientPreRender",root,render)
addEvent("house:purchased",true)
addEventHandler("house:purchased",resourceRoot,function(id,token)
    if not Houses[id] or not HousePurchaseCameras[id] or isPedDead(localPlayer) or not frontendRunning() then
        triggerServerEvent("house:purchaseComplete",resourceRoot,token) return
    end
    if shot then finish(false) end
    local s={token=token,path=HousePurchaseCameras[id],controls={},interior=getElementInterior(localPlayer),dimension=getElementDimension(localPlayer)}
    shot=s
    for _,name in ipairs(controls) do s.controls[name]=isControlEnabled(name) toggleControl(name,false) end
    exports.frontend:showTextBox(false)
    fadeCamera(false,.3)
    s.timer=setTimer(function()
        if shot~=s then return end
        setCameraInterior(0)
        local safe=true
        for n=0,16 do
            local p={}
            for i=1,3 do p[i]=s.path.from[i]+(s.path.to[i]-s.path.from[i])*n/16 end
            if not clearView(p,s.path.target) then safe=false break end
        end
        if not safe then
            s.path={from=s.path.fallback,to=s.path.fallback,target=s.path.target,fallback=s.path.fallback}
        end
        s.started=getTickCount()
        exports.frontend:showPropertyBought(Houses[id].name,8000)
        render()
        fadeCamera(true,.3)
    end,350,1)
end,false)
addEvent("house:purchaseFinished",true)
addEventHandler("house:purchaseFinished",resourceRoot,function(token,interrupted) if shot and shot.token==token then finish(interrupted or isPedDead(localPlayer),false) end end,false)
addEventHandler("onClientPlayerWasted",localPlayer,function() finish(true) end)
addEventHandler("frontend:playerState",root,function(state) if state=="busted" then finish(true) end end)
for _,event in ipairs({"onClientElementDimensionChange","onClientElementInteriorChange"}) do
    addEventHandler(event,localPlayer,function()
        if not shot then return end
        local x,y,z=getCameraMatrix()
        local owns=shot.last and not getCameraTarget() and getDistanceBetweenPoints3D(x,y,z,unpack(shot.last))<=.25
        finish(isPedDead(localPlayer) or not owns)
    end)
end
addEventHandler("onClientElementDataChange",localPlayer,function(key)
    if shot and key=="house:loggedIn" and not getElementData(localPlayer,key) then finish(false) end
end)
addEventHandler("onClientResourceStop",root,function(resource)
    if resource==getThisResource() or getResourceName(resource)=="frontend" then finish(isPedDead(localPlayer)) end
end)
