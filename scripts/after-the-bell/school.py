"""School modules. Metric, +Y down the track, +Z up. Run via Blender Python."""

from pathlib import Path
from math import sin, cos, pi
import random
import sys
import bpy
import school_textures

HERE = Path(__file__).resolve().parent
rand = random.Random(101)
# Materials shared across all of the architecture.
IRON = "steel_444748"
SILVER = "steel_A5AAA6"
OAK = "wood_83482D"
DARK = "rubber_1A1B1C"
LIME = "plaster_C9C3AC"
BRASS = "brass_D09E57"
PORCELAIN = "enamel_D7D4C5"
BLUE = "enamel_305979"
EMIT = "lamp_FFF4CC"
PAPER = "paper_EBE3CA"
# UV-controlled materials get their textures at import.
FLOOR = "custom_9B9582"
WINDOW = "custom_CCE8F5"
LOCKER = "custom_305979"
BANNER = "custom_18314A"
ROOM = "custom_24362F"
POSTER = "custom_DBD2B8"
UV = ((0, 0), (1, 0), (1, 1), (0, 1))


class Mesh:
    """One editable Blender mesh per major fixture type, joined by surface on export."""

    def __init__(self, name):
        self.name = name
        self.vertices = []
        self.faces = []
        self.mats = []
        self.uv = []
        self.color = []

    def face(self, points, material, uv=UV, tint=1):
        start = len(self.vertices)
        self.faces.append(tuple(range(start, start + len(points))))
        self.vertices.extend(points)
        self.mats.append(material)
        if material.startswith("custom_"):
            self.uv.extend(uv[: len(points)])
        else:
            from mathutils import Vector

            n = (Vector(points[1]) - Vector(points[0])).cross(Vector(points[2]) - Vector(points[0]))
            axis = max(range(3), key=lambda i: abs(n[i]))
            self.uv.extend((y if axis == 0 else x, y if axis == 2 else z) for x, y, z in points)
        for x, y, z in points:
            f = light(x, y, z, material) if self.name.startswith("schoolHall") else (1, 1, 1)
            self.color.append(tuple(tint * k for k in f) + (1,))

    def box(self, x, y, z, w, l, h, mat, bevel=0):
        a, b, c = w / 2, l / 2, h / 2
        r = min(bevel, a * 0.8, b * 0.8)
        shape = (
            [(-a, -b), (a, -b), (a, b), (-a, b)]
            if not r
            else [
                (-a + r, -b),
                (a - r, -b),
                (a, -b + r),
                (a, b - r),
                (a - r, b),
                (-a + r, b),
                (-a, b - r),
                (-a, -b + r),
            ]
        )
        bot = [(u + x, v + y, z - c) for u, v in shape]
        top = [(u + x, v + y, z + c) for u, v in shape]
        self.face(top, mat, uv=UV * 2)
        self.face(bot[::-1], mat, uv=UV * 2)
        for i in range(len(shape)):
            self.face([bot[i - 1], bot[i], top[i], top[i - 1]], mat)

    def side(self, s, x, y, z, w, h, mat, uv=UV, tint=1):
        self.face(
            [
                (s * x, y + s * w / 2, z - h / 2),
                (s * x, y - s * w / 2, z - h / 2),
                (s * x, y - s * w / 2, z + h / 2),
                (s * x, y + s * w / 2, z + h / 2),
            ],
            mat,
            uv,
            tint,
        )

    def front(self, x, y, z, w, h, mat, uv=UV):
        self.face(
            [
                (x - w / 2, y, z - h / 2),
                (x + w / 2, y, z - h / 2),
                (x + w / 2, y, z + h / 2),
                (x - w / 2, y, z + h / 2),
            ],
            mat,
            uv,
        )

    def floor(self, x, y, z, w, l, mat, uv=UV):
        self.face(
            [
                (x - w / 2, y - l / 2, z),
                (x + w / 2, y - l / 2, z),
                (x + w / 2, y + l / 2, z),
                (x - w / 2, y + l / 2, z),
            ],
            mat,
            uv,
        )

    def tube(self, p1, p2, r, mat, n=8, r2=None):
        from mathutils import Vector

        a, b = Vector(p1), Vector(p2)
        side = (b - a).orthogonal().normalized()
        other = (b - a).cross(side).normalized()
        offsets = [side * cos(2 * pi * i / n) + other * sin(2 * pi * i / n) for i in range(n)]
        start = [tuple(a + r * t) for t in offsets]
        end = [tuple(b + (r2 if r2 is not None else r) * t) for t in offsets]
        self.face(start[::-1], mat, UV * n)
        self.face(end, mat, UV * n)
        for i in range(n):
            self.face([start[i - 1], start[i], end[i], end[i - 1]], mat)

    def finish(self):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.vertices, [], self.faces)
        mesh.update()
        slots = {}
        for p, m in zip(mesh.polygons, self.mats):
            if m not in slots:
                material = bpy.data.materials.get(m)
                if not material:
                    material = bpy.data.materials.new(m)
                    rgb = bytes.fromhex(m.split("_")[-1])
                    material.diffuse_color = tuple((v / 255) ** 2.2 for v in rgb) + (1,)
                    material.roughness = 0.34
                    material.metallic = 0.7 if m.startswith(("steel", "brass")) else 0.03
                slots[m] = len(mesh.materials)
                mesh.materials.append(material)
            p.material_index = slots[m]
        if self.uv and any(k.startswith("custom_") for k in slots):
            uv = mesh.uv_layers.new(name="BellUV")
            for d, v in zip(uv.data, self.uv):
                d.uv = v
        if any(c[0] != 1 for c in self.color):
            layer = mesh.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="POINT")
            layer.data.foreach_set("color", [c for rgb in self.color for c in rgb])
        ob = bpy.data.objects.new(self.name, mesh)
        bpy.context.collection.objects.link(ob)
        return ob


def light(x, y, z, mat):
    # Bake warm low sun into door jambs and painted metal. Cooler ceiling bounce
    # and contact shading remain independent of SceneKit's moving key light.
    if mat in (FLOOR, WINDOW) or mat.startswith("lamp_"):
        return (1, 1, 1)
    shade = min(1, 0.6 + 0.58 * z) * (0.92 + 0.07 * cos((y - 2) * pi / 2))
    u = abs((y + (x + 4.2) * 0.43 + 1) % 8 - 4)
    v = z + (x + 4.2) * 0.49
    sun = 1 if u < 2.14 and 1.08 < v < 4.72 else 0
    return (shade * (0.81 + 0.46 * sun), shade * (0.85 + 0.32 * sun), shade * (0.89 + 0.12 * sun))


def ceiling(m, height=5.8, w=8.5):
    m.box(0, 12, height + 0.04, w, 24, 0.08, LIME)
    for i in range(21):
        m.box(0, i * 1.2, height - 0.012, w, 0.017, 0.024, IRON)
    for x in range(-3, 4):
        m.box(x * 1.2, 12, height - 0.012, 0.022, 24, 0.026, IRON)
    for y in range(2, 24, 4):
        for x in (-1.62, 1.62):
            m.box(x, y, height - 0.075, 0.49, 1.72, 0.11, IRON, 0.025)
            bank = ["lamp_FFF4CC", "lamp_FFF4CD", "lamp_FFF4CE"][y // 8]
            m.box(x, y, height - 0.132, 0.42, 1.66, 0.012, bank)
            for i in (-0.51, 0, 0.51):
                m.box(x, y + i, height - 0.144, 0.45, 0.012, 0.02, SILVER)


def window(m, y, w=4.32, bottom=1.08, h=3.64, x=4.2):
    mid = bottom + h / 2
    m.side(-1, x, y, mid, w, h, WINDOW)
    for z in [bottom, mid, bottom + h]:
        m.box(-x + 0.09, y, z, 0.18, w + 0.12, 0.088, IRON)
        m.box(-x + 0.18, y, z + 0.038, 0.024, w + 0.12, 0.013, SILVER)
    for i in range(5):
        m.box(-x + 0.09, y + (i - 2) * w / 4, mid, 0.18, 0.058, h, IRON)
    m.box(-x + 0.17, y, bottom - 0.08, 0.4, w + 0.27, 0.13, PORCELAIN, 0.024)
    for i in (-1, 1):
        m.box(-x + 0.09, y + i * (w / 2 + 0.07), mid, 0.24, 0.103, h + 0.14, PORCELAIN)


def door(m, s, y, number):
    m.box(s * 4.14, y, 1.25, 0.16, 1.61, 2.5, IRON)
    m.box(s * 4.034, y, 1.2, 0.1, 1.4, 2.4, OAK, 0.02)
    m.box(s * 3.965, y, 1.65, 0.046, 0.75, 0.94, BRASS)
    m.side(s, 3.94, y, 1.65, 0.68, 0.87, "glass_536061")
    m.box(s * 3.966, y, 0.2, 0.04, 1.36, 0.32, SILVER)
    m.box(s * 3.94, y - s * 0.52, 0.92, 0.124, 0.092, 0.27, BRASS, 0.019)
    m.box(s * 3.87, y - s * 0.43, 1, 0.05, 0.22, 0.04, SILVER, 0.013)
    u = number % 4 * 0.25
    m.side(s, 3.925, y, 1.62, 0.56, 0.31, ROOM, [(u, 0), (u + 0.25, 0), (u + 0.25, 1), (u, 1)])


def lockers(m, s, y, n, dented=False):
    spacing = 0.42
    m.box(s * 3.96, y, 1.06, 0.49, spacing * n, 2.02, DARK)
    m.box(s * 3.93, y, 2.085, 0.58, spacing * n, 0.045, BLUE, 0.01)
    m.box(s * 3.93, y, 0.092, 0.54, spacing * n, 0.07, IRON)
    for i in range(n):
        c = y + (i - (n - 1) * 0.5) * spacing
        if dented and i == 1:
            # Model a real dent: folded enamel around the central impact.
            ring = [
                (s * 3.694, c + s * u, 1.085 + v)
                for u, v in [(0.204, -0.945), (-0.204, -0.945), (-0.204, 0.945), (0.204, 0.945)]
            ]
            for k in range(4):
                m.face(
                    [ring[k - 1], ring[k], (s * 3.714, c - s * 0.07, 1.23)],
                    LOCKER,
                    [UV[k - 1], UV[k], (0.66, 0.58)],
                )
        else:
            m.side(s, 3.694, c, 1.085, 0.409, 1.89, LOCKER, tint=rand.uniform(0.83, 1))
        # Raised ventilation lips catch the grazing light; the cavities stay black.
        for j in range(4):
            z = 1.655 + j * 0.056
            m.side(s, 3.688, c, z, 0.248, 0.026, DARK)
            m.face(
                [
                    (s * 3.68, c + 0.124, z + 0.013),
                    (s * 3.68, c - 0.124, z + 0.013),
                    (s * 3.694, c - 0.124, z + 0.027),
                    (s * 3.694, c + 0.124, z + 0.027),
                ][::s],
                BLUE,
            )
        m.side(s, 3.686, c, 1.925, 0.123, 0.048, SILVER)
        m.side(s, 3.676, c + s * 0.1, 1.053, 0.084, 0.211, DARK)
        m.box(s * 3.655, c + s * 0.1, 1.075, 0.048, 0.049, 0.122, SILVER, 0.009)


def schoolHall():
    m = Mesh("schoolHall")
    ceiling(m)
    for i in range(3):
        m.floor(0, 4 + i * 8, 0, 8.4, 8, FLOOR)
        y = 3 + i * 8
        window(m, y)
        door(m, 1, y + 1, i)
        lockers(m, 1, y - 1.49, 7, i == 0)
        lockers(m, 1, y + 3.5, 7)
        lockers(m, -1, y + 4, 7)
        for s in (-1, 1):
            m.box(s * 4.3, y + 1, 2.9, 0.18, 8, 5.8, LIME)
            m.box(s * 4.14, y + 1, 0.1, 0.12, 8, 0.2, IRON)
            m.box(s * 4.135, y + 1, 5.03, 0.16, 8, 0.22, BLUE)
            m.box(s * 4.13, y + 1, 4.87, 0.17, 8, 0.057, BRASS)
            m.box(s * 4.125, y - 2.65, 2.9, 0.23, 0.3, 5.8, PORCELAIN, 0.02)
        # Notice board on cork with subtly misaligned flyers.
        m.box(4.03, y - 1.18, 2.99, 0.24, 2.74, 1.46, OAK)
        m.box(3.89, y - 1.18, 2.99, 0.055, 2.62, 1.34, "fabric_A3754D")
        for j in range(4):
            u, v = (i + j) % 2 * 0.5, ((i + j) % 4 // 2) * 0.5
            m.side(
                1,
                3.856,
                y - 2.08 + j * 0.6,
                rand.uniform(2.83, 3.12),
                0.53,
                0.78,
                POSTER,
                [(u, v), (u + 0.5, v), (u + 0.5, v + 0.5), (u, v + 0.5)],
            )
        for j in range(8):
            m.box(-4.08, y - 1.6 + j * 0.453, 0.47, 0.16, 0.408, 0.7, PORCELAIN, 0.025)
            m.box(-3.986, y - 1.6 + j * 0.453, 0.47, 0.024, 0.032, 0.57, SILVER)
        m.box(-4.1, y, 0.85, 0.18, 3.91, 0.064, IRON)
    return m


def schoolBanner():
    m = Mesh("schoolBanner")
    # Sagging cloth with a triangular tear and grommets.
    for i in range(42):

        def corner(k, top):
            x = (k / 42 - 0.5) * 4.8
            t = 0.125 if k == 38 and not top else 0
            return (
                x,
                15.04 + 0.04 * cos(x * 9) + (0.075 if top else 0),
                4.29 + 0.90 * top - 0.18 * (1 - (x / 2.4) ** 2) + t,
            )

        m.face(
            [corner(i, 0), corner(i + 1, 0), corner(i + 1, 1), corner(i, 1)],
            BANNER,
            [(i / 42, 0), ((i + 1) / 42, 0), ((i + 1) / 42, 1), (i / 42, 1)],
        )
    for x in [-2.35, 2.35]:
        m.tube((x, 15.1, 5.17), (x, 15.1, 5.8), 0.009, IRON, 6)
        m.tube((x, 14.98, 5.12), (x, 15.14, 5.12), 0.035, BRASS, 8)
    return m


def schoolClock():
    m = Mesh("schoolClock")
    m.tube((0, 0.06, 0), (0, -0.06, 0), 0.385, IRON, 36)
    m.tube((0, -0.061, 0), (0, -0.074, 0), 0.34, PAPER, 36)
    for i in range(60):
        x, z = sin(2 * pi * i / 60), cos(2 * pi * i / 60)
        r = 0.045 if i % 5 == 0 else 0.015
        m.front(x * 0.29, -0.076, z * 0.29, 0.014 + abs(x) * r, 0.014 + abs(z) * r, DARK)
    m.tube((0, -0.078, 0), (0.12, -0.078, 0.112), 0.018, DARK)
    m.tube((0, -0.079, 0), (-0.114, -0.079, 0.225), 0.011, DARK)
    return m


def schoolSecond():
    m = Mesh("schoolSecond")
    m.box(0, 0, 0.11, 0.011, 0.008, 0.36, "enamel_BB3226")
    m.tube((0, 0.01, 0), (0, -0.01, 0), 0.025, BRASS, 12)
    return m


def schoolGate():
    m = Mesh("schoolGate")
    for s in (-1, 1):
        m.box(s * 6.4, 0, 3.5, 7.2, 0.42, 7, LIME)
        m.box(s * 2.86, 0, 2.4, 0.16, 0.62, 4.8, IRON, 0.04)
        m.box(s * 2.96, 0.82, 1.98, 0.12, 1.45, 3.96, OAK)
        m.box(s * 2.87, 1.19, 1, 0.085, 0.43, 0.057, BRASS)
    m.box(0, 0, 5.87, 5.6, 0.5, 2.26, LIME)
    m.box(0, 0, 4.64, 5.87, 0.64, 0.22, IRON)
    m.box(0, -0.26, 5.25, 5.5, 0.18, 0.92, BLUE)
    m.box(0, -0.4, 5.8, 4, 0.15, 0.08, EMIT)
    return m


def schoolPool():
    m = Mesh("schoolPool")
    for i in range(3):
        m.floor(0, 4 + i * 8, 0, 8.4, 8, "custom_AFCDD0")
    for s in [-1, 1]:
        for j in range(6):
            y = j * 4 + 2
            m.side(s, 4.2, y, 3, 4, 6, "custom_79989F")
            # Recessed underwater light and chrome ring.
            m.tube((4.2 * s, y, 1.32), (4.16 * s, y, 1.32), 0.192, SILVER, 16)
            m.tube((4.16 * s, y, 1.32), (4.15 * s, y, 1.32), 0.157, "lamp_8FDCE6", 16)
        m.box(4.16 * s, 12, 5.67, 0.18, 24, 0.27, PORCELAIN)
        for i in range(3):
            y = i * 8 + 4
            for delta in [-0.38, 0.38]:
                m.tube((3.87 * s, y + delta, 2.1), (3.87 * s, y + delta, 5.71), 0.043, SILVER)
                m.tube((3.87 * s, y + delta, 5.71), (4.17 * s, y + delta, 5.71), 0.043, SILVER)
                m.tube((3.87 * s, y + delta, 2.1), (4.17 * s, y + delta, 2.1), 0.043, SILVER)
            for j in range(10):
                m.box(3.87 * s, y, 2.27 + j * 0.36, 0.119, 0.75, 0.046, SILVER, 0.016)
            # Submerged T markers in the tiled wall above a drainage gutter.
            m.side(s, 4.187, y + 2, 1.5, 0.18, 3, "ceramic_1A435D")
            m.side(s, 4.184, y + 2, 2.86, 1.34, 0.18, "ceramic_1A435D")
        m.box(4.04 * s, 12, 0.02, 0.28, 24, 0.036, "ceramic_567985")
        for y in range(24):
            m.box(4.04 * s, y + 0.5, 0.04, 0.28, 0.025, 0.02, IRON)
    # Looking up from a dry pool: the water surface stays at the deep-end line.
    m.box(0, 12, 6.1, 8.4, 24, 0.16, "water_699EA6")
    for i in range(3):
        y = 4 + i * 8
        for k in range(13):
            x = (k - 6) * 0.61
            z = 5.48 + 0.31 * (x / 4) ** 2
            m.face(
                [(x - 0.3, y, z), (x, y + 0.12, z - 0.41), (x + 0.3, y, z)],
                "fabric_92372A" if (k + i) % 2 else PAPER,
            )
            m.tube((x - 0.31, y, z), (x + 0.31, y, z), 0.01, DARK, 4)
    return m


def schoolBuoys():
    m = Mesh("schoolBuoys")
    for j in range(22):
        y = (j - 11) * 0.31
        mat = "plastic_CA5332" if (j // 3) % 2 == 0 else PORCELAIN
        m.tube((0, y, 0), (0, y + 0.28, 0), 0.101, mat, 8)
        m.tube((0, y + 0.108, 0), (0, y + 0.149, 0), 0.124, mat, 8)
    m.tube((0, -3.4, 0), (0, 3.4, 0), 0.022, IRON)
    return m


def pendant(m, x, y, z, top, shade=IRON):
    m.tube((x, y, z + 0.29), (x, y, top), 0.014, IRON, 5)
    m.tube((x, y, z), (x, y, z + 0.27), 0.36, shade, 14, 0.08)
    m.tube((x, y, z - 0.02), (x, y, z + 0.01), 0.337, EMIT, 14)
    m.tube((x, y, z + 0.24), (x, y, z + 0.38), 0.088, BRASS, 8)


def schoolDetention():
    m = Mesh("schoolDetention")
    # Lined slates disappear toward the edges of the room.
    for i in range(6):
        y = 2 + 4 * i
        for index in (-1, 0, 1):
            m.floor(
                index * 5.6,
                y,
                0,
                5.6,
                4,
                "custom_172B29" if index == 0 else "custom_172B2A",
                uv=UV if index != -1 else [(1 - u, v) for u, v in UV],
            )
        for side in (-1, 1):
            for j in range(2):
                x = side * (3.37 + j * 1.72)
                # Desk faces away from the lane: each seated child is at the inner edge.
                m.box(x, y, 0.698, 0.58, 0.89, 0.072, OAK, 0.026)
                m.box(x, y, 0.61, 0.47, 0.79, 0.104, IRON, 0.018)
                for dx in (-0.21, 0.21):
                    for dy in (-0.345, 0.345):
                        m.box(x + dx, y + dy, 0.29, 0.038, 0.038, 0.58, IRON)
                m.box(x - 0.48 * side, y, 0.38, 0.41, 0.51, 0.043, OAK, 0.018)
                m.box(x - 0.69 * side, y, 0.628, 0.035, 0.5, 0.19, OAK, 0.011)
                for dy in (-0.19, 0.19):
                    m.box(x - 0.68 * side, y + dy, 0.31, 0.035, 0.043, 0.62, IRON)
                m.floor(x, y + 0.085, 0.736, 0.29, 0.21, PAPER)
                m.box(x - 0.143, y - 0.165, 0.741, 0.013, 0.19, 0.015, BRASS)
            pendant(m, side * 3.37, y, 3.36, 8.4)
    m.box(0, 21, 5.37, 6.42, 0.174, 1.75, OAK)
    m.front(0, 20.905, 5.37, 6.21, 1.56, "custom_263E37")
    m.box(0, 20.87, 4.57, 6.36, 0.178, 0.062, BRASS)
    for x in (-2.78, 2.78):
        m.tube((x, 21, 6.2), (x, 21, 12), 0.024, BRASS, 6)
    return m


def schoolCafeteria():
    m = Mesh("schoolCafeteria")
    m.box(0, 12, 6.04, 9.76, 24, 0.08, LIME)
    for i in range(3):
        m.floor(0, 4 + i * 8, 0, 10, 8, "custom_A4977B")
    for side in (-1, 1):
        m.box(4.9 * side, 12, 3, 0.18, 24, 6, "tile_ABC1B3")
        m.box(4.74 * side, 12, 0.1, 0.12, 24, 0.2, IRON)
        for z in (1.65, 3.54, 4.82):
            m.box(4.71 * side, 12, z, 0.18, 24, 0.10, "enamel_69392E")
        for i in range(3):
            y = 4 + i * 8
            pendant(m, side * 2.89, y, 4.12, 6, "enamel_69392E")
            m.box(4.58 * side, y, 2.68, 0.36, 6, 1.55, IRON)
            m.box(4.33 * side, y, 1.93, 0.74, 6.06, 0.098, SILVER, 0.042)
            for k in range(17):
                m.side(side, 4.385, y, 2.13 + k * 0.074, 5.86, 0.057, SILVER)
            m.box(4.32 * side, y, 3.33, 0.12, 5.8, 0.05, EMIT)
            m.box(3.56 * side, y, 0.77, 1.12, 4.95, 0.092, "enamel_C9B78E", 0.038)
            m.box(3.56 * side, y, 0.724, 1.14, 4.97, 0.036, IRON, 0.036)
            for delta in (-1.46, 0, 1.46):
                m.box(3.56 * side, y + delta, 0.39, 0.11, 0.12, 0.78, SILVER)
                m.box(3.32 * side, y + delta, 0.039, 1.46, 0.09, 0.074, IRON, 0.009)
                m.tube((2.78 * side, y + delta, 0.06), (2.78 * side, y + delta, 0.406), 0.052, SILVER)
                m.tube((2.78 * side, y + delta, 0.4), (2.78 * side, y + delta, 0.47), 0.24, "enamel_69392E", 14)
                m.box(3.37 * side, y + delta, 0.83, 0.47, 0.34, 0.029, SILVER, 0.041)
                m.tube(
                    (3.6 * side, y + delta + 0.23, 0.83),
                    (3.6 * side, y + delta + 0.23, 1.02),
                    0.051,
                    PAPER,
                    8,
                    0.064,
                )
        for i in range(24):
            m.box(4.67 * side, i + 0.5, 5.39, 0.04, 0.92, 0.72, "window_FFE8C3")
    for j in range(0, 24, 4):
        m.box(0, j + 0.18, 5.84, 9.6, 0.28, 0.32, IRON)
    return m


def schoolTray():
    m = Mesh("schoolTray")
    m.box(0, 0, 0, 0.74, 0.49, 0.028, SILVER, 0.052)
    for x in (-0.36, 0.36):
        m.box(x, 0, 0.025, 0.025, 0.456, 0.049, SILVER, 0.008)
    for y in (-0.238, 0.238):
        m.box(0, y, 0.025, 0.704, 0.026, 0.049, SILVER, 0.008)
    m.box(0.095, 0, 0.025, 0.045, 0.444, 0.04, SILVER, 0.011)
    m.box(0.234, 0, 0.025, 0.241, 0.04, 0.04, SILVER, 0.011)
    return m


def schoolLibrary():
    m = Mesh("schoolLibrary")
    m.floor(0, 12, 0, 9.4, 24, OAK)
    for i in range(3):
        m.floor(0, 4 + i * 8, 0.005, 5.45, 8, "custom_5D1F20")
    for s in (-1, 1):
        m.box(s * 4.55, 12, 3.56, 0.34, 24, 7.12, "wood_402818")
        for i in range(6):
            m.side(s, 4.27, 2 + i * 4, 1.91, 4, 3.4, "custom_79563C")
            m.side(s, 4.27, 2 + i * 4, 4.49, 4, 1.7, "custom_79563C", [(0, 0), (1, 0), (1, 0.5), (0, 0.5)])
        for i in range(13):
            m.box(s * 4.228, 12, 0.2 + 0.428 * i, 0.23, 24, 0.056, OAK)
        for i in range(12):
            m.box(s * 4.17, 1 + i * 2, 2.89, 0.3, 0.081, 5.78, OAK, 0.024)
        m.box(s * 4.025, 12, 5.48, 0.44, 24, 0.183, BRASS)
        m.tube((s * 3.92, 0, 4.01), (s * 3.92, 24, 4.01), 0.041, BRASS)
        for i in range(3):
            y = i * 8 + 4
            for v in (-0.32, 0.32):
                m.tube((s * 3.21, y + v, 0.02), (s * 3.92, y + v, 4.11), 0.043, OAK, 6)
            for k in range(11):
                m.box(s * (3.26 + k * 0.063), y, 0.29 + k * 0.348, 0.11, 0.66, 0.043, OAK)
            dy = y - (2 if s < 0 else -2)
            m.box(s * 3.23, dy, 0.79, 0.93, 1.65, 0.098, OAK, 0.034)
            for dx in (-0.36, 0.36):
                for j in (-0.63, 0.63):
                    m.box(s * 3.23 + dx, dy + j, 0.382, 0.08, 0.08, 0.764, OAK)
            m.tube((s * 3.25, dy, 0.84), (s * 3.25, dy, 0.88), 0.139, BRASS)
            m.tube((s * 3.25, dy, 0.875), (s * 3.25, dy, 1.25), 0.021, BRASS)
            m.box(s * 3.25, dy, 1.283, 0.29, 0.477, 0.16, "lamp_408958", 0.071)
            m.box(s * 3.25, dy, 1.197, 0.208, 0.401, 0.017, EMIT)
            for j in range(4):
                m.box(s * 3.08, dy + 0.45, 0.882 + j * 0.076, 0.371, 0.283, 0.071, "wood_723F2B")
                m.side(s, 2.89, dy + 0.45, 0.882 + j * 0.076, 0.246, 0.045, PAPER)
    for i in range(3):
        y = 4 + i * 8
        pendant(m, 0, y, 5.07, 7.1)
        for j in range(17):
            x1 = (j / 17 - 0.5) * 8.43
            x2 = ((j + 1) / 17 - 0.5) * 8.43
            m.tube((x1, y, 7.08 - x1 * x1 * 0.087), (x2, y, 7.08 - x2 * x2 * 0.087), 0.104, OAK, 6)
    m.box(0, 12, 7.17, 9.4, 24, 0.1, "wood_402818")
    return m


def schoolOffice():
    m = Mesh("schoolOffice")
    ceiling(m, w=9.8)
    m.floor(0, 12, 0, 9.8, 24, "tile_A1AAA2")
    for s in (-1, 1):
        m.box(s * 4.53, 12, 2.91, 0.46, 24, 5.82, IRON)
        for i in range(24):
            y = i + 0.5
            for j in range(8):
                z = 0.379 + j * 0.713
                x = 4.23 - (0.11 if rand.random() < 0.06 else 0)
                m.side(s, x, y, z, 0.96, 0.688, "enamel_777F75", tint=rand.uniform(0.82, 1.0))
                m.side(s, x - 0.006, y, z + 0.11, 0.21, 0.08, PAPER)
                m.side(s, x - 0.033, y, z - 0.038, 0.31, 0.063, SILVER)
        for i in range(3):
            y = (4 if s < 0 else 1.9) + i * 8
            m.box(s * 3.56, y, 0.77, 0.81, 2.2, 0.105, OAK, 0.02)
            for j in (-0.8, 0.8):
                m.box(s * 3.56, y + j, 0.36, 0.7, 0.4, 0.72, IRON, 0.032)
            m.box(s * 3.72, y, 1.17, 0.22, 0.67, 0.49, "plastic_C6BFAD", 0.045)
            m.side(s, 3.604, y, 1.17, 0.582, 0.396, "glass_233630")
            m.box(s * 3.38, y, 0.85, 0.247, 0.62, 0.056, "plastic_C6BFAD", 0.017)
            m.box(s * 3.43, y + 0.66, 1.011, 0.41, 0.31, 0.364, PAPER)
    m.box(0, 14, 4.47, 3.36, 0.19, 0.864, DARK)
    for x in (-1.42, 1.42):
        m.tube((x, 14, 4.85), (x, 14, 5.82), 0.026, IRON)
    return m


def schoolGym(late=False):
    m = Mesh("schoolGymRed" if late else "schoolGym")
    for i in range(2):
        m.floor(0, 6 + 12 * i, 0, 12, 12, "custom_592622" if late else "custom_A58251")
    m.box(0, 12, 9.1, 17.5, 24, 0.21, IRON if late else LIME)
    for s in (-1, 1):
        if late:
            # Heavy crimson theatre velvet, pleated separately from the walls.
            for i in range(256):

                def fold(j, z):
                    w = 2 * pi * j / 5
                    return (
                        s * (4.27 + 0.12 * cos(w) + 0.05 * sin(w / 4) + 0.09 * sin(z * 0.63 + w / 3)),
                        j * 24 / 256,
                        z,
                    )

                m.face(
                    [fold(i, 0), fold(i, 9), fold(i + 1, 9), fold(i + 1, 0)][::s],
                    "fabric_7D1822",
                    tint=0.71 + 0.25 * sin(i * 2 * pi / 5),
                )
        else:
            m.box(s * 8.72, 12, 4.5, 0.24, 24, 9, "brick_985A42")
            for j in range(6):
                m.box(s * (4.35 + j * 0.712), 12, 0.23 + j * 0.46, 0.71, 24, 0.46, BLUE)
                m.box(s * (4.32 + j * 0.712), 12, 0.46 + j * 0.46, 0.73, 24, 0.064, OAK)
                m.box(s * (3.93 + j * 0.712), 12, 0.46 + j * 0.46, 0.03, 24, 0.035, BRASS)
            for y in (4, 12, 20):
                m.side(s, 8.58, y, 6.52, 6.1, 3.7, WINDOW)
                for k in range(7):
                    m.box(s * 8.5, y + k - 3, 6.52, 0.15, 0.078, 3.76, SILVER)
                for z in (4.64, 6.52, 8.4):
                    m.box(s * 8.5, y, z, 0.15, 6.1, 0.094, SILVER)
                # Suspended backboard, rim and cotton net.
                for delta in (-0.48, 0.48):
                    m.tube((s * 4.72, y + delta, 3.51), (s * 7.42, y + delta, 8.95), 0.047, IRON)
                m.box(s * 4.63, y, 3.74, 0.07, 1.94, 1.22, PORCELAIN)
                for delta in (-0.34, 0.34):
                    m.box(s * 4.581, y + delta, 3.62, 0.03, 0.039, 0.56, "enamel_A04229")
                for z in (3.34, 3.9):
                    m.box(s * 4.581, y, z, 0.03, 0.72, 0.039, "enamel_A04229")
                m.box(s * 4.49, y, 3.23, 0.22, 0.18, 0.046, "enamel_A04229")
                for k in range(12):

                    def rim(j, r=0.26, z=3.23):
                        return (s * 4.16 + r * sin(j * pi / 6), y + r * cos(j * pi / 6), z)

                    m.tube(rim(k), rim(k + 1), 0.019, "enamel_A04229", 5)
                    m.tube(rim(k), rim(k + 1, 0.188, 2.87), 0.007, PAPER, 4)
                    m.tube(rim(k), rim(k - 1, 0.188, 2.87), 0.007, PAPER, 4)
    for i in range(3):
        y = i * 8 + 4
        for z in (8.05, 8.91):
            m.box(0, y, z, 17.4, 0.147, 0.12, IRON)
        for k in range(-8, 8):
            m.tube((k, y, 8.05 + k % 2 * 0.86), (k + 1, y, 8.05 + (k + 1) % 2 * 0.86), 0.071, IRON, 4)
        for x in (-2.5, 2.5):
            pendant(m, x, y, 6.58, 8.91)
    return m


def schoolScore():
    m = Mesh("schoolScore")
    m.box(0, 17, 5.91, 4.3, 0.17, 1.86, DARK)
    for x in (-1.8, 1.8):
        m.tube((x, 17, 6.8), (x, 17, 9), 0.038, IRON)
    m.front(0, 16.901, 5.91, 4.08, 1.64, "custom_131414")
    return m


def schoolGymRed():
    return schoolGym(True)


def schoolRope():
    m = Mesh("schoolRope")
    m.tube((0, 0, -5.8), (0, 0, 0), 0.035, "fabric_B9925C", 7)
    for k in range(11):
        m.tube((0, 0, -0.5 - k * 0.52), (0, 0, -0.61 - k * 0.52), 0.071, "fabric_B9925C", 8)
    return m


def conifer(m, x, y, h):
    m.tube((x, y, 0), (x, y, h), h * 0.024, "wood_48352E", 7, 0.035)
    for k in range(11):
        z = h * (0.18 + k * 0.068)
        r = h * 0.24 * (1 - k * 0.09)
        high = z + 0.156 * h
        for i in range(22):

            def branch(j):
                a = j * pi / 11 + k * 0.66
                l = r * (1 - 0.64 * (j % 2) + rand.uniform(-0.22, 0.22))
                return (x + l * cos(a), y + l * sin(a), z + 0.27 * l * rand.uniform(-1, 1))

            col = "grass_304938" if k < 6 else "grass_496748"
            p, q = branch(i), branch(i + 1)
            m.face([p, q, (x, y, high)], col, tint=rand.uniform(0.73, 1.11))
            if i % 2 == 0:
                tip = (1.19 * p[0] - 0.19 * x, 1.19 * p[1] - 0.19 * y, p[2] + 0.039 * h)
                m.face([tip, (p[0] + 0.068, p[1] + 0.043, p[2] - 0.053), q], col)


def schoolYard():
    m = Mesh("schoolYard")
    m.floor(0, 12, -0.065, 50, 24, "grass_536341")
    for i in range(4):
        m.floor(0, 3 + 6 * i, 0, 6, 6, "custom_51504B")
    for s in (-1, 1):
        m.box(s * 3.68, 12, 0.014, 1.37, 24, 0.075, "concrete_B7AD95")
        for i in range(12):
            m.box(3.02 * s, 1 + 2 * i, 0.065, 0.154, 1.98, 0.14, "concrete_C0B599", 0.015)
        for i in range(27):
            x, y = s * rand.uniform(2.67, 4.31), rand.uniform(0.06, 23.94)
            m.face(
                [
                    (x - 0.036, y, 0.095),
                    (x + 0.052, y + 0.017, 0.096),
                    (x + 0.082, y + 0.1, 0.099),
                    (x + 0.012, y + 0.08, 0.09),
                ],
                "grass_AC722E",
            )
    m.box(-10.73, 12, 4.45, 4.6, 24, 8.92, "brick_97533C")
    for z in (0.54, 4.35, 8.69):
        m.box(-8.31, 12, z, 0.39, 24, 0.22, "concrete_A79481")
    for i in range(4):
        y = 3 + 6 * i
        for z in (2.55, 6.56):
            m.box(-8.4, y, z, 0.37, 4.42, 2.92, IRON)
            m.side(-1, 8.19, y, z, 4.31, 2.8, "glass_526978")
            m.box(-8.27, y, z - 1.47, 0.75, 4.6, 0.13, "concrete_B7AD95")
            for k in range(-2, 3):
                m.box(-8.16, y + k * 0.72, z, 0.078, 0.063, 2.82, SILVER)
            m.box(-8.14, y, z + 0.1, 0.078, 4.31, 0.049, SILVER)
        m.box(-8.19, y - 2.73, 4.37, 0.46, 0.46, 8.74, "brick_97533C")
        if i % 2 == 0:
            m.tube((-4.01, y, 0), (-4.01, y, 5.72), 0.086, IRON, 9, 0.044)
            m.tube((-4.01, y, 5.69), (-3.21, y, 5.99), 0.046, IRON)
            m.box(-2.91, y, 5.98, 0.73, 0.28, 0.145, IRON, 0.06)
            m.box(-2.91, y, 5.89, 0.61, 0.24, 0.047, EMIT, 0.05)
    for i in range(16):
        m.box(6.01, i * 1.5, 1.17, 0.063, 0.064, 2.38, IRON)
        for k in range(7):
            m.box(6.01, i * 1.5 + 0.206 * k, 1.17, 0.023, 0.024, 2.17, IRON)
    for z in (0.19, 1.86, 2.24):
        m.box(6.01, 12, z, 0.08, 24, 0.076, IRON)
    for i in range(14):
        conifer(m, rand.uniform(7.55, 15.3), rand.uniform(1.7, 22.3), rand.uniform(3.94, 9.6))
    return m


# Pack the studio bakes into the Blender file so the model reads correctly
# with Material Preview on, even if the .blend is moved out of this repo.
BAKES = {
    "custom_A4977B": ("lunch", "lunch-n", "lunch-r"),
    "custom_172B2A": ("desks", None, None),
    FLOOR: ("floor", "floor-n", "floor-r"),
    WINDOW: ("glass", "glass-n", None),
    LOCKER: ("locker", "locker-n", None),
    BANNER: ("banner", None, None),
    ROOM: ("rooms", None, None),
    POSTER: ("posters", None, None),
    "custom_51504B": ("road", None, "road-r"),
    "custom_AFCDD0": ("pool", "pool-n", None),
    "custom_79989F": ("pool-wall", "pool-n", None),
    "custom_172B29": ("lines", None, None),
    "custom_263E37": ("blackboard", None, None),
    "custom_79563C": ("books", None, None),
    "custom_5D1F20": ("carpet", None, None),
    "custom_A58251": ("court", "court-n", None),
    "custom_592622": ("red", "court-n", None),
    "custom_131414": ("score", None, None),
}


def preview_materials():
    for mat in bpy.data.materials:
        mat.use_nodes = True
        graph = mat.node_tree
        shader = graph.nodes.get("Principled BSDF")
        if not shader:
            continue
        shader.inputs["Base Color"].default_value = mat.diffuse_color
        if mat.name.startswith(("window_", "lamp_")):
            shader.inputs["Emission Color"].default_value = mat.diffuse_color
            shader.inputs["Emission Strength"].default_value = 1.7
        if mat.name not in BAKES:
            continue

        def image(key, y):
            node = graph.nodes.new("ShaderNodeTexImage")
            node.location = (-640, y)
            path = school_textures.ASSETS / f"school-{key}.jpg"
            tex = bpy.data.images.load(str(path), check_existing=True)
            node.image = tex
            if not tex.packed_file:
                tex.pack()
            return node

        albedo, normal, rough = BAKES[mat.name]
        texture = image(albedo, 300)
        graph.links.new(texture.outputs["Color"], shader.inputs["Base Color"])
        if mat.name == WINDOW:
            graph.links.new(texture.outputs["Color"], shader.inputs["Emission Color"])
            shader.inputs["Emission Strength"].default_value = 1.5
        if normal:
            texture = image(normal, -50)
            texture.image.colorspace_settings.name = "Non-Color"
            bump = graph.nodes.new("ShaderNodeNormalMap")
            bump.location = (-270, -90)
            graph.links.new(texture.outputs["Color"], bump.inputs["Color"])
            graph.links.new(bump.outputs["Normal"], shader.inputs["Normal"])
        if rough:
            texture = image(rough, -410)
            texture.image.colorspace_settings.name = "Non-Color"
            graph.links.new(texture.outputs["Color"], shader.inputs["Roughness"])


def reexport():
    """Preserve edits in school.blend. The layout offset is for artists only."""
    from bell import export

    bpy.ops.wm.open_mainfile(filepath=str(HERE / "school.blend"))
    for obj in bpy.context.scene.objects:
        if "assembly" not in obj:
            continue
        obj.location.x -= obj["layout_x"]
        bpy.context.view_layer.update()
        export(obj["assembly"], [obj])


def build():
    from bell import export

    bpy.ops.wm.read_factory_settings(use_empty=True)
    modules = [
        schoolHall,
        schoolBanner,
        schoolClock,
        schoolSecond,
        schoolGate,
        schoolPool,
        schoolBuoys,
        schoolDetention,
        schoolCafeteria,
        schoolTray,
        schoolLibrary,
        schoolOffice,
        schoolGym,
        schoolGymRed,
        schoolRope,
        schoolYard,
        schoolScore,
    ]
    for i, make in enumerate(modules):
        mesh = make()
        ob = mesh.finish()
        export(mesh.name, [ob])
        ob.location.x = i * 32
        ob["assembly"] = mesh.name
        ob["layout_x"] = i * 32
        print(mesh.name, len(mesh.faces), "faces")
    preview_materials()
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "school.blend"), compress=True)


if __name__ == "__main__":
    if "--from-blend" in sys.argv:
        reexport()
    else:
        school_textures.build()
        build()
