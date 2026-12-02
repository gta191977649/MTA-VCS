-- Play the rigid root-frame HAnim track bundled after each hotel rotor clump.
local tracks, active = {}, {}

local function readFloat(bytes, offset)
    local a,b,c,d = bytes:byte(offset, offset+3)
    local exponent = (d%128)*2 + math.floor(c/128)
    local mantissa = a + b*256 + (c%128)*65536
    if exponent == 0 then return 0 end
    return (d >= 128 and -1 or 1)*(1+mantissa/8388608)*2^(exponent-127)
end

local function readAnimation(id)
    local f = fileOpen("zones/interiors/dff/"..id..".dff", true)
    if not f then return end
    local size = fileGetSize(f)
    fileSetPos(f,size-212)
    local bytes = fileRead(f,212)
    fileClose(f)
    if bytes:sub(1,4) ~= string.char(27,0,0,0) or bytes:byte(21) ~= 5 then return end
    local frames = {duration=readFloat(bytes,29)}
    for i=0,4 do
        local offset = 33+i*36
        local angle = math.deg(2*math.atan2(readFloat(bytes,offset+12),readFloat(bytes,offset+16)))
        frames[i+1] = {time=readFloat(bytes,offset),angle=angle}
    end
    return frames
end

local function register(object)
    local id = getElementID(object)
    if not id or not (id=="vi585" or id:match("^vi585_%d+$") or id=="vi4631" or id:match("^vi4631_%d+$")) then return end
    if not tracks[id] then tracks[id] = readAnimation(id) end
    if tracks[id] then active[object] = tracks[id] end
end

local function inHotel()
    return getElementInterior(localPlayer)==getInteriorId("VC_HOTEL")
end

-- A streamed placement can acquire its map ID after the stream-in event.
setTimer(function()
    if inHotel() then
        local x,y,z = getElementPosition(localPlayer)
        for _,object in ipairs(getElementsWithinRange(x,y,z,150,"building",getElementInterior(localPlayer),getElementDimension(localPlayer))) do
            register(object)
        end
    end
end,1000,0)
addEventHandler("onClientElementStreamOut",root,function() active[source]=nil end)
addEventHandler("onClientElementDestroy",root,function() active[source]=nil end)
addEventHandler("onClientPreRender",root,function()
    if not inHotel() then return end
    local seconds = getTickCount()/1000
    for object,frames in pairs(active) do
        local t = seconds % frames.duration
        for i=2,#frames do
            local prev,frame = frames[i-1],frames[i]
            if t < frame.time then
                local u = (t-prev.time)/(frame.time-prev.time)
                setElementRotation(object,0,0,prev.angle+(frame.angle-prev.angle)*u)
                break
            end
        end
    end
end)
