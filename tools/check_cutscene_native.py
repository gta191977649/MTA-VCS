"""Check native movie cast assets against the US PS2 CUT and ANIM archives."""

import argparse
from collections import Counter
import json
from pathlib import Path
import re
import struct
import subprocess
import tempfile
import zlib

import numpy as np


RESOURCE = Path(__file__).resolve().parents[1] / "mods/deathmatch/resources/[feature]/cutscene"


def text(raw):
    return raw.partition(b"\0")[0].decode("ascii").lower()


def chunks(blob):
    pos = 0
    while pos < len(blob):
        kind, size, _ = struct.unpack_from("<III", blob, pos)
        start, end = pos + 12, pos + 12 + size
        assert end <= len(blob)
        yield kind, blob[start:end]
        pos = end
    assert pos == len(blob)


def part(blob, kind):
    return next(data for tag, data in chunks(blob) if tag == kind)


def palettes(clump):
    for entry, extension in chunks(part(clump, 14)):
        if entry != 3:
            continue
        for plugin, info in chunks(extension):
            if plugin == 0x11E:
                count, = struct.unpack_from("<i", info, 8)
                if count:
                    return {tag: slot for tag, slot, _ in struct.iter_unpack("<iii", info[20:20+count*12])}
    return {}


def geometries(clump):
    return [geometry for kind, geometry in chunks(part(clump, 26)) if kind == 15]


def skin_arrays(geometry):
    skin = part(part(geometry, 3), 0x116)
    n, = struct.unpack_from("<I", part(geometry, 1), 8)
    offset = 4 + skin[1]
    slots = np.frombuffer(skin, "u1", n*4, offset)
    weights = np.frombuffer(skin, "<f4", n*4, offset+n*4)
    matrices = np.frombuffer(skin, "<f4", 16*skin[0], offset+n*20).reshape(-1, 16)
    return slots, weights, matrices


def frame_tree(clump):
    header, *nodes = chunks(part(clump, 14))
    frames = []
    for index, (_, ext) in enumerate(nodes):
        cursor = 4 + index*56
        parent, = struct.unpack_from("<i", header[1], cursor+48)
        matrix = np.eye(4)
        matrix[:, :3] = np.frombuffer(header[1], "<f4", 12, cursor).reshape(4, 3)
        tag = next((struct.unpack_from("<i", data, 4)[0] for k, data in chunks(ext) if k == 0x11E), None)
        frames.append((tag, parent, matrix.T))
    return frames


def positions(frames, tracks, tick):
    matrices, xyz = [], {}
    for tag, parent, matrix in frames:
        mat = matrix.copy()
        if tag in tracks:
            times, rotation, translation = tracks[tag]
            left = max(0, np.searchsorted(times, tick, side="right")-1)
            right = min(left+1, len(times)-1)
            fraction = np.clip((tick-times[left])/(times[right]-times[left]), 0, 1) if left != right else 0
            first, second = rotation[left], rotation[right]
            first, second = first/np.linalg.norm(first), second/np.linalg.norm(second)
            dot = first @ second
            second = second if dot >= 0 else -second
            angle = np.arccos(np.clip(abs(dot), 0, 1))
            q = ((1-fraction)*first + fraction*second if angle < 1e-6 else
                 np.sin((1-fraction)*angle)*first + np.sin(fraction*angle)*second)
            x, y, z, w = q/np.linalg.norm(q)
            mat[:3, :3] = ((1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w)),
                           (2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w)),
                           (2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)))
            if translation is not None:
                mat[:3, 3] = (1-fraction)*translation[left] + fraction*translation[right]
        world = matrices[parent] @ mat if parent >= 0 else mat
        matrices.append(world)
        if tag is not None:
            xyz[tag] = world[:3, 3]
    return xyz


def compare_pose(model, original_frames, source, animation, move, probe_ticks, pairs):
    exported = frame_tree(part(memoryview((RESOURCE/"actors/model"/f"{model}.dff").read_bytes()), 16))
    src = {tag: (sample_ticks(values, 60), values[:, :4].astype(float),
                 values[:, 5:].astype(float) if values.shape[1] == 8 else None) for tag, values in source.items()}
    dst = {tag: (keys[:, 4], keys[:, :4].astype(float)/4096,
                 keys[:, 5:].astype(float)/1024 if keys.shape[1] == 8 else None) for tag, keys in animation.items()}
    root_ticks, payload = move
    for tick in probe_ticks:
        expected, actual = positions(original_frames, src, tick), positions(exported, dst, tick)
        root = np.array([np.interp(tick*2, root_ticks, axis) for axis in payload[:, 4:].T])
        for src_tag, dst_tag in pairs:
            error = np.linalg.norm(actual[dst_tag] + root - expected[src_tag])
            assert error < .02, (model, src_tag, tick, error)
    if 24 in expected and 5 in expected:
        return np.linalg.norm(expected[24] - expected[5])


def check_mesh_binding(model, orig, mapping):
    from import_cutscene_actors import skin_tag_map
    from vcs_model_assets import SA_PED_BONES

    base = RESOURCE / "actors/model" / model
    output = part(memoryview(base.with_suffix(".dff").read_bytes()), 16)
    kind = json.loads(base.with_suffix(".json").read_text("utf8"))["kind"]
    old, new = palettes(orig), palettes(output)
    authored_meshes, meshes = geometries(orig), geometries(output)
    assert len(authored_meshes) == len(meshes)
    vertices = 0
    for before, after in zip(authored_meshes, meshes):
        assert part(before, 1)[4:16] == part(after, 1)[4:16], model
        assert part(before, 8) == part(after, 8), model
        if kind == "ped":
            assert list(new.items()) == [(tag, i) for i, (tag, _) in enumerate(SA_PED_BONES)], model
            old_slots, old_weights, old_bind = skin_arrays(before)
            new_slots, new_weights, new_bind = skin_arrays(after)
            matrix_flags = new_bind.view('<u4')[:, 3::4]
            assert np.all(matrix_flags == [0, 0, 0, 0x3f800000]), (model, 'RwMatrix padding')
            reduced = skin_tag_map(old)
            lookup = np.array([new[reduced.get(tag, 0)] for tag, _ in sorted(old.items(), key=lambda pair: pair[1])])
            for tag in mapping:
                if tag not in old:
                    continue
                source = old_bind[old[tag]].reshape(4, 4)[:, :3]
                converted = new_bind[new[mapping[tag]]].reshape(4, 4)[:, :3]
                assert np.allclose(source, converted, atol=1e-4), (model, tag)
            n = len(new_slots)//4
            vertex = np.repeat(np.arange(n), 4)
            expected, actual = np.zeros((n, 32)), np.zeros((n, 32))
            weighted = old_weights > 0
            np.add.at(expected, (vertex[weighted], lookup[old_slots[weighted]]), old_weights[weighted])
            np.add.at(actual, (vertex, new_slots), new_weights)
            assert np.allclose(expected, actual, atol=1e-6), model
            vertices += n
    return vertices


def read_dff(path, kind):
    clump = part(memoryview(path.read_bytes()), 16)
    frames = list(chunks(part(clump, 14)))
    frame_count, = struct.unpack_from("<I", frames[0][1])
    assert len(frames) == frame_count + 1
    tags = set()
    palette = {}
    for i, (_, ext) in enumerate(frames[1:]):
        parent, = struct.unpack_from("<i", frames[0][1], 4 + 56*i + 48)
        assert -1 <= parent < i
        for plugin, info in chunks(ext):
            if plugin == 0x11E:
                _, tag, count = struct.unpack_from("<iii", info)
                assert tag not in tags
                tags.add(tag)
                if count:
                    assert not palette
                    for bone, index, _ in struct.iter_unpack("<iii", info[20:20 + 12*count]):
                        assert bone not in palette
                        palette[bone] = index
    assert (kind == "ped") == bool(palette), path
    if palette:
        assert set(palette) == tags and set(palette.values()) == set(range(len(palette))), path
    for group, geometry in chunks(part(clump, 26)):
        if group != 15:
            continue
        vertex_count = struct.unpack_from("<I", part(geometry, 1), 8)[0]
        skins = [v for k, v in chunks(part(geometry, 3)) if k == 0x116]
        assert bool(skins) == bool(palette), path
        if skins:
            skin, = skins
            count, used, max_weights, _ = skin[:4]
            assert count == len(palette) and 0 < max_weights <= 4
            cursor = 4 + used
            ids = np.frombuffer(skin, "u1", vertex_count*4, cursor)
            weights = np.frombuffer(skin, "<f4", vertex_count*4, cursor+vertex_count*4)
            assert np.all(ids[weights > 0] < count), path
            assert np.allclose(weights.reshape(-1, 4).sum(axis=1), 1, atol=.01), path
    return tags


def read_ifp(path):
    blob = path.read_bytes()
    magic, size, _, count = struct.unpack_from("<4sI24sI", blob)
    assert magic == b"ANP3" and size == len(blob) - 8
    pos, clips = 36, {}
    for _ in range(count):
        raw, bones, expected_bytes, _ = struct.unpack_from("<24siii", blob, pos)
        pos += 36
        name = text(raw)
        assert name not in clips
        tracks, frame_bytes = {}, 0
        for _ in range(bones):
            _, kind, keys, tag = struct.unpack_from("<24siii", blob, pos)
            pos += 36
            assert kind in (3, 4) and keys > 0 and tag not in tracks
            columns = 8 if kind == 4 else 5
            samples = np.frombuffer(blob, "<i2", keys*columns, pos).reshape(-1, columns)
            assert np.all(np.diff(samples[:, 4].astype(int)) >= 0)
            assert np.allclose(np.linalg.norm(samples[:, :4].astype(float)/4096, axis=1), 1, atol=.001)
            tracks[tag] = samples
            pos += samples.nbytes
            frame_bytes += samples.nbytes
        assert frame_bytes == expected_bytes
        clips[name] = tracks
    assert pos == len(blob)
    return clips


def roots(path):
    blob = path.read_bytes()
    assert blob[:4] == b"CSM1"
    count, = struct.unpack_from("<H", blob, 4)
    clips, pos = {}, 6
    for _ in range(count):
        end = blob.index(0, pos)
        name = text(blob[pos:end])
        tracks, tag, keys, stride = struct.unpack_from("<HHHB", blob, end + 1)
        assert name not in clips and tracks == 1 and tag == 0 and stride in (10, 16)
        pos = end + 8
        raw = np.frombuffer(blob, "<u2", keys*stride//2, pos).reshape(keys, -1)
        clips[name] = raw[:, 0].astype(int), raw[:, 1:].view("<f2")
        pos += keys*stride
    assert pos == len(blob)
    return clips


def original_trees(data):
    clips = {}
    for i in range(32, len(data), 4):
        loc, = struct.unpack_from("<I", data, i)
        if not 32 <= loc <= len(data)-36:
            break
        seq, name, count, duration = struct.unpack_from("<I24sHxxf", data, loc)
        if not (32 <= seq < len(data) and 0 < count <= 256):
            break
        tracks = {}
        for j in range(count):
            flags, n, offset, tag, _ = struct.unpack_from("<HHIHH", data, seq+j*12)
            if n and flags & 1:
                width = 8 if flags & 2 else 5
                assert tag not in tracks
                tracks[tag] = np.frombuffer(data, "<f2", n*width, offset).reshape(n, width)
        clips[text(name)] = duration, tracks
    return clips


def original_cast(data):
    lines = data[32:].partition(b"\0")[0].decode("cp1252").lower().splitlines()
    start = next(i for i, line in enumerate(lines) if line.strip() == "model") + 1
    result = []
    for line in lines[start:]:
        if line.strip() == "end":
            return result
        if line.strip():
            _, model, clip = line.split(",")
            result.append((model.strip(), clip.strip()))
    raise ValueError("Unterminated CUT model section")


def sample_ticks(samples, rate):
    return np.cumsum(samples[:, 4].astype(float))*rate


def check_root(actual, source, end_tick):
    ticks, payload = actual
    expected = np.rint(sample_ticks(source, 120)).astype(int)
    assert ticks[-1] == end_tick*2 and len(ticks) >= len(expected)
    assert np.array_equal(ticks[:len(expected)], expected)
    q = source[:, :4].astype(float)
    q /= np.linalg.norm(q, axis=1)[:, None]
    assert np.allclose(payload[:len(q), :4], q, atol=.0005)
    if source.shape[1] == 8:
        assert np.array_equal(payload[:len(q), 4:], source[:, 5:])
    else:
        assert not payload[:len(q), 4:].any()
    assert np.all(payload[len(q):] == payload[len(q)-1])


def original_models(disc, converter, models):
    from import_cutscene_actors import model_tag_map

    game = zlib.decompress((disc / "PS2/GAME.DTZ").read_bytes())
    bindings, vertices, reference_frames = {}, 0, {}
    with tempfile.TemporaryDirectory() as folder, (disc / "GTA3PS2.IMG").open("rb") as archive:
        work = Path(folder)
        game_file, mdl, dff = (work / name for name in ("game.dat", "model.mdl", "model.dff"))
        game_file.write_bytes(game)
        for model in models:
            marker = re.search(re.escape(model.encode()) + b"\0mdl\0", game, re.I)
            sector, count = struct.unpack_from("<II", game, marker.start() - 8)
            archive.seek(sector * 2048)
            mdl.write_bytes(archive.read(count*2048))
            subprocess.run([str(converter), "-v", "36003", "-g", str(game_file), str(mdl), str(dff)],
                           check=True, capture_output=True)
            clump = part(memoryview(dff.read_bytes()), 16)
            tags = {struct.unpack_from("<i", info, 4)[0] for k, ext in chunks(part(clump, 14)) if k == 3
                    for p, info in chunks(ext) if p == 0x11E}
            bindings[model] = model_tag_map(tags) if tags else {0: 0}
            vertices += check_mesh_binding(model, clump, bindings[model])
            reference_frames[model] = frame_tree(clump)
    return bindings, vertices, reference_frames


def check_pose(animation, tracks, mapping, kind):
    matched = 0
    for tag, source in tracks.items():
        if tag != 0 and (kind == "object" or tag not in mapping):
            continue
        samples = animation[mapping.get(tag, tag)]
        # SA clavicles are children of the neck. These two local tracks are
        # retargeted at 60 Hz and are verified through their world transforms.
        if tag in (21, 31) and {1, 2, 3, 4, 5, 41, 51} <= mapping.keys():
            assert samples.shape[1] == 8 and (np.diff(samples[:, 4]) == 1).all()
            matched += 1
            continue
        times = sample_ticks(source, 60)
        ticks = samples[:, 4].astype(int)
        assert (np.diff(ticks) > 0).all() and ticks[0] == 0, tag
        assert np.isin(np.unique(np.r_[np.floor(times), np.ceil(times)]), ticks).all(), tag
        left = np.maximum(0, times.searchsorted(ticks, side="right") - 1)
        right = np.minimum(left + 1, len(times) - 1)
        delta = times[right] - times[left]
        t = np.clip(np.divide(ticks-times[left], delta, out=np.zeros_like(delta), where=delta>0), 0, 1)[:,None]
        q = source[:, :4].astype(float)
        q /= np.linalg.norm(q, axis=1)[:, None]
        a, b = q[left], q[right]
        dot = (a*b).sum(axis=1, keepdims=True)
        b = np.where(dot < 0, -b, b)
        angle = np.arccos(np.clip(abs(dot), 0, 1))
        q = np.where(angle < 1e-6, (1-t)*a + t*b, np.sin((1-t)*angle)*a + np.sin(t*angle)*b)
        q /= np.linalg.norm(q, axis=1, keepdims=True)
        got = samples[:, :4].astype(float)/4096
        got *= np.where((q*got).sum(axis=1) < 0, -1, 1)[:, None]
        assert np.allclose(q, got, atol=.000125), tag
        if tag == 0:
            assert samples.shape[1] == 8 and not samples[:, 5:].any()
        elif source.shape[1] == 8:
            xyz = (1-t)*source[left, 5:] + t*source[right, 5:]
            assert np.allclose(samples[:, 5:]/1024, xyz, atol=.00049), tag
        matched += 1
    return matched


def check(disc, converter):
    archive = (disc / "PS2/MOCAPPS2.IMG").read_bytes()
    entries = {text(name): archive[s*2048:(s+n)*2048] for s, n, name in
               struct.iter_unpack("<II24s", (disc / "PS2/MOCAPPS2.DIR").read_bytes())}
    cast_dir = RESOURCE / "actors"
    tally, skeletons = Counter(), {}
    bindings, weighted_vertices, reference_frames = original_models(disc, converter, {
        model for cut, data in entries.items() if cut.endswith(".cut") and cut != "intro.cut"
        for model, _ in original_cast(data)})
    for cut, data in entries.items():
        if not cut.endswith(".cut") or cut == "intro.cut":
            continue
        stem = cut[:-4]
        scene = json.loads((RESOURCE / f"data/{stem}.json").read_text("utf8"))
        actors = original_cast(data)
        assert actors == [(row["model"].lower(), row["animation"].lower()) for row in scene["models"]], stem
        files = cast_dir / "motion"
        poses = read_ifp(files / (stem+".ifp"))
        moves = roots(files / (stem+".bin"))
        original = original_trees(entries[stem+".anim"])
        assert set(moves) == {clip for _, clip in actors}, stem
        assert set(poses) == set(moves)
        for model, clip in actors:
            base = cast_dir / "model" / model
            if model not in skeletons:
                kind = json.loads(base.with_suffix(".json").read_text("utf8"))["kind"]
                assert kind in ("ped", "object")
                assert base.with_suffix(".txd").is_file()
                skeletons[model] = kind, read_dff(base.with_suffix(".dff"), kind)
            kind, tags = skeletons[model]
            duration, tracks = original[clip]
            try:
                animation = poses[clip]
                mapping = bindings[model]
                if kind == "ped":
                    assert set(mapping.values()) <= tags
                end_tick = max(round(duration*60), *(int(np.ceil(sample_ticks(keys, 60)[-1]))
                               for tag, keys in tracks.items() if tag == 0 or (kind == "ped" and tag in mapping)))
                check_root(moves[clip], tracks[0], end_tick)
                assert len(animation) == 64 and max(samples[-1, 4] for samples in animation.values()) == end_tick
                tally["compared pose tracks"] += check_pose(animation, tracks, mapping, kind)
                if kind == "ped":
                    assert tags <= animation.keys()
                else:
                    assert not (tracks.keys() & mapping.keys()) - {0}
                if kind == "ped" and {1, 2, 3, 4, 5, 41, 51} <= mapping.keys():
                    probes = [round(end_tick*f/2)*2+1 for f in (.1, .5, .9)]
                    if stem == "jera1":
                        probes.append(360)
                    body = (5, 21, 22, 23, 24, 31, 32, 33, 34, 41, 42, 43, 51, 52, 53)
                    separation = compare_pose(model, reference_frames[model], tracks, animation, moves[clip],
                                              probes, [(tag, tag) for tag in body])
                    tally["body poses"] += len(probes)
                    if stem == "jera1":
                        print(f"JERA1 {model} at 6.00 s: source wrist/head separation {separation:.3f} m")
                elif kind == "ped":
                    probes = [round(end_tick*f/2)*2 for f in (.1, .5, .9)]
                    compare_pose(model, reference_frames[model], tracks, animation, moves[clip],
                                 probes, [(tag, mapped) for tag, mapped in mapping.items() if tag != 0])
                    tally["articulated prop poses"] += len(probes)
            except (AssertionError, KeyError) as exc:
                raise AssertionError(f"{stem}: {model}/{clip}: {exc}") from exc
            tally[kind] += 1
            tally["source tracks"] += len(tracks)
            tally["source keys"] += sum(map(len, tracks.values()))
        tally["scenes"] += 1
    assert tally["scenes"] == 48 and len(skeletons) == 69 and tally["ped"] + tally["object"] == 206
    print(f"Verified {len(skeletons)} DFF models, {weighted_vertices} weighted vertices, {dict(tally)}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("disc", type=Path)
    parser.add_argument("converter", type=Path)
    args = parser.parse_args()
    check(args.disc, args.converter.resolve())
