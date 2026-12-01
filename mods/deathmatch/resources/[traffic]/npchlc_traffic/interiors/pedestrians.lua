function createInteriorPed(model, x, y, z, heading, interior, dimension)
    local ped = createPed(model, x, y, z, heading)
    if not ped then return false end
    if setElementInterior(ped, interior) and setElementDimension(ped, dimension) then return ped end
    destroyElement(ped)
    return false
end

function isInteriorMapRunning()
    local map = getResourceFromName("vcs")
    return map and getResourceState(map) == "running"
end

function bindInteriorPopulation(enter, leave)
    addEventHandler("onClientElementInteriorChange", localPlayer, enter)
    addEventHandler("onClientElementDimensionChange", localPlayer, enter)
    addEventHandler("onClientResourceStart", root, function(resource)
        if resource == getThisResource() or getResourceName(resource) == "vcs" then enter() end
    end)
    addEventHandler("onClientResourceStop", root, function(resource)
        if resource == getThisResource() or getResourceName(resource) == "vcs" then leave() end
    end)
end
