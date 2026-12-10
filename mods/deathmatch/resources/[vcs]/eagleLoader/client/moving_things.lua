-- Play rigid heading tracks stored after the RenderWare clump. GTA's atomic
-- map loader reads the clump but does not start a skeletal animation on it.
local moving = {}
local tracks = setmetatable({}, {__mode = "k"})

local function uint32(data, pos)
    local a, b, c, d = data:byte(pos, pos + 3)
    return a + 256*b + 65536*c + 16777216*d
end

local function float32(data, pos)
    local bits = uint32(data, pos)
    local exponent = math.floor(bits / 8388608) % 256
    local fraction = bits % 8388608
    local sign = bits >= 2147483648 and -1 or 1
    if exponent == 0 then return sign * fraction * 2^-149 end
    if exponent == 255 then return 0/0 end
    return sign * (1 + fraction / 8388608) * 2^(exponent - 127)
end

local function readHeadingTrack(data)
    local pos = 1
    while data and pos + 11 <= #data do
        local kind, size = uint32(data, pos), uint32(data, pos + 4)
        pos = pos + 12
        if pos + size - 1 > #data then return end
        if kind == 27 then
            if size < 20 or uint32(data, pos) ~= 0x100 or uint32(data, pos + 4) ~= 1 then return end
            local count, duration = uint32(data, pos + 8), float32(data, pos + 16)
            if count < 2 or size ~= 20 + count*36 or not (duration > 0) then return end
            local track = {duration = duration}
            for i = 1, count do
                local key = pos + 20 + (i-1)*36
                local time = float32(data, key)
                local z, w = float32(data, key+12), float32(data, key+16)
                if not (time >= 0 and time <= duration and math.abs(z*z + w*w - 1) < 0.001)
                    or (i == 1 and time ~= 0) or (i > 1 and time <= track[i-1].time) then return end
                local angle = math.deg(2 * math.atan2(z, w))
                if i > 1 then
                    local previous = track[i-1].angle
                    angle = previous + (angle - previous + 180) % 360 - 180
                end
                track[i] = {time = time, angle = angle}
            end
            if track[count].time == duration then return track end
            return
        end
        if kind ~= 16 and kind ~= 43 then return end
        pos = pos + size
    end
end

local function loadTrack(resourceName, definition)
    local name = definition.dff or definition.id
    local image, _, index = getIMGAsset(name, "dff", resourceName)
    if image then return readHeadingTrack(engineImageGetFile(image, index)) end
    local file = fileOpen((":%s/zones/%s/dff/%s.dff"):format(resourceName, definition.zone, name), true)
    if not file then return end
    local data = fileRead(file, fileGetSize(file))
    fileClose(file)
    return readHeadingTrack(data)
end

function registerMovingThing(element, resourceName, definition, x, y, z)
    if tracks[definition] == nil then
        tracks[definition] = loadTrack(resourceName, definition) or false
        if not tracks[definition] then
            outputDebugString("Eagle: missing or invalid heading track for " .. definition.id, 2)
        end
    end
    if tracks[definition] then
        local track = tracks[definition]
        local phase, drift = 0, 0
        if definition.accumulateHeading == "true" then
            local px, py = getElementPosition(element)
            phase = (math.floor(px) + math.floor(py)) % 16 * track.duration / 16
            drift = track[#track].angle - track[1].angle
        end
        moving[element] = {track = track, x = x, y = y, z = z, phase = phase, drift = drift}
    end
end

addEventHandler("onClientElementDestroy", root, function() moving[source] = nil end)
addEventHandler("onClientPreRender", root, function()
    local seconds = getTickCount() / 1000
    for element, placement in pairs(moving) do
        if isElementStreamedIn(element) then
            local track = placement.track
            local elapsed = seconds + placement.phase
            local time = elapsed % track.duration
            for i = 2, #track do
                local a, b = track[i-1], track[i]
                if time < b.time then
                    local angle = a.angle + (b.angle-a.angle) * (time-a.time) / (b.time-a.time)
                    local heading = placement.z + angle + math.floor(elapsed / track.duration) * placement.drift
                    setElementRotation(element, placement.x, placement.y, heading % 360, "ZXY")
                    break
                end
            end
        end
    end
end)
