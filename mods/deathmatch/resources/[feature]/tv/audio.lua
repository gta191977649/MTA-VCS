function Television.PlaySound(set,cue)
    local c=set.screen.center
    local sound=playSound3D("assets/audio/"..cue..".wav",c[1],c[2],c[3],false)
    if not sound then return end
    setElementInterior(sound,set.interior)
    setElementDimension(sound,getElementDimension(localPlayer))
    setSoundMinDistance(sound,2)
    setSoundMaxDistance(sound,set.range)
    if cue=="tune" then setSoundVolume(sound,.32) end
end

function Television.GetListener(set)
    local x,y,z=getElementPosition(localPlayer)
    local cx,cy,_,tx,ty=getCameraMatrix()
    local dx,dy=tx-cx,ty-cy
    local len=math.max(.001,math.sqrt(dx*dx+dy*dy))
    local c=set.screen.center
    local sx,sy,sz=c[1]-x,c[2]-y,c[3]-z
    local pose=("%.2f,%.2f,%.2f,2.5"):format((sx*dy-sy*dx)/len,sz,-(sx*dx+sy*dy)/len)
    local distance=math.sqrt(sx*sx+sy*sy+sz*sz)
    local gain=math.min(1,math.max(0,(set.range-distance)/2))
    if not isLineOfSightClear(x,y,z+.45,c[1],c[2],c[3],true,false,false,true,false,false,false,localPlayer) then
        gain=gain*.32
    end
    return pose,gain
end
