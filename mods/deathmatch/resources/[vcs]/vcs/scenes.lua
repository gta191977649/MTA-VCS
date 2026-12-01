-- Import scopes identify spaces; multiplayer dimensions never identify map geometry.
local file=assert(fileOpen("interiors.json",true),"Missing VCS interior registry")
local registry=assert(fromJSON(fileRead(file,fileGetSize(file))))
fileClose(file)
function getInteriorId(sceneKey)
    return registry.aliases[tostring(sceneKey)] or registry.scenes[tostring(sceneKey)] or false
end
function resolveInteriorScope(interior,dimension)
    return registry.scenes[tostring(tonumber(interior) or 0)..":"..tostring(tonumber(dimension) or 0)] or false
end

if not localPlayer then
    addEventHandler("onResourceStart",resourceRoot,function()
        if getElementData(root,"vcs:interiorRegistryVersion")==registry.version then return end
        for _,player in ipairs(getElementsByType("player")) do
            local oldInterior,oldDimension=getElementInterior(player),getElementDimension(player)
            local mapped=resolveInteriorScope(oldInterior,oldDimension)
            if mapped and (oldInterior~=0 or oldDimension~=0) and not isPedDead(player) then
                setElementInterior(player,mapped)
                setElementDimension(player,0)
            end
        end
        setElementData(root,"vcs:interiorRegistryVersion",registry.version,"local","deny")
    end,false)
end
