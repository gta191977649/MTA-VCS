# VCS mission interiors

The US PS2 mission script supplies the door triggers, player landings and building swap hashes. The level files identify each replacement model. The entrance converter resolves floor heights against the exported collision in the destination interior and dimension. Free roam exposes the following playable spaces.

| Space | PS2 evidence | Map behavior |
| --- | --- | --- |
| White Stallionz Bar | `BRY_B4_2139` opens swap `2806232871` and `BRY_B4_6482` returns Vic to the street. | The front door leads to model 6453 in dimension 1154. The original return trigger is just inside the same front door. |
| Fort Baxter administration building | `DIA_C4_27308` and `DIA_C4_27486` switch model 1510 to 6402 and back. | The door uses dimension 1106. The inner trigger sits half a unit inside the script door where the floor begins. The barracks and Jerry's quarters retain their separate entrances. |
| Freighter | `BRY_B3_25774` and `BRY_B3_27306` take Vic between the deck and the ship interior while rescuing Lance. | The deck door leads to model 6399 in dimension 66. Both landings use the offsets in the mission script. |
| Mendez mansion | `LAN_C10_30282` tests the outside door. `LAN_C10_28825` gives control to Vic for the Armando fight. `LAN_C10_29140` returns Vic outside. | Model 7084 occupies dimension 162. Free roam provides a return trigger at the original indoor scene entrance. |
| Mendez Building offices | `DIA_C5_21726`, `DIA_C5_22755`, `DIA_C5_26502` and `DIA_C5_27454` move Vic between the roof and two office floors. | Both stairways use their original world coordinates. The office volume follows model 3036 and selects timecycle row 1 on the two floors. The roof retains outdoor weather. |
| Phil's warehouse | `PHI_A2_8563` opens building swap `3953754966` for the forklift section of *Boomshine Blowout*. | Entity 6069 uses the open replacement 6382 with the existing exterior LOD. The warehouse and its loading door are in the outdoor world, so players and vehicles can enter directly. |

After exporting the PS2 map, run `python tools/clear_white_stallionz_table.py` to remove the loose cue, rack and felt decals from the White Stallionz billiard table. The cue rack on the wall and the overhead light share materials with the table area. The cleanup selects only triangles on the playing surface. [Original table](qa/vcs-map-streaming/stallionz-before.jpg) · [Cleared table](qa/vcs-map-streaming/stallionz-after.jpg)

## Other source candidates

The existing King Knuts routes cover the Downtown room used in `LAN_B2`. The barracks, shooting range, Jerry's quarters, Lance's hideout and the mall also have existing routes. The `phill_concert` resource owns ticketing, stadium entry and return for the concert. The mission interior catalog uses those existing owners.

The asset named `biker_bar_exterior` is entity 1056, model 2583, at approximately `(-600.28, 636.97, 14.64)`. Neither the BEACH nor the MAINLA swap table references 2583 as the original or replacement model. The converted interior placements contain no room within 64 units of its origin. `BRY_B3_22103` places Vic nearby outdoors. The separately identified White Stallionz interior belongs to the bar on the mainland at `(-1088.0, 126.6)`.

The Louise and Forbes room swaps in `LOU_A4`, `LOU_B2`, `LAN_B4`, `BRY_B3` and `BRY_B4` stage scripted camera scenes. Their converted assets remain available. The legacy SCARAP and STRIPC entrance records and the four SKY records lack a verified playable mission route in this pass. The source sweep covered literal building swaps, area-profile changes, nearby literal player transitions and the existing portal catalog. Dynamic script operands require separate evidence.

## Shop occupants

`SHOPMON_2344` enters a store on foot. `Noname_1_26398` creates its occupants and `Noname_1_26516` removes them on departure. These steps run at any game hour. `Noname_1_22815` checks five marker kinds using opcodes 047D and 047E. Each of the 30 selected storefront interiors has exactly one matching marker, kind 37 for `SHOPKPR`. `Noname_1_22358` adds 180 degrees to its heading. The two Ammu-Nation stores use their separate `AMMUNAT_701` and `AMMUNAT_1512` counter coordinates. `EXPORTB_5111` places the clerk on the ground and `EXPORTB_5250` faces him toward the player. The `BURGER` actor at the Downtown King Knuts counter belongs to the `LAN_B2` robbery sequence.

Run `python tools/build_shop_staff.py "<PS2 game directory>"` to verify the 32 native counter placements against the script, building matrices, model-name hashes and map collision. Pass `--write` to update the generated Lua table. The traffic client creates the shopkeeper for the player's current interior and dimension. Its two placement tables cover native and imported counters.

## Verification

The converter's `verify_enex.py` checks every generated landing against collision and replays both directions through the production ENEX server and client scripts. `python tools/check_enex_mall.py` exercises the mall and mission routes against a native loopback MTA server. Client acceptance additionally checks walking across Phil's loading door and taking the Mendez stairs in both directions.
