# Vice City Stories game mode

`play_vcs` replaces `play`. `leeds_engine` starts `house` before this game mode and stops them in reverse order. The old play archive and freeroam spawn-map UI are removed; F1's other development controls remain available.

On the client's first ready message, the server loads the current account's home. Guests and accounts without a selected home start near `(-711,957,12.4)`, heading 90, using skin 0 on their first spawn. Logging in/out switches to the appropriate account's home or the public fallback. Money, weapons and skins are not loaded from a character save.

`spawnPlayerAtSafeHouse(player, id, point, interior, dimension)` is a server export reserved for calls from `house`. It begins a bounded spawn operation: fade out, spawn/freeze at the server-owned destination, check streamed collision on the client, then restore movement and camera. The client cannot choose coordinates. A missing floor or an 18-second client timeout falls back to the public location; a 20-second server timer covers a missing client response. Failed loads do not clear the selected property.

The server triggers `onPlayerSafeHouseSpawn(houseId, success)` on completion. There is no new death handler; `wasted` retains hospital revival. Already-initialized players are not respawned by a game-mode restart. Pending operations release their freezes and camera state on resource stop.
