local ticket, menu, booth, listings, confirming, pending
local lastPrompt, viewKeyHeld
local function request(name,...)
    triggerServerEvent("cinema:"..name,resourceRoot,...)
end
local function on(name,handler)
    addEvent("cinema:"..name,true)
    addEventHandler("cinema:"..name,resourceRoot,handler,false)
end
local visitingHall, checkedShowing, playingTitle, titleUntil
local helpMessage, helpUntil
local function drawHelp(playCue)
    local now=getTickCount()
    local text=helpMessage
    if helpUntil and now>=helpUntil then text=nil end
    local duration=helpUntil and math.max(1,helpUntil-now) or 0
    if playingTitle then
        local title="Currently playing: ~h~"..playingTitle.."~w~"
        text=text and (title.."\n"..text) or title
        duration=math.max(1,titleUntil-now)
        if helpUntil and helpUntil>now then duration=math.min(duration,helpUntil-now) end
    end
    exports.frontend:showTextBox(text or false,duration,playCue==true)
end
local function hint(message,duration)
    helpMessage=message
    helpUntil=duration and duration>0 and getTickCount()+duration or nil
    drawHelp()
end
function UpdateCinemaShowing(hall,show,now)
    local changed=false
    if visitingHall~=hall then
        changed=playingTitle~=nil
        visitingHall,checkedShowing,playingTitle=hall,false,nil
    end
    if hall and show and not checkedShowing and now<show.finish then
        checkedShowing=true
        if now>=show.start then
            playingTitle=CinemaProgram.films[show.film].title
            titleUntil=getTickCount()+4500
            drawHelp(true)
            return
        end
    end
    if playingTitle then
        if getTickCount()>=titleUntil or not show or now>=show.finish then
            playingTitle=nil
            changed=true
        elseif helpUntil and getTickCount()>=helpUntil then
            helpMessage,helpUntil=nil,nil
            changed=true
        end
    end
    if changed then drawHelp() end
end
local function caption(text)
    exports.frontend:showCaptionForPlayer(text,4500)
end
local function clearEntrance(t)
    if t and isElement(t.objective) then destroyElement(t.objective) t.objective=nil end
end
local function guideToSeat(t)
    local hall=t.hall
    local x,y,z=getElementPosition(localPlayer)
    local distance=GetCinemaAuditoriumDistance(hall,x,y,z)
    local inside=distance==0 and getElementInterior(localPlayer)==hall.interior
        and getElementDimension(localPlayer)==hall.dimension
    if inside then
        clearEntrance(t)
        t.entered=true
        if t.admit and not t.seatPrompted then
            t.seatPrompted=true
            caption("Find an ~y~empty seat~w~ and press E to sit down.")
        elseif t.admit==false and not t.waitPrompted then
            t.waitPrompted=true
            caption("Your showing starts "..t.time..". Wait for the house to open.")
        end
    elseif not t.entered and not isElement(t.objective) then
        local door,nearest=hall.seats[1].exit,math.huge
        for _,point in ipairs(hall.acoustics.doors) do
            local d=getDistanceBetweenPoints3D(x,y,z,unpack(point))
            if d<nearest then door,nearest=point,d end
        end
        local marker=exports.marker:createMarker(door[1],door[2],door[3]-.93,"cylinder",door.width or 2.4,237,130,180,160)
        if marker then
            t.objective=marker
            setElementInterior(marker,hall.interior)
            setElementDimension(marker,hall.dimension)
            exports.marker:setMarkerAnimation(marker,{pulse=0,height=1.30})
            exports.marker:setMarkerBlipVisible(marker,true,255)
        end
    end
end
local page,menuRows,selection=1,{}
local function hide()
    page,menuRows,selection=1,{},nil
    booth,listings,confirming,pending=nil,nil,nil,false
    if isElement(menu) then exports.frontend:hideMenuForPlayer(menu) end
end
local function showList()
    local ui,site=exports.frontend,Cinemas[booth]
    -- Reserve two of the ten visible rows for navigation only when needed.
    local size=#listings>10 and 8 or 10
    local pages=math.max(1,math.ceil(#listings/size))
    local focus
    if selection then
        for i,item in ipairs(listings) do
            if item.hall==selection.hall and item.id==selection.id then
                page=math.ceil(i/size)
                focus=i
                break
            end
        end
    end
    page=math.min(page,pages)
    local first=(page-1)*size+1
    local multi=#site.hallOrder>1
    ui:hideMenuForPlayer(menu)
    ui:clearMenu(menu)
    ui:setMenuHeader(menu,site.name)
    local counter=pages>1 and ("   Page %d/%d"):format(page,pages) or ""
    ui:setMenuColumnHeader(menu,1,"Film  $"..site.price..counter)
    ui:setMenuColumnHeader(menu,2,multi and "Screen / Time" or "Showtime")
    menuRows={}
    for i=first,math.min(first+size-1,#listings) do
        local item=listings[i]
        local screen=multi and site.halls[item.hall].name.."  " or ""
        local time=item.playing and "Now" or item.weekday:sub(1,3).." "..item.time
        local row=ui:addMenuItem(menu,CinemaProgram.films[item.film].title,screen..(item.full and "Sold out" or time))
        menuRows[row]=item
        ui:setMenuItemEnabled(menu,row,not item.full)
    end
    if #listings==0 then
        ui:addMenuItem(menu,"No showings available")
        ui:setMenuItemEnabled(menu,1,false)
    end
    if page>1 then menuRows[ui:addMenuItem(menu,"Previous page")]=page-1 end
    if page<pages then menuRows[ui:addMenuItem(menu,"Next page")]=page+1 end
    ui:showMenuForPlayer(menu)
    if focus then ui:setMenuSelectedItem(menu,focus-first+1) end
end
on("menu",function(venue,rows)
    if ticket then return end
    local old=booth
    if old~=venue then page,selection=1,nil end
    booth,listings,pending=venue,rows,false
    if confirming and old==venue then
        for _,item in ipairs(rows) do
            if item.hall==confirming.hall and item.id==confirming.id and not item.full and item.minute==confirming.minute then return end
        end
    end
    confirming=nil
    showList()
    if old~=venue then hint("Pick a film with SPACE, or press F to leave.",5000) end
end)
on("hideMenu",function() hide() hint(false) end)
on("notice",function(message) pending=false caption(message) end)
on("ticket",function(venue,hall,id,film)
    hide()
    ticket={id=id,venue=venue,hall=Cinemas[venue].halls[hall],movie=CinemaProgram.films[film],busy={}}
    lastPrompt=nil
    hint(false)
    guideToSeat(ticket)
    if not ticket.entered then caption("Head to the ~y~auditorium~w~ marked on your radar.") end
end)
on("status",function(id,time,weekday,admit,busy,playing,clock,rate)
    if not ticket or ticket.id~=id then return end
    ticket.showTime,ticket.time=time,weekday.." "..time
    ticket.clock,ticket.rate,ticket.playing=clock,rate,playing
    ticket.admit,ticket.busy=admit,busy
    if ticket.seat then exports.frontend:setCinemaClock(playing and time or true,clock,rate) end
end)
on("seated",function(id,index)
    if not ticket or ticket.id~=id or ticket.seat then return end
    clearEntrance(ticket)
    ticket.entered,ticket.seatPrompted=true,true
    exports.frontend:hideCaptionForPlayer(true)
    ticket.seat=index
    CinemaCamera.begin(ticket.hall,ticket.hall.seats[index],ticket.view)
    hint("Press E to leave your seat.",4500)
    exports.frontend:setCinemaClock(ticket.playing and ticket.showTime or true,ticket.clock,ticket.rate)
end)
on("standing",function(id)
    if not ticket or ticket.id~=id then return end
    ticket.seat=nil
    ticket.view=CinemaCamera.close()
    exports.frontend:setCinemaClock(false)
    lastPrompt=nil
    hint(false)
    if not ticket.stoodBefore then
        ticket.stoodBefore=true
        caption("Your ticket's still good. Take another seat whenever you like.")
    end
end)
local function close()
    if ticket and ticket.seat then exports.frontend:setCinemaClock(false) end
    clearEntrance(ticket)
    exports.frontend:hideCaptionForPlayer(true)
    ticket,lastPrompt,viewKeyHeld=nil,nil,false
    CinemaCamera.close()
    hide()
end
on("closed",function(id,message)
    if ticket and ticket.id==id then close() hint(false) caption(message) end
end)

local function nearestSeat()
    local t=ticket
    if not t or not t.admit or t.seat or getElementInterior(localPlayer)~=t.hall.interior
        or getElementDimension(localPlayer)~=t.hall.dimension then return end
    local x,y,z=getElementPosition(localPlayer)
    if GetCinemaAuditoriumDistance(t.hall,x,y,z)>0 then return end
    local best,minDistance=nil,1.75^2
    for i,seat in ipairs(t.hall.seats) do
        local p=seat.position
        local distance=(x-p[1])^2+(y-p[2])^2+(z-p[3])^2
        if distance<minDistance and not t.busy[tostring(i)] then best,minDistance=i,distance end
    end
    return best
end
local function atCounter(venue)
    local site=Cinemas[venue]
    local x,y,z=getElementPosition(localPlayer)
    return getElementInterior(localPlayer)==site.interior and getElementDimension(localPlayer)==site.dimension
        and getDistanceBetweenPoints3D(x,y,z,unpack(site.counter))<=1.45
end
setTimer(function()
    local t=ticket
    if not t or not t.time then return end
    if t.seat then return end
    if not t.seatPrompted then guideToSeat(t) end
    local seat=nearestSeat()
    local message=false
    if seat then message="Press E to sit in "..t.hall.seats[seat].label.."."
    elseif not t.playing and atCounter(t.venue) then
        message="Changed your mind? Press F here for a refund."
    end
    if lastPrompt~=message then lastPrompt=message hint(message) end
end,220,0)
local seatKeyHeld=false
local function keys(key,down)
    if key=="v" and not down then viewKeyHeld=false end
    if key=="e" and not down then seatKeyHeld=false end
    if not ticket or isChatBoxInputActive() or isConsoleActive() or isMainMenuActive() then return end
    if key=="v" and ticket.seat then
        cancelEvent()
        if down and not viewKeyHeld then
            viewKeyHeld=true
            CinemaCamera.next()
        end
    elseif key=="e" then
        local seat=nearestSeat()
        if not ticket.seat and not seat then return end
        cancelEvent()
        if not down or seatKeyHeld then return end
        seatKeyHeld=true
        if ticket.seat then request("leave",ticket.id)
        else request("sit",ticket.id,seat) end
    elseif key=="f" and (ticket.seat or not ticket.playing and atCounter(ticket.venue)) then
        cancelEvent()
        if down then request("leave",ticket.id) end
    end
end
addEventHandler("onClientKey",root,keys)
addEventHandler("onClientResourceStart",resourceRoot,function()
    menu=exports.frontend:createMenu("Cinema")
    addEventHandler("onPlayerMenuItemChange",menu,function(_,_,row)
        if not confirming and type(menuRows[row])=="table" then selection=menuRows[row] end
    end)
    addEventHandler("onPlayerSelectedMenuRow",menu,function(_,row)
        if not booth or pending then return end
        if confirming then
            if row==1 then pending=true request("buy",booth,confirming.hall,confirming.id)
            else confirming=nil showList() end
        else
            local item=menuRows[row]
            if type(item)=="number" then
                page,selection=item,nil
                showList()
                return
            end
            if not item or item.full then return end
            confirming,selection=item,item
            local ui=exports.frontend
            ui:hideMenuForPlayer(menu)
            ui:clearMenu(menu)
            ui:setMenuHeader(menu,CinemaProgram.films[item.film].title)
            local hallLabel=#Cinemas[booth].hallOrder>1 and Cinemas[booth].halls[item.hall].name.."  " or ""
            ui:setMenuColumnHeader(menu,1,hallLabel..item.weekday.." "..item.time)
            ui:setMenuColumnHeader(menu,2,"Price")
            ui:addMenuItem(menu,"Buy ticket","$"..Cinemas[booth].price)
            ui:addMenuItem(menu,"Back")
            ui:showMenuForPlayer(menu)
        end
    end)
    addEventHandler("onPlayerMenuCancel",menu,function(_,reason)
        if not booth then return end
        if confirming and reason=="cancel" then confirming=nil showList()
        else hide() hint(false) request("dismiss") end
    end)
    for id,site in pairs(Cinemas) do
        local x,y,z=getElementPosition(localPlayer)
        if getElementInterior(localPlayer)==site.interior and getElementDimension(localPlayer)==site.dimension
            and getDistanceBetweenPoints3D(x,y,z,unpack(site.counter))<=1.45 then request("browse",id) end
    end
end)
addEventHandler("onClientResourceStop",resourceRoot,function() playingTitle=nil close() hint(false) end,false)
