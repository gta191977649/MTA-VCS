-- The mall facade datum is rotated 180 degrees in the map.
local function mall(x,y,z)
    return {414.2-x,1041.1-y,-200.87+z}
end
local function entrance(x,y,z,width)
    local point=mall(x,y,z)
    point.width=width
    return point
end
-- Ground-level mall path nodes 8068, 8066 and 8060 skirt the escalator planter.
local eastWalk={{423.4,1060.1,-199.85},{427.1,1067.9,-199.85},{429.5,1043.6,-199.85}}

local house = {
    name="Main auditorium", interior=20, dimension=0,
    projectionist={model=186, position=mall(-4.73,3.78,7.13), heading=180},
    program=CinemaProgram.rotation,
    screen={id="vt_screen", texture="vice_theater_screen", center=mall(-.98,22.65,4.18), width=7.2, height=4.05, normal={0,1,0}},
    -- The WC projects into the rear stalls. The upstairs portal lies further north.
    acoustics={
        ambientPlaylist="shops", fade=2.8,
        volumes={
            {407.98,1017.9,-201,424.25,1032.42,-191},
            {407.98,1032.42,-201,419.72,1034.67,-194.8},
            {408.1,1032.42,-194.8,422.68,1034.45,-191},
            {408.65,1034.45,-194.8,410.9,1035.18,-191}
        },
        doors={entrance(4.61,6.44,1.0,2.40),entrance(4.425,5.99,7.25,1.85)}
    },
    shots={
        {from=mall(-.98,10.6,4.05), to=mall(-.98,12.8,3.75)},
        {from=mall(4.79,15.1,2.77), to=mall(4.3,16.05,2.52)},
        {from=mall(-2.44,8.04,7.82), to=mall(-1.18,8.88,7.69)}
    },
    audience={
        minimum=7, maximum=10, reserve=8, seats={},
        shopperModels={18,19,20,21,22,24,27,28,29,30},
        sources={
            {area={418,1037,439,1050},spawn={435.0,1043.8,-199.85},entrance={427,1043.8,-199.85}},
            {area={376,1035,399,1053},spawn={382.0,1043.6,-199.85},entrance={391,1043.6,-199.85}},
            {area={399,1058,414,1069},entrance={406.1,1063.2,-199.85},
                approach={{402.4,1067.8,-199.85},{390.5,1043,-199.85}}},
            {area={414,1058,429,1069},entrance={419.8,1062.9,-199.85},approach=eastWalk},
            {area={399,1041,430,1045.5},entrance={419.85,1043.5,-193.92},
                approach={{419.85,1045.7,-193.92},{419.85,1048,-193.92},{419.85,1057.2,-199.68},
                    {419.85,1059.4,-199.68},eastWalk[1],eastWalk[2],eastWalk[3]},
                exit={413.3,1045.5,-199.85}}
        },
        route={mall(.88,-3.25,1.02),mall(.88,1.30,1.02),mall(4.88,2.9,1.02),
            mall(4.90,6.90,1.02),mall(4.76,8.23,1.02),mall(.45,8.23,2.89),
            mall(-.98,9.83,2.89)},
        -- Follow the other glass leaf straight past its full swing before handing back to mall traffic.
        exitRoute={mall(.45,8.23,2.89),mall(4.76,8.23,1.02),mall(4.9,6.90,1.02),
            mall(4.88,2.90,1.02),mall(-.80,2.10,1.02),mall(-.80,-2.50,1.02)}
    },
    seats={}
}
local function row(letter,perSide,y,floor,spacing,shoulderLift)
    for column=1,perSide*2 do
        local left=column<=perSide
        local j=left and perSide-column or column-perSide-1
        local sign=left and -1 or 1
        local x=-.98+sign*(1.22+j*spacing)
        local aisle=j<perSide/2 and -.98 or -.98+sign*(1.22+(perSide-1)*spacing+1.02)
        -- PED/SEAT_idle puts the upper body behind the ped origin.
        -- Leave the pelvis on the cushion and the torso in front of the headrest.
        house.seats[#house.seats+1]={label=letter..column, position=mall(x,y+.48,floor+1.03),
            heading=180, exit=mall(aisle,y,floor+1.04),shoulderLift=shoulderLift}
        if perSide==4 and j==0 then
            house.audience.seats[#house.audience.seats+1]={index=#house.seats,
                approach={mall(-.98+sign*.25,y+.32,floor+1.02)}}
        end
    end
end
for r=0,5 do row(string.char(65+r),4,18.22-r*1.46,.13+r*.35,1.09) end
row("G",3,8.97,6.274,1.12,.30)
row("H",3,7.38,6.504,1.12,.65)

Cinemas = {
    vice = {
        name="Vice Theater", price=10, interior=20, dimension=0,
        counter=mall(-2.46,3.10,1.02),
        clerk={model=211, position=mall(-2.46,5.23,1.02), heading=0},
        halls={main=house},
        publishSchedule=function(rows)
            local map=getResourceFromName("vcs")
            if map and getResourceState(map)=="running" then return exports.vcs:setTheaterSchedule(rows) end
        end
    }
}

-- Older venue definitions have seats and a screen but no explicit room volumes.
local function seatBounds(hall)
    local p=hall.screen.center
    local box={p[1],p[2],p[3],p[1],p[2],p[3]}
    for _,seat in ipairs(hall.seats) do
        for _,point in ipairs({seat.position,seat.exit}) do
            for axis=1,3 do
                box[axis]=math.min(box[axis],point[axis]-1.5)
                box[axis+3]=math.max(box[axis+3],point[axis]+1.5)
            end
        end
    end
    return {volumes={box},doors={},fade=2}
end
-- Both the entrance objective and the sound mix use the actual auditorium boundary.
function GetCinemaAuditoriumDistance(hall,x,y,z)
    if not hall.acoustics then hall.acoustics=seatBounds(hall) end
    local outside=math.huge
    for _,b in ipairs(hall.acoustics.volumes) do
        local dx=math.max(b[1]-x,0,x-b[4])
        local dy=math.max(b[2]-y,0,y-b[5])
        local dz=math.max(b[3]-z,0,z-b[6])
        outside=math.min(outside,math.sqrt(dx*dx+dy*dy+dz*dz))
    end
    return outside
end
