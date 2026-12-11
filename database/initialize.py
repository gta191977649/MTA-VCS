"""Create empty MTA player databases without replacing existing server data."""

import argparse
from pathlib import Path
import sqlite3


DEFAULTS = {
    "internal.sql": "mods/deathmatch/internal.db",
    "account.sql": "mods/deathmatch/resources/[module]/account/accounts.db",
    "house.sql": "mods/deathmatch/resources/[feature]/house/safehouses.db",
    "personal_vehicle.sql": "mods/deathmatch/resources/[feature]/personal_vehicle/personal_vehicles.db",
    "garage.sql": "mods/deathmatch/resources/[module]/garage/hideouts.db",
}


def initialize(root):
    schemas = Path(__file__).resolve().parent / "defaults"
    for schema, relative in DEFAULTS.items():
        target = root / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        # Exclusive creation also protects existing files from concurrent runs.
        try:
            target.open("xb").close()
        except FileExistsError:
            print(f"Preserved {relative}")
            continue
        try:
            connection = sqlite3.connect(target)
            try:
                connection.executescript((schemas / schema).read_text(encoding="utf-8"))
            finally:
                connection.close()
        except Exception:
            target.unlink()
            raise
        print(f"Created {relative}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[1],
                        help="MTA repository root (default: this checkout)")
    initialize(parser.parse_args().root.resolve())
