"""Blender 4.5 -> SceneKit static mesh bake. Run inside Blender or the bpy wheel."""
from collections import defaultdict
from pathlib import Path
import struct

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import numpy as np

OUT = Path(__file__).resolve().parents[2] / "ios/Tuttles/Shared/Math/MathAssets/bell"
OUT.mkdir(exist_ok=True, parents=True)


def array(collection, attr, width=1, dtype=np.float32):
    buf = np.empty(len(collection) * width, dtype=dtype)
    collection.foreach_get(attr, buf)
    return buf if width == 1 else buf.reshape(-1, width)


def gather(obj, graph):
    e = obj.evaluated_get(graph)
    mesh = e.to_mesh()
    try:
        if mesh is None or not mesh.polygons:
            return
        mesh.calc_loop_triangles()
        # Keep split normals on the seams of hard surfaces and evaluate bevels first.
        mat = np.array(e.matrix_world, dtype=np.float32)
        pos = array(mesh.vertices, 'co', 3) @ mat[:3, :3].T + mat[:3, 3]
        loops = array(mesh.loop_triangles, 'loops', 3, np.int32)
        if np.linalg.det(mat[:3, :3]) < 0:
            loops = loops[:, ::-1]
        vi = array(mesh.loops, 'vertex_index', dtype=np.int32)
        normal = array(mesh.corner_normals, 'vector', 3) @ np.linalg.inv(mat[:3, :3])
        normal /= np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-7)
        p = pos[vi]
        if 'BellUV' in mesh.uv_layers:
            uv = array(mesh.uv_layers['BellUV'].data, 'uv', 2)
            uv[:, 1] = 1 - uv[:, 1]
        else:
            axis = np.argmax(np.abs(normal), axis=1)
            uv = np.stack((np.where(axis == 0, p[:, 1], p[:, 0]),
                           -np.where(axis == 2, p[:, 1], p[:, 2])), axis=-1)
        rgb = np.ones((len(p), 4), dtype=np.float32)
        attr = mesh.color_attributes.get('Color')
        if attr:
            shade = array(attr.data, 'color', 4)
            rgb[:, :3] = (shade[vi] if attr.domain == 'POINT' else shade)[:, :3]
        verts = np.concatenate((p, normal, uv, rgb), axis=1)
        ids = array(mesh.loop_triangles, 'material_index', dtype=np.int32)
        for mid in np.unique(ids):
            m = e.material_slots[mid].material if mid < len(e.material_slots) else None
            name = m.name.split('.')[0] if m else 'plaster_d8d3c8'
            yield name, verts[loops[ids == mid].reshape(-1)]
    finally:
        e.to_mesh_clear()


def shade(groups):
    """Short, cosine-weighted hemisphere rays bake crevice shading across objects.
    No direct sunlight or large-scale sky occlusion baked into movable props."""
    verts = np.concatenate(list(groups.values()))
    p, inv = np.unique(verts[:, :6].round(5), axis=0, return_inverse=True)
    tree = BVHTree.FromPolygons(p[:, :3].tolist(), inv.reshape(-1, 3).tolist(), all_triangles=True)
    ao = np.empty(len(p), np.float32)
    samples = [(0.0, 0.0, 1.0), (.68, .38, .62), (-.68, -.38, .62),
               (.38, -.68, .62), (-.38, .68, .62)]
    for i, row in enumerate(p):
        n = Vector(row[3:])
        origin = Vector(row[:3]) + n * .0025
        tangent = n.orthogonal().normalized()
        bitangent = n.cross(tangent)
        occ = 0
        for u, v, w in samples:
            dist = tree.ray_cast(origin, tangent * u + bitangent * v + n * w, .58)[3]
            if dist is not None:
                occ += (1 - dist / .58) ** 1.3
        ao[i] = max(.35, 1.0 - occ * .15)
    start = 0
    for name, data in groups.items():
        if not name.startswith(('lamp_', 'window_', 'custom_')):
            data[:, 8:11] *= ao[inv[start:start + len(data)], None]
        start += len(data)


def export(name, objects):
    """Export a Blender selection in metres to MathAssets/bell/<name>.bell."""
    graph = bpy.context.evaluated_depsgraph_get()
    batches = defaultdict(list)
    for obj in objects:
        if obj.type in {'MESH', 'CURVE', 'FONT', 'SURFACE'}:
            for key, data in gather(obj, graph):
                batches[key].append(data)
    assert batches, f'{name} has no geometry'
    groups = {k: np.concatenate(v) for k, v in sorted(batches.items())}
    shade(groups)
    with (OUT / (name + '.bell')).open('wb') as f:
        f.write(struct.pack('<4sI', b'BLM1', len(groups)))
        for key, data in groups.items():
            # Blender +Y is forward. SceneKit looks along -Z. Rotate, don't mirror.
            data[:, [1, 2, 4, 5]] = data[:, [2, 1, 5, 4]]
            data[:, [2, 5]] *= -1
            vertices, indices = np.unique(data.round(6), axis=0, return_inverse=True)
            key = key.encode('ascii')
            assert len(key) < 48 and np.isfinite(vertices).all()
            f.write(struct.pack('<48sII', key, len(vertices), len(indices)))
            f.write(vertices.astype('<f4').tobytes())
            f.write(indices.astype('<u4').tobytes())
    print(f'{name}: {len(groups)} materials, {sum(len(g) for g in groups.values()) // 3} triangles')
