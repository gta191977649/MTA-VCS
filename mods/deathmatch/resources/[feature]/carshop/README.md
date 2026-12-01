# Sunshine Autos

Walk into the pink circle at Sunshine Autos, Little Havana, and press E. The dealership uses SA blip 55 (Impound) on the radar and map, with the same 350-unit visible distance and short-range radar behavior as Pay 'n' Spray. The icon does not pin to the radar edge when outside its range. Logged-in, living, unoccupied players with no wanted level can browse 57 civilian vehicles. UP/DOWN changes the preview, SPACE selects, and F returns. Confirmation defaults to Cancel. Owned models remain available for preview and test drives but cannot be purchased twice.

Purchases use `personal_vehicle` account records. A purchase succeeds only after the row is committed; failed writes refund the payment. Every account can buy without owning a house. Choose Drive away for delivery or Keep in garage for later retrieval. An occupied delivery bay, another occupant in the current personal vehicle, or a delivery failure preserves the purchased record.

The preview bay is in the open forecourt. Camera framing uses the transformed vehicle bounds, reserves the left side for the menu, and checks buildings, body sightlines, and thin scenery before selecting a view. A fully obstructed view is rejected instead of opening an invisible preview.

Test-drive entry and return fade out for 350 ms, acknowledge the black transition after 400 ms, and change the scene only after the server validates the token and phase. Fade-in waits for vehicle collision readiness and the final camera. Wasted/Busted bypass normal showroom return transitions.

Test drives last 120 seconds in a private VCS world. Return to the pink circle to finish early. Leaving the vehicle starts a 10-second grace period: the bottom subtitle counts down and the same blue entity arrow and matching objective blip used by sub-missions follows the test vehicle. Re-entering clears both. Temporary vehicles are never saved as personal vehicles. Normal damage applies; Wasted/Busted ends the session and leaves hospital/custody processing in control.

## Shared integration

- `personal_vehicle:beginPersonalVehicleSession(player)` returns an account-exclusive token or false. `endPersonalVehicleSession(player, token)` releases a token owned by the calling resource. Residential garages use the same lock.
- `personal_vehicle:purchasePersonalVehicle(player, model, price, mod, token)` is server-only and restricted to the dealer resource. It returns a stored ID or false plus an error code. The dealer supplies the canonical offer; remote requests cannot set prices or appearance.
- The `vcs` interior registry assigns stable interior IDs to map rooms. Map geometry is shared across all dimensions; private sessions isolate players, vehicles and objectives. Server-published map declarations prevent removed resources from loading stale cached zones.
- `frontend:setMenuSelectedItem(menu, row, notify)`, `setMenuItemEnabled(menu, row, enabled)`, and `getVisibleMenu()` extend the shared menu API. Disabled rows cannot be confirmed through normal menu input.

`vcs` owns every garage zone, placement, DFF, TXD and COL. `personal_vehicle` contains gameplay code and its ownership database only. `tools/build_personal_garage.py` rebuilds the shared map assets under `vcs` and updates its file declarations.

Prices, categories, colors and original SCM anchors are in `catalog.lua`. Adding an offer requires a supported original VCS land-model ID. The resource starts through `play_vcs`. No debug grants, QA commands, or remote test controls are installed in production.

A destroyed test vehicle ends the session. The frontend displays **Test Drive Ended** with the Mission Failed presentation and a bottom subtitle showing the actual damage charge. The charge is 10% of the catalog price, at least $100, capped at the player's available cash. Settlement happens once, including simultaneous explosion/death events. Living players fade back to their original dimension at the dealership. Wasted players follow the hospital flow and see the result after respawning in that original dimension. Normal returns and timeouts do not incur this charge.
