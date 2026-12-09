"""Exercise the production television server handlers with two isolated player identities."""

from pathlib import Path
from lupa.lua51 import LuaRuntime


RESOURCE = Path(__file__).resolve().parents[1] / "mods/deathmatch/resources/[feature]/cutscene"


def check():
    lua = LuaRuntime()
    lua.execute("""
        root, resourceRoot, events = {}, {}, {}
        function addEvent() end
        function addEventHandler(event, _, handler) events[event] = handler end
        function setTimer(handler, delay, times)
            assert(delay == 500 and times == 0)
            tick = handler
        end
        function isElement(e) return type(e) == "table" and not e.gone end
        function getElementPosition(p) return p.x,p.y,p.z end
        function getElementInterior(p) return p.interior end
        function getElementDimension(p) return p.dimension end
        function isPedInVehicle(p) return p.vehicle end
        function isPedDead(p) return p.dead end
        function isElementFrozen(p) return p.frozen end
        function setElementFrozen(p,value) p.frozen=value end
        function getElementData(p,key) return p[key] end
        function triggerClientEvent(p,event,sender,token)
            assert(sender == resourceRoot)
            table.insert(p.sent,{event=event,token=token})
        end
        exports={house={isPlayerSafeHouseOwner=function(_,p,id)
            assert(id=="clymenus")
            return p.owner
        end}}
        function fire(p,event,...)
            source = event:match("^cutscene:") and resourceRoot or p
            client = event:match("^cutscene:") and p or nil
            events[event](...)
        end
        function player(dimension)
            return {x=261.4172,y=-172.9441,z=28.9532,interior=27,dimension=dimension,
                    frozen=false,owner=true,["house:owned:clymenus"]=true,sent={}}
        end
        function open(p)
            local n = #p.sent
            fire(p,"cutscene:request")
            assert(#p.sent==n+1 and p.sent[n+1].event=="cutscene:opened" and p.frozen)
            return p.sent[n+1].token
        end
        function closed(p,token)
            local event=p.sent[#p.sent]
            assert(not p.frozen and event.event=="cutscene:closed" and event.token==token)
        end
    """)
    for name in ("television.lua", "server.lua"):
        lua.execute((RESOURCE / name).read_text("utf8"))
    lua.execute("""
        local a,b=player(0),player(21)
        b.owner=false;fire(b,"cutscene:request");assert(#b.sent==0 and not b.frozen)
        b.owner=true;b.frozen=true;fire(b,"cutscene:request");assert(#b.sent==0 and b.frozen)
        b.frozen=false;b.x=b.x+2;fire(b,"cutscene:request");assert(#b.sent==0 and not b.frozen)
        b.x=a.x;b.interior=0;fire(b,"cutscene:request");assert(#b.sent==0 and not b.frozen)
        b.interior=27;b.vehicle=true;fire(b,"cutscene:request");assert(#b.sent==0)
        b.vehicle=false;b.dead=true;fire(b,"cutscene:request");assert(#b.sent==0)
        b.dead=false;b["house:presentation"]=true;fire(b,"cutscene:request");assert(#b.sent==0)
        b["house:presentation"]=nil
        local ta,tb=open(a),open(b);assert(ta~=tb)
        fire(a,"cutscene:request");assert(a.frozen and #a.sent==1)
        fire(a,"cutscene:leave",tb);fire(b,"cutscene:leave",ta);assert(a.frozen and b.frozen)
        fire(a,"cutscene:leave",ta);assert(not a.frozen and b.frozen and #b.sent==1)
        local replacement=open(a);fire(a,"cutscene:leave",ta);assert(a.frozen)
        b.dimension=0;tick();closed(b,tb);assert(a.frozen)
        tb=open(b);a["house:owned:clymenus"]=false;tick();closed(a,replacement);assert(b.frozen)
        a["house:owned:clymenus"]=true;a.owner=true
        for _,name in ipairs({"onPlayerWasted","onPlayerLogout","traffic:onPlayerBusted"}) do
            ta=open(a);fire(a,name);closed(a,ta);assert(b.frozen)
        end
        ta=open(a);a.x=a.x+5;tick();closed(a,ta);assert(b.frozen)
        a.x=b.x;ta=open(a);fire(a,"onPlayerQuit");a.gone=true;tick();assert(b.frozen)
        a=player(2);open(a);source=resourceRoot;client=nil;events.onResourceStop()
        assert(not a.frozen and not b.frozen)
        -- Resource stop must remove sessions as well as unfreezing the pair.
        assert(open(a)~=open(b))
    """)
    print("PASS: two players, owner and state gates, independent freezes and tokens, stale/cross-player rejection,"
          " movement, dimension, ownership loss, death, logout, arrest, quit and resource stop")


if __name__ == "__main__":
    check()
