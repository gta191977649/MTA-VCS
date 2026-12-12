UI = exports.frontend
DGS = exports.dgs
WEA = exports.skygfx

local function optionalExports(name)
    local resource = getResourceFromName(name)
    if resource and getResourceState(resource) == "running" then
        return exports[name]
    end
    outputChatBox(name .. " is unavailable.")
end
addCommandHandler("hudtext", function(_, style, ...)
    local text = table.concat({...}, " ")
    if text == "" and style then text = ("GameText %s"):format(style) end
    local id = tonumber(style)
    local shown
    if id then
        shown = UI:showGameTextForPlayer(text, id, 3000)
    elseif style then
        shown = UI:showGameText(text, style, 3000)
    end
    if not shown then outputChatBox("Usage: /hudtext <0-8|VEHICLE_NAME|LOCATION_NAME|garage|radio|radioTuning> [text]") end
end)

addCommandHandler("hudcaption", function(_, ...)
    local text = table.concat({...}, " ")
    if text == "" then UI:hideCaptionForPlayer() else UI:showCaptionForPlayer(text, 0) end
end)

addCommandHandler("sound",function(cmd,id) 
    outputChatBox( id )
    playSoundFrontEnd ( id )   
end)


addCommandHandler("sound2",function(cmd,id) 
    outputChatBox( id )
    playSFX("STREAM", 1, 1  )
end)
addCommandHandler("setint",function(cmd,id) 
    setElementInterior(localPlayer,id)
end)

addCommandHandler("setwea",function(cmd,id) 
    local weather = tonumber(id)
    if weather and not exports.skygfx:setVcsWeather(weather) then
        exports.interior:setOutdoorWeather(weather)
    end
end)
addCommandHandler("sett",function(cmd,id) 
    exports.datetime:setClockOverride(tonumber(id) ~= nil)
    if tonumber(id) then setTime(id, 0) end
end)
addCommandHandler("sid",function(cmd,id) 
    setElementModel(localPlayer,id)
end)


--[[
function addObjectOnClick (  button, state, absoluteX, absoluteY, worldX, worldY, worldZ, clickedElement ) 
    if getElementType(clickedElement) == "object" then 
        local x,y,z = getElementPosition(clickedElement)
        outputConsole(string.format("%f,%f,%f",x,y,z))
    end
end 
addEventHandler ( "onClientClick", getRootElement(), addObjectOnClick ) 
]]



function getPositionInFrontOfElement(element)
	local matrix = getElementMatrix ( element )
	local offX = 0 * matrix[1][1] + 5 * matrix[2][1] + 0 * matrix[3][1] + matrix[4][1]
	local offY = 0 * matrix[1][2] + 5 * matrix[2][2] + 0 * matrix[3][2] + matrix[4][2]
	local offZ = 0 * matrix[1][3] + 5 * matrix[2][3] + 0 * matrix[3][3] + matrix[4][3]
	return offX, offY, offZ
end



addCommandHandler("camrestore",function(cmd,id) 
    removeEventHandler ("onClientPreRender",getRootElement(),camera3)
    playSFX("STREAM", 1, 1  )
end)


addCommandHandler("lang",function(cmd,lang) 
    local LANG = optionalExports("language")
    if not LANG then return end
    LANG:setLanguage(lang)
    UI:showTextBox(string.format(LANG:translateText("LANGUAGE_SET"),LANG:getLanguageName()),3000)
end)
addCommandHandler("fix",function(cmd,lang) 
    local veh = getPedOccupiedVehicle(localPlayer)
    if veh then 
        fixVehicle(veh)
        UI:showTextBox("Veh fixed",3000)
    end
    
end)
addCommandHandler("getlang",function(cmd,lang) 
    local LANG = optionalExports("language")
    if not LANG then return end
    outputChatBox(LANG:getLanguage())
        UI:showTextBox("LANG SET",3000)
end)

local freecam = false
local radarVisibility

local function restoreRadar()
    if not radarVisibility then return end
    local radar = getResourceFromName("mradar")
    if radar and getResourceState(radar) == "running" then
        exports.mradar:setMRadarVisible(radarVisibility.radar)
        exports.mradar:setMHudVisible(radarVisibility.hud)
    end
    radarVisibility = nil
end

addEventHandler("onClientResourceStop", resourceRoot, restoreRadar, false)

addCommandHandler("freecam",function(cmd) 
    local CAM = optionalExports("freecam")
    if not CAM then return end
    freecam = not freecam
    if freecam == true then 
        CAM:setFreecamEnabled()
        local radar = getResourceFromName("mradar")
        if radar and getResourceState(radar) == "running" then
            radarVisibility = {radar = exports.mradar:getMRadarVisible(), hud = exports.mradar:getMHudVisible()}
            exports.mradar:setMRadarVisible(false)
            exports.mradar:setMHudVisible(false)
        end
    else
        CAM:setFreecamDisabled()
        setCameraTarget (localPlayer)
        restoreRadar()
    end
    UI:showTextBox(freecam == true and "Freecam Enabled" or "Freecam Disabled",3000)

end) 


function stopDamage (_, weapon)
    if getElementData(localPlayer,"god",false) == true then
        cancelEvent()
        if weapon == 37 and isElementOnFire(localPlayer) then
            setElementOnFire(localPlayer, false)
        end
    end
end
addEventHandler ( "onClientPlayerDamage", localPlayer, stopDamage )

addCommandHandler("dev",
    function()
        setDevelopmentMode(true)
        UI:showTextBox("Dev mode on",3000)
    end
)

cor = 0
addCommandHandler("cor",
    function()
        cor = cor == 0 and 2 or 0
        setCoronaReflectionsEnabled(cor)
        UI:showTextBox("Corona: "..cor,3000)
    end
)
addCommandHandler("wea",
    function(_,id)
        WEA:setVcsWeather(id)
        UI:showTextBox("Weather Set.",3000)
    end
)
addCommandHandler("debugdooranim",function()
    setPedAnimation(localPlayer,"ped","walk_doorpartial")
end)

function disableFilter()
    setColorFilter(0, 0, 0, 0, 0, 0, 0, 0)
end
addCommandHandler("colorfilter", disableFilter)

--[[
local id = engineRequestModel("object")
local dff = engineLoadDFF("MaintenanceDoors1.dff")
local txd = engineLoadTXD("maint1.txd")
engineImportTXD(txd, id)
engineReplaceModel(dff, id)

local obj createObject(id,0,0,5)
local matShader = dxCreateShader( "shader.fx" )
dxSetShaderValue ( matShader, "gColor", 1,1,1,1);
local t = dxCreateTexture("ab_maintDoors.png")
dxSetShaderValue ( matShader, "gTexture", t );
engineApplyShaderToWorldTexture ( matShader,"ab_maintDoors",obj)
function toggleWaterDrawnLast ()
	local bWaterDrawnLast = not isWaterDrawnLast()
	outputChatBox (string.format('setWaterDrawnLast: %s', tostring(bWaterDrawnLast)))
	return setWaterDrawnLast (bWaterDrawnLast)
end
addCommandHandler ('togglewater', toggleWaterDrawnLast)
]]
local clickElement = false
local click_myShader, tec = dxCreateShader ( "fx/tex_names.fx", 1, 0, false, "all" )
addCommandHandler("obj",function() 
    clickElement = not clickElement
    showCursor(clickElement)
end)


function addLabelOnClick ( button, state, absoluteX, absoluteY, worldX, worldY, worldZ, clickedElement )
    --if an element was clicked on screen
    if not clickElement then return end
    engineRemoveShaderFromWorldTexture ( click_myShader, "*" )
    if clickedElement and  getElementType ( clickedElement ) == "object"  then
        local name = getElementID(clickedElement)
        textures = engineGetModelTextures(getElementModel(clickedElement))
        engineApplyShaderToWorldTexture ( click_myShader, "*",clickedElement )
        setClipboard( name )
        outputChatBox(name)
        outputChatBox(getElementModel(clickedElement))
        showCursor(false)
    end
end
addEventHandler ( "onClientClick", root, addLabelOnClick )
