# Phone

The WTSA handset is available to signed-in players. Logging out closes it, clears notifications, and stops portable radio playback. Press **N** to open or put it away, **Up/Down** to select, **Space** to confirm and **F** to go back or hang up. Gameplay subtitles and help boxes use the VCS frontend.

## Vehicle services

Choose **Phonebook → Mechanic**. After the eight-second call, select a vehicle from the signed-in account's garage. Duplicate models display their garage IDs. The mechanic delivers to an unoccupied VCS road within 120 units of the caller, in the caller's dimension. Outdoor road service supports the land vehicles in the personal vehicle catalog. An active vehicle within 100 units in the same interior and dimension prevents another delivery. The garage also checks ownership, serializes access with garage sessions, preserves modifications and protects other occupants.

A successful delivery attaches a private blue arrow and its radar blip to the vehicle. Both disappear when the owner comes within 12 units in the same dimension and interior. Mechanic greetings, delivery, refusal and empty-garage lines use the WTSA captions. **Navigation → Find my vehicle** marks the currently active personal vehicle again. Retrieving a stored vehicle requires calling the mechanic.

## Settings and music

Settings contains the twelve WTSA themes (including animated Whiz), twelve ringtone selections with audible previews, and a keypad sound toggle. Preferences follow the signed-in MTA account. On first use, existing local preferences migrate to an account without saved settings. Incoming phone notifications use a short excerpt of the selected ringtone.

In **Music player → Stations**, use **Right** to audition a station. Press **Space** to keep listening and open the LCD player, or **F** to return to the previous audio. The player displays the station, listening time and twelve live audio spectrum bands. Use **Left/Right** to retune, **Space** to stop, and **F** to browse while listening. Putting the handset away keeps the selected station playing. **Music player → Now playing** reopens the controls.

Station IDs and names come from the radio resource. Its nine local broadcasts work offline. Smooth 95.3 streams Sydney Smooth FM and needs an internet connection. All ten stations use the same real-time handset speaker filter. The local stations read the original broadcast segments from `radio.bin`. A fixed 24 dB input trim feeds the zero-edge DX8 filter with its output gain at −12 dB. A 2.4 kHz resonance and broad 1.4 kHz EQ emphasize speech and roll off the upper treble. The player uses the caller-owned client exports `tunePortableRadio(id)`, `getRadioReceiverStatus()` and `stopRadioReceiver()`. Status returns false without a receiver, or a table with `playing` and, during playback, elapsed `seconds` and an array of twelve FFT `bands`.

## Game

Each game opens a menu with **Play** and **High Score**. The board shows your personal best and the top ten accounts. Snake ranks food eaten, Maze ranks completed runs by fewest steps, Minesweeper ranks safe cells revealed, and Go ranks the player's signed final margin including komi. The server runs each ranked round and saves its finished result to the account database. Quitting an unfinished round does not submit a score.

Select **Game → Snake → Play** and press **Space** to start. Use the arrow keys to steer, eat the hollow food squares and avoid walls and your body. Space pauses, resumes or restarts after a loss or a full board. In **Game → Maze**, move the filled square to the hollow exit with the arrow keys. Space generates another maze after reaching the exit. **F** returns to the game menu. **N** closes the handset. Leaving discards the current round.

In **Game → Minesweeper**, use the arrow keys to move, **Space** to dig, and **Z** to place or remove a flag. The 9 × 9 board contains ten mines. The first dig and its neighbors are safe. Numbers count adjacent mines. Reveal all 71 safe cells to win. Space starts another round after a win or loss.

In **Game → Go**, play the handset AI on nine lines. Before each game the AI takes a hidden handful of stones. Choose Odd or Even with Left/Right and confirm with Space. A correct guess gives you Black, otherwise you play White. The reveal shows the count and your color. Press Space to begin; Black always moves first. Move with the arrows, play with **Space**, and pass with **Z**. The marked stone is the last move. Chains without liberties are captured. Suicide and recreating a previous board position are forbidden. Two consecutive passes score the board as it stands: stones plus surrounded empty points, with 6.5 komi for White. Capture disputed stones before passing. The result gives the winning color and margin (for example, **W+2.5**). Press Space for a new game.

In **Game → Tetris → Play**, press **Space** to start, pause, resume or retry. Use **Left/Right** to move, **Up** to rotate, **Down** to soft drop and **Z** to hard drop. Each bag contains all seven pieces. Clearing one through four rows awards 100, 300, 500 or 800 points multiplied by the level. Every ten lines increases the level. Soft and hard drops award one and two points per cell respectively. When the stack blocks the next piece, the server submits the final score.

Built-in ranked games load on both client and server. The server owns the round, applies handset keys, and records the best terminal score per account. A ranked app defines `score(state)`, which returns nil while playing and an integer at the end (higher sorts first). Its optional `snapshot(state)` selects the fields needed to draw; an update returns true when a new frame needs to be sent. Client-only apps without a score handler can still run locally.

Apps register at script load time in menu order. Load their scripts after `apps/apps.lua` and before `client.lua`. Each open creates fresh state. The handset forwards app keys (including directions, Space and Z) to `input` (return true for handled keys). Optional `update(state, elapsedMs)` runs before drawing, with elapsed time capped at 250 ms after stalls. Optional `close(state)` releases app-owned resources before the host drops the state. The app draws inside the supplied LCD viewport and returns the left softkey label.

```lua
PhoneApps.register("counter", "Counter", {
    open = function() return {count=0} end,
    input = function(state,key)
        if key ~= "space" then return false end
        state.count = state.count+1
        return true
    end,
    draw = function(state,lcd)
        lcd.title("Counter", tostring(state.count))
        return "Count"
    end
})
```

The LCD exposes pixel bounds (`x`, `y`, `width`, `height`), a title/status row, `message(text)` and `grid(columns, rows)`. The grid returns a one-based cell drawing function accepting `solid`, `block` or `ring`, followed by the grid origin X, origin Y and integer cell size for custom tiles.

## Exports

| Side | Call | Return |
| --- | --- | --- |
| Client | `exports.phone:openPhone()` | True if the handset is open. Requires a signed-in account. Returns false when the player is dead or a conflicting frontend screen is active. |
| Client | `exports.phone:closePhone()` | True if an open handset was closed. Cancels a pending dial and restores handset input. |
| Client | `exports.phone:isPhoneVisible()` | Boolean visibility. |
| Client | `exports.phone:pushNotification(message, "net")` | True when the notification was queued. |
| Server | `exports.phone:pushNotification(player, message, "net")` | True when the message was sent to the player. |

The notification type defaults to `"net"`. Each notification stays for five seconds. The handset shows up to five at once. Closing the handset after confirming a delivery does not recall the server request.

The resource depends on `marker`, `account`, `mradar`, `frontend`, `personal_vehicle`, `radio` and `npchlc_traffic`. Leeds Engine starts it after traffic initialization.
