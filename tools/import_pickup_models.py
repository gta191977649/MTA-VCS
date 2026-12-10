"""Build the world pickup meshes from US PS2 GAME.DTZ and GTA3PS2.IMG."""

import argparse
from collections import Counter
from pathlib import Path
import re
import sys

from import_vcs_traffic import model_name_key, verify_file
from vcs_model_assets import build_img


ROOT = Path(__file__).resolve().parents[1]
PICKUPS = ROOT / "mods/deathmatch/resources/[feature]/placement/pickups"


def extract(disc, converter):
    sys.path.insert(0, str(converter))
    from convert import StreamAssets, make_model
    from modelnames import NameRegistry
    from ps2 import GameData, Instance, u32
    from renderware import txd

    verify_file(disc, "PS2/GAME.DTZ", "570a7504048e8a0187b04b20fec63fc57c404c74b84e7d3ee19df8daab1a365b")
    game = GameData(disc)
    shared = u32(game.data, u32(game.data, u32(game.data, 96)) + 2 * 28)
    names = set(re.findall(r'^\s*\{\d+, "([A-Z0-9_]+)"', (PICKUPS / "weapons.lua").read_text(), re.M))
    names.update(("HEALTH", "BODYARMOUR", "BRIBE"))
    lookup = {u32(game.data, game.model(i) + 8): i for i in range(game.model_count) if game.model(i)}
    identity = (1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1)
    instance = Instance(0, 4, -1, 0, (), identity, False)
    entries = {}
    with (disc / "GTA3PS2.IMG").open("rb") as archive:
        for name in sorted(names):
            model = lookup[model_name_key(name)]
            report = dict(missing_prop_textures={}, empty_render_models=[], effects=Counter(), surfaces=Counter())
            assets = StreamAssets(game, archive, model, report, shared_dictionary=shared)
            parts = {0: (instance, identity, (model, identity, 0), None)}
            result = make_model(game, ((0, 0), -1, model, "high"), parts, assets, {}, report, NameRegistry(),
                                name.lower())
            if not result or report["missing_prop_textures"]:
                raise ValueError(f"Incomplete pickup model {model} ({name})")
            geometry, textures = result[3], result[7]
            entries[name.lower() + ".dff"] = geometry
            entries[name.lower() + ".txd"] = txd([assets.hashes[key] for key in textures])
    return build_img(entries)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("disc", type=Path)
    cli.add_argument("--converter", type=Path, default=ROOT.parent / "mta_map_tools")
    cli.add_argument("--check", action="store_true")
    args = cli.parse_args()
    data = extract(args.disc, args.converter)
    target = PICKUPS / "models.img"
    if args.check:
        if target.read_bytes() != data:
            raise SystemExit("Pickup meshes differ from the original disc")
    else:
        target.write_bytes(data)
