# Safehouses

`house` supplies per-account property purchases, indoor save points and the selected home. Only logged-in MTA accounts can buy, select or use residential storage. Guests always use the public spawn. Account names are saved as `account/<name>`; serials are never used as property identities.

| Stable ID | Property | Price | Garage | Capacity |
| --- | --- | ---: | ---: | ---: |
| barracks | Fort Baxter Barracks | $5,000 | None | 0 |
| bayshore | 101 Bayshore Avenue | $10,000 | 913 | 1 |
| ocean_view | Ocean View Hotel, Suite 317 | $20,000 | None | 0 |
| compound | The Compound | $30,000 | 914 | 1 |
| standing_vice_point | Standing Vice Point | $35,000 | None | 0 |
| clymenus | The Clymenus Suite | $50,000 | 915 | 3 |

Prices are server configuration, not original SCM purchase prices. `catalog.lua` contains the stable IDs, prices and positions. The four VCS properties are identified by `SAFEHOU_830` in the US PS2 mission script. Interior floor heights follow the converted ENEX/map collision, rather than the original player coordinates.

## Player flow

Touch the SA green house pickup, read the VCS help text and press E to purchase. The first purchase automatically selects a home. Subsequent purchases preserve that selection. In an owned home, touch the SA floppy-disk pickup to save the default home immediately, without a key prompt or confirmation. A successful save displays `House Saved, You will spawn here next time you join`. Owned properties use SA blue house pickups and SA save-game radar art. The radar's other icons retain their existing presentation.

After the purchase transaction commits, the buyer sees an eight-second exterior camera move with `PROPERTY BOUGHT!`, the property name and the existing Mission Passed music. The shots are configured independently in `HousePurchaseCameras`. The actor stays in the same place, interior and dimension. A 300 ms fade masks camera changes at each end. The music plays once and naturally ends after approximately four seconds. Purchase prompts are suppressed on already-owned pickups.

The shared client APIs `frontend:showPropertyBought(name, duration)` and `frontend:clearPropertyBought()` own the result text and managed Mission Passed sound. Clearing is restricted to the owning resource and preserves a newer unrelated result or sound. House presentation blocks ENEX and residential garage entry, and its server watchdog releases the freeze after 12 seconds. Wasted, Busted, logout, external camera/scene changes and resource shutdown cancel the presentation. Interruptions retain the committed purchase.

All home entrances are disabled until purchased. This includes the Ocean View lobby and suite elevator, and both Clymenus entrances. ENEX checks permission on the client and server. Exit routes remain available so a player can leave after losing access or logging out.

The game mode `play_vcs` owns join/login spawning. Death and arrest remain with their existing resources. Existing room dimensions are shared; ownership controls access rather than creating duplicate private interiors.

## Indoor radios

Add a `radio` entry to a house in `catalog.lua` with `speaker={x,y,z}`, `interaction={x,y,z}` and an optional `defaultStation` (6, The Wave 103). The room uses the house interior and the listener's current dimension. Adjust the speaker to the appliance and the interaction point to the walkable area beside it.

Owners press E within 1.6 metres to browse the shared station list. Confirming saves the station or Radio Off per account and property. The radio resource plays each local station at the current broadcast position. The television uses 3D sound with a 6-metre near field, a 40-metre maximum distance, voice-band EQ, light harmonic coloration and a short room reverb.

## Server exports

- `loadPlayerSafeHouse(player)` returns an ownership table and the selected ID, and refreshes client presentation. Guests receive an empty table and `false`; database failure returns `false`.
- `getPlayerSafeHouse(player)` returns the selected owned ID or `false`.
- `isPlayerSafeHouseOwner(player, houseId)` checks current logged-in identity and ownership.
- `setPlayerSafeHouse(player, houseId)` persists an owned selection, returning success. The remote save-point handler additionally checks the player's location.
- `checkAndSpawnPlayerInsideHouse(player)` requests an indoor spawn from `play_vcs`, returning whether the request was accepted. The game mode publishes `onPlayerSafeHouseSpawn(houseId, success)` on the player when it finishes.

Remote purchase/save requests never accept prices, owner identities or destination coordinates. `safehouses.db` contains `properties(owner,house)` and `profiles(owner,selected)`. Purchases use an explicit SQLite transaction with automatic batching disabled; failures roll back the property and return the deducted money. This resource does not persist player money, weapons or skins.

## Residential garages

`house` registers the three existing garages using `exports.garage:registerHideOutGarage(id, houseId, ownershipExport)`. The registering resource supplies the ownership export. `garage` owns doors, synchronization, physical clearance, capacity, vehicle snapshots and `hideouts.db`.

Park completely inside, stop, get out, then press **E** near the garage to store the vehicle. The same menu lists saved slots for collection. Vehicles must be unoccupied and movable land vehicles. Mission vehicles, traffic rail vehicles, police mission vehicles, attached/towing vehicles and vehicles with `garage:storageDisabled` are rejected. Server resources can cancel `onGarageStoreVehicle(player, garageId)` on the vehicle to prevent storage.

Slots are per account. Physical doors and collection space are shared, with one menu session per garage and no collection into an occupied bay. Stored cars preserve original VCS identity (restored through `vcs_vehicle`), native fallback model, position/rotation, colors, headlights, variants, upgrades, paintjob, plate, health, panel/door/light/wheel damage, lock, engine and light override state. A stored record is consumed only after creation succeeds. Collected cars belong to the collecting account for subsequent storage checks. Cars already collected into the world are not automatically re-stored on disconnect or shutdown.

The Compound uses the original swing door model. Door motion follows PS2 `00423FE8` (rise and lateral displacement) and `00424270` (quarter-turn), inspected in Ghidra. The mission script supplies garage bounds and capacities. These static observations do not substitute for live collision testing.

## Verification

Run `python -B tools/check_safehouses.py` with `lupa` installed for account isolation, purchase transactions, duplicate requests, insufficient funds, failed writes/refunds and selection reload tests. Client acceptance requires an isolated loopback MTA server, the real map/rendering resources, a real client and a temporary test resource as described in the repository instructions. Do not add QA controls to production resources.
