"""Bake breakaway parts after exporting props.py. Requires only the authoring venv's numpy.

Work in SceneKit metres on the *finished* BLM1 meshes. Reuse the original
vertices, materials, saved dyes and any lettering added by the game. Store
only new cut edges, caps and 16-bit triangle lists in wreckage.bin.
"""

import plistlib
import struct
from collections import defaultdict
from pathlib import Path

import numpy as np

OUT = Path(__file__).resolve().parents[2] / "ios/Tuttles/Shared/Math/MathAssets/bell"
PROPS = [
    "Bags",
    "BallRack",
    "Banner",
    "Bench",
    "Bookcase",
    "Books",
    "Cart",
    "Cones",
    "Curtain",
    "Desk",
    "Desks",
    "Filing",
    "Fridge",
    "Globe",
    "Hurdle",
    "Lifeguard",
    "Locker",
    "Lunch",
    "MatPile",
    "Milk",
    "Mop",
    "Net",
    "Panel",
    "PaperStack",
    "Planter",
    "PoolRope",
    "Ruler",
    "SingleMat",
    "Stand",
    "Tablet",
    "Teacher",
    "Vault",
    "Vending",
    "Wet",
]


def materials(file):
    magic, count = struct.unpack("<4sI", file.read(8))
    assert magic == b"BLM1"
    for _ in range(count):
        name, n, m = struct.unpack("<48sII", file.read(56))
        verts = np.frombuffer(file.read(n * 48), "<f4").reshape(n, 12)
        faces = np.frombuffer(file.read(m * 4), "<u4").reshape(-1, 3)
        yield name.rstrip(b"\0").decode(), verts, faces


def islands(verts, faces):
    # Weld the bevel and UV seams for connectivity only.
    _, ids = np.unique(verts[:, :3], axis=0, return_inverse=True)
    groups = np.arange(len(verts))
    while True:
        before = groups.copy()
        owners = ids[faces]
        np.minimum.at(groups, owners, groups[owners].min(axis=1)[:, None])
        groups = groups[groups]
        if np.array_equal(before, groups):
            break
    keys = groups[ids[faces[:, 0]]]
    for key in np.unique(keys):
        yield faces[keys == key]


def loose_item(prop, center, size):
    # Keep each backpack with its straps, basketball with its seams, etc.
    x, y, z = center
    if prop in ("Mop", "Globe"):
        return 0
    if prop in ("Bags", "Cones"):
        return round(x / 0.51)
    if prop == "Books":
        return int(y / 0.142)
    if prop == "MatPile":
        return int(y / 0.316)
    if prop == "BallRack" and y > 0.405 and abs(x) < 0.61:
        return 20 + round(x / 0.439)
    if prop == "PoolRope" and abs(x) < 0.69 and y > 0.50:
        return 20 + round(x / 0.123)
    if prop == "PaperStack":
        return 3 * round(x / 0.379 + 1.5) + int(y / 0.285)
    if prop == "Vending" and z > 0.49 and size[0] < 0.16:
        # Center cans are released from their shelves. The lip, body,
        # label band and chrome lid of each can stay together.
        column = round((x + 0.161) / 0.168)
        row = int((y - 0.635) / 0.336)
        if abs(column) <= 1 and 0 <= row < 4:
            return 40 + row * 3 + column
    if prop == "Milk":
        return round(x * 4)


def planes(prop, center, size):
    # Adjacent cuts lean opposite ways. The same planes cross a painted
    # sign, its facing and wooden backing so the three stay registered.
    x, y, z = center
    w, h, d = size
    if prop == "Tablet":
        yield [1, 0.42, -0.12], x + 0.014
        yield [-0.29, 1, 0.19], y - 0.066
        yield [0.18, 0.23, 1], z + 0.053
        return
    yield [1, 0.17, 0.09], x + y * 0.17 - w * 0.15
    yield [1, -0.28, 0.15], x - y * 0.28 + w * 0.14
    yield [-0.32, 1, 0.17], y - h * 0.091
    if h > 1.32:
        yield [0.28, 1, -0.1], y + h * 0.183
    if d > 0.445:
        yield [0.19, -0.069, 1], z - y * 0.069 + d * 0.036


def bisect(tris, normal, distance, cap):
    """Clip each triangle, interpolating every corner attribute along its cut edges."""
    sides = [[], []]
    border = []
    for face in tris:
        dots = face[:, :3] @ normal - distance
        if dots.max() <= 0 or dots.min() >= 0:
            sides[int(dots.max() > 0)].append(face)
            continue
        halves = [[], []]
        for i in range(3):
            a, b = dots[i - 1], dots[i]
            if (a > 0) != (b > 0):
                v = face[i - 1] + (face[i] - face[i - 1]) * (a / (a - b))
                v[3:6] /= max(np.linalg.norm(v[3:6]), 0.00001)
                border.append(v[:3])
                for half in halves:
                    half.append(v)
            halves[int(b > 0)].append(face[i])
        for side, poly in zip(sides, halves):
            side.extend(
                np.array([poly[0], poly[i - 1], poly[i]]) for i in range(2, len(poly))
            )

    if cap and len(border) >= 3:
        # The cut components are convex boards, boxes and tubes. Close
        # each side with its own flat normals and real-scale UVs.
        n = normal / np.linalg.norm(normal)
        u = np.cross(n, [0, 0, 1])
        u /= np.linalg.norm(u)
        v = np.cross(n, u)
        rim = np.unique(np.round(border, 6), axis=0)
        origin = rim.mean(axis=0)
        relative = rim - origin
        order = np.argsort(np.arctan2(relative @ v, relative @ u))
        ring = rim[order]
        # Discard the points left by each quad's triangulation. They
        # carry no shape and multiply on subsequent cuts.
        a = ring - np.roll(ring, 1, axis=0)
        b = np.roll(ring, -1, axis=0) - ring
        edges = ring[np.linalg.norm(np.cross(a, b), axis=1) > 1e-7]
        if len(edges) >= 3:
            ring = edges
        for i, side in enumerate(sides):
            vertices = np.ones((len(ring), 12), dtype=np.float32)
            vertices[:, :3] = ring
            vertices[:, 3:6] = n if i == 0 else -n
            vertices[:, 6:8] = ring @ np.array([u, v]).T
            vertices[:, 8:11] = 0.79
            for j in range(1, len(ring) - 1):
                tri = vertices[[0, j, j + 1]]
                side.append(tri if i == 0 else tri[::-1])
    return [np.asarray(side) for side in sides]


def bake(prop, material, vertices, faces, cuts):
    by_part = defaultdict(list)
    for component in islands(vertices, faces):
        tris = vertices[component]
        coords = tris[:, :, :3].reshape(-1, 3)
        size = coords.max(axis=0) - coords.min(axis=0)
        center = coords.min(axis=0) + size / 2
        loose = loose_item(prop, center, size)
        if loose is not None:
            by_part[("loose", loose)].append(tris)
            continue
        # Hardware stays whole. Cut large structural pieces and their decals.
        panel = material.startswith("custom_")
        solid = (
            size.max() >= 0.65 and np.median(size) >= 0.11 and len(component) <= 240
        ) or prop == "Tablet"
        pieces = {0: tris}
        for bit, (axis, offset) in enumerate(cuts):
            divided = {}
            for key, chunk in pieces.items():
                dots = chunk[:, :, :3] @ axis - offset
                if (solid or panel) and dots.min() < -0.015 and dots.max() > 0.015:
                    a, b = bisect(chunk, np.array(axis), offset, not panel)
                    divided[key] = a
                    divided[key | 1 << bit] = b
                else:
                    divided[key | (int(dots.mean() > 0) << bit)] = chunk
            pieces = divided
        for key, mesh in pieces.items():
            by_part[key].append(mesh)

    # The interleaved source can be reused directly until the first new vertex.
    lut = {row.tobytes(): i for i, row in enumerate(vertices)}
    new = bytearray()
    chunks = []
    for key, arrays in by_part.items():
        block = np.concatenate(arrays).astype("<f4")
        indices = []
        for row in block.reshape(-1, 12):
            data = row.tobytes()
            if data not in lut:
                lut[data] = len(vertices) + len(new) // 48
                new.extend(data)
            indices.append(lut[data])
        assert max(indices) < 65536 and np.isfinite(block).all()
        pos = block[:, :, :3].reshape(-1, 3)
        chunks.append(
            {
                "group": str(key),
                "indices": np.array(indices, dtype="<u2").tobytes(),
                "low": pos.min(axis=0).tolist(),
                "high": pos.max(axis=0).tolist(),
            }
        )
    return {
        "name": material,
        "count": len(vertices),
        "extra": bytes(new),
        "chunks": chunks,
    }


def export(prop):
    with (OUT / f"props{prop}.bell").open("rb") as f:
        source = list(materials(f))
    xyz = np.concatenate([vertices[:, :3] for _, vertices, _ in source])
    size = xyz.max(axis=0) - xyz.min(axis=0)
    cuts = list(planes(prop, xyz.min(axis=0) + size / 2, size))
    layers = [bake(prop, *layer, cuts) for layer in source]
    chunks = [p for layer in layers for p in layer["chunks"]]
    print(prop, len({p["group"] for p in chunks}), "bodies,", len(chunks), "draws")
    return layers


if __name__ == "__main__":
    catalog = {"props" + p: export(p) for p in PROPS}
    (OUT / "wreckage.bin").write_bytes(plistlib.dumps(catalog, fmt=plistlib.FMT_BINARY))
