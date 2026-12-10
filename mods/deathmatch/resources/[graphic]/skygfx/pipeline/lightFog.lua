-- The fog sprites sit above the surface beneath a 2DFX light. Cache the
-- collision queries while the camera remains near the corresponding fixtures.
local patches = {}
local broken = setmetatable({}, {__mode="k"})
local function objectBreak()
    if not wasEventCancelled() then broken[source] = true end
end
local function streamIn()
    broken[source] = nil
end
local function collectPatches()
    patches = {}
    local cx,cy,cz = getCameraMatrix()
    local interior,dimension = getCameraInterior(),getElementDimension(localPlayer)
    local hour = getTime()
    local night = hour >= 19 or hour < 7
    for _,kind in ipairs({"building","object"}) do
        for _,element in ipairs(getElementsWithinRange(cx,cy,cz,130,kind,interior,dimension) or {}) do
            local lights = MapLightFog[getElementID(element)]
            if lights and getElementAlpha(element) ~= 0 and not broken[element] then
                for _,light in ipairs(lights) do
                    local mask = light[8]
                    if mask == 96 or night and mask == 64 or not night and mask == 32 then
                        local x,y,z = getPositionFromElementOffset(element,light[1],light[2],light[3])
                        if (x-cx)^2+(y-cy)^2 < 30^2 and math.abs(z-cz)<24 then
                            local hit,_,_,floor = processLineOfSight(x,y,z-.15,x,y,z-21,true,false,false,true,true,false,false,false,element)
                            if hit then
                                patches[#patches+1] = {element=element,light=light,x=x,y=y,z=math.min(z-.15,floor+1.3)}
                            end
                        end
                    end
                end
            end
        end
    end
end

function CPointLights.RenderFogEffect()
    local material = CParticle.GetMaterial("soft")
    if not material or #patches==0 then return end
    local fog = getWorldProperty("Foggyness") or 0
    local cx,cy,cz,tx,ty,tz = getCameraMatrix()
    local forward = Vector3(tx-cx,ty-cy,tz-cz):getNormalized()
    local right = Vector3(forward.y,-forward.x,0):getNormalized()
    local up = right:cross(forward)
    local t = getTickCount()*.0004
    local uv = ParticleRasters.cloudmasked
    local interior,dimension = getCameraInterior(),getElementDimension(localPlayer)
    for _,patch in ipairs(patches) do
        local light,element = patch.light,patch.element
        local always = light[7]>=2
        local amount = always and .45 or fog
        if amount>0 and isElement(element) and getElementInterior(element)==interior and getElementDimension(element)==dimension then
            local radius = always and 3 or 6
            local phase = patch.x*.7+patch.y*.3
            -- Modulate the haze under flashing fittings along with their light.
            if light[9]~=0 then amount=amount*(.65+.35*math.sin(t*5+phase)) end
            for i=0,4 do
                local angle = i*2.4+phase
                local spread = math.sqrt(i/4)*radius*.64
                local x = patch.x+math.cos(angle)*spread+math.sin(t+angle)*.35
                local y = patch.y+math.sin(angle)*spread
                local z = patch.z+math.sin(t*.7+angle)*.25
                local dist = getDistanceBetweenPoints3D(cx,cy,cz,x,y,z)
                local fade = math.min(1,(24-dist)/12)
                if fade>0 then
                    local color = tocolor(light[4],light[5],light[6],math.floor(100*fade*amount))
                    local w,h = radius*.68,radius*.32
                    local function vertex(side,top,u,v)
                        return {x+side*w*right.x+top*h*up.x,y+side*w*right.y+top*h*up.y,z+top*h*up.z,color,u,v}
                    end
                    dxDrawMaterialPrimitive3D("trianglestrip",material,"postfx",
                        vertex(-1,1,uv[1],uv[2]),vertex(1,1,uv[3],uv[2]),
                        vertex(-1,-1,uv[1],uv[4]),vertex(1,-1,uv[3],uv[4]))
                end
            end
        end
    end
end

local scan
function CPointLights.StartFog()
    addEventHandler("onClientObjectBreak",root,objectBreak,true,"low-5")
    addEventHandler("onClientElementStreamIn",root,streamIn)
    scan = setTimer(collectPatches,400,0)
    addEventHandler("onClientPreRender",root,CPointLights.RenderFogEffect,true,"low-20")
end

function CPointLights.StopFog()
    removeEventHandler("onClientObjectBreak",root,objectBreak)
    removeEventHandler("onClientElementStreamIn",root,streamIn)
    if isTimer(scan) then killTimer(scan) end
    removeEventHandler("onClientPreRender",root,CPointLights.RenderFogEffect)
    patches = {}
end

