-- The auditorium's pre-show card is a world texture, rendered only when the countdown changes.
function drawCinemaWaitingScreen(target,title,seconds,showTime)
    if type(title)~="string" or type(seconds)~="number" or type(showTime)~="string" then return false end
    if not isElement(target) then
        target=dxCreateRenderTarget(960,540,false)
        if not target then return false end
        setElementParent(target,getResourceDynamicElementRoot(sourceResource or getThisResource()))
    end
    if not dxSetRenderTarget(target,true) then return false end
    dxDrawRectangle(0,0,960,540,tocolor(22,25,31))
    local function centered(text,y,size,color)
        local width=CFont:width(text,size,"gametext")
        if not width then return end
        local scale=math.min(1,880/math.max(1,width))
        CFont:draw(text,"gametext",(960-width*scale)/2,y,size,color,nil,scale)
    end
    centered(title,200,66,tocolor(243,232,208))
    centered("Showing at "..showTime,284,45,tocolor(240,163,183))
    local time=string.format("The lights go down in %d:%02d",math.floor(seconds/60),seconds%60)
    centered(time,344,34,tocolor(243,232,208))
    dxSetRenderTarget()
    return target
end

local clockOwner,showTime,gameMinute,minuteLength,sampledAt
function setCinemaClock(value,clock,rate)
    local owner=Hud.owner()
    if value==false then
        if owner==clockOwner then clockOwner,showTime=nil,nil end
        return true
    end
    if not Hud.isCinematicOwner(owner) then return false end
    if type(clock)~="number" or type(rate)~="number" or rate<1 then return false end
    if value~=true and (type(value)~="string" or not value:match("^%d%d:%d%d$")) then return false end
    clockOwner,showTime=owner,type(value)=="string" and value or nil
    gameMinute,minuteLength,sampledAt=clock,rate,getTickCount()
    return true
end

addEventHandler("onClientRender",root,function()
    if not clockOwner or not Hud.isCinematicOwner(clockOwner) or not Hud.baseUiVisible() then return end
    local w,h=guiGetScreenSize()
    local size=22*math.min(w/960,h/600)
    local minute=math.floor(gameMinute+(getTickCount()-sampledAt)/minuteLength)%1440
    local time=string.format("%02d:%02d",math.floor(minute/60),minute%60)
    if showTime then time="Showing since "..showTime.."     "..time end
    local width=CFont:width(time,size,"gametext")
    if width then CFont:draw(time,"gametext",w-size-width,size*.45,size,tocolor(225,220,213)) end
end)
addEventHandler("onClientResourceStop",root,function(res)
    if getResourceName(res)==clockOwner then clockOwner,showTime=nil,nil end
end)
