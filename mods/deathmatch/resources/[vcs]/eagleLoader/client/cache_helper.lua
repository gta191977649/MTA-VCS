-- ========================================
-- Global Asset/Model Cache Tables
-- ========================================
globalCache = {}
mapStockModelIDs = {}
-- The original SA street furniture carries the Vice City light effects and
-- native collision behaviour. Baked map variants share the same physical pole.
local streetLightModels = {
    mtraffic1=1283, mtraffic2=1284, lamppost1=1297, lamppost2=1290, lamppost3=1226,
    mlamppost=1294, streetlamp1=1232, streetlamp2=1231, bollardlight=1215, doublestreetlght1=1295,
}

function getStreetLightModel(id)
    if type(id) == "string" then return streetLightModels[(id:gsub("_%x%x%x%x%x$", ""))] end
end

idCache     = {}
resourceIDCache = {}
reverseID   = {}
allocatedModelIDs = {} -- only IDs returned by engineRequestModel may be freed

-- Check the full GTA:SA object catalog instead of assuming every numeric ID
-- below 20000 is a stock object. Newer MTA builds can return custom allocations
-- inside that range (for example, Monaco received model ID 5091).
function isSAModelID(modelID)
    modelID = tonumber(modelID)
    return modelID and saObjectIDSet and saObjectIDSet[modelID] == true or false
end

function isSAPhysicsObjectID(modelID)
    modelID = tonumber(modelID)
    return modelID
        and saPhysicsObjectIDSet
        and saPhysicsObjectIDSet[modelID] == true
        or false
end
skippedSAIDs = {
    -- The game instantiates these meshes for world markers independently of Eagle.
    [1316] = true, -- hoop
    [1317] = true, -- cylinder
    [1318] = true, -- arrow
    [1559] = true, -- diamond_3
    [6694] = true,
}
reservedSkippedSAIDs = {}

local function isSkippedSAID(modelID)
    return skippedSAIDs[tonumber(modelID)] and true or false
end

local function reserveSkippedSAID(modelID)
    modelID = tonumber(modelID)
    if modelID then
        reservedSkippedSAIDs[modelID] = true
    end
end

local function freeRejectedCustomModel(modelID)
    if not (modelID and engineFreeModel) then return end
    local ok, result = pcall(engineFreeModel, modelID)
    if not ok or result == false then
        outputDebugString2(string.format(
            "Could not free rejected extended custom model ID %s.",
            tostring(modelID)
        ), 2)
    end
end

local function modelIDIsInUse(modelID)
    if reverseID[modelID] or allocatedModelIDs[modelID] then
        return true
    end

    for _, stockIDs in pairs(mapStockModelIDs) do
        if stockIDs[modelID] then return true end
    end

    for _, overrides in pairs(modelOverrides or {}) do
        if overrides[modelID] then
            return true
        end
    end

    return false
end

local function requestAvailableSAModel(logicalID)
    if not allocateDefaultIDs then return false end

    while true do
        local candidate = tonumber(engineRequestSAModel('object'))
        if not candidate then return false end

        if candidate < 0 or candidate > 19999 then
            outputDebugString2(string.format(
                "Skipping out-of-range SA fallback model ID %s for logical ID %s",
                tostring(candidate), tostring(logicalID)
            ), 2)
        elseif isSAPhysicsObjectID(candidate) then
            -- Arbitrary custom definitions must not inherit hard-coded GTA
            -- behavior from dynamic stock models such as traffic lights,
            -- breakable props, or physics objects. Those slots are only safe
            -- when a definition explicitly opts into one via nativeModel.
            outputDebugString2(string.format(
                "Skipping physics-tagged SA fallback model ID %s for logical ID %s",
                tostring(candidate), tostring(logicalID)
            ))
        elseif isSkippedSAID(candidate) then
            outputDebugString2(string.format(
                "Skipping reserved SA fallback model ID %s for logical ID %s",
                tostring(candidate), tostring(logicalID)
            ))
            reserveSkippedSAID(candidate)
        elseif modelIDIsInUse(candidate) then
            -- The SA list contains duplicate rows and can also overlap a
            -- below-cap ID returned by engineRequestModel. Never hand an ID to
            -- two logical models at the same time.
        else
            return candidate
        end
    end
end

-- ========================================
-- Model ID Request (unique per logical key)
-- ========================================
function getResourceModelID(resourceName, modelID)
    if resourceName == "vcs" then
        local streetLight = getStreetLightModel(modelID)
        if streetLight then return streetLight end
    end
    if resourceName then
        return resourceIDCache[resourceName] and resourceIDCache[resourceName][modelID]
    end
    return idCache[modelID]
end

function refreshSharedModelID(modelID, removedID)
    if idCache[modelID] ~= removedID then
        return
    end

    idCache[modelID] = nil
    for _, scopedCache in pairs(resourceIDCache) do
        if scopedCache[modelID] then
            idCache[modelID] = scopedCache[modelID]
            return
        end
    end
end

local function requestCustomModelID(modelID, modelType, rejectedAt)
    local newID
    for _ = 1, 8 do
        newID = engineRequestModel(modelType)
        if isSkippedSAID(newID) then
            outputDebugString2(string.format("Skipping reserved SA model ID %s for logical ID %s", tostring(newID), tostring(modelID)))
            reserveSkippedSAID(newID)
            newID = nil
        else
            break
        end
    end

    newID = tonumber(newID)
    -- Objects, pedestrians and vehicles draw from the same custom ID pool.
    -- The map can reuse stock objects while actors still need custom slots.
    local limit = 19999 - (allocateDefaultIDs and dynamicModelHeadroom or 0)
    if newID and capAt19999 and newID > limit then
        outputDebugString2(string.format(
            "Custom model ID %s exceeds the map allocation limit %d; using a stock object for %s.",
            tostring(newID), limit, tostring(modelID)
        ))
        freeRejectedCustomModel(newID)
        if rejectedAt then rejectedAt[modelType] = getTickCount() end
        newID = nil
    end
    return newID
end

function requestModelID(modelID, resourceName, modelType, rejectedAt)
    if not modelID then return false end

    if resourceName then
        resourceIDCache[resourceName] = resourceIDCache[resourceName] or {}
    end
    local scopedCache = resourceName and resourceIDCache[resourceName]
    local cachedID = tonumber(scopedCache and scopedCache[modelID] or nil)
    if not scopedCache then cachedID = tonumber(idCache[modelID]) end
    if cachedID then return cachedID, false, allocatedModelIDs[cachedID] == true end

    modelType = modelType or "object"
    local newID
    -- Adjacent definitions often get the same over-budget ID back immediately
    -- after freeing it. Reuse the stock pool during this tick of this load.
    if rejectedAt and rejectedAt[modelType] == getTickCount() and capAt19999 and allocateDefaultIDs then
        newID = requestAvailableSAModel(modelID)
    end
    local engineAllocated = false
    if not newID then
        newID = requestCustomModelID(modelID, modelType, rejectedAt)
        engineAllocated = newID ~= nil
        if not newID then newID = requestAvailableSAModel(modelID) end
    end
    if not newID then return false end

    if scopedCache then scopedCache[modelID] = newID end
    idCache[modelID] = idCache[modelID] or newID
    reverseID[newID] = modelID
    -- Only allocations from engineRequestModel may be freed on unload.
    if engineAllocated then allocatedModelIDs[newID] = true end
    return newID, true, engineAllocated
end

-- ========================================
-- Generic Asset Loader (with per-resource cache)
-- ========================================
local function requestAsset(path, resourceName, loadFunc)
    if not (path and resourceName and loadFunc) then return false end

    globalCache[resourceName] = globalCache[resourceName] or {}

    if not isElement(globalCache[resourceName][path]) and fileExists(path) then
        globalCache[resourceName][path] = loadFunc(path)
    end

    return globalCache[resourceName][path] or false
end

-- ========================================
-- Specialized Asset Requests
-- ========================================
function requestTextureArchive(path, resourceName)
    return requestAsset(path, resourceName, engineLoadTXD)
end

function requestCollision(path, resourceName)
    return requestAsset(path, resourceName, engineLoadCOL)
end

function requestModel(path, resourceName)
    return requestAsset(path, resourceName, engineLoadDFF)
end
