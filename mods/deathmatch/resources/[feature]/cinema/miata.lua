-- All placements share the Blender survey datum and the interior registry entry.
local data=MiataLayout
local function point(x,y,z)
    return {data.origin[1]+x,data.origin[2]+y,data.origin[3]+z}
end

local function auditorium(h)
    local mid=(h.x+h.right)/2
    local door=h.right-2.65
    local entry=point(door,h.rear,h.z+1)
    entry.width=2.4
    local first=h.front+5.15
    local last=first+(h.rows-1)*data.pitch
    local crossing=h.rear-1.96
    local level=h.z+.035+(h.rows-1)*data.rise
    -- Cross behind the last row, in front of the acoustic baffle.
    local crossZ=h.z+1.025+(level-h.z-.025)*1.79/(h.rear-.17-last-.8)
    local route={point(36.8,31.34,1)}
    if h.number>1 then
        for _,p in ipairs({
            point(31.3,31.34,1),point(30.1,31.34,1),point(22.42,31.34,5),
            point(21.42,31.34,5),point(21.42,34.81,5),point(22.42,34.81,5),
            point(30.1,34.81,9),point(38.28,34.81,9),point(38.28,27.39,9)
        }) do route[#route+1]=p end
    else
        route[#route+1]=point(33,31.34,1)
        route[#route+1]=point(33,28.38,1)
    end
    for _,p in ipairs({point(door,h.rear+1,h.z+1),entry,
            point(door,crossing,crossZ),point(mid,crossing,crossZ)}) do route[#route+1]=p end
    local hall={
        name="Screen "..h.number,interior=data.interior,dimension=0,seats={},program={},
        screen={id="mt_screen"..h.number,texture="miata_screen"..h.number,center=point(mid,h.front+.675,h.z+(h.number==1 and 3.735 or 3.8)),
            width=h.width,height=h.width*9/16,normal={0,1,0}},
        acoustics={fade=2.35,volumes={},doors={entry}},
        shots={{from=point(mid-2,last+.7,level+2.1),to=point(mid-1,last-.8,level+2.15)},
               {from=point(mid+3.3,first+4,h.z+1.7),to=point(mid+2.9,first+3.6,h.z+1.8)}},
        audience={minimum=h.number==1 and 6 or 3,maximum=h.number==1 and 9 or 5,reserve=6,
            localModels={16,58,55},sources={
                {entrance=point(41.4,32.2,1.02),spawn=point(43.5,36.9,1.02)},
                {entrance=point(41.0,32.15,1.02),spawn=point(44.7,35.9,1.02)}},
            route=route,seats={}}
    }
    local a,b=point(h.x+.14,h.front+.14,h.z-.10),point(h.right-.14,h.rear-.10,h.z+h.height)
    hall.acoustics.volumes={{a[1],a[2],a[3],b[1],b[2],b[3]}}
    for i=1,#CinemaProgram.rotation do
        hall.program[i]=CinemaProgram.rotation[(i+h.number-2)%#CinemaProgram.rotation+1]
    end
    for row=0,h.rows-1 do
        local cy=first+row*data.pitch
        local floor=h.z+.035+row*data.rise
        for col=1,h.bank*2 do
            local left=col<=h.bank
            local offset=left and h.bank-col or col-h.bank-1
            local sx=mid+(left and -1 or 1)*(1.66+offset*1.09)
            local exit=point(sx,cy-.94,floor+1.02)
            -- Match the ped origin on the same chair in the mall auditorium.
            hall.seats[#hall.seats+1]={label=string.char(65+row)..col,position=point(sx,cy-.49,floor+1.03),
                heading=180,exit=exit}
            if offset<2 then
                hall.audience.seats[#hall.audience.seats+1]={index=#hall.seats,
                    approach={point(mid,cy-.94,floor+1.02),exit}}
            end
        end
    end
    return hall
end

local site={name="MIATA Theater",price=10,interior=data.interior,dimension=0,halls={},hallOrder={"one","two","three"},
    counter=point(42.7,30.23,1.0),clerk={model=211,position=point(42.70,27.57,1.02),heading=0},
    publishSchedule=function(rows)
        local map=getResourceFromName("vcs")
        if map and getResourceState(map)=="running" then return exports.vcs:setTheaterSchedule(rows,"miata") end
    end}
for i,id in ipairs(site.hallOrder) do site.halls[id]=auditorium(data.halls[i]) end
Cinemas.miata=site

