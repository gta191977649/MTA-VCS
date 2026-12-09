PhoneSettings = {
    theme = 1, ringtone = 1, keypad = true,
    themes = {
        {label="Badger", color=tocolor(121,154,143)}, {label="Midnight", color=tocolor(125,154,188)},
        {label="Amber", color=tocolor(255,191,0)}, {label="Pinky", color=tocolor(255,192,203)},
        {label="Sky Blue", color=tocolor(135,206,235)}, {label="Whiz", image="whiz", animated=true},
        {label="Sprunk", image="sprunk"}, {label="Cluckin Bell", image="cluckin"},
        {label="Burger Shot", image="bugershot"}, {label="Rusty", image="rusty"},
        {label="P.R Bubblegum 1", image="princess_1"}, {label="P.R Bubblegum 2", image="princess_2"}
    },
    ringtones = {
        {label="Default", file="default.mp3"}, {label="109", file="109.wav"},
        {label="Solo", file="SOLO.wav"}, {label="Swingit", file="SWINGIT.wav"},
        {label="Waltz", file="KATJASWALTZ.wav"}, {label="Cool Room", file="COOLROOM.wav"},
        {label="Credit Check", file="CREDITCHECK.wav"}, {label="Drive", file="DRIVE.wav"},
        {label="Funkin Time", file="FUNKINTIME.wav"}, {label="Get Down", file="GETDOWN.wav"},
        {label="Into Something", file="INTOSOMETHING.wav"}, {label="The One for Me", file="THEONEFORME.wav"}
    }
}
local prefs = PhoneSettings
local file = "@settings.xml"
local texture, preview, alert, alertTimer

function prefs.stopPreview()
    if isElement(preview) then stopSound(preview) end
    preview = nil
end

function prefs.playRingtone()
    prefs.stopPreview()
    preview = playSound("sfx/ringtones/" .. prefs.ringtones[prefs.ringtone].file)
end

function prefs.playAlert()
    if isTimer(alertTimer) then killTimer(alertTimer) end
    if isElement(alert) then stopSound(alert) end
    alert = playSound("sfx/ringtones/" .. prefs.ringtones[prefs.ringtone].file)
    if alert then
        alertTimer = setTimer(function()
            if isElement(alert) then stopSound(alert) end
            alert = nil
        end, 2000, 1)
    end
end

local function loadWallpaper()
    if isElement(texture) then destroyElement(texture) end
    local theme = prefs.themes[prefs.theme]
    texture = theme.image and dxCreateTexture("theme/" .. theme.image .. ".png", "argb", false, "clamp")
end

function prefs.set(key, value)
    prefs[key] = value
    if key == "theme" then loadWallpaper() end
    triggerServerEvent("phone:preferences", resourceRoot, prefs.token, prefs.theme, prefs.ringtone, prefs.keypad)
end

function prefs.drawWallpaper(x, y, w, h)
    local theme = prefs.themes[prefs.theme]
    if texture and theme.animated then
        local frame = math.floor(getTickCount() / 100) % 54
        dxDrawImageSection(x, y, w, h, frame % 9 * 144, math.floor(frame / 9) * 192, 144, 192, texture)
    elseif texture then dxDrawImage(x, y, w, h, texture)
    else dxDrawRectangle(x, y, w, h, theme.color or prefs.themes[1].color) end
end

function prefs.loadAccount(token, saved)
    prefs.token = token
    prefs.theme, prefs.ringtone, prefs.keypad = 1, 1, true
    if saved then
        prefs.theme = prefs.themes[saved.theme] and saved.theme or 1
        prefs.ringtone = prefs.ringtones[saved.ringtone] and saved.ringtone or 1
        prefs.keypad = saved.keypad ~= false
    elseif token then
        local xml = xmlLoadFile(file)
        if xml then
            local theme, ringtone = tonumber(xmlNodeGetAttribute(xml,"theme")), tonumber(xmlNodeGetAttribute(xml,"ringtone"))
            prefs.theme = prefs.themes[theme] and theme or 1
            prefs.ringtone = prefs.ringtones[ringtone] and ringtone or 1
            prefs.keypad = xmlNodeGetAttribute(xml,"keypad") ~= "false"
            xmlUnloadFile(xml)
            triggerServerEvent("phone:preferences", resourceRoot, token, prefs.theme, prefs.ringtone, prefs.keypad, true)
        end
    end
    loadWallpaper()
end

function prefs.stopAlert()
    if isTimer(alertTimer) then killTimer(alertTimer) end
    if isElement(alert) then stopSound(alert) end
    alert, alertTimer = nil, nil
end

addEvent("phone:preferencesSaved", true)
addEventHandler("phone:preferencesSaved", resourceRoot, function(token, ok, imported)
    if prefs.token ~= token then return end
    if not ok then exports.frontend:showTextBox("Phone settings could not be saved.", 3500)
    elseif imported and fileExists(file) then fileDelete(file) end
end, false)
