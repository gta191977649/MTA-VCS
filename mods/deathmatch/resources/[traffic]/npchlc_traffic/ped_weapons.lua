PedWeapons = {}

-- MAIN.SCM 0xF6EA..0xF72E initializes these pairs by gang index.
-- Keys here are the corresponding ped types, GANG1 through GANG9.
local gangWeapons = {
    [7]  = {19, 0},
    [8]  = {19, 6},
    [9]  = {26, 25},
    [10] = {28, 28},
    [11] = {0, 19},
    [12] = {19, 25},
    [13] = {19, 6},
    [14] = {3, 3},
    [15] = {26, 29},
}

-- Both VCS compact SMGs use MTA's Micro Uzi. Keep the chosen VCS ID for weapon info.
local hostWeapon = {[3]=2, [6]=5, [19]=22, [25]=28, [26]=28, [28]=31, [29]=30}

-- MTA tracks marksmanship separately for the pistol, machine pistol and MP5.
local firearmSkillStat = {[22]=69, [28]=75, [29]=76}

function PedWeapons.giveServiceFirearm(ped, weapon, ammo, equip)
    if not giveWeapon(ped, weapon, ammo, equip) then return false end
    setPedStat(ped, firearmSkillStat[weapon], 1000)
    return true
end

function PedWeapons.equipGang(ped, profile)
    local choices = profile and gangWeapons[profile.pedType]
    if not choices then return end
    -- 002B2908 draws once for each member, including passengers in the same car.
    local weapon = choices[math.random(0, 99) < 50 and 1 or 2]
    if weapon == 0 then
        setPedWeaponSlot(ped, 0)
        return
    end
    local host = hostWeapon[weapon]
    if giveWeapon(ped, host, 25001, true) then return weapon, host end
end

-- MAIN.SCM 0156 assigns the gang cars. 002B3CA0 scans from GANG1 upwards,
-- so GANG7 has priority over GANG9 for their shared vehicle, model 171.
-- Older graphs only carry gangModels. These are their original bootstrap assignments.
local legacyGangVehicles = {267, 265, 269, 209, 174, 231, 171, 184, 171}

function PedWeapons.gangOccupant(originalVehicle, population, loaded)
    if not population or not population.gangModels then return end
    for group, vehicle in ipairs(population.gangVehicles or legacyGangVehicles) do
        if vehicle == originalVehicle then
            local pair = population.gangModels[group]
            local model = pair[math.random(1, 2)]
            if loaded(model) then return model, group + 6 end
            return 14 -- The native occupant factory uses the ordinary street ped here.
        end
    end
end
