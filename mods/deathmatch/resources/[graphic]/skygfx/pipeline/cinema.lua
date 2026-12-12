function createCinemaScreenMaterial(target,raster,texture)
    if not isElement(target) or type(raster)~="string" or not isElement(texture) then return false end
    local kind=getElementType(target)
    local types="object"
    if kind=="building" then
        -- World shaders have no per-building target. Only use the dedicated auditorium rasters.
        local number=raster:match("^miata_screen([123])$")
        if not number or getElementID(target)~="mt_screen"..number then return false end
        target=nil
        types="world,object"
    elseif kind~="object" then return false end
    local shader=dxCreateShader("shader/theaterSchedule.fx",14,0,false,types)
    if not shader then return false end
    if not dxSetShaderValue(shader,"ScheduleTexture",texture)
        or not engineApplyShaderToWorldTexture(shader,raster,target,false) then
        destroyElement(shader)
        return false
    end
    setElementParent(shader,getResourceDynamicElementRoot(sourceResource or getThisResource()))
    return shader
end
