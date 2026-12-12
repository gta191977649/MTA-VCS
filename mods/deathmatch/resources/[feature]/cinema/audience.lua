-- Pedestrians share the server's seat reservations with paying spectators.
local audience={}

local function freeSeat(ped,guest)
    local exiting=guest.hall.exitingSeats
    if exiting and exiting[guest.place.index]==ped then exiting[guest.place.index]=nil end
    if guest.show.seats[guest.place.index]==ped then
        guest.show.seats[guest.place.index]=nil
        guest.show.guests=guest.show.guests-1
    end
end

local function removeGuest(ped,atPublicWaypoint)
    local guest=audience[ped]
    if not guest then return end
    audience[ped]=nil
    freeSeat(ped,guest)
    if not isElement(ped) then return end
    local traffic=getResourceFromName("npchlc_traffic")
    if not traffic or getResourceState(traffic)~="running" then return end
    if not isPedDead(ped) then
        exports.npc_hlc:clearNPCTasks(ped)
        setPedAnimation(ped,false)
        setElementFrozen(ped,guest.frozen)
        setElementCollisionsEnabled(ped,guest.collisions)
        if not atPublicWaypoint then setElementPosition(ped,unpack(guest.pickup)) end
    end
    exports.npchlc_traffic:releaseTrafficPed(ped)
    if guest.layout.localModels and isElement(ped) then destroyElement(ped) end
end

local function walk(ped,previous,points,reverse)
    for i=1,#points do
        local point=points[reverse and #points+1-i or i]
        if previous[1]~=point[1] or previous[2]~=point[2] then
            exports.npc_hlc:addNPCTask(ped,{"walkAlongLine",previous[1],previous[2],previous[3],
                point[1],point[2],point[3],.7,.18})
        end
        previous=point
    end
    return previous
end

local function admit(hall,show)
    local cfg=hall.config
    local layout=cfg.audience
    local available={}
    for _,place in ipairs(layout.seats) do
        if not show.seats[place.index] and not (hall.exitingSeats and hall.exitingSeats[place.index]) then
            available[#available+1]=place
        end
    end
    if #available==0 then return end
    local place=available[math.random(#available)]
    local start=math.random(#layout.sources)
    local ped,area
    for i=1,#layout.sources do
        area=layout.sources[(start+i-2)%#layout.sources+1]
        if area.area then
            local a=area.area
            ped=exports.npchlc_traffic:acquireTrafficPedInArea(a[1],a[2],a[3],a[4],area.entrance[3],
                cfg.interior,cfg.dimension,true,false,false)
        end
        if ped then break end
    end
    -- Quiet hours can leave the mall without a free civilian. Enrol a shopper
    -- on a public concourse and return them to normal traffic after the show.
    local models=layout.shopperModels or layout.localModels
    if not ped and models then
        for i=1,#layout.sources do
            area=layout.sources[(start+i-2)%#layout.sources+1]
            local point=area.spawn
            if point and (not layout.localModels or #getElementsWithinRange(point[1],point[2],point[3],1.5,"ped",cfg.interior,cfg.dimension)==0) then
                local model=models[math.random(#models)]
                ped=exports.npchlc_traffic:createTrafficScriptPed(model,point[1],point[2],point[3],
                    cfg.interior,cfg.dimension)
                if ped then break end
            end
        end
    end
    if not ped then return end
    local entrance=area.entrance
    local pickup={getElementPosition(ped)}
    local seat=cfg.seats[place.index]
    audience[ped]={hall=hall,show=show,layout=layout,place=place,seat=seat,entrance=area.exit or entrance,
        pickup=pickup,frozen=isElementFrozen(ped),collisions=getElementCollisionsEnabled(ped),
        phase="enter",deadline=getTickCount()+120000}
    show.seats[place.index]=ped
    show.guests=(show.guests or 0)+1
    exports.npc_hlc:setNPCWalkSpeed(ped,"walk")
    exports.npc_hlc:addNPCTask(ped,{"walkToPos",entrance[1],entrance[2],entrance[3],1})
    local last=area.approach and walk(ped,entrance,area.approach) or entrance
    last=walk(ped,last,layout.route)
    walk(ped,last,place.approach)
end

local function finishWalk(ped,guest)
    local leaving=guest.phase=="leave"
    local stop=leaving and guest.exitPoint or guest.place.approach[#guest.place.approach]
    local x,y,z=getElementPosition(ped)
    if getDistanceBetweenPoints3D(x,y,z,unpack(stop))>1.1 then return end
    if leaving then removeGuest(ped,true) return end
    local seat=guest.seat
    setElementCollisionsEnabled(ped,false)
    setElementPosition(ped,unpack(seat.position))
    setElementRotation(ped,0,0,seat.heading,"default",true)
    setElementFrozen(ped,true)
    setPedAnimation(ped,"PED","SEAT_idle",-1,true,false,false,true)
    guest.phase="seated"
end

local function leaveSeat(ped,guest,now)
    freeSeat(ped,guest)
    setPedAnimation(ped,false)
    setElementFrozen(ped,false)
    local approach=guest.place.approach
    setElementPosition(ped,unpack(approach[#approach]))
    setElementCollisionsEnabled(ped,true)
    guest.phase,guest.deadline="leave",now+85000
    guest.lastX,guest.lastY=nil,nil
    local last=walk(ped,approach[#approach],approach,true)
    local route=guest.layout.route
    if guest.layout.exitRoute then
        last=walk(ped,last,{route[#route]})
        guest.exitPoint=walk(ped,last,guest.layout.exitRoute)
    else
        last=walk(ped,last,route,true)
        guest.exitPoint=walk(ped,last,{guest.entrance})
    end
end

function DismissCinemaAudience(show)
    local departures={}
    for ped,guest in pairs(audience) do
        if guest.show==show then
            if guest.phase=="seated" then
                local approach=guest.place.approach
                local route=guest.layout.route
                local last=route[#route]
                local distance=0
                for _,point in ipairs(approach) do
                    distance=distance+getDistanceBetweenPoints3D(last[1],last[2],last[3],unpack(point))
                    last=point
                end
                departures[#departures+1]={ped=ped,guest=guest,distance=distance}
            else removeGuest(ped) end
        end
    end
    -- Clear the seats nearest the shared aisle first so shorter paths cannot catch up.
    table.sort(departures,function(a,b) return a.distance<b.distance end)
    local now=getTickCount()
    for index,departure in ipairs(departures) do
        local guest=departure.guest
        guest.hall.exitingSeats=guest.hall.exitingSeats or {}
        guest.hall.exitingSeats[guest.place.index]=departure.ped
        guest.phase,guest.leaveAt="waitingExit",now+(index-1)*4000
    end
end

function MakeRoomForTicket(hall,show)
    if show.sold+(show.guests or 0)<=#hall.config.seats then return end
    for ped,guest in pairs(audience) do
        if guest.show==show then removeGuest(ped) return end
    end
end

local function nearby(cfg)
    local entrance=cfg.audience.route[1]
    return #getElementsWithinRange(entrance[1],entrance[2],entrance[3],65,"player",cfg.interior,cfg.dimension)>0
end

setTimer(function()
    local now=getTickCount()
    for ped,guest in pairs(audience) do
        if guest.layout.localModels and not nearby(guest.hall.config) then
            removeGuest(ped,true)
        elseif guest.phase=="waitingExit" then
            if now>=guest.leaveAt then leaveSeat(ped,guest,now) end
        elseif guest.phase~="seated" then
            local x,y=getElementPosition(ped)
            if not guest.lastX or (x-guest.lastX)^2+(y-guest.lastY)^2>.25 then
                guest.lastX,guest.lastY,guest.movedAt=x,y,now
            end
            if exports.npc_hlc:getNPCTaskCount(ped)==0 then finishWalk(ped,guest) end
            if audience[ped] and guest.phase~="seated" and (now>=guest.deadline or now-guest.movedAt>12000) then
                local gate=guest.layout.route[1]
                local inside=guest.layout.route[2]
                local inMall=(x-(gate[1]+inside[1])*.5)*(inside[1]-gate[1])
                    +(y-(gate[2]+inside[2])*.5)*(inside[2]-gate[2])<=0
                removeGuest(ped,inMall)
            end
        end
    end
    for _,halls in pairs(CinemaHalls) do
        for _,hall in pairs(halls) do
            local layout=hall.config.audience
            local show=hall.active or hall.queue[1]
            if layout and show and (not show.nextGuest or now>=show.nextGuest) then
                show.nextGuest=now+math.random(4500,9500)
                show.crowd=show.crowd or math.random(layout.minimum,layout.maximum)
                local count=show.guests or 0
                local admitting=hall.active and show.finish-exports.datetime:getTimestamp()>120 or not hall.active and GetCinemaCountdown(show)<=120000
                if admitting and count<show.crowd and #hall.config.seats-show.sold-count>layout.reserve
                    and (layout.shopperModels or nearby(hall.config)) then
                    admit(hall,show)
                end
            end
        end
    end
end,1000,0)

addEventHandler("onResourceStop",resourceRoot,function()
    for ped in pairs(audience) do removeGuest(ped) end
end)
addEventHandler("onPedWasted",root,function() removeGuest(source) end)
addEventHandler("onElementDestroy",root,function()
    local guest=audience[source]
    if guest then freeSeat(source,guest) audience[source]=nil end
end)
