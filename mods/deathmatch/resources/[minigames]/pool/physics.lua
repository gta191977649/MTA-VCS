-- A shot always starts from the server's last committed layout. Both peers
-- advance exactly one fixed step at a time, including on low frame rates.
function Pool:simulate(board,angle,power)
    local s={bar=self,balls={},first=0,rail=false,pots={},pockets={},ticks=0}
    for i=1,16 do
        local b=board[i]
        s.balls[i]=b and {b[1],b[2],0,0} or false
    end
    local speed=.28+power*3.8
    s.balls[1][3],s.balls[1][4]=math.cos(angle)*speed,math.sin(angle)*speed
    return s
end
function Pool.positions(s)
    local board={}
    for i=1,16 do
        local b=s.balls[i]
        board[i]=b and {b[1],b[2]} or false
    end
    return board
end
local function rebound(s,b,axis,limit)
    local v=axis+2
    if math.abs(b[axis])<=limit then return end
    local sign=b[axis]>0 and 1 or -1
    b[axis]=sign*limit
    if b[v]*sign>0 then
        b[v]=-b[v]*.82
        if s.first~=0 then s.rail=true end
        s.cushion=true
        s.impact=math.max(s.impact,math.abs(b[v]))
    end
end
function Pool.stepShot(s)
    local dt,r=Pool.step,s.bar.radius
    s.ticks=s.ticks+1
    s.impact=0
    s.cushion=false
    for i=1,16 do
        local b=s.balls[i]
        if b then
            b[1],b[2]=b[1]+b[3]*dt,b[2]+b[4]*dt
            local x,y=math.abs(b[1]),math.abs(b[2])
            if (y>s.bar.width-r and (x<s.bar.sideMouth-r*.7 or x>s.bar.length-s.bar.cornerX+r*.5))
                or (x>s.bar.length-r and y>s.bar.width-s.bar.cornerY+r*.5) then
                s.pots[#s.pots+1]=i
                local px=x<s.bar.sideMouth and 0 or (b[1]<0 and -s.bar.length or s.bar.length)
                s.pockets[#s.pots]={px,b[2]<0 and -s.bar.width or s.bar.width}
                s.balls[i]=false
            else
                rebound(s,b,1,s.bar.length-r)
                rebound(s,b,2,s.bar.width-r)
            end
        end
    end
    for i=1,15 do
        local a=s.balls[i]
        if a then
            for j=i+1,16 do
                local b=s.balls[j]
                if b then
                    local dx,dy=b[1]-a[1],b[2]-a[2]
                    local d=math.sqrt(dx*dx+dy*dy)
                    if d<2*r then
                        local nx,ny=1,0
                        if d>1e-8 then nx,ny=dx/d,dy/d end
                        local shift=(2*r-d)*.5
                        a[1],a[2]=a[1]-shift*nx,a[2]-shift*ny
                        b[1],b[2]=b[1]+shift*nx,b[2]+shift*ny
                        local impulse=((a[3]-b[3])*nx+(a[4]-b[4])*ny)*.97
                        if impulse>0 then
                            if i==1 and s.first==0 then s.first=j end
                            a[3],a[4]=a[3]-impulse*nx,a[4]-impulse*ny
                            b[3],b[4]=b[3]+impulse*nx,b[4]+impulse*ny
                            s.impact=math.max(s.impact,impulse)
                        end
                    end
                end
            end
        end
    end
    local moving=false
    for i=1,16 do
        local b=s.balls[i]
        if b then
            local speed=math.sqrt(b[3]^2+b[4]^2)
            if speed<.012 then b[3],b[4]=0,0
            else
                local decay=math.max(0,1-.43*dt/speed)
                b[3],b[4]=b[3]*decay,b[4]*decay
                moving=true
            end
        end
    end
    return not moving
end
local function clearLine(board,x,y,tx,ty,skip,diameter)
    local dx,dy=tx-x,ty-y
    local dd=dx*dx+dy*dy
    if dd<1e-8 then return false end
    for i=2,16 do
        local b=board[i]
        if b and i~=skip then
            local t=math.max(0,math.min(1,((b[1]-x)*dx+(b[2]-y)*dy)/dd))
            if (b[1]-x-t*dx)^2+(b[2]-y-t*dy)^2<diameter^2 then return false end
        end
    end
    return true
end
function Pool:chooseShot(board,group,opening)
    if opening then return 0,.98 end
    local cue=board[1]
    local diameter=2*self.radius
    local best,angle,power=math.huge,0,.5
    for i=2,16 do
        local b=board[i]
        if Pool.target(board,group,i) then
            local dx,dy=b[1]-cue[1],b[2]-cue[2]
            local distance=math.sqrt(dx*dx+dy*dy)
            local score=10+distance+(clearLine(board,cue[1],cue[2],b[1],b[2],i,diameter) and 0 or 5)
            if score<best then best,angle,power=score,math.atan2(dy,dx),.52 end
            for px=-1,1 do
                for py=-1,1,2 do
                    local tx,ty=px*self.length,py*self.width
                    local ux,uy=tx-b[1],ty-b[2]
                    local path=math.sqrt(ux*ux+uy*uy)
                    ux,uy=ux/path,uy/path
                    local gx,gy=b[1]-diameter*ux,b[2]-diameter*uy
                    dx,dy=gx-cue[1],gy-cue[2]
                    distance=math.sqrt(dx*dx+dy*dy)
                    local cosine=(dx*ux+dy*uy)/math.max(.001,distance)
                    score=distance+path+2*(1-cosine)
                    if score<best and cosine>.25 and clearLine(board,cue[1],cue[2],gx,gy,i,diameter)
                        and clearLine(board,b[1],b[2],tx,ty,i,diameter) then
                        best,angle,power=score,math.atan2(dy,dx),math.min(.95,(.24+.15*(distance+path))/cosine)
                    end
                end
            end
        end
    end
    return angle+(math.random()-.5)*.02,power
end
