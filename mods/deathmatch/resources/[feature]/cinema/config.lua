-- Source IDs are shared. Each venue owns its ordered selection. Paths are relative to the media host.
CinemaProgram = {
    baseURL = "https://file-mtasa.okamei.net/cinema/",
    intermissionSeconds = 180,
    intro = {file="info.webm"},
    catalog = {
        {id="meltdown", title="Meltdown", file="meltdown.webm"},
        {id="princess_robot_bubblegum", title="Princess Robot Bubblegum", file="princess_robot_bubblegum.webm"},
        {id="republican_space_rangers", title="Republican Space Rangers", file="republican_space_rangers.webm"},
        {id="living_in_liberty", title="Living in Liberty", file="living_in_liberty.webm"},
        {id="ed_city", title="The Ed City", file="ed_city.webm"},
        {id="the_loneliest_robot_in_great_britain", title="The Loneliest Robot in Great Britain", file="the_loneliest_robot_in_great_britain.webm"},
        {id="impotent_rage", title="Impotent Rage", file="impotent_rage.webm"}
    },
    venues = {
        vice = {
            name="Vice Theater",
            availableFilms={"living_in_liberty","ed_city","meltdown"},
            halls={{id="main",name="Main auditorium"}}
        },
        miata = {
            name="MIATA Theater",
            availableFilms={
                "princess_robot_bubblegum","republican_space_rangers",
                "the_loneliest_robot_in_great_britain","impotent_rage"
            },
            halls={
                {id="one",name="Screen 1"},
                {id="two",name="Screen 2"},
                {id="three",name="Screen 3"}
            }
        }
    }
}

local films={}
CinemaProgram.films=films
for _,film in ipairs(CinemaProgram.catalog) do
    assert(not films[film.id],"Duplicate cinema film ID: "..film.id)
    films[film.id]=film
end

local function checkFilms(list,where,allowed)
    assert(type(list)=="table" and #list>0,"Empty cinema playlist: "..where)
    local seen={}
    for _,id in ipairs(list) do
        assert(films[id],"Unknown film in "..where..": "..tostring(id))
        assert(not allowed or allowed[id],"Film outside venue playlist: "..where.."."..id)
        assert(not seen[id],"Duplicate film in "..where..": "..id)
        seen[id]=true
    end
    return seen
end

-- Bind by stable hall ID, never by the position of a row in the playlist.
function CinemaProgram.BindVenue(id,site)
    local venue=assert(CinemaProgram.venues[id],"Missing cinema program: "..id)
    local allowed=checkFilms(venue.availableFilms,id)
    assert(#venue.halls>0,"No halls configured: "..id)
    site.name=venue.name
    site.hallOrder={}
    local seen={}
    for index,row in ipairs(venue.halls) do
        local key=id.."."..row.id
        local hall=assert(site.halls[row.id],"Missing hall layout: "..key)
        assert(not seen[row.id],"Duplicate hall: "..key)
        assert(#hall.seats>0,"No seats: "..key)
        seen[row.id]=true
        site.hallOrder[index]=row.id
        hall.name=row.name
        hall.program=row.availableFilms or venue.availableFilms
        checkFilms(hall.program,key,allowed)
    end
    for hall in pairs(site.halls) do
        assert(seen[hall],"Missing hall program: "..id.."."..hall)
    end
    return site
end
