"""Resolve PS2 movie building swaps against the converted map and recover Diego's skyline."""

import argparse
import json
from math import dist
from pathlib import Path
import re
import struct
import sys
import xml.etree.ElementTree as ET

from import_cutscene import RESOURCE, branches, load_catalog, read_gxt, routine


def read_asset(directory, name, containers):
    for container in containers:
        with (directory / container).open("rb") as handle:
            magic, count = struct.unpack("<4sI", handle.read(8))
            if magic != b"VER2":
                raise ValueError(f"Unexpected IMG header in {container}")
            for sector, size, _, entry in struct.iter_unpack("<IHH24s", handle.read(count * 32)):
                if entry.rstrip(b"\0").decode() == name:
                    handle.seek(sector * 2048)
                    blob = handle.read(size * 2048)
                    length = 12 + struct.unpack_from("<I", blob, 4)[0]
                    if length > len(blob):
                        raise ValueError(f"Invalid RenderWare chunk length in {name}")
                    return blob[:length]
    raise ValueError(f"Missing {name} in converted map IMG files")


def recover_scenery(disc, converter, resource):
    sys.path.insert(0, str(converter.resolve()))
    import convert
    game = convert.GameData(disc)
    links = convert.linked_models(game)
    entities = {identity: (model, matrix, area) for identity, model, matrix, area in game.entities()}
    levels = [convert.Level(disc, name) for name in ("BEACH", "MAINLA")]
    vcs = RESOURCE.parents[1] / "[vcs]/vcs"
    registry = json.loads((vcs / "interiors.json").read_text())["scenes"]
    script = (disc / "MAIN.txt").read_text("cp1252")
    catalog = load_catalog(script, read_gxt((disc / "AMERICAN.GXT").read_bytes()))
    scenes = branches(routine(script, "SAFEHOU_7739", "SAFEHOU_11939"))
    palette = branches(routine(script, "Noname_1_19424", "Noname_1_20059"))
    extra = {area: int(re.search(r"0313: set_extra_colours (\d+)", body)[1])
             for area, body in palette.items() if "0313:" in body}
    scope_data = []
    for entry in catalog:
        slot = entry["id"]
        swap = entry["swapHash"]
        origin = json.loads((resource / entry["data"]).read_text("utf8"))["offset"]
        candidates = []
        for level in levels:
            for _, key, state, _, _, number, _ in level.swaps:
                if key != swap % 2**32 or state != (2 if slot == 37 else 1):
                    continue
                scope = convert.interior_dimension(level.name, number, state)
                map_file = vcs / f"zones/int_{scope}/int_{scope}.map"
                if map_file.exists():
                    nearest = min(dist(origin, tuple(float(p.get("pos" + axis)) for axis in "XYZ"))
                                  for p in ET.parse(map_file).getroot())
                    if nearest < 100:
                        candidates.append(scope)
        if swap not in (-999, -1, 0x77C21DB0) and not candidates:
            raise ValueError(f"No converted building swap near {entry['name']} at {origin}")
        scope = min(candidates) if candidates else 0
        interior = registry[f"1:{scope}"] if scope else 0
        area_ids = re.findall(r"(?m)^9@ = (\d+)$", scenes[slot])
        area = int(area_ids[-1]) if area_ids else 2
        colour = extra.get(area) if swap != -1 else None
        scope_data.append(f'    [{slot}] = {{interior={interior}, colour={colour if colour is not None else "false"}}},')

    # The map converter deliberately omits this swap from its free-roam
    # placements. Both native entity links point at exactly the same mesh.
    mainland = levels[1]
    active = {(number, state) for _, h, state, _, _, number, _ in mainland.swaps
              if h == 0x77C21DB0 and state == 1}
    windows = mainland.resource_swap_windows
    groups = convert.level_items(mainland, 2, links, entities)
    definitions = ET.parse(vcs / "zones/mainla/mainla.definition").getroot()
    overlays = set()
    for (scope, _, model, _), parts in groups.items():
        if scope != (0, 0) or not all(windows.get(rid) == active for rid in parts):
            continue
        matrix = next(iter(parts.values()))[1]
        definition, = [d for d in definitions if d.get("sourceModelId") == str(model)]
        overlays.add((definition.get("dff"), definition.get("txd"), matrix[12:15],
                      convert.local_rotation(matrix)[1]))
    (dff, txd, position, rotation), = overlays
    directory = resource / "scenery"
    directory.mkdir(exist_ok=True)
    (directory / "diego_skyline.dff").write_bytes(read_asset(vcs / "imgs", dff + ".dff", ("dff.img", "dff_1.img")))
    (directory / "diego_skyline.txd").write_bytes(read_asset(vcs / "imgs", txd + ".txd", ("txd.img",)))
    transform = ", ".join(f"{v:.6f}" for v in (*position, *rotation))
    output = ["-- Generated from SAFEHOU_7739, original world swaps and converted map interiors.",
              "CutsceneScenery = {", f"    skyline = {{{transform}}},", "    scenes = {"]
    output.extend("    " + row for row in scope_data)
    output.extend(["    },", "}"])
    (resource / "scenery_data.lua").write_text("\n".join(output) + "\n", "utf8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("disc", type=Path)
    parser.add_argument("converter", type=Path, help="Directory containing mta_map_tools/convert.py")
    parser.add_argument("--output", type=Path, default=RESOURCE)
    args = parser.parse_args()
    recover_scenery(args.disc, args.converter, args.output)
