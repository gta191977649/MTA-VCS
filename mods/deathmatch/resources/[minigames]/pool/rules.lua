-- POOL2_21376 through POOL2_22766: first hit, cue scratch, opponent's
-- colour, black ball, then the no-cushion foul. Colours stay open on the break.
function Pool.adjudicate(board,group,opening,first,rail,pots)
    local counts={0,0}
    local scratch,black=false,false
    for _,i in ipairs(pots) do
        if i==1 then scratch=true elseif i==9 then black=true
        else local g=Pool.group(i) counts[g]=counts[g]+1 end
    end
    local foul
    if first==0 then foul="No ball hit."
    elseif not Pool.target(board,group,first) then foul="Wrong first ball." end
    if scratch then foul="Cue ball scratched."
    elseif group~=0 and counts[3-group]>0 then foul="Opponent's ball pocketed." end
    if black then
        -- POOL2_24221 awards a black on the opening break to the breaker.
        local win=opening or (not foul and Pool.target(board,group,9))
        return {winner=win and 1 or 2,message=win and "Eight ball pocketed." or "Illegal eight ball."}
    end
    if not foul and #pots==0 and not rail then foul="No cushion after contact." end
    if not foul and not opening and group==0 and counts[1]~=counts[2] then
        group=counts[1]>counts[2] and 1 or 2
    end
    return {group=group,hand=foul~=nil,keep=not foul and #pots>0,message=foul}
end
