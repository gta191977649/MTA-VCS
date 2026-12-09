local cols, rows, interval = 15, 11, 210
local directions = {arrow_u={0,-1}, arrow_d={0,1}, arrow_l={-1,0}, arrow_r={1,0}}
local function reset(s)
    s.body = {{5,6},{4,6},{3,6}}
    s.dx, s.dy, s.turn, s.time = 1, 0, nil, 0
    s.food, s.phase = {8,6}, "ready"
    return s
end

local function nextFood(body)
    local occupied, free = {}, {}
    for _, cell in ipairs(body) do occupied[(cell[2]-1)*cols+cell[1]] = true end
    for i=1,cols*rows do
        if not occupied[i] then free[#free+1] = i end
    end
    if #free > 0 then
        local i = free[math.random(#free)]-1
        return {i%cols+1, math.floor(i/cols)+1}
    end
end

local function step(s)
    if s.turn then
        s.dx, s.dy = unpack(s.turn)
        s.turn = nil
    end
    local x, y = s.body[1][1]+s.dx, s.body[1][2]+s.dy
    local eating = x == s.food[1] and y == s.food[2]
    if x < 1 or x > cols or y < 1 or y > rows then s.phase = "lost"; return end
    -- The tail vacates its cell on a normal move.
    for i=1,#s.body-(eating and 0 or 1) do
        if x == s.body[i][1] and y == s.body[i][2] then s.phase = "lost"; return end
    end
    if not eating then table.remove(s.body) end
    table.insert(s.body, 1, {x,y})
    if eating then
        s.food = nextFood(s.body)
        if not s.food then s.phase = "won" end
    end
end

local function input(s, key)
    if key == "space" then
        if s.phase == "playing" then s.phase = "paused"
        else
            if s.phase == "lost" or s.phase == "won" then reset(s) end
            s.phase = "playing"
        end
        s.time = 0
        return true
    end
    local dir = directions[key]
    if not dir then return false end
    if s.phase == "playing" and not s.turn and dir[1] ~= -s.dx and dir[2] ~= -s.dy
        and (dir[1] ~= s.dx or dir[2] ~= s.dy) then s.turn = dir end
    return true
end

local prompts = {ready="Ready", paused="Paused", lost="Game over", won="You win"}
local actions = {ready="Start", playing="Pause", paused="Resume", lost="Retry", won="Retry"}
PhoneApps.register("snake", "Snake", {
    open = function() return reset({}) end,
    score = function(s)
        if s.phase == "lost" or s.phase == "won" then return #s.body-3 end
    end,
    input = input,
    update = function(s, elapsed)
        if s.phase ~= "playing" then return end
        s.time = s.time + elapsed
        if s.time < interval then return end
        while s.phase == "playing" and s.time >= interval do
            s.time = s.time-interval
            step(s)
        end
        return true
    end,
    draw = function(s, lcd)
        lcd.title("Snake", "Score " .. (#s.body-3))
        local cell = lcd.grid(cols, rows)
        for i, part in ipairs(s.body) do cell(part[1], part[2], i == 1 and "solid" or "block") end
        if s.food then cell(s.food[1], s.food[2], "ring") end
        if prompts[s.phase] then lcd.message(prompts[s.phase]) end
        return actions[s.phase]
    end
})
