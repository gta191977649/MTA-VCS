local timestamp, received, offset, pending
local function request()
    pending=getTickCount()
    triggerServerEvent("datetime:request",resourceRoot,pending)
end
addEvent("datetime:sample",true)
addEventHandler("datetime:sample",resourceRoot,function(sent,stamp,shift)
    if sent~=pending then return end
    received=getTickCount()
    timestamp=stamp+math.min(1,(received-sent)%4294967296/2000)
    offset=shift
end,false)
addEventHandler("onClientElementDataChange",resourceRoot,function(key)
    if key=="datetime:offset" then offset=getElementData(resourceRoot,key) end
end,false)
function getTimestamp()
    if not timestamp then return false end
    return timestamp+(getTickCount()-received)%4294967296/1000
end
function getDateTime()
    local now=getTimestamp()
    if not now or not offset then return false end
    return CalendarFields(getRealTime(math.floor(now)+offset,false))
end
local overrides={}
local function updateWorldClock()
    if next(overrides) then return end
    local date=getDateTime()
    if not date then return end
    local h,m=getTime()
    if h~=date.hour or m~=date.minute then setTime(date.hour,date.minute) end
end
function setClockOverride(enabled)
    if not sourceResource or type(enabled)~="boolean" then return false end
    overrides[sourceResource]=enabled or nil
    if not enabled then updateWorldClock() end
    return true
end
addEventHandler("onClientResourceStop",root,function(resource)
    if overrides[resource] then overrides[resource]=nil updateWorldClock() end
end)
addEventHandler("onClientResourceStart",resourceRoot,function()
    request()
    setTimer(request,15000,0)
    setTimer(updateWorldClock,250,0)
end)
addEventHandler("onClientRestore",root,request)
