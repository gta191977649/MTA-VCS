local owned, stations = {}, {}
local houseId, dimension, tuned, menu, choices
local stationUnavailable=false
local prompt, opened, busted, messageUntil = false, false, false, 0

local function running(name)
    local resource=getResourceFromName(name)
    return resource and getResourceState(resource)=="running"
end

local function closeMenu()
    if opened then
        opened=false
        if running("frontend") then exports.frontend:hideMenuForPlayer(menu) end
    end
    if prompt then
        prompt=false
        if running("frontend") then exports.frontend:showTextBox(false) end
    end
end

local function leave()
    closeMenu()
    if houseId and running("radio") then exports.radio:stopRadioReceiver() end
    houseId, dimension, tuned = nil, nil, nil
    stationUnavailable=false
    messageUntil=0
end

local function failed()
    stationUnavailable=true
    closeMenu()
    messageUntil=getTickCount()+4500
    exports.frontend:showTextBox("This station is unavailable. Try another station.",4500)
end
addEventHandler("radio:receiverUnavailable",resourceRoot,failed,false)

local function inRange()
    if not houseId then return false end
    local x,y,z=getElementPosition(localPlayer)
    local p=Houses[houseId].radio.interaction
    return (x-p[1])^2+(y-p[2])^2+(z-p[3])^2 <= 1.6^2
end

local function update()
    local current
    if not busted and not isPedDead(localPlayer) and not isPedInVehicle(localPlayer)
        and getElementData(localPlayer,"house:loggedIn") and not getElementData(localPlayer,"house:presentation")
        and running("radio") and running("frontend") then
        local interior=getElementInterior(localPlayer)
        for _,id in ipairs(HouseOrder) do
            local house=Houses[id]
            if owned[id] and house.radio and house.interior==interior then current=id break end
        end
    end
    local space=getElementDimension(localPlayer)
    if current and exports.frontend:getCinematicPresentation().active then current=nil end
    if houseId~=current or dimension~=space and houseId then
        leave()
        houseId,dimension=current,space
    end
    if not houseId then return end
    local config=Houses[houseId].radio
    local station=stations[houseId] or config.defaultStation or 6
    if tuned~=station then
        local retune=tuned~=nil
        tuned=station
        stationUnavailable=false
        local p=config.speaker
        if not exports.radio:tuneRadioReceiver(station,p[1],p[2],p[3],Houses[houseId].interior,space,retune) then failed() end
    end
    if not inRange() then closeMenu() return end
    if not opened and not prompt and not exports.frontend:isMenuVisible() and getTickCount()>=messageUntil then
        prompt=true
        exports.frontend:showTextBox("Press E to tune the radio.",0)
    end
end

local function openMenu()
    update()
    if not houseId or not inRange() or exports.frontend:isMenuVisible() or isElementFrozen(localPlayer) then return end
    if not isElement(menu) then
        menu=exports.frontend:createMenu("Radio")
        addEventHandler("onPlayerMenuCancel",menu,closeMenu)
        addEventHandler("onPlayerSelectedMenuRow",menu,function(_,row)
            local entry=choices[row]
            if not opened or not entry then return end
            update()
            if not opened then return end
            closeMenu()
            triggerServerEvent("house:request",resourceRoot,"radio",houseId,entry.id)
        end)
    end
    choices=exports.radio:getRadioStations()
    exports.frontend:clearMenu(menu)
    local selected=1
    for row,entry in ipairs(choices) do
        exports.frontend:addMenuItem(menu,entry.name)
        if entry.id==tuned then selected=row end
    end
    opened=exports.frontend:showMenuForPlayer(menu)
    if opened then
        exports.frontend:setMenuSelectedItem(menu,selected,false)
        prompt=true
        exports.frontend:showTextBox("Use UP/DOWN to choose. SPACE to tune. F to return.",0)
    end
end

addEventHandler("house:profile",resourceRoot,function(homes,_,saved)
    owned,stations=homes,saved or {}
    update()
end,false)
addEvent("house:radioStation",true)
addEventHandler("house:radioStation",resourceRoot,function(id,station)
    stations[id]=station
    if houseId==id and tuned==station and stationUnavailable then tuned=nil end
    update()
end,false)
addCommandHandler("tuneradio",openMenu,false)
bindKey("e","down","tuneradio")
addEventHandler("frontend:cinematicChanged",root,function(active)
    if active then leave() end
end)
setTimer(update,250,0)
addEventHandler("onClientElementInteriorChange",localPlayer,update)
addEventHandler("onClientElementDimensionChange",localPlayer,update)
addEventHandler("onClientPlayerWasted",localPlayer,leave)
addEventHandler("frontend:playerState",root,function(state)
    busted=state=="busted"
    if busted then leave() end
end)
addEventHandler("onClientResourceStop",root,function(stopped)
    if stopped==getThisResource() or stopped==getResourceFromName("radio") or stopped==getResourceFromName("frontend") then leave() end
end)
