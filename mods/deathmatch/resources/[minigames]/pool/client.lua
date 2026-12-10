local ui=exports.frontend
local game,menu,inviteId,prompt
local bar,radioMenu,receiver,station,stationFailed
local models,assets={},{}
local idleCue,idlePed,idlePhase,idleAt
local modelNames={"k_poolballcue","k_poolballspt01","k_poolballspt02","k_poolballspt03",
    "k_poolballspt04","k_poolballspt05","k_poolballspt06","k_poolballspt07","k_poolball8",
    "k_poolballstp01","k_poolballstp02","k_poolballstp03","k_poolballstp04","k_poolballstp05",
    "k_poolballstp06","k_poolballstp07","k_poolq"}
local function send(event,...) triggerServerEvent("pool:"..event,resourceRoot,...) end
local function listen(event,fn)
    addEvent("pool:"..event,true)
    addEventHandler("pool:"..event,resourceRoot,fn,false)
end
local function notice(msg) if msg then ui:showCaptionForPlayer(msg,4000) end end
listen("notice",notice)
local function closeMenu()
    if not menu then return end
    local old=menu
    menu,radioMenu=nil,nil
    ui:hideMenuForPlayer(old)
    ui:destroyMenu(old)
end
local function choose(title,labels,selectRow,onCancel)
    closeMenu()
    menu=ui:createMenu(title)
    for _,label in ipairs(labels) do ui:addMenuItem(menu,label) end
    addEventHandler("onPlayerSelectedMenuRow",menu,function(_,row)
        closeMenu()
        selectRow(row)
    end,false)
    addEventHandler("onPlayerMenuCancel",menu,function()
        closeMenu()
        if onCancel then onCancel() end
    end,false)
    if not ui:showMenuForPlayer(menu) then closeMenu() if onCancel then onCancel() end end
end
local function wager(other)
    local rows={"Free game"}
    for value=50,1000,50 do rows[#rows+1]="$"..value end
    choose("Stake",rows,function(i) send("request",other,(i-1)*50) end)
end
listen("options",function(players)
    if game or not bar or not bar:near(localPlayer) then return end
    choose("Pool",{"Play against AI","Challenge a player"},function(i)
        if i==1 then return wager(false) end
        if #players==0 then return notice("Invite another player to the table first.") end
        local names={}
        for _,p in ipairs(players) do names[#names+1]=getPlayerName(p) or "Player" end
        choose("Choose opponent",names,function(row) wager(players[row]) end)
    end)
end)
listen("invite",function(id,p,stake)
    inviteId=id
    local description=stake==0 and "Free game" or ("Stake $"..stake)
    choose("Pool challenge",{("Accept %s (%s)"):format(getPlayerName(p),description),"Decline"},function(i)
        send("answer",id,i==1)
    end,function() send("answer",id,false) end)
end)
listen("inviteClosed",function(id,msg)
    if inviteId==id then inviteId=nil closeMenu() end
    notice(msg)
end)
local function freeModels()
    for _,id in pairs(models) do engineFreeModel(id) end
    for _,asset in ipairs(assets) do if isElement(asset) then destroyElement(asset) end end
    models,assets={},{}
end
local function loadModels()
    if models[17] then return true end
    local balls=engineLoadTXD("models/pool_blsx.txd")
    local cue=engineLoadTXD("models/k_pool.txd")
    assets={balls,cue}
    for i,name in ipairs(modelNames) do
        local id=engineRequestModel("object")
        local dff=engineLoadDFF("models/"..name..".dff")
        if id then models[i]=id end
        if dff then assets[#assets+1]=dff end
        if not id or not dff or not engineImportTXD(i==17 and cue or balls,id) or not engineReplaceModel(dff,id) then
            freeModels()
            return false
        end
    end
    return true
end
local function inRoom(e)
    setElementInterior(e,bar.interior)
    setElementDimension(e,bar.dimension)
    return e
end
local function prop(i)
    local x,y,z=bar:world(0,0)
    local obj=inRoom(createObject(models[i],x,y,z))
    setElementCollisionsEnabled(obj,false)
    setObjectScale(obj,i==17 and 1 or bar.radius/Pool.modelRadius)
    setElementDoubleSided(obj,true)
    return obj
end
local function clean()
    closeMenu()
    local g=game
    if not g then return end
    game=nil
    for _,obj in pairs(g.objects) do destroyElement(obj) end
    for _,ped in ipairs(g.actors) do
        if isElement(ped) then
            if ped~=g.ai then destroyElement(ped)
            elseif not isPedDead(ped) then setPedAnimation(ped) end
        end
    end
    for ped,alpha in pairs(g.hidden) do if isElement(ped) then setElementAlpha(ped,alpha) end end
    for _,control in ipairs(g.disabled) do toggleControl(control,true) end
    if not isPedDead(localPlayer) then
        if isElement(g.cameraTarget) then setCameraTarget(g.cameraTarget)
        else setCameraMatrix(unpack(g.camera)) end
    end
    ui:hideProgressBarForPlayer(1,"right")
    ui:hideCaptionForPlayer(true)
    ui:showTextBox(false)
end
listen("finish",function(id,msg)
    if game and game.id==id then clean() notice(msg) end
end)
listen("start",function(id,seat,players,biker)
    clean()
    if not Pool.loadAnimations() or not loadModels() then
        send("unavailable",id)
        return notice("Pool assets could not be loaded.")
    end
    local g={id=id,seat=seat,actors={},hidden={},disabled={},objects={},angle=0,overhead=false,
        camera={getCameraMatrix()},cameraTarget=getCameraTarget()}
    game=g
    for i=1,17 do g.objects[i]=prop(i) end
    g.objects[18]=prop(17)
    local solo=#players==1
    for i,p in ipairs(players) do
        local x,y,z=getElementPosition(p)
        local actor=inRoom(createPed(getElementModel(p),x,y,z))
        setElementCollisionsEnabled(actor,false)
        setElementFrozen(actor,true)
        g.actors[i]=actor
        g.hidden[p]=getElementAlpha(p)
        setElementAlpha(p,0)
    end
    if solo then g.ai=biker g.actors[2]=biker end
    if isElement(idleCue) then destroyElement(idleCue) end
    idleCue,idlePed=nil,nil
    for _,control in ipairs({"fire","aim_weapon","forwards","backwards","left","right","jump","sprint",
        "crouch","enter_exit","action","change_camera","next_weapon","previous_weapon"}) do
        if isControlEnabled(control) then toggleControl(control,false) g.disabled[#g.disabled+1]=control end
    end
end)
local function drawBoard(g,board)
    for i=1,16 do
        local b,obj=board[i],g.objects[i]
        setElementAlpha(obj,b and 255 or 0)
        if b then
            local x,y,z=bar:world(b[1],b[2])
            local prev=g.drawn and g.drawn[i]
            if prev then
                local rx,ry,rz=getElementRotation(obj)
                local dx,dy=x-prev.x,y-prev.y
                setElementRotation(obj,rx-math.deg(dy/bar.radius),ry+math.deg(dx/bar.radius),rz)
            end
            setElementPosition(obj,x,y,z)
            g.drawn=g.drawn or {}
            g.drawn[i]={x=x,y=y}
        end
    end
end
local function animate(g,name,loop)
    if g.anim==name then return end
    g.anim,g.animAt=name,getTickCount()
    Pool.play(g.actors[g.turn],name,loop)
end
local function holdCue(obj,ped)
    local x,y,z=getPedBonePosition(ped,25)
    if not x then return end
    local _,_,yaw=getElementRotation(ped)
    setElementPosition(obj,x,y,z+.31)
    setElementRotation(obj,65,0,yaw)
    setElementAlpha(obj,255)
end
-- The house player is already at the table when the player comes through
-- the bar door. His idle and chalk cycle also runs before the menu opens.
addEventHandler("onClientPedDamage",root,function(attacker)
    if not isElement(attacker) or getElementType(attacker)~="player" or not isElementSyncer(source) then return end
    for _,site in ipairs(Pool.bars) do
        if source==getElementData(resourceRoot,"pool:opponent:"..site.id) then
            send("houseHit",source,attacker)
            return
        end
    end
end)
local function ambient(now)
    local ped=bar and getElementData(resourceRoot,"pool:opponent:"..bar.id)
    if not isElement(ped) or getElementData(ped,"pool:closed") or isPedDead(ped) or not isElementStreamedIn(ped) or getElementInterior(localPlayer)~=bar.interior
        or getElementDimension(localPlayer)~=bar.dimension or getElementData(resourceRoot,"pool:opponentPlaying:"..bar.id) then
        if isElement(idleCue) then destroyElement(idleCue) end
        idleCue,idlePed=nil,nil
        return
    end
    if ped~=idlePed then
        if not Pool.loadAnimations() or not loadModels() then return end
        idlePed,idlePhase,idleAt=ped,"idle",now+4500
        Pool.play(ped,"POOL_Idle_Stance",true)
        if not isElement(idleCue) then idleCue=prop(17) end
    elseif now>=idleAt then
        if idlePhase=="idle" then
            idlePhase,idleAt="chalk",now+Pool.duration("POOL_ChalkCue")
            Pool.play(ped,"POOL_ChalkCue")
        else
            idlePhase,idleAt="idle",now+8500
            Pool.play(ped,"POOL_Idle_Stance",true)
        end
    end
    holdCue(idleCue,ped)
end
local function sound(name,volume,px,py)
    local x,y,z=bar:world(px or 0,py or 0)
    local s=playSound3D("audio/"..name..".wav",x,y,z)
    if s then inRoom(s) setSoundVolume(s,math.min(1,volume)) end
end
local function waiting(g,now)
    local actor=g.actors[3-g.turn]
    if not isElement(actor) then return end
    if g.chalkAt and now>=g.chalkAt then
        if g.chalking then
            Pool.play(actor,"POOL_Idle_Stance",true)
            g.chalkAt,g.chalking=nil,false
        else
            Pool.play(actor,"POOL_ChalkCue")
            sound("chalk",.3)
            g.chalkAt,g.chalking=now+Pool.duration("POOL_ChalkCue"),true
        end
    end
    holdCue(g.objects[18],actor)
end
local function aimCamera(g)
    local c=g.board[1]
    if not c then return end
    local dx,dy=math.cos(g.angle),math.sin(g.angle)
    local x,y,z=bar:world(c[1],c[2])
    if g.overhead then
        -- Stay below the hanging lamp built into each room mesh.
        local cx,cy,cz=bar:world(0,-.002,bar.overheadHeight)
        setCameraMatrix(cx,cy,cz,bar.x,bar.y,bar.z,0,bar.overheadFov)
    else
        local cx,cy,cz=bar:world(c[1]-dx*1.46-dy*.98,c[2]-dy*1.46+dx*.98,bar.cueCameraHeight)
        setCameraMatrix(cx,cy,cz,x,y,z,0,68)
    end
end
local function aim(g)
    local c=g.board[1]
    local dx,dy=math.cos(g.angle),math.sin(g.angle)
    local pull=g.charging and math.min(1,(getTickCount()-g.charging)/1100) or 0
    if g.charging then ui:showProgressBarForPlayer(("Power %d%%"):format(math.floor(pull*100)),pull*100,1,"right") end
    local now=getTickCount()
    local ped=g.actors[g.turn]
    local x,y,z,base=bar:stance(g.board[1],g.angle)
    local heading=bar.yaw+math.deg(g.angle)-90
    local bearing=math.rad(heading+90)
    local acrossX,acrossY=-math.sin(bearing),math.cos(bearing)
    local cue=g.objects[17]
    if not g.shot and g.approach and now<g.approach.ends then
        local walk=g.approach
        local t=math.min(1,(now-walk.start)/(walk.ends-walk.start))
        -- Walk around the table at rail clearance, following the shorter arc.
        local dest=math.atan2(y-bar.y,x-bar.x)
        local arc=(dest-walk.angle+math.pi)%(2*math.pi)-math.pi
        local a=walk.angle+t*arc
        local radius=walk.radius+(math.sqrt((x-bar.x)^2+(y-bar.y)^2)-walk.radius)*t
        local px,py=bar.x+math.cos(a)*radius,bar.y+math.sin(a)*radius
        setElementPosition(ped,px,py,z,false)
        setElementRotation(ped,0,0,math.deg(a)+(arc<0 and 180 or 0),"default",true)
        animate(g,now-walk.start<Pool.duration("POOL_Walk_Start") and "POOL_Walk_Start" or "POOL_Walk",true)
        holdCue(cue,ped)
        aimCamera(g)
        return
    end
    g.approach=nil
    if base~=g.reach then g.reach,g.bridgeOffset=base,0 end
    local offset=g.bridgeOffset or 0
    if x~=g.stanceX or y~=g.stanceY or heading~=g.heading or offset~=g.appliedOffset then
        setElementPosition(ped,x+acrossX*offset,y+acrossY*offset,z,false)
        setElementRotation(ped,0,0,heading,"default",true)
        g.stanceX,g.stanceY,g.heading,g.appliedOffset=x,y,heading,offset
    end
    if g.placing then
        animate(g,"POOL_Place_White")
        holdCue(cue,ped)
        aimCamera(g)
        return
    end
    local clip=base..(g.shot and "_Shot" or "_Start")
    animate(g,clip)
    local progress=math.min(1,(now-g.animAt)/Pool.duration(clip))
    local side,forward,up,turn,pitch=Pool.cuePose(clip,progress,base)
    -- Fit the bridge hand to the line of the shot after the stance blends
    -- in. Different ped models have different shoulder and arm proportions.
    if not g.shot and progress>=1 then
        local hx,hy,hz=getPedBonePosition(ped,35)
        local bx,by,bz=bar:world(c[1],c[2])
        if hx then
            local error=(bx-hx)*acrossX+(by-hy)*acrossY
            if math.abs(error)>.004 then g.bridgeOffset=math.max(-.35,math.min(.35,offset+error)) end
            local reach=(bx-hx)*math.cos(bearing)+(by-hy)*math.sin(bearing)
            if reach>.12 then g.cueSlope=math.max(-.18,math.min(.18,(hz+.012-bz)/reach)) end
        end
    end
    local distance=.7766+bar.radius+.003+pull*.28-forward
    local slope=g.cueSlope or .04
    setElementAlpha(cue,255)
    setElementPosition(cue,bar:world(c[1]-distance*dx+side*dy,c[2]-distance*dy-side*dx,bar.radius+distance*slope+up))
    setElementRotation(cue,pitch-math.deg(math.atan(slope)),0,heading+turn)
    aimCamera(g)
end
listen("turn",function(id,turnId,turn,board,groups,hand,opening,msg)
    local g=game
    if not g or g.id~=id then return end
    g.turnId,g.turn,g.board,g.groups,g.hand=turnId,turn,board,groups,hand
    g.sim,g.charging,g.shot,g.pending,g.remoteFrame,g.display=nil,nil,nil,false,nil,nil
    g.anim,g.stanceX,g.reach,g.cueSlope=nil,nil,nil,nil
    g.placing=hand and g.seat==turn
    g.angle=g.seat==turn and math.atan2(-board[1][2],-board[1][1]) or 0
    local actor=g.actors[3-turn]
    if isElement(actor) then
        local x,y,z=bar:world(.95,bar.width+.521,bar.standingHeight)
        setElementPosition(actor,x,y,z,false)
        setElementRotation(actor,0,0,bar.yaw+math.deg(math.atan2(-1.12,-.95))-90,"default",true)
        Pool.play(actor,"POOL_Idle_Stance",true)
        g.chalkAt,g.chalking=getTickCount()+1300,false
    end
    drawBoard(g,board)
    local px,py=getElementPosition(g.actors[turn])
    g.approach={start=getTickCount(),ends=getTickCount()+1050,
        angle=math.atan2(py-bar.y,px-bar.x),radius=math.max(1.25,math.sqrt((px-bar.x)^2+(py-bar.y)^2))}
    local name=g.seat==turn and "Your turn" or (g.ai and "AI's turn" or "Opponent's turn")
    local group=groups[turn]==1 and "Spots" or (groups[turn]==2 and "Stripes" or "Open table")
    ui:showCaptionForPlayer((msg and msg.." " or "")..name.."  /  "..group,4500)
    ui:showTextBox(g.placing and "Ball in hand: arrows to place, Space to confirm."
        or (g.seat==turn and "Left/right: aim. Hold and release Space: shoot. V: view. Backspace: concede."
        or "Waiting for opponent. V: view. Backspace: concede."),0,false)
    if turn==2 and g.ai then
        local angle,power=bar:chooseShot(board,groups[2],opening)
        g.angle=angle
        send("aim",id,turnId,angle,board[1][1],board[1][2],false)
        setTimer(function()
            if game==g and g.turnId==turnId and not g.shot then send("strike",id,turnId,angle,power,board[1][1],board[1][2]) end
        end,2100,1)
    end
end)
listen("shot",function(id,shot,turn,board,angle,power)
    local g=game
    if not g or g.id~=id then return end
    g.shot,g.turn,g.board,g.angle=shot,turn,board,angle
    g.remoteFrame,g.charging,g.approach,g.display,g.anim=nil,nil,nil,nil,nil
    g.placing=false
    g.sim=bar:simulate(board,angle,power)
    g.startAt=getTickCount()+400
    g.seq,g.lastFrame,g.lastSound=0,0,0
    g.authority=g.seat==turn or g.ai~=nil
    g.sounded=false
    aim(g)
    ui:hideProgressBarForPlayer(1,"right")
end)
listen("aim",function(id,turnId,angle,x,y,placing)
    local g=game
    if not g or g.id~=id or g.turnId~=turnId or g.shot or g.turn==g.seat then return end
    if angle~=g.angle or x~=g.board[1][1] or y~=g.board[1][2] then g.approach=nil end
    g.angle,g.placing=angle,placing
    g.board[1]={x,y}
    drawBoard(g,g.board)
end)
listen("frame",function(id,shot,seq,board)
    local g=game
    if not g or g.id~=id or g.shot~=shot or seq<=g.seq then return end
    g.seq=seq
    g.remoteFrame={at=getTickCount(),from=g.display or g.board,to=board}
end)
local function interpolate(frame,now)
    local t=math.min(1,(now-frame.at)/67)
    local result={}
    for i=1,16 do
        local a,b=frame.from[i],frame.to[i]
        if a and b then result[i]={a[1]+(b[1]-a[1])*t,a[2]+(b[2]-a[2])*t}
        else result[i]=t<1 and a or b end
    end
    return result
end
addEventHandler("onClientPreRender",root,function(dt)
    if not game then bar=Pool.forPlayer(localPlayer) end
    ambient(getTickCount())
    local g=game
    if not g or not g.board then return end
    local now=getTickCount()
    waiting(g,now)
    if not g.shot then
        if g.turn==g.seat and not g.pending and not menu and not isChatBoxInputActive() and not isConsoleActive() then
            local h=(getKeyState("arrow_l") and 1 or 0)-(getKeyState("arrow_r") and 1 or 0)
            if h~=0 then g.approach=nil end
            if g.placing then
                local v=(getKeyState("arrow_u") and 1 or 0)-(getKeyState("arrow_d") and 1 or 0)
                local b=g.board[1]
                local dx,dy=math.cos(g.angle),math.sin(g.angle)
                local x,y=b[1]+(v*dx-h*dy)*dt*.00065,b[2]+(v*dy+h*dx)*dt*.00065
                if bar:canPlace(g.board,x,y) then g.board[1]={x,y} end
                drawBoard(g,g.board)
            else
                g.angle=(g.angle+h*dt*(getKeyState("lshift") and .00018 or .0014)+math.pi)%(2*math.pi)-math.pi
            end
        end
        if g.turn==g.seat and not g.ai and now-(g.sentAt or 0)>=100 then
            local b=g.board[1]
            if g.sentAngle~=g.angle or g.sentX~=b[1] or g.sentY~=b[2] or g.sentPlacing~=g.placing then
                g.sentAt,g.sentAngle,g.sentX,g.sentY,g.sentPlacing=now,g.angle,b[1],b[2],g.placing
                send("aim",g.id,g.turnId,g.angle,b[1],b[2],g.placing)
            end
        end
        aim(g)
        return
    end
    if now<g.startAt+1150 then aim(g) else holdCue(g.objects[17],g.actors[g.turn]) end
    if now<g.startAt then return end
    if not g.sounded then
        g.sounded=true
        sound("strike",.8,g.board[1][1],g.board[1][2])
    end
    local sim=g.sim
    if sim then
        local target=math.floor((now-g.startAt)/(Pool.step*1000))
        local hit,potted=0,#sim.pots
        local done=false
        for _=1,math.min(90,target-sim.ticks) do
            done=Pool.stepShot(sim)
            hit=math.max(hit,sim.impact)
            if done then break end
        end
        for index=potted+1,#sim.pots do
            local pocket=sim.pockets[index]
            sound("pocket"..(1+(sim.pots[index]-1)%3),.9,pocket[1],pocket[2])
        end
        if hit>.18 and now-g.lastSound>55 then
            sound(sim.cushion and "cushion" or "contact",math.min(.9,.2+hit*.24))
            g.lastSound=now
        end
        local board=Pool.positions(sim)
        if g.authority and not g.ai and now-g.lastFrame>=67 then
            g.lastFrame,g.seq=now,g.seq+1
            send("frame",g.id,g.shot,g.seq,board)
        end
        if g.authority or not g.remoteFrame then g.display=board drawBoard(g,board) end
        if done then g.sim=nil send("settled",g.id,g.shot,board,sim.first,sim.rail,sim.pots) end
    end
    if not g.authority and g.remoteFrame then
        g.display=interpolate(g.remoteFrame,now)
        drawBoard(g,g.display)
    end
end)
local function reportHouseVisibility()
    local interior,dimension=getElementInterior(localPlayer),getElementDimension(localPlayer)
    for _,site in ipairs(Pool.bars) do
        if site.interior==interior and site.dimension==dimension then
            local ped=getElementData(resourceRoot,"pool:opponent:"..site.id)
            if isElement(ped) and getElementData(ped,"pool:closed") then
                local visible=false
                if isElementStreamedIn(ped) and isElementOnScreen(ped) then
                    local x,y,z=getCameraMatrix()
                    for _,bone in ipairs({8,3,1}) do
                        local px,py,pz=getPedBonePosition(ped,bone)
                        if px and isLineOfSightClear(x,y,z,px,py,pz,true,true,false,true,false,false,false,ped) then
                            visible=true
                            break
                        end
                    end
                end
                send("houseVisible",ped,visible)
            end
        end
    end
end
setTimer(reportHouseVisibility,400,0)
local function updateReceiver()
    local room=Pool.forPlayer(localPlayer)
    room=room and (room.venue or room)
    if room and not room.jukebox then room=nil end
    if isPedDead(localPlayer) or isPedInVehicle(localPlayer) then room=nil end
    if receiver~=room then
        if receiver then exports.radio:stopRadioReceiver() end
        receiver,station,stationFailed=room,nil,false
    end
    if not room then return end
    local id=getElementData(resourceRoot,"pool:station:"..room.id)
    if type(id)~="number" then id=room.station end
    if id~=station then
        local speaker=room.jukebox
        local tuned=exports.radio:tuneRadioReceiver(id,speaker[1],speaker[2],speaker[3],room.interior,room.dimension,station~=nil)
        station,stationFailed=id,not tuned
        if not tuned then notice("The jukebox could not play this station.") end
    end
end
addEventHandler("radio:receiverUnavailable",resourceRoot,function()
    stationFailed=true
    notice("This station is unavailable. Choose another at the jukebox.")
end,false)
local function tune(room)
    local choices=exports.radio:getRadioStations()
    local labels,selected={},1
    for i,entry in ipairs(choices) do
        labels[i]=entry.name
        if entry.id==station then selected=i end
    end
    choose("Jukebox",labels,function(row)
        if room:nearJukebox(localPlayer) then
            if stationFailed and choices[row].id==station then station=nil end
            triggerServerEvent("pool:tune",resourceRoot,room.id,choices[row].id)
        end
    end)
    radioMenu=menu and room
    if menu then ui:setMenuSelectedItem(menu,selected,false) end
end
local function open(_,explicit)
    local room=Pool.forPlayer(localPlayer)
    if not room or game or menu or ui:isMenuVisible() or isChatBoxInputActive() or isConsoleActive()
        or isPedInVehicle(localPlayer) or isPedDead(localPlayer) or isElementFrozen(localPlayer) then return end
    bar=room
    if not explicit and room:nearJukebox(localPlayer) then tune(room.venue or room)
    elseif room:near(localPlayer) then send("options") end
end
addCommandHandler("pool",function() open(nil,true) end)
addCommandHandler("barinteract",function() open() end)
bindKey("e","down","barinteract")
setTimer(function()
    updateReceiver()
    if not game then bar=Pool.forPlayer(localPlayer) end
    if menu and not game then
        if radioMenu and not radioMenu:nearJukebox(localPlayer) then closeMenu()
        elseif not radioMenu and (not bar or not bar:near(localPlayer)) then closeMenu() end
    end
    local show
    if bar and not game and not menu and not ui:isMenuVisible() and not isPedInVehicle(localPlayer)
        and not isPedDead(localPlayer) then
        if bar:nearJukebox(localPlayer) then show="Press E to tune the jukebox."
        elseif bar:near(localPlayer) then
            local opponent=getElementData(resourceRoot,"pool:opponent:"..bar.id)
            show=isElement(opponent) and not getElementData(opponent,"pool:closed") and not isPedDead(opponent) and "Press E to play pool." or "The pool table is closed."
        end
    end
    if show~=prompt then
        if show then ui:showTextBox(show,0,false)
        elseif prompt and not game then ui:showTextBox(false) end
        prompt=show
    end
end,250,0)
addEventHandler("onClientElementInteriorChange",localPlayer,updateReceiver)
addEventHandler("onClientElementDimensionChange",localPlayer,updateReceiver)
addEventHandler("onClientKey",root,function(key,down)
    local g=game
    if not g or not g.board or menu or isChatBoxInputActive() or isConsoleActive() then return end
    if down and (key=="arrow_l" or key=="arrow_r") and g.seat==g.turn and not g.placing and not g.shot and not g.pending then
        local step=getKeyState("lshift") and .002 or .015
        g.angle=(g.angle+(key=="arrow_l" and step or -step)+math.pi)%(2*math.pi)-math.pi
        g.approach=nil
        aim(g)
    elseif key=="backspace" and down then
        choose("Concede rack?",{"Keep playing","Concede"},function(i) if i==2 then send("leave",g.id) end end)
    elseif key=="v" and down then g.overhead=not g.overhead aimCamera(g)
    elseif key=="space" and g.turn==g.seat and not g.shot and not g.pending then
        cancelEvent()
        if down and g.placing then
            g.placing=false
            ui:showTextBox("Left/right: aim. Hold and release Space: shoot. V: view.",0,false)
        elseif down then g.charging=getTickCount()
        elseif g.charging then
            local power=math.min(1,(getTickCount()-g.charging)/1100)
            g.charging,g.pending=nil,true
            ui:hideProgressBarForPlayer(1,"right")
            send("strike",g.id,g.turnId,g.angle,power,g.board[1][1],g.board[1][2])
        end
    end
end)
addEventHandler("onClientPlayerDamage",localPlayer,function(_,weapon)
    if game and weapon==54 and bar and bar:near(localPlayer) then cancelEvent() end
end)
addEventHandler("onClientResourceStop",resourceRoot,function()
    if receiver then exports.radio:stopRadioReceiver() end
    clean()
    if isElement(idleCue) then destroyElement(idleCue) end
    freeModels()
end)

