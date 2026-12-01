local started = getTickCount()

addEvent("npchlc_traffic:requestClubClock", true)
addEventHandler("npchlc_traffic:requestClubClock", resourceRoot, function()
    if source ~= resourceRoot or not client then return end
    for _,key in ipairs({4017,4005}) do
        if getElementInterior(client)==exports.vcs:resolveInteriorScope(1,key) then
            triggerClientEvent(client,"npchlc_traffic:clubClock",resourceRoot,(getTickCount()-started)%4294967296,key)
            break
        end
    end
end)
