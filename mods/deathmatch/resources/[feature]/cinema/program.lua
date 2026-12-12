CinemaHalls={}
local published={}
local listeners={}
local nextUpdate=0
local durationsReady=false

function GetCinemaCountdown(show)
    return math.max(0,(show.start-exports.datetime:getTimestamp())*1000)
end
function GetCinemaClock()
    local date=exports.datetime:getDateTime()
    return date.hour*60+date.minute+date.second/60,60000
end

local function buildCalendar(hall,now)
    if not hall.cycleLength then
        hall.cycleLength=0
        hall.slots={}
        for i,film in ipairs(hall.config.program) do
            local duration=CinemaProgram.intro.seconds+CinemaProgram.films[film].seconds
            local slot=60*math.ceil((duration+CinemaProgram.intermissionSeconds)/60)
            hall.slots[i]=slot
            hall.cycleLength=hall.cycleLength+slot
        end
    end
    local first=math.floor(now/hall.cycleLength)*hall.cycleLength
    if hall.first==first then return end
    hall.first=first
    local calendar,byStart={},{}
    local stamp=first
    -- Keep the next full rotation on sale and reuse all existing reservations.
    for cycle=1,2 do
        for i,film in ipairs(hall.config.program) do
            local date=exports.datetime:getDateTime(stamp)
            local show=hall.byStart[stamp] or {id=stamp,start=stamp,film=film,sold=0,seats={},
                finish=stamp+CinemaProgram.intro.seconds+CinemaProgram.films[film].seconds,
                time=("%02d:%02d"):format(date.hour,date.minute),weekday=date.weekdayName}
            calendar[#calendar+1],byStart[stamp]=show,show
            stamp=stamp+hall.slots[i]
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
    if Cinemas[venue].hallOrder then
        for _,id in ipairs(Cinemas[venue].hallOrder) do
            local hall=CinemaHalls[venue][id]
            local show=hall.active or hall.queue[1]
            if not show then return end
            local title=CinemaProgram.films[show.film].title
            rows[#rows+1]={title=(hall.active and "► " or "")..title,time=show.time,weekday=show.weekday}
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
    if not durationsReady then return end
    local now=exports.datetime:getTimestamp()
    if now>=nextUpdate-.5 and now<nextUpdate then return end
    nextUpdate=now+.25
    local dirty=false
    for venue,halls in pairs(CinemaHalls) do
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
addEventHandler("onResourceStart",resourceRoot,function()
    for venue,site in pairs(Cinemas) do
        CinemaHalls[venue],published[venue]={},{}
        for id,cfg in pairs(site.halls) do
            cfg.program=cfg.program or CinemaProgram.rotation
            assert(#cfg.program>0 and #cfg.seats>0,"Empty auditorium: "..id)
            for _,film in ipairs(cfg.program) do
                assert(CinemaProgram.films[film],"Unknown film in "..id..": "..tostring(film))
            end
            CinemaHalls[venue][id]={config=cfg,queue={},byStart={}}
        end
    end
    LoadCinemaDurations(function()
        durationsReady=true
        UpdateCinemaProgram()
        setTimer(UpdateCinemaProgram,250,0)
    end)
end)
addEventHandler("onResourceStart",root,function(res)
    if getResourceName(res)=="vcs" then for venue in pairs(CinemaHalls) do marquee(venue) end end
end)

addEvent("cinema:requestProgram",true)
addEventHandler("cinema:requestProgram",resourceRoot,function()
    if client and source==resourceRoot then
        listeners[client]=true
        triggerClientEvent(client,"cinema:program",resourceRoot,published)
    end
end,false)
addEventHandler("onPlayerQuit",root,function() listeners[source]=nil end)
