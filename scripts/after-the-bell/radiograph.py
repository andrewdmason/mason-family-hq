"""After the Bell • articulated X-ray in the normalized school rig's bind pose.

Run with bpy 4.5. Pass --from-blend to bake edits instead of rebuilding.
Each material is a rigid joint ID. IDs over 100 are the matching distal
sections of the paired long bones, with complementary cut contours.
"""

import sys
from math import cos, sin, tau
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bell

SOURCE = Path(__file__).with_suffix(".blend")
# As in characters.py, model with +Y up and +Z in the direction of travel.
# Distances here are millimetres so that joint offsets stay easy to read.
JOBS = {}


def rings(joint, rows):
    verts, faces = JOBS.setdefault(joint, ([], []))
    base, n = len(verts), len(rows[0])
    for k, row in enumerate(rows):
        for j, (x, y, z) in enumerate(row):
            verts.append((x * 0.001, -z * 0.001, y * 0.001))
            if k:
                a = base + (k - 1) * n
                i, h = a + j, a + (j + 1) % n
                faces.append((i, h, h + n, i + n))
    faces.append(tuple(reversed(range(base, base + n))))
    faces.append(tuple(range(len(verts) - n, len(verts))))


def loft(joint, rows, n=12):
    rings(
        joint,
        [
            [(x + w * sin(tau * i / n), y, z + d * cos(tau * i / n)) for i in range(n)]
            for (x, y, z, w, d) in rows
        ],
    )


def lobe(joint, x, y, z, w, h, d, n=10):
    loft(
        joint,
        [
            (x, y + h * t, z, w * r, d * r)
            for t, r in [(-0.97, 0.24), (-0.6, 0.8), (0, 1), (0.6, 0.8), (0.97, 0.24)]
        ],
        n,
    )


def sweep(joint, points, n=8):
    """Parallel-transport the cross section around each bend."""
    path = [Vector(p[:3]) for p in points]
    rows = []
    for i, p in enumerate(path):
        direction = (path[min(i + 1, len(path) - 1)] - path[max(0, i - 1)]).normalized()
        if i == 0:
            u = direction.orthogonal().normalized()
        v = direction.cross(u).normalized()
        u = v.cross(direction)
        rows.append([p + points[i][3] * (u * cos(tau * j / n) + v * sin(tau * j / n)) for j in range(n)])
    rings(joint, rows)


def shaft(joint, a, b, r, bow=0, split=False):
    """A flared long bone with a slight bow and a mechanically mating seam."""
    a, b = Vector(a), Vector(b)
    axis = (b - a).normalized()
    u = axis.orthogonal().normalized()
    v = axis.cross(u)
    rows = []
    profile = [
        (0, 1.32),
        (0.036, 1.7),
        (0.09, 1.51),
        (0.23, 1.05),
        (0.4, 0.94),
        (0.5, 0.94),
        (0.6, 0.94),
        (0.79, 1.02),
        (0.93, 1.42),
        (0.974, 1.65),
        (1, 1.35),
    ]
    for t, width in profile:
        p = a.lerp(b, t) + Vector((bow * sin(t * tau * 0.5), 0, 0))
        row = []
        for i, depth in enumerate([0.4, -0.32, 1.23, -0.5, 0.57, -1.1, 0.31, -0.7, 0.82, -0.6]):
            angle = tau * i / 10
            cut = axis * r * depth if t == 0.5 and split else Vector()
            row.append(p + cut + width * r * (u * cos(angle) + v * sin(angle)))
        rows.append(row)
    if split:
        rings(joint, rows[:6])
        rings(joint + 100, rows[5:])
    else:
        rings(joint, rows)


def head():
    # Cranial dome with a recessed facial plane. Build around open orbits
    # and a nasal aperture so their silhouette also works with emissive light.
    loft(
        2,
        [
            (0, 865, -13, 28, 31),
            (0, 880, -15, 49, 45),
            (0, 900, -16, 58, 49),
            (0, 913, -10, 61, 60),
            (0, 921, -2, 62, 68),
            (0, 941, -3, 60, 67),
            (0, 958, -6, 53, 58),
            (0, 970, -7, 39, 44),
            (0, 977, -7, 21, 24),
            (0, 979, -7, 8, 10),
        ],
        22,
    )
    for s in (-1, 1):
        orbit = []
        for j in range(17):
            t = tau * j / 16
            orbit.append(
                (s * (27 + 20 * cos(t)), 892 + 18 * sin(t) + 3 * cos(t), 54 - 8 * cos(t), 6.4 + 1.4 * sin(t))
            )
        sweep(2, orbit)
        sweep(2, [(s * 48, 902, 42, 8), (s * 55, 885, 25, 7), (s * 52, 880, 3, 8)])
        sweep(2, [(s * 5, 888, 60, 4), (s * 13, 866, 62, 5), (s * 21, 862, 56, 7), (s * 42, 883, 47, 6)])
        sweep(
            2,
            [
                (s * 46, 882, 7, 7),
                (s * 40, 855, 11, 8),
                (s * 31, 843, 44, 6),
                (s * 13, 837, 59, 6),
                (0, 837, 61, 6),
            ],
        )
    for i in range(-4, 5):
        for y in (846, 855):
            lobe(2, i * 6, y, 62 - i * i * 0.78, 2.75, 4.2, 4.1, 6)
    lobe(2, 0, 861, 54, 25, 7, 10)
    lobe(2, 0, 904, 60, 8, 12, 7)


def torso():
    # Vertebral bodies follow a shallow S-curve through the neck and back.
    sweep(0, [(0, 502, -21, 13), (0, 530, -19, 11), (0, 590, -19, 10)])
    sweep(1, [(0, 590, -19, 10), (0, 684, -43, 9), (0, 754, -32, 8), (0, 835, 0, 8), (0, 878, -6, 9)])
    for i in range(23):
        y = 517 + i * 15.4
        z = -20 + 8 * sin((y - 506) * 0.027) - 16 * sin((y - 511) * 0.011) + (y - 520) * 0.042
        j, r = (0 if y < 590 else 1), 13 - i * 0.23
        lobe(j, 0, y, z, r, 6.5, r, 8)
        sweep(j, [(0, y, z, r * 0.7), (0, y - 3, z - r * 1.6, r * 0.46)], 6)
    loft(1, [(0, 644, 50, 4, 3), (0, 682, 60, 7, 4), (0, 748, 52, 11, 5), (0, 760, 45, 10, 4)])
    for s in (-1, 1):
        # Cage narrows at the collar and waist. Leave floating ribs open.
        for i, radius in enumerate([49, 64, 75, 82, 87, 89, 88, 84, 75, 62]):
            y = 763 - i * 14
            points = []
            extent = 1 if i < 7 else 1 - (i - 6) * 0.115
            for k in range(14):
                t = extent * k / 13
                x = 7 + (radius - 7) * sin(t * tau * 0.5)
                h = y - 23 * t - (4 + i * 1.3) * sin(t * tau * 0.5) + max(0, i - 4) * 5 * t**3
                z = -(40 + i * 1.2) * cos(t * tau * 0.5) + 4 + 4 * t
                points.append((s * x, h, z, 4.9 if k in (0, 13) else 4.1))
            sweep(1, points, 6)
        sweep(1, [(s * 6, 757, 44, 7), (s * 37, 769, 45, 6), (s * 77, 773, 21, 6), (s * 106, 765, 1, 8)])
        loft(
            1,
            [
                (s * 62, 690, -34, 4, 3),
                (s * 61, 716, -39, 16, 4),
                (s * 61, 747, -36, 25, 5),
                (s * 67, 756, -29, 21, 5),
            ],
            8,
        )
        # Wing of the ilium, ischium and pubic arch.
        loft(
            0,
            [
                (s * 43, 494, -2, 13, 14),
                (s * 37, 513, -10, 20, 18),
                (s * 42, 530, -14, 25, 21),
                (s * 48, 548, -16, 28, 21),
                (s * 55, 558, -12, 19, 17),
                (s * 58, 562, -9, 9, 11),
            ],
        )
        sweep(
            0,
            [
                (s * 46, 509, 5, 10),
                (s * 37, 482, 0, 8),
                (s * 22, 477, 16, 7),
                (0, 492, 27, 8),
                (s * 23, 506, 22, 6),
                (s * 48, 509, 7, 8),
            ],
        )
        sweep(0, [(0, 534, -21, 14), (s * 30, 530, -17, 12), (s * 51, 512, -8, 13)])


def limbs(s, k):
    a = (s * 111, 761, 0)
    shaft(k, a, (s * 134, 594, 2), 9, 5 * s)
    lobe(k, *a, 16, 16, 16)
    for d in (-1, 1):
        shaft(
            k + 1,
            (s * (134 + d * 6), 594, 2 + d * 5),
            (s * (143 + d * 6), 450, 18 + d * 4),
            5,
            3 * s * d,
            split=True,
        )
    hand = k + 2
    lobe(hand, s * 143, 445, 18, 12, 8, 13)
    for i in range(4):
        z = 1 + i * 11
        y = [387, 380, 377, 382][i]
        sweep(
            hand,
            [
                (s * 144, 445, 9 + i * 6, 4),
                (s * 149, 414, z, 3.6),
                (s * 148, 410, z, 4.3),
                (s * 143, y + 10, z, 3),
                (s * 136, y, z, 2.5),
            ],
            6,
        )
    sweep(hand, [(s * 143, 439, 28, 5), (s * 130, 426, 39, 4), (s * 126, 403, 43, 3.5)], 6)
    lobe(k + 3, s * 49, 502, 0, 14, 14, 14)
    sweep(k + 3, [(s * 48, 503, 0, 11), (s * 65, 484, 1, 13), (s * 64, 473, 2, 13)])
    shaft(k + 3, (s * 66, 482, 2), (s * 52, 277, 9), 11, -3 * s)
    lobe(k + 3, s * 52, 279, 25, 12, 14, 6)
    shaft(k + 4, (s * 47, 277, 9), (s * 51, 64, 0), 8.8, -2 * s, split=True)
    shaft(k + 4, (s * 67, 264, 5), (s * 68, 62, -2), 4.8, 2 * s, split=True)
    foot = k + 5
    lobe(foot, s * 54, 45, 0, 18, 19, 23)
    lobe(foot, s * 54, 27, -16, 16, 14, 20)
    for i in range(5):
        x, z = 33 + i * 11, 100 - i * i * 0.94
        sweep(
            foot,
            [
                (s * (40 + i * 7), 42, 9, 6),
                (s * x, 28, 43, 4.7),
                (s * x, 20, z - 26, 4.1),
                (s * x, 19, z - 20, 5),
                (s * x, 17, z - 13, 3.9),
                (s * x, 16, z, 3.6),
            ],
            6,
        )


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    head()
    torso()
    limbs(1, 3)
    limbs(-1, 9)
    names = ["Pelvis", "Thorax", "Skull"]
    for side in ("L", "R"):
        names += [
            p + "." + side
            for p in ["Humerus", "Radius and ulna", "Hand", "Femur", "Tibia and fibula", "Foot"]
        ]
    for j, (vertices, faces) in sorted(JOBS.items()):
        name = names[j % 100] + (" distal" if j >= 100 else "")
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(vertices, [], faces)
        mesh.update()
        for face in mesh.polygons:
            face.use_smooth = len(face.vertices) == 4
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        mat = bpy.data.materials.new(f"bone_{j:06d}")
        mat.diffuse_color = (0.34, 0.82, 1, 1)
        obj.data.materials.append(mat)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), compress=True)


if __name__ == "__main__":
    if "--from-blend" in sys.argv:
        bpy.ops.wm.open_mainfile(filepath=str(SOURCE))
    else:
        build()
    bell.export("radiograph", bpy.context.scene.objects)
