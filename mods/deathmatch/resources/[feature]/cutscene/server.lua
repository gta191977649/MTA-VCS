local viewers = {}
local sequence = 0

local function finish(player, notify)
    local session = viewers[player]
    if not session then return end
    viewers[player] = nil
    if isElement(player) then
        setElementFrozen(player, false)
        if notify then triggerClientEvent(player, "cutscene:closed", resourceRoot, session.token) end
    end
end

addEvent("cutscene:request", true)
addEventHandler("cutscene:request", resourceRoot, function()
    if not client or viewers[client] or isElementFrozen(client)
        or not MovieTheater.inRange(client) or getElementData(client, "house:presentation")
        or not exports.house:isPlayerSafeHouseOwner(client, "clymenus") then return end
    sequence = sequence + 1
    viewers[client] = {token = sequence, dimension = getElementDimension(client)}
    setElementFrozen(client, true)
    triggerClientEvent(client, "cutscene:opened", resourceRoot, sequence)
end, false)

addEvent("cutscene:leave", true)
addEventHandler("cutscene:leave", resourceRoot, function(token)
    if client and viewers[client] and viewers[client].token == token then finish(client, false) end
end, false)

for _, event in ipairs({"onPlayerWasted", "onPlayerLogout", "traffic:onPlayerBusted"}) do
    addEventHandler(event, root, function() finish(source, true) end)
end
addEventHandler("onPlayerQuit", root, function() viewers[source] = nil end)
addEventHandler("onResourceStop", resourceRoot, function()
    for player in pairs(viewers) do finish(player, false) end
end)
setTimer(function()
    for player, session in pairs(viewers) do
        if not MovieTheater.inRange(player) or getElementDimension(player) ~= session.dimension
            or not getElementData(player, "house:owned:clymenus") then finish(player, true) end
    end
end, 500, 0)
