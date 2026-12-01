local db = assert(dbConnect("sqlite", "safehouses.db", "", "", "batch=0"))
assert(dbExec(db, "CREATE TABLE IF NOT EXISTS properties(owner TEXT, house TEXT, PRIMARY KEY(owner,house))"))
assert(dbExec(db, "CREATE TABLE IF NOT EXISTS profiles(owner TEXT PRIMARY KEY, selected TEXT)"))
assert(dbExec(db, "CREATE TABLE IF NOT EXISTS radio_settings(owner TEXT, house TEXT, station INTEGER NOT NULL, PRIMARY KEY(owner,house))"))
local busy, lastRequest, profiles = {}, {}, {}
local presentations,sequence={},0
local function finishPresentation(player,token,interrupted,notifyClient)
    local row=presentations[player]
    if not row or token and token~=row.token then return end
    presentations[player]=nil
    if isTimer(row.timer) then killTimer(row.timer) end
    if isElement(player) then
        setElementData(player,"house:presentation",false,"broadcast","deny")
        if getElementInterior(player)==row.interior and getElementDimension(player)==row.dimension then setElementFrozen(player,false) end
        if notifyClient~=false then triggerClientEvent(player,"house:purchaseFinished",resourceRoot,row.token,interrupted==true) end
    end
end
local function startPresentation(player,id)
    sequence=sequence+1
    local row={token=sequence,interior=getElementInterior(player),dimension=getElementDimension(player)}
    presentations[player]=row
    setElementData(player,"house:presentation",true,"broadcast","deny")
    setElementFrozen(player,true)
    row.timer=setTimer(function() finishPresentation(player,row.token) end,12000,1)
    triggerClientEvent(player,"house:purchased",resourceRoot,id,row.token)
end
addEvent("house:purchaseComplete",true)
addEventHandler("house:purchaseComplete",resourceRoot,function(token) if client then finishPresentation(client,token) end end,false)
for _,event in ipairs({"onPlayerWasted","onPlayerLogout","onPlayerLogin","traffic:onPlayerBusted"}) do
    local interrupted=event=="onPlayerWasted" or event=="traffic:onPlayerBusted"
    addEventHandler(event,root,function() finishPresentation(source,nil,interrupted) end,true,"high+25")
end


local function query(sql, ...)
    local handle = dbQuery(db, sql, ...)
    return handle and dbPoll(handle, -1)
end

local function notify(player, text)
    exports.frontend:showTextBox(player, text, 5000)
end

function loadPlayerSafeHouse(player)
    if not isElement(player) or getElementType(player) ~= "player" then return false end
    local owner = getSafeHouseOwner(player)
    setElementData(player,"house:loggedIn",owner~=false,"broadcast","deny")
    if not owner then
        for id in pairs(Houses) do setElementData(player,"house:owned:"..id,false,"broadcast","deny") end
        triggerClientEvent(player,"house:profile",resourceRoot,{},false)
        return {},false
    end
    local rows = query("SELECT p.house,r.station FROM properties p LEFT JOIN radio_settings r ON r.owner=p.owner AND r.house=p.house WHERE p.owner=?", owner)
    local selected = query("SELECT selected FROM profiles WHERE owner=?", owner)
    if not rows or not selected then return false end
    local owned,stations = {},{}
    for _,row in ipairs(rows) do
        if Houses[row.house] then
            owned[row.house]=true
            stations[row.house]=tonumber(row.station)
        end
    end
    profiles[owner]=owned
    for id in pairs(Houses) do setElementData(player,"house:owned:"..id,owned[id]==true,"broadcast","deny") end
    local id = selected[1] and selected[1].selected
    if not owned[id] then id = false end
    triggerClientEvent(player, "house:profile", resourceRoot, owned, id, stations)
    return owned, id
end

function isPlayerSafeHouseOwner(player, id)
    if not Houses[id] or not isElement(player) or not getSafeHouseOwner(player) then return false end
    local owner=getSafeHouseOwner(player)
    if not profiles[owner] then loadPlayerSafeHouse(player) end
    return profiles[owner] and profiles[owner][id]==true or false
end

function getPlayerSafeHouse(player)
    local owned, selected = loadPlayerSafeHouse(player)
    return owned and selected or false
end

function setPlayerSafeHouse(player, id)
    if not isPlayerSafeHouseOwner(player, id) then return false end
    if not query("INSERT OR REPLACE INTO profiles(owner,selected) VALUES (?,?)", getSafeHouseOwner(player), id) then return false end
    loadPlayerSafeHouse(player)
    return true
end

function checkAndSpawnPlayerInsideHouse(player)
    local id = getPlayerSafeHouse(player)
    if not id then return false end
    -- Only the game mode owns spawn timing and its collision handshake.
    return exports.play_vcs:spawnPlayerAtSafeHouse(player, id, Houses[id].spawn, Houses[id].interior, getElementDimension(player))
end

local function near(player, point, interior, dimension)
    if isPedDead(player) or getElementInterior(player) ~= interior then return false end
    local x,y,z = getElementPosition(player)
    return (x-point[1])^2+(y-point[2])^2+(z-point[3])^2 <= 3.5^2
end

local function purchase(player, id, house)
    local owner = getSafeHouseOwner(player)
    if not owner then notify(player,"Log in to buy or save a property.") return end
    if presentations[player] or isElementFrozen(player) or busy[owner] or not near(player, house.buy, 0, 0) or isPedInVehicle(player) then return end
    busy[owner] = true
    local owned, selected = loadPlayerSafeHouse(player)
    if not owned then notify(player,"Your property data could not be loaded.")
    elseif owned[id] then notify(player,"You already own this property.")
    elseif getPlayerMoney(player) < house.price then notify(player,"You do not have enough money.")
    elseif takePlayerMoney(player, house.price) then
        local ok = query("BEGIN IMMEDIATE")
        if ok then
            ok = query("INSERT INTO properties(owner,house) VALUES (?,?)", owner, id)
            if ok and not selected then ok = query("INSERT OR REPLACE INTO profiles(owner,selected) VALUES (?,?)",owner,id) end
            if ok then ok = query("COMMIT") end
            if not ok then query("ROLLBACK") end
        end
        if ok then
            loadPlayerSafeHouse(player)
            startPresentation(player,id)
        else
            givePlayerMoney(player,house.price)
            notify(player,"The purchase could not be saved. Your money has been returned.")
        end
    end
    busy[owner] = nil
end

addEvent("house:request",true)
addEventHandler("house:request",resourceRoot,function(action,id,station)
    if not client or type(action)~="string" then return end
    local now=getTickCount()
    if lastRequest[client] and now-lastRequest[client]<400 then return end
    lastRequest[client]=now
    if action=="profile" then loadPlayerSafeHouse(client) return end
    if presentations[client] then return end
    local house=type(id)=="string" and Houses[id]
    if not house then return end
    if not getSafeHouseOwner(client) then notify(client,"Log in to buy or save a property.") return end
    if action=="buy" then purchase(client,id,house)
    elseif action=="radio" and house.radio and not isElementFrozen(client) and not isPedDead(client)
        and not isPedInVehicle(client) and getElementInterior(client)==house.interior
        and isPlayerSafeHouseOwner(client,id) and exports.radio:isRadioStation(station) then
        local x,y,z=getElementPosition(client)
        local p=house.radio.interaction
        if (x-p[1])^2+(y-p[2])^2+(z-p[3])^2 <= 1.6^2 then
            if query("INSERT OR REPLACE INTO radio_settings(owner,house,station) VALUES (?,?,?)",getSafeHouseOwner(client),id,station) then
                triggerClientEvent(client,"house:radioStation",resourceRoot,id,station)
            else notify(client,"Your radio station could not be saved.") end
        end
    elseif action=="garage" and house.garage and near(client,house.exit,house.interior,house.dimension) then
        exports.garage:enterHideOutGarage(client,house.garage,true)
    elseif action=="save" and near(client,house.save,house.interior,house.dimension) then
        if setPlayerSafeHouse(client,id) then notify(client,"House Saved, You will spawn here next time you join")
        else notify(client,"Your home could not be saved.") end
    end
end,false)

addEventHandler("onResourceStart",resourceRoot,function()
    for id,house in pairs(Houses) do
        if house.garage then
            assert(exports.garage:registerHideOutGarage(house.garage,id,"isPlayerSafeHouseOwner",{position=house.exit,interior=house.interior,dimension=house.dimension}),"Cannot register residential garage")
        end
    end
end)
addEventHandler("onPlayerQuit",root,function() finishPresentation(source,nil,true,false) lastRequest[source]=nil end)

addEventHandler("onResourceStop",resourceRoot,function()
    for player in pairs(presentations) do finishPresentation(player,nil,false,false) end
    for _,player in ipairs(getElementsByType("player")) do
        for id in pairs(Houses) do setElementData(player,"house:owned:"..id,false,"broadcast","deny") end
    end
end)
