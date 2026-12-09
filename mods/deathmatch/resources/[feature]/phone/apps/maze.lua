local cols, rows = 15, 11
local directions = {{1,0,"arrow_r"}, {-1,0,"arrow_l"}, {0,1,"arrow_d"}, {0,-1,"arrow_u"}}
local function index(x, y) return (y-1)*cols+x end

local function newMaze(s)
    s.x, s.y, s.steps, s.finished = 2, 2, 0, false
    local paths = {[index(2,2)]=true}
    local stack = {{2,2}}
    while #stack > 0 do
        local x,y = unpack(stack[#stack])
        local choices = {}
        for _, dir in ipairs(directions) do
            local nx,ny = x+2*dir[1], y+2*dir[2]
            if nx > 1 and nx < cols and ny > 1 and ny < rows and not paths[index(nx,ny)] then
                choices[#choices+1] = dir
            end
        end
        if #choices == 0 then table.remove(stack)
        else
            local dir = choices[math.random(#choices)]
            local nx,ny = x+2*dir[1], y+2*dir[2]
            paths[index(x+dir[1],y+dir[2])],paths[index(nx,ny)] = true,true
            stack[#stack+1] = {nx,ny}
        end
    end
    s.paths = paths
    return s
end

PhoneApps.register("maze", "Maze", {
    open = function() return newMaze({}) end,
    score = function(s) if s.finished then return -s.steps end end,
    input = function(s,key)
        if key == "space" and s.finished then newMaze(s); return true end
        for _, dir in ipairs(directions) do
            if key == dir[3] then
                local x,y = s.x+dir[1], s.y+dir[2]
                if not s.finished and s.paths[index(x,y)] then
                    s.x, s.y, s.steps = x, y, s.steps+1
                    s.finished = x == cols-1 and y == rows-1
                end
                return true
            end
        end
        return false
    end,
    draw = function(s,lcd)
        lcd.title("Maze", "Steps " .. s.steps)
        local cell = lcd.grid(cols,rows)
        for y=1,rows do
            for x=1,cols do
                if not s.paths[index(x,y)] then cell(x,y,"solid") end
            end
        end
        cell(cols-1,rows-1,"ring")
        cell(s.x,s.y,"block")
        if s.finished then lcd.message("Exit reached"); return "Next" end
        return ""
    end
})
