# Server calendar

Server local time controls the civil date, the weekday and the native world clock. One game minute lasts 60 seconds. Include the datetime resource in resources that read the calendar.

* `exports.datetime:getTimestamp()` returns fractional Unix seconds. On the client it returns false until the first server sample arrives.
* `exports.datetime:getDateTime()` returns year, month (1–12), day, hour, minute, second, weekday (Monday = 1) and weekdayName (MON to SUN). The server also accepts a Unix timestamp to look up past or future dates, including the applicable timezone offset.

Use timestamps for durations and the returned calendar fields for local dates and display. Client wall clocks and time zones do not participate in synchronization.

A client resource that temporarily sets the visible world time calls `setClockOverride(true)` before its scene and `setClockOverride(false)` on exit. The calendar continues advancing during the scene.
