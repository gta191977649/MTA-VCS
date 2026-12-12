local tickets, booths, browsing = {}, {}, {}
local function send(p,event,...)
    triggerClientEvent(p,"cinema:"..event,resourceRoot,...)
end
local function inScope(p,cfg)
    return getElementInterior(p)==cfg.interior and getElementDimension(p)==cfg.dimension
end
local function near(p,point,radius)
    local x,y,z=getElementPosition(p)
    return (x-point[1])^2+(y-point[2])^2+(z-point[3])^2<=radius^2
end
local function atBooth(p,id)
    return Cinemas[id] and not isPedDead(p) and not isPedInVehicle(p) and inScope(p,Cinemas[id])
        and isElementWithinColShape(p,booths[id])
end
local function menu(p,venue)
    browsing[p]=venue
    send(p,"menu",venue,GetCinemaListings(venue))
end
local function status(p,t)
    local hall=CinemaHalls[t.venue][t.hall]
    local busy={}
    for i in pairs(t.show.seats) do busy[tostring(i)]=true end
    for i in pairs(hall.exitingSeats or {}) do busy[tostring(i)]=true end
    local playing=hall.active==t.show
    local admit=playing or not hall.active and hall.queue[1]==t.show
    send(p,"status",t.show.id,t.show.time,t.show.weekday,admit,busy,
        playing,GetCinemaClock())
end
function RefreshCinemaTickets(venue)
    for p,id in pairs(browsing) do
        if id==venue and atBooth(p,id) then menu(p,id) end
    end
    for p,t in pairs(tickets) do
        if t.venue==venue then status(p,t) end
    end
end

local function stand(p,t)
    if t.seat then
        t.show.seats[t.seat]=nil
        local cfg=Cinemas[t.venue].halls[t.hall]
        setPedAnimation(p,false)
        setElementFrozen(p,t.frozen)
        setElementCollisionsEnabled(p,t.collisions)
        if not isPedDead(p) and inScope(p,cfg) and not isPedInVehicle(p) then
            setElementPosition(p,unpack(cfg.seats[t.seat].exit))
        end
    end
    -- Seat ownership ends immediately; the ticket remains usable for this show.
    t.seat=nil
end

local function release(p,reason,refund)
    local t=tickets[p]
    if not t then return end
    tickets[p]=nil
    t.show.sold=t.show.sold-1
    stand(p,t)
    if refund then givePlayerMoney(p,t.price) end
    if reason then
        send(p,"closed",t.show.id,reason..(refund and (" Here's your $"..t.price.." back.") or ""))
    end
    if getResourceState(getThisResource())=="running" then RefreshCinemaTickets(t.venue) end
end

function EndCinemaShow(show)
    DismissCinemaAudience(show)
    for p,t in pairs(tickets) do
        if t.show==show then release(p,"That's the end of the show.",false) end
    end
end
local function remote(name,fn)
    addEvent("cinema:"..name,true)
    addEventHandler("cinema:"..name,resourceRoot,function(...)
        if client and source==resourceRoot then fn(client,...) end
    end,false)
end
remote("browse",function(p,venue)
    if atBooth(p,venue) and not tickets[p] then menu(p,venue) end
end)
remote("dismiss",function(p) browsing[p]=nil end)
remote("buy",function(p,venue,hallId,id)
    if tickets[p] or browsing[p]~=venue or not atBooth(p,venue) then return end
    UpdateCinemaProgram()
    local hall=CinemaHalls[venue][hallId]
    if not hall then return end
    local show=hall.active and hall.active.id==id and hall.active or nil
    for _,candidate in ipairs(hall.queue) do if candidate.id==id then show=candidate break end end
    if not show or show.sold>=#hall.config.seats then
        menu(p,venue)
        send(p,"notice","That show's no longer available. Pick another one.")
        return
    end
    local price=Cinemas[venue].price
    if getPlayerMoney(p)<price or not takePlayerMoney(p,price) then
        send(p,"notice","You'll need $"..price.." for a ticket.")
        return
    end
    local t={venue=venue,hall=hallId,show=show,price=price}
    tickets[p],browsing[p]=t,nil
    show.sold=show.sold+1
    MakeRoomForTicket(hall,show)
    send(p,"ticket",venue,hallId,id,show.film)
    RefreshCinemaTickets(venue)
end)
remote("sit",function(p,id,index)
    UpdateCinemaProgram()
    local t=tickets[p]
    if not t or t.show.id~=id or t.seat or isPedDead(p) or isPedInVehicle(p) then return end
    local hall=CinemaHalls[t.venue][t.hall]
    local seat=hall.config.seats[index]
    if (hall.active or hall.queue[1])~=t.show or not seat or not inScope(p,hall.config) or not near(p,seat.position,1.75) then return end
    if GetCinemaAuditoriumDistance(hall.config,getElementPosition(p))>0 then return end
    if t.show.seats[index] or hall.exitingSeats and hall.exitingSeats[index] then
        status(p,t) send(p,"notice","That seat is taken.") return
    end
    t.seat,t.show.seats[index]=index,p
    t.frozen,t.collisions=isElementFrozen(p),getElementCollisionsEnabled(p)
    setElementCollisionsEnabled(p,false)
    setElementPosition(p,unpack(seat.position))
    setElementRotation(p,0,0,seat.heading,"default",true)
    setElementFrozen(p,true)
    setPedAnimation(p,"PED","SEAT_idle",-1,true,false,false,true)
    send(p,"seated",id,index)
    RefreshCinemaTickets(t.venue)
end)
remote("leave",function(p,id)
    local t=tickets[p]
    if not t or t.show.id~=id then return end
    if t.seat then
        stand(p,t)
        send(p,"standing",id)
        RefreshCinemaTickets(t.venue)
    elseif atBooth(p,t.venue) and exports.datetime:getTimestamp()<t.show.start then
        release(p,"Changed your mind?",true)
    end
end)
addEventHandler("onResourceStart",resourceRoot,function()
    for id,site in pairs(Cinemas) do
        for _,hall in pairs(site.halls) do
            local staff=hall.projectionist
            if staff then
                local ped=createPed(staff.model,unpack(staff.position))
                if ped then
                    setElementInterior(ped,hall.interior)
                    setElementDimension(ped,hall.dimension)
                    setPedRotation(ped,staff.heading)
                    setElementCollisionsEnabled(ped,false)
                    setElementFrozen(ped,true)
                    setPedAnimation(ped,"INT_OFFICE","OFF_Sit_Type_Loop",-1,true,false,false,true)
                    addEventHandler("onPedDamage",ped,function() cancelEvent() end)
                end
            end
        end
        local c=site.counter
        local marker=exports.marker:createMarker(c[1],c[2],c[3]-.93,"cylinder",1.25,237,130,180,185)
        local ped=createPed(site.clerk.model,unpack(site.clerk.position))
        setPedRotation(ped,site.clerk.heading)
        setElementFrozen(ped,true)
        local col=createColSphere(c[1],c[2],c[3],1.45)
        booths[id]=col
        for _,e in ipairs({ped,col,marker}) do
            setElementInterior(e,site.interior)
            setElementDimension(e,site.dimension)
        end
        addEventHandler("onPedDamage",ped,cancelEvent)
        addEventHandler("onColShapeHit",col,function(p,matching)
            if matching and getElementType(p)=="player" and not tickets[p] and atBooth(p,id) then menu(p,id) end
        end)
        addEventHandler("onColShapeLeave",col,function(p)
            if browsing[p]==id then browsing[p]=nil send(p,"hideMenu") end
        end)
    end
    setTimer(function()
        for p,t in pairs(tickets) do
            local cfg=Cinemas[t.venue].halls[t.hall]
            if t.seat and (not inScope(p,cfg) or not near(p,cfg.seats[t.seat].position,2)) then
                stand(p,t)
                send(p,"standing",t.show.id)
            end
            if exports.datetime:getTimestamp()>=t.show.finish then release(p,"The show has ended.",false)
            else status(p,t) end
        end
    end,2000,0)
end)
addEventHandler("onPlayerWasted",root,function() local t=tickets[source] if t then release(source,"You missed the rest of the show.",exports.datetime:getTimestamp()<t.show.start) end end)
addEventHandler("onPlayerQuit",root,function()
    browsing[source]=nil
    local t=tickets[source]
    if t then release(source,nil,exports.datetime:getTimestamp()<t.show.start) end
end,true,"high+10")
addEventHandler("onResourceStop",resourceRoot,function()
    for p in pairs(tickets) do release(p,nil,true) end
    for venue,site in pairs(Cinemas) do if site.publishSchedule then site.publishSchedule({}) end end
end)
