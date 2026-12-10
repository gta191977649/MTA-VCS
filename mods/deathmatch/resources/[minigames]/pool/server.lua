local serial=0
local function nextId()
    serial=serial+1
    return serial
end
local function emit(players,event,...)
    triggerClientEvent(players,"pool:"..event,resourceRoot,...)
end
addEvent("pool:houseHit",true)
addEvent("pool:houseVisible",true)
local registered={}
local activeTable={}
local function receive(bar,name,fn)
    if not registered[name] then addEvent("pool:"..name,true) registered[name]=true end
    addEventHandler("pool:"..name,resourceRoot,function(...)
        if client and source==resourceRoot and (activeTable[client] or Pool.forPlayer(client))==bar then fn(client,...) end
    end,false)
end

local function registerTable(bar)
    local rack, invitation
    local opponent,closed
    local function tableOpen()
        return not closed and isElement(opponent) and not isPedDead(opponent)
    end
    local function returnOpponent()
        if tableOpen() then
            local x,y,z=bar:world(.88,bar.width+.631,bar.standingHeight)
            setElementPosition(opponent,x,y,z,false)
            setElementRotation(opponent,0,0,bar.yaw+90,"default",true)
            setPedAnimation(opponent,"POOL","POOL_Idle_Stance",-1,true,false,false,false)
        end
    end
    local function spawnOpponent()
        local x,y,z=bar:world(.88,bar.width+.631,bar.standingHeight)
        local replacement=createPed(bar.skin,x,y,z,bar.yaw+90)
        if not replacement then return end
        local previous=opponent
        opponent,closed=replacement,nil
        setElementInterior(opponent,bar.interior)
        setElementDimension(opponent,bar.dimension)
        setElementFrozen(opponent,true)
        returnOpponent()
        setElementData(resourceRoot,"pool:opponent:"..bar.id,opponent,"broadcast","deny")
        if isElement(previous) then destroyElement(previous) end
    end
    addEventHandler("onResourceStart",resourceRoot,spawnOpponent,false)
    local function available(p)
        return isElement(p) and Pool.forPlayer(p)==bar and bar:near(p) and getElementType(p)=="player" and not isPedDead(p)
            and not isPedInVehicle(p) and not exports.mission:isPlayerOnMission(p)
    end
    local function cancelInvite(message)
        if not invitation then return end
        for _,p in ipairs(invitation.players) do
            if isElement(p) then emit(p,"inviteClosed",invitation.id,message or false) end
        end
        invitation=nil
    end
    local function seat(p)
        if rack then
            for i,player in ipairs(rack.players) do if p==player then return i end end
        end
    end
    local function finish(winner,reason)
        local r=rack
        if not r then return end
        rack=nil
        if #r.players==1 then
            setElementData(resourceRoot,"pool:opponentPlaying:"..bar.id,false,"broadcast","deny")
            returnOpponent()
        end
        for i,p in ipairs(r.players) do
            activeTable[p]=nil
            if isElement(p) then
                if r.frozen[i]~=nil then setElementFrozen(p,r.frozen[i]) end
                local paid=r.paid[i] or 0
                local payout=not winner and paid or (winner==i and paid*2 or 0)
                if payout>0 then givePlayerMoney(p,payout) end
                local msg=not winner and "Rack void." or (winner==i and "You won!" or "You lost.")
                if r.started then
                    emit(p,"finish",r.id,msg.." "..reason..(payout>0 and ("  $"..payout.." returned.") or ""))
                end
                if r.tokens[i] and getResourceState(getResourceFromName("mission"))=="running" then
                    exports.mission:endPoolActivity(p,r.tokens[i])
                end
            end
        end
    end
    local function closeTable(reason)
        if closed then return end
        closed=setmetatable({},{__mode="k"})
        setElementData(opponent,"pool:closed",true,"broadcast","deny")
        cancelInvite("The pool table is closed.")
        finish(nil,reason)
    end
    addEventHandler("pool:houseVisible",resourceRoot,function(ped,visible)
        if not closed or not client or source~=resourceRoot or ped~=opponent or type(visible)~="boolean"
            or getElementInterior(client)~=bar.interior or getElementDimension(client)~=bar.dimension then return end
        local now=getTickCount()
        local previous=closed[client]
        local since=not visible and previous and now-previous.at<1500 and previous.hiddenSince
        closed[client]={at=now,hiddenSince=not visible and (since or now)}
    end,false)
    local function refreshUnseenOpponent()
        if isElement(opponent) then
            for _,p in ipairs(getElementsByType("player")) do
                if getElementInterior(p)==bar.interior and getElementDimension(p)==bar.dimension then
                    local report=closed[p]
                    local now=getTickCount()
                    if not report or not report.hiddenSince or now-report.at>=1500
                        or now-report.hiddenSince<1500 then return end
                end
            end
        end
        spawnOpponent()
    end
    local function retaliate(attacker)
        if closed or not isElement(attacker) or getElementType(attacker)~="player" then return end
        closeTable("The house player was attacked.")
        if isPedDead(opponent) then return end
        setElementFrozen(opponent,false)
        setPedAnimation(opponent)
        exports.npc_hlc:enableHLCForNPC(opponent,"run")
        exports.npc_hlc:setNPCTask(opponent,{"killPed",attacker,1.7,1.36,0})
    end
    addEventHandler("onPedDamage",resourceRoot,function(attacker)
        if source==opponent then retaliate(attacker) end
    end)
    addEventHandler("pool:houseHit",resourceRoot,function(ped,attacker)
        if source~=resourceRoot or ped~=opponent or not client or client~=getElementSyncer(ped)
            or not isElement(attacker) or getElementInterior(attacker)~=bar.interior
            or getElementDimension(attacker)~=bar.dimension then return end
        retaliate(attacker)
    end,false)
    addEventHandler("onPedWasted",resourceRoot,function()
        if source~=opponent then return end
        closeTable("The house player was killed.")
    end)
    local function turn(message)
        local r=rack
        if #r.players==1 and r.turn==1 then returnOpponent() end
        r.phase="aim"
        r.deadline=getTickCount()+120000
        r.turnId=nextId()
        emit(r.players,"turn",r.id,r.turnId,r.turn,r.board,r.groups,r.hand,r.opening,message or false)
    end
    local function start(players,stake)
        if not tableOpen() then return emit(players,"notice","The pool table is closed.") end
        if rack then return end
        for _,p in ipairs(players) do
            if not available(p) or getPlayerMoney(p)<stake then
                emit(players,"notice","Both players must be available at the table and able to cover the stake.")
                return
            end
        end
        local r={id=nextId(),players=players,tokens={},paid={},frozen={},stake=stake,board=bar:rack(),
            turn=1,groups={0,0},hand=false,opening=true}
        rack=r
        for i,p in ipairs(players) do
            r.tokens[i]=exports.mission:beginPoolActivity(p)
            if not r.tokens[i] or (stake>0 and not takePlayerMoney(p,stake)) then
                finish(nil,"Could not start.")
                emit(players,"notice","The table could not start this rack.")
                return
            end
            r.paid[i]=stake
            r.frozen[i]=isElementFrozen(p)
            setElementFrozen(p,true)
        end
        r.started=true
        for _,p in ipairs(players) do activeTable[p]=bar end
        if #players==1 then setElementData(resourceRoot,"pool:opponentPlaying:"..bar.id,true,"broadcast","deny") end
        for i,p in ipairs(players) do emit(p,"start",r.id,i,players,opponent) end
        turn("Break shot.")
    end
    receive(bar,"options",function(p)
        if not tableOpen() then return emit(p,"notice","The pool table is closed.") end
        if rack or invitation then return emit(p,"notice","The table is in use.") end
        if not available(p) then return emit(p,"notice","Finish your activity before playing pool.") end
        local nearby={}
        for _,other in ipairs(getElementsByType("player")) do
            if other~=p and available(other) then nearby[#nearby+1]=other end
        end
        emit(p,"options",nearby)
    end)
    receive(bar,"request",function(p,other,stake)
        if not tableOpen() then return emit(p,"notice","The pool table is closed.") end
        if rack or invitation or not available(p) then return emit(p,"notice","Table unavailable.") end
        if not Pool.number(stake,0,1000) or stake%50~=0 then return end
        if getPlayerMoney(p)<stake then return emit(p,"notice","You cannot cover that stake.") end
        if other==false then return start({p},stake) end
        if other==p or not available(other) then return emit(p,"notice","Opponent unavailable.") end
        invitation={id=nextId(),players={p,other},stake=stake,expires=getTickCount()+30000}
        emit(other,"invite",invitation.id,p,stake)
        emit(p,"notice","Challenge sent. Waiting for your opponent.")
    end)
    receive(bar,"answer",function(p,id,accept)
        local inv=invitation
        if not inv or inv.players[2]~=p or inv.id~=id then return end
        local play=accept==true and getTickCount()<inv.expires
        cancelInvite(not play and "Challenge closed." or false)
        if play then start(inv.players,inv.stake) end
    end)
    local function beginShot(r)
        r.shotId=nextId()
        r.reports={}
        r.seq=0
        r.phase="rolling"
        r.deadline=getTickCount()+30000
        emit(r.players,"shot",r.id,r.shotId,r.turn,r.board,r.angle,r.power)
    end
    receive(bar,"aim",function(p,id,turnId,angle,x,y,placing)
        local r=rack
        if not r or r.id~=id or r.turnId~=turnId or r.phase~="aim"
            or (r.players[r.turn] or r.players[1])~=p or not Pool.number(angle,-6.284,6.284) then return end
        if not r.hand then x,y=r.board[1][1],r.board[1][2]
        elseif not bar:canPlace(r.board,x,y) then return end
        local now=getTickCount()
        if r.lastAim and now-r.lastAim<85 then return end
        r.lastAim=now
        if #r.players==2 then
            emit(r.players[3-r.turn],"aim",id,turnId,angle,x,y,r.hand and placing==true)
        elseif r.turn==2 and tableOpen() then
            local px,py,pz,clip=bar:stance({x,y},angle)
            setElementPosition(opponent,px,py,pz,false)
            setElementRotation(opponent,0,0,bar.yaw+math.deg(angle)-90,"default",true)
            setPedAnimation(opponent,"POOL",clip.."_Start",-1,false,false,false,true)
        end
    end)
    receive(bar,"strike",function(p,id,turnId,angle,power,x,y)
        local r=rack
        if not r or r.id~=id or r.turnId~=turnId or r.phase~="aim" or (r.players[r.turn] or r.players[1])~=p
            or not Pool.number(angle,-6.284,6.284) or not Pool.number(power,0,1) then return end
        if r.hand then
            if not bar:canPlace(r.board,x,y) then return emit(p,"notice","Choose a clear cue-ball position.") end
            r.board[1]={x,y}
        end
        r.angle,r.power,r.replayed=angle,power,false
        if #r.players==1 and r.turn==2 and tableOpen() then
            local _,_,_,clip=bar:stance(r.board[1],angle)
            setPedAnimation(opponent,"POOL",clip.."_Shot",-1,false,false,false,true)
        end
        beginShot(r)
    end)
    local function validBoard(board,old)
        if type(board)~="table" or #board~=16 then return false end
        for i=1,16 do
            local b=board[i]
            if b~=false and (not old[i] or type(b)~="table" or #b~=2 or not Pool.number(b[1],-bar.length-.03,bar.length+.03)
                or not Pool.number(b[2],-bar.width-.03,bar.width+.03)) then return false end
        end
        return true
    end
    receive(bar,"frame",function(p,id,shot,seq,board)
        local r=rack
        if not r or r.id~=id or shot~=r.shotId or r.phase~="rolling" or #r.players~=2 or r.players[r.turn]~=p
            or not Pool.number(seq,r.seq+1,512) or seq%1~=0 or not validBoard(board,r.board) then return end
        local now=getTickCount()
        if r.lastFrame and now-r.lastFrame<45 then return end
        r.seq,r.lastFrame=seq,now
        emit(r.players[3-r.turn],"frame",id,shot,seq,board)
    end)
    local function validReport(r,board,first,rail,pots)
        if not validBoard(board,r.board) or not Pool.number(first,0,16) or first%1~=0 or first==1
            or (first>0 and not r.board[first]) or type(rail)~="boolean" or type(pots)~="table" or #pots>16 then return false end
        local seen={}
        for _,i in ipairs(pots) do
            if not Pool.number(i,1,16) or i%1~=0 or not r.board[i] or board[i] or seen[i] then return false end
            seen[i]=true
        end
        for i=1,16 do if r.board[i] and not board[i] and not seen[i] then return false end end
        return true
    end
    local function agree(a,b)
        if a.first~=b.first or a.rail~=b.rail or #a.pots~=#b.pots then return false end
        for i,v in ipairs(a.pots) do if v~=b.pots[i] then return false end end
        for i=1,16 do
            local x,y=a.board[i],b.board[i]
            if (not x)~=(not y) or (x and ((x[1]-y[1])^2+(x[2]-y[2])^2>.003^2)) then return false end
        end
        return true
    end
    receive(bar,"settled",function(p,id,shot,board,first,rail,pots)
        local r=rack
        local i=seat(p)
        if not i or r.id~=id or r.shotId~=shot or r.phase~="rolling" or r.reports[i]
            or not validReport(r,board,first,rail,pots) then return end
        r.reports[i]={board=board,first=first,rail=rail,pots=pots}
        if #r.players==2 then
            if not r.reports[1] or not r.reports[2] then return end
            if not agree(r.reports[1],r.reports[2]) then
                if r.replayed then return finish(nil,"Shot results did not agree.") end
                r.replayed=true
                return beginShot(r)
            end
        end
        local result=r.reports[r.turn] or r.reports[1]
        local outcome=Pool.adjudicate(r.board,r.groups[r.turn],r.opening,result.first,result.rail,result.pots)
        if outcome.winner then return finish(outcome.winner==1 and r.turn or 3-r.turn,outcome.message) end
        r.board=result.board
        r.hand,r.opening=outcome.hand,false
        if r.hand then r.board[1]=bar:place(r.board) end
        r.groups[r.turn]=outcome.group
        if outcome.group~=0 then r.groups[3-r.turn]=3-outcome.group end
        if not outcome.keep then r.turn=3-r.turn end
        turn(outcome.message)
    end)
    local function leave(p,why)
        local i=seat(p)
        if i then finish(3-i,why) end
        if invitation and (p==invitation.players[1] or p==invitation.players[2]) then cancelInvite("Challenge closed.") end
    end
    receive(bar,"leave",function(p,id) if rack and rack.id==id then leave(p,"Player conceded.") end end)
    receive(bar,"unavailable",function(p,id)
        if seat(p) and rack.id==id and rack.opening and not rack.shotId then finish(nil,"A client could not load the table.") end
    end)
    for event,reason in pairs({onPlayerWasted="Player was wasted.",onPlayerQuit="Player disconnected.",
        ["traffic:onPlayerBusted"]="Player was busted."}) do
        addEventHandler(event,root,function() leave(source,reason) end,true,"high+10")
    end
    addEventHandler("mission:onPoolActivityEnd",root,function(p,token)
        local i=seat(p)
        if i and rack.tokens[i]==token then
            if not bar:near(p) then leave(p,"Player left the table.") else finish(nil,"Mission interrupted.") end
        end
    end)
    setTimer(function()
        if closed then refreshUnseenOpponent() end
        if invitation then
            local v=invitation
            if getTickCount()>=v.expires or not available(v.players[1]) or not available(v.players[2]) then cancelInvite("Challenge expired.") end
        end
        if not rack then return end
        for _,p in ipairs(rack.players) do
            if not bar:near(p) or isPedInVehicle(p) then return leave(p,"Player left the table.") end
        end
        if getTickCount()>rack.deadline then
            if rack.phase=="aim" then finish(3-rack.turn,"Turn timed out.") else finish(nil,"Shot synchronization timed out.") end
        end
    end,500,0)
    addEventHandler("onResourceStop",resourceRoot,function() cancelInvite() finish(nil,"Table closed.") end)

end

for _,bar in ipairs(Pool.bars) do registerTable(bar) end
