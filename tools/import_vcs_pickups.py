"""Extract permanent vitals and verify all 123 US PS2 INITPU placements."""

import argparse
import ast
from collections import Counter
from pathlib import Path
import re
import struct
import zlib

from import_vcs_traffic import GAME_DTZ, GATG_ROOT, MAIN_SCM, model_name_key, verify_file


PICKUPS = Path(__file__).resolve().parents[1] / "mods/deathmatch/resources/[feature]/placement/pickups"
F32 = struct.Struct("<f")
U32 = struct.Struct("<I")


def operand(scm, pos):
    tag = scm[pos]
    pos += 1
    if tag in (6, 7, 8):
        width = {6: 4, 7: 1, 8: 2}[tag]
        return int.from_bytes(scm[pos:pos + width], "little", signed=True), pos + width
    if tag in (3, 4, 5, 9):
        width = {3: 1, 4: 2, 5: 3, 9: 4}[tag]
        return F32.unpack(bytes(4 - width) + scm[pos:pos + width])[0], pos + width
    raise ValueError(f"Unexpected INITPU operand {tag} at {pos - 1:#x}")


def read_placements(scm):
    pos = scm.index(b"\x38\x02\x0aINITPU\0") + 10
    objects = scm.index(b"PICKUPSAVE\0") - 24
    while True:
        opcode, = struct.unpack_from("<H", scm, pos)
        pos += 2
        if opcode == 0x0023:
            return
        if opcode == 0x0004:
            # $842 records the initial availability of the rocket launcher and sniper rifle.
            if scm[pos:pos + 4] != bytes.fromhex("d0 4a 07 01"):
                raise ValueError(f"Unexpected assignment at {pos - 2:#x}")
            pos += 4
            continue
        if opcode not in (0x013F, 0x01F9):
            raise ValueError(f"Unexpected INITPU opcode at {pos - 2:#x}")
        model, pos = operand(scm, pos)
        kind, pos = operand(scm, pos)
        if kind != 11:
            raise ValueError(f"Unexpected pickup type {kind}")
        ammo = None
        if opcode == 0x01F9:
            ammo, pos = operand(scm, pos)
        else:
            start = objects - model * 24
            model = scm[start:start + 24].split(b"\0", 1)[0].decode("ascii")
        xyz = []
        for _ in range(3):
            value, pos = operand(scm, pos)
            xyz.append(value)
        if scm[pos] not in (0xCF, 0xD0):
            raise ValueError(f"Expected global pickup handle at {pos:#x}")
        pos += 2
        yield model, ammo, tuple(xyz)


def lua_rows(path):
    return [ast.literal_eval("(" + row + ")") for row in re.findall(
        r"^\s*\{([^{}\n]+)\},\s*$", path.read_text(), re.MULTILINE)]


def generate(disc, check):
    placements = list(read_placements(verify_file(disc, "MAIN.SCM", MAIN_SCM)))
    image = zlib.decompress(verify_file(disc, "PS2/GAME.DTZ", GAME_DTZ))
    table, = U32.unpack_from(image, GATG_ROOT + 7 * 4)
    counts = Counter("WEAPON" if ammo is not None else model for model, ammo, _ in placements)
    if counts != {"BRIBE": 12, "BODYARMOUR": 26, "HEALTH": 33, "WEAPON": 52}:
        raise ValueError(f"Unexpected INITPU population: {counts}")

    # Compare each exported decimal as a PS2 float, including the two-decimal Molotov.
    weapons = iter(lua_rows(PICKUPS / "weapons.lua"))
    bribes = iter(lua_rows(PICKUPS / "bribes.lua"))
    lines = ["-- Generated from US PS2 MAIN.SCM, mission 0 (INITPU).", "VITAL_PICKUPS = {"]
    for model, ammo, xyz in placements:
        if ammo is not None:
            line, name, quantity, *exported = next(weapons)
            info, = U32.unpack_from(image, table + 4 * model)
            key, = U32.unpack_from(image, info + 8)
            if model_name_key(name) != key or quantity != ammo:
                raise ValueError(f"Weapon model or ammunition differs at weapons.lua record {line}")
        elif model == "BRIBE":
            exported = next(bribes)
        else:
            coords = ", ".join(f"{v:.1f}" for v in xyz)
            lines.append(f'    {{"{model}", {coords}}},')
            exported = [float(v) for v in coords.split(", ")]
        if struct.pack("<3f", *exported) != struct.pack("<3f", *xyz):
            raise ValueError(f"Position differs for model {model} at {xyz}")
    if next(weapons, None) or next(bribes, None):
        raise ValueError("Unexpected extra weapon or bribe placement")
    data = "\n".join([*lines, "}", ""])
    target = PICKUPS / "vitals.lua"
    if check:
        if target.read_text() != data:
            raise ValueError(f"{target} differs from the disc")
    else:
        target.write_text(data, encoding="utf-8")
    print("Verified 52 weapons, 33 health, 26 armour and 12 bribes against the US PS2 disc.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("disc", type=Path)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    generate(args.disc, args.check)
