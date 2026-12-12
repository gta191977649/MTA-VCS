-- WebM stores Duration in Segment Info, in ticks of TimestampScale nanoseconds.
local function vint(data,pos,strip)
    local first=data:byte(pos)
    if not first or first==0 then return end
    local mask,width=128,1
    while first<mask do mask,width=mask/2,width+1 end
    if pos+width-1>#data then return end
    local value=strip and first-mask or first
    for i=pos+1,pos+width-1 do value=value*256+data:byte(i) end
    return value,pos+width
end

local function findElement(data,pos,limit,wanted)
    while pos<=limit do
        local id,n=vint(data,pos,false)
        if not n then return end
        local size,body=vint(data,n,true)
        if not body then return end
        if id==wanted then return body,size end
        pos=body+size
    end
end

local function unsigned(data,pos,size)
    local value=0
    for i=pos,pos+size-1 do value=value*256+data:byte(i) end
    return value
end

function ReadCinemaDuration(data)
    local segment=findElement(data,1,#data,0x18538067)
    if not segment then return end
    local info,size=findElement(data,segment,#data,0x1549A966)
    if not info or info+size-1>#data then return end
    local limit=info+size-1
    local pos,length=findElement(data,info,limit,0x4489)
    if not pos or (length~=4 and length~=8) or pos+length-1>limit then return end
    local high=unsigned(data,pos,4)
    local mantissaBits=length==8 and 20 or 23
    local exponent=math.floor(high/2^mantissaBits)
    local fraction=(high%2^mantissaBits)/2^mantissaBits
    if length==8 then fraction=fraction+unsigned(data,pos+4,4)/2^52 end
    local bias=length==8 and 1023 or 127
    if exponent<=0 or exponent>=2*bias+1 then return end
    local scalePos,scaleSize=findElement(data,info,limit,0x2AD7B1)
    local scale=1000000
    if scalePos then
        if scaleSize>8 or scalePos+scaleSize-1>limit then return end
        scale=unsigned(data,scalePos,scaleSize)
    end
    local seconds=(1+fraction)*2^(exponent-bias)*scale/1000000000
    if seconds>0 and seconds<86400 then return seconds end
end

local function readCache(path)
    if not fileExists(path) then return {} end
    local f=fileOpen(path,true)
    if not f then return {} end
    local data=fromJSON(fileRead(f,fileGetSize(f)))
    fileClose(f)
    return type(data)=="table" and data or {}
end

function LoadCinemaDurations(ready)
    local shipped=readCache("durations.json")
    local cached=readCache("@durations.json")
    local changed=false
    local sources={CinemaProgram.intro,unpack(CinemaProgram.catalog)}
    local pending=#sources
    local function probe(source)
        local function retry()
            outputDebugString("cinema: could not read WebM duration for "..source.file..", retrying in 30s",2)
            setTimer(function() probe(source) end,30000,1)
        end
        local url=CinemaProgram.baseURL..source.file
        local function measured(data,response)
            local seconds=response.success and ReadCinemaDuration(data)
            if seconds then
                if cached[url]~=seconds then cached[url],changed=seconds,true end
            else
                seconds=tonumber(cached[url]) or tonumber(shipped[url])
                if not seconds or seconds<=0 or seconds>=86400 then retry() return end
                outputDebugString("cinema: using last measured duration for "..source.file,3)
            end
            source.seconds=seconds
            pending=pending-1
            if pending==0 then
                if changed then
                    local f=fileCreate("@durations.json")
                    if f then fileWrite(f,toJSON(cached,true)) fileClose(f) end
                end
                ready()
            end
        end
        local request=fetchRemote(url,{
            queueName="cinema-metadata",connectionAttempts=2,connectTimeout=8000,
            headers={Range="bytes=0-65535",["Accept-Encoding"]="identity",["User-Agent"]="MTA Cinema/1.0"}
        },measured)
        if not request then measured("",{success=false}) end
    end
    for _,source in ipairs(sources) do probe(source) end
end
