-- Paired tracks in the four ml_escal placements in mall.map.
local CEscalators = {
    {x=420.808167, y=1052.255005, z=-200.821915, facing=1},
    {x=413.621033, y=1139.536743, z=-200.783325, facing=1},
    {x=413.621033, y=1108.654175, z=-200.783325, facing=-1},
    {x=407.020569, y=1199.459473, z=-200.821915, facing=-1},
}
local interior = getInteriorId("MALL1")
-- Local Y and tread surface Z at the two comb plates and incline joints.
local track = {{6.20,0.18}, {4.82,0.18}, {-4.29,6.04}, {-6.44,6.04}}
local stepCount, stepTop, speed = 33, 0.12563, 0.8
local cycle = track[1][1] - track[4][1]
local CEscalator = {}

local function position(unit, lane, y, z)
    return unit.x + lane * unit.facing * 0.96,
        unit.y + unit.facing * y, unit.z + z - stepTop
end

-- Native object interpolation carries a standing rider between track joints.
-- Derive every tread from one clock so scheduling delays cannot change spacing.
local function trackPosition(unit, tread, now)
    local distance = (tread.offset + tread.lane * (now - unit.started) * speed / 1000) % cycle
    local y = track[1][1] - distance
    local index = 2
    while index < #track and y < track[index][1] do index = index + 1 end
    local a, b = track[index-1], track[index]
    local z = a[2] + (b[2] - a[2]) * (y - a[1]) / (b[1] - a[1])
    return index, y, z
end

function CEscalator.Update(unit, now)
    for _, tread in ipairs(unit.steps) do
        local index, y, z = trackPosition(unit, tread, now)
        if index ~= tread.segment then
            local target = track[tread.lane == 1 and index or index-1]
            local duration = math.max(1, math.floor(math.abs(target[1] - y) / speed * 1000))
            stopObject(tread.object)
            setElementPosition(tread.object, position(unit, tread.lane, y, z))
            moveObject(tread.object, duration, position(unit, tread.lane, target[1], target[2]))
            tread.segment = index
        end
    end
end

function CEscalator.SwitchOff(unit)
    for _, tread in ipairs(unit.steps) do destroyElement(tread.object) end
    unit.steps = nil
end

function CEscalator.AddThisOne(unit, dimension)
    unit.steps = {}
    unit.started = getTickCount()
    unit.dimension = dimension
    for lane = -1, 1, 2 do
        for i = 0, stepCount - 1 do
            local tread = {lane=lane, offset=(i+0.5)*cycle/stepCount}
            local _, y, z = trackPosition(unit, tread, unit.started)
            local x, wy, wz = position(unit, lane, y, z)
            local step = createObject(1656, x, wy, wz, 0, 0, unit.facing == 1 and 0 or 180)
            if not step then
                CEscalator.SwitchOff(unit)
                return
            end
            setElementInterior(step, interior)
            setElementDimension(step, dimension)
            setObjectBreakable(step, false)
            tread.object = step
            unit.steps[#unit.steps+1] = tread
        end
    end
    CEscalator.Update(unit, unit.started)
end

local function update()
    local x, y, z = getElementPosition(localPlayer)
    local dimension = getElementDimension(localPlayer)
    local inside = getElementInterior(localPlayer) == interior
    local now = getTickCount()
    for _, unit in ipairs(CEscalators) do
        local distance = getDistanceBetweenPoints3D(x,y,z,unit.x,unit.y,unit.z+3)
        if unit.steps and (not inside or distance > 46 or dimension ~= unit.dimension) then
            CEscalator.SwitchOff(unit)
        end
        if unit.steps then
            CEscalator.Update(unit, now)
        elseif inside and distance < 42 then
            CEscalator.AddThisOne(unit, dimension)
        end
    end
end
setTimer(update, 100, 0)
