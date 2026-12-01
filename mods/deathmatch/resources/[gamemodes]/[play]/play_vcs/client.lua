local pending
local function stop()
    if pending and isTimer(pending.timer) then killTimer(pending.timer) end
    pending=nil
end
addEvent("play_vcs:prepare",true)
addEventHandler("play_vcs:prepare",resourceRoot,function(token,point,interior,dimension)
    stop()
    setCameraInterior(interior)
    setCameraTarget(localPlayer)
    pending={token=token,started=getTickCount()}
    pending.timer=setTimer(function()
        local x,y,z=unpack(point)
        local hit,_,_,floor,element,_,_,nz=processLineOfSight(x,y,z+1,x,y,z-2.5,true,false,false,true,true,false,false,false,localPlayer)
        local valid=hit and nz and nz>0.5 and z-floor>=.3 and z-floor<=2.5
        if interior~=0 then valid=valid and isElement(element) and getElementInterior(element)==interior and (getElementType(element)=="building" or getElementDimension(element)==-1 or getElementDimension(element)==dimension) end
        if valid or getTickCount()-pending.started>18000 then
            triggerServerEvent("play_vcs:landed",resourceRoot,token,valid==true)
            stop()
        end
    end,200,0)
end,false)
addEvent("play_vcs:finished",true)
addEventHandler("play_vcs:finished",resourceRoot,function(token)
    if pending and pending.token==token then stop() end
    setCameraInterior(getElementInterior(localPlayer))
end,false)
addEventHandler("onClientResourceStart",resourceRoot,function() triggerServerEvent("play_vcs:ready",resourceRoot) end)
addEventHandler("onClientResourceStop",resourceRoot,stop)
