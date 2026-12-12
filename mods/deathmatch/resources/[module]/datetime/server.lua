local anchorSecond, anchorTick, offset
local function update()
    local wall=getRealTime()
    local now=getTickCount()
    if wall.timestamp~=anchorSecond then
        anchorSecond,anchorTick=wall.timestamp,now
        local utc=getRealTime(anchorSecond,false)
        local days=(wall.weekday-utc.weekday+3)%7-3
        local shift=(days*1440+(wall.hour-utc.hour)*60+wall.minute-utc.minute)*60
        if shift~=offset then
            offset=shift
            setElementData(resourceRoot,"datetime:offset",shift,"broadcast","deny")
        end
        local h,m=getTime()
        if h~=wall.hour or m~=wall.minute then setTime(wall.hour,wall.minute) end
    end
end

function getTimestamp()
    update()
    return anchorSecond+math.min(.999,(getTickCount()-anchorTick)%4294967296/1000)
end
function getDateTime(stamp)
    if stamp~=nil and type(stamp)~="number" then return false end
    local date=getRealTime(math.floor(stamp or getTimestamp()),true)
    return date and CalendarFields(date)
end

addEvent("datetime:request",true)
addEventHandler("datetime:request",resourceRoot,function(sent)
    if client and source==resourceRoot and type(sent)=="number" then
        triggerClientEvent(client,"datetime:sample",resourceRoot,sent,getTimestamp(),offset)
    end
end,false)
addEventHandler("onResourceStart",resourceRoot,function()
    setMinuteDuration(60000)
    update()
    setTimer(update,100,0)
end)
