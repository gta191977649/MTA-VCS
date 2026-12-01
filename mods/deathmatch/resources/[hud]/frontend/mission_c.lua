function showPayoutGameText(cash)
    if cash ~= nil then
        cash = Hud.number(cash)
        if not cash then return false end
    end
    local language = getResourceFromName("language")
    local title = language and getResourceState(language) == "running"
        and exports.language:translateText("MISSION_PAYOUT")
    local message = cash and (getVcsText("M_PASS") or "~Y~MISSION PASSED! ~n~$~1~")
        or (getVcsText("M_PASSN") or "~Y~MISSION PASSED!")
    if title then message = "~Y~" .. title .. (cash and "~n~$~1~" or "") end
    if cash then message = message:gsub("~1~",string.format("%d",cash)) end
    showGameText(message,"missionPassed",2000)
    CAudioEngine:playMissionPassedMusic()
    return true
end
addEvent("ui.mission.showpayout",true)
addEventHandler("ui.mission.showpayout",localPlayer,showPayoutGameText,false)

local propertyBought
local function clearPropertyPresentation()
    local row=propertyBought
    if not row then return false end
    propertyBought=nil
    if Hud.message("missionResult",getTickCount())==row.entry then Hud.clear("missionResult",row.owner) end
    CAudioEngine:stopMissionPassedMusic(row.sound)
    return true
end
function showPropertyBought(name,duration)
    if type(name)~="string" or name=="" then return false end
    duration=Hud.number(duration,8000)
    if duration<=0 then return false end
    clearPropertyPresentation()
    showVehicleMissionResult(true,name,{title="~Y~PROPERTY BOUGHT!"})
    local entry=Hud.message("missionResult",getTickCount())
    entry.duration=duration
    propertyBought={owner=Hud.owner(),entry=entry,sound=CAudioEngine:getMissionPassedMusic()}
    return true
end
function clearPropertyBought()
    if propertyBought and propertyBought.owner~=Hud.owner() then return false end
    return clearPropertyPresentation()
end
addEventHandler("onClientPlayerWasted",localPlayer,clearPropertyPresentation)
addEventHandler("frontend:playerState",root,function(state) if state=="busted" then clearPropertyPresentation() end end)
addEventHandler("onClientResourceStop",root,function(resource)
    if propertyBought and (resource==getThisResource() or getResourceName(resource)==propertyBought.owner) then clearPropertyPresentation() end
end)
