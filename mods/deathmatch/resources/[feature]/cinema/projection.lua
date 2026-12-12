-- Each streamed auditorium owns its world material, decoder and positional sound.
local rooms={}
local program={}
local muted={}
addEvent("cinema:program",true)
addEventHandler("cinema:program",resourceRoot,function(schedule) program=schedule end,false)
addEventHandler("onClientResourceStart",resourceRoot,function()
    triggerServerEvent("cinema:requestProgram",resourceRoot)
end)
local function destroy(e)
    if isElement(e) then destroyElement(e) end
end
local host=CinemaProgram.baseURL:match("^https://([^/]+)")
local domainRequested=false
local function canStream(inside)
    if not isBrowserDomainBlocked(host) then return true end
    if inside and not domainRequested then
        domainRequested=true
        requestBrowserDomains({host},false)
    end
    return false
end

local function stopMedia(room)
    destroy(room.shader)
    destroy(room.browser)
    room.shader,room.browser,room.ready,room.applied=nil,nil,nil,nil
end
local function bind(room,target,texture)
    if not isElement(target) or not isElement(texture) then return end
    if room.target~=target then destroy(room.shader) room.shader=nil end
    room.target=target
    if not isElement(room.shader) then
        room.shader=exports.skygfx:createCinemaScreenMaterial(target,room.hall.screen.texture,texture)
    elseif room.applied~=texture then dxSetShaderValue(room.shader,"ScheduleTexture",texture) end
    room.applied=texture
end
local function decoder(room,file)
    local b=createBrowser(960,540,false,false)
    if not b then return end
    room.browser=b
    room.url=CinemaProgram.baseURL.."player.html?src="..(file:gsub("([^%w_.~-])",function(ch) return ("%%%02X"):format(ch:byte()) end))
    addEventHandler("onClientBrowserCreated",b,function()
        setBrowserVolume(b,0)
        loadBrowserURL(b,room.url)
    end,false)
    addEventHandler("onClientBrowserDocumentReady",b,function()
        if b==room.browser then room.ready=true end
    end,false)
    addEventHandler("onClientBrowserLoadingFailed",b,function(_,code)
        if b==room.browser and code~=-3 then
            stopMedia(room)
            room.retry=getTickCount()+5000
        end
    end,false)
end

-- Hash-only navigation updates the remote player without fetching or reloading its document.
local function syncPlayer(room,offset,gain)
    local px,py,pz=getElementPosition(localPlayer)
    local cx,cy,cz,tx,ty,tz=getCameraMatrix()
    local dx,dy=tx-cx,ty-cy
    local len=math.max(.001,math.sqrt(dx*dx+dy*dy))
    local screen=room.hall.screen
    local sx,sy,sz=screen.center[1]-px,screen.center[2]-py,screen.center[3]-pz
    local right=(sx*dy-sy*dx)/len
    local ahead=(sx*dx+sy*dy)/len
    local pose=("%.1f,%.1f,%.1f"):format(right,sz,-ahead)
    local tick=getTickCount()
    if room.pose~=pose or not room.sent or tick-room.sent>=1000 then
        local url=room.url..("#%.3f,%s,%.1f"):format(offset,pose,screen.width*2.4)
        loadBrowserURL(room.browser,url)
        room.pose,room.sent=pose,tick
    end
    setBrowserVolume(room.browser,gain)
end

local function renderRoom(room,show,now,gain,inside)
    local hall=room.hall
    local elapsed=now-show.start
    local movie=CinemaProgram.films[show.film]
    local feature=elapsed>=show.introSeconds
    local file=feature and movie.file or CinemaProgram.intro.file
    if room.start~=show.start or file~=room.file then
        stopMedia(room)
        room.start,room.file,room.remaining,room.retry=show.start,file,nil,0
        room.pose,room.sent=nil,nil
    end
    local target=getElementByID(hall.screen.id)
    if elapsed<0 then
        local remaining=math.ceil(-elapsed)
        if room.remaining~=remaining or not isElement(room.card) then
            room.card=exports.frontend:drawCinemaWaitingScreen(room.card,movie.title,remaining,show.label)
            room.remaining=remaining
        end
        bind(room,target,room.card)
        return
    end
    if now>=show.finish or not canStream(inside) then return end
    if not room.browser and getTickCount()>=room.retry then
        room.retry=getTickCount()+5000
        decoder(room,file)
    end
    if room.ready then
        syncPlayer(room,feature and elapsed-show.introSeconds or elapsed,gain)
        bind(room,target,room.browser)
    end
end
local function update()
    local now=exports.datetime:getTimestamp()
    local x,y,z=getElementPosition(localPlayer)
    local suppress={}
    local insideHall,insideShow
    for venue,site in pairs(Cinemas) do
        for id,hall in pairs(site.halls) do
            local show=program[venue] and program[venue][id]
            local outside=GetCinemaAuditoriumDistance(hall,x,y,z)
            local a=hall.acoustics
            local inScope=getElementDimension(localPlayer)==hall.dimension and getElementInterior(localPlayer)==hall.interior
            if inScope and outside==0 then
                insideHall,insideShow=hall,show
                -- Follow the listener even before the first timetable arrives.
                local playing=show and now and now>=show.start and now<show.finish
                if a.ambientPlaylist and (a.muteBetweenShows or playing) then
                    suppress[a.ambientPlaylist]=true
                end
            end
            if show and now and inScope and outside<=a.fade+2 then
                local room=rooms[hall] or {hall=hall}
                rooms[hall]=room
                local gain=1
                if outside>0 then
                    local distance=math.huge
                    for _,door in ipairs(a.doors) do
                        distance=math.min(distance,getDistanceBetweenPoints3D(x,y,z,unpack(door)))
                    end
                    gain=math.max(0,1-outside/a.fade)*math.max(0,1-distance/(2*a.fade))
                end
                renderRoom(room,show,now,gain,outside==0)
            elseif rooms[hall] then
                stopMedia(rooms[hall])
                destroy(rooms[hall].card)
                rooms[hall]=nil
            end
        end
    end
    if now then UpdateCinemaShowing(insideHall,insideShow,now) end
    for id in pairs(muted) do
        if not suppress[id] then exports.audiozone:setPlaylistMuted(id,false) end
    end
    for id in pairs(suppress) do
        if not muted[id] then exports.audiozone:setPlaylistMuted(id,true) end
    end
    muted=suppress
end
addEventHandler("onClientResourceStart",root,function(resource)
    if getResourceName(resource)=="audiozone" then muted={} end
end)
setTimer(update,250,0)
addEventHandler("onClientRestore",root,function()
    for _,room in pairs(rooms) do room.remaining=nil end
end)
