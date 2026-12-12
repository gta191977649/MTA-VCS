# Television

Approach a TV and press **E**. The Clymenus Suite offers Watch Television and Video Memoirs. The existing cutscene resource handles the latter, including its own selection, streaming, subtitles and exit controls. Ocean View Hotel 317 opens live TV directly. Both homes require ownership. The MIATA leisure room is open without a cinema ticket.

Left and Right change channel for everyone at that set. The first viewer holds the remote until leaving, then the next viewer takes over. V changes only your camera and plays the cinema help cue. E or F releases your place. Nearby players can see and hear the receiver without reserving a place. The last departure powers it off.

## Adding a television

Copy a definition from `locations` and load it as a shared script after `config.lua` in the manifest. Use a unique ID in `Television.Register(id, set)`.

- Supply a runtime interior, interaction point and optionally a dimension, house ID, interaction radius and listening range. Omitting dimension creates independent receivers in each instance. Keep all viewing positions within range. Set `memoirs` only at the existing Clymenus replay point.
- Set screen center, outward XY unit normal, width and height in world units. Use `frontDistance` to adjust the front camera. Configure a texture for an isolated screen raster. For buildings, register its exact ID and unique texture pair in the SkyGfx cinema pipeline. Building shaders affect every use of a texture. Shared atlases can use a glass plane with no texture key, offset slightly toward the viewer.
- Suite 317 uses a layered SkyGfx shader. Its original 256 by 256 front panel includes the tuning controls. Only the rounded glass inside the measured UV bounds receives video. Keep the underlying material intact. MIATA uses the separate leisure screen, leaving the diner and auditorium surfaces alone.
- Each place needs a ped position. Give seats an exit point in clear space and a heading in degrees. Set `standing=true` for overflow positions. Use `side=-1` to swap shoulders or `fov` to adjust framing. The server reserves the nearest free seat before using standing positions.
- Optional `channels` lists channel indices in dial order. By default the full lineup is available.

## Media

Host `player.html` and the WebM clips together under the HTTPS base URL in `channels.lua`. Serve HTML and WebM with their normal MIME types and byte ranges enabled. Keep the videos off the game download manifest. The local power samples are the GTA IV television bank's TV_ON and TV_OFF. The 16-frame texture and tuning sound come from static.bik.

Each lineup entry has a name and ordered filename/duration pairs in seconds. Encode VP8 and Vorbis with seekable keyframes. The initial clips use 320 by 240 at 15 fps with mono audio. The shared datetime timestamp modulo the total duration selects a clip and offset. Both channels run through the base game, TLAD and TBoGT in that order. Playback resumes at the broadcast time after a seek or network interruption.

Run `python tests/check_tv.py` from this directory with Lupa installed to exercise the production schedule and server handlers. For visual checks use a loopback server and a real client. Verify the glass edges, both views, seat alignment, sound, rapid tuning and cleanup after exit.
