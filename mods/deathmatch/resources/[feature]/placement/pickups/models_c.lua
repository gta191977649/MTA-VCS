local image, entries, models = nil, {}, {}

local function readChunk(name)
    local index = entries[name]
    local data = index and engineImageGetFile(image, index)
    if type(data) ~= "string" or #data < 12 then return false end
    local a, b, c, d = data:byte(5, 8)
    local size = 12 + a + 256 * b + 65536 * c + 16777216 * d
    return size <= #data and data:sub(1, size)
end

local function loadModel(name)
    local geometry = readChunk(name .. ".dff")
    local dictionary = readChunk(name .. ".txd")
    if not geometry or not dictionary then return false end
    local id = engineRequestModel("object", 1271)
    if not id then return false end
    local txd = engineLoadTXD(dictionary)
    local dff = txd and engineImportTXD(txd, id) and engineLoadDFF(geometry)
    if dff and engineReplaceModel(dff, id, true) then return id end
    engineFreeModel(id)
    if dff then destroyElement(dff) end
    if txd then destroyElement(txd) end
    return false
end

local function setPickupModel(pickup)
    if not image or getElementType(pickup) ~= "pickup" then return end
    local name = getElementData(pickup, "placement:pickupModel", false)
    if type(name) ~= "string" then return end
    name = name:lower()
    local id = models[name]
    if not id then
        id = loadModel(name)
        if not id then
            outputDebugString("[placement] Could not load pickup model " .. name, 2)
            return
        end
        models[name] = id
    end
    -- The server retains the pickup's reward, hit volume and respawn state.
    setPickupType(pickup, 3, id)
end

addEventHandler("onClientResourceStart", resourceRoot, function()
    image = engineLoadIMG("pickups/models.img")
    local files = image and engineImageGetFiles(image)
    if type(files) ~= "table" then
        outputDebugString("[placement] Could not open pickups/models.img", 1)
        return
    end
    for index, name in ipairs(files) do entries[name] = index - 1 end
    for _, pickup in ipairs(getElementsByType("pickup", resourceRoot, true)) do setPickupModel(pickup) end
end, false)

addEventHandler("onClientElementStreamIn", resourceRoot, function() setPickupModel(source) end)
addEventHandler("onClientElementDataChange", resourceRoot, function(key)
    if key == "placement:pickupModel" and isElementStreamedIn(source) then setPickupModel(source) end
end)

addEventHandler("onClientResourceStop", resourceRoot, function()
    for _, id in pairs(models) do engineFreeModel(id) end
end, false)
