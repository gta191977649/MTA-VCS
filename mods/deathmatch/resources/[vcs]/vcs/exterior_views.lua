-- Share existing exterior placements with an active interior view.
-- Stable interior IDs retain collision, ENEX, radio and spawning ownership.
local CEntryExit = {visibleObjects={}}
local active, nextScan, buildingRevision = false, 0, nil
-- PS2 swap pairs: 1517->6456, 979->6458 and 5501->7085.
-- The Compound retains its original opaque blinds.
local views = {
    {alias="MIATA",shells={
        lh_buildingg2=true,lodbuildingg2=true,
        dr_cin_a=true,dr_cin_b=true,dr_cin_neon=true,
    }},
    {alias="ARMYH",shells={apn_sh_ext=true,lod_sh_ext=true}},
    {alias="SFDOCK",shells={dks_sh_ext=true}},
    {alias="SAFE_BEACH",shells={nbw_sh_ext=true}},
    {alias="VC_STANDING_VICE_POINT",shells={
        od_bighotel_dy=true,lodbighotel_dy=true,
        od_hotel_windows=true,lodhotel_windows=true,
    }},
}

local scanX, scanY

local function restore()
    active, buildingRevision = false, nil
    scanX, scanY = nil, nil
    for element in pairs(CEntryExit.visibleObjects) do
        if isElement(element) then setElementInterior(element, 0) end
    end
    CEntryExit.visibleObjects = {}
end

local function includeExterior()
    local x, y = getCameraMatrix()
    if not scanX or (x - scanX)^2 + (y - scanY)^2 > 100^2 then
        scanX, scanY, buildingRevision = x, y, nil
    end
    local buildings, revision = exports.eagleLoader:getExteriorPlacements(buildingRevision, false, scanX, scanY)
    buildingRevision = revision
    if not buildings then return end
    for _,element in ipairs(buildings) do
        local id = getElementID(element) or ""
        -- A native building's facade can still draw at alpha zero. Leave both
        -- the shell and its LOD in the exterior while sharing the street.
        if not active.shells[id] and not active.shells[id:gsub("_lod_detail$","")]
            and not CEntryExit.visibleObjects[element] then
            CEntryExit.visibleObjects[element] = true
            setElementInterior(element,active.interior)
            setElementCollisionsEnabled(element,false)
        end
    end
end

addEventHandler("onClientElementStreamIn",root,function()
    local state = CEntryExit.visibleObjects[source]
    if state then
        setElementCollisionsEnabled(source,false)
    end
end,true,"low-100")

local function update()
    local interior = getCameraInterior()
    local view
    for _,candidate in ipairs(views) do
        if interior==getInteriorId(candidate.alias) then view=candidate break end
    end
    if not view then
        if active then restore() end
        return
    end
    if active and active~=view then restore() end
    if not active then
        view.interior=interior
        active,nextScan=view,0
    end
    local now = getTickCount()
    if now >= nextScan then
        nextScan = now+1000
        includeExterior()
    end
end

-- Restore original area IDs before the loader recomputes collision ownership.
addEventHandler("onClientElementInteriorChange",localPlayer,function()
    if active then restore() end
end,false,"high+100")
addEventHandler("onClientPreRender",root,update,false,"high+100")
addEventHandler("onClientElementDestroy",root,function() CEntryExit.visibleObjects[source]=nil end)
addEventHandler("onClientResourceStop",resourceRoot,restore)
