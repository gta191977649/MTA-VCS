Television = {
    baseURL="https://file-mtasa.okamei.net/tv/",
    sets={},
    channels={
        {name="CNT", clips={{"cnt.webm",3103.89},{"cnt_ep1.webm",963.46},{"cnt_ep2.webm",703.37}}},
        {name="Weazel", clips={{"weazel.webm",2572.78},{"weazel_ep1.webm",724.09},{"weazel_ep2.webm",613.94}}}
    }
}
for _,channel in ipairs(Television.channels) do
    channel.duration=0
    for _,clip in ipairs(channel.clips) do
        assert(clip[2]>0)
        channel.duration=channel.duration+clip[2]
    end
end

function Television.GetProgramme(channel,now)
    local offset=now%channel.duration
    for _,clip in ipairs(channel.clips) do
        if offset<clip[2] then return clip[1],offset end
        offset=offset-clip[2]
    end
    return channel.clips[1][1],0
end
