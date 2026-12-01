-- CShopping frames the full vehicle in the clear half of the showroom view.
CShopping={}
local function dot(a,b) return a[1]*b[1]+a[2]*b[2]+a[3]*b[3] end
local function normalize(v)
    local n=math.sqrt(dot(v,v))
    return {v[1]/n,v[2]/n,v[3]/n}
end
local function subtract(a,b) return {a[1]-b[1],a[2]-b[2],a[3]-b[3]} end
local function transform(matrix,x,y,z)
    return {x*matrix[1][1]+y*matrix[2][1]+z*matrix[3][1]+matrix[4][1],
        x*matrix[1][2]+y*matrix[2][2]+z*matrix[3][2]+matrix[4][2],
        x*matrix[1][3]+y*matrix[2][3]+z*matrix[3][3]+matrix[4][3]}
end
local sceneryCache,sceneryAt={},-10000
local function scenery(center)
    local now=getTickCount()
    if now-sceneryAt<2000 then return sceneryCache end
    sceneryCache,sceneryAt={},now
    for _,kind in ipairs({"object","building"}) do
        for _,element in ipairs(getElementsByType(kind)) do
            local x,y,z=getElementPosition(element)
            if (x-center[1])^2+(y-center[2])^2<60^2 and getElementAlpha(element)>0 and getElementInterior(element)==0 then
                local a,b,c,d,e,f=getElementBoundingBox(element)
                local width=a and math.max(d-a,e-b) or 0
                if a and width<8 and f-c>3 and f-c>width*1.5 then
                    local matrix=getElementMatrix(element)
                    if matrix then
                        local low,high={math.huge,math.huge,math.huge},{-math.huge,-math.huge,-math.huge}
                        for _,lx in ipairs({a,d}) do for _,ly in ipairs({b,e}) do for _,lz in ipairs({c,f}) do
                            local point=transform(matrix,lx,ly,lz)
                            for axis=1,3 do low[axis]=math.min(low[axis],point[axis]-.25) high[axis]=math.max(high[axis],point[axis]+.25) end
                        end end end
                        sceneryCache[#sceneryCache+1]={element=element,low=low,high=high}
                    end
                end
            end
        end
    end
    return sceneryCache
end
local function crosses(a,b,box)
    local near,far=0,1
    for axis=1,3 do
        local delta=b[axis]-a[axis]
        if math.abs(delta)<.0001 then
            if a[axis]<box.low[axis] or a[axis]>box.high[axis] then return false end
        else
            local first=(box.low[axis]-a[axis])/delta
            local last=(box.high[axis]-a[axis])/delta
            if first>last then first,last=last,first end
            near,far=math.max(near,first),math.min(far,last)
            if near>far then return false end
        end
    end
    return far>.01 and near<.99
end
local function clear(a,b,vehicle,occluders)
    for _,box in ipairs(occluders or {}) do if isElement(box.element) and crosses(a,b,box) then return false end end
    return not processLineOfSight(a[1],a[2],a[3],b[1],b[2],b[3],true,false,false,true,true,false,false,false,vehicle)
end
function CShopping.GetCameraPosition(vehicle)
    local minX,minY,minZ,maxX,maxY,maxZ=getElementBoundingBox(vehicle)
    if not minX then return false end
    local matrix=getElementMatrix(vehicle)
    if not matrix then return false end
    local center=transform(matrix,(minX+maxX)/2,(minY+maxY)/2,(minZ+maxZ)/2)
    local occluders=scenery(center)
    local corners,samples={}, {center}
    for _,x in ipairs({minX,maxX}) do
        for _,y in ipairs({minY,maxY}) do
            for _,z in ipairs({minZ,maxZ}) do corners[#corners+1]=transform(matrix,x,y,z) end
            samples[#samples+1]=transform(matrix,x*.85,y*.85,minZ+(maxZ-minZ)*.55)
            samples[#samples+1]=transform(matrix,x*.85,y*.85,minZ+(maxZ-minZ)*.95)
        end
    end
    -- Thin poles can pass between corner rays; sample the body along its length.
    local steps=math.min(48,math.max(4,math.ceil((maxY-minY)/.35)))
    for _,x in ipairs({minX*.85,(minX+maxX)/2,maxX*.85}) do
        for step=0,steps do
            local y=minY*.9+(maxY-minY)*.9*step/steps
            for _,fraction in ipairs({.25,.5,.75,.95}) do
                samples[#samples+1]=transform(matrix,x,y,minZ+(maxZ-minZ)*fraction)
            end
        end
    end
    local preferred=(maxY-minY)>8 and math.atan2(-1,.15) or math.atan2(-.8,-.6)
    local width,height=guiGetScreenSize()
    local fov=55
    local tanH=math.tan(math.rad(fov/2))
    local tanV=tanH/(width/height)
    local best
    for _,rise in ipairs({.25,.45,.75,1.2}) do
        for _,offset in ipairs({0,-25,25,-50,50,-80,80,180}) do
            local angle=preferred+math.rad(offset)
            local dx,dy=math.cos(angle),math.sin(angle)
            local eye,aim,right,up,forward,distance
            distance=4
            for _=1,24 do
                eye={center[1]+dx*distance,center[2]+dy*distance,center[3]+rise*distance}
                -- Aim slightly left of the vehicle; the menu occupies the left side.
                aim={center[1]+dy*distance*tanH*.36,center[2]-dx*distance*tanH*.36,center[3]}
                forward=normalize(subtract(aim,eye))
                right=normalize({forward[2],-forward[1],0})
                up={right[2]*forward[3],-right[1]*forward[3],right[1]*forward[2]-right[2]*forward[1]}
                local fits=true
                for _,corner in ipairs(corners) do
                    local p=subtract(corner,eye)
                    local depth=dot(p,forward)
                    local x=dot(p,right)/(math.max(.01,depth)*tanH)
                    local y=dot(p,up)/(math.max(.01,depth)*tanV)
                    if depth<1 or x<-.06 or x>.88 or math.abs(y)>.78 then fits=false break end
                end
                if fits then break end
                distance=distance*1.15
            end
            local visible=0
            for _,point in ipairs(samples) do if clear(eye,point,vehicle,occluders) then visible=visible+1 end end
            local clearance=true
            for _,axis in ipairs({right,up}) do
                for _,sign in ipairs({-1,1}) do
                    if not clear(eye,{eye[1]+axis[1]*.45*sign,eye[2]+axis[2]*.45*sign,eye[3]+axis[3]*.45*sign},vehicle,occluders) then clearance=false end
                end
            end
            local candidate={eye=eye,aim=aim,fov=fov,visible=visible,total=#samples,clearance=clearance}
            if clearance and (not best or visible>best.visible) then best=candidate end
            if clearance and visible==#samples then return candidate end
        end
    end
    return best or false
end
function CShopping.ProcessCamera(vehicle)
    local view=CShopping.GetCameraPosition(vehicle)
    if not view or view.visible~=view.total then return false end
    setCameraInterior(0)
    setCameraMatrix(view.eye[1],view.eye[2],view.eye[3],view.aim[1],view.aim[2],view.aim[3],0,view.fov)
    return true
end
