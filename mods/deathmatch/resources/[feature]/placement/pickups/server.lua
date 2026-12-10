local pickups = {}
local models = {HEALTH = 1240, BODYARMOUR = 1242, BRIBE = 1247}
local streetRespawn = 360000
local bribeRespawn = 300000

local function givePlayerGoodiesWithPickUpMI(player, name)
    if name == "BRIBE" then
        local level = exports.wanted:getPlayerWanted(player)
        return level and level > 0 and exports.wanted:setPlayerWanted(player, level - 1, "bribe")
    end
    if name == "HEALTH" then
        local maximum = math.max(1, math.floor(getPedStat(player, 24) * 0.176 + 0.5))
        return getElementHealth(player) <= maximum - 0.2 and setElementHealth(player, maximum)
    end
    if name == "BODYARMOUR" then
        local mission = getResourceFromName("mission")
        if mission and getResourceState(mission) == "running" then
            return exports.mission:restorePlayerArmour(player)
        end
        return getPedArmor(player) <= 99.8 and setPedArmor(player, 100)
    end
    return true
end

-- Type 11 reappears after its cooldown once the player has left a 10-unit XY radius.
-- The shared multiplayer pickup waits for everyone in the same world to clear it.
local function respawnWhenClear(pickup, interval)
    if not isElement(pickup) then return end
    local x, y = getElementPosition(pickup)
    for _, player in ipairs(getElementsByType("player")) do
        if getElementInterior(player) == getElementInterior(pickup)
            and getElementDimension(player) == getElementDimension(pickup) then
            local px, py = getElementPosition(player)
            if (px - x)^2 + (py - y)^2 <= 100 then
                setTimer(respawnWhenClear, 500, 1, pickup, interval)
                return
            end
        end
    end
    -- MTA measures this interval from the original use and handles network respawn.
    setPickupRespawnInterval(pickup, interval)
end

local function waitForRespawn(pickup, interval)
    -- The use event runs before MTA commits the pickup. A cancelled use leaves it visible.
    if not isElement(pickup) or isPickupSpawned(pickup) then return end
    setPickupRespawnInterval(pickup, 2147483647)
    setTimer(respawnWhenClear, interval - 50, 1, pickup, interval)
end

addEventHandler("onPickupUse", resourceRoot, function(player)
    local name = pickups[source]
    if not name then return end
    if not isPickupSpawned(source) or isPedDead(player) or getElementHealth(player) <= 0
        or (name ~= "BRIBE" and isPedInVehicle(player))
        or not givePlayerGoodiesWithPickUpMI(player, name) then
        cancelEvent()
        return
    end
    setTimer(waitForRespawn, 50, 1, source, name == "BRIBE" and bribeRespawn or streetRespawn)
end)

addEventHandler("onPickupHit", resourceRoot, function(player)
    if pickups[source] == "BRIBE" and isPedInVehicle(player) then
        -- MTA's automatic use is on foot. The VCS bribe also accepts a vehicle.
        usePickup(source, player)
        cancelEvent()
    end
end)

local function generateNewOne(name, x, y, z, ammo)
    local pickup
    if ammo then
        pickup = createPickup(x, y, z, 2, WEAPON_PICKUP_IDS[name], streetRespawn, ammo)
    else
        pickup = createPickup(x, y, z, 3, models[name], name == "BRIBE" and bribeRespawn or streetRespawn)
    end
    if pickup then
        pickups[pickup] = name
        setElementData(pickup, "placement:pickupModel", name, "broadcast", "deny")
        return 1
    end
    outputDebugString(("[placement] Failed to create %s at %.2f, %.2f, %.2f"):format(name, x, y, z), 1)
    return 0
end

addEventHandler("onResourceStart", resourceRoot, function()
    local counts = {weapons = 0, HEALTH = 0, BODYARMOUR = 0, BRIBE = 0}
    for _, row in ipairs(WEAPON_PICKUPS) do
        counts.weapons = counts.weapons + generateNewOne(row[2], row[4], row[5], row[6], row[3])
    end
    for _, row in ipairs(VITAL_PICKUPS) do
        counts[row[1]] = counts[row[1]] + generateNewOne(row[1], row[2], row[3], row[4])
    end
    for _, row in ipairs(BRIBE_PICKUPS) do
        counts.BRIBE = counts.BRIBE + generateNewOne("BRIBE", row[1], row[2], row[3])
    end
    outputDebugString(("[placement] Spawned %d weapons, %d health, %d armour and %d bribes.")
        :format(counts.weapons, counts.HEALTH, counts.BODYARMOUR, counts.BRIBE))
end, false)
