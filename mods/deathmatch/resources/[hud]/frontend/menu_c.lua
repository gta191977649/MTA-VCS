-- Shared list menus retain the original panel and overlapping title layout.
local menus, visible, selected, disabled = {}, nil, 1, {}
local controls = {"forwards","backwards","left","right","sprint","jump","crouch","fire","aim_weapon",
    "enter_exit","accelerate","brake_reverse","vehicle_fire","action","walk","next_weapon","previous_weapon",
    "zoom_in","zoom_out","change_camera","look_behind","conversation_yes","conversation_no",
    "group_control_forwards","group_control_back","vehicle_secondary_fire","vehicle_left","vehicle_right",
    "steer_forward","steer_back","radio_next","radio_previous","radio_user_track_skip","horn","sub_mission",
    "handbrake","vehicle_look_left","vehicle_look_right","vehicle_look_behind","vehicle_mouse_look",
    "special_control_left","special_control_right","special_control_down","special_control_up","enter_passenger"}
local interrupted = false
local function text(value)
    return tostring(value or ""):gsub("~[%a]~", ""):gsub("#%x%x%x%x%x%x", "")
end
function createMenu(header)
    local menu = createElement("frontend-menu")
    menus[menu] = {owner=sourceResource or getThisResource(), title=text(header), rows={}, columns={}}
    return menu
end
function addMenuItem(menu, first, second)
    local entry=menus[menu]
    if not entry then return false end
    entry.rows[#entry.rows+1]={text(first),text(second)}
    return #entry.rows
end
function setMenuSelectedItem(menu,row,notify)
    local entry=menus[menu]
    if visible~=menu or not entry or not entry.rows[row] or entry.rows[row].enabled==false then return false end
    local previous=selected selected=row
    if notify then triggerEvent("onPlayerMenuItemChange",menu,menu,previous,row) end
    return true
end
function setMenuItemEnabled(menu,row,enabled)
    if not menus[menu] or not menus[menu].rows[row] then return false end
    menus[menu].rows[row].enabled=enabled~=false
    return true
end
function setMenuColumnHeader(menu, column, value)
    if not menus[menu] or (column~=1 and column~=2) then return false end
    menus[menu].columns[column]=text(value)
    return true
end
function setMenuHeader(menu, header)
    if not menus[menu] then return false end
    menus[menu].title=text(header)
    return true
end
function clearMenu(menu)
    if not menus[menu] then return false end
    menus[menu].rows={}
    if visible==menu then selected=1 end
    return true
end
function isMenuVisible() return visible~=nil or (Hud.movieMenuActive and Hud.movieMenuActive()) or false end
function getVisibleMenu() return visible or false end
function hideMenuForPlayer(menu)
    if visible~=menu then return false end
    visible=nil
    for control in pairs(disabled) do toggleControl(control,true) end
    disabled={}
    return true
end
function cancelMenus(reason)
    local menu=visible
    if not menu then return false end
    hideMenuForPlayer(menu)
    -- Owners must discard pending world transitions as well as their UI.
    triggerEvent("onPlayerMenuCancel",menu,menu,reason or "cancel")
    triggerEvent("onPlayerMenuExit",menu,menu,reason or "cancel")
    return true
end
function showMenuForPlayer(menu)
    if not menus[menu] or interrupted or isPedDead(localPlayer) then return false end
    if visible then cancelMenus("replaced") end
    visible,selected=menu,1
    for index,row in ipairs(menus[menu].rows) do if row.enabled~=false then selected=index break end end
    for _,control in ipairs(controls) do
        if isControlEnabled(control) then disabled[control]=true toggleControl(control,false) end
    end
    return true
end
function destroyMenu(menu)
    if not menus[menu] then return false end
    if visible==menu then cancelMenus("destroyed") end
    menus[menu]=nil
    if isElement(menu) then destroyElement(menu) end
    return true
end
for _,event in ipairs({"onPlayerSelectedMenuRow","onPlayerMenuItemChange","onPlayerMenuExit","onPlayerMenuCancel"}) do
    addEvent(event,false)
end
addEventHandler("onClientKey",root,function(button,press)
    if not visible or not press then return end
    if isPedDead(localPlayer) then cancelMenus("wasted") return end
    local count=#menus[visible].rows
    if button=="arrow_u" or button=="arrow_d" then
        cancelEvent()
        if count==0 then return end
        local previous=selected
        for _=1,count do
            selected=(selected-1+(button=="arrow_u" and -1 or 1))%count+1
            if menus[visible].rows[selected].enabled~=false then break end
        end
        CAudioEngine:reportFrontendAudioEvent("highlight")
        triggerEvent("onPlayerMenuItemChange",visible,visible,previous,selected)
    elseif button=="space" and count>0 and menus[visible].rows[selected].enabled~=false then
        cancelEvent()
        CAudioEngine:reportFrontendAudioEvent("select")
        triggerEvent("onPlayerSelectedMenuRow",visible,visible,selected)
    elseif button=="f" then
        cancelEvent()
        CAudioEngine:reportFrontendAudioEvent("back")
        cancelMenus("cancel")
    end
end)
addEventHandler("onClientRender",root,function()
    if not visible then return end
    if isPedDead(localPlayer) then cancelMenus("wasted") return end
    local entry=menus[visible]
    local height=math.min(450,48+35*#entry.rows)
    Hud.drawHelpPanel(100,250,433,height)
    local style=Hud.nameStyle
    local face=CFont:face(style.face)
    if face then
        local top,bottom=CFont:inkBounds(entry.title,style.face)
        local size=math.min(108,64*face.cellHeight/math.max(1,bottom-top))
        local aspect=math.min(.75,389/math.max(1,CFont:width(entry.title,size,style.face)))
        local y=238-(top+bottom)*.5*size/face.cellHeight
        CFont:draw(entry.title,style.face,121.65,y,size,Hud.color(style.color,255),
            Hud.color(getHudTheme().shadow,255),aspect)
    end
    for column=1,2 do
        CFont:draw(entry.columns[column] or "","gametext",112+(column-1)*216.5,268,25,tocolor(255,255,255))
    end
    local first=math.max(1,selected-9)
    for index=first,math.min(#entry.rows,first+9) do
        local color=entry.rows[index].enabled==false and tocolor(140,140,140) or (index==selected and tocolor(30,255,255) or tocolor(255,255,255))
        for column=1,2 do
            local value=entry.rows[index][column]
            local width=column==1 and (entry.rows[index][2]~="" and 207 or 409) or 192
            local aspect=math.min(1,width/math.max(1,CFont:width(value,36,"gametext")))
            CFont:draw(value,"gametext",112+(column-1)*216.5,290+(index-first)*35,36,color,nil,aspect)
        end
    end
end)
addEventHandler("onClientPlayerWasted",localPlayer,function()
    interrupted=true
    cancelMenus("wasted")
    Hud.clear("help")
end,true,"high+10")
addEventHandler("onClientPlayerSpawn",localPlayer,function() interrupted=false end)
-- Custody invokes this before taking ownership of input and camera.
addEvent("frontend:playerState",true)
addEventHandler("frontend:playerState",resourceRoot,function(state)
    interrupted=state=="busted"
    if interrupted then cancelMenus("busted") Hud.clear("help") end
end,false)
addEventHandler("onClientResourceStop",root,function(resource)
    local remove={}
    for menu,entry in pairs(menus) do
        if resource==getThisResource() or entry.owner==resource then remove[#remove+1]=menu end
    end
    for _,menu in ipairs(remove) do destroyMenu(menu) end
end)
