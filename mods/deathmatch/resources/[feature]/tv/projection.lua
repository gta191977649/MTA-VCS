local receivers={}
local host=Television.baseURL:match("^https://([^/]+)")
local asked,noise
local function destroy(item)
    if isElement(item) then destroyElement(item) end
end
local function stop(room)
    if room.browser then
        setBrowserVolume(room.browser,0)
        setTimer(destroy,500,1,room.browser)
    end
    room.browser,room.file,room.ready,room.last=nil,nil,nil,nil
end
local function unbind(room)
    destroy(room.shader)
    room.shader,room.target=nil,nil
end
local function play(room,file)
    room.url=Television.baseURL.."player.html?src="..file
    room.file,room.ready,room.playing,room.last=file,false,false,nil
    if room.browser then
        setBrowserVolume(room.browser,0)
        if room.created then loadBrowserURL(room.browser,room.url) end
        return
    end
    room.created=false
    local b=createBrowser(room.width,240,false,false)
    if not b then room.file=nil room.retry=getTickCount()+5000 return end
    room.browser=b
    addEventHandler("onClientBrowserCreated",b,function()
        if room.browser~=b then return end
        room.created=true
        setBrowserVolume(b,0)
        loadBrowserURL(b,room.url)
    end,false)
    addEventHandler("onClientBrowserDocumentReady",b,function(url)
        if room.browser==b and url:match("^[^#]+")==room.url then room.ready=true end
    end,false)
    addEventHandler("onClientBrowserLoadingFailed",b,function(_,code)
        if room.browser==b and code~=-3 then
            room.file,room.ready=nil,false
            room.retry=getTickCount()+5000
        end
    end,false)
end

local function update()
    local now=exports.datetime:getTimestamp()
    local tick=getTickCount()
    for set,room in pairs(receivers) do
        local muted=exports.cutscene:isVideoMemoirsActive() or getElementInterior(localPlayer)~=set.interior
            or getElementDimension(localPlayer)~=room.dimension
        if muted then
            stop(room)
            unbind(room)
        elseif now and tick>=room.retry then
            if isBrowserDomainBlocked(host) then
                if not asked then asked=true requestBrowserDomains({host},false) end
            else
                local file,offset=Television.GetProgramme(room.channel,now)
                if room.file~=file then play(room,file) end
                if room.ready then
                    local pose,gain=Television.GetListener(set)
                    if room.pose~=pose or not room.last or tick-room.last>=1000 then
                        loadBrowserURL(room.browser,room.url..("#%.3f,%s"):format(offset,pose))
                        room.pose,room.last=pose,tick
                    end
                    room.playing=getBrowserTitle(room.browser)=="Playing"
                    setBrowserVolume(room.browser,room.playing and tick>=room.transition and gain or 0)
                end
            end
        end
        room.hidden=muted
    end
end
setTimer(update,200,0)

-- Keep the world shader bound to one surface throughout browser seeks and channel changes.
local function refresh(room,tick)
    if room.frame and tick-room.frame<40 then return end
    local width=room.width
    if not room.surface then room.surface=dxCreateRenderTarget(width,240) end
    if not room.surface or not dxSetRenderTarget(room.surface,true) then return end
    if tick>=room.transition and room.ready and room.playing then
        dxDrawImage(0,0,width,240,room.browser)
    elseif tick>=room.blackUntil then
        if not noise then noise=dxCreateTexture("assets/static/noise.jpg","argb",false,"clamp") end
        local index=math.floor(tick/50)%16
        if noise then dxDrawImageSection(0,0,width,240,(index%4)*128,math.floor(index/4)*96,128,96,noise) end
    end
    dxSetRenderTarget()
    room.frame=tick
end
local function render()
    local tick=getTickCount()
    for set,room in pairs(receivers) do
        local screen=set.screen
        if not room.hidden then
            refresh(room,tick)
            local texture=room.surface
            if not screen.texture then
                if texture then exports.skygfx:drawTelevisionScreen(screen.center,screen.normal,screen.width,screen.height,texture) end
            elseif texture then
                local target=getElementByID(screen.id)
                if target~=room.target then unbind(room) end
                if isElement(target) and not isElement(room.shader) and tick>=room.bindAt then
                    room.target=target
                    room.shader=exports.skygfx:createCinemaScreenMaterial(target,screen.texture,texture)
                    room.bindAt=tick+500
                end
            end
        end
    end
end

function Television.SetChannel(set,index,cue,dimension)
    local room=receivers[set]
    if not index then
        if not room or room.dimension~=dimension then return end
        unbind(room)
        stop(room)
        if room.surface then setTimer(destroy,500,1,room.surface) end
        receivers[set]=nil
        if cue=="off" then Television.PlaySound(set,cue) end
        if not next(receivers) then
            removeEventHandler("onClientPreRender",root,render)
            destroy(noise)
            noise=nil
        end
        return
    end
    if not next(receivers) then addEventHandler("onClientPreRender",root,render) end
    if not room then
        room={set=set,width=math.floor(240*set.screen.width/set.screen.height+.5),
            blackUntil=0,retry=0,bindAt=0,transition=0}
        receivers[set]=room
    end
    room.dimension=dimension
    if room.channel~=Television.channels[index] then
        if room.browser then setBrowserVolume(room.browser,0) end
        room.channel=Television.channels[index]
        room.playing=false
        room.retry=0
    end
    if cue=="on" or cue=="tune" then
        Television.PlaySound(set,cue)
        room.blackUntil=getTickCount()+65
        room.transition=getTickCount()+(cue=="on" and 550 or 320)
    end
end
