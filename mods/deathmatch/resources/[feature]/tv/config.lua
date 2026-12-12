function Television.Register(id,set)
    assert(not Television.sets[id] and #set.places>0 and set.screen.width>0,id)
    set.id=id
    set.radius=set.radius or 1.6
    set.range=set.range or 9
    set.channels=set.channels or {}
    if #set.channels==0 then
        for i in ipairs(Television.channels) do set.channels[i]=i end
    end
    for _,index in ipairs(set.channels) do assert(Television.channels[index],id) end
    for _,place in ipairs(set.places) do
        local p,c=place.position,set.screen.center
        place.heading=place.heading or math.deg(math.atan2(p[1]-c[1],c[2]-p[2]))%360
    end
    Television.sets[id]=set
end

function Television.Distance(player,point)
    local x,y,z=getElementPosition(player)
    return getDistanceBetweenPoints3D(x,y,z,unpack(point))
end

function Television.InRange(player,set)
    return getElementInterior(player)==set.interior
        and (not set.dimension or getElementDimension(player)==set.dimension)
        and not isPedDead(player) and not isPedInVehicle(player)
        and not getElementData(player,"house:presentation")
        and Television.Distance(player,set.interaction)<=set.radius
end
