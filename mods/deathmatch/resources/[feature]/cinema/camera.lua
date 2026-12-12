CinemaCamera={}
local view
local controls={"change_camera","fire","aim_weapon","enter_exit","jump","sprint","crouch","forwards","backwards","left","right","action"}
local function aim(p,t,fov)
    setCameraMatrix(p[1],p[2],p[3],t[1],t[2],t[3],0,fov)
end
local function shoulderView(head,target,seat,fov)
    local dx,dy=target[1]-head[1],target[2]-head[2]
    local distance=math.max(.1,math.sqrt(dx*dx+dy*dy))
    dx,dy=dx/distance,dy/distance
    local back=1.25
    local preferred=(seat.exit[1]-head[1])*dy-(seat.exit[2]-head[2])*dx>=0 and 1 or -1
    local side=.5*preferred
    local z=head[3]+.21+(seat.shoulderLift or 0)
    local position={head[1]-dx*back+dy*side,head[2]-dy*back-dx*side,z}
    aim(position,{target[1],target[2],target[3]-1.35},fov or 82)
end
local function cinematicView(hall,seat,head,target)
    local t=(getTickCount()-view.cut)/1000
    local cut=math.floor(t/8)
    local blend=(t%8)/8
    blend=blend*blend*(3-2*blend)
    if cut%3==0 then
        -- From the aisle, see the spectator in three-quarter profile looking at the film.
        local rad=math.rad(seat.heading)
        local fx,fy=-math.sin(rad),math.cos(rad)
        local rx,ry=math.cos(rad),math.sin(rad)
        local side=(seat.exit[1]-head[1])*rx+(seat.exit[2]-head[2])*ry>=0 and 1 or -1
        local across=side*(1.04+.25*blend)
        local ahead=1.55-.34*blend
        aim({head[1]+fx*ahead+rx*across,head[2]+fy*ahead+ry*across,head[3]+.24},
            {head[1],head[2],head[3]-.2},60-9*blend)
    elseif cut%3==1 then
        local shot=hall.shots[math.floor(cut/3)%#hall.shots+1]
        local pos={}
        for i=1,3 do pos[i]=shot.from[i]+(shot.to[i]-shot.from[i])*blend end
        aim(pos,target,62-9*blend)
    else
        shoulderView(head,target,seat,78+4*blend)
    end
end
local function render()
    if not view then return end
    local hall,seat=view.hall,view.seat
    local screen=hall.screen
    local target=screen.center
    local p=seat.position
    local eye={p[1],p[2],p[3]+.47}
    local hx,hy,hz=getPedBonePosition(localPlayer,8)
    if hx then eye={hx,hy,hz} end
    if view.index==1 then
        local n=screen.normal
        local size=screen.width*.99
        aim({target[1]+n[1]*size,target[2]+n[2]*size,target[3]+n[3]*size},target,60)
    elseif view.index==2 then
        shoulderView(eye,target,seat)
    elseif view.index==3 then
        local rad=math.rad(seat.heading)
        eye[1]=eye[1]-.20*math.sin(rad)
        eye[2]=eye[2]+.20*math.cos(rad)
        aim(eye,target,70)
    else
        cinematicView(hall,seat,eye,target)
    end
end
function CinemaCamera.begin(hall,seat,index)
    view={hall=hall,seat=seat,index=index or 2,cut=getTickCount(),enabled={},camera=getCameraTarget(),
        matrix={getCameraMatrix()},interior=getCameraInterior()}
    for _,c in ipairs(controls) do
        if isControlEnabled(c) then view.enabled[#view.enabled+1]=c toggleControl(c,false) end
    end
    setCameraInterior(hall.interior)
    exports.frontend:setCinematicPresentation(true)
    addEventHandler("onClientPreRender",root,render)
    render()
end
function CinemaCamera.next()
    if not view then return end
    view.index=view.index%4+1
    view.cut=getTickCount()
    render()
    exports.frontend:playVcsFrontendSound("help")
end
function CinemaCamera.close()
    if not view then return end
    removeEventHandler("onClientPreRender",root,render)
    local previous=view
    view=nil
    for _,c in ipairs(previous.enabled) do toggleControl(c,true) end
    exports.frontend:setCinematicPresentation(false)
    if isPedDead(localPlayer) or getElementInterior(localPlayer)~=previous.hall.interior then
        setCameraInterior(getElementInterior(localPlayer))
        setCameraTarget(localPlayer)
    else
        setCameraInterior(previous.interior)
        if isElement(previous.camera) then setCameraTarget(previous.camera)
        else setCameraMatrix(unpack(previous.matrix)) end
    end
    return previous.index
end
