local side, mineCount = 9, 10
local directions = {arrow_l={-1,0}, arrow_r={1,0}, arrow_u={0,-1}, arrow_d={0,1}}
local function index(x,y) return (y-1)*side+x end

local function reset(s)
    s.x, s.y = 5, 5
    s.cells, s.flags, s.opened, s.phase = {}, 0, 0, "ready"
    for i=1,side*side do s.cells[i] = {count=0} end
    return s
end

local function neighbors(i, visit)
    local x,y = (i-1)%side+1, math.floor((i-1)/side)+1
    for ny=math.max(1,y-1),math.min(side,y+1) do
        for nx=math.max(1,x-1),math.min(side,x+1) do
            local n = index(nx,ny)
            if n ~= i then visit(n) end
        end
    end
end

local function plant(s, first)
    local safe, choices = {[first]=true}, {}
    neighbors(first, function(n) safe[n] = true end)
    for i=1,#s.cells do
        if not safe[i] then choices[#choices+1] = i end
    end
    for i=1,mineCount do
        local pick = math.random(i,#choices)
        choices[i],choices[pick] = choices[pick],choices[i]
        s.cells[choices[i]].mine = true
        neighbors(choices[i], function(n) s.cells[n].count = s.cells[n].count+1 end)
    end
    s.phase = "playing"
end

local function reveal(s, i)
    local cell = s.cells[i]
    if cell.open or cell.flag then return end
    if s.phase == "ready" then plant(s,i) end
    if cell.mine then s.phase = "lost"; return end
    local queue = {}
    local function uncover(n)
        local c = s.cells[n]
        if c.open or c.flag then return end
        c.open = true
        s.opened = s.opened+1
        if c.count == 0 then queue[#queue+1] = n end
    end
    uncover(i)
    for _,empty in ipairs(queue) do neighbors(empty,uncover) end
    if s.opened == side*side-mineCount then s.phase = "won" end
end

local function input(s,key)
    if s.phase == "won" or s.phase == "lost" then
        if key == "space" then reset(s) end
        return key == "space" or key == "z" or directions[key] ~= nil
    end
    local dir = directions[key]
    if dir then
        s.x = math.max(1,math.min(side,s.x+dir[1]))
        s.y = math.max(1,math.min(side,s.y+dir[2]))
    elseif key == "space" then reveal(s,index(s.x,s.y))
    elseif key == "z" then
        local c = s.cells[index(s.x,s.y)]
        if not c.open and (c.flag or s.flags < mineCount) then
            c.flag = not c.flag
            s.flags = s.flags + (c.flag and 1 or -1)
        end
    else return false end
    return true
end

-- Five pixel rows per glyph keep clues legible at the smallest LCD size.
local glyphs = {
    [1]={2,6,2,2,7}, [2]={7,1,7,4,7}, [3]={7,1,7,1,7}, [4]={5,5,7,1,1},
    [5]={7,4,7,1,7}, [6]={7,4,7,5,7}, [7]={7,1,2,2,2}, [8]={7,5,7,5,7},
    flag={6,7,6,4,4}, mine={2,7,5,7,2}, wrong={5,5,2,5,5}
}
local ink, covered = tocolor(34,46,34), tocolor(34,46,34,85)
local function drawGlyph(symbol,x,y,size,color)
    local px = math.max(1,math.floor((size-2)/5))
    local left,top = x+math.floor((size-3*px)/2), y+math.floor((size-5*px)/2)
    for row,bits in ipairs(glyphs[symbol]) do
        for col=0,2 do
            if math.floor(bits/2^(2-col))%2 == 1 then
                dxDrawRectangle(left+col*px,top+(row-1)*px,px,px,color)
            end
        end
    end
end

PhoneApps.register("minesweeper","Minesweeper",{
    open = function() return reset({}) end,
    score = function(s)
        if s.phase == "lost" or s.phase == "won" then return s.opened end
    end,
    snapshot = function(s)
        local cells = {}
        local over = s.phase == "lost" or s.phase == "won"
        for i,c in ipairs(s.cells) do
            cells[i] = {open=c.open, flag=c.flag, count=c.open and c.count, mine=over and c.mine}
        end
        return {x=s.x,y=s.y,phase=s.phase,flags=s.flags,cells=cells}
    end,
    input = input,
    draw = function(s,lcd)
        local over = s.phase == "lost" or s.phase == "won"
        local status = s.phase == "lost" and "Game over" or s.phase == "won" and "Cleared" or "Mines "..(mineCount-s.flags)
        lcd.title("Minefield",status)
        local _,left,top,size = lcd.grid(side,side)
        for row=1,side do
            for col=1,side do
                local c = s.cells[index(col,row)]
                local x,y = left+(col-1)*size, top+(row-1)*size
                local selected = s.x == col and s.y == row
                if not c.open then dxDrawRectangle(x+1,y+1,size-2,size-2,covered) end
                if selected then
                    local edge = math.max(2,math.floor(size/6))
                    dxDrawRectangle(x,y,size,edge,ink)
                    dxDrawRectangle(x,y+size-edge,size,edge,ink)
                    dxDrawRectangle(x,y+edge,edge,size-2*edge,ink)
                    dxDrawRectangle(x+size-edge,y+edge,edge,size-2*edge,ink)
                end
                local symbol
                if over and c.mine then symbol = "mine"
                elseif c.flag then symbol = over and "wrong" or "flag"
                elseif c.open and c.count > 0 then symbol = c.count end
                if symbol then drawGlyph(symbol,x,y,size,ink) end
            end
        end
        return over and "Retry" or "Dig / Z Flag"
    end
})
