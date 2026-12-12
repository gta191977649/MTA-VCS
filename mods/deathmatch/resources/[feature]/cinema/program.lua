CinemaHalls={}
local published={}
local listeners={}
local nextUpdate=0
local cycles={}

function GetCinemaCountdown(show)
    return math.max(0,(show.start-exports.datetime:getTimestamp())*1000)
end
function GetCinemaClock()
    local date=exports.datetime:getDateTime()
    return date.hour*60+date.minute+date.second/60,60000
end

-- Build an immutable timetable from measured durations, independent of
-- startup time or attendance. Each auditorium has its own ready minute.
local function buildRotation(site)
    local intro=CinemaProgram.intro.seconds
    if not intro then return end
    local order=site.hallOrder
    local rooms,free={},{}
    for i,id in ipairs(order) do
        local pending={}
        for _,film in ipairs(site.halls[id].program) do
            local movie=CinemaProgram.films[film]
            if not movie.seconds then return end
            pending[#pending+1]={film=film,file=movie.file,duration=intro+movie.seconds}
        end
        rooms[i]={pending=pending,ready=(i-1)*60,slots={}}
    end
    local length=0
    while true do
        local chosen,index,at
        for _,room in ipairs(rooms) do
            for j,slot in ipairs(room.pending) do
                local start=math.max(room.ready,free[slot.file] or 0)
                -- Keep the exact configured order for a single auditorium.
                -- Stable iteration breaks ties by room and playlist order.
                if not at or start<at or (start==at and (room.ready<chosen.ready
                    or (room.ready==chosen.ready and slot.duration>chosen.pending[index].duration))) then
                    chosen,index,at=room,j,start
                end
                if #rooms==1 then break end
            end
        end
        if not chosen then break end
        local slot=table.remove(chosen.pending,index)
        slot.offset=at
        chosen.slots[#chosen.slots+1]=slot
        local finish=at+slot.duration
        free[slot.file]=60*math.ceil(finish/60)
        chosen.ready=60*math.ceil((finish+CinemaProgram.intermissionSeconds)/60)
        length=math.max(length,chosen.ready)
    end
    return length,rooms
end

local function buildCalendar(hall,now)
    local first=math.floor(now/hall.cycleLength)*hall.cycleLength
    if hall.first==first then return end
    hall.first=first
    local calendar,byStart={},{}
    -- Keep the next full rotation on sale and reuse all existing reservations.
    for cycle=0,1 do
        for _,slot in ipairs(hall.slots) do
            local stamp=first+cycle*hall.cycleLength+slot.offset
            local date=exports.datetime:getDateTime(stamp)
            local show=hall.byStart[stamp] or {id=stamp,start=stamp,film=slot.film,sold=0,seats={},
                finish=stamp+slot.duration,time=("%02d:%02d"):format(date.hour,date.minute),weekday=date.weekdayName}
            calendar[#calendar+1],byStart[stamp]=show,show
        end
    end
    for start,show in pairs(hall.byStart) do
        if not byStart[start] and show~=hall.active and show.sold>0 then EndCinemaShow(show) end
    end
    hall.calendar,hall.byStart=calendar,byStart
end

function GetCinemaListings(venue)
    local rows={}
    for id,hall in pairs(CinemaHalls[venue]) do
        local function add(show)
            table.insert(rows,{id=show.id,hall=id,film=show.film,minute=show.start,time=show.time,
                weekday=show.weekday,playing=show==hall.active,full=show.sold>=#hall.config.seats})
        end
        if hall.active then add(hall.active) end
        for _,show in ipairs(hall.queue) do add(show) end
    end
    table.sort(rows,function(a,b)
        if a.minute==b.minute then return a.hall<b.hall end
        return a.minute<b.minute
    end)
    return rows
end

local function marquee(venue)
    local fn=Cinemas[venue].publishSchedule
    if not fn then return end
    local rows={}
    local order=Cinemas[venue].hallOrder
    if #order>1 then
        local seen={}
        -- Reserve all playing titles before filling any of the preview rows.
        for _,id in ipairs(order) do
            local show=CinemaHalls[venue][id].active
            if show then seen[CinemaProgram.films[show.film].title]=true end
        end
        for _,id in ipairs(order) do
            local hall=CinemaHalls[venue][id]
            local show=hall.active or hall.queue[1]
            if not show then return end
            local title=CinemaProgram.films[show.film].title
            local label=hall.active and "► "..title or seen[title] and "NEXT SHOW" or title
            seen[title]=true
            rows[#rows+1]={title=label,time=show.time,weekday=show.weekday}
        end
        fn(rows)
        return
    end
    for i,show in ipairs(GetCinemaListings(venue)) do
        local title=CinemaProgram.films[show.film].title
        if show.playing then title="► "..title end
        rows[i]={title=title,time=show.time,weekday=show.weekday}
        if i==3 then break end
    end
    fn(rows)
end
function UpdateCinemaProgram()
    local now=exports.datetime:getTimestamp()
    if now>=nextUpdate-.5 and now<nextUpdate then return end
    nextUpdate=now+.25
    local dirty=false
    for venue in pairs(cycles) do
        local halls=CinemaHalls[venue]
        local changed=false
        for id,hall in pairs(halls) do
            buildCalendar(hall,now)
            local active,queue=nil,{}
            for _,show in ipairs(hall.calendar) do
                if now>=show.start and now<show.finish then active=show
                elseif show.start>now then
                    table.insert(queue,show)
                    if #queue==#hall.config.program then break end
                end
            end
            if hall.active~=active or hall.queue[1]~=queue[1] then
                local previous=hall.active
                hall.active,hall.queue=active,queue
                if previous then EndCinemaShow(previous) end
                local show=active or queue[1]
                published[venue][id]=show and {film=show.film,start=show.start,finish=show.finish,
                    label=show.weekday.." "..show.time,introSeconds=CinemaProgram.intro.seconds} or nil
                changed=true
            end
        end
        if changed then marquee(venue) RefreshCinemaTickets(venue) dirty=true end
    end
    if dirty then
        for p in pairs(listeners) do triggerClientEvent(p,"cinema:program",resourceRoot,published) end
    end
end
local function prepareVenues()
    for venue,site in pairs(Cinemas) do
        if not cycles[venue] then
            local length,rooms=buildRotation(site)
            if length then
                for i,id in ipairs(site.hallOrder) do
                    local hall=CinemaHalls[venue][id]
                    hall.slots,hall.cycleLength=rooms[i].slots,length
                end
                cycles[venue]=length
                nextUpdate=0
            end
        end
    end
    UpdateCinemaProgram()
end

addEventHandler("onResourceStart",resourceRoot,function()
    for venue in pairs(CinemaProgram.venues) do
        assert(Cinemas[venue],"Missing cinema layout: "..venue)
    end
    for venue,site in pairs(Cinemas) do
        CinemaHalls[venue],published[venue]={},{}
        for id,cfg in pairs(site.halls) do
            CinemaHalls[venue][id]={config=cfg,queue={},byStart={}}
        end
    end
    LoadCinemaDurations(prepareVenues)
    setTimer(UpdateCinemaProgram,250,0)
end)
addEventHandler("onResourceStart",root,function(res)
    if getResourceName(res)=="vcs" then for venue in pairs(cycles) do marquee(venue) end end
end)

addEvent("cinema:requestProgram",true)
addEventHandler("cinema:requestProgram",resourceRoot,function()
    if client and source==resourceRoot then
        listeners[client]=true
        triggerClientEvent(client,"cinema:program",resourceRoot,published)
    end
end,false)
addEventHandler("onPlayerQuit",root,function() listeners[source]=nil end)
