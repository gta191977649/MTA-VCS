local ped, timer

local function removeShopkeeper()
    if isElement(ped) then destroyElement(ped) end
    if isTimer(timer) then killTimer(timer) end
    ped, timer = nil, nil
end

local function updateShopkeeper(def, dimension)
    if not isElement(ped) then
        local model = getPedestrianModel(def[1])
        if not model then return end
        ped = createInteriorPed(model, def[2], def[3], def[4] + 1, def[5], getElementInterior(localPlayer), dimension)
        if not ped then return end
        setElementFrozen(ped, true)
        setPedVoice(ped, "PED_TYPE_DISABLED")
    end
    local x, y, z = getElementPosition(localPlayer)
    if getDistanceBetweenPoints3D(x, y, z, def[2], def[3], def[4]) < 8 then
        setPedLookAt(ped, x, y, z, 1400, 500, localPlayer)
    end
end

local function enterShop()
    removeShopkeeper()
    if not isInteriorMapRunning() then return end
    local dimension = getElementDimension(localPlayer)
    local def
    for _,catalog in ipairs({NativeShopkeepers,InteriorShopkeepers}) do
        for key,row in pairs(catalog) do
            if getElementInterior(localPlayer)==exports.vcs:resolveInteriorScope(1,key) then def=row break end
        end
        if def then break end
    end
    if def then
        timer = setTimer(updateShopkeeper, 1000, 0, def, dimension)
        updateShopkeeper(def, dimension)
    end
end

bindInteriorPopulation(enterShop, removeShopkeeper)
