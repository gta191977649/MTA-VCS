# Cinema

The server uses the host machine's local clock through `datetime`. Restarting the resource with the same lineup and durations preserves show times and playheads. The timetable runs across midnight even when no tickets sell.

Each hall has its own start times. Multi-screen venues stagger the first starts by a minute per hall and schedule the earliest available film after each screening. Ties favor the hall waiting longest, then the longer film, then configuration order. A hall screens each entry once per rotation. The same file cannot overlap in two halls of the same venue, including the rules clip interval. Other venues run independently. Starts fall on whole minutes with at least `intermissionSeconds` (default 180 seconds) between screenings. A conflict or the end of a shared rotation can extend the wait. A single hall follows its configured order.

Walk in to see and hear the current scene. When a show is playing, anyone entering the auditorium sees its title highlighted in VCS cyan in the frontend help box. To sit, buy a ticket at the pink box office marker for a future showing or one already playing. A mission subtitle and a private pink radar objective guide the ticket holder to the nearest auditorium entrance. Entering through any door clears the objective and prompts the player to choose a seat once their showing admits guests. Press E next to a free seat to start in the over-the-shoulder view. Press V to cycle cameras. Sitting again during the same showing restores the last chosen view. Each manual camera change plays the frontend help cue. Press E again to stand up and release that seat. F also works while seated. The ticket remains valid for the same show, including after walking out and returning. Press F at the counter before showtime for a refund.

## Adding a venue

Define a venue in `CinemaProgram.venues` in `config.lua`. Keys are stable venue and hall IDs. Names are for display. The ordered `halls` array accepts one or more entries. Each hall inherits the venue list unless it declares a nonempty subset. For example, this entry gives the second hall one feature.

```lua
central = {
    name="Central Theater",
    availableFilms={"meltdown","ed_city","living_in_liberty"},
    halls={
        {id="main",name="Screen 1"},
        {id="studio",name="Screen 2",availableFilms={"ed_city"}}
    }
}
```

Bind a matching physical layout with `Cinemas.central=CinemaProgram.BindVenue("central",site)` in a shared script loaded before `program.lua`. The keys in `site.halls` must match the configured hall IDs exactly. See `venues.lua` and `miata.lua`. Specify the counter coordinates, clerk skin and heading, price, interior, dimension and one or more halls. Each hall has its own interior and dimension, a screen, camera shots and seats. Positions use world coordinates. Each seat has a label, a seated position and heading, and an aisle exit. Each configured wide shot has a starting and ending camera position. In the acoustics table, volumes is a list of boxes (minimum XYZ followed by maximum XYZ), doors holds the entrance points (each XYZ table can include a named `width` in world units for its pink marker) and fade is the doorway falloff distance in world units. Together the boxes cover the auditorium and balcony while excluding adjacent rooms. The screen centre is the 3D audio source. Set `acoustics.ambientPlaylist` to the corresponding audiozone playlist ID. Vice Theater mutes `shops` during the rules and feature. MIATA also sets `muteBetweenShows=true` so all three rooms stay quiet during countdowns, intermissions and timetable loading. The playlist advances while muted and becomes audible again when the listener leaves the auditorium.

Give each screen object a unique element ID. Set the screen ID, target raster, centre, dimensions and outward normal in the hall configuration. MIATA uses individual building placements with unique screen textures. The optional venue callback `publishSchedule(rows)` receives up to three chronological listings for a single hall or one row per hall in configuration order for multiple halls. The MIATA sign has three physical rows. Active titles take priority. A preview with a duplicate title reads `NEXT SHOW` at the actual start time until the conflict clears. During a screening its display title starts with a right-pointing triangle. The ticket menu and auditorium use the original title.

For walk-in NPCs, supply an optional `audience` table with recruitment areas, an ordered route through the doorway and hall, candidate seat indices and their individual approach points. Each source has an XY rectangle and a mall-side entrance waypoint. Choose rectangles along existing pedestrian routes on the entrance floor. The cinema borrows eligible civilians from `npchlc_traffic` in the same interior and dimension. They walk from their current position, keep their identity and return to traffic control after the show. Attendance depends on which shoppers are nearby.

Keep each route on the walkable collision surface and end each seat approach in the clear aisle beside the chair. Configure the minimum and maximum group size and the number of seats to keep free. The server assigns seats to pedestrians and players. Paying spectators have priority if the house fills. For a tier above a parapet, the optional seat field `shoulderLift` raises the shoulder camera further in world units.

An optional `exitRoute` leads from the last common aisle waypoint back into the mall. In Vice Theater the audience stands up at four-second intervals and uses the opposite door leaf on the way out. The final waypoint lies beyond the swing of the glass door. Keep this section straight when configuring another cinema.

## Streaming and the schedule

Configure the HTTPS media directory, rules clip and ordered feature catalog in `config.lua`. Host `player.html` beside the WebM files on that origin. Use VP8/Vorbis WebM with a Duration field in the first 64 KiB and an HTTP server that supports byte ranges. The Lua resource manifest carries no movies. Use catalog IDs in venue and hall lists.

On resource start, the server reads the WebM Segment Info headers with its cinema-only `function.fetchRemote` permission and computes the timetable using the measured rules and feature durations. If the host is temporarily unreachable, the server uses its last measured duration for that exact URL. The distribution includes the verified measurements for the initial lineup. Each missing duration retries every 30 seconds. Only venues using that source wait for it. To change the lineup, publish the files, edit the catalog and restart cinema.

The client requests MTA browser permission for the media origin on first use. The browser streams a single seekable video with its embedded audio. The positional audio source is at the screen. The client supplies the server-clock playhead and listener pose to the player using same-document URL fragments. Joining mid-show, re-entering and recovering from buffering all use the current server time.


## MIATA Theater

The Little Havana venue has three independent auditoria in the MIATA interior. The street marker opens onto the shared box office. A return stair serves the two upstairs screens. The purchase menu indicates the screen number. Each ticket, seat approach, decoder, screen material and doorway sound volume belongs to its auditorium.

Standing returns the player to the clear passage beside the same chair. The lobby supplies local VCS audience members when players are nearby. They use the ticket checkpoint, stairs and seat approaches, release their reservations and leave the cinema audience at the end of the show.

The street marquee publishes one row per screen on every face. During intermission it lists each screen's next show. All three screens use the same dark countdown card as the mall auditorium.
