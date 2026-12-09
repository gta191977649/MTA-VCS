local session, selected, prompt, pendingAt
local controls = {"fire","aim_weapon","enter_exit","action","jump","sprint","crouch","forwards",
    "backwards","left","right","next_weapon","previous_weapon"}
local volumeStarts = {}
for index, movie in ipairs(CutsceneCatalog) do
    if not volumeStarts[movie.volume] then volumeStarts[movie.volume] = index end
end

local function canOpen()
    return MovieTheater.inRange(localPlayer) and getElementData(localPlayer, "house:owned:clymenus")
        and not getElementData(localPlayer, "house:presentation") and not isElementFrozen(localPlayer)
        and not isCursorShowing() and not isMainMenuActive() and not exports.frontend:isMenuVisible()
        and not exports.frontend:getCinematicPresentation().active
end

local function displayMovie()
    local movie = CutsceneCatalog[selected]
    local ui = exports.frontend
    ui:setMovieMenu(ui:getVcsText(movie.volumeKey) or ("Video Memoirs "..movie.volume),
        ui:getVcsText(movie.characterKey) or movie.character, ui:getVcsText(movie.titleKey) or movie.missionTitle,
        ui:getVcsText(movie.partKey) or movie.part)
end

local function televisionCamera()
    setCameraInterior(MovieTheater.interior)
    setCameraMatrix(260.55,-172.64,28.89, 261.48,-173.01,28.92)
end

local function showSelection()
    session.mode = "menu"
    televisionCamera()
    displayMovie()
    exports.frontend:showTextBox("LEFT/RIGHT: choose a movie. UP/DOWN: change volume.~n~SPACE: watch. F: exit.", 0, false)
end

local function closeTelevision(notify)
    local previous = session
    if not previous then return end
    session, selected, pendingAt = nil, nil, nil
    CancelMovieDownload()
    if IsCutsceneRunning() then StopCutscene("cancelled") end
    local ui = getResourceFromName("frontend")
    if ui and getResourceState(ui) == "running" then
        exports.frontend:setMovieMenu(false)
        exports.frontend:showTextBox(false)
    end
    setElementAlpha(localPlayer, previous.alpha)
    for _, control in ipairs(previous.enabled) do toggleControl(control, true) end
    if not isPedDead(localPlayer) and getElementInterior(localPlayer) == MovieTheater.interior and
        getElementDimension(localPlayer) == previous.dimension then
        setCameraInterior(previous.cameraInterior)
        if isElement(previous.cameraTarget) then setCameraTarget(previous.cameraTarget)
        else setCameraMatrix(unpack(previous.cameraMatrix)) end
    else
        setCameraInterior(getElementInterior(localPlayer))
        setCameraTarget(localPlayer)
    end
    if notify then triggerServerEvent("cutscene:leave", resourceRoot, previous.token) end
end

local function requestTelevision()
    if session or pendingAt or not canOpen() then return end
    pendingAt = getTickCount()
    triggerServerEvent("cutscene:request", resourceRoot)
end
addCommandHandler("watchtv", requestTelevision, false)
bindKey("e", "down", "watchtv")

addEvent("cutscene:opened", true)
addEventHandler("cutscene:opened", resourceRoot, function(token)
    if session or not pendingAt or not MovieTheater.inRange(localPlayer) then
        triggerServerEvent("cutscene:leave", resourceRoot, token)
        return
    end
    pendingAt, prompt = nil, false
    session = {token=token, alpha=getElementAlpha(localPlayer), enabled={}, dimension=getElementDimension(localPlayer),
        cameraInterior=getCameraInterior(), cameraTarget=getCameraTarget(), cameraMatrix={getCameraMatrix()}}
    for _, control in ipairs(controls) do
        if isControlEnabled(control) then
            table.insert(session.enabled, control)
            toggleControl(control, false)
        end
    end
    setElementAlpha(localPlayer, 0)
    selected = 1
    showSelection()
end, false)

local function playMovie()
    local owner = session
    owner.mode = "loading"
    exports.frontend:setMovieMenu(false)
    exports.frontend:showTextBox("Loading "..CutsceneCatalog[selected].missionTitle..". Press F to return.", 0, false)
    local function finished(reason)
        if session ~= owner then return end
        showSelection()
        if reason == "error" then
            exports.frontend:showTextBox("This movie could not be loaded. Choose another movie or press F to exit.", 5500)
        end
    end
    local movie = CutsceneCatalog[selected]
    local function loaded(success, message)
        if session ~= owner or owner.mode ~= "loading" then return end
        if success then
            owner.mode = "playing"
            exports.frontend:showTextBox(false)
            success, message = StartCutscene(movie, finished)
        end
        if not success then
            outputDebugString("cutscene: "..tostring(message), 2)
            finished("error")
        end
    end
    local ok, message = RequestMovieAssets(movie, loaded)
    if not ok then loaded(false, message) end
end

local function selectMovie(direction, volume)
    if volume then
        local nextVolume = (CutsceneCatalog[selected].volume - 1 + direction) % #volumeStarts + 1
        selected = volumeStarts[nextVolume]
    else
        selected = (selected - 1 + direction) % #CutsceneCatalog + 1
    end
    displayMovie()
end

local function handleControl(action)
    if not session then return end
    if session.mode == "loading" then
        if action == "exit" then CancelMovieDownload(); showSelection() end
    elseif session.mode == "playing" then
        if action == "watch" or action == "exit" then StopCutscene("skipped") end
    elseif action == "watch" then playMovie()
    elseif action == "exit" then closeTelevision(true)
    elseif action == "next" then selectMovie(1, false)
    elseif action == "previous" then selectMovie(-1, false)
    elseif action == "volumeup" then selectMovie(-1, true)
    elseif action == "volumedown" then selectMovie(1, true)
    end
end

local keys = {arrow_l="previous", arrow_r="next", arrow_u="volumeup", arrow_d="volumedown", space="watch", f="exit"}
local held, lastRepeat
addEventHandler("onClientKey", root, function(key, down)
    if not session or not keys[key] then return end
    cancelEvent()
    if not down then
        if held == key then held = nil end
        return
    end
    if isChatBoxInputActive() or isConsoleActive() or isMainMenuActive() then return end
    if held == key then return end
    held, lastRepeat = key, getTickCount()
    handleControl(keys[key])
end)
addEventHandler("onClientPreRender", root, function()
    if not session or not held or not getKeyState(held) then held = nil return end
    if session.mode == "menu" and held:sub(1,6) == "arrow_" and getTickCount()-lastRepeat >= 150 then
        lastRepeat = getTickCount()
        handleControl(keys[held])
    end
end)
addCommandHandler("movie", function(_, action) handleControl(action) end, false)

addEvent("cutscene:closed", true)
addEventHandler("cutscene:closed", resourceRoot, function(token)
    if session and session.token == token then closeTelevision(false) end
end, false)
setTimer(function()
    if session then
        if getElementDimension(localPlayer) ~= session.dimension or not MovieTheater.inRange(localPlayer) then closeTelevision(true) end
        return
    end
    if pendingAt and getTickCount()-pendingAt > 2500 then pendingAt = nil end
    local show = canOpen() and true or false
    if show == prompt then return end
    prompt = show
    if show then exports.frontend:showTextBox("Press E to watch Video Memoirs.", 0)
    else exports.frontend:showTextBox(false) end
end, 250, 0)

addEventHandler("onClientPlayerWasted", localPlayer, function() closeTelevision(true) end)
addEventHandler("onClientResourceStop", resourceRoot, function() closeTelevision(false) end, false)
