-- CStoredCar owns appearance snapshots; CVehicle creation stays with vcs_vehicle.
local db=assert(dbConnect("sqlite","personal_vehicles.db","","","batch=0"))
assert(dbExec(db,"CREATE TABLE IF NOT EXISTS user_vehicle(id INTEGER PRIMARY KEY AUTOINCREMENT, owner TEXT NOT NULL, data TEXT NOT NULL)"))
assert(dbExec(db,"CREATE INDEX IF NOT EXISTS user_vehicle_owner ON user_vehicle(owner)"))
local active,previews,players={},{},{}
local shoppingSessions={}
local sessionSerial=0
local vehicleOwners=setmetatable({},{__mode="k"})
local CStoredCar={}

local function owner(player)
    if not isElement(player) or getElementType(player)~="player" then return false end
    local account=getPlayerAccount(player)
    return account and not isGuestAccount(account) and "account/"..getAccountName(account) or false
end
local function query(sql,...)
    local handle=dbQuery(db,sql,...)
    return handle and dbPoll(handle,-1)
end
local function records(key)
    local rows=query("SELECT id,data FROM user_vehicle WHERE owner=? ORDER BY id",key)
    if not rows then return false end
    local result={}
    for _,row in ipairs(rows) do
        local data=fromJSON(row.data)
        if data and PersonalVehicleCatalog[data.model] then
            data.id=row.id
            result[#result+1]=data
        end
    end
    return result
end
local function find(player,id)
    local key=owner(player)
    if not key or type(id)~="number" or id%1~=0 then return false end
    local rows=query("SELECT data FROM user_vehicle WHERE owner=? AND id=?",key,id)
    local data=rows and rows[1] and fromJSON(rows[1].data)
    if not data or not PersonalVehicleCatalog[data.model] then return false end
    data.id=id
    return data,key
end
local function publish(key)
    local data=records(key)
    if not data then return false end
    for _,player in ipairs(getElementsByType("player")) do
        if owner(player)==key then triggerClientEvent(player,"personal_vehicle:profile",resourceRoot,data) end
    end
    return data
end
function CStoredCar.StoreCar(vehicle)
    return {color={getVehicleColor(vehicle,true)},paintjob=getVehiclePaintjob(vehicle),
        upgrades=getVehicleUpgrades(vehicle),variants={getVehicleVariant(vehicle)},
        headlights={getVehicleHeadLightColor(vehicle)},plate=getVehiclePlateText(vehicle)}
end
function CStoredCar.RestoreCar(vehicle,mod)
    if type(mod)~="table" then return end
    if type(mod.color)=="table" then setVehicleColor(vehicle,unpack(mod.color)) end
    if type(mod.headlights)=="table" then setVehicleHeadLightColor(vehicle,unpack(mod.headlights)) end
    if type(mod.variants)=="table" then setVehicleVariant(vehicle,unpack(mod.variants)) end
    for _,upgrade in ipairs(mod.upgrades or {}) do addVehicleUpgrade(vehicle,upgrade) end
    if type(mod.paintjob)=="number" then setVehiclePaintjob(vehicle,mod.paintjob) end
    if type(mod.plate)=="string" then setVehiclePlateText(vehicle,mod.plate) end
end
local function save(state)
    if not isElement(state.vehicle) then return true end
    local data={model=state.model,mod=CStoredCar.StoreCar(state.vehicle)}
    return query("UPDATE user_vehicle SET data=? WHERE owner=? AND id=?",toJSON(data,true),state.owner,state.id)~=false
end
local function retire(state)
    if not state then return true end
    if not save(state) then return false end
    active[state.owner]=nil
    vehicleOwners[state.vehicle]=nil
    if isElement(state.vehicle) then destroyElement(state.vehicle) end
    return true
end

function getGarageScene() return GarageScene end
function loadPersonalVehicle(player)
    local key=owner(player)
    players[player]=key or nil
    local data=key and records(key) or {}
    if data then triggerClientEvent(player,"personal_vehicle:profile",resourceRoot,data) end
    return data
end
function getPlayerPersonalVehicles(player)
    local key=owner(player)
    return key and records(key) or false
end
function getPlayerPeronsalVehicles(player) return getPlayerPersonalVehicles(player) end
function addPersonalVehicle(player,data)
    local key=owner(player)
    if type(data)=="number" then data={model=data} end
    if not key or type(data)~="table" or not PersonalVehicleCatalog[data.model] then return false end
    local stored={model=data.model,mod=type(data.mod)=="table" and data.mod or nil}
    local handle=dbQuery(db,"INSERT INTO user_vehicle(owner,data) VALUES (?,?)",key,toJSON(stored,true))
    if not handle then return false end
    local result,_,id=dbPoll(handle,-1)
    if result==false or not id then return false end
    publish(key)
    return id
end
-- Account-wide exclusion shared by dealers and residential garages.
function beginPersonalVehicleSession(player)
    local key=owner(player)
    if not key or shoppingSessions[key] or not sourceResource then return false end
    sessionSerial=sessionSerial+1
    shoppingSessions[key]={token=sessionSerial,resource=sourceResource,player=player}
    return sessionSerial
end
function endPersonalVehicleSession(player,token)
    for key,state in pairs(shoppingSessions) do
        if state.player==player and state.token==token and state.resource==sourceResource then
            shoppingSessions[key]=nil return true
        end
    end
    return false
end
function purchasePersonalVehicle(player,model,price,mod,token)
    local key=owner(player)
    local state=key and shoppingSessions[key]
    if not state or state.player~=player or state.resource~=sourceResource or state.token~=token
        or getResourceName(sourceResource)~="carshop" or not PersonalVehicleCatalog[model]
        or type(price)~="number" or price%1~=0 or price<=0 then return false,"invalid" end
    if not query("BEGIN IMMEDIATE") then return false,"database" end
    local cars=records(key)
    if not cars then query("ROLLBACK") return false,"database" end
    for _,car in ipairs(cars) do
        if car.model==model then query("ROLLBACK") return false,"owned" end
    end
    if getPlayerMoney(player)<price then query("ROLLBACK") return false,"funds" end
    if not takePlayerMoney(player,price) then query("ROLLBACK") return false,"funds" end
    local handle=dbQuery(db,"INSERT INTO user_vehicle(owner,data) VALUES (?,?)",key,toJSON({model=model,mod=mod},true))
    local result,_,id
    if handle then result,_,id=dbPoll(handle,-1) end
    if not result or not id or not query("COMMIT") then
        query("ROLLBACK") givePlayerMoney(player,price)
        return false,"database"
    end
    publish(key)
    return id
end
addEventHandler("onResourceStop",root,function(resource)
    for key,state in pairs(shoppingSessions) do if state.resource==resource then shoppingSessions[key]=nil end end
end)
function getSpawnedPersonalVehicle(player)
    local state=active[owner(player)]
    return state and isElement(state.vehicle) and state.vehicle or false
end
function isPersonalVehicle(vehicle)
    return vehicleOwners[vehicle]~=nil
end
function isPlayerPersonalVehicle(player,vehicle)
    local state=vehicleOwners[vehicle]
    return state~=nil and state.owner==owner(player)
end
function addPersonalVehicleMods(player,vehicle)
    local state=vehicleOwners[vehicle]
    if not state or state.owner~=owner(player) or not save(state) then return false end
    publish(state.owner)
    return true
end
function despawnPersonalVehicles(player)
    local key=owner(player)
    if not key then return false end
    local state=active[key]
    if state and not retire(state) then return false end
    publish(key)
    return true
end
local function create(player,id,x,y,z,heading,interior,dimension)
    local data,key=find(player,id)
    if not data or type(x)~="number" or type(y)~="number" or type(z)~="number" then return false end
    local vehicle=exports.vcs_vehicle:createVcsVehicle(data.model,x,y,z,0,0,heading or 0)
    if not vehicle then return false end
    setElementInterior(vehicle,interior or 0)
    setElementDimension(vehicle,dimension or 0)
    CStoredCar.RestoreCar(vehicle,data.mod)
    return vehicle,data,key
end
function spawnPersonalVehicle(player,id,x,y,z,heading,interior,dimension,warpPlayer)
    local previous=active[owner(player)]
    if previous and isElement(previous.vehicle) then
        for _,occupant in pairs(getVehicleOccupants(previous.vehicle)) do
            if occupant~=player then return false end
        end
    end
    if previous and not save(previous) then return false end
    -- Read after saving, so selecting the same vehicle restores its latest paint/mods.
    local vehicle,data,key=create(player,id,x,y,z,heading,interior,dimension)
    if not vehicle then return false end
    if previous and not retire(previous) then destroyElement(vehicle) return false end
    local state={vehicle=vehicle,id=id,model=data.model,owner=key,player=player}
    active[key],vehicleOwners[vehicle]=state,state
    setElementData(vehicle,"personal_vehicle:id",id,"broadcast","deny")
    if warpPlayer and not warpPedIntoVehicle(player,vehicle,0) then retire(state) return false end
    return vehicle
end
function destroyPersonalVehiclePreview(player)
    local vehicle=previews[player]
    previews[player]=nil
    if isElement(vehicle) then destroyElement(vehicle) end
    return true
end
function createPersonalVehiclePreview(player,id,dimension)
    if not sourceResource or getResourceName(sourceResource)~="garage" then return false end
    local x,y,z,heading=unpack(GarageScene.position)
    local vehicle=create(player,id,x,y,z,heading,GarageScene.interior,dimension)
    if not vehicle then return false end
    destroyPersonalVehiclePreview(player)
    previews[player]=vehicle
    setElementFrozen(vehicle,true)
    setVehicleDamageProof(vehicle,true)
    setVehicleEngineState(vehicle,false)
    setElementData(vehicle,"personal_vehicle:preview",true,"broadcast","deny")
    return vehicle
end

addEvent("personal_vehicle:ready",true)
addEventHandler("personal_vehicle:ready",resourceRoot,function() if client then loadPersonalVehicle(client) end end,false)
local function release(player)
    for key,state in pairs(shoppingSessions) do if state.player==player then shoppingSessions[key]=nil end end
    destroyPersonalVehiclePreview(player)
    local key=players[player]
    local state=key and active[key]
    if state and state.player==player and not retire(state) then
        outputDebugString("Personal vehicles: appearance save failed during player cleanup",1)
        active[key]=nil
        vehicleOwners[state.vehicle]=nil
        if isElement(state.vehicle) then destroyElement(state.vehicle) end
    end
    players[player]=nil
end
for _,event in ipairs({"onPlayerLogin","onPlayerLogout"}) do
    addEventHandler(event,root,function() release(source) loadPersonalVehicle(source) end)
end
addEventHandler("onPlayerQuit",root,function() release(source) end)
addEventHandler("onElementDestroy",root,function()
    local state=vehicleOwners[source]
    if state then save(state) active[state.owner]=nil vehicleOwners[source]=nil end
end)
addEventHandler("onVehicleExplode",root,function()
    local state=vehicleOwners[source]
    if state then save(state) end
end)
addEventHandler("onResourceStart",resourceRoot,function()
    for _,player in ipairs(getElementsByType("player")) do loadPersonalVehicle(player) end
end)
addEventHandler("onResourceStop",resourceRoot,function()
    for _,player in ipairs(getElementsByType("player")) do release(player) end
end)
