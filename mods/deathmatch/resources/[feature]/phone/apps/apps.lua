PhoneApps = {menu = {}}
local apps = {}
local active, state, lastTick

function PhoneApps.get(id) return apps[id] end

function PhoneApps.register(id, label, handlers)
    assert(type(id) == "string" and not apps[id], "Duplicate or invalid phone app ID")
    assert(type(label) == "string" and type(handlers.open) == "function"
        and type(handlers.input) == "function" and type(handlers.draw) == "function", "Invalid phone app")
    apps[id] = handlers
    PhoneApps.menu[#PhoneApps.menu + 1] = {label = label, app = id}
end

function PhoneApps.close()
    if active and active.close then active.close(state) end
    active, state, lastTick = nil, nil, nil
end

function PhoneApps.open(id, snapshot)
    PhoneApps.close()
    active = assert(apps[id])
    state = snapshot or active.open()
    lastTick = getTickCount()
end

function PhoneApps.setState(snapshot) state = snapshot end

function PhoneApps.input(key)
    return active and active.input(state, key)
end

function PhoneApps.draw(screen)
    local now = getTickCount()
    if active.update and not active.score then active.update(state, math.max(0, math.min(250, now - lastTick))) end
    lastTick = now
    return active.draw(state, screen)
end
