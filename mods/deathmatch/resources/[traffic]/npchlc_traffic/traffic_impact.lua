-- Complete the native response along the contact normal, preserving tangential motion.
function applyVehicleCollision(vehicle, collider, x, y, nx, ny, nz, vx, vy, vz, before, approach)
    local target, other = getVehicleHandling(vehicle), getVehicleHandling(collider)
    local closing = math.max(0, approach - before)
    local normal = vx*nx + vy*ny + vz*nz
    local transfer = math.min(1.5, 1.35 * closing * other.mass / (target.mass + other.mass))
    local missing = closing > 0 and math.min(1.5, math.max(0, before + transfer - normal)) or 0
    if missing <= 0.00001 then return end
    setElementVelocity(vehicle, vx + nx*missing, vy + ny*missing, vz + nz*missing)
    local cx, cy = getElementPosition(vehicle)
    local torque = ((x-cx)*ny - (y-cy)*nx) * target.mass / math.max(target.mass, target.turnMass)
    local wx, wy, wz = getElementAngularVelocity(vehicle)
    setElementAngularVelocity(vehicle, wx, wy, wz + math.max(-0.12, math.min(0.12, torque*missing)))
end
