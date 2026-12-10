# Placement coverage

Source: US PS2 MAIN.txt. `car_park/spawns.lua` retains all 199 INITCG
records and the first INITCG switch state. Placement spawns initially enabled
generators plus the studio Coach ($995) for Crash! in the standalone world.
The original SAFEHOU script enables this Coach as the story progresses.
Vehicle names resolve through the live vcs_model catalog and all vehicles use
the vcs_vehicle factory. The 17 additional parked-car models are packaged with
private client IDs to avoid replacing models sharing the same native hull.
Run tools/extend_placement_models.py after regenerating the traffic model resource.
SA physics settles vehicles from a 1 m
lift; original generator ground queries and per-model offsets are not yet
reproduced. The hospital Air Ambulance generators use the model's default
white primary paint (255, 255, 255) and dark red secondary paint (176, 0, 0).
The vehicle factory resolves this default when creating original model 189.
Placement retains the remaining generator colour, alarm and lock fields as data.

The US PS2 `MAIN.SCM` initialization thread `INITPU` creates 123 permanent
pickups in the exterior world. They comprise 52 weapons with explicit ammunition,
33 health pickups, 26 armour pickups and 12 police bribes. Each pickup uses the
scripted XYZ. Run `python tools/import_vcs_pickups.py "<US disc directory>" --check`
to compare the positions, weapon identities and ammunition against the disc.

Health and armour refill to the player's current cap. Full players leave the
pickup available. Bribes remove one wanted star on foot or in a vehicle. Weapons,
health and armour become available again after six minutes, bribes after five.
For a shared pickup, players in its interior and dimension must also leave a
ten-unit horizontal radius before it reappears.

The client displays the original world models from `pickups/models.img`.
Run `python tools/import_pickup_models.py "<US disc directory>" --check` to
verify the converted meshes and textures. The inventory mappings in
`pickups/weapons.lua` use MTA weapon slots. For example, binoculars use the
camera's zoom and the M249 shares the M4 inventory weapon with the M16.
Freeroam keeps the INITPU rocket launcher and sniper rifle available. The
original story's SAFEHOU thread can temporarily remove those two. Shops,
safehouse rewards and mission-created objects have separate activation rules.

`collectables/balloons.lua` contains all 99 coordinates from 99RED. It is data
only: object rendering, shooting, persistent per-player progress and rewards
are not implemented. The original NDC_REDBALLOON is model 18264 in the map
IDE, but the current loader does not export its dynamically allocated model ID.

Ghidra US SLUS_215.90, FUN_003d9480: car-generator creation checks model
availability, resolves ground height for land vehicles, adds a vehicle-derived
height, and applies the stored angle. This implementation is an approximation.

Indoor parking points carry explicit interior/dimension metadata. Generator
$1020 (mall BMX) uses interior 0, dimension 3090, matching the ENEX mall
portals. Spawn and respawn both apply the recorded room; outdoor rows default
to interior 0, dimension 0.
