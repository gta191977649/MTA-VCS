function isHLCEnabled(npc)
    return isElement(npc) and getElementData(npc, "npc_hlc", false) == true
end

local clientProfiles
if localPlayer then
    clientProfiles = setmetatable({}, {__mode = "k"})
    local function forgetProfile()
        clientProfiles[source] = nil
    end
    addEventHandler("onClientElementDataChange", root, function(key)
        if key == "npc_hlc:profile" or key == "npc_hlc" then forgetProfile() end
    end, true, "high")
    addEventHandler("onClientElementStreamIn", root, forgetProfile)
    addEventHandler("onClientElementStreamOut", root, forgetProfile)
    addEventHandler("onClientElementDestroy", root, forgetProfile)
end

local function getProfileValue(npc, key)
    local profile = clientProfiles and clientProfiles[npc]
    if not profile then
        if not isHLCEnabled(npc) then return false end
        profile = getElementData(npc, "npc_hlc:profile", false)
        if clientProfiles and profile then clientProfiles[npc] = profile end
    end
    return profile and profile[key]
end

function getNPCWalkSpeed(npc)
    return getProfileValue(npc, 1)
end

function getNPCWeaponAccuracy(npc)
    return getProfileValue(npc, 2)
end

function getNPCDriveSpeed(npc)
    return getProfileValue(npc, 3)
end
