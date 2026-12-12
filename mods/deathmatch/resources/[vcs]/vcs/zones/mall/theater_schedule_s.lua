local schedule = {
    {title = "SHORT DEAL", time = "16:30"},
    {title = "THE SECRET OF MY SHORTNESS", time = "19:00"},
    {title = "LOS SANTOS FOP", time = "21:30"}
}

local schedules={vice=schedule,miata={}}
local viewers={}

function getTheaterSchedule(venue)
    local schedule=schedules[venue or "vice"]
    if not schedule then return false end
    local rows = {}
    for index, row in ipairs(schedule) do
        rows[index] = {title = row.title, time = row.time, weekday = row.weekday}
    end
    return rows
end

function setTheaterSchedule(rows,venue)
    venue=venue or "vice"
    if not schedules[venue] then return false end
    if type(rows) ~= "table" then return false end
    local nextSchedule = {}
    local count = 0
    for index, row in pairs(rows) do
        if index ~= 1 and index ~= 2 and index ~= 3 then return false end
        if type(row) ~= "table" or type(row.title) ~= "string" or type(row.time) ~= "string" then return false end
        local title = row.title:match("^%s*(.-)%s*$")
        local hour, minute = row.time:match("^(%d%d):(%d%d)$")
        if title == "" or #title > 256 or title:find("%c") or not utf8.len(title)
                or not hour or tonumber(hour) > 23 or tonumber(minute) > 59 then return false end
        if row.weekday~=nil and not ({MON=true,TUE=true,WED=true,THU=true,FRI=true,SAT=true,SUN=true})[row.weekday] then return false end
        nextSchedule[index] = {title = title, time = row.time, weekday = row.weekday}
        count = count + 1
    end
    for index = 1, count do
        if not nextSchedule[index] then return false end
    end
    schedules[venue] = nextSchedule
    for player in pairs(viewers) do
        triggerClientEvent(player, "vcs:onTheaterSchedule", resourceRoot, nextSchedule, venue)
    end
    return true
end

addEvent("vcs:requestTheaterSchedule", true)
addEventHandler("vcs:requestTheaterSchedule", resourceRoot, function()
    if client and source == resourceRoot then
        viewers[client]=true
        for venue,rows in pairs(schedules) do
            triggerClientEvent(client, "vcs:onTheaterSchedule", resourceRoot, rows, venue)
        end
    end
end, false)

addEventHandler("onPlayerQuit",root,function() viewers[source]=nil end)
