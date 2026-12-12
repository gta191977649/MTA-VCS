# Video Memoirs

Buy The Clymenus Suite and walk up to the television in the apartment. Press **E** and select **Video Memoirs** from the television menu. Left and Right cycle through the 48 films. Up and Down jump to the first film of the previous or next volume. Space plays the selection. F cancels loading, skips a playing film, or leaves the television from the selector. A finished film returns to its original selection.

The three volumes follow mission 12 in the US PS2 MAIN script and contain 13, 10 and 25 films. The apartment purchase unlocks all three volumes. Playback runs independently on each client while the server keeps the viewer in their apartment. The first viewing downloads the selected film's audio, motion and cast. MTA caches those files for subsequent screenings.

## Rebuilding the assets

Run these tools from the repository root with Python and the extracted US PS2 disc directory. Place the decompiled `MAIN.txt` beside `MAIN.SCM`. Existing installations can use the resources distributed here directly.

```text
python tools/import_cutscene.py "<disc directory>"
python tools/import_cutscene_actors.py "<disc directory>" "<stories model converter executable>"
python tools/import_cutscene_scenery.py "<disc directory>" "<directory containing mta_map_tools/convert.py>"
```

The first importer reads the TV script, GXT, MOCAPPS2 directory and stereo ADPCM streams. It uses FFmpeg to encode the soundtrack. The second converts each PS2 character clip to a GTA IFP bank and packages its ped model and textures. The GTA animation system plays the skeleton with `engineLoadIFP` and `setPedAnimation`. A separate root track places each cast member in the shot and moves the props. The third resolves the original building swaps against the converted VCS map and packages the conditional skyline for Last Stand.

The `frontend` resource owns the TV panel, interaction help, cinematic presentation and captions. `skygfx` applies each scene's extra colour and restores the current room lighting when playback ends.
