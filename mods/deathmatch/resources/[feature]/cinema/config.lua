-- Sources are listed in screening order. Paths are relative to the media host.
CinemaProgram = {
    baseURL = "https://file-mtasa.okamei.net/cinema/",
    intermissionSeconds = 180,
    intro = {file="info.webm"},
    catalog = {
        {id="meltdown", title="Meltdown", file="meltdown.webm"},
        {id="princess_robot_bubblegum", title="Princess Robot Bubblegum", file="princess_robot_bubblegum.webm"},
        {id="republican_space_rangers", title="Republican Space Rangers", file="republican_space_rangers.webm"},
        {id="living_in_liberty", title="Living in Liberty", file="living_in_liberty.webm"},
        {id="ed_city", title="The Ed City", file="ed_city.webm"}
    }
}

CinemaProgram.films,CinemaProgram.rotation={},{}
for i,film in ipairs(CinemaProgram.catalog) do
    assert(not CinemaProgram.films[film.id],"Duplicate cinema film ID: "..film.id)
    CinemaProgram.films[film.id]=film
    CinemaProgram.rotation[i]=film.id
end
