local function bindMarquee(texture)
    local panel=dxCreateShader("shader/miataMarquee.fx",20,0,false,"world,object")
    if not panel then return false end
    local old=dxCreateShader("shader/marqueeLetters.fx",20,0,false,"world,object")
    if old then setElementParent(old,panel) end
    if not old or not dxSetShaderValue(panel,"ScheduleTexture",texture)
        or not engineApplyShaderToWorldTexture(panel,"vcsw_tf07f9cce4dd979bc",nil,false)
        or not engineApplyShaderToWorldTexture(old,"vcsw_tf65291b4b34bc107",nil,false) then
        destroyElement(panel)
        return false
    end
    return panel
end
function createTheaterScheduleMaterial(texture,venue)
    if venue=="miata" and isElement(texture) then return bindMarquee(texture) end
    if not isElement(texture) then return false end
    local shader = dxCreateShader("shader/theaterSchedule.fx", 12, 0, false, "world,object")
    if not shader then return false end
    if not dxSetShaderValue(shader, "ScheduleTexture", texture)
            or not engineApplyShaderToWorldTexture(shader, "vt_showtimes", nil, false) then
        destroyElement(shader)
        return false
    end
    return shader
end
