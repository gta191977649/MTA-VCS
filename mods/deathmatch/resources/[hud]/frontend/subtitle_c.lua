local style = {face = "gametext", nativeScale = 0.55, align = "center", maxLines = 4}

local cinematicStyle = {face = "gametext", nativeScale = 0.55, align = "center", valign = "bottom", maxLines = 4}

function showCaptionForPlayer(text, timer)
    local duration = Hud.number(timer, 1000)
    if duration < 0 then return false end
    if duration == 0 then duration = nil end
    return Hud.set("caption", text, duration, style)
end

function hideCaptionForPlayer(onlyCaller)
    return Hud.clear("caption",onlyCaller==true and Hud.owner() or nil)
end

addEvent("showClientCaption", true)
addEventHandler("showClientCaption", localPlayer, showCaptionForPlayer, false)
addEvent("hideClientCaption", true)
addEventHandler("hideClientCaption", localPlayer, hideCaptionForPlayer, false)

Hud.onRender(function(screen, now)
    local entry, opacity = Hud.message("caption", now)
    if entry then
        local _, sx, sy = CWidescreenSupport:playerHud()
        local y = 221 * sy / screen.scale
        if Hud.isCinematicOwner(entry.owner) then
            entry.style = cinematicStyle
            local inset = Hud.cinematicInset(screen.width * screen.scale, screen.height * screen.scale)
            y = screen.height - (inset + 7 * sy) / screen.scale
        else
            entry.style = style
        end
        Hud.text(screen, entry, screen.width / 2, y, 432 * sx / screen.scale, opacity)
    end
end,"caption")
