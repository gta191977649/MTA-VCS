local schedules={}

local function presentSchedule()
    local frontend = getResourceFromName("frontend")
    if frontend and getResourceState(frontend) == "running" then
        for venue,rows in pairs(schedules) do exports.frontend:setTheaterScheduleDisplay(rows,venue) end
    end
end

addEvent("vcs:onTheaterSchedule", true)
addEventHandler("vcs:onTheaterSchedule", resourceRoot, function(rows,venue)
    schedules[venue or "vice"] = rows
    local frontend=getResourceFromName("frontend")
    if frontend and getResourceState(frontend)=="running" then
        exports.frontend:setTheaterScheduleDisplay(rows,venue)
    end
end, false)

addEventHandler("onClientResourceStart", root, function(resource)
    if resource == getThisResource() then
        triggerServerEvent("vcs:requestTheaterSchedule", resourceRoot)
    elseif getResourceName(resource) == "frontend" then
        presentSchedule()
    end
end)

addEventHandler("onClientResourceStop", resourceRoot, function()
    local frontend = getResourceFromName("frontend")
    if frontend and getResourceState(frontend) == "running" then
        for venue in pairs(schedules) do exports.frontend:setTheaterScheduleDisplay(false,venue) end
    end
end, false)
