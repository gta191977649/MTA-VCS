-- A receiver is shared only within one instance of its room.
local rooms,viewers,requests={},{},{}
local sequence=0
local function allowed(p,set)
    return not set.house or exports.house:isPlayerSafeHouseOwner(p,set.house)
end

local function update(room,cue)
    local set=room.set
    local controller=room.queue[1]
    local channel=controller and set.channels[room.index] or false
    local function send(p,state,effect)
        triggerClientEvent(p,"tv:signal",resourceRoot,set.id,state,effect,controller==p,room.dimension)
    end
    for p in pairs(room.listeners) do
        if not isElement(p) then
            room.listeners[p]=nil
        elseif not controller or getElementInterior(p)~=set.interior
            or getElementDimension(p)~=room.dimension or Television.Distance(p,set.screen.center)>set.range then
            send(p,false,not controller and getElementDimension(p)==room.dimension and "off" or false)
            room.listeners[p]=nil
        elseif cue then
            send(p,channel,cue)
        end
    end
    if not controller then rooms[room.key]=nil return end
    for _,p in ipairs(getElementsByType("player")) do
        if not room.listeners[p] and getElementInterior(p)==set.interior and getElementDimension(p)==room.dimension
            and Television.Distance(p,set.screen.center)<=set.range then
            room.listeners[p]=true
            send(p,channel,cue=="on" and cue or false)
        end
    end
end

local function leave(p,quit)
    local session=viewers[p]
    if not session then return end
    local room=session.room
    viewers[p]=nil
    room.used[session.index]=nil
    for i,owner in ipairs(room.queue) do
        if owner==p then table.remove(room.queue,i) break end
    end
    if quit then
        room.listeners[p]=nil
    else
        local place=room.set.places[session.index]
        if not place.standing then setPedAnimation(p,false) end
        setElementCollisionsEnabled(p,session.collisions)
        setElementFrozen(p,false)
        if place.exit and not isPedDead(p) and not isPedInVehicle(p)
            and getElementInterior(p)==room.set.interior and getElementDimension(p)==room.dimension
            and Television.Distance(p,place.position)<1.5 then
            setElementPosition(p,unpack(place.exit))
        end
        triggerClientEvent(p,"tv:closed",resourceRoot,session.token)
    end
    update(room,"owner")
end

local function findPlace(p,room)
    local best,score
    for i,place in ipairs(room.set.places) do
        if not room.used[i] then
            local distance=Television.Distance(p,place.position)+(place.standing and 1000 or 0)
            if not score or distance<score then best,score=i,distance end
        end
    end
    return best
end

addEvent("tv:watch",true)
addEventHandler("tv:watch",resourceRoot,function(id)
    local p,set=client,Television.sets[id]
    if not p or not set or viewers[p] or isElementFrozen(p) or not Television.InRange(p,set) then return end
    local now=getTickCount()
    if requests[p] and now-requests[p]<400 then return end
    requests[p]=now
    if not allowed(p,set) then return end
    local dim=getElementDimension(p)
    local key=id..":"..dim
    local room=rooms[key] or {key=key,set=set,dimension=dim,index=1,used={},listeners={},queue={}}
    local index=findPlace(p,room)
    if not index then triggerClientEvent(p,"tv:full",resourceRoot) return end
    rooms[key]=room
    room.queue[#room.queue+1]=p
    room.used[index]=p
    sequence=sequence+1
    viewers[p]={room=room,index=index,token=sequence,collisions=getElementCollisionsEnabled(p)}
    local place=set.places[index]
    if not place.standing then setElementCollisionsEnabled(p,false) end
    setElementPosition(p,unpack(place.position))
    setElementRotation(p,0,0,place.heading,"default",true)
    setElementFrozen(p,true)
    if not place.standing then setPedAnimation(p,"PED","SEAT_idle",-1,true,false,false,true) end
    triggerClientEvent(p,"tv:opened",resourceRoot,id,index,sequence)
    update(room,#room.queue==1 and "on" or "owner")
end,false)

addEvent("tv:control",true)
addEventHandler("tv:control",resourceRoot,function(token,step)
    local session=viewers[client]
    if not session or token~=session.token then return end
    if step==0 then leave(client) return end
    local room=session.room
    local now=getTickCount()
    if room.queue[1]~=client or (step~=1 and step~=-1) or room.last and now-room.last<350 then return end
    room.last=now
    room.index=(room.index+step-1)%#room.set.channels+1
    update(room,"tune")
end,false)

for _,event in ipairs({"onPlayerWasted","traffic:onPlayerBusted","onPlayerLogout"}) do
    addEventHandler(event,root,function() leave(source) end,true,"high+30")
end
addEventHandler("onPlayerQuit",root,function()
    requests[source]=nil
    leave(source,true)
    for _,room in pairs(rooms) do room.listeners[source]=nil end
end)
addEventHandler("onResourceStop",resourceRoot,function()
    for p in pairs(viewers) do leave(p) end
end,false)
setTimer(function()
    for p,s in pairs(viewers) do
        local set=s.room.set
        if getElementDimension(p)~=s.room.dimension or getElementInterior(p)~=set.interior
            or isPedDead(p) or isPedInVehicle(p) or not allowed(p,set)
            or Television.Distance(p,set.places[s.index].position)>1.5 then leave(p) end
    end
    for _,room in pairs(rooms) do update(room) end
end,500,0)
