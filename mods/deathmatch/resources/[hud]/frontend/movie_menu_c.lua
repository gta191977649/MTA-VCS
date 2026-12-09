-- Mission 12 draws four centred text lines over the Clymenus TV screen.
local menu
function Hud.movieMenuActive() return menu ~= nil end
local colors = {{237,130,180}, {237,130,180}, {30,255,255}, {30,255,255}}
local rows = {5, 30, 45, 60}

function setMovieMenu(volume, character, title, part)
    local owner = Hud.owner()
    if volume == false then
        if menu and menu.owner == owner then
            menu = nil
            Hud.updateCinematicPresentation()
        end
        return true
    end
    if type(volume) ~= "string" or type(character) ~= "string" or
        type(title) ~= "string" or type(part) ~= "string" then return false end
    menu = {owner = owner}
    for i, text in ipairs({volume, character, title, part}) do
        menu[i] = {text = text, style = {face = "gametext", align = "center",
            nativeScale = i == 1 and 0.8 or 0.6, color = colors[i], maxLines = 1}}
    end
    Hud.updateCinematicPresentation()
    return true
end

Hud.onRender(function(screen)
    if not menu then return end
    local _, sx, sy = CWidescreenSupport:playerHud()
    sx, sy = sx / screen.scale, sy / screen.scale
    local x, y = screen.width / 2, 101 * sy
    Hud.rect(screen, x - 85*sx, y, 170*sx, 80*sy, {0,0,0}, 200/255)
    for i, line in ipairs(menu) do
        Hud.text(screen, line, x, y + rows[i]*sy, 166*sx, 1)
    end
end, "movieMenu")

addEventHandler("onClientResourceStop", root, function(stopped)
    if menu and menu.owner == getResourceName(stopped) then
        menu = nil
        Hud.updateCinematicPresentation()
    end
end)
