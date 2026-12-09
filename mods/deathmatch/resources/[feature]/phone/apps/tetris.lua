local width, height = 10, 20
local empty = string.rep(".", width)
local shapes = {
    I={"....","####","....","...."}, O={"##","##"},
    T={".#.","###","..."}, S={".##","##.","..."}, Z={"##.",".##","..."},
    J={"#..","###","..."}, L={"..#","###","..."}
}
local rotations = {}
for name, shape in pairs(shapes) do
    local cells = {}
    for y,row in ipairs(shape) do
        for x=1,#row do
            if row:sub(x,x) == "#" then cells[#cells+1] = {x-1,y-1} end
        end
    end
    rotations[name] = {}
    for turn=1,4 do
        rotations[name][turn] = cells
        local nextCells = {}
        for i,p in ipairs(cells) do nextCells[i] = {#shape-1-p[2],p[1]} end
        cells = nextCells
    end
end

local function takePiece(s)
    if #s.bag == 0 then s.bag = {"I","O","T","S","Z","J","L"} end
    return table.remove(s.bag, math.random(#s.bag))
end

local function fits(s, x, y, turn)
    for _,p in ipairs(rotations[s.piece][turn]) do
        local col, row = x+p[1], y+p[2]
        if col < 1 or col > width or row < 1 or row > height or s.rows[row]:sub(col,col) == "#" then
            return false
        end
    end
    return true
end

local function spawn(s)
    s.piece, s.next = s.next, takePiece(s)
    s.x, s.y, s.turn, s.elapsed = math.floor((width-#shapes[s.piece])/2)+1, 1, 1, 0
    if not fits(s,s.x,s.y,1) then s.phase = "lost" end
end

local function reset(s)
    s.rows, s.bag = {}, {}
    for y=1,height do s.rows[y] = empty end
    s.points, s.lines, s.phase = 0, 0, "ready"
    s.next = takePiece(s)
    spawn(s)
    return s
end

local rewards = {100,300,500,800}
local function lock(s)
    for _,p in ipairs(rotations[s.piece][s.turn]) do
        local x,y = s.x+p[1],s.y+p[2]
        local row = s.rows[y]
        s.rows[y] = row:sub(1,x-1) .. "#" .. row:sub(x+1)
    end
    for y=height,1,-1 do
        if not s.rows[y]:find(".",1,true) then table.remove(s.rows,y) end
    end
    local cleared = height-#s.rows
    if cleared > 0 then
        s.points = s.points + rewards[cleared]*(1+math.floor(s.lines/10))
        s.lines = s.lines+cleared
        for _=1,cleared do table.insert(s.rows,1,empty) end
    end
    spawn(s)
end

local function descend(s, bonus)
    if fits(s,s.x,s.y+1,s.turn) then
        s.y, s.points = s.y+1, s.points+bonus
    else lock(s) end
end

local function input(s,key)
    if key == "space" then
        if s.phase == "lost" then reset(s) end
        s.phase = s.phase == "playing" and "paused" or "playing"
        return true
    end
    if s.phase ~= "playing" then return false end
    if key == "arrow_l" or key == "arrow_r" then
        local x = s.x + (key == "arrow_l" and -1 or 1)
        if not fits(s,x,s.y,s.turn) then return false end
        s.x = x
    elseif key == "arrow_u" then
        local turn = s.turn%4+1
        for _,dx in ipairs({0,-1,1,-2,2}) do
            if fits(s,s.x+dx,s.y,turn) then s.x, s.turn = s.x+dx, turn; return true end
        end
        return false
    elseif key == "arrow_d" then
        descend(s,1)
        s.elapsed = 0
    elseif key == "z" then
        while fits(s,s.x,s.y+1,s.turn) do s.y, s.points = s.y+1, s.points+2 end
        lock(s)
    else return false end
    return true
end

local prompts = {ready="Ready",paused="Paused",lost="Game over"}
local actions = {ready="Start",paused="Resume",lost="Retry",playing="Pause / Z Drop"}
PhoneApps.register("tetris","Tetris",{
    open = function() return reset({}) end,
    score = function(s) if s.phase == "lost" then return s.points end end,
    snapshot = function(s)
        return {rows=s.rows,piece=s.piece,next=s.next,x=s.x,y=s.y,turn=s.turn,
            points=s.points,lines=s.lines,phase=s.phase}
    end,
    input = input,
    update = function(s,elapsed)
        if s.phase ~= "playing" then return end
        s.elapsed = s.elapsed+elapsed
        local interval = math.max(100,750-65*math.floor(s.lines/10))
        if s.elapsed < interval then return end
        while s.elapsed >= interval and s.phase == "playing" do
            s.elapsed = s.elapsed-interval
            descend(s,0)
        end
        return true
    end,
    draw = function(s,lcd)
        lcd.title("Tetris",tostring(s.points) .. " pts")
        local cell, left, top, size = lcd.grid(width,height)
        for y,row in ipairs(s.rows) do
            for x=1,width do
                if row:sub(x,x) == "#" then cell(x,y,"tile") end
            end
        end
        if s.phase ~= "lost" then
            for _,p in ipairs(rotations[s.piece][s.turn]) do cell(s.x+p[1],s.y+p[2],"tile") end
        end
        local previewX = left+(width+1)*size
        lcd.caption("Next",previewX,top,lcd.x+lcd.width)
        for _,p in ipairs(rotations[s.next][1]) do
            cell(width+2+p[1],5+p[2],"tile")
        end
        if prompts[s.phase] then lcd.message(prompts[s.phase]) end
        return actions[s.phase]
    end
})
