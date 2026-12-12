local view
local controls={"change_camera","fire","aim_weapon","enter_exit","jump","sprint","crouch",
    "forwards","backwards","left","right","action","next_weapon","previous_weapon"}

local function render()
    local screen,place=view.set.screen,view.place
    local c,n=screen.center,screen.normal
    local x,y,z=getPedBonePosition(localPlayer,8)
    if not x then x,y,z=unpack(place.position) z=z+.4 end
    local dx,dy=c[1]-x,c[2]-y
    local d=math.max(.1,math.sqrt(dx*dx+dy*dy))
    dx,dy=dx/d,dy/d
    local side=(place.side or 1)*.47
    local a={x-dx*.87+dy*side,y-dy*.87-dx*side,z+.19,c[1],c[2],c[3],0,place.fov or 54}
    local distance=screen.frontDistance or screen.height*2.3
    local b={c[1]+n[1]*distance,c[2]+n[2]*distance,c[3],c[1],c[2],c[3],0,58}
    local t=math.min(1,(getTickCount()-view.changed)/360)
    t=t*t*(3-2*t)
    if not view.front then t=1-t end
    for i=1,8 do a[i]=a[i]+(b[i]-a[i])*t end
    setCameraMatrix(unpack(a))
end

function Television.BeginCamera(set,place)
    view={set=set,place=place,changed=getTickCount()-400,enabled={},target=getCameraTarget(),
        matrix={getCameraMatrix()},interior=getCameraInterior(),dimension=getElementDimension(localPlayer)}
    for _,c in ipairs(controls) do
        if isControlEnabled(c) then view.enabled[#view.enabled+1]=c toggleControl(c,false) end
    end
    setCameraInterior(set.interior)
    exports.frontend:setCinematicPresentation(true)
    addEventHandler("onClientPreRender",root,render)
end

function Television.ChangeCamera()
    if not view or getTickCount()-view.changed<360 then return end
    view.front=not view.front
    exports.frontend:playVcsFrontendSound("help")
    view.changed=getTickCount()
end

function Television.EndCamera()
    if not view then return end
    removeEventHandler("onClientPreRender",root,render)
    for _,c in ipairs(view.enabled) do toggleControl(c,true) end
    exports.frontend:setCinematicPresentation(false)
    if isPedDead(localPlayer) or getElementInterior(localPlayer)~=view.set.interior
        or getElementDimension(localPlayer)~=view.dimension then
        setCameraInterior(getElementInterior(localPlayer))
        setCameraTarget(localPlayer)
    else
        setCameraInterior(view.interior)
        if isElement(view.target) then setCameraTarget(view.target)
        else setCameraMatrix(unpack(view.matrix)) end
    end
    view=nil
end
