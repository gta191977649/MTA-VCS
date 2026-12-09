-- The venue owns the station. Every listener uses the shared radio receiver
-- and the same saved selection, including players arriving after a retune.
local db=dbConnect("sqlite","@jukebox.db")
if db then
    dbExec(db,"CREATE TABLE IF NOT EXISTS jukebox (bar TEXT PRIMARY KEY, station INTEGER NOT NULL)")
    local rows=dbPoll(dbQuery(db,"SELECT bar,station FROM jukebox"),-1) or {}
    for _,row in ipairs(rows) do
        if exports.radio:isRadioStation(row.station) then
            setElementData(resourceRoot,"pool:station:"..row.bar,row.station,"broadcast","deny")
        end
    end
end
addEvent("pool:tune",true)
addEventHandler("pool:tune",resourceRoot,function(id,station)
    if not client or source~=resourceRoot then return end
    local bar=Pool.forPlayer(client)
    bar=bar and (bar.venue or bar)
    if not bar or bar.id~=id or not bar:nearJukebox(client) or isPedDead(client)
        or isPedInVehicle(client) or isElementFrozen(client) or not exports.radio:isRadioStation(station) then return end
    if not db or not dbPoll(dbQuery(db,"INSERT OR REPLACE INTO jukebox (bar,station) VALUES (?,?)",bar.id,station),-1) then
        return triggerClientEvent(client,"pool:notice",resourceRoot,"The jukebox setting could not be saved.")
    end
    setElementData(resourceRoot,"pool:station:"..bar.id,station,"broadcast","deny")
end,false)
