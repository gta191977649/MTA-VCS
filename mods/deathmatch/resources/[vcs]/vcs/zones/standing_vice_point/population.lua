-- Independent window scenery. These local actors never join ambient traffic or AI.
local CPopulation = {actors={}, paths={}}
local directory = "zones/standing_vice_point/"
local sceneInterior, sceneDimension, started
local nextPath, nextSlot
local vehicles = {{171,445,.802},{175,429,.704},{203,467,.716},{211,405,.802}}
local pedestrians = {16,18,20,24,27,34}
local owned = {}

function CPopulation.Shutdown()
    for _, actor in ipairs(CPopulation.actors) do
        owned[actor.element] = nil
        if isElement(actor.element) then destroyElement(actor.element) end
    end
    CPopulation.actors = {}
    sceneInterior, sceneDimension, started = nil, nil, nil
end

local function loadPaths()
    local file = fileOpen(directory.."population.json", true)
    if not file then return false end
    local data = fromJSON(fileRead(file, fileGetSize(file)))
    local paths = data and data.paths
    fileClose(file)
    if type(paths) ~= "table" then return false end
    for _, path in ipairs(paths) do
        path.length, path.distances = 0, {0}
        for i=2,#path.points do
            local a,b = path.points[i-1],path.points[i]
            path.length = path.length + getDistanceBetweenPoints3D(a[1],a[2],a[3],b[1],b[2],b[3])
            path.distances[i] = path.length
        end
    end
    CPopulation.paths = paths
    return true
end

local function place(element)
    setElementInterior(element, sceneInterior)
    setElementDimension(element, sceneDimension)
    setElementCollisionsEnabled(element, false)
    setElementFrozen(element, true)
    setElementStreamable(element, false)
    setElementData(element, "vcs:windowScenery", true, false)
    owned[element] = true
end

function CPopulation.Initialise()
    if #CPopulation.paths == 0 and not loadPaths() then return end
    sceneInterior = getInteriorId("VC_STANDING_VICE_POINT")
    sceneDimension = getElementDimension(localPlayer)
    started = getTickCount()
    nextPath, nextSlot = 1, 1
end

local function addWindowActor(path, pathIndex, slot, count)
    local p = path.points[1]
    local element, height, speed
    if path.kind == "vehicle" then
        local model = vehicles[(slot+pathIndex-2)%#vehicles+1]
        height, speed = model[3], 9 + slot*.65
        element = createVehicle(model[2],p[1],p[2],p[3]+height)
        if element then
            setElementData(element,"npchlc_traffic:modelProvider","vcs_model",false)
            setElementData(element,"npchlc_traffic:originalModel",model[1],false)
            setVehicleLocked(element,true)
            setVehicleEngineState(element,false)
            setVehicleDamageProof(element,true)
            setVehicleColor(element, 35+slot*22, 30+pathIndex*30, 40+slot*15)
        end
    else
        height, speed = 1.0, .85 + slot*.065
        element = createPed(7,p[1],p[2],p[3]+height)
        if element then
            setElementData(element,"npchlc_traffic:modelProvider","vcs_model",false)
            setElementData(element,"npchlc_traffic:originalModel",pedestrians[slot],false)
            setPedVoice(element,"PED_TYPE_DISABLED")
            setPedAnimation(element,"ped","WALK_civi",-1,true,false,false,false)
        end
    end
    if element then
        place(element)
        CPopulation.actors[#CPopulation.actors+1] = {
            element=element, path=path, height=height, speed=speed,
            offset=(slot-.5)/count*path.length,
            reverse=path.kind=="ped" and slot%2==0,
        }
    end
end

local function sample(path, distance)
    local a,b = 1,#path.points
    while b-a>1 do
        local middle = math.floor((a+b)/2)
        if path.distances[middle] <= distance then a=middle else b=middle end
    end
    local first,last = path.points[a],path.points[b]
    local u = (distance-path.distances[a])/math.max(.001,path.distances[b]-path.distances[a])
    return first[1]+(last[1]-first[1])*u, first[2]+(last[2]-first[2])*u,
           first[3]+(last[3]-first[3])*u
end

function CPopulation.Update()
    local interior = getInteriorId("VC_STANDING_VICE_POINT")
    local provider = getResourceFromName("vcs_model")
    if getElementInterior(localPlayer) ~= interior or not provider or getResourceState(provider) ~= "running" then
        if started then CPopulation.Shutdown() end
        return
    end
    if started and sceneDimension ~= getElementDimension(localPlayer) then
        sceneDimension = getElementDimension(localPlayer)
        for _,actor in ipairs(CPopulation.actors) do setElementDimension(actor.element,sceneDimension) end
    end
    if not started then CPopulation.Initialise() end
    if not started then return end
    -- Model creation may stream on the first visit. Fill the original paths
    -- over several frames while the room fades in.
    local frameStart = getTickCount()
    while CPopulation.paths[nextPath] do
        local path = CPopulation.paths[nextPath]
        local count = path.kind == "vehicle" and 4 or 6
        addWindowActor(path, nextPath, nextSlot, count)
        nextSlot = nextSlot + 1
        if nextSlot > count then nextPath, nextSlot = nextPath + 1, 1 end
        if getTickCount() - frameStart >= 2 then break end
    end
    local elapsed = (getTickCount()-started)/1000
    local hour = getTime()
    for _, actor in ipairs(CPopulation.actors) do
        local path = actor.path
        local distance = (elapsed*actor.speed+actor.offset)%path.length
        if actor.reverse then distance=path.length-distance end
        local x,y,z = sample(path,distance)
        local ahead = math.min(path.length,math.max(0,distance+(actor.reverse and -1 or 1)))
        if ahead == distance then ahead = distance+(actor.reverse and 1 or -1) end
        local tx,ty = sample(path,ahead)
        local heading = -math.deg(math.atan2(tx-x,ty-y))
        if ahead < distance and not actor.reverse or ahead > distance and actor.reverse then heading=heading+180 end
        setElementPosition(actor.element,x,y,z+actor.height,false)
        setElementRotation(actor.element,0,0,heading,"default",true)
        setElementAlpha(actor.element,math.floor(255*math.min(1,distance/12,(path.length-distance)/12)))
        if path.kind=="vehicle" then
            setVehicleOverrideLights(actor.element,(hour<6 or hour>=19) and 2 or 1)
            for _,wheel in ipairs({"wheel_lf_dummy","wheel_rf_dummy","wheel_lb_dummy","wheel_rb_dummy"}) do
                setVehicleComponentRotation(actor.element,wheel,-elapsed*actor.speed*163.7%360,0,0)
            end
        end
    end
end

addEventHandler("onClientPedDamage",root,function() if owned[source] then cancelEvent() end end)
addEventHandler("onClientVehicleDamage",root,function() if owned[source] then cancelEvent() end end)
addEventHandler("onClientPreRender",root,CPopulation.Update)
addEventHandler("onClientResourceStop",resourceRoot,CPopulation.Shutdown)
