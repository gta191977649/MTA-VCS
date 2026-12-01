-- Share existing exterior placements with an active safehouse view.
-- Stable interior IDs retain collision, ENEX, radio and spawning ownership.
local CEntryExit = {visibleObjects={}}
local active, nextScan = false, 0
-- PS2 swap pairs: 1517->6456, 979->6458 and 5501->7085.
-- The Compound retains its original opaque blinds.
local views = {
    {alias="ARMYH",shells={apn_sh_ext=true,lod_sh_ext=true}},
    {alias="SFDOCK",shells={dks_sh_ext=true}},
    {alias="SAFE_BEACH",shells={nbw_sh_ext=true}},
    {alias="VC_STANDING_VICE_POINT",shells={
        od_bighotel_dy=true,lodbighotel_dy=true,
        od_hotel_windows=true,lodhotel_windows=true,
    }},
}

local function restore()
    active = false
    for element,state in pairs(CEntryExit.visibleObjects) do
        if isElement(element) then
            setElementData(element,"eagle:exteriorView",false,false)
            setElementInterior(element,state.interior)
            if state.hidden then exports.eagleLoader:setPlacementHidden(element,false) end
            -- The loader already restored room ownership on interior changes.
            setElementCollisionsEnabled(element,state.collisions and getElementInterior(localPlayer)==state.interior)
        end
    end
    CEntryExit.visibleObjects = {}
end

local function includeExterior()
    local loader = getResourceFromName("eagleLoader")
    local loaderRoot = loader and getResourceRootElement(loader)
    if not loaderRoot then return end
    for _,kind in ipairs({"object","building"}) do
        for _,element in ipairs(getElementsByType(kind,loaderRoot)) do
            if getElementInterior(element)==0 and getElementDimension(element)==-1
                and not CEntryExit.visibleObjects[element] then
                local id = getElementID(element) or ""
                CEntryExit.visibleObjects[element] = {
                    interior=0, collisions=getElementCollisionsEnabled(element),
                    hidden=active.shells[id] or active.shells[id:gsub("_lod_detail$","")],
                }
                -- Exterior collisions are already disabled by eagleLoader when
                -- leaving area 0. Recover their desired state when restoring by
                -- letting its normal interior-change handler run after us.
                setElementData(element,"eagle:exteriorView",true,false)
                setElementInterior(element,active.interior)
                setElementCollisionsEnabled(element,false)
                if CEntryExit.visibleObjects[element].hidden then exports.eagleLoader:setPlacementHidden(element,true) end
            end
        end
    end
end

addEventHandler("onClientElementStreamIn",root,function()
    local state = CEntryExit.visibleObjects[source]
    if state then
        setElementCollisionsEnabled(source,false)
        if state.hidden then exports.eagleLoader:setPlacementHidden(source,true) end
    end
end,true,"low-100")

local function update()
    local interior = getElementInterior(localPlayer)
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
