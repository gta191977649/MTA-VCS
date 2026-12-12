function createCinemaScreenMaterial(target,raster,texture)
    if not isElement(target) or type(raster)~="string" or not isElement(texture) then return false end
    local kind=getElementType(target)
    local types="object"
    local glass=raster=="vcsw_vi4673429d53742746" and getElementID(target)=="vi4591"
    if kind=="building" then
        -- World shaders have no per-building target. Only use the dedicated screen rasters.
        local number=raster:match("^miata_screen([123])$")
        local id=getElementID(target)
        local lounge=raster=="miata_tv_2" and id=="mt_leisure"
        if not lounge and not glass and (not number or id~="mt_screen"..number) then return false end
        target=nil
        types="world,object"
    elseif kind~="object" then return false end
    local effect=glass and "shader/television.fx" or "shader/theaterSchedule.fx"
    local shader=dxCreateShader(effect,14,0,glass,types)
    if not shader then return false end
    if not dxSetShaderValue(shader,"ScheduleTexture",texture)
        or not engineApplyShaderToWorldTexture(shader,raster,target,glass) then
        destroyElement(shader)
        return false
    end
    setElementParent(shader,getResourceDynamicElementRoot(sourceResource or getThisResource()))
    return shader
end

-- Atlas-backed CRTs need a separate glass surface to preserve the surrounding furniture.
function drawTelevisionScreen(center,normal,width,height,texture)
    local x,y,z=unpack(center)
    return dxDrawMaterialLine3D(x,y,z+height/2,x,y,z-height/2,texture,width,
        tocolor(255,255,255),false,x+normal[1],y+normal[2],z)
end
