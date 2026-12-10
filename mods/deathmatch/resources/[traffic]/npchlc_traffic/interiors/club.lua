-- Clip lengths are in native 30 Hz frames. The SCM uses wait states 32 and 29.
local dance = {
    bank = "strip", names = {"strip_A","strip_B","strip_C","strip_D","strip_E","strip_F","strip_G"},
    lengths = {62,30,29,57,100,31,68}, once = {[5]=true,[7]=true}
}
local cheer = {
    bank = "riot", names = {"RIOT_ANGRY","RIOT_ANGRY_B","RIOT_CHANT","RIOT_PUNCHES","RIOT_shout","RIOT_challenge","RIOT_FUKU"},
    lengths = {20,19,23,73,58,70,34}, once = {[6]=true,[7]=true}
}
-- Source civilian types are matched by their VCS model name or closest role.
local floorCast = {91,42,20,42,91,44,54,60,42,20,42,60,44,54,20,54,60,42,20,42,44,60,20,60,42}
local malibu = {music="Malibu.mp3", speaker={471.5617,-70.9095,12.79447}, cast={
    {13,474.0,-72.14,9.5,310,dance}, {68,473.2,-70.90,9.5,310,dance},
    {101,472.4,-69.65,9.5,310,dance}, {11,471.6,-68.40,9.5,310,dance}, {8,470.8,-67.15,9.5,310,dance},
    -- SHIT_23524 also keeps four bouncers and a woman at the bar in free roam.
    {49,487.8,-77.3,10.446,55}, {49,490.9,-74.4,10.446,55},
    {49,463.2,-58.16,10.446,250}, {49,465.5,-51.7,14.666,134}, {42,465.25,-54.66,10.446,50}
}}
local pole = {music="Strip.mp3", speaker={82.4084,-1458.7494,13.4882}, cast={
    {19,89.8,-1456.2,9.4,287}, {74,89.15,-1461.3,9.6,48.7},
    {50,79.67,-1461.34,10.6,168,dance}, {59,79.5,-1463.1,9.6,5,cheer},
    {63,87.3,-1462.85,9.6,117}, {64,86.06,-1463.6,10.4,295,dance},
    {102,79.0,-1466.31,9.6,58}, {101,77.46,-1466.06,9.6,265},
    {66,78.07,-1465.7,10.4,168,dance}, {54,81.35,-1459.9,9.6,5,cheer},
    {67,83.4,-1458.9,9.6,60,cheer}, {60,81.45,-1457.44,10.6,210,dance},
    {42,88.6,-1450.0,9.6,325}, {29,91.44,-1455.3,9.6,128}
}}
ClubPopulation = {rooms = {[4005]=pole, [4017]=malibu}}
function ClubPopulation.randomSequence(seed)
    return function()
        seed = seed * 48271 % 2147483647
        return seed / 2147483647
    end
end

local random = ClubPopulation.randomSequence(198601)
local cast = {}
for _, skin in ipairs(floorCast) do
    local x, y, clear
    repeat
        x, y = 474 + random() * 7, -69 + random() * 8
        clear = true
        for _, other in ipairs(cast) do
            if (x-other[2])^2 + (y-other[3])^2 < 0.85^2 then
                clear = false
                break
            end
        end
    until clear
    cast[#cast+1] = {skin, x, y, 9, random() * 360, dance}
end
for _, def in ipairs(malibu.cast) do cast[#cast+1] = def end
malibu.cast = cast
