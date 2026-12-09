-- MTA plays the ped tracks from SA's ANP3 archive. The paired _O tracks
-- animate an object node; sample those tracks on the same clock as the ped.
Pool.animationBlock="pool.sa"
local tracks,durations={},{}
local function word(bytes,i)
    local a,b=bytes:byte(i,i+1)
    return a+b*256
end
local function signed(bytes,i)
    local n=word(bytes,i)
    return n>=32768 and n-65536 or n
end
function Pool.loadAnimations()
    if Pool.ifp then return true end
    local f=fileOpen("pool.ifp",true)
    if not f then return false end
    local bytes=fileRead(f,fileGetSize(f))
    fileClose(f)
    Pool.ifp=engineLoadIFP("pool.ifp",Pool.animationBlock)
    if not Pool.ifp then return false end
    local at=37
    for _=1,word(bytes,33) do
        local name=bytes:match("^([^%z]+)",at)
        local bones=word(bytes,at+24)
        at=at+36
        local last=0
        for bone=1,bones do
            local translated=word(bytes,at+24)==4
            local count=word(bytes,at+28)
            local stride=translated and 16 or 10
            at=at+36
            if count>0 then
                last=math.max(last,word(bytes,at+(count-1)*stride+8))
                if bones==1 and translated then
                    local frames={}
                    for j=0,count-1 do
                        local k=at+j*stride
                        frames[j+1]={word(bytes,k+8),signed(bytes,k)/4096,signed(bytes,k+2)/4096,
                            signed(bytes,k+4)/4096,signed(bytes,k+6)/4096,signed(bytes,k+10)/1024,
                            signed(bytes,k+12)/1024,signed(bytes,k+14)/1024}
                    end
                    tracks[name]=frames
                end
            end
            at=at+count*stride
        end
        durations[name]=math.max(1,last)*1000/60
    end
    return true
end
function Pool.duration(name) return durations[name] end
local bound=setmetatable({},{__mode="k"})
function Pool.play(ped,name,loop)
    -- Keep the SA animation association on the ped. Playing a custom block
    -- directly uses a generic association for several upper-body tracks.
    local clips=bound[ped] or {}
    bound[ped]=clips
    if not clips[name] then clips[name]=engineReplaceAnimation(ped,"POOL",name,Pool.animationBlock,name) end
    return setPedAnimation(ped,"POOL",name,-1,loop==true,false,false,true,100,false)
end
local function sample(frames,t)
    for i=2,#frames do
        local b=frames[i]
        if b[1]>=t then
            local a=frames[i-1]
            local f=(t-a[1])/math.max(1,b[1]-a[1])
            local v={}
            local sign=a[2]*b[2]+a[3]*b[3]+a[4]*b[4]+a[5]*b[5]<0 and -1 or 1
            for k=2,8 do
                local nextValue=b[k]*(k<=5 and sign or 1)
                v[k]=a[k]+(nextValue-a[k])*f
            end
            return v
        end
    end
    return frames[#frames]
end
-- Register the cue at its aim pose on the cloth and apply the original
-- translation and relative rotation over the start, draw and follow-through.
function Pool.cuePose(name,progress,reference)
    local frames=tracks[name.."_O"]
    local ref=tracks[reference.."_Shot_O"][1]
    local v=sample(frames,progress*frames[#frames][1])
    local x,y,z,w=v[2],v[3],v[4],v[5]
    local a,b,c,d=-ref[2],-ref[3],-ref[4],ref[5]
    local rx,ry,rz,rw=w*a+x*d+y*c-z*b,w*b-x*c+y*d+z*a,w*c+x*b-y*a+z*d,w*d-x*a-y*b-z*c
    local norm=rx*rx+ry*ry+rz*rz+rw*rw
    local dx,dy,dz=2*(rx*ry-rw*rz)/norm,1-2*(rx*rx+rz*rz)/norm,2*(ry*rz+rw*rx)/norm
    return v[6]-ref[6],v[7]-ref[7],v[8]-ref[8],math.deg(math.atan2(-dx,dy)),
        math.deg(math.asin(math.max(-1,math.min(1,dz))))
end
