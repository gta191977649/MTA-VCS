Pool={step=1/180,modelRadius=.038}
-- Half-spans are measured at the cushion noses. The surface Z and rotation
-- come from vi1827 and dr_stallionz_int in their respective map placements.
Pool.bars={
    {id="biker",scene="VC_BIKER",x=-597.837,y=628.722,z=11.434343,yaw=96.5,
        length=1.117,width=.599,sideMouth=.075,cornerX=.085,cornerY=.085,standingHeight=.19,
        overheadHeight=1.01,overheadFov=118,cueCameraHeight=.96,
        jukebox={-593.25,632.10,11.90},station=2,skin=248},
    {id="stallionz",scene="BAR_GAYCLUB",x=-1080.614,y=135.339,z=10.9224,yaw=.083,
        length=1.479,width=.647,sideMouth=.079,cornerX=.104,cornerY=.103,standingHeight=.28,
        overheadHeight=.755,overheadFov=143,cueCameraHeight=.75,
        jukebox={-1093.670,127.550,11.08},station=7,skin=46}
}
local second={}
for k,v in pairs(Pool.bars[1]) do second[k]=v end
second.id,second.x,second.y,second.yaw="biker_stage",-597.38,634.17,6.5
second.venue=Pool.bars[1]
table.insert(Pool.bars,second)
-- North Point Mall upper floor. The bay origin and 135-degree rotation are
-- shared by the six separate SA table placements in zones/mall/mall.map.
local mallHeading=math.rad(135)
local mallSkins={46,248,60,101,122,24}
for row=0,2 do
    for side=0,1 do
        local number=row*2+side+1
        -- The cushion noses on model 2964 are offset from its model origin.
        local x=-3.48+6.96*side+.0075
        local y=6.85+5*row+.0115
        table.insert(Pool.bars,{
            id="bc_table"..number, scene="MALL1", skin=mallSkins[number],
            x=436.695+x*math.cos(mallHeading)-y*math.sin(mallHeading),
            y=1005.47+x*math.sin(mallHeading)+y*math.cos(mallHeading),
            z=-194.64+.897621, yaw=135, length=.9685, width=.5195,
            sideMouth=.080, cornerX=.095, cornerY=.096, standingHeight=.10,
            overheadHeight=1.08, overheadFov=112, cueCameraHeight=.94
        })
    end
end
for _,bar in ipairs(Pool.bars) do
    setmetatable(bar,{__index=Pool})
    bar.interior=exports.vcs:getInteriorId(bar.scene)
    bar.dimension=0
    -- POOL2 uses radius .037 on a bed with half-spans .957 and .490.
    -- Scale uniformly by cloth area so the ball stays spherical on beds
    -- with different aspect ratios and occupies the same fraction of the cloth.
    bar.radius=.037*math.sqrt((bar.length*bar.width)/(.957*.490))
    bar.cs,bar.sn=math.cos(math.rad(bar.yaw)),math.sin(math.rad(bar.yaw))
end
function Pool.forPlayer(player)
    local interior,dimension=getElementInterior(player),getElementDimension(player)
    local x,y=getElementPosition(player)
    local nearest,distance
    for _,bar in ipairs(Pool.bars) do
        if interior==bar.interior and dimension==bar.dimension then
            local d=(x-bar.x)^2+(y-bar.y)^2
            if not distance or d<distance then nearest,distance=bar,d end
        end
    end
    return nearest
end
function Pool:nearJukebox(player)
    if not self.jukebox then return false end
    if getElementInterior(player)~=self.interior or getElementDimension(player)~=self.dimension then return false end
    local x,y,z=getElementPosition(player)
    return (x-self.jukebox[1])^2+(y-self.jukebox[2])^2+(z-self.jukebox[3])^2<=1.65^2
end
function Pool:world(x,y,z)
    return self.x+x*self.cs-y*self.sn, self.y+x*self.sn+y*self.cs, self.z+(z or self.radius)
end
function Pool:near(player)
    if not isElement(player) or getElementInterior(player)~=self.interior
        or getElementDimension(player)~=self.dimension then return false end
    local x,y,z=getElementPosition(player)
    return (x-self.x)^2+(y-self.y)^2 < 3.6^2 and math.abs(z-self.z)<2
end
function Pool.number(n,lo,hi)
    return type(n)=="number" and n>=lo and n<=hi
end
-- Index 1 is the cue ball. For all other balls the index is the printed number plus one.
function Pool:rack()
    local board={{-.55*self.length/1.117,0}}
    local pitch=2*self.radius+.0004
    local rowPitch=pitch*math.sqrt(3)/2
    local order={1,10,2,3,8,11,12,4,13,5,6,14,7,15,9}
    local k=1
    for row=0,4 do
        for col=0,row do
            board[order[k]+1]={.47*self.length/1.117+row*rowPitch,(col-row*.5)*pitch}
            k=k+1
        end
    end
    return board
end
function Pool.group(i)
    if i>=2 and i<=8 then return 1 elseif i>=10 and i<=16 then return 2 end
    return 0
end
function Pool.target(board,group,i)
    if i<2 or not board[i] then return false end
    if group==0 then return i~=9 end
    for j=2,16 do
        if board[j] and Pool.group(j)==group then return Pool.group(i)==group end
    end
    return i==9
end
function Pool:canPlace(board,x,y)
    local margin=self.radius+.002
    if not Pool.number(x,-self.length+margin,self.length-margin)
        or not Pool.number(y,-self.width+margin,self.width-margin) then return false end
    for i=2,16 do
        local b=board[i]
        if b and (x-b[1])^2+(y-b[2])^2 < (2*self.radius+.001)^2 then return false end
    end
    return true
end
function Pool:place(board)
    for ix=0,26 do
        for iy=0,14 do
            local x,y=-.55+((ix+6)%27-6)*.075,(iy%2==0 and 1 or -1)*math.ceil(iy/2)*.075
            if self:canPlace(board,x,y) then return {x,y} end
        end
    end
end

function Pool:stance(c,angle)
    if not c then return end
    local dx,dy=math.cos(angle),math.sin(angle)
    -- Put the shooter's feet outside the cushion, including when the cue ball
    -- starts in the middle of the cloth.
    local function edge(v,d,limit)
        if math.abs(d)<.0001 then return math.huge end
        return (v+(d>0 and limit or -limit))/d
    end
    local endRail,sideRail=edge(c[1],dx,self.length),edge(c[2],dy,self.width)
    local rail=math.min(endRail,sideRail)
    local reach=rail<.25 and 1 or rail<.65 and 2 or rail<1.1 and 3 or 4
    -- SA promotes a steep approach (>70 degrees to the cushion tangent).
    local normal=endRail<sideRail and math.abs(dx) or math.abs(dy)
    if normal>math.sin(math.rad(70)) then reach=math.min(4,reach+1) end
    local variant=({"Short","Med","Long","XLong"})[reach]
    local back=math.max(({.655,1,1.6,2.1})[reach],rail+.3)
    local x,y,z=self:world(c[1]-back*dx,c[2]-back*dy,self.standingHeight)
    return x,y,z,"POOL_"..variant
end
