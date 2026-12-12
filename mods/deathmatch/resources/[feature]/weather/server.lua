-- CWeather::Init, SLUS_215.90 003E3638.
local old, target, forced, index = 4, 4, nil, 0
local hurricaneEnabled = true
local saved, lastHour, lastSnapshot
local phase, rain, revision = 0, 0, 0


local listeners={}
local function snapshot(player)
    revision = revision + 1
    local function send(p)
        triggerClientEvent(p,"weather:state",resourceRoot,revision,old,target,phase,3600000,rain)
    end
    if player then send(player) else for p in pairs(listeners) do send(p) end end
end

local function rainLevel(now)
    if target ~= 2 and target ~= 5 then return 0 end
    local pulse = math.floor(now / 16384) % 2
    if old == 2 or old == 5 then return pulse * 0.33 end
    if phase < 0.4 then return 0.5 end
    return 0.25 + pulse * 0.25
end

local function sequence(hour)
    local id=WeatherTypes[hour % #WeatherTypes + 1]
    return id==5 and not hurricaneEnabled and 2 or id
end

local function update()
    local now=exports.datetime:getTimestamp()
    local date=exports.datetime:getDateTime(now)
    local seconds=date.minute*60+date.second+now%1
    local hour=math.floor((now-seconds)/3600)
    phase=seconds/3600
    local changed=hour~=lastHour
    if changed then
        old=lastHour and hour==lastHour+1 and target or sequence(hour-1)
        target=forced or sequence(hour)
        index=hour % #WeatherTypes
        lastHour=hour
    end
    local previousRain=rain
    rain=rainLevel(now*1000)
    if changed or previousRain~=rain or not lastSnapshot or math.abs(now-lastSnapshot)>=30 then
        lastSnapshot=now
        snapshot()
    end
end

local function valid(id)
    return type(id) == "number" and id >= 0 and id <= 7 and id == math.floor(id)
end

function ForceWeather(id)
    if not valid(id) then return false end
    update()
    forced = id
    return true
end

function ForceWeatherNow(id)
    if not ForceWeather(id) then return false end
    old, target = id, id
    rain = rainLevel(exports.datetime:getTimestamp()*1000)
    snapshot()
    return true
end

function ReleaseWeather()
    update()
    forced = nil
    return true
end

function SetHurricaneEnabled(enabled)
    if type(enabled) ~= "boolean" then return false end
    update()
    hurricaneEnabled = enabled
    return true
end

function StoreWeather()
    update()
    saved = {old, target, lastHour, forced}
    return true
end

function RestoreWeather()
    if not saved then return false end
    update()
    forced=saved[4]
    if saved[3]==lastHour then old,target=saved[1],saved[2]
    else old,target=sequence(lastHour-1),forced or sequence(lastHour) end
    rain=rainLevel(exports.datetime:getTimestamp()*1000)
    snapshot()
    return true
end

function GetWeatherState()
    update()
    return old, target, phase, index, forced, rain
end

addEvent("weather:requestState", true)
addEventHandler("weather:requestState", resourceRoot, function()
    if client and source == resourceRoot then
        update()
        listeners[client]=true
        snapshot(client)
    end
end, false)

addEventHandler("onPlayerQuit",root,function() listeners[source]=nil end)

addEventHandler("onResourceStart", resourceRoot, function()
    update()
    setTimer(update, 500, 0)
end)
