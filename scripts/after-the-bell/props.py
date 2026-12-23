"""Blender source for After the Bell's physical props.

Run with bpy 4.5 from this directory. Pass --from-blend after hand edits
to re-export the collections without rebuilding the editable Blender file.
X is across the aisle, Y up the hall and Z height, in metres.
Each prop becomes a separate editable collection.
Exports use the local origin of the assembly rather than its gallery position.
"""

import itertools
import math
import random
import sys
from contextlib import contextmanager
from math import cos, pi, sin, tau
from pathlib import Path

import bpy  # The wheel registers bmesh on import.

# isort: split
import bmesh
from bell import export
from mathutils import Euler, Matrix, Vector

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
rng = random.Random(101)
scene = bpy.context.scene
scene.unit_settings.system = "METRIC"
transform = Matrix.Identity(4)
assets = []
bevels = {}
both = [-1, 1]
# Hardware and finishes used throughout the school.
steel = "steel_9EA8AA"
black = "rubber_23242A"
red = "enamel_9D2D23"
white = "enamel_E7E3D8"
oak = "wood_AF7340"
maple = "wood_D8AA6D"
brass = "brass_C89647"
ink = "steel_283139"
navy = "enamel_294D61"
paper = "paper_E9E1C8"
gold = "plastic_F2B61F"
slate = "chalk_243F37"
lens = "glass_263E4A"
label = "custom_FEFEFE"
trim = "lamp_FFC45B"
reflector = "window_B78142"
rubber = "rubber_141419"


@contextmanager
def pivot(x=0, y=0, z=0, rx=0, ry=0, rz=0):
    global transform
    saved = transform
    transform = saved @ Matrix.Translation((x, y, z)) @ Euler((rx, ry, rz)).to_matrix().to_4x4()
    yield
    transform = saved


@contextmanager
def assembly(name):
    global parts
    parts = {}
    yield
    collection = bpy.data.collections.new("props" + name)
    scene.collection.children.link(collection)
    for material, (verts, faces, uvs) in parts.items():
        data = bpy.data.meshes.new(name + " " + material)
        data.from_pydata(verts, [], faces)
        mat = bpy.data.materials.get(material)
        if mat is None:
            mat = bpy.data.materials.new(material)
            color = bytes.fromhex(material.split("_")[1])
            mat.diffuse_color = [pow(c / 255, 2.2) for c in color] + [1]
            mat.metallic = 0.75 if material.startswith(("steel", "brass")) else 0.08
            mat.roughness = 0.26 if material.startswith(("glass", "enamel")) else 0.58
        data.materials.append(mat)
        if uvs:
            layer = data.uv_layers.new(name="BellUV")
            assert len(data.loops) == len(uvs)
            for elem, uv in zip(layer.data, uvs):
                elem.uv = uv
        data.update()
        ob = bpy.data.objects.new(data.name, data)
        collection.objects.link(ob)
    assets.append(collection)


def mesh(mat, vertices, faces, uv=()):
    verts, polys, uvs = parts.setdefault(mat, ([], [], []))
    base = len(verts)
    verts.extend(tuple(transform @ Vector(v)) for v in vertices)
    polys.extend(tuple(base + i for i in face) for face in faces)
    uvs.extend(uv)


def box(mat, x, y, z, width, depth, height, bevel=0, cuts=1):
    """Baked edge rounds, using the true object dimensions before beveling."""
    key = (width, depth, height, bevel, cuts)
    if key not in bevels:
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1)
        bmesh.ops.scale(bm, vec=Vector((width, depth, height)), verts=bm.verts[:])
        if bevel:
            bmesh.ops.bevel(
                bm,
                geom=bm.edges[:],
                offset=min(bevel, 0.49 * min(width, depth, height)),
                segments=cuts,
                affect="EDGES",
                profile=0.5,
            )
        bm.verts.index_update()
        bevels[key] = ([tuple(v.co) for v in bm.verts], [tuple(v.index for v in f.verts) for f in bm.faces])
        bm.free()
    with pivot(x, y, z):
        mesh(mat, *bevels[key])


def sign(x, y, z, width, height, mat=label):
    a, b = width / 2, height / 2
    mesh(
        mat,
        [(x - a, y, z - b), (x + a, y, z - b), (x + a, y, z + b), (x - a, y, z + b)],
        [(0, 1, 2, 3)],
        [(0, 0), (1, 0), (1, 1), (0, 1)],
    )


def rod(mat, a, b, radius, end=None, n=10):
    """Tube or tapered pole along the segment."""
    axis = Vector(b) - Vector(a)
    q = axis.to_track_quat("Z", "Y")
    pts = [
        Vector(p) + q @ Vector((r * cos(t * tau / n), r * sin(t * tau / n), 0))
        for p, r in ((a, radius), (b, radius if end is None else end))
        for t in range(n)
    ]
    faces = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    mesh(mat, pts, faces + [tuple(reversed(range(n))), tuple(range(n, 2 * n))])


def line(mat, pts, radius, n=6):
    for a, b in itertools.pairwise(pts):
        rod(mat, a, b, radius, n=n)


def ring(mat, x, y, z, r, gauge, n=18, lo=0, hi=tau):
    line(
        mat,
        [(x + r * cos(lo + i * (hi - lo) / n), y, z + r * sin(lo + i * (hi - lo) / n)) for i in range(n + 1)],
        gauge,
    )


def drum(mat, x, y, z, r, height, end=None, n=12):
    rod(mat, (x, y, z - height / 2), (x, y, z + height / 2), r, end, n)


def ellipsoid(mat, x, y, z, dims, n=10, rings=6):
    # Explicit ring order avoids the nondeterministic pole welding of
    # create_uvsphere, keeping regenerated index buffers byte-identical.
    a, b, c = dims
    vertices = [(0, 0, -c)]
    faces = []
    for level in range(1, rings):
        lat = pi * (level / rings - 0.5)
        start = len(vertices)
        for i in range(n):
            lon = tau * i / n
            vertices.append((a * cos(lon) * cos(lat), b * sin(lon) * cos(lat), c * sin(lat)))
            here, there = start + i, start + (i + 1) % n
            if level == 1:
                faces.append((0, there, here))
            else:
                faces.append((here - n, there - n, there, here))
    pole = len(vertices)
    vertices.append((0, 0, c))
    for i in range(n):
        faces.append((pole, pole - n + i, pole - n + (i + 1) % n))
    with pivot(x, y, z):
        mesh(mat, vertices, faces)


def wheel(x, y, w=0.09, rotation=0.25):
    with pivot(x, y, w, rz=rotation):
        rod(black, (-0.034, 0, 0), (0.034, 0, 0), w, n=14)
        rod(steel, (-0.051, 0, 0), (0.051, 0, 0), w * 0.53)
        rod(ink, (-0.055, 0, 0), (0.055, 0, 0), w * 0.23)
        for s in both:
            rod(steel, (s * 0.044, 0, 0), (s * 0.044, 0.045, w * 1.18), 0.016)
        box(steel, 0, 0.045, w * 1.16, 0.12, 0.07, 0.022)
        drum(ink, 0, 0.045, w * 1.32, 0.03, 0.036)


def tubes(x, y, h, w=0.045):
    drum(black, x, y, 0.023, 0.104, 0.045, 0.097)
    drum(steel, x, y, 0.059, 0.085, 0.03, 0.055)
    drum(steel, x, y, h * 0.5, w, h, n=10)
    for z in [0.12, h - 0.07]:
        drum(ink, x, y, z, w + 0.009, 0.034)
    drum(steel, x, y, h, w + 0.005, 0.028)


def cart():
    with assembly("Cart"):
        for x in [-0.59, 0.59]:
            for y in [-0.31, 0.31]:
                wheel(x, y, 0.088, rng.uniform(-0.6, 0.6))
        box(ink, 0, 0, 0.246, 1.47, 0.87, 0.116, 0.046, 2)
        box(black, 0, 0, 0.27, 1.51, 0.91, 0.039, 0.017)
        for s in both:
            box(reflector, s * 0.606, -0.458, 0.266, 0.184, 0.013, 0.043)
        for x in [-0.637, -0.035, 0.64]:
            for y in [-0.359, 0.359]:
                drum(steel, x, y, 0.825, 0.026, 1.106)
        # Open hanging canvas bag with gravity folds and a creased upper lip.
        count = 26
        coords = []
        rings = [
            (0.319, 0.64),
            (0.36, 0.85),
            (0.5, 0.98),
            (0.97, 1),
            (1.25, 0.99),
            (1.28, 1.07),
            (1.33, 1.08),
            (1.35, 0.93),
            (1.14, 0.9),
        ]
        for j, (height, scale) in enumerate(rings):
            for i in range(count):
                t = i * tau / count
                span = scale * (1 + 0.035 * cos(t * 9 + j * 0.33) + 0.028 * sin(t * 6))

                def squircle(a):
                    return math.copysign(abs(a) ** 0.56, a)

                coords.append(
                    (
                        -0.34 + 0.29 * span * squircle(cos(t)),
                        0.35 * span * squircle(sin(t)),
                        height - (0.08 if j > 3 else 0.02) * cos(2 * t) ** 2,
                    )
                )
        mesh(
            "fabric_D99722",
            coords,
            [
                (j * count + i, j * count + (i + 1) % count, (j + 1) * count + (i + 1) % count, (j + 1) * count + i)
                for j in range(len(rings) - 1)
                for i in range(count)
            ],
        )
        box(black, -0.34, 0, 1.09, 0.48, 0.61, 0.057, 0.02)
        for x in [-0.55, -0.11]:
            box(ink, x, -0.353, 1.218, 0.062, 0.051, 0.24, 0.01)
            box(steel, x, -0.38, 1.17, 0.05, 0.01, 0.06)
        for h in [0.355, 0.79, 1.277]:
            box(navy, 0.30, 0, h, 0.746, 0.813, 0.13, 0.039, 2)
            box(ink, 0.30, 0, h + 0.067, 0.65, 0.722, 0.018, 0.005)
            box(steel, 0.30, -0.405, h, 0.68, 0.012, 0.019)
        for j in range(5):
            box(
                ["fabric_B3B6AA", "fabric_98B4B8"][j % 2],
                0.29 + rng.uniform(-0.022, 0.022),
                0,
                0.461 + j * 0.058,
                0.61,
                0.65,
                0.06,
                0.025,
                2,
            )
        drum(gold, 0.26, 0.015, 1.031, 0.25, 0.34, 0.292, 16)
        drum(gold, 0.26, 0.015, 1.199, 0.312, 0.041, n=16)
        drum(black, 0.26, 0.015, 1.221, 0.265, 0.009, n=16)
        for i, c in enumerate([white, red, navy]):
            with pivot(0.057 + i * 0.225, -0.087, 1.349):
                drum(c, 0, 0, 0.146, 0.087, 0.292, n=10)
                drum(c, 0, 0, 0.313, 0.087, 0.06, 0.04)
                drum(c, 0, 0, 0.369, 0.041, 0.065)
                drum(paper, 0, 0, 0.129, 0.089, 0.158)
                drum(red, 0, 0, 0.416, 0.046, 0.046)
                box(red, 0.036, 0, 0.461, 0.161, 0.072, 0.06, 0.011)
                box(white, 0.117, 0, 0.461, 0.042, 0.053, 0.048)
                rod(black, (0.064, 0, 0.446), (0.079, 0, 0.39), 0.01)
        # Mop head and compressed strands. Shaft inserted separately for recoil.
        box(steel, -0.65, 0.25, 0.81, 0.09, 0.18, 0.11, 0.022)
    with assembly("Mop"):
        drum(maple, 0, 0, 0.37, 0.021, 1.62)
        drum(navy, 0, 0, 1.174, 0.052, 0.18, 0.079)
        box(ink, 0, 0, 1.269, 0.373, 0.117, 0.08, 0.03)
        for i in range(20):
            x, y = rng.uniform(-0.16, 0.16), rng.uniform(-0.04, 0.04)
            line(
                "fabric_C3B898",
                [
                    (x, y, 1.296),
                    (x * 1.28, y * 1.61, 1.389),
                    (x * 1.35, y * 2.6, 1.33),
                    (x * 1.46, y * 3.85, rng.uniform(0.99, 1.19)),
                ],
                0.022,
                5,
            )


def school_desk(width, chair=False):
    box(maple, 0, 0, 0.746, width, 0.639, 0.041, 0.017, 2)
    box(ink, 0, 0, 0.714, width - 0.019, 0.613, 0.024, 0.009)
    box(navy, 0, 0.043, 0.612, width - 0.1, 0.487, 0.162, 0.032)
    for s in both:
        box(reflector, s * (width * 0.5 - 0.106), -0.321, 0.739, 0.132, 0.008, 0.035)
    box(ink, 0, -0.204, 0.612, width - 0.152, 0.021, 0.105, 0.008)
    for s in both:
        for t in both:
            x = (width / 2 - 0.067) * s
            rod(steel, (x, t * 0.271, 0.011), (x * 0.94, t * 0.229, 0.697), 0.025)
            drum(black, x, t * 0.271, 0.03, 0.031, 0.06)
    if chair:
        box(navy, 0, -0.597, 0.423, 0.51, 0.456, 0.069, 0.032, 2)
        box(navy, 0, -0.817, 0.725, 0.508, 0.061, 0.348, 0.025, 2)
        for s in both:
            for t in both:
                rod(steel, (s * 0.224, -0.602 + t * 0.183, 0), (s * 0.206, -0.602 + t * 0.139, 0.417), 0.02)
            rod(steel, (s * 0.211, -0.749, 0.41), (s * 0.211, -0.861, 0.824), 0.017)


def halls():
    with assembly("Bench"):
        for j in range(4):
            y = (j - 1.5) * 0.133
            box(oak, 0, y, 0.579, 1.52, 0.122, 0.072, 0.009, 2)
            for s in both:
                drum(steel, 0.607 * s, y, 0.614, 0.014, 0.008, n=6)
        for s in both:
            x = 0.607 * s
            box(reflector, x, -0.263, 0.579, 0.177, 0.009, 0.042)
            box(ink, x, 0, 0.504, 0.09, 0.492, 0.082, 0.013)
            for t in both:
                rod(ink, (x, t * 0.22, 0.034), (x, t * 0.15, 0.502), 0.038)
                drum(black, x, t * 0.22, 0.023, 0.046, 0.044)
        rod(steel, (-0.603, -0.186, 0.226), (0.603, -0.186, 0.226), 0.027)
    with assembly("Wet"):
        with pivot(-0.136):
            for s in both:
                with pivot(z=0.857, rx=0.288 * s):
                    box(gold, 0, 0, -0.466, 0.624, 0.055, 0.672, 0.024, 2)
                    if s < 0:
                        sign(0, -0.031, -0.459, 0.537, 0.598)
                    for t in both:
                        box(gold, t * 0.279, 0, -0.461, 0.077, 0.066, 0.849, 0.021)
                        box(black, t * 0.279, 0, -0.861, 0.084, 0.069, 0.042, 0.014)
                    box(gold, 0, 0, -0.043, 0.611, 0.059, 0.065, 0.018)
            rod(black, (-0.319, 0, 0.857), (0.319, 0, 0.857), 0.02)
        drum(gold, 0.438, 0.059, 0.212, 0.179, 0.4, 0.217, 18)
        drum(black, 0.438, 0.059, 0.414, 0.222, 0.026, n=18)
        drum("water_4C6670", 0.438, 0.059, 0.424, 0.202, 0.008, n=18)
        rod(maple, (0.429, 0.053, 0.415), (0.667, 0.091, 0.87), 0.023)
        ring(steel, 0.438, 0.059, 0.358, 0.216, 0.009, 12, 0, pi)
    with assembly("Bags"):
        for i, c in enumerate(["fabric_474335", "fabric_B34C33", "fabric_273F55"]):
            with pivot((i - 1) * 0.513, [0.094, -0.125, 0.045][i], rz=[-0.22, 0.09, 0.309][i]):
                box(c, 0, 0, 0.333, 0.523, 0.389, 0.667, 0.139, 4)
                box(black, 0, 0.019, 0.329, 0.529, 0.028, 0.668, 0.013)
                box(c, 0, -0.19, 0.222, 0.443, 0.144, 0.314, 0.059, 2)
                box(black, 0, -0.263, 0.287, 0.363, 0.009, 0.024, 0.004)
                box(oak, 0, -0.198, 0.493, 0.101, 0.01, 0.083, 0.004)
                box(reflector, 0, -0.267, 0.137, 0.224, 0.01, 0.028, 0.003)
                ring(black, 0, 0.079, 0.639, 0.071, 0.018, 8, 0, pi)
                for s in both:
                    line(
                        black,
                        [
                            (s * 0.156, 0.151, 0.571),
                            (s * 0.18, 0.295, 0.529),
                            (s * 0.15, 0.311, 0.313),
                            (s * 0.191, 0.123, 0.062),
                        ],
                        0.035,
                    )
                    box(black, s * 0.169, -0.116, 0.152, 0.052, 0.354, 0.065, 0.023)
                box(brass, 0.137, -0.273, 0.249, 0.017, 0.009, 0.077)
    with assembly("Books"):
        for i, c in enumerate([navy, red, ink, white, "enamel_5E3925"]):
            with pivot(
                rng.uniform(-0.042, 0.042), rng.uniform(-0.071, 0.071), i * 0.142, rz=rng.uniform(-0.21, 0.21)
            ):
                box(paper, 0, -0.014, 0.071, 1.09, 0.626, 0.127, 0.009)
                box(c, 0, 0.303, 0.071, 1.13, 0.046, 0.142, 0.02)
                for z in [0.012, 0.13]:
                    box(c, 0, 0, z, 1.147, 0.692, 0.022, 0.01)
                for z in [0.049, 0.059, 0.096]:
                    box("paper_BFAF9B", 0, -0.328, z, 1.078, 0.003, 0.003)
                if i % 2:
                    box(red, -0.235, -0.366, 0.038, 0.051, 0.115, 0.007)
    with assembly("Locker"):
        box(ink, 0, 0, 1.128, 1.426, 0.676, 2.25, 0.019)
        for x in [-0.47, 0, 0.47]:
            box(navy, x, -0.345, 1.17, 0.457, 0.049, 2.118, 0.015, 2)
            for z in [0.248, 1.947]:
                for j in range(5):
                    box(black, x, -0.373, z + j * 0.046, 0.287, 0.013, 0.022, 0.006)
                    box(navy, x, -0.381, z + j * 0.046 + 0.011, 0.29, 0.014, 0.018, 0.004)
            for z in [0.35, 1.06, 1.875]:
                drum(steel, x - 0.218, -0.37, z, 0.009, 0.11, n=6)
            box(ink, x + 0.12, -0.371, 1.037, 0.08, 0.023, 0.219, 0.01)
            box(steel, x + 0.12, -0.389, 1.045, 0.048, 0.031, 0.084, 0.009)
            box(steel, x, -0.371, 1.776, 0.212, 0.01, 0.071)
            box(paper, x, -0.379, 1.776, 0.167, 0.008, 0.049)
            for i in range(9):
                box(
                    steel,
                    x + rng.uniform(0.074, 0.169),
                    -0.374,
                    rng.uniform(0.875, 1.178),
                    rng.uniform(0.003, 0.019),
                    0.004,
                    0.005,
                )
        box(navy, 0, 0, 2.252, 1.448, 0.756, 0.041, 0.013)
        for s in both:
            box(reflector, 0.602 * s, -0.383, 2.252, 0.177, 0.013, 0.041)
    with assembly("Desk"):
        school_desk(0.903)
    with assembly("Seat"):
        school_desk(0.903, True)
    with assembly("Desks"):
        for s in both:
            with pivot(0.373 * s):
                school_desk(0.737)
    with assembly("Teacher"):
        box(oak, 0, 0, 0.452, 1.42, 0.753, 0.788, 0.016)
        box(maple, 0, 0, 0.863, 1.506, 0.815, 0.081, 0.024, 2)
        for x in [-0.469, 0.469]:
            for j in range(3):
                z = 0.228 + 0.239 * j
                box(ink, x, -0.39, z, 0.445, 0.029, 0.238)
                box(oak, x, -0.406, z, 0.43, 0.037, 0.223, 0.009)
                box(brass, x, -0.434, z, 0.145, 0.037, 0.022, 0.006)
            box(ink, x, 0.357, 1.11, 0.056, 0.078, 0.733)
            box(black, x, 0, 0.043, 0.431, 0.698, 0.086)
        box(oak, 0, 0.289, 1.658, 1.421, 0.072, 1.392, 0.017)
        sign(0, 0.243, 1.658, 1.316, 1.288)
        box(oak, 0, 0.185, 1.014, 1.328, 0.157, 0.042, 0.008)
        rod(paper, (0.119, 0.165, 1.061), (0.267, 0.163, 1.061), 0.019)
        for i, c in enumerate([red, navy, white]):
            with pivot(-0.347, -0.19, 0.938 + i * 0.067, rz=rng.uniform(-0.14, 0.17)):
                box(c, 0, 0, 0, 0.438, 0.309, 0.062, 0.007)
                box(paper, 0, -0.153, 0, 0.418, 0.018, 0.037)
        drum("ceramic_FAE9D4", 0.442, -0.144, 1.029, 0.094, 0.251, n=16)
        drum(ink, 0.442, -0.144, 1.155, 0.086, 0.003)
        for i in range(8):
            rod(
                maple,
                (0.434, -0.147, 1.15),
                (0.444 + rng.uniform(-0.142, 0.144), -0.147 + rng.uniform(-0.115, 0.119), rng.uniform(1.283, 1.37)),
                0.01,
            )
    with assembly("Banner"):
        for s in both:
            tubes(s * 0.745, 0, 1.99)
        box(oak, 0, 0, 1.546, 1.489, 0.055, 0.684, 0.017)
        sign(0, -0.032, 1.546, 1.454, 0.646)
        for s in both:
            for z in [1.239, 1.848]:
                rod(brass, (s * 0.69, -0.041, z), (s * 0.69, 0.04, z), 0.016)
            box(reflector, s * 0.651, -0.037, 1.218, 0.142, 0.008, 0.027)
    cart()


def equipment():
    with assembly("ThrowMark"), pivot(rx=-pi / 2):
        sign(0, 0, 0, 1.5, 1.5)
    with assembly("Glow"):
        sign(0, 0, 0, 1.47, 1.47)
    with assembly("Plane"):
        for s in both:
            # Centre crease, inner folds, and a turned-up corner on the port wing.
            verts = [
                (0, 0.423, 0),
                (s * 0.044, -0.357, 0),
                (s * 0.328, -0.358, 0.079),
                (s * 0.327, -0.169, 0.063),
                (0, -0.41, -0.167),
                (s * 0.066, -0.333, -0.043),
                (s * 0.406, -0.378, 0.189 if s < 0 else 0.078),
            ]
            for mat, poly in [
                ("paper_E5321C", (0, 1, 2, 3)),
                ("paper_A01B0D", (0, 4, 1)),
                ("paper_BF261A", (0, 5, 4)),
                ("paper_ED4431", (3, 2, 6)),
            ]:
                mesh(mat, verts, [poly, tuple(reversed(poly))])
    with assembly("Star"):
        # Two stamped, bevelled shells around a brass star.
        pts = [(cos(pi / 2 + t * pi / 5), sin(pi / 2 + t * pi / 5)) for t in range(10)]
        bands = [(0, 1), (0.039, 0.917), (0.045, 0.878), (0.043, 0.797), (0.084, 0.087)]
        for s in both:

            def pt(i, y, k, side=s):
                x, z = pts[i % 10]
                r = (0.325 if i % 2 == 0 else 0.169) * k
                return (r * x, side * y, r * z)

            for j, ((y, a), (q, b)) in enumerate(itertools.pairwise(bands)):
                for i in range(10):
                    mesh(
                        [brass, trim, brass, trim][j],
                        [pt(i, y, a), pt(i + 1, y, a), pt(i + 1, q, b), pt(i, q, b)],
                        [(0, 1, 2, 3) if s < 0 else (3, 2, 1, 0)],
                    )
            mesh(
                trim,
                [pt(i, *bands[-1]) for i in range(10)],
                [tuple(range(10)) if s < 0 else tuple(reversed(range(10)))],
            )
    with assembly("Board"):
        deck = "enamel_CE6031"
        wheels = "rubber_404245"
        box(deck, 0, 0, 0, 0.392, 0.91, 0.043, 0.019, 2)
        box(black, 0, 0, 0.022, 0.373, 0.878, 0.009, 0.004)
        for s in both:
            with pivot(0, s * 0.49, 0.019, rx=s * 0.29):
                box(deck, 0, 0, 0, 0.38, 0.172, 0.042, 0.019)
                box(black, 0, 0, 0.019, 0.343, 0.154, 0.009)
            box(steel, 0, s * 0.332, -0.039, 0.174, 0.112, 0.067, 0.01)
            rod(steel, (-0.181, s * 0.332, -0.06), (0.181, s * 0.332, -0.06), 0.019)
            for t in both:
                rod(wheels, (t * 0.142, s * 0.332, -0.06), (t * 0.21, s * 0.332, -0.06), 0.06, n=14)
                rod(steel, (t * 0.191, s * 0.332, -0.06), (t * 0.22, s * 0.332, -0.06), 0.022)
                drum(steel, t * 0.069, s * 0.362, 0.028, 0.008, 0.009, n=6)
    with assembly("Jet"):
        box(ink, 0, -0.209, 0.663, 0.339, 0.153, 0.443, 0.039, 2)
        for s in both:
            x = 0.119 * s
            drum(steel, x, -0.289, 0.737, 0.094, 0.373, n=14)
            for z in [0.58, 0.843]:
                drum(navy, x, -0.289, z, 0.102, 0.063, n=14)
            ellipsoid(steel, x, -0.289, 0.916, (0.093, 0.093, 0.056))
            drum(black, x, -0.289, 0.507, 0.056, 0.064, 0.081)
            drum(steel, x, -0.289, 0.441, 0.104, 0.117, 0.057)
            drum(trim, x, -0.289, 0.381, 0.093, 0.019)
            drum(trim, x, -0.289, 0.724, 0.096, 0.03)
            ring(ink, x, -0.308, 0.921, 0.061, 0.012, 9, 0, pi)
        box(red, 0, -0.383, 0.722, 0.138, 0.034, 0.234, 0.015)
        for z in [0.651, 0.695, 0.739, 0.783]:
            box(ink, 0, -0.401, z, 0.101, 0.011, 0.017)
    with assembly("Magnet"):
        ring(red, 0, 0, 0.028, 0.261, 0.096, 18, pi, tau)
        for s in both:
            drum(red, s * 0.261, 0, 0.146, 0.097, 0.265)
            drum(steel, s * 0.261, 0, 0.349, 0.097, 0.142)
    with assembly("Spring"):
        for s in both:
            line(
                steel,
                [
                    (s * 0.179 + 0.122 * cos(i * pi / 6), 0.122 * sin(i * pi / 6), -0.331 + 0.013 * i)
                    for i in range(47)
                ],
                0.022,
            )
            for z in [-0.349, 0.301]:
                drum("enamel_449968", s * 0.179, 0, z, 0.16, 0.067)
    with assembly("Double"):
        rod(brass, (0, -0.067, 0), (0, 0.067, 0), 0.383, n=24)
        ring(trim, 0, -0.072, 0, 0.343, 0.024, 24)
        for side in [0, pi]:
            with pivot(rz=side):
                sign(0, -0.078, 0, 0.473, 0.419)
    with assembly("Tablet"):
        box(red, 0, 0, 0, 0.731, 0.614, 0.688, 0.058, 2)
        for a in range(4):
            with pivot(rz=pi * a / 2):
                sign(0, -(0.371 if a % 2 else 0.311), 0, 0.556, 0.554)
    with assembly("Panel"):
        for s in both:
            rod(steel, (0.643 * s, 0, 0.081), (0.643 * s, 0, 2.329), 0.035)
            box(steel, 0.643 * s, 0, 0.143, 0.081, 0.601, 0.065, 0.011)
            for t in both:
                wheel(0.643 * s, 0.23 * t, 0.055, 0.32 * t)
        box(red, 0, 0, 1.472, 1.533, 0.111, 1.792, 0.039)
        sign(0, -0.062, 1.472, 1.421, 1.671)
        box(steel, 0, -0.091, 0.607, 1.387, 0.115, 0.033, 0.011)
        for i in range(3):
            rod(paper, (-0.22 + i * 0.212, -0.11, 0.643), (-0.104 + i * 0.212, -0.11, 0.643), 0.021)
    with assembly("Ruler"):
        for s in both:
            tubes(s * 0.735, 0, 1.892, 0.059)
            drum(reflector, s * 0.735, 0, 1.233, 0.067, 0.051)
        box(maple, 0, 0, 1.532, 1.654, 0.108, 0.503, 0.022)
        for j in range(41):
            h = [0.17, 0.091, 0.079, 0.091, 0.079][j % 5]
            box(ink, (j - 20) * 0.0312, -0.055, 1.307 + h * 0.5, 0.012, 0.005, h)
        sign(0, -0.058, 1.62, 1.589, 0.205)


def courtyard():
    with assembly("Bus"):
        yellow = "enamel_E6A722"
        box(black, 0, 0, 0.426, 1.49, 8.94, 0.205, 0.042)
        box(yellow, 0, 0, 1.426, 1.568, 8.92, 1.901, 0.118, 2)
        box(yellow, 0, 0, 2.355, 1.563, 8.937, 0.261, 0.123, 3)
        for s in both:
            for z in [0.641, 0.889, 1.263, 2.17]:
                box(black, s * 0.778, 0, z, 0.036, 8.69, 0.045, 0.012)
            for j in range(10):
                y = (j - 4.5) * 0.836
                box(black, s * 0.787, y, 1.752, 0.032, 0.786, 0.739, 0.012)
                box(lens, s * 0.806, y, 1.752, 0.011, 0.745, 0.688)
                box(steel, s * 0.811, y, 1.868, 0.011, 0.746, 0.031)
            for y in [-3.035, 3.035]:
                rod(black, (s * 0.574, y, 0.409), (s * 0.817, y, 0.409), 0.409, n=22)
                for r, off, c in [
                    (0.33, 0.824, rubber),
                    (0.26, 0.83, steel),
                    (0.202, 0.835, ink),
                    (0.091, 0.844, steel),
                ]:
                    rod(c, (s * (off - 0.021), y, 0.409), (s * off, y, 0.409), r, n=16)
                for i in range(8):
                    t = i * tau / 8
                    a, b = y + 0.148 * cos(t), 0.409 + 0.148 * sin(t)
                    rod(steel, (s * 0.824, a, b), (s * 0.845, a, b), 0.023, n=6)
            with pivot(rz=pi if s == 1 else 0):
                box(ink, 0, -4.442, 0.543, 1.594, 0.116, 0.157, 0.036, 2)
                box(ink, 0, -4.443, 1.762, 1.38, 0.062, 0.726, 0.025, 2)
                for t in both:
                    box(lens, t * 0.327, -4.477, 1.768, 0.6, 0.012, 0.666, 0.004)
                    for z in [0.824, 1.108, 2.252]:
                        rod(ink, (t * 0.616, -4.399, z), (t * 0.616, -4.474, z), 0.103, n=12)
                        color = trim if z == 1.108 else "lamp_C72E1D"
                        rod(color, (t * 0.616, -4.473, z), (t * 0.616, -4.489, z), 0.078, n=12)
                box(steel, 0, -4.453, 0.94, 0.781, 0.054, 0.521, 0.021)
                for i in range(8):
                    box(ink, 0, -4.489, 0.733 + i * 0.061, 0.707, 0.014, 0.038)
                sign(0, -4.478, 2.254, 0.929, 0.19)
        # Low, ribbed roof with a flat emergency hatch. Highest surface matches
        # MathGame.Platform.top exactly.
        for i in range(12):
            y = (i - 5.5) * 0.719
            box(yellow, 0, y, 2.49, 1.328, 0.034, 0.019, 0.008)
        box(ink, 0, 0.93, 2.494, 0.726, 0.893, 0.034, 0.016)
        box(yellow, 0, 0.93, 2.504, 0.66, 0.826, 0.032, 0.014)
    with assembly("Ramp"):
        # MathGame yaws the ramp by pi at placement.
        with pivot(z=1.26, rx=-math.atan2(2.52, 3.6)):
            length = math.hypot(2.52, 3.6)
            for j in range(16):
                y = (j - 7.5) * length / 16
                box(oak, 0, y, -0.047, 1.518, length / 16 - 0.007, 0.094, 0.009)
                for s in both:
                    drum(steel, s * 0.59, y, 0.001, 0.016, 0.009, n=6)
            for s in both:
                box(ink, s * 0.682, 0, -0.152, 0.088, length, 0.129, 0.015)
                box(gold, s * 0.733, 0, 0.014, 0.046, length, 0.036, 0.009)
                for i in range(5):
                    box(black, s * 0.733, (i - 2) * 0.858, 0.033, 0.049, 0.421, 0.005)
        for s in both:
            for y in [-1.681, -0.538, 0.572]:
                height = (1.8 - y) * 0.7 - 0.221
                box(ink, s * 0.675, y, height / 2, 0.081, 0.081, height, 0.012)
                box(black, s * 0.675, y, 0.039, 0.131, 0.131, 0.078, 0.011)
            rod(steel, (s * 0.681, -1.679, 0.062), (s * 0.681, -0.538, 1.334), 0.032)
    with assembly("Planter"):
        box("brick_985641", 0, 0, 0.346, 1.46, 1.225, 0.692, 0.015)
        box("concrete_CEC9BB", 0, 0, 0.707, 1.516, 1.258, 0.137, 0.022)
        box("wood_472A17", 0, 0, 0.78, 1.327, 1.07, 0.027, 0.005)
        trunk = "wood_603D2C"
        line(trunk, [(0, 0, 0.769), (0.059, -0.03, 1.36), (-0.035, 0.043, 2.043), (0, 0, 2.94)], 0.087, 9)
        leaves = ["grass_46592B", "grass_677740", "grass_819344"]
        for i in range(27):
            z = 1.23 + i * 0.059
            a = i * 2.39996
            extent = 0.181 + (0.63 - 0.017 * i) * rng.uniform(0.33, 0.728)
            tip = Vector((extent * cos(a), extent * sin(a), z + rng.uniform(0.231, 0.489)))
            root = Vector((0, 0, z))
            rod(trunk, root, tip, 0.037, 0.012, n=6)
            for j in range(16):
                with pivot(*tip.lerp(root, j / 26), ry=rng.uniform(-0.423, 0.723), rz=rng.uniform(0, tau)):
                    m = leaves[(i + j) % 3]
                    points = [
                        (0, 0, 0),
                        (-0.052, 0.072, 0.029),
                        (0, 0.195, 0.029),
                        (0.052, 0.072, 0.029),
                        (0, 0.096, 0.057),
                    ]
                    mesh(
                        m,
                        points,
                        [(0, 3, 4), (4, 3, 2), (0, 4, 1), (1, 4, 2), (4, 3, 0), (2, 3, 4), (1, 4, 0), (2, 4, 1)],
                    )
    with assembly("Cones"):
        orange = "plastic_E45819"
        for i in range(3):
            with pivot((i - 1) * 0.508, rng.uniform(-0.07, 0.08), rz=rng.uniform(-0.169, 0.169)):
                box(black, 0, 0, 0.035, 0.468, 0.468, 0.07, 0.023, 2)
                drum(orange, 0, 0, 0.087, 0.21, 0.06, 0.195, n=14)
                drum(orange, 0, 0, 0.417, 0.186, 0.663, 0.035, n=14)
                drum(white, 0, 0, 0.518, 0.124, 0.136, 0.092, n=14)
                drum(white, 0, 0, 0.333, 0.156, 0.07, 0.141, n=14)
                drum(ink, 0, 0, 0.748, 0.022, 0.006)


def cafeteria():
    def crate(color):
        box(color, 0, 0, 0.203, 0.47, 0.426, 0.406, 0.016)
        box(ink, 0, -0.213, 0.194, 0.43, 0.005, 0.265)
        box(ink, 0, -0.213, 0.354, 0.204, 0.008, 0.037, 0.004)
        for h in [0.045, 0.184, 0.308, 0.384]:
            box(color, 0, 0, h, 0.483, 0.443, 0.026, 0.007)
        for i in range(6):
            box(color, (i - 2.5) * 0.07, -0.217, 0.17, 0.013, 0.011, 0.274)

    with assembly("Milk"):
        for i in range(3):
            with pivot((i - 1) * 0.495, 0, 0, rz=0.042 * (i - 1)):
                crate(navy if i % 2 else white)
        for s in both:
            with pivot(s * 0.25, 0, 0.41):
                crate(red)
    with assembly("Fridge"):
        box(ink, 0, 0, 0.153, 1.381, 0.93, 0.306, 0.038)
        box(steel, 0, 0, 1.279, 1.474, 0.961, 2.189, 0.031, 2)
        for s in both:
            x = s * 0.361
            box(ink, x, -0.493, 1.186, 0.713, 0.049, 1.921, 0.015)
            box(steel, x, -0.521, 1.186, 0.692, 0.068, 1.887, 0.023)
            line(
                ink,
                [
                    (x * 0.227, -0.562, 0.876),
                    (x * 0.227, -0.632, 0.876),
                    (x * 0.227, -0.632, 1.519),
                    (x * 0.227, -0.562, 1.519),
                ],
                0.024,
            )
            for z in [0.517, 1.735]:
                drum(ink, x * 1.933, -0.55, z, 0.029, 0.147, n=8)
        for i in range(21):
            box(ink, (i - 10) * 0.052, -0.479, 2.234, 0.023, 0.017, 0.104, 0.006)
        box(trim, 0.62, -0.481, 2.228, 0.074, 0.024, 0.044)
    with assembly("Lunch"):
        for s in both:
            for t in both:
                drum(steel, s * 0.611, t * 0.478, 0.42, 0.038, 0.824)
                drum(black, s * 0.611, t * 0.478, 0.033, 0.049, 0.066)
        box(ink, 0, 0, 0.814, 1.462, 1.206, 0.086, 0.019)
        box(maple, 0, 0, 0.862, 1.474, 1.213, 0.041, 0.015)
        for i in range(3):
            for s in both:
                with pivot(s * 0.311, 0.215, 0.884 + i * 0.407, rz=rng.uniform(-0.102, 0.102)):
                    crate(navy if i % 2 else white)
        for i in range(6):
            with pivot(-0.229, -0.306, 0.902 + 0.047 * i, rz=rng.uniform(-0.071, 0.071)):
                box(steel, 0, 0, 0, 0.756, 0.439, 0.043, 0.021)
        with pivot(0.365, -0.319, 0.876):
            drum(white, 0, 0, 0.026, 0.171, 0.051, 0.205, n=16)
            drum("wood_C18041", 0, 0, 0.112, 0.154, 0.101, n=16)
            drum("grass_6E904A", 0, 0, 0.172, 0.178, 0.032, n=13)
            drum(red, 0, 0, 0.194, 0.147, 0.042, n=16)
            ellipsoid("wood_CC9354", 0, 0, 0.236, (0.16, 0.16, 0.082), n=16)
    with assembly("Vending"):
        box(black, 0, 0, 0.056, 1.275, 0.736, 0.112)
        box(red, 0, 0, 1.222, 1.375, 0.831, 2.302, 0.039, 2)
        box(black, 0, -0.414, 1.223, 1.267, 0.043, 2.203, 0.022)
        box(lens, -0.158, -0.432, 1.29, 0.883, 0.025, 1.408, 0.009)
        box(steel, 0.474, -0.441, 1.295, 0.261, 0.056, 1.395, 0.015)
        box(trim, 0.474, -0.474, 1.666, 0.203, 0.014, 0.073)
        box(black, 0.474, -0.476, 1.165, 0.111, 0.017, 0.022)
        for i in range(3):
            for j in range(4):
                box(ink, 0.474 + 0.063 * (i - 1), -0.478, 1.333 + j * 0.062, 0.042, 0.019, 0.037, 0.006)
        for row in range(4):
            with pivot(-0.161, -0.508, 0.635 + 0.336 * row):
                box(steel, 0, 0, 0, 0.888, 0.166, 0.045, 0.012)
                for j in range(5):
                    x = (j - 2) * 0.168
                    c = rng.choice([white, red, navy, gold])
                    drum(c, x, 0, 0.159, 0.069, 0.264, n=10)
                    drum(steel, x, 0, 0.296, 0.062, 0.013, n=8)
                    drum(white, x, 0, 0.189, 0.071, 0.078, n=10)
                box(black, 0, -0.083, 0.087, 0.891, 0.017, 0.021)
        box(ink, -0.154, -0.44, 0.367, 0.843, 0.033, 0.306, 0.014)
        box(rubber, -0.154, -0.465, 0.367, 0.786, 0.021, 0.244)
        box(steel, -0.154, -0.49, 0.428, 0.716, 0.019, 0.049)
        sign(0, -0.446, 2.147, 1.218, 0.271)


def athletics():
    with assembly("Hurdle"):
        for s in both:
            with pivot(0.68 * s):
                box(steel, 0, 0.084, 0.048, 0.074, 0.709, 0.084, 0.019)
                for t in both:
                    box(black, 0, 0.084 + t * 0.319, 0.042, 0.096, 0.087, 0.082, 0.012)
                drum(white, 0, 0, 0.268, 0.047, 0.462, n=8)
                drum(steel, 0, 0, 0.598, 0.038, 0.329, n=8)
                drum(black, 0, 0, 0.496, 0.055, 0.045, n=8)
        box(white, 0, 0, 0.794, 1.547, 0.083, 0.142, 0.013)
        for i in range(5):
            box(red, (i - 2) * 0.308, 0, 0.794, 0.151, 0.086, 0.144, 0.008)
    with assembly("Net"):
        for s in both:
            tubes(0.744 * s, 0, 2.197, 0.043)
            drum(gold, 0.744 * s, 0, 0.342, 0.052, 0.468)
            drum(reflector, 0.744 * s, 0, 1.286, 0.055, 0.074)
        for i in range(16):
            x = (i - 7.5) * 0.093
            fall = 0.08 * (1 - (x / 0.7) ** 2)
            rod(white, (x, 0, 1.293 - fall), (x, 0, 2.17 - fall), 0.009, n=5)
        for i in range(9):
            h = 1.293 + i * 0.108
            line(
                white,
                [(x, 0, h - 0.08 * (1 - (x / 0.7) ** 2)) for x in [-0.705, -0.35, 0, 0.35, 0.705]],
                0.024 if i in (0, 8) else 0.008,
                5,
            )
    with assembly("BallRack"):
        for s in both:
            for t in both:
                drum(steel, s * 0.684, t * 0.236, 0.38, 0.021, 0.74)
                drum(black, s * 0.684, t * 0.236, 0.035, 0.028, 0.07)
            rod(steel, (s * 0.684, -0.235, 0.741), (s * 0.684, 0.235, 0.741), 0.024)
            for z in [0.172, 0.381]:
                rod(steel, (-0.687, s * 0.235, z), (0.687, s * 0.235, z), 0.018)
        box(ink, 0, 0, 0.238, 1.376, 0.512, 0.034, 0.008)
        for i in range(3):
            with pivot((i - 1) * 0.439, 0, 0.465, rx=rng.uniform(-0.573, 0.341), rz=rng.uniform(-0.28, 0.49)):
                ellipsoid("rubber_C6682D", 0, 0, 0, (0.21, 0.21, 0.21), n=16, rings=10)
                ring(ink, 0, 0, 0, 0.211, 0.007, 16)
                with pivot(rx=pi / 2):
                    ring(ink, 0, 0, 0, 0.211, 0.007, 16)
                with pivot(rz=pi / 2):
                    ring(ink, 0, 0, 0, 0.211, 0.007, 16)

    def pad(c, h):
        box(c, 0, 0, h / 2, 1.473, 1.139, h, 0.069, 3)
        box(ink, 0, 0, h / 2, 1.475, 1.14, 0.022, 0.011)
        for s in both:
            box(black, 0.413 * s, -0.571, h / 2, 0.231, 0.031, 0.069, 0.013)
            box(reflector, 0.413 * s, -0.586, h / 2, 0.119, 0.012, 0.031, 0.004)

    with assembly("SingleMat"):
        pad("fabric_315C80", 0.443)
    with assembly("MatPile"):
        for i in range(7):
            with pivot(x=(-1) ** i * 0.021, y=rng.uniform(-0.021, 0.021), z=i * 0.316, rz=rng.uniform(-0.068, 0.068)):
                pad(["fabric_315C80", "fabric_873E3A", "fabric_465C4C"][i % 3], 0.316)
    with assembly("Vault"):
        for s in both:
            for t in both:
                rod(steel, (s * 0.603, t * 0.367, 0), (s * 0.461, t * 0.219, 1.904), 0.052)
                drum(black, s * 0.603, t * 0.369, 0.076, 0.077, 0.152)
        for j in range(8):
            box(maple, 0, 0, 0.237 + 0.197 * j, 1.351, 0.639, 0.189, 0.029)
            for s in both:
                box(ink, 0.38 * s, -0.316, 0.241 + 0.197 * j, 0.173, 0.029, 0.063, 0.014)
        box("fabric_874835", 0, 0, 1.932, 1.492, 0.747, 0.439, 0.153, 4)
        for s in both:
            line(
                steel,
                [
                    (s * 0.351, -0.219, 2.13),
                    (s * 0.351, -0.173, 2.326),
                    (s * 0.351, 0.173, 2.326),
                    (s * 0.351, 0.219, 2.13),
                ],
                0.033,
            )
    with assembly("Curtain"):
        # Pleat profiles vary with height. A hollow hem and swaying scallops
        # create a different silhouette from the solid lane dividers.
        verts = []
        faces = []
        n = 68
        for j in range(10):
            for i in range(n + 1):
                t = i * tau / 8
                u = j / 9
                verts.append(
                    (
                        (i / n - 0.5) * 1.535,
                        0.12 * sin(t + u * 0.423) + 0.03 * sin(2 * t - u) + 0.08 * sin(3 * u + i * 0.1),
                        0.016 + 0.053 * sin(0.5 * t) ** 2 * (1 - u) + u * 2.672,
                    )
                )
                if i < n and j < 9:
                    k = i + (n + 1) * j
                    faces.append((k, k + 1, k + n + 2, k + n + 1))
        mesh("fabric_901E22", verts, faces)
        rod(brass, (-0.808, 0, 2.701), (0.808, 0, 2.701), 0.042)
        for s in both:
            tubes(0.743 * s, 0.125, 2.689, 0.028)
            for i in range(12):
                drum(brass, 0.71 * s, -0.155, 0.132 + i * 0.216, 0.019, 0.024, n=6)
    with assembly("PoolRope"):
        for s in both:
            tubes(s * 0.738, 0, 0.753)
        rod(steel, (-0.7, 0, 0.542), (0.7, 0, 0.542), 0.018)
        for i in range(11):
            with pivot((i - 5) * 0.123, 0, 0.542, ry=pi / 2):
                c = red if i % 2 else white
                drum(c, 0, 0, 0, 0.119, 0.122)
                for z in [-0.049, 0, 0.049]:
                    drum(c, 0, 0, z, 0.168, 0.022, n=14)
    with assembly("Lifeguard"):
        for s in both:
            for t in both:
                line(
                    steel,
                    [(s * 0.616, t * 0.471, 0.041), (s * 0.477, t * 0.338, 2.228), (s * 0.477, t * 0.338, 2.607)],
                    0.042,
                )
                drum(black, s * 0.615, t * 0.47, 0.069, 0.063, 0.138)
            rod(white, (s * 0.477, -0.34, 2.61), (s * 0.477, 0.34, 2.61), 0.037)
            rod(steel, (s * 0.618, -0.467, 0.06), (s * 0.479, 0.337, 2.184), 0.022)
        for i in range(7):
            z = 0.234 + 0.286 * i
            box(white, 0, -0.489 + 0.068 * z, z, 1.184 - 0.123 * z, 0.175, 0.054, 0.01)
        box(red, 0, 0, 2.227, 1.086, 0.76, 0.088, 0.025)
        for i in range(4):
            box(red, 0, 0.338, 2.391 + 0.143 * i, 1.072, 0.062, 0.119, 0.022)
        box(white, 0, -0.618, 1.379, 1.219, 0.039, 0.832, 0.013)
        sign(0, -0.64, 1.379, 1.188, 0.803)


def stacks():
    with assembly("Filing"):
        for s in both:
            with pivot(0.358 * s):
                box(ink, 0, 0, 1.163, 0.711, 0.81, 2.326, 0.012)
                for i in range(5):
                    h = 0.273 + i * 0.447
                    c = "enamel_768784"
                    y = -0.411 - (0.15 if i == 3 and s == 1 else 0)
                    box(c, 0, y + 0.202, h, 0.681, 0.429, 0.424, 0.011)
                    box(black, 0, y - 0.013, h + 0.073, 0.26, 0.023, 0.117)
                    box(paper, 0, y - 0.028, h + 0.073, 0.223, 0.009, 0.093)
                    box(steel, 0, y - 0.051, h - 0.083, 0.292, 0.069, 0.054, 0.012)
                    box(ink, 0, y - 0.014, h - 0.083, 0.259, 0.023, 0.079)
                    if y < -0.5:
                        for j in range(6):
                            box(
                                paper,
                                0,
                                y + 0.039 * j + 0.021,
                                h + 0.196,
                                0.552,
                                0.029,
                                0.085 + rng.uniform(0.023, 0.057),
                            )
    with assembly("PaperStack"):
        for j in range(4):
            for i in range([8, 12, 9, 6][j]):
                with pivot((j - 1.5) * 0.379, rng.uniform(-0.019, 0.019), 0.0671 * i, rz=rng.uniform(-0.153, 0.126)):
                    box(paper, 0, 0, 0.034, 0.347, 0.464, 0.064, 0.003)
                    box(oak if i % 3 else navy, 0, 0, 0.003, 0.351, 0.47, 0.006)
                    if i % 3 == 0:
                        box(navy, 0.078, -0.238, 0.031, 0.093, 0.013, 0.05)
    with assembly("Bookcase"):
        box("wood_664022", 0, 0, 1.231, 1.446, 0.621, 2.462, 0.02)
        for j in range(6):
            h = 0.065 + j * 0.399
            box(oak, 0, -0.076, h, 1.488, 0.639, 0.056, 0.009)
            x = -0.677
            while x < 0.594:
                w = rng.uniform(0.052, 0.116)
                sz = rng.uniform(0.257, 0.36)
                depth = rng.uniform(0.019, 0.064)
                c = rng.choice([navy, red, oak, "fabric_4D5740", "fabric_783530", "fabric_9F6A39"])
                box(c, x + w / 2, -0.284 - depth, h + 0.027 + sz / 2, w - 0.003, 0.19, sz, 0.007)
                box(brass, x + w / 2, -0.381 - depth, h + 0.116, w - 0.007, 0.003, 0.013)
                box(paper, x + w / 2, -0.381 - depth, h + 0.26, w - 0.008, 0.003, 0.038)
                x += w
    with assembly("Stand"):
        drum(oak, 0, 0, 0.048, 0.413, 0.096, 0.377, n=24)
        drum(brass, 0, 0, 0.119, 0.335, 0.056, 0.19, n=18)
        drum(oak, 0, 0, 0.496, 0.109, 0.752, 0.066, n=12)
        for h in [0.196, 0.271, 0.694, 0.752]:
            drum(brass, 0, 0, h, 0.115, 0.054, 0.122, n=16)
        ring(brass, 0, 0, 1.552, 0.739, 0.035, 26, -1.927, 1.212)
        rod(brass, (0.287, 0, 0.8), (-0.287, 0, 2.307), 0.027)
    with assembly("Globe"):
        # Vintage pedagogical globe. Geographic outlines are in degrees.
        def sphere(lon, lat, r):
            lon = math.radians(lon)
            lat = math.radians(lat)
            return (r * sin(lon) * cos(lat), -r * cos(lon) * cos(lat), r * sin(lat))

        ellipsoid("ceramic_376978", 0, 0, 0, (0.665, 0.665, 0.665), n=40, rings=20)
        coasts = [
            [
                (-17, 16),
                (-14, 28),
                (0, 36),
                (11, 36),
                (35, 32),
                (43, 11),
                (51, 12),
                (43, -4),
                (38, -12),
                (34, -22),
                (23, -35),
                (16, -28),
                (8, -1),
                (-8, 5),
            ],
            [
                (-10, 36),
                (-7, 45),
                (3, 52),
                (12, 56),
                (18, 66),
                (33, 70),
                (38, 58),
                (57, 61),
                (104, 75),
                (165, 65),
                (171, 57),
                (128, 47),
                (119, 28),
                (101, 14),
                (96, 22),
                (77, 8),
                (71, 23),
                (54, 26),
                (44, 13),
                (34, 31),
                (26, 40),
                (16, 37),
                (7, 43),
            ],
            [
                (-166, 63),
                (-145, 72),
                (-118, 69),
                (-81, 66),
                (-48, 78),
                (-32, 72),
                (-51, 59),
                (-65, 51),
                (-82, 26),
                (-97, 20),
                (-81, 8),
                (-106, 18),
                (-116, 31),
                (-125, 47),
                (-145, 59),
            ],
            [
                (-81, 7),
                (-66, 11),
                (-51, 5),
                (-35, -7),
                (-43, -23),
                (-58, -38),
                (-68, -55),
                (-74, -40),
                (-75, -18),
                (-81, -6),
            ],
            [(113, -24), (124, -15), (137, -17), (144, -12), (153, -24), (145, -39), (130, -31), (116, -34)],
        ]

        def inside(x, y, poly):
            yes = False
            for (a, b), (c, d) in zip(poly, poly[1:] + [poly[0]]):
                if (b > y) != (d > y) and x < (c - a) * (y - b) / (d - b) + a:
                    yes = not yes
            return yes

        verts = []
        faces = []
        for a in range(-180, 180, 6):
            for b in range(-84, 84, 6):
                if any(inside(a + 3, b + 3, c) for c in coasts):
                    k = len(verts)
                    verts.extend(sphere(u, v, 0.669) for u, v in [(a, b), (a + 6, b), (a + 6, b + 6), (a, b + 6)])
                    faces.append((k, k + 1, k + 2, k + 3))
        mesh("paper_B1AF78", verts, faces)
        for j in range(4):
            with pivot(rz=j * pi / 4):
                ring(brass, 0, 0, 0, 0.676, 0.004, 24)
        with pivot(rx=pi / 2):
            ring(brass, 0, 0, 0, 0.674, 0.005, 30)


def check(collection):
    """Check lane width, vertical clearances and front-facing decals before export."""
    name = collection.name[5:]
    verts = [ob.matrix_world @ v.co for ob in collection.objects for v in ob.data.vertices]
    left, right = min(v.x for v in verts), max(v.x for v in verts)
    bottom, top = min(v.z for v in verts), max(v.z for v in verts)
    assert max(abs(left), abs(right)) <= 0.85, (name, left, right)
    if name in [
        "Bench",
        "Bags",
        "Desks",
        "Books",
        "Wet",
        "PoolRope",
        "SingleMat",
        "BallRack",
        "Milk",
        "Cones",
        "Hurdle",
        "PaperStack",
    ]:
        assert -0.03 < bottom <= 0.05 and 0.37 < top <= 0.95, (name, bottom, top)
    if name in ["Banner", "Ruler", "Net"]:
        assert all(v.z > 1.10 or abs(v.x) >= 0.57 for v in verts), name
    if name in [
        "Teacher",
        "Panel",
        "Locker",
        "Vault",
        "Curtain",
        "Filing",
        "Fridge",
        "Lifeguard",
        "Bookcase",
        "Vending",
        "Lunch",
        "Planter",
        "MatPile",
    ]:
        assert top >= 2.05, (name, top)
    for ob in collection.objects:
        if "custom_" in ob.name:
            assert "BellUV" in ob.data.uv_layers
        for face in ob.data.polygons:
            assert face.area > 1e-10, (ob.name, face.index, face.area)


def save():
    bpy.context.view_layer.update()
    for collection in assets:
        check(collection)
        export(collection.name, collection.objects)
    for i, collection in enumerate(assets):
        # Keep the local origin as metadata for re-exporting hand edits.
        offset = Vector((i % 8 * 2.58, i // 8 * 6, 0))
        collection["origin"] = tuple(offset)
        for ob in collection.objects:
            ob.location += offset
    bpy.ops.wm.save_as_mainfile(filepath=str(Path(__file__).with_suffix(".blend")), compress=True)


def from_blend():
    bpy.ops.wm.open_mainfile(filepath=str(Path(__file__).with_suffix(".blend")))
    for collection in bpy.data.collections:
        if not collection.name.startswith("props") or "origin" not in collection:
            continue
        for ob in collection.objects:
            if ob.parent is None:
                ob.location -= Vector(collection["origin"])
        bpy.context.view_layer.update()
        check(collection)
        export(collection.name, collection.objects)


if __name__ == "__main__" and "--from-blend" in sys.argv:
    from_blend()
elif __name__ == "__main__":
    halls()
    equipment()
    courtyard()
    cafeteria()
    athletics()
    stacks()
    save()
