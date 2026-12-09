local skylineObject, skylineModel, skylineTxd, skylineDff
local colourApplied = false

function CutsceneScenery.DeleteCutsceneData()
    if isElement(skylineObject) then destroyElement(skylineObject) end
    if skylineModel then
        engineRestoreModel(skylineModel)
        engineFreeModel(skylineModel)
    end
    if isElement(skylineDff) then destroyElement(skylineDff) end
    if isElement(skylineTxd) then destroyElement(skylineTxd) end
    skylineObject, skylineModel, skylineDff, skylineTxd = nil, nil, nil, nil
    if colourApplied then
        local graphics = getResourceFromName("skygfx")
        if graphics and getResourceState(graphics) == "running" then
            exports.skygfx:clearCutsceneExtraColour()
        end
        colourApplied = false
    end
end

local function createSkyline(dimension)
    skylineModel = engineRequestModel("object")
    if not skylineModel then return false end
    skylineTxd = engineLoadTXD("scenery/diego_skyline.txd")
    if not skylineTxd or not engineImportTXD(skylineTxd, skylineModel) then return false end
    skylineDff = engineLoadDFF("scenery/diego_skyline.dff")
    if not skylineDff or not engineReplaceModel(skylineDff, skylineModel, true) then return false end
    local x, y, z, rx, ry, rz = unpack(CutsceneScenery.skyline)
    skylineObject = createObject(skylineModel, x, y, z, rx, ry, rz, true)
    if not skylineObject then return false end
    engineSetModelLODDistance(skylineModel, 1500, true)
    setElementDimension(skylineObject, dimension)
    setElementDoubleSided(skylineObject, true)
    setElementCollisionsEnabled(skylineObject, false)
    setElementStreamable(skylineObject, false)
    return true
end

function CutsceneScenery.SetupCutscene(entry, dimension)
    CutsceneScenery.DeleteCutsceneData()
    local stage = CutsceneScenery.scenes[entry.id]
    if not stage then return false, "Missing cutscene stage" end
    local direction
    if entry.id == 8 or entry.id == 12 then direction = {0.01, 0.89, 0.47} end
    colourApplied = exports.skygfx:setCutsceneExtraColour(stage.colour, direction)
    if not colourApplied then return false, "Could not apply cutscene lighting" end
    if entry.swapHash == 2009210288 and not createSkyline(dimension) then
        CutsceneScenery.DeleteCutsceneData()
        return false, "Could not load Diego's skyline"
    end
    return stage.interior
end

addEventHandler("onClientResourceStop", resourceRoot, CutsceneScenery.DeleteCutsceneData, false)
