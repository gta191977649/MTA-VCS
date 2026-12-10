-- Club dancers use the same server tick origin for their show.
addEvent("audiozone:requestClock", true)
addEventHandler("audiozone:requestClock", resourceRoot, function()
    if client and source == resourceRoot then
        triggerClientEvent(client, "audiozone:clock", resourceRoot, getTickCount() % 4294967296)
    end
end)
