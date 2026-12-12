-- Raster mask for the three faces of the original Little Havana lightbox.
local rows,target,material,font
local white=tocolor(255,255,255)

local function release()
    if isElement(material) then destroyElement(material) end
    if isElement(target) then destroyElement(target) end
    material,target=nil,nil
end

local function refresh()
    if not rows then return end
    if not isElement(target) then target=dxCreateRenderTarget(896,480,false) end
    if not target or not dxSetRenderTarget(target,true) then release() return false end
    font=font or dxCreateFont("arial.ttf",38,true,"antialiased") or "default-bold"
    local size=font=="default-bold" and 2.8 or 1
    dxDrawText("N O W   S H O W I N G",56,38,840,123,white,size,font,"center","center",true)
    for i,row in ipairs(rows) do
        local top=126+95*(i-1)
        local title=utf8.upper(row.title)
        local status=title:sub(1,#"► ")=="► " and "►" or "NEXT"
        if title=="NEXT SHOW" then status="" end
        local statusScale=math.min(size*.66,72/math.max(1,dxGetTextWidth(status,1,font)))
        if status=="►" then title=title:sub(#"► "+1) end
        local titleWidth=520
        local scale=math.min(size,size*titleWidth/math.max(1,dxGetTextWidth(title,size,font)))
        scale=math.max(size*.52,scale)
        if dxGetTextWidth(title,scale,font)>titleWidth then
            -- Keep long film names inside their own row, clear of the start time.
            local split,widest=nil,titleWidth
            for pos in title:gmatch("() ") do
                local width=math.max(dxGetTextWidth(title:sub(1,pos-1),scale,font),
                    dxGetTextWidth(title:sub(pos+1),scale,font))
                if width<widest then split,widest=pos,width end
            end
            if split then
                title=title:sub(1,split-1).."\n"..title:sub(split+1)
            else
                title=fitDialogText(title,titleWidth-dxGetTextWidth("...",scale,font),{scale=scale,face=font}).."..."
            end
        end
        dxDrawText(tostring(i),52,top,105,top+74,white,size,font,"center","center",true)
        dxDrawText(status,103,top,185,top+74,white,statusScale,font,"center","center",true)
        dxDrawText(title,197,top,197+titleWidth,top+74,white,scale,font,"left","center",true)
        dxDrawText(row.time,747,top,865,top+74,white,size*.67,font,"right","center",true)
    end
    dxSetRenderTarget()
    local gfx=getResourceFromName("skygfx")
    if not isElement(material) and gfx and getResourceState(gfx)=="running" then
        material=exports.skygfx:createTheaterScheduleMaterial(target,"miata")
    end
    return isElement(material)
end

function SetMiataMarqueeRows(value)
    rows=type(value)=="table" and #value>0 and value or nil
    if rows then return refresh() end
    release()
    return true
end
addEventHandler("onClientRestore",root,function(cleared)
    if rows and (cleared or not isElement(material)) then refresh() end
end)
addEventHandler("onClientResourceStart",root,function(resource)
    if rows and getResourceName(resource)=="skygfx" then refresh() end
end)
addEventHandler("onClientResourceStop",resourceRoot,release,false)

