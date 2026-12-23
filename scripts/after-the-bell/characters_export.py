"""Re-export edits saved in characters.blend. Requires bpy 4.5.

The app uses a 15-joint rig, two influences per vertex, separate meshes for
head and body and a shared palette UV atlas for dyeable clothes and hair.
Keep joint names, order, and the +Z bone orientation. Split seams before
painting the UVs. Change an action's 'samples' to bake more keys per clip.
"""
from pathlib import Path
import bpy
import json
import math
import struct

HERE = Path(__file__).resolve().parent
OUTPUT = HERE.parents[1] / "ios/Tuttles/Shared/Math/MathAssets/bell"


def game(xyz):
    x, y, z = xyz
    return x, z, -y


def model(obj, names, blob):
    mesh = obj.data
    mesh.calc_loop_triangles()
    assert len(mesh.vertices) <= 65535, f"{obj.name}: split this mesh for 16-bit indices"
    spec = (len(blob), len(mesh.vertices), len(mesh.loop_triangles) * 3)
    weights, indices = bytearray(), bytearray()
    atlas = mesh.uv_layers["School atlas"].data
    uvs = [None] * len(mesh.vertices)
    for loop in mesh.loops:
        u, v = atlas[loop.index].uv
        j = loop.vertex_index
        uv = (u, 1 - v)
        assert uvs[j] is None or uvs[j] == uv, f"{obj.name}: split UV seam at {j}"
        uvs[j] = uv
    mapping = [names.index(group.name) for group in obj.vertex_groups]
    for v, uv in zip(mesh.vertices, uvs):
        joints = [(mapping[g.group], g.weight) for g in v.groups if g.weight > 0]
        assert 1 <= len(joints) <= 2, f"{obj.name}: vertex {v.index} needs one or two influences"
        if len(joints) == 1:
            joints.append((0, 0))
        (a, f), (b, g) = joints
        assert abs(f + g - 1) < .0001, f"{obj.name}: normalize vertex {v.index}"
        blob.extend(struct.pack("<8f", *game(v.co), *game(v.normal), *uv))
        weights.extend(struct.pack("<2f", f, g))
        indices.extend(struct.pack("<2H", a, b))
    blob.extend(weights)
    blob.extend(indices)
    for tri in mesh.loop_triangles:
        blob.extend(struct.pack("<3H", *tri.vertices))
    while len(blob) % 4:
        blob.append(0)
    return spec


def sample(rig, names, action):
    scene = bpy.context.scene
    rig.animation_data.action = action
    start, end = action.frame_range
    n = int(action["samples"])
    assert n > 0 and end > start
    keys = []
    for i in range(n + 1):
        tick = start + (end - start) * i / n
        scene.frame_set(math.floor(tick), subframe=tick % 1)
        key = [rig.pose.bones[names[0]].location.y]
        for name in names:
            q = rig.pose.bones[name].rotation_quaternion.normalized()
            key.extend((q.x, q.y, q.z, q.w))
        keys.append([round(v, 6) for v in key])
    return {"duration": round((end - start) / scene.render.fps, 6), "keys": keys}


def export():
    rig = bpy.data.objects["School rig"]
    names = list(rig["jointNames"])
    bones = [rig.data.bones[name] for name in names]
    parents = [names.index(b.parent.name) if b.parent else -1 for b in bones]
    rest = [round(v, 6) for b in bones for v in game(b.head_local)]
    blob = bytearray()
    parts = {}
    suffixes = ["Student", "Adult"] + list(map(str, range(12)))
    for lod in ("hero", "crowd"):
        for suffix in suffixes:
            key = lod + suffix
            parts[key] = model(bpy.data.objects[key], names, blob)
    clips = {a.name: sample(rig, names, a) for a in bpy.data.actions if "samples" in a}
    # Bake the two immobile poses through Blender's actual skin modifier.
    # This avoids dozens of independent skeletons in Detention.
    for pose in ("sit", "static"):
        rig.animation_data.action = bpy.data.actions[pose]
        bpy.context.scene.frame_set(1)
        for suffix in suffixes:
            obj = bpy.data.objects["crowd" + suffix]
            obj.hide_set(False)
            deps = bpy.context.evaluated_depsgraph_get()
            parts[pose + suffix] = model(obj.evaluated_get(deps), names, blob)
            obj.hide_set(True)
    library = dict(parts=parts, clips=clips, parents=parents, rest=rest)
    OUTPUT.mkdir(parents=True, exist_ok=True)
    (OUTPUT / "characters.bin").write_bytes(blob)
    (OUTPUT / "characters.json").write_text(json.dumps(library, separators=(",", ":")))
    print(f"Exported {len(parts)} meshes, {len(clips)} actions and {len(names)} joints ({len(blob)} bytes)")


if __name__ == "__main__":
    bpy.ops.wm.open_mainfile(filepath=str(HERE / "characters.blend"))
    export()
