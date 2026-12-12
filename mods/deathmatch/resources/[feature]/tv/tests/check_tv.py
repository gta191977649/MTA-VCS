"""Run the TV schedule and server seat/controller handlers under Lua 5.1."""
from pathlib import Path
from lupa.lua51 import LuaRuntime

tv = Path(__file__).resolve().parents[1]
lua = LuaRuntime()
lua.execute("""
root,resourceRoot,events,players,clock={},{},{},{},1000
function addEvent() end
function addEventHandler(name,_,fn) events[name]=fn end
function setTimer(fn) tick=fn end
function getTickCount() return clock end
function getElementsByType() return players end
function isElement(p) return p~=nil end
function getElementInterior(p) return p.interior end
function getElementDimension(p) return p.dimension end
function isPedDead(p) return p.dead end
function isPedInVehicle(p) return p.car end
function getElementCollisionsEnabled(p) return p.collisions~=false end
function setElementCollisionsEnabled(p,v) p.collisions=v end
function isElementFrozen(p) return p.frozen end
function getElementData() end
function getElementPosition(p) return unpack(p.point) end
function setElementPosition(p,...) p.point={...} end
function setElementRotation() end
function setElementFrozen(p,v) p.frozen=v end
function setPedAnimation(p,v) p.sitting=v end
function getDistanceBetweenPoints3D(x,y,z,a,b,c) return ((x-a)^2+(y-b)^2+(z-c)^2)^.5 end
exports={house={isPlayerSafeHouseOwner=function(_,p) return p.owner end}}
function triggerClientEvent(p,event,_,a,b,c,d)
    if event=="tv:signal" then p.channel,p.cue,p.control=b,c,d
    elseif event=="tv:opened" then p.seat,p.token=b,c
    elseif event=="tv:closed" then p.token=nil
    elseif event=="tv:full" then p.full=true end
end
function fire(p,name,...)
    client,source=p,p
    events[name](...)
end
function player(set,dim)
    local p={interior=set.interior,dimension=dim,point=set.interaction,owner=true}
    table.insert(players,p)
    return p
end
""")
for file in ("channels.lua", "config.lua", "locations/clymenus.lua", "locations/miata.lua",
             "locations/ocean_view.lua", "server.lua"):
    lua.execute((tv / file).read_text(encoding="utf8"))
lua.execute("""
for _,ch in ipairs(Television.channels) do
    local time=0
    for _,clip in ipairs(ch.clips) do
        local file,offset=Television.GetProgramme(ch,time+.05)
        assert(file==clip[1] and math.abs(offset-.05)<.001)
        time=time+clip[2]
    end
    assert(Television.GetProgramme(ch,time)==ch.clips[1][1])
end
for id,set in pairs(Television.sets) do
    local a,b,c=player(set,0),player(set,0),player(set,1)
    if set.house then
        a.owner=false
        fire(a,"tv:watch",id)
        assert(not a.token)
        a.owner=true
        clock=clock+1000
    end
    fire(a,"tv:watch",id)
    assert(a.frozen and not a.collisions and a.control and a.sitting and b.channel==1 and not c.channel)
    fire(b,"tv:watch",id)
    assert(b.token and b.seat~=a.seat and not b.control)
    fire(b,"tv:control",b.token,1)
    fire(a,"tv:control",b.token,1)
    assert(a.channel==1)
    fire(a,"tv:control",a.token,-1)
    assert(b.channel==2)
    fire(c,"tv:watch",id)
    if set.dimension then assert(not c.token) else assert(c.channel==1 and c.control) end
    local used={[a.seat]=true,[b.seat]=true}
    for i=3,#set.places do
        local p=player(set,0)
        fire(p,"tv:watch",id)
        assert(p.token and not used[p.seat])
        assert(not p.sitting==not not set.places[p.seat].standing)
        used[p.seat]=true
    end
    local extra=player(set,0)
    fire(extra,"tv:watch",id)
    assert(extra.full and not extra.frozen)
    fire(a,"tv:control",a.token,0)
    assert(not a.frozen and a.collisions and b.control)
    b.dimension=5
    tick()
    assert(not b.frozen and not b.channel)
    events.onResourceStop()
    assert(not extra.channel and extra.cue=="off")
    players={}
end
""")
print("PASS: channel boundaries, ownership, spectators, seating, capacity, tokens, control transfer and cleanup")
