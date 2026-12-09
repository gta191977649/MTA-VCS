-- Relative geometry and colours from the WTSA handset.
local black = tocolor(0, 0, 0)
local ink = tocolor(0, 0, 0, 200)
local white = tocolor(255, 255, 255, 220)
local letters = {"", "ABC", "DEF", "GHI", "JKL", "MNO", "PQRS", "TUV", "WXYZ"}
local days = {"Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"}
local notices = {}

local fonts = {}
local lastScale, menuLayout

local function round(value)
    return math.floor(value + 0.5)
end

local function screenScale(w, h)
    -- Keep the handset readable at 640x480; limit its footprint on ultrawide displays.
    return math.min(math.max(1, math.min(w / 1024, h / 720)), w / 240, h / 300)
end

local function phoneFont(height)
    height = round(height)
    if not fonts[height] then
        local face = dxCreateFont(":frontend/ahronbd.ttf", math.max(5, round(height / 1.75)), false, "antialiased")
            or "default-bold"
        -- Draw custom glyphs at their native raster size; only scale the built-in fallback.
        local scale = isElement(face) and 1 or height / dxGetFontHeight(1, face)
        fonts[height] = {face = face, scale = scale, height = math.ceil(dxGetFontHeight(scale, face))}
    end
    return fonts[height]
end

local function drawLabel(text, left, top, right, bottom, color, font, align)
    dxDrawText(text, round(left), round(top), round(right), round(bottom), color, font.scale, font.face,
        align or "left", "center", true)
end

local function wrapLabel(text, width, font)
    local lines, line = {}, ""
    for word in text:gmatch("%S+") do
        local joined = line == "" and word or line .. " " .. word
        if dxGetTextWidth(joined, font.scale, font.face) <= width then
            line = joined
        else
            if line ~= "" then lines[#lines+1] = line end
            line = ""
            for i = 1, utf8.len(word) do
                local glyph = utf8.sub(word, i, i)
                if line ~= "" and dxGetTextWidth(line .. glyph, font.scale, font.face) > width then
                    lines[#lines+1] = line
                    line = ""
                end
                line = line .. glyph
            end
        end
    end
    lines[#lines+1] = line
    return lines
end

local lcdPaper, lcdInk = tocolor(169,183,148), tocolor(34,46,34)
local menuOverlay = tocolor(245,245,240,96)
local function drawOptions(rows, selected, preview, left, top, width, height, scale)
    local pad = round(5 * scale)
    local barWidth = math.max(4, round(5 * scale))
    local barX = left + width - barWidth - 1
    local rowRight = barX - math.max(1, round(scale))
    local font = phoneFont(16 * scale)
    local lineHeight = font.height + round(scale)
    if not menuLayout or menuLayout.rows ~= rows or menuLayout.width ~= width or menuLayout.preview ~= preview then
        menuLayout = {rows=rows, width=width, preview=preview, offsets={0}, lines={}, first=1}
        for i, row in ipairs(rows) do
            local text = (row == preview and "> " or "") .. row.label
            local lines = wrapLabel(text, rowRight - left - 2 * pad, font)
            menuLayout.lines[i] = lines
            menuLayout.offsets[i+1] = menuLayout.offsets[i] + #lines * lineHeight + pad
        end
    end
    if #rows == 0 then return end
    local offsets = menuLayout.offsets
    -- Keep the viewport still while moving between visible options.
    local first = math.min(menuLayout.first, selected)
    while first < selected and offsets[selected+1]-offsets[first] > height do first = first+1 end
    menuLayout.first = first
    local last = first
    while last < #rows and offsets[last+2]-offsets[first] <= height do last = last+1 end
    for i = first, last do
        local y = top + offsets[i] - offsets[first]
        local h = offsets[i+1] - offsets[i]
        if i == selected then dxDrawRectangle(left, y, rowRight-left, h, ink) end
        for n, line in ipairs(menuLayout.lines[i]) do
            local lineY = y + pad/2 + (n-1)*lineHeight
            drawLabel(line, left+pad, lineY, rowRight-pad, lineY+lineHeight,
                i == selected and white or black, font)
        end
    end
    local total = offsets[#rows+1]
    if total > height then
        -- Map the actual visible row boundaries (including wrapped lines) to the track.
        local start = round(height*offsets[first]/total)
        local finish = round(height*offsets[last+1]/total)
        local thumb = math.max(2, finish-start)
        dxDrawRectangle(barX, top, barWidth, height, tocolor(0,0,0,50))
        dxDrawRectangle(barX, top+math.min(start,height-thumb), barWidth, thumb, ink)
    end
end

local function drawApp(left, top, width, height, scale)
    local lcd = {x=left, y=top, width=width, height=height}
    local header = round(20*scale)
    local font = phoneFont(15*scale)
    function lcd.title(title, status)
        drawLabel(title,left+3*scale,top,left+width/2,top+header,lcdInk,font)
        drawLabel(status,left+width/2,top,left+width-3*scale,top+header,lcdInk,font,"right")
    end
    function lcd.caption(text,x,y,right)
        drawLabel(text,x,y,right,y+font.height,lcdInk,font)
    end
    function lcd.grid(cols,rows)
        local size = math.floor(math.min((width-6*scale)/cols,(height-header-6*scale)/rows))
        local x = round(left+(width-cols*size)/2)
        local y = round(top+header+(height-header-rows*size)/2)
        local w,h = cols*size,rows*size
        dxDrawRectangle(x-1,y-1,w+2,1,lcdInk)
        dxDrawRectangle(x-1,y+h,w+2,1,lcdInk)
        dxDrawRectangle(x-1,y,1,h,lcdInk)
        dxDrawRectangle(x+w,y,1,h,lcdInk)
        return function(col,row,style)
            local cx,cy = x+(col-1)*size,y+(row-1)*size
            if style == "tile" then
                local edge = math.max(1,size-1)
                return dxDrawRectangle(cx,cy,edge,edge,lcdInk)
            end
            local inset = style == "solid" and 0 or math.max(1,math.floor(size/5))
            dxDrawRectangle(cx+inset,cy+inset,size-2*inset,size-2*inset,lcdInk)
            if style == "ring" then
                local hole = math.max(1,math.floor(size/3))
                dxDrawRectangle(cx+math.floor((size-hole)/2),cy+math.floor((size-hole)/2),hole,hole,lcdPaper)
            end
        end, x, y, size
    end
    function lcd.message(text)
        local y = round(top+(height+header)/2-header/2)
        dxDrawRectangle(left,y,width,header,lcdInk)
        drawLabel(text,left,y,left+width,y+header,lcdPaper,font,"center")
    end
    return PhoneApps.draw(lcd)
end

function drawPhone(page, rows, selected, station, radioState, previewStation)
    local sw, sh = guiGetScreenSize()
    local scale = screenScale(sw, sh)
    if scale ~= lastScale then
        for _, font in pairs(fonts) do
            if isElement(font.face) then destroyElement(font.face) end
        end
        lastScale, fonts, menuLayout = scale, {}, nil
    end
    local w, h = round(194 * scale), round(274 * scale)
    local x, y = exports.frontend:getWeaponHudRight(sw, sh) - w, sh - h
    local sx, sy, width, height = x + w * 0.08, y + h * 0.06, w * 0.84, h * 0.64
    local function label(text, left, top, right, bottom, color, size, align)
        drawLabel(text, left, top, right, bottom, color, phoneFont(16 * size * scale), align)
    end
    dxDrawRectangle(x, y, w, h, black)
    PhoneSettings.drawWallpaper(sx, sy, width, height)
    dxDrawRectangle(round(sx), round(sy), round(sx+width)-round(sx), round(sy+height*0.11)-round(sy), ink)
    for i = 1, 4 do
        local bar = height * (0.01 + i * 0.012)
        dxDrawRectangle(sx + width * (0.02 + i * 0.03), sy + height * 0.085 - bar, width * 0.025, bar, white)
    end
    local hour, minute = getTime()
    label(("%s %02d:%02d"):format(days[getRealTime().weekday + 1], hour, minute),
        sx + width * 0.18, sy, sx + width * 0.95, sy + height * 0.11, white, 0.85, "right")
    local top = sy + height * 0.115
    local rowHeight = 23 * scale
    local contentTop, foot = round(sy+height*0.11), round(sy+height*0.88)
    local margin = round(width*0.03)
    local contentLeft = round(sx)+margin
    local contentWidth = round(sx+width)-round(sx)-2*margin
    dxDrawRectangle(contentLeft,contentTop,contentWidth,foot-contentTop,menuOverlay)
    local gameAction
    if page == "game" then
        gameAction = drawApp(contentLeft,contentTop,contentWidth,foot-contentTop,scale)
    elseif page == "player" then
        local left, right = sx + width * 0.06, sx + width * 0.94
        label("FM RADIO", left, top, right, top + rowHeight, ink, 0.85, "left")
        local seconds = radioState.seconds or 0
        label(station and ("%02d:%02d"):format(math.floor(seconds/60), seconds%60) or "--:--",
            left, top, right, top + rowHeight, ink, 0.85, "right")
        dxDrawRectangle(left, top + rowHeight, right-left, scale, ink)
        label(station and station.label or "Radio off", left, top+rowHeight, right,
            top+rowHeight*2.2, black, 1.05, "center")
        local baseline, cell = top + height * 0.54, 3 * scale
        for i = 1,12 do
            local magnitude = station and radioState.bands and radioState.bands[i] or 0
            local bars = math.min(8, math.floor(math.sqrt(math.max(0,magnitude))*18))
            for j=0,bars do
                dxDrawRectangle(left+(i-1)*(right-left)/12, baseline-j*cell,
                    (right-left)/12-2*scale, cell-scale, ink)
            end
        end
        label(station and (radioState.playing and "<   LIVE   >" or "Tuning...") or "Select a station",
            left, baseline+cell, right, sy+height*0.87, ink, 0.9, "center")
    elseif page == "calling" or page == "waiting" then
        label(page == "calling" and "CALLING...\nMechanic" or "Please wait...",
            sx + width * 0.09, top, sx + width * 0.91, top + rowHeight * 3, black, 1)
    else
        drawOptions(rows, selected, previewStation, contentLeft, contentTop, contentWidth, foot-contentTop, scale)
    end
    dxDrawRectangle(round(sx),foot,round(sx+width)-round(sx),round(sy+height)-foot,ink)
    local softkey = gameAction or page == "player" and (station and "Stop" or "Stations") or page == "stations" and "Play / > Try" or "Select"
    if page == "scores" or page == "gameLoading" then softkey = "" end
    label(softkey, sx + width * 0.05, foot, sx + width * 0.69, sy + height, tocolor(103, 226, 109), 0.9)
    label(page == "calling" and "Hang up" or "Back", sx + width / 2, foot, sx + width * 0.95,
        sy + height, tocolor(255, 118, 112), 0.9, "right")
    for i, small in ipairs(letters) do
        local cell = width / 3
        local kx = sx + ((i-1) % 3) * cell
        local ky = y + h * (0.71 + math.floor((i-1)/3)*0.08)
        label(tostring(i), kx+2*scale, ky, kx+cell*0.34, ky+h*0.075, white, 0.94)
        label(small, kx+cell*0.34, ky, kx+cell, ky+h*0.075, white, 0.70)
    end
end

local function drawNotifications()
    local w, h = guiGetScreenSize()
    local now = getTickCount()
    while notices[1] and now - notices[1].time >= 5000 do table.remove(notices, 1) end
    if #notices == 0 then
        removeEventHandler("onClientRender", root, drawNotifications)
        return
    end
    local scale = screenScale(w, h)
    local font = phoneFont(21 * scale)
    local icon, pad = round(22 * scale), round(3 * scale)
    local textLimit = round(238 * scale)
    local x, radarTop = exports.mradar:getRadarFramePosition()
    local bottom = radarTop - round(10 * scale)
    for _, notice in ipairs(notices) do
        if notice.font ~= font or notice.textLimit ~= textLimit then
            local lines = wrapLabel(notice.message, textLimit, font)
            if #lines > 3 then
                local last = lines[3]
                while last ~= "" and dxGetTextWidth(last .. "...", font.scale, font.face) > textLimit do
                    last = utf8.sub(last, 1, utf8.len(last)-1)
                end
                lines = {lines[1], lines[2], last .. "..."}
            end
            local longest = 0
            for _, line in ipairs(lines) do
                longest = math.max(longest, dxGetTextWidth(line, font.scale, font.face))
            end
            notice.font, notice.textLimit = font, textLimit
            notice.lines, notice.textWidth = lines, math.ceil(longest)
        end
        local count = #notice.lines
        local width = icon + 3*pad + notice.textWidth
        local height = math.max(icon, count*font.height) + 2*pad
        local y = bottom-height
        if y < 0 then break end
        dxDrawRectangle(x, y, width, height, tocolor(0,0,0,200))
        dxDrawImage(x+pad, round(y+(height-icon)/2), icon, icon, "icon/net.png")
        local lineY = y + (height-count*font.height)/2
        for i=1,count do
            local line = notice.lines[i]
            drawLabel(line, x+icon+2*pad, lineY, x+width-pad, lineY+font.height, white, font)
            lineY = lineY + font.height
        end
        bottom = y-pad
    end
end

function clearPhoneNotifications()
    if #notices > 0 then removeEventHandler("onClientRender", root, drawNotifications) end
    notices = {}
    PhoneSettings.stopAlert()
end

function pushNotification(message, kind)
    if not PhoneSettings.token then return false end
    if type(message) ~= "string" or message == "" or (kind and kind ~= "net") then return false end
    if #notices == 0 then addEventHandler("onClientRender", root, drawNotifications) end
    if #notices == 5 then table.remove(notices, 1) end
    notices[#notices + 1] = {message = message, time = getTickCount()}
    PhoneSettings.playAlert()
    return true
end
addEvent("phone:notification", true)
addEventHandler("phone:notification", resourceRoot, pushNotification, false)
