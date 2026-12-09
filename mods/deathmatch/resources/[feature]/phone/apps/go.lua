local side, points = 9, 81
local black, white = 1, 2
local neighbors = {}
for i=1,points do
    local n = {}
    if i > side then n[#n+1] = i-side end
    if i <= points-side then n[#n+1] = i+side end
    if (i-1)%side > 0 then n[#n+1] = i-1 end
    if i%side > 0 then n[#n+1] = i+1 end
    neighbors[i] = n
end

-- Collect connected stones (or an empty region) and their distinct boundary points.
local function group(board, start)
    local cells, seen, boundary = {start}, {[start]=true}, {}
    for _,i in ipairs(cells) do
        for _,n in ipairs(neighbors[i]) do
            if board[n] ~= board[start] then boundary[n] = true
            elseif not seen[n] then seen[n] = true; cells[#cells+1] = n end
        end
    end
    return cells, boundary
end

local function liberties(board, boundary)
    local count = 0
    for n in pairs(boundary) do
        if board[n] == 0 then count = count+1 end
    end
    return count
end

local function move(s, point, color)
    if s.board[point] ~= 0 then return nil, "Occupied" end
    local board = {unpack(s.board)}
    board[point] = color
    local captures, checked = 0, {}
    for _,n in ipairs(neighbors[point]) do
        if board[n] == 3-color and not checked[n] then
            local stones, edge = group(board,n)
            local dead = liberties(board,edge) == 0
            for _,i in ipairs(stones) do
                checked[i] = true
                if dead then board[i] = 0; captures = captures+1 end
            end
        end
    end
    local stones, edge = group(board,point)
    local air = liberties(board,edge)
    if air == 0 then return nil, "No liberty" end
    local key = table.concat(board)
    if s.history[key] then return nil, "Repeat" end
    return {board=board, key=key, captured=captures, air=air, size=#stones}
end

local function score(board)
    local area, seen = {0,6.5}, {}
    for i=1,points do
        if board[i] ~= 0 then area[board[i]] = area[board[i]]+1
        elseif not seen[i] then
            local cells, edge = group(board,i)
            local owner
            for n in pairs(edge) do
                if owner and owner ~= board[n] then owner = nil; break end
                owner = board[n]
            end
            if owner then area[owner] = area[owner]+#cells end
            for _,n in ipairs(cells) do seen[n] = true end
        end
    end
    return area[black], area[white]
end

local function reset(s)
    s.board = {}
    for i=1,points do s.board[i] = 0 end
    s.history = {[table.concat(s.board)]=true}
    s.hand, s.odd, s.player, s.phase = math.random(1,16), true, nil, "guess"
    s.x, s.y, s.turn, s.passes = 5, 5, black, 0
    s.delay, s.result, s.notice, s.last = 0, nil, nil, nil
    return s
end

local function play(s, point, nextBoard)
    s.board = nextBoard.board
    s.history[nextBoard.key] = true
    s.last, s.passes, s.notice, s.delay = point, 0, nil, 0
    s.turn = 3-s.turn
end

local function pass(s)
    s.passes, s.delay, s.notice, s.last = s.passes+1, 0, nil, nil
    s.turn = 3-s.turn
    if s.passes == 2 then
        local b,w = score(s.board)
        s.result = (b>w and "B+" or "W+") .. math.abs(b-w)
    elseif s.turn == s.player then s.notice = "AI passed" end
end

local function chooseMove(s)
    local ai = s.turn
    if s.passes == 1 then
        local b,w = score(s.board)
        if (ai == white and w > b) or (ai == black and b > w) then return end
    end
    -- Precompute the value of rescuing or threatening each chain at its liberties.
    local tactics, seen = {}, {}
    for i,color in ipairs(s.board) do
        if color ~= 0 and not seen[i] then
            local stones,edge = group(s.board,i)
            for _,n in ipairs(stones) do seen[n] = true end
            local air = liberties(s.board,edge)
            for n in pairs(edge) do
                if s.board[n] == 0 then
                    local bonus = 0
                    if color == ai and air == 1 then bonus = 8+#stones*4
                    elseif color ~= ai and air == 2 then bonus = 2+math.min(5,#stones) end
                    tactics[n] = (tactics[n] or 0)+bonus
                end
            end
        end
    end
    local best, chosen, highest = nil, nil, 0
    for i=1,points do
        if s.board[i] == 0 then
            local nextBoard = move(s,i,ai)
            if nextBoard then
                local x,y = (i-1)%side+1, math.floor((i-1)/side)+1
                local edge = math.min(x-1,y-1,side-x,side-y)
                local allies, enemies = 0, 0
                for _,n in ipairs(neighbors[i]) do
                    if s.board[n] == ai then allies = allies+1
                    elseif s.board[n] == 3-ai then enemies = enemies+1 end
                end
                local value = 1.5 + math.min(2,edge) - allies*1.5 + math.min(2,enemies)
                    + nextBoard.captured*12 + (tactics[i] or 0) + math.random()*0.6
                if nextBoard.air == 1 then value = value-10-nextBoard.size*6 end
                if allies == #neighbors[i] then value = value-30 end
                if value > highest then best,chosen,highest = i,nextBoard,value end
            end
        end
    end
    return best, chosen
end

local ink,paper = tocolor(34,46,34),tocolor(214,224,201)
local function draw(s,lcd)
    if s.phase == "guess" then
        lcd.title("Go", "Draw lots")
        lcd.message(s.odd and "< Odd >" or "< Even >")
        return "Confirm"
    elseif s.phase == "reveal" then
        lcd.title("Go", s.hand .. (s.hand == 1 and " stone" or " stones"))
        lcd.message(s.player == black and "You play Black" or "You play White")
        return "Start"
    end
    lcd.title(s.player == black and "Go (B)" or "Go (W)",s.result or s.notice or (s.turn ~= s.player and "AI..." or "Your move"))
    local _,left,top,size = lcd.grid(side,side)
    local radius = math.max(2,math.floor(size*0.43))
    left,top = left+math.floor(size/2),top+math.floor(size/2)
    for k=0,side-1 do
        dxDrawRectangle(left+k*size,top,1,(side-1)*size+1,ink)
        dxDrawRectangle(left,top+k*size,(side-1)*size+1,1,ink)
    end
    for i,color in ipairs(s.board) do
        local x,y = left+((i-1)%side)*size, top+math.floor((i-1)/side)*size
        if color ~= 0 then
            dxDrawCircle(x,y,radius,0,360,ink,ink,16)
            if color == white then dxDrawCircle(x,y,radius-1,0,360,paper,paper,16) end
            if i == s.last then dxDrawRectangle(x-1,y-1,2,2,color == white and ink or paper) end
        end
    end
    local x,y = left+(s.x-1)*size,top+(s.y-1)*size
    local span = math.floor(size/2)
    for _,dx in ipairs({-1,1}) do
        for _,dy in ipairs({-1,1}) do
            local cx,cy = x+dx*span,y+dy*span
            dxDrawRectangle(math.min(cx,cx-dx*2),cy,3,1,ink)
            dxDrawRectangle(cx,math.min(cy,cy-dy*2),1,3,ink)
        end
    end
    return s.result and "New game" or "Play / Z Pass"
end

PhoneApps.register("go","Go",{
    open = function() return reset({}) end,
    score = function(s)
        if s.result then
            local b,w = score(s.board)
            return (s.player == black and b-w or w-b)*2
        end
    end,
    snapshot = function(s)
        return {board=s.board,phase=s.phase,odd=s.odd,hand=s.phase == "reveal" and s.hand,
            player=s.player,x=s.x,y=s.y,turn=s.turn,last=s.last,result=s.result,notice=s.notice}
    end,
    input = function(s,key)
        if s.phase == "guess" then
            if key == "space" then
                s.player = ((s.hand%2 == 1) == s.odd) and black or white
                s.phase = "reveal"
            elseif key == "arrow_l" or key == "arrow_r" then s.odd = not s.odd
            else return false end
            return true
        elseif s.phase == "reveal" then
            if key == "space" then s.phase = "playing" end
            return key == "space"
        end
        if s.result then
            if key == "space" then reset(s) end
            return key == "space"
        end
        if key == "arrow_l" then s.x = math.max(1,s.x-1)
        elseif key == "arrow_r" then s.x = math.min(side,s.x+1)
        elseif key == "arrow_u" then s.y = math.max(1,s.y-1)
        elseif key == "arrow_d" then s.y = math.min(side,s.y+1)
        elseif key == "z" then
            if s.turn == s.player then pass(s) end
        elseif key == "space" then
            if s.turn == s.player then
                local point = (s.y-1)*side+s.x
                local nextBoard,reason = move(s,point,s.player)
                if nextBoard then play(s,point,nextBoard) else s.notice = reason end
            end
        else return false end
        if key:sub(1,6) == "arrow_" then s.notice = nil end
        return true
    end,
    update = function(s,elapsed)
        if s.phase ~= "playing" or s.result or s.turn == s.player then return end
        s.delay = s.delay+elapsed
        if s.delay < 350 then return end
        local point,nextBoard = chooseMove(s)
        if point then play(s,point,nextBoard) else pass(s) end
        return true
    end,
    draw = draw
})
