# Vice City interiors

Eagle Loader loads the interiors zone as part of the VCS map. The rooms use MTA interior 1. Each original VC interior area uses dimension 4000 plus its area number. Additional shops and safehouses have separate dimensions in the placement catalog. Their indoor geometry retains VC world coordinates, and ENEX supplies the corresponding street entrance. Escobar International Airport, North Point Mall, the four InterGlobal sound stages and the Viceport boathouse use the VCS map directly.

## Nightclubs

Malibu Club in Vice Point and Pole Position Club in Ocean Beach have separate street entrances, casts and music. Malibu uses 25 dance-floor patrons, five stage performers, four security staff and one bar attendant. Pole Position has four dancers, three spectators reacting to the show and seven other patrons. The traffic resource manages both casts, room entry and exit, animation, music and shop staff using its Vice City Stories pedestrian model bank. The original Vice City animation tracks and the two location-specific music recordings supply the performances.

## Rebuild the assets

Use a Vice City PC installation containing the original `data` directory and the paired `models/gta3.dir` and `models/gta3.img`. Point `--dragonff` to a DragonFF checkout containing its `gtaLib` Python package. From the repository root run

```powershell
python -B tools/convert_vc_interiors.py --source D:/Game/gta_vc_clean --dragonff D:/dev/DragonFF-master
python -B tools/check_vc_interiors.py
python -B tools/check_vc_interior_portals.py
python -B tools/check_vc_interior_walks.py
```

The converter reads source IDE definitions, IPL placements and collisions. `tools/data/vc_interior_instances.json` identifies additional street-area furnishings and script placements. `portals.xml` contains the entrance and exit transforms. `passages.lua` exposes the catalog to ENEX.

## Entrances and game days

Each pair in `portals.xml` lists its entrance first and its return door second. The rectangle uses `x`, `y`, `z`, `yaw`, `width` and `depth`. The landing uses `spawnX`, `spawnY`, `floorZ` and `heading`. The landing faces away from the door on the accessible side. Where the building lacks a door leaf, the zone places the Chariot service door at the fitted frame coordinates (`doorX`, `doorY`). The mansion roof uses a flush horizontal hatch. The hotel suite elevator connects two points inside Ocean View Hotel. The Vice Point rooftop suite uses the upper landing inside the Chariot stairwell. The concert hall is reached through V-Rockâ€™s studio door. The Starfish Island mansion has three routes for the hall, basement and rooftop stairs.

Both Ammu-Nation stores use the original VCS doors. The rifle range opens from the back of the native Downtown store in dimension 1234. Verdi Groceries occupies the Little Havana delicatessen storefront, Mal Viento occupies the Vice Point pharmacy storefront, and King Knuts occupies the Downtown and Little Haiti pizza storefronts. These addresses use their VCS entrances. The Vice Point pizza restaurant has its own location. Sunshine Autos retains its VCS site.

The public stadium entrance at (âˆ’1109, 1331, 19) alternates between Hotring, Bloodring and Dirtring at game midnight. Everyone on the server gets the same arena. A visitor can leave the previous arena after midnight. Phil's concert uses its own ticket booth and entrance.

Run `python tools/check_vc_interior_portals.py` to test the door and landing positions against the exported collisions in every time window. Run `python tools/check_enex_mall.py` to exercise both directions under the shipped MTA server ACL, including stadium access across midnight.

## Rendering and collision

Eleven street-level businesses have views of their surrounding VCS streets. The zone places collision-free instances of nearby VCS road and building models in each shop dimension. Eagle Loader resolves their shared model IDs and MTA streams them with the room. The converter excludes exterior meshes that would intrude into the room. Where a road and the excluded storefront share a mesh, a lower layer of the original VCS asphalt fills gaps beneath the street. Run `python -B tools/vc_interior_streets.py --check` to verify the generated catalog against the shipped room and world geometry.

The importer retains the original geometry, material colours, UV coordinates and vertex alpha. It transcodes the D3D8 texture dictionaries to D3D9, preserving compressed texture blocks and their mip levels. A white raster lets untextured materials use the same SkyGfx world shader. The source bitmap names `pw_guillotine`, `wirefence`, `black2128`, `black3128`, `black4128`, `black5128` and `untitled-1` have no matching raster in the base installation. Those surfaces retain their material and vertex colours.

The diffuse prelight conversion uses matching VC and VCS airport geometry to calibrate bright surfaces, including the hotel's separate day and night furniture, walls and floors. It preserves dark colours, vertex alpha, coloured glass, light shafts, illuminated signs and additive surfaces. The Malibu dance floor, stage and spotlights retain their authored colours. The importer rereads each finished DFF and checks every exported vertex colour.

Collisions use the original spheres, boxes, triangle indices and materials. The importer checks the exported COL3 shapes against the source and allows for COL3's 1/128-unit vertex grid. A matching pair of day and night models with the same placements and complementary hours can share the original collision. This keeps the Ocean View Hotel lobby floor solid when its visible model changes at 18:00 and 06:00.


## Ocean View night lighting

The bake uses the original VC vertex colors as its base. Lobby fittings take their positions and individual RGB values from the VC IDE light records. Dining lamps illuminate their own tables. The joined midnight scene allows furniture, walls and partitions to occlude direct and indirect light. Cycles ambient occlusion attenuates the painted colors locally, and diffuse irradiance supplies a bounded addition. Authored lamp faces keep their source colors. The five entrance accents have a separate direct-light pass with a short falloff so their red, green and blue spill stays localized. Furniture participates in the diffuse and ambient occlusion passes. The upper corridor retains its original geometry.

The daytime models retain their source prelight. Timed nighttime models carry the baked result in both streams. Permanent meshes carry it only in the nighttime stream. The night effects retain the color ratios of the original entrance fittings. Additional 2DFX use the baked positions of the modeled table lamps, fan lights, reading lamps and service-room bulbs. Seven dining-table effects belong to the timed hotel lobby mesh. A dedicated hotel table DFF carries its baked colors while sharing collision and textures with the Malibu table.

Regenerate the night lighting from the modeled fixtures and the VC installation with the following commands, then run the normal interior export.

```powershell
$hotelBake = Join-Path $env:TEMP "ocean-view-bake"
python tools/bake_hotel_lighting.py --prepare $hotelBake --source D:/Game/gta_vc_clean
blender -b --python-exit-code 1 -P tools/bake_hotel_lighting.py -- $hotelBake
python tools/convert_vc_interiors.py --source D:/Game/gta_vc_clean
```
