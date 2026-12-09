local sessions, nextToken = {}, 0
local dataKey = "phone.preferences"

local function sync(player, account)
    local previous = sessions[player]
    if not account or isGuestAccount(account) then
        sessions[player] = nil
        triggerClientEvent(player, "phone:account", resourceRoot, false)
        return
    end
    if not previous or previous.account ~= account then
        nextToken = nextToken + 1
        sessions[player] = {account=account, token=nextToken}
    end
    local saved = getAccountData(account, dataKey)
    triggerClientEvent(player, "phone:account", resourceRoot, sessions[player].token, saved and fromJSON(saved))
end

addEvent("phone:sync", true)
addEventHandler("phone:sync", resourceRoot, function() sync(client, getPlayerAccount(client)) end, false)
addEventHandler("onPlayerLogin", root, function(_, account) sync(source, account) end)
addEventHandler("onPlayerLogout", root, function() sync(source, nil) end)
addEventHandler("onPlayerQuit", root, function() sessions[source] = nil end)
addEventHandler("onPlayerWasted", root, function()
    if sessions[source] then sessions[source].round = nil end
end)

local function current(player, token)
    local session = sessions[player]
    if session and session.token == token and session.account == getPlayerAccount(player) then return session end
end

addEvent("phone:preferences", true)
addEventHandler("phone:preferences", resourceRoot, function(token, theme, ringtone, keypad, importing)
    local session = current(client, token)
    if not session or type(theme) ~= "number" or theme%1 ~= 0 or theme < 1 or theme > 12
        or type(ringtone) ~= "number" or ringtone%1 ~= 0 or ringtone < 1 or ringtone > 12
        or type(keypad) ~= "boolean" then return end
    if importing and getAccountData(session.account, dataKey) then return end
    local ok = setAccountData(session.account, dataKey, toJSON({theme=theme,ringtone=ringtone,keypad=keypad},true))
    triggerClientEvent(client, "phone:preferencesSaved", resourceRoot, token, ok, importing == true)
end, false)

local function publish(player, session)
    local round = session.round
    local app, state = round.app, round.state
    local score = app.score(state)
    if score ~= nil and not round.recorded then
        round.recorded = exports.account:recordPhoneScore(player, round.id, score)
        if not round.recorded then
            triggerClientEvent(player, "phone:saveError", resourceRoot, session.token)
        end
    elseif score == nil then round.recorded = false end
    triggerClientEvent(player, "phone:board", resourceRoot, session.token, round.sequence,
        app.snapshot and app.snapshot(state) or state)
end

local keys = {arrow_l=true,arrow_r=true,arrow_u=true,arrow_d=true,space=true,z=true}
addEvent("phone:game", true)
addEventHandler("phone:game", resourceRoot, function(token, sequence, command, value)
    local session = current(client, token)
    if not session or type(sequence) ~= "number" then return end
    local app = type(value) == "string" and PhoneApps.get(value)
    if command == "scores" and app and app.score then
        local rows, best = exports.account:getPhoneScores(client, value)
        triggerClientEvent(client, "phone:scores", resourceRoot, token, sequence, rows, best)
    elseif command == "play" and app and app.score and not isPedDead(client) then
        session.round = {app=app,id=value,state=app.open(),sequence=sequence,last=getTickCount()}
        publish(client, session)
    elseif session.round and session.round.sequence == sequence then
        local round = session.round
        if command == "close" then session.round = nil
        elseif command == "key" and keys[value] and round.app.input(round.state, value) then
            publish(client, session)
        end
    end
end, false)

setTimer(function()
    local now = getTickCount()
    for player,session in pairs(sessions) do
        local round = session.round
        if round and round.app.update then
            local elapsed = math.max(0, math.min(250, now-round.last))
            round.last = now
            if round.app.update(round.state, elapsed) then publish(player, session) end
        end
    end
end, 50, 0)
