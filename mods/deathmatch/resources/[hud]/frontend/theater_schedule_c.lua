local target, material, font, rows
local width, height = 1536, 256
local ink = tocolor(30, 25, 23)

local function bindDisplay()
    local graphics = getResourceFromName("skygfx")
    if not isElement(material) and isElement(target) and graphics and getResourceState(graphics) == "running" then
        material = exports.skygfx:createTheaterScheduleMaterial(target)
    end
end

local function drawDisplay()
    target = isElement(target) and target or dxCreateRenderTarget(width, height, false)
    if not target or not dxSetRenderTarget(target, true) then return false end
    font = font or dxCreateFont("arial.ttf", 40, true, "antialiased") or "default-bold"
    local normalScale = font == "default-bold" and 3.1 or 1
    local previousBlend = dxGetBlendMode()
    dxSetBlendMode("blend")
    dxDrawRectangle(0, 0, width, height, tocolor(245, 238, 220))
    for index = 1, 2 do
        dxDrawRectangle(0, index * 84 + 2, width, 2, tocolor(190, 180, 162))
    end
    for index, row in ipairs(rows) do
        local top = 2 + (index - 1) * 84
        local title = utf8.upper(row.title)
        local scale = normalScale
        local limit = row.weekday and 1090 or 1197
        local textWidth = dxGetTextWidth(title, scale, font)
        if textWidth > limit then
            scale = math.max(normalScale * .74, normalScale * limit / textWidth)
            if dxGetTextWidth(title, scale, font) > limit then
                local suffix = "..."
                local available = limit - dxGetTextWidth(suffix, scale, font)
                title = fitDialogText(title, available, {scale = scale, face = font}) .. suffix
            end
        end
        dxDrawText(title, 39, top, 1236, top + 84, ink, scale, font, "left", "center", true)
        dxDrawText(row.weekday and (row.weekday.." "..row.time) or row.time, row.weekday and 1138 or 1256, top, 1496, top + 84, ink, normalScale, font, "right", "center", true)
    end
    dxSetBlendMode(previousBlend)
    dxSetRenderTarget()
    bindDisplay()
    return isElement(material)
end

function setTheaterScheduleDisplay(schedule,venue)
    if venue=="miata" then return SetMiataMarqueeRows(schedule) end
    if schedule == false then
        if isElement(material) then destroyElement(material) end
        if isElement(target) then destroyElement(target) end
        material, target, rows = nil, nil, nil
        return true
    end
    rows = schedule
    return drawDisplay()
end

addEventHandler("onClientRestore", root, function(cleared)
    if rows and (cleared or not isElement(material)) then drawDisplay() end
end)

addEventHandler("onClientResourceStart", root, function(resource)
    if rows and getResourceName(resource) == "skygfx" then drawDisplay() end
end)

addEventHandler("onClientResourceStop", resourceRoot, function()
    setTheaterScheduleDisplay(false)
end, false)
