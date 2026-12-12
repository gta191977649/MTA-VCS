local ui=exports.frontend
local menu,choice,prompt,pending,session
local function clearPrompt()
    if prompt then ui:showTextBox(false) prompt=nil end
end
local function closeMenu()
    if not choice then return end
    choice=nil
    ui:hideMenuForPlayer(menu)
    ui:showTextBox(false)
end

local function nearest()
    if pending or session or choice or isElementFrozen(localPlayer) or isCursorShowing()
        or isMainMenuActive() or isChatBoxInputActive() or isConsoleActive()
        or ui:isMenuVisible() or ui:getCinematicPresentation().active
        or exports.cutscene:isVideoMemoirsActive() then return end
    local best,distance
    for _,set in pairs(Television.sets) do
        if Television.InRange(localPlayer,set)
            and (not set.house or getElementData(localPlayer,"house:owned:"..set.house)) then
            local d=Television.Distance(localPlayer,set.interaction)
            if not distance or d<distance then best,distance=set,d end
        end
    end
    return best
end
local function request(set)
    pending=getTickCount()
    triggerServerEvent("tv:watch",resourceRoot,set.id)
end
local function watch()
    if session then triggerServerEvent("tv:control",resourceRoot,session.token,0) return end
    local set=nearest()
    if not set then return end
    clearPrompt()
    if not set.memoirs then request(set) return end
    if not isElement(menu) then
        menu=ui:createMenu("Television")
        ui:addMenuItem(menu,"Watch Television")
        ui:addMenuItem(menu,"Video Memoirs")
        addEventHandler("onPlayerMenuCancel",menu,closeMenu)
        addEventHandler("onPlayerSelectedMenuRow",menu,function(_,row)
            local selected=choice
            closeMenu()
            if not selected or not Television.InRange(localPlayer,selected) then return end
            if row==1 then request(selected)
            elseif row==2 then exports.cutscene:openVideoMemoirs() end
        end)
    end
    if ui:showMenuForPlayer(menu) then
        choice=set
        ui:setMenuSelectedItem(menu,1,false)
        ui:showTextBox("UP/DOWN: choose. SPACE: select. F: return.",0,false)
    end
end
addCommandHandler("watchtv",watch,false)
bindKey("e","down","watchtv")

local function close()
    if not session then return end
    session=nil
    Television.EndCamera()
    ui:showTextBox(false)
end
addEvent("tv:opened",true)
addEventHandler("tv:opened",resourceRoot,function(id,index,token)
    local set=Television.sets[id]
    if not pending or session or isPedDead(localPlayer) or getElementInterior(localPlayer)~=set.interior then
        triggerServerEvent("tv:control",resourceRoot,token,0)
        return
    end
    pending=nil
    session={set=set,token=token}
    Television.BeginCamera(set,set.places[index])
end,false)
addEvent("tv:full",true)
addEventHandler("tv:full",resourceRoot,function()
    pending=getTickCount()
    ui:showTextBox("All viewing places are occupied.",2500,false)
end,false)
addEvent("tv:closed",true)
addEventHandler("tv:closed",resourceRoot,function(token)
    if session and session.token==token then close() end
end,false)
addEvent("tv:signal",true)
addEventHandler("tv:signal",resourceRoot,function(id,channel,cue,controller,dimension)
    local set=Television.sets[id]
    Television.SetChannel(set,channel,cue,dimension)
    if not session or session.set~=set or not channel then return end
    if session.control==controller and cue=="owner" then return end
    session.control=controller
    local title=("%02d  %s"):format(channel,Television.channels[channel].name)
    local keys=controller and "LEFT/RIGHT: channel. " or ""
    ui:showTextBox(title.."~n~"..keys.."V: view. E/F: leave.",4000,false)
end,false)

local keys={arrow_l=-1,arrow_r=1,f=0,v="camera"}
addEventHandler("onClientKey",root,function(key,down)
    local action=keys[key]
    if not session or not action or isMainMenuActive() or isChatBoxInputActive() or isConsoleActive() then return end
    cancelEvent()
    if not down then return end
    if action=="camera" then Television.ChangeCamera()
    elseif action==0 or session.control then triggerServerEvent("tv:control",resourceRoot,session.token,action)
    else ui:showTextBox("The first viewer controls the channel.",2000,false) end
end)
setTimer(function()
    if pending and getTickCount()-pending>3000 then pending=nil end
    if choice and (not Television.InRange(localPlayer,choice) or not ui:isMenuVisible()) then closeMenu() end
    local set=nearest()
    if set==prompt then return end
    clearPrompt()
    if set then
        prompt=set
        ui:showTextBox("Press E to Watch Television.",0)
    end
end,250,0)
local function reset()
    pending=nil
    closeMenu()
    clearPrompt()
    close()
end
addEventHandler("onClientPlayerWasted",localPlayer,reset)
addEventHandler("onClientResourceStop",resourceRoot,reset,false)
