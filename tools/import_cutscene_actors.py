"""Import SLUS-21590 cutscene object models, skin bindings and animation keys."""

import argparse
import json
import re
import struct
import subprocess
import tempfile
import zlib
from pathlib import Path

import numpy as np
from vcs_model_assets import (
    build_texture_dictionary,
    chunks,
    native_textures,
    rw_chunk,
    vehicle_material_textures,
    vehicle_native_raster,
)
from vcs_traffic_animations import FRAME, TRACK, TREE, name_of, u32, write_ifp

ROOT = Path(__file__).resolve().parents[1] / "mods/deathmatch/resources/[feature]/cutscene/actors"
IDENTITY = struct.pack("<12fiI", 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, -1, 0)


def field(data, start, end, kind):
    return next((a, b) for t, a, b in chunks(data, start, end) if t == kind)


def transform(matrix):
    """Convert a RenderWare row-vector affine matrix to xyzw and translation."""
    r = matrix[:3, :3].T
    # Select the largest quaternion component to stay stable at 180 degrees.
    from_diag = np.array([1 + 2 * r[i, i] - np.trace(r) for i in range(3)] + [1 + np.trace(r)])
    i = int(np.argmax(from_diag))
    q = np.zeros(4)
    q[i] = np.sqrt(max(0.0, from_diag[i])) / 2
    if i == 3:
        q[:3] = [r[2, 1] - r[1, 2], r[0, 2] - r[2, 0], r[1, 0] - r[0, 1]]
        q[:3] /= 4 * q[3]
    else:
        j, k = (i + 1) % 3, (i + 2) % 3
        q[j] = (r[i, j] + r[j, i]) / (4 * q[i])
        q[k] = (r[i, k] + r[k, i]) / (4 * q[i])
        q[3] = (r[k, j] - r[j, k]) / (4 * q[i])
    return [round(float(v), 7) for v in [*(q / np.linalg.norm(q)), *matrix[3, :3]]]


# MTA's animation association mask uses the fixed slots in CClientIFP.
# Fill inactive slots as phill_concert does, so native GTA applies the entire
# association to VCS clumps whose traversal order differs from an SA ped.
BASE = (
    0,
    1,
    2,
    3,
    4,
    5,
    8,
    6,
    7,
    31,
    32,
    33,
    34,
    35,
    36,
    21,
    22,
    23,
    24,
    25,
    26,
    302,
    301,
    201,
    41,
    42,
    43,
    44,
    51,
    52,
    53,
    54,
)
EXTRA = (28, 29, 30, 38, 39, 40, 303, 304, 305, 306, 307, *range(5001, 5022))
MTA_BONES = BASE + EXTRA


def skeleton(data):
    start, end = field(data, 12, len(data), 14)
    header, *extensions = list(chunks(data, start, end))
    base = header[1] + 4
    frames, tags, indices = [], {}, {}
    for i, (_, a, b) in enumerate(extensions):
        mat = np.eye(4)
        mat[:, :3] = np.frombuffer(data, "<f4", 12, base + i * 56).reshape(4, 3)
        parent = struct.unpack_from("<i", data, base + 56 * i + 48)[0]
        plugins = {k: data[s:e] for k, s, e in chunks(data, a, b)}
        tag = None
        if 0x11E in plugins:
            hanim = plugins[0x11E]
            _, tag, count = struct.unpack_from("<3i", hanim)
            tags[tag] = i
            if count:
                indices = {t: idx for t, idx, flags in struct.iter_unpack("<iii", hanim[20:])}
        frames.append((tag, parent, mat, plugins))
    return frames, tags, indices


def model_tag_map(tags):
    tags = set(tags)
    if {1, 2, 3, 4, 5, 41, 51} <= tags:
        direct = {t: t for t in tags & set(BASE) if t not in (44, 54)}
        replacements = {44: 6, 54: 7, 2001: 44, 2002: 54}
        direct.update({t: b for t, b in replacements.items() if t in tags})
        return direct
    # Choose independent vanilla SA branches for animated vehicle components.
    # Bobcat's two child joints remain below its authored moving parent.
    if 51 in tags:
        mapping = {0: 0, 1: 5, 31: 8, 2002: 6, 51: 43, 2000: 53, 2001: 24, 2: 34}
    elif 34 in tags:
        mapping = {0: 0, 5: 5, 31: 34, 34: 24, 2000: 43}
    else:
        mapping = {0: 0, 2: 5, 21: 24, 31: 34, 2000: 43}
    return {t: mapping[t] for t in tags if t in mapping}


def skin_tag_map(tags):
    mapping = model_tag_map(tags)
    if 41 in tags and 51 in tags:
        # SA supplies the head, jaw and both brow joints. Keep eyebrow and
        # lower-mouth influences on those moving joints; attach stationary
        # detail (eyes, upper lips, cheeks) to the head.
        detail = {45: 6, 55: 7, 38: 8, 39: 8, 47: 8, 48: 8, 28: 8, 29: 8, 57: 8, 58: 8, 2000: 0}
        return {t: mapping.get(t, detail.get(t, 5)) for t in tags}
    return mapping


def build_rigid(data, frames):
    geom_start, geom_end = field(data, 12, len(data), 26)
    geometries, atoms = [], []
    for kind, a, b in chunks(data, 12, len(data)):
        if kind == 20:
            f, g = struct.unpack_from("<2I", data, a + 12)
            atoms.append((f, g))
    for idx, (_, lo, hi) in enumerate(n for n in chunks(data, geom_start, geom_end) if n[0] == 15):
        a, b = field(data, lo, hi, 1)
        geo = bytearray(data[a:b])
        flags, nt, nv, nm = struct.unpack_from("<4I", geo)
        uvsets = flags >> 16 & 255
        pos = 16 + (4 * nv if flags & 8 else 0) + 8 * uvsets * nv + 8 * nt
        ext, e = field(data, lo, hi, 3)
        plugins = {t: data[s:e] for t, s, e in chunks(data, ext, e)}
        if 0x116 in plugins:
            skin = plugins.pop(0x116)
            inv = np.frombuffer(skin, "<f4", 16, 4 + skin[1] + 20 * nv).reshape(4, 4)
            # With only root motion, inverseBind[root] moves the whole mesh
            # into root-local space; all descendant bind transforms cancel.
            local = inv
        else:
            frame = next(f for f, g in atoms if g == idx)
            local = np.eye(4)
            while frame >= 0:
                _, parent, mat, _ = frames[frame]
                local = local @ mat
                frame = parent
        for _ in range(nm):
            center = np.frombuffer(geo, "<f4", 3, pos)
            center[:] = center @ local[:3, :3] + local[3, :3]
            has_pts, has_normals = struct.unpack_from("<2I", geo, pos + 16)
            pos += 24
            if has_pts:
                pts = np.frombuffer(geo, "<f4", 3 * nv, pos).reshape(-1, 3)
                pts[:] = pts @ local[:3, :3] + local[3, :3]
                pos += 12 * nv
            if has_normals:
                normals = np.frombuffer(geo, "<f4", 3 * nv, pos).reshape(-1, 3)
                normals[:] = normals @ local[:3, :3]
                pos += 12 * nv
        assert pos == len(geo)
        mats, me = field(data, lo, hi, 8)
        geometries.append(
            rw_chunk(
                15,
                rw_chunk(1, geo)
                + data[mats - 12 : me]
                + rw_chunk(3, b"".join(rw_chunk(k, v) for k, v in plugins.items())),
            )
        )
    fl = rw_chunk(14, rw_chunk(1, struct.pack("<I", 1) + IDENTITY) + rw_chunk(3, b""))
    gl = rw_chunk(26, rw_chunk(1, struct.pack("<I", len(geometries))) + b"".join(geometries))
    atomics = b"".join(
        rw_chunk(20, rw_chunk(1, struct.pack("<4I", 0, g, 5, 0)) + rw_chunk(3, b"")) for _, g in atoms
    )
    return rw_chunk(
        16, rw_chunk(1, struct.pack("<3I", len(atoms), 0, 0)) + fl + gl + atomics + rw_chunk(3, b"")
    )


def donor_nodes():
    bank = ROOT.parents[2] / "[traffic]/npchlc_traffic/ped_models/street.img"
    d = bank.read_bytes()
    for sec, count, _, raw in struct.iter_unpack("<IHH24s", d[8 : 8 + 32 * u32(d, 4)]):
        if name_of(raw).endswith(".dff"):
            raw = d[sec * 2048 : (sec + count) * 2048]
            frames, tags, _ = skeleton(raw[: 12 + u32(raw, 4)])
            if set(BASE) <= set(tags):
                break
    else:
        raise ValueError("SA pedestrian reference hierarchy missing")
    result = {}
    for tag, i in tags.items():
        _, p, mat, plugs = frames[i]
        while p >= 0 and frames[p][0] is None:
            p = frames[p][1]
        result[tag] = (frames[p][0] if p >= 0 else None, mat, plugs[0x253F2FE])
    return result


def build_ped(data, frames, tags, old_indices, mapping, donor):
    from vcs_model_assets import SA_PED_BONES

    # CPed's stock associations carry 32 frame update nodes. Both traversal
    # and matrix order must agree with that ABI, including the three unused
    # torso bones. An extended PS2 face clump overruns the stock association.
    assert [t for t, _ in SA_PED_BONES] == list(BASE)
    original_for = {sa: source for source, sa in mapping.items()}
    body = {1, 2, 3, 4, 5, 41, 51} <= tags.keys()
    geometry_start, geometry_end = field(data, 12, len(data), 26)
    first_geo = field(data, geometry_start, geometry_end, 15)
    first_skin = field(data, *field(data, *first_geo, 3), 0x116)
    skin = data[first_skin[0] : first_skin[1]]
    verts = u32(data, field(data, *first_geo, 1)[0] + 8)
    old_inv = (
        np.frombuffer(skin, "<f4", 16 * len(old_indices), 4 + skin[1] + 20 * verts)
        .reshape(-1, 4, 4)
        .astype(float)
    )
    old_inv[:, :, 3] = (0, 0, 0, 1)
    original_bind = np.linalg.inv(old_inv)
    bind, world, inverses = {}, {}, []
    ids = {tag: idx for idx, (tag, _) in enumerate(SA_PED_BONES)}
    hierarchy = struct.pack("<5I", 256, 0, 32, 0x3000, 36) + b"".join(
        struct.pack("<3i", tag, ids[tag], flags) for tag, flags in SA_PED_BONES
    )
    frame_records = [IDENTITY, struct.pack("<12fiI", 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 0, 0)]
    extensions = [rw_chunk(3, rw_chunk(0x253F2FE, n)) for n in (b"scene_root", b"cutscene_mesh")]
    source_local = {}
    for tag in BASE:
        parent, donor_local, node_name = donor[tag]
        source = original_for.get(tag)
        if source is not None:
            world[tag] = original_bind[old_indices[source]]
            local = world[tag] @ np.linalg.inv(world[parent]) if parent is not None else world[tag]
            i = tags[source]
            source_parent = frames[i][1]
            while source_parent >= 0 and frames[source_parent][0] is None:
                source_parent = frames[source_parent][1]
            parent_tag = frames[source_parent][0] if source_parent >= 0 else None
            source_matrix = (
                world[tag] @ old_inv[old_indices[parent_tag]] if parent_tag in old_indices else world[tag]
            )
            source_local[source] = transform(source_matrix)
        else:
            local = donor_local if body else np.eye(4)
            world[tag] = local @ world[parent] if parent is not None else local
        inv = np.linalg.inv(world[tag]).astype("<f4")
        # RenderWare reads column four as integer matrix flags/padding. A
        # numerical inverse can leave tiny residuals (or negative zero) here.
        # Their IEEE bits can select an invalid optimized RwMatrixInvert path.
        inv[:, 3] = (0, 0, 0, 1)
        inverses.append(inv.tobytes())
        bind[tag] = transform(local)[:4]
        frame_records.append(
            struct.pack("<12fiI", *local[:, :3].ravel(), 0 if parent is None else 2 + ids[parent], 0)
        )
        hanim = hierarchy if tag == 0 else struct.pack("<3i", 256, tag, 0)
        extensions.append(rw_chunk(3, rw_chunk(0x11E, hanim) + rw_chunk(0x253F2FE, node_name)))
    # SA's HAnim parents are obtained from its push/pop traversal. The stored
    # frame transforms above use exactly the same donor parent relationships.
    fl = rw_chunk(
        14,
        rw_chunk(1, struct.pack("<I", len(frame_records)) + b"".join(frame_records)) + b"".join(extensions),
    )
    replacements = skin_tag_map(tags)
    lut = np.zeros(256, dtype=np.uint8)
    for t, original in old_indices.items():
        lut[original] = ids[replacements[t]]
    geometry = []
    for kind, a, b in chunks(data, geometry_start, geometry_end):
        if kind != 15:
            geometry.append(data[a - 12 : b])
            continue
        nv = u32(data, field(data, a, b, 1)[0] + 8)
        ext, end = field(data, a, b, 3)
        plugins = []
        for k, lo, hi in chunks(data, ext, end):
            if k != 0x116:
                plugins.append(data[lo - 12 : hi])
                continue
            src = data[lo:hi]
            start = 4 + src[1]
            old_ids = np.frombuffer(src, np.uint8, 4 * nv, start).reshape(-1, 4)
            old_weights = np.frombuffer(src, "<f4", 4 * nv, start + 4 * nv).reshape(-1, 4)
            new_ids = lut[old_ids]
            weights = np.zeros((nv, 32), dtype=np.float32)
            for j in range(4):
                np.add.at(weights, (np.arange(nv), new_ids[:, j]), old_weights[:, j])
            selected = np.argsort(-weights, axis=1, kind="stable")[:, :4].astype(np.uint8)
            values = np.take_along_axis(weights, selected, axis=1)
            selected[values == 0] = 0
            used = np.unique(selected[values > 0])
            max_weights = int((values > 0).sum(axis=1).max())
            payload = (
                bytes([32, len(used), max_weights, 0])
                + used.tobytes()
                + selected.tobytes()
                + values.astype("<f4").tobytes()
                + b"".join(inverses)
                + bytes(12)
            )
            plugins.append(rw_chunk(0x116, payload))
        geometry.append(rw_chunk(15, data[a : ext - 12] + rw_chunk(3, b"".join(plugins)) + data[end:b]))
    gl = rw_chunk(26, b"".join(geometry))
    children = []
    for k, a, b in chunks(data, 12, len(data)):
        if k == 14:
            children.append(fl)
        elif k == 26:
            children.append(gl)
        elif k == 20:
            child = bytearray(data[a - 12 : b])
            struct.pack_into("<I", child, 24, 1)
            children.append(child)
        else:
            children.append(data[a - 12 : b])
    return rw_chunk(16, b"".join(children)), bind, source_local


def retarget_clavicles(tracks, source_local, end_tick):
    # VCS attaches the clavicles to the upper spine. SA attaches them to the
    # neck. Remove the sampled neck motion before storing the local clavicle.
    from vcs_traffic_animations import multiply, rotation_sampler

    neck = rotation_sampler(tracks[4])
    neck_pos = np.array(source_local[4][4:])
    for tag in (21, 31):
        rotation = rotation_sampler(tracks[tag])
        offset = np.array(source_local[tag][4:]) - neck_pos
        frames = []
        for tick in range(end_tick + 1):
            x, y, z, w = neck(tick)
            q = (-x, -y, -z, w)
            a, b, c = q[:3]
            px, py, pz = offset
            vx, vy, vz = 2 * (b * pz - c * py), 2 * (c * px - a * pz), 2 * (a * py - b * px)
            pos = (
                px + w * vx + b * vz - c * vy,
                py + w * vy + c * vx - a * vz,
                pz + w * vz + a * vy - b * vx,
            )
            frames.append((tick, multiply(q, rotation(tick)), tuple(pos)))
        tracks[tag] = frames


def read_clips(data, required):
    clips = {}
    for p in range(32, len(data), 4):
        tree = u32(data, p)
        if not 32 <= tree <= len(data) - TREE.size:
            break
        seq, raw, count, duration = TREE.unpack_from(data, tree)
        if not (32 <= seq < len(data) and 0 < count <= 256):
            break
        name = name_of(raw)
        if name not in required:
            continue
        tracks = {}
        for j in range(count):
            flags, n, offset, bone, _ = TRACK.unpack_from(data, seq + j * TRACK.size)
            if not flags & 1 or not n:
                continue
            tracks[bone] = (offset, n, FRAME[bool(flags & 2)])
        clips[name] = (duration, tracks)
    if set(required) != clips.keys():
        raise ValueError(f"Missing animations {required - clips.keys()}")
    return clips


def sample_ifp_track(times, rotations, positions):
    # ANP3 timestamps are integer 60 Hz ticks. Preserve the change in angular
    # velocity at each source key by sampling on both sides of it. Between
    # those ticks native GTA traverses the same shortest quaternion arc.
    ticks = np.unique(np.concatenate(([0], np.floor(times), np.ceil(times)))).astype(int)
    left = np.clip(np.searchsorted(times, ticks, side="right") - 1, 0, len(times) - 1)
    right = np.minimum(left + 1, len(times) - 1)
    span = times[right] - times[left]
    f = np.clip(np.divide(ticks-times[left], span, out=np.zeros_like(span), where=span>0), 0, 1)[:, None]
    a, b = rotations[left], rotations[right]
    dot = (a*b).sum(axis=1, keepdims=True)
    b = np.where(dot < 0, -b, b)
    angle = np.arccos(np.clip(np.abs(dot), 0, 1))
    # sinc also gives the linear limit when both orientations coincide.
    q = (1-f)*np.sinc((1-f)*angle/np.pi)*a + f*np.sinc(f*angle/np.pi)*b
    q /= np.linalg.norm(q, axis=1, keepdims=True)
    xyz = positions[left] + f*(positions[right]-positions[left])
    return list(zip(ticks.tolist(), map(tuple, q.tolist()), map(tuple, xyz.tolist())))


def animation_banks(data, actors, layouts):

    clips = read_clips(data, {c for _, c in actors})
    bank, roots = {}, []
    for name, (duration, source) in clips.items():
        model = max((m for m, c in actors if c == name), key=lambda m: len(layouts[m][1]))
        kind, mapping, bind, source_local = layouts[model]
        sequences = {}
        root_keys = []
        end_tick = round(duration * 60)
        for tag, (offset, n, layout) in source.items():
            if tag != 0 and (kind == "object" or tag not in mapping):
                continue
            keys = np.frombuffer(data, "<f2", n*layout.size//2, offset).reshape(n, -1).astype(float)
            times = np.cumsum(keys[:, 4])*60
            rotations = keys[:, :4]
            rotations /= np.linalg.norm(rotations, axis=1, keepdims=True)
            positions = keys[:, 5:]
            if tag == 0:
                root_keys = [(round(t*2), q, tuple(p)) for t, q, p in zip(times, rotations, positions)]
                positions = np.zeros((n, 3))
            frames = sample_ifp_track(times, rotations, positions)
            end_tick = max(end_tick, frames[-1][0])
            sequences[mapping.get(tag, tag)] = frames
        if not root_keys:
            raise ValueError(f"{name}: no root motion")
        if root_keys[-1][0] < end_tick*2:
            root_keys.append((end_tick*2, *root_keys[-1][1:]))
        keys = bytearray()
        for tick, rotation, pos in root_keys:
            keys.extend(struct.pack("<H7e", tick, *rotation, *(pos or [0, 0, 0])))
        roots.append(name.encode() + b"\0" + struct.pack("<HHHB", 1, 0, len(root_keys), 16) + keys)
        if {21, 31, 4, 41, 51} <= source_local.keys() and {21, 31, 4} <= sequences.keys():
            retarget_clavicles(sequences, source_local, end_tick)
        for tag in MTA_BONES:
            frames = sequences.get(tag)
            if frames:
                if frames[-1][0] < end_tick:
                    frames.append((end_tick, *frames[-1][1:]))
            else:
                q = bind.get(tag, (0, 0, 0, 1))
                sequences[tag] = [(0, q, ()), (end_tick, q, ())]
        bank[name] = sequences
    return write_ifp(bank, b"cutscene"), b"CSM1" + struct.pack("<H", len(roots)) + b"".join(roots)


def build(disc, converter):
    game = zlib.decompress((disc / "PS2/GAME.DTZ").read_bytes())
    archive = (disc / "GTA3PS2.IMG").read_bytes()
    mocap = (disc / "PS2/MOCAPPS2.IMG").read_bytes()
    directory = {
        name_of(raw): mocap[s * 2048 : (s + n) * 2048]
        for s, n, raw in struct.iter_unpack("<II24s", (disc / "PS2/MOCAPPS2.DIR").read_bytes())
    }
    motion, models = ROOT / "motion", ROOT / "model"
    motion.mkdir(parents=True, exist_ok=True)
    models.mkdir(parents=True, exist_ok=True)
    scenes, active = {}, {}
    for filename, data in directory.items():
        if not filename.endswith(".cut") or filename == "intro.cut":
            continue
        name = filename[:-4]
        cut = data[32:].partition(b"\0")[0].decode("latin1")
        lines = re.search(r"(?ims)^model\s*$(.*?)^end\b", cut).group(1).splitlines()
        actors = [line.lower().replace(" ", "").split(",")[1:3] for line in lines if "," in line]
        anim = directory[name + ".anim"]
        clips = read_clips(anim, {c for _, c in actors})
        for model, clip in actors:
            active.setdefault(model, set()).update(clips[clip][1])
        scenes[name] = (anim, actors)
    names = active.keys()
    layouts = {}
    donor = donor_nodes()
    textures = {
        offset: archive[offset : offset + u32(archive, offset + 8)]
        for offset in range(0, len(archive), 2048)
        if archive[offset : offset + 4] == b"xet\0"
    }
    with tempfile.TemporaryDirectory(prefix="vcs-cutscene-") as temp:
        work = Path(temp)
        game_file = work / "game.dat"
        game_file.write_bytes(game)

        def convert(data, ext, dest_ext):
            source, dest = work / ("source." + ext), work / ("result." + dest_ext)
            source.write_bytes(data)
            subprocess.run(
                [str(converter.resolve()), "-v", "36003", "-g", str(game_file), str(source), str(dest)],
                check=True,
                capture_output=True,
            )
            return dest.read_bytes()

        for name in sorted(names):
            entry = re.search(re.escape(name.encode()) + b"\0mdl\0", game, re.IGNORECASE)
            sector, count = struct.unpack_from("<II", game, entry.start() - 8)
            start = sector * 2048
            native = convert(archive[start : start + count * 2048], "mdl", "dff")
            frames, tags, indices = skeleton(native)
            mapping = model_tag_map(tags)
            ped = bool((set(tags) & active[name]) - {0})
            if ped:
                mesh, bind, source_local = build_ped(native, frames, tags, indices, mapping, donor)
            else:
                mesh, bind, source_local = build_rigid(native, frames), {}, {}
            layouts[name] = ("ped" if ped else "object", mapping, bind, source_local)
            (models / (name + ".dff")).write_bytes(mesh)
            (models / (name + ".json")).write_text(
                json.dumps({"kind": layouts[name][0]}, separators=(",", ":")), encoding="ascii"
            )
            needed = vehicle_material_textures(native)
            rasters = {}
            for offset in sorted(textures, key=lambda offset: abs(start - offset)):
                blob = textures[offset]
                if not any(key.encode() + b"\0" in blob.lower() for key in needed - rasters.keys()):
                    continue
                for key, raster in native_textures(convert(blob, "tex", "txd")).items():
                    if key in needed and key not in rasters:
                        rasters[key] = raster
                if rasters.keys() == needed:
                    break
            for key in sorted(needed - rasters.keys()):
                marker = game.find(key.encode() + b"\0")
                if marker >= 16:
                    rasters[key] = vehicle_native_raster(game, key, marker - 16)
            if needed - rasters.keys():
                raise ValueError(f"{name}: missing textures {needed - rasters.keys()}")
            (models / (name + ".txd")).write_bytes(build_texture_dictionary(rasters, bytes([2, 0])))
    for name in sorted(scenes, key=lambda key: (key != "jera1", key)):
        anim, actors = scenes[name]
        ifp, root = animation_banks(anim, actors, layouts)
        (motion / (name + ".ifp")).write_bytes(ifp)
        (motion / (name + ".bin")).write_bytes(root)
        print(name, flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("disc", type=Path)
    parser.add_argument("converter", type=Path)
    args = parser.parse_args()
    build(args.disc, args.converter)
