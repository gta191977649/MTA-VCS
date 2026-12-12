# Vice Theater showtimes

Server scripts can change the three lines on the marquee above the ground-floor entrance in the mall. Each entry displays a film title and a 24-hour local showtime. The times are display text.

```lua
local ok = exports.vcs:setTheaterSchedule({
    {title = "SHORT DEAL", time = "16:30"},
    {title = "THE SECRET OF MY SHORTNESS", time = "19:00"},
    {title = "LOS SANTOS FOP", time = "21:30"}
})
local rows = exports.vcs:getTheaterSchedule()
```

Pass a dense array of up to three entries. An empty array clears the board. Times must be in `HH:MM` format from `00:00` to `23:59`. Titles accept up to 256 bytes of UTF-8 after trimming. Very long titles are shortened on the display. The getter returns the full titles. An invalid update returns `false` and preserves the previous schedule.

Updates reach connected players and players who join later. Restarting the `vcs` resource restores the default program above.


## Little Havana

Pass `"miata"` as the optional venue argument to `setTheaterSchedule(rows, venue)` or `getTheaterSchedule(venue)`. Each of the three street-facing panels displays the rows in screen-number order. Each row uses the existing title, time and optional weekday fields. Prefix the title with `► ` for an active screening. A future showing includes a NEXT indicator. The cinema resource republishes the listings at show boundaries. An empty MIATA schedule restores the native artwork. Existing callers default to the mall.
