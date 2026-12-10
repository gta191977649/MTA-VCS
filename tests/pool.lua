-- Run from the repository root with Lua 5.1. Exercise the real resource
-- handlers with two independent shot simulations and a mock MTA event bus.
local dir="mods/deathmatch/resources/[minigames]/pool/"
local events,sent={},{}
local now=1000
root,resourceRoot={},{}
local interiors={VC_BIKER=191,BAR_GAYCLUB=84,MALL1=20}
exports={vcs={getInteriorId=function(_,scene) return assert(interiors[scene]) end},mission={}}
local function player() return {cash=1000} end
local a,b=player(),player()
function getTickCount() return now end
function isElement(p) return type(p)=="table" end
function getElementInterior(p) return p.interior or 191 end
function getElementDimension() return 0 end
function getElementPosition(p) local site=p.site or Pool.bars[p.interior==84 and 2 or 1] return site.x,site.y,site.z end
function getElementType() return "player" end
function isPedDead(p) return p.dead==true end
function isPedInVehicle() return false end
function isElementFrozen(p) return p.frozen==true end
function setElementFrozen(p,v) p.frozen=v end
local biker
local spawned={}
function createPed(skin)
    local ped={}
    spawned[#spawned+1]=ped
    if skin==248 and not biker then biker=ped end
    return ped
end
function setElementPosition() end
function setElementRotation() end
function setPedAnimation() end
function setElementInterior() end
function setElementDimension() end
function setElementData() end
function getPlayerMoney(p) return p.cash end
function takePlayerMoney(p,v) if p.cash<v then return false end p.cash=p.cash-v return true end
function givePlayerMoney(p,v) p.cash=p.cash+v end
function getResourceFromName(n) return n end
function getResourceState() return "running" end
function exports.mission:isPlayerOnMission(p) return p.token~=nil end
function exports.mission:beginPoolActivity(p) if p.token then return false end p.token="pool" return p.token end
function exports.mission:endPoolActivity(p,token) assert(p.token==token) p.token=nil end
function addEvent() end
function addEventHandler(name,_,fn)
    local previous=events[name]
    events[name]=function(...) if previous then previous(...) end fn(...) end
end
local timers={}
function setTimer(fn) timers[#timers+1]=fn end
function events.tick() for _,fn in ipairs(timers) do fn() end end
function triggerClientEvent(to,name,_,...) sent[name]={...} end
local function send(p,name,...)
    client,source=p,resourceRoot
    events["pool:"..name](...)
    client,source=nil,nil
end
local function last(name) return unpack(assert(sent["pool:"..name])) end
for _,name in ipairs({"table","physics","rules","server"}) do dofile(dir..name..".lua") end
local site=Pool.bars[1]
events.onResourceStart()
local function challenge()
    send(a,"request",b,100)
    local id=last("invite")
    send(b,"answer",id,true)
end
local function strike(board,angle,power,chunk)
    local sim=site:simulate(board,angle,power)
    while sim.ticks<4000 do
        for _=1,chunk do
            if Pool.stepShot(sim) then return Pool.positions(sim),sim.first,sim.rail,sim.pots end
        end
    end
    error("Shot never settled")
end
local function checkMoney(x,y)
    assert(a.cash==x and b.cash==y and not a.token and not b.token and not a.frozen and not b.frozen)
end

local board=site:rack()
local result=Pool.adjudicate
assert(result(board,0,true,2,true,{2}).group==0)
assert(result(board,0,true,2,true,{9}).winner==1)
assert(result(board,0,false,2,true,{2,10}).group==0)
assert(result(board,0,false,2,true,{2,3,10}).group==1)
assert(result(board,1,false,2,true,{10}).hand)
assert(result(board,1,false,0,true,{}).hand)
assert(result(board,1,false,2,false,{}).hand)
assert(result(board,1,false,2,true,{1}).hand)
assert(result(board,1,false,9,true,{9}).winner==2)
for i=2,8 do board[i]=false end
assert(result(board,1,false,9,true,{9}).winner==1)
assert(result(board,1,false,9,true,{9,1}).winner==2)
assert(not site:canPlace(board,board[9][1],board[9][2]))

-- Accept rechecks mission ownership and funds without taking either stake.
send(a,"request",b,100)
b.token="taxi"
send(b,"answer",last("invite"),true)
assert(a.cash==1000 and not a.token and b.token=="taxi")
b.token=nil
send(a,"request",b,100)
b.cash=20
send(b,"answer",last("invite"),true)
checkMoney(1000,20)
b.cash=1000
challenge()
assert(a.cash==900 and b.cash==900 and a.token and b.token)
local bikerTurn=sent["pool:turn"]
local visitor=player()
visitor.interior=84
send(visitor,"request",false,50)
assert(visitor.token and visitor.cash==950 and a.token and b.token)
send(visitor,"leave",last("start"))
assert(not visitor.token and a.token and b.token)
sent["pool:turn"]=bikerTurn
local id,turnId,seat,initial=last("turn")
send(b,"strike",id,turnId,0,1,0,0)
assert(not sent["pool:shot"])
send(a,"strike",id,turnId,0,1,0,0)
local _,shot=last("shot")
send(b,"frame",id,shot,1,initial)
assert(not sent["pool:frame"])
send(a,"frame",id,shot,1,initial)
local _,_,frame=last("frame")
assert(frame==1)
now=now+80
send(a,"frame",id,shot,3,initial)
now=now+80
send(a,"frame",id,shot,2,initial)
local _,_,latest=last("frame")
assert(latest==3)
local settled,first,rail,pots=strike(initial,0,1,1)
local function report(p,s,layout,hit,cushion,order) send(p,"settled",id,s,layout,hit,cushion,order) end
report(a,shot,settled,first,rail,pots)
report(b,shot,settled,first,not rail,pots)
local _,retry=last("shot")
assert(retry~=shot)
report(b,shot,settled,first,rail,pots)
report(a,retry,settled,first,rail,pots)
report(b,retry,settled,first,not rail,pots)
checkMoney(1000,1000)

-- Play a full human-vs-human rack with observations batched at different
-- frame rates. Each player reports through the normal settlement handler.
challenge()
for n=1,200 do
    local id,tid,seat,board,groups,hand,opening=last("turn")
    local shooter=seat==1 and a or b
    local other=seat==1 and b or a
    local angle,power=site:chooseShot(board,groups[seat],opening)
    send(shooter,"strike",id,tid,angle,power,board[1][1],board[1][2])
    local _,shot=last("shot")
    send(other,"settled",id,shot-1,strike(board,angle,power,4))
    send(shooter,"settled",id,shot,strike(board,angle,power,3))
    assert(a.token and b.token)
    send(other,"settled",id,shot,strike(board,angle,power,12))
    if not a.token then
        assert(a.cash+b.cash==2000 and math.abs(a.cash-b.cash)==200)
        print("Multiplayer rack settled after "..n.." shots")
        break
    end
    assert(n<200)
end
local x,y=a.cash,b.cash
challenge()
events.onResourceStop()
checkMoney(x,y)
challenge()
send(a,"leave",last("start"))
checkMoney(x-100,y+100)
events.onResourceStop()
checkMoney(x-100,y+100)
print("Pool rules, mission claims, replay, payouts and cleanup passed")
send(a,"request",false,50)
assert(a.token)
biker.dead=true
source=biker
events.onPedWasted()
checkMoney(x-100,y+100)
send(a,"request",false,50)
send(a,"request",b,50)
checkMoney(x-100,y+100)
assert(last("notice")=="The pool table is closed.")


-- The closed biker table and its mission lock do not affect White Stallionz.
local c=player()
c.interior=84
send(c,"request",false,50)
assert(c.token and c.cash==950)
local venue=Pool.forPlayer(c)
assert(venue==Pool.bars[2] and venue.length>site.length)
for _,v in ipairs(Pool.bars) do
    local rack=v:rack()
    assert(math.abs(v.radius^2/(v.length*v.width)-.037^2/(.957*.49))<1e-12)
    local gap=math.sqrt((rack[2][1]-rack[11][1])^2+(rack[2][2]-rack[11][2])^2)
    assert(math.abs(gap-2*v.radius-.0004)<1e-9)
    assert(not v:canPlace(rack,rack[2][1]+1.95*v.radius,rack[2][2]))
    for _,x in ipairs({-v.length,0,v.length}) do
        for _,sign in ipairs({-1,1}) do
            local board=v:rack()
            board[1]={x*.99,sign*(v.width-v.radius-.003)}
            local sim=v:simulate(board,sign*math.pi/2,.4)
            for _=1,5 do Pool.stepShot(sim) end
            assert(sim.pots[1]==1 and sim.pockets[1][1]==x and sim.pockets[1][2]==sign*v.width)
        end
    end
end
events.onResourceStop()
assert(not c.token and c.cash==1000)

-- A hit closes only its own table, voids a multiplayer rack and starts retaliation.
local originalCount=#Pool.bars
assert(#spawned==originalCount)
local side=Pool.bars[3]
local d,e=player(),player()
d.site,e.site=side,side
send(d,"request",e,100)
send(e,"answer",last("invite"),true)
assert(d.token and e.token)
exports.npc_hlc={
    enableHLCForNPC=function(_,ped) assert(ped==spawned[3] and not ped.frozen) end,
    setNPCTask=function(_,ped,task) assert(task[1]=="killPed" and task[2]==d) ped.attacking=d end
}
source=spawned[3]
events.onPedDamage(d)
assert(source.attacking==d and not d.token and not e.token and d.cash==1000 and e.cash==1000)
send(e,"request",false,0)
assert(not e.token and last("notice")=="The pool table is closed.")
send(c,"request",false,0)
assert(c.token)
events.onResourceStop()

-- The attacker leaving cannot reset a table in front of another witness.
local roomPlayers={d,e}
function getElementsByType() return roomPlayers end
function destroyElement(ped) ped.destroyed=true end
local old=spawned[3]
send(e,"houseVisible",old,true)
d.interior=84
for _=1,5 do
    now=now+500
    send(e,"houseVisible",old,true)
    events.tick()
end
assert(not old.destroyed)
-- A brief glance away does not reopen the table. Sustained loss of sight does.
for i=1,6 do
    now=now+400
    send(e,"houseVisible",old,i==2)
    events.tick()
end
assert(not old.destroyed)
now=now+400
send(e,"houseVisible",old,false)
events.tick()
assert(old.destroyed and #spawned==originalCount+1)
send(e,"request",false,0)
assert(e.token)
send(e,"leave",last("start"))
local replacement=spawned[originalCount+1]
replacement.dead=true
source=replacement
events.onPedWasted()
roomPlayers={}
events.tick()
-- With no witnesses both the biker and stage tables can reopen.
assert(replacement.destroyed and #spawned==originalCount+3)

-- All six mall tables can host a separate rack in the same interior.
local visitors={}
local mapFile=assert(io.open("mods/deathmatch/resources/[vcs]/vcs/zones/mall/mall.map"))
local mallMap=mapFile:read("*a")
mapFile:close()
for i=1,6 do
    local tableSite=Pool.bars[3+i]
    assert(tableSite.id=="bc_table"..i and tableSite.interior==20)
    local placement=assert(mallMap:match('<object [^>]*id="'..tableSite.id..'"[^>]*/>'))
    local function attribute(name) return tonumber(placement:match(name..'="([^"]+)"')) end
    local x,y,z=tableSite:world(-.0075,-.0115,-.897621)
    assert(math.abs(x-attribute("posX"))<.001 and math.abs(y-attribute("posY"))<.001)
    assert(math.abs(z-attribute("posZ"))<.001 and tableSite.yaw==attribute("rotZ"))
    local guest=player()
    guest.site,guest.interior=tableSite,20
    assert(Pool.forPlayer(guest)==tableSite and not tableSite:nearJukebox(guest))
    if i==1 then
        local friend=player()
        friend.site,friend.interior=tableSite,20
        send(guest,"request",friend,0)
        send(friend,"answer",last("invite"),true)
        assert(friend.token)
    else
        send(guest,"request",false,0)
    end
    assert(guest.token and sent["pool:start"][4]==spawned[3+i])
    visitors[i]={guest,last("start")}
end
for i,entry in ipairs(visitors) do
    -- A nearby table must not take over the original rack's events.
    entry[1].site=Pool.bars[4+i%6]
    send(entry[1],"leave",entry[2])
    assert(not entry[1].token)
end
print("Six mall racks, invitations and individual house opponents passed")
