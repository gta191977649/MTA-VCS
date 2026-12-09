"""Build the Clymenus Suite TV catalogue, camera tracks, subtitle cues and stereo audio."""

import argparse
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import re
import shutil
import struct
import subprocess
import tempfile

from import_vcs_frontend import read_gxt


RESOURCE = Path(__file__).resolve().parents[1] / "mods/deathmatch/resources/[feature]/cutscene"


def routine(script, start, end):
    return script.split(f"\n:{start}\n", 1)[1].split(f"\n:{end}\n", 1)[0]


def branches(script):
    return {int(match[1]): match[2] for match in re.finditer(
        r"(?ms)^0@ == (\d+)\n0022: goto_if_false [^\n]+\n(.*?)(?=^goto @|\Z)", script)}


def label(body, variable):
    return re.search(rf"set_var_text_label {variable}@ = '([^']*)'", body)[1]


def load_catalog(script, gxt):
    scenes = branches(routine(script, "SAFEHOU_7739", "SAFEHOU_11939"))
    titles = branches(routine(script, "Noname_16_135", "Noname_16_1900"))
    characters = routine(script, "Noname_16_1902", "Noname_16_2293")
    hosts = {}
    for low, high, key in re.findall(
        r"0@ >= (\d+)\n(\d+) >= 0@\n0022: goto_if_false [^\n]+\nset_var_text_label 1@ = '(\w+)'",
        characters,
    ):
        hosts.update(dict.fromkeys(range(int(low), int(high) + 1), key))
    catalog = []
    for slot, body in scenes.items():
        if "return_false" in body:
            continue
        name = label(body, 2)
        stem = name.lower()
        volume = 1 if slot <= 15 else 2 if slot <= 27 else 3
        part = "CS_OUT" if "'CS_OUT'" in titles[slot] else "CS_INT"
        title, character = label(titles[slot], 1), hosts[slot]
        volume_key = ("GS_B4", "GS_LO", "GS_HI")[volume - 1]
        near_clips = re.findall(r"(?m)^7@ = ([-.\d]+)$", body)
        swaps = re.findall(r"(?m)^1@ = (-?\d+)$", body)
        catalog.append(dict(id=slot, name=name, volume=volume, volumeKey=volume_key,
                            character=gxt["MAIN"][character], characterKey=character,
                            missionTitle=gxt["MAIN"][title], titleKey=title,
                            part=gxt["MAIN"][part], partKey=part, textTable=label(body, 6),
                            nearClip=float(near_clips[-1]) if near_clips else 0.3,
                            swapHash=int(swaps[-1]) if swaps else -1,
                            audio=f"audio/{stem}.ogg", data=f"data/{stem}.json"))
    if len(catalog) != 48:
        raise ValueError(f"Expected 48 selectable US PS2 scenes, found {len(catalog)}")
    return catalog


def cut_data(blob, gxt):
    if blob[:4] != b"tuc\0":
        raise ValueError("Invalid CUT header")
    source = blob[32:struct.unpack_from("<I", blob, 8)[0]].split(b"\0")[0].decode("cp1252")
    sections = {}
    section = None
    for line in source.splitlines():
        line = line.strip()
        if not line:
            continue
        if line == "end":
            section = None
        elif section is None:
            section = sections.setdefault(line, [])
        else:
            section.append(line)

    offset = sections["info"][0].split()
    if len(offset) != 4 or offset[0] != "offset":
        raise ValueError(f"Malformed CUT offset {offset}")
    models = []
    for line in sections["model"]:
        kind, model, animation = (field.strip() for field in line.split(","))
        models.append(dict(type=int(kind), model=model, animation=animation))
    cues = []
    for line in sections.get("text", []):
        # The retail CUT files contain a few unclosed comments. Displayed text
        # comes from the GXT table and only the key/timing are needed here.
        match = re.match(r"(\d+)\s+(\d+)\s+(\w+)\s+\{\s*:(\w+)\]", line)
        if not match:
            raise ValueError(f"Malformed CUT caption {line}")
        start, finish, key, table = match.groups()
        cues.append(dict(start=int(start), finish=int(finish), key=key, table=table, text=gxt[table][key]))
    return dict(offset=list(map(float, offset[1:])), models=models, subtitles=cues,
                motion=sections.get("motion", []))


def camera_tracks(blob):
    if blob[:4] != b"MAC\0":
        raise ValueError("Invalid CAM header")
    tracks = []
    for offset, width in zip(struct.unpack_from("<4I", blob, 32), (4, 4, 10, 10)):
        count, = struct.unpack_from("<f", blob, offset)
        if count < 1 or int(count) != count:
            raise ValueError(f"Invalid CAM key count {count}")
        end = offset + 4 + int(count) * width * 4
        track = list(struct.iter_unpack(f"<{width}f", blob[offset + 4:end]))
        tracks.append(track)
    return tracks


def encode_stream(source, output, ffmpeg):
    # Both IOP cutscene stream banks use 32 kHz stereo PS-ADPCM,
    # alternating 8192-byte left/right blocks, with no VAG header.
    interleave = 8192
    raw = source.read_bytes()
    if len(raw) % (2 * interleave):
        raise ValueError(f"Unaligned stereo source {source}")
    with tempfile.TemporaryDirectory() as temporary:
        args = [ffmpeg, "-hide_banner", "-loglevel", "error", "-y"]
        for channel in range(2):
            path = Path(temporary) / f"{channel}.vag"
            header = struct.pack(">4sIIII28x", b"VAGp", 32, 0, len(raw) // 2, 32000)
            with path.open("wb") as file:
                file.write(header)
                for offset in range(channel * interleave, len(raw), interleave * 2):
                    file.write(raw[offset:offset + interleave])
            args.extend(("-i", str(path)))
        args.extend(("-filter_complex", "[0:a][1:a]join=inputs=2:channel_layout=stereo:map=0.0-FL|1.0-FR",
                     "-c:a", "libvorbis", "-q:a", "5", str(output)))
        subprocess.run(args, check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("disc", type=Path, help="US PS2 disc directory with decompiled MAIN.txt")
    parser.add_argument("--output", type=Path, default=RESOURCE)
    parser.add_argument("--ffmpeg", default=shutil.which("ffmpeg"))
    args = parser.parse_args()
    ffmpeg = args.ffmpeg
    if not ffmpeg:
        from imageio_ffmpeg import get_ffmpeg_exe
        ffmpeg = get_ffmpeg_exe()
    gxt = read_gxt((args.disc / "AMERICAN.GXT").read_bytes())
    catalog = load_catalog((args.disc / "MAIN.txt").read_text("cp1252"), gxt)
    data = args.output / "data"
    data.mkdir(parents=True, exist_ok=True)
    (args.output / "audio").mkdir(exist_ok=True)
    archive = (args.disc / "PS2/MOCAPPS2.IMG").read_bytes()
    files = {}
    for offset, sectors, name in struct.iter_unpack("<II24s", (args.disc / "PS2/MOCAPPS2.DIR").read_bytes()):
        files[name.split(b"\0")[0].decode()] = memoryview(archive)[offset * 2048:(offset + sectors) * 2048]
    sources = {file.stem: file for bank in ("CUTSCENE", "CUTSCN2")
               for file in (args.disc / "AUDIO" / bank).glob("*.VB")}
    jobs = []
    for entry in catalog:
        name = entry["name"]
        scene = cut_data(bytes(files[name + ".CUT"]), gxt)
        scene["camera"] = camera_tracks(files[name + ".CAM"])
        (args.output / entry["data"]).write_text(json.dumps(scene, ensure_ascii=False, separators=(",", ":"),
                                                            allow_nan=False) + "\n", encoding="utf-8")
        stream = name.replace("PHILA", "PHIA").replace("RENIC", "RENC")
        jobs.append((sources[stream], args.output / entry["audio"]))
    with ThreadPoolExecutor(max_workers=4) as pool:
        futures = [pool.submit(encode_stream, source, target, ffmpeg) for source, target in jobs]
        for future in futures:
            future.result()
    lines = ["-- Generated from US PS2 MAIN.txt and AMERICAN.GXT by tools/import_cutscene.py.",
             "CutsceneCatalog = {"]
    for record in catalog:
        fields = ", ".join(f"{key}={json.dumps(value, ensure_ascii=False)}" for key, value in record.items())
        lines.append("    {" + fields + "},")
    lines.append("}")
    (data / "catalog.lua").write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"Imported {len(catalog)} television scenes into {args.output}")


if __name__ == "__main__":
    main()
