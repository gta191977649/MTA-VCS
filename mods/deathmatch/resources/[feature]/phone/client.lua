local menus = {
    home = {{label = "Phonebook", target = "contacts"}, {label = "Navigation", target = "navigation"},
        {label = "Music player", target = "music"}, {label = "Game", target = "games"},
        {label = "Settings", target = "settings"}},
    games = PhoneApps.menu,
    appMenu = {{label="Play",target="play"}, {label="High Score",target="scores"}},
    contacts = {{label = "Mechanic", target = "calling"}},
    navigation = {{label = "Find my vehicle", target = "locate"}}
}
local parent = {game = "appMenu", gameLoading = "appMenu", scores = "appMenu", appMenu = "games", games = "home", contacts = "home", navigation = "home", calling = "contacts", vehicles = "contacts", music = "home",
    stations = "music", player = "music", settings = "home", themes = "settings", ringtones = "settings"}
local page, rows, selected, pickup, ring, tone
local serial = 0
local gameId, gameSelection

local function stopCall()
    if isTimer(pickup) then killTimer(pickup) end
    if isTimer(ring) then killTimer(ring) end
    if isElement(tone) then stopSound(tone) end
    pickup, ring, tone = nil, nil, nil
end

local function showPage(name, items)
    page, rows, selected = name, items or menus[name] or {}, 1
end

local station, previewStation, radioState, nextSample = nil, nil, {}, 0
local function tune(item)
    nextSample, radioState = 0, {}
    if not item then
        exports.radio:stopRadioReceiver()
        return true
    end
    return exports.radio:tunePortableRadio(item.id)
end

local function endPreview()
    if not previewStation then return end
    previewStation = nil
    if not tune(station) then station = nil end
end

local function showSettings()
    showPage("settings", {
        {label="Theme: " .. PhoneSettings.themes[PhoneSettings.theme].label, target="themes"},
        {label="Ringtone: " .. PhoneSettings.ringtones[PhoneSettings.ringtone].label, target="ringtones"},
        {label="Keypad tones: " .. (PhoneSettings.keypad and "On" or "Off"), target="keypad"}
    })
end

local function showMusic()
    showPage("music", {{label="Stations", target="stations"}, {label="Now playing", target="player"}})
end

local function stationList()
    local list = {}
    for _, entry in ipairs(exports.radio:getRadioStations()) do
        if entry.id ~= 0 then list[#list+1] = {label=entry.name, id=entry.id} end
    end
    return list
end

local function playStation(item)
    if previewStation ~= item and not tune(item) then
        station, previewStation = nil, nil
        exports.frontend:showTextBox("Station unavailable.", 3500)
        return
    end
    station, previewStation = item, nil
    showPage("player")
end

local function skipStation(step)
    local list = stationList()
    for i,item in ipairs(list) do
        if station and item.id == station.id then
            playStation(list[(i-1+step) % #list+1])
            return
        end
    end
    if list[1] then playStation(list[1]) end
end

addEventHandler("radio:receiverUnavailable", resourceRoot, function(id)
    if previewStation and previewStation.id == id then endPreview()
    elseif station and station.id == id then station = nil end
    exports.frontend:showTextBox("Station unavailable.", 3500)
end, false)

local function render()
    if page == "player" and station and getTickCount() >= nextSample then
        radioState = exports.radio:getRadioReceiverStatus() or {}
        nextSample = getTickCount() + 90
    end
    drawPhone(page, rows, selected, station, radioState, previewStation)
end

function isPhoneVisible() return page ~= nil end

function openPhone()
    if not PhoneSettings.token then
        exports.frontend:showTextBox("Log in to use your phone.", 3500)
        return false
    end
    if page then return true end
    if isPedDead(localPlayer) or not exports.frontend:isGameplayUiVisible() or exports.frontend:getVisibleMenu()
        or exports.frontend:isPlayerDialogVisible() then return false end
    showPage("home")
    addEventHandler("onClientRender", root, render)
    return true
end

local function leaveGame()
    if page == "game" or page == "gameLoading" then
        triggerServerEvent("phone:game", resourceRoot, PhoneSettings.token, serial, "close")
        PhoneApps.close()
    end
end

function closePhone()
    if not page then return false end
    leaveGame()
    stopCall()
    PhoneSettings.stopPreview()
    endPreview()
    serial = serial + 1
    removeEventHandler("onClientRender", root, render)
    page, rows = nil, nil
    return true
end

addEvent("phone:account", true)
addEventHandler("phone:account", resourceRoot, function(token, preferences)
    if token ~= PhoneSettings.token then
        closePhone()
        stopCall()
        clearPhoneNotifications()
        if station then station = nil; tune(nil) end
    end
    PhoneSettings.loadAccount(token, preferences)
end, false)
addEventHandler("onClientResourceStart", resourceRoot, function()
    triggerServerEvent("phone:sync", resourceRoot)
end)

local mechanicLines = {
    greeting = {
        "I'm on the clock, what you want, some wheels?",
        "What you need Boss, some wheels? I can bring em round!",
        "You need somethin', huh? One of your rides? Let me know!",
        "You callin' for some wheels? I'm Johnny-on-the-spot, I'll hook ya up!",
        "You're through to your garage, you, errr, need me to bring you a ride?",
    },
    refusal = {
        "Arr, I can't bring it right now Boss.",
        "You gonna have to do it out for now, I can't get it over there.",
        "I can't get your ride over there right now.",
    },
    delivered = {
        "It's on the way!",
        "It's comin' at ya!",
        "I'll bring it to ya.",
        "I'll get there as soon as I can.",
    },
    empty = {
        "This is your garage...your empty garage. Not much I can do for ya.",
        "Not much I can do over here Boss, there's no rides in the garage.",
        "I'd love to help, but we're all outta rides here.",
    },
}

local function showMechanicCaption(lineGroup)
    local lines = mechanicLines[lineGroup]
    exports.frontend:showCaptionForPlayer(lines[math.random(#lines)], 5000)
end

local function feedback(text, lineGroup)
    closePhone()
    if lineGroup then showMechanicCaption(lineGroup) end
    exports.frontend:showTextBox(text, 5000)
end

local function answer()
    stopCall()
    local choices, counts = {}, {}
    local vehicles = exports.personal_vehicle:getPlayerPersonalVehicles() or {}
    for _, vehicle in ipairs(vehicles) do counts[vehicle.model] = (counts[vehicle.model] or 0) + 1 end
    for _, vehicle in ipairs(vehicles) do
        local name = exports.personal_vehicle:getPersonalVehicleName(vehicle.model)
        if counts[vehicle.model] > 1 then name = ("%s #%d"):format(name, vehicle.id) end
        choices[#choices + 1] = {label = name, id = vehicle.id}
    end
    if #choices == 0 then
        feedback("You have no personal vehicles.", "empty")
        return
    end
    showPage("vehicles", choices)
    showMechanicCaption("greeting")
end

local function dial()
    stopCall()
    showPage("calling")
    tone = playSFX("script", 8, 0, false)
    ring = setTimer(function()
        if isElement(tone) then stopSound(tone) end
        tone = playSFX("script", 70, 1, false)
    end, 3000, 2)
    pickup = setTimer(answer, 8000, 1)
end

local function request(service, id)
    serial = serial + 1
    showPage("waiting")
    triggerServerEvent("phone:service", resourceRoot, serial, service, id)
end

local messages = {
    delivered = {"Your personal vehicle has been delivered.", "delivered"},
    nearby = {"Your personal vehicle is already nearby.", "refusal"},
    occupied = {"Someone is using your personal vehicle.", "refusal"},
    noRoad = {"There is no clear road nearby.", "refusal"},
    unavailable = {"That vehicle is no longer in your garage."},
    busy = {"Your garage is busy. Try again in a moment."},
    failed = {"Your personal vehicle could not be delivered.", "refusal"},
    located = {"Your personal vehicle is marked on the radar."},
    arrived = {"Your personal vehicle is right here."},
    locatorFailed = {"Your personal vehicle could not be marked."},
    missing = {"You have no active personal vehicle."}
}
addEvent("phone:result", true)
addEventHandler("phone:result", resourceRoot, function(sequence, result)
    if page == "waiting" and serial == sequence and messages[result] then
        feedback(unpack(messages[result]))
    end
end, false)

local function scoreLabel(value)
    if gameId == "maze" then return -value .. " steps" end
    if gameId == "minesweeper" then return value .. " cells" end
    if gameId == "go" then return ("%+.1f pts"):format(value/2) end
    return value .. (value == 1 and " pt" or " pts")
end

addEvent("phone:board", true)
addEventHandler("phone:board", resourceRoot, function(token, sequence, state)
    if token ~= PhoneSettings.token or sequence ~= serial then return end
    if page == "gameLoading" then PhoneApps.open(gameId, state); showPage("game")
    elseif page == "game" then PhoneApps.setState(state) end
end, false)

addEvent("phone:scores", true)
addEventHandler("phone:scores", resourceRoot, function(token, sequence, ranking, best)
    if token ~= PhoneSettings.token or sequence ~= serial or page ~= "scores" then return end
    local list = {}
    if not ranking then list[1] = {label="Scores unavailable"}
    elseif #ranking == 0 then list[1] = {label="No scores yet"}
    else
        list[1] = {label="Your best: " .. (best and scoreLabel(best) or "--")}
        for rank,record in ipairs(ranking) do
            list[#list+1] = {label=("%d. %s  %s"):format(rank, record.name, scoreLabel(record.score))}
        end
    end
    showPage("scores", list)
end, false)

addEvent("phone:saveError", true)
addEventHandler("phone:saveError", resourceRoot, function(token)
    if token == PhoneSettings.token then exports.frontend:showTextBox("Game score could not be saved.",3500) end
end, false)

local function confirm()
    if page == "scores" or page == "gameLoading" then return end
    if page == "player" then
        if station then station = nil; tune(nil)
        else showPage("stations", stationList()) end
        return
    end
    local item = rows[selected]
    if not item then return end
    if item.app then
        gameId, gameSelection = item.app, selected
        showPage("appMenu")
        return
    end
    if page == "appMenu" then
        if not PhoneApps.get(gameId).score and item.target == "play" then
            PhoneApps.open(gameId); showPage("game")
            return
        end
        serial = serial+1
        if item.target == "scores" and not PhoneApps.get(gameId).score then
            showPage("scores", {{label="No scores yet"}})
            return
        end
        showPage(item.target == "play" and "gameLoading" or "scores", {{label="Loading..."}})
        triggerServerEvent("phone:game", resourceRoot, PhoneSettings.token, serial, item.target, gameId)
        return
    end
    if page == "themes" then PhoneSettings.set("theme", selected); return end
    if page == "ringtones" then
        PhoneSettings.set("ringtone", selected)
        PhoneSettings.playRingtone()
        return
    end
    if page == "stations" then playStation(item); return end
    if item.target == "settings" then showSettings(); return end
    if item.target == "music" then showMusic(); return end
    if item.target == "stations" then showPage("stations", stationList()); return end
    if item.target == "themes" or item.target == "ringtones" then
        showPage(item.target, PhoneSettings[item.target])
        selected = page == "themes" and PhoneSettings.theme or PhoneSettings.ringtone
        return
    end
    if item.target == "keypad" then
        PhoneSettings.set("keypad", not PhoneSettings.keypad)
        showSettings()
        selected = 3
        return
    end
    if item.id then request("deliver", item.id)
    elseif item.target == "locate" then request("locate")
    elseif item.target == "calling" then dial()
    else showPage(item.target) end
end

addEventHandler("onClientKey", root, function(key, pressed)
    if not pressed or isChatBoxInputActive() or isConsoleActive() or isMainMenuActive() or guiGetInputEnabled() then return end
    if key == "n" then
        if page then closePhone() else openPhone() end
    elseif not page then return
    elseif key == "f" then
        leaveGame()
        stopCall()
        PhoneSettings.stopPreview()
        endPreview()
        if parent[page] == "settings" then showSettings()
        elseif parent[page] == "music" then showMusic()
        elseif page == "appMenu" then showPage("games"); selected = gameSelection
        elseif parent[page] then showPage(parent[page])
        else closePhone() end
    elseif page == "game" then
        if PhoneApps.get(gameId).score then
            if not (key == "space" or key == "z" or key == "arrow_l" or key == "arrow_r"
                or key == "arrow_u" or key == "arrow_d") then return end
            triggerServerEvent("phone:game", resourceRoot, PhoneSettings.token, serial, "key", key)
        elseif not PhoneApps.input(key) and key ~= "space" then return end
    elseif page == "stations" and key == "arrow_r" then
        local item = rows[selected]
        if item == previewStation then endPreview()
        elseif item then
            previewStation = item
            if not tune(item) then
                endPreview()
                exports.frontend:showTextBox("Station unavailable.", 3500)
            end
        end
    elseif page == "player" and (key == "arrow_l" or key == "arrow_r") then
        skipStation(key == "arrow_l" and -1 or 1)
    elseif key == "space" then confirm()
    elseif key == "arrow_u" then selected = math.max(1, selected - 1)
    elseif key == "arrow_d" then selected = math.max(1, math.min(#rows, selected + 1))
    else return end
    cancelEvent()
    if PhoneSettings.keypad and key ~= "n" and page ~= "ringtones" then playSound(key == "f" and "sfx/back.wav" or "sfx/select.wav") end
end)
addEventHandler("onClientPlayerWasted", localPlayer, function()
    closePhone()
    stopCall()
    station = nil
    tune(nil)
end)
addEventHandler("onClientResourceStop", resourceRoot, closePhone, false)
