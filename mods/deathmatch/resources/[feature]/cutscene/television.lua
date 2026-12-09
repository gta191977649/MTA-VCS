MovieTheater = {x = 261.4172, y = -172.9441, z = 28.9532, interior = 27}

function MovieTheater.inRange(player)
    if not isElement(player) or getElementInterior(player) ~= MovieTheater.interior
        or isPedInVehicle(player) or isPedDead(player) then return false end
    local x, y, z = getElementPosition(player)
    return (x-MovieTheater.x)^2 + (y-MovieTheater.y)^2 + (z-MovieTheater.z)^2 <= 1.6^2
end
