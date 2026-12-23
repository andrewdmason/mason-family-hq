"""Procedural light and surface bakes for After the Bell. Rebuild with school.py."""

from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import numpy as np
import random, math

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / "ios/Tuttles/Shared/Math/MathAssets/bell"
FONTS = Path("/System/Library/Fonts/Supplemental")
rng = np.random.default_rng(8907)
rand = random.Random(322)


def save(key, image, quality=91):
    if not isinstance(image, Image.Image):
        image = Image.fromarray(np.clip(image, 0, 255).astype(np.uint8))
    image.convert("RGB").save(ASSETS / f"school-{key}.jpg", quality=quality)


def pattern(h, w, scale):
    small = rng.normal(0, 1, (max(2, int(h / scale)), max(2, int(w / scale)))).astype("float32")
    return np.asarray(Image.fromarray(small).resize((w, h), Image.Resampling.BICUBIC))


def smooth(t):
    t = np.clip(t, 0, 1)
    return t * t * (3 - 2 * t)


def grid(t, step):
    return np.abs((t + step / 2) % step - step / 2)


def gradient(height, key):
    y, x = np.gradient(height)
    vec = np.dstack((-x, y, np.ones_like(x)))
    vec /= np.linalg.norm(vec, axis=2, keepdims=True)
    save(key, 127.5 + vec * 127.5, 94)


def terrazzo():
    # 8 m bay. Integrate the projection of the window frame onto the waxed floor.
    n = 1024
    z, x = np.mgrid[0:n, 0:n].astype("float32") / n
    z = (1 - z) * 8
    x = (x - 0.5) * 8.4
    stain = pattern(n, n, 90) * 0.55 + pattern(n, n, 22) * 0.33 + pattern(n, n, 7) * 0.21
    micro = pattern(n, n, 1)
    flakes = pattern(n, n, 1.7)
    stone = pattern(n, n, 2.3)
    grain = micro * 4 - 24 * (flakes > 1.55) + 19 * (stone > 1.3) - (stone < -1.72) * 39 + stain * 4
    seams = np.minimum(grid(x + 0.35, 0.7), grid(z, 1))
    joint = 1 - smooth((seams - 0.001) / 0.009)
    edge = np.abs(x)
    floor = np.full((n, n, 3), [155, 149, 130], dtype="float32")
    floor[(edge > 2.8) & (edge < 3.5)] = [63, 76, 75]
    floor[edge > 3.5] = [100, 104, 92]
    floor[(edge > 2.68) & (edge < 2.71)] = [133, 101, 54]
    floor[(edge > 2.73) & (edge < 2.76)] = [53, 68, 72]
    # fine scuffs and shoe marks
    scratches = Image.new("L", (n, n))
    d = ImageDraw.Draw(scratches)
    for _ in range(600):
        a, b = rand.randrange(n), rand.randrange(n)
        d.line((a, b, a + rand.randint(-10, 10), b + rand.randint(-25, 25)), rand.randint(2, 20), 1)
    for i in range(9):
        a, b = rand.randrange(110, n - 110), rand.randrange(110, n - 110)
        r = rand.randint(10, 59)
        d.arc(
            (a - r, b - r, a + r, b + r), 30 + rand.randint(0, 15), rand.randint(62, 146), rand.randint(16, 42), 2
        )
    scratch = np.asarray(scratches).astype("float32")
    height = 0.055 * micro + 0.07 * flakes + 0.015 * grain - joint * 0.62 - scratch * 0.003
    gradient(height, "floor-n")
    # fresh tracks, irregular water streaks breaking the reflection
    wet = smooth((0.12 - stain + 0.68 * np.exp(-(((x + 2.5) / 0.78) ** 2)) + micro * 0.08) * 3 - 0.32)
    save("floor-r", 136 + micro * 8 + stain * 12 + joint * 43 - 84 * wet + scratch, 92)
    base = (floor + (grain - scratch)[..., None]) * (1 - 0.35 * joint - 0.12 * wet)[..., None]
    edgeShade = 0.42 + 0.58 * smooth((4.08 - edge) / 0.85)
    lamps = np.exp(-(((edge - 1.62) / 0.23) ** 2)) * np.exp(-((grid(z - 1.6, 4) / 0.86) ** 4))
    for late, key in [(False, "floor"), (True, "again")]:
        dx = x + 4.2
        v = dx * 0.49
        u = grid(z + dx * 0.43 - 3, 8)
        frame = np.minimum(2.16 - u, np.minimum(v - 1.08, 4.72 - v))
        frame = np.minimum(frame, np.minimum(grid(u, 1.08) - 0.033, grid(v - 1.08, 1.82) - 0.045))
        lit = smooth(0.51 + frame / (0.07 + dx * 0.009))
        bounced = smooth(0.5 + (2.3 - u) / 1.65) * smooth(0.6 + (v - 0.8) / 2.2)
        reflection = wet * 0.55 * np.exp(-(((x + 2.35) / 0.6) ** 2)) * smooth((2.3 - grid(z - 3, 8)) / 0.28)
        if not late:
            light = (
                np.array([0.54, 0.60, 0.68])
                + lit[..., None] * [0.72, 0.54, 0.28]
                + bounced[..., None] * [0.17, 0.13, 0.08]
            )
            rgb = base * light + reflection[..., None] * [124, 120, 107] + lamps[..., None] * [22, 22, 18]
        else:
            light = np.array([0.49, 0.65, 0.68]) * (0.64 + 0.32 * np.cos((z - 1.7) * np.pi / 2))[..., None]
            rgb = base * light + lamps[..., None] * [31, 55, 49] + reflection[..., None] * [8, 22, 26]
        save(key, rgb * edgeShade[..., None], 93)


def glass():
    n = 768
    v, u = np.mgrid[0:n, 0:n].astype("float32") / n
    branches = pattern(n, n, 36) + 0.6 * pattern(n, n, 12) + 0.32 * pattern(n, n, 5)
    trees = smooth((v - 0.69 + branches * 0.038 + 0.13 * np.cos(u * 7) + u * 0.08) * 20)
    drops = Image.new("L", (n, n))
    d = ImageDraw.Draw(drops)
    for _ in range(5000):
        x, y = rand.randint(0, n), rand.randint(0, n)
        r = rand.choice([1, 1, 1, 1, 2, 2, 3])
        if rand.random() < 0.037:
            d.line((x, y, x + rand.randint(-3, 3), y - rand.randint(22, 120)), rand.randint(20, 66), 1)
        d.ellipse((x - r, y - r, x + r, y + r), rand.randint(60, 250))
    rain = np.asarray(drops.filter(ImageFilter.GaussianBlur(0.8))).astype("float32")
    rim = np.minimum(np.minimum(v, u), np.minimum(1 - v, 1 - u))
    streak = np.asarray(
        Image.fromarray(rng.normal(0, 1, (8, 180)).astype("float32")).resize((n, n), Image.Resampling.BICUBIC)
    )
    height = 0.008 * rain + 0.005 * streak
    gradient(height, "glass-n")
    for dark, key in [(False, "glass"), (True, "void")]:
        sky = [143, 171, 189] if not dark else [9, 18, 28]
        light = [159, 92, -3] if not dark else [31, 43, 51]
        glow = np.exp(-((v - 0.63) ** 2 + (u - 0.69) ** 2) * 3)
        field = (
            np.array(sky)
            + glow[..., None] * light
            - trees[..., None] * ([116, 99, 87] if not dark else [16, 22, 27])
        )
        base = Image.fromarray(field.clip(0, 255).astype("uint8")).filter(ImageFilter.GaussianBlur(6))
        value = np.asarray(base).astype("float32") * (0.55 + 0.45 * smooth(rim * 22))[..., None]
        save(key, value + (streak * 4 + np.gradient(rain, axis=0) * 0.7)[..., None])


def text(im, rect, copy, fill, font="Impact.ttf", width=0):
    x, y, w, h = rect
    t = Image.new("RGB", (w, h), fill)
    f = ImageFont.truetype(str(FONTS / font), 240)
    b = f.getbbox(copy)
    canvas = Image.new("L", (b[2] - b[0] + 2 * width, b[3] - b[1] + 2 * width))
    ImageDraw.Draw(canvas).text((width - b[0], width - b[1]), copy, font=f, fill=255, stroke_width=width)
    im.paste(t, (x, y), canvas.resize((w, h), Image.Resampling.LANCZOS))


def signage():
    for late in [False, True]:
        im = Image.new("RGB", (1024, 208), "#18314a")
        d = ImageDraw.Draw(im)
        for y in [10, 189]:
            d.rectangle((0, y, 1024, y + 7), "#d6aa54")
        text(im, (123, 45, 778, 119), "HOME OF THE OTTERS", "#a87b43", width=3)
        text(im, (128, 43, 768, 116), "HOME OF THE OTTERS", "#f6eacc")
        for x in (66, 958):
            d.polygon(
                [
                    (
                        x + math.sin(math.pi * i / 5) * (41 if i % 2 == 0 else 18),
                        104 - math.cos(math.pi * i / 5) * (41 if i % 2 == 0 else 18),
                    )
                    for i in range(10)
                ],
                "#c49a56",
            )
        y, x = np.mgrid[:208, :1024]
        cloth = pattern(208, 1024, 1) * 0.035 + pattern(208, 1024, 23) * 0.027
        save("banner", np.asarray(im) * (0.88 + 0.065 * np.sin(x / 18) + cloth)[..., None])
        im = Image.new("RGB", (1024, 256), "#24362f")
        d = ImageDraw.Draw(im)
        d.rectangle((5, 5, 1019, 251), outline="#c69457", width=4)
        for col in range(4):
            text(
                im,
                (col * 256 + 26, 60, 204, 135),
                "101" if late else str(101 + col * 3),
                "#f2ebdb",
                "Arial Bold.ttf",
            )
        save("rooms-again" if late else "rooms", im)
        im = Image.new("RGB", (512, 768), "#dbd2b8")
        d = ImageDraw.Draw(im)
        for i, title in enumerate(["SCIENCE", "GO OTTERS", "PHOTO DAY", "MATH CLUB"]):
            x, y = i % 2 * 256, i // 2 * 384
            c = ["#936042", "#375565", "#834335", "#586859"][i] if not late else "#312e29"
            d.rectangle((x + 8, y + 8, x + 248, y + 376), outline=c, width=5)
            text(im, (x + 21, y + 36, 214, 54), "YOU ARE" if late else title, c)
            text(im, (x + 23, y + 107, 210, 121), "LATE" if late else ["FAIR", "WIN!", "FRI", "3:15"][i], c)
            for j in range(5):
                d.line((x + 25, y + 260 + j * 16, x + rand.randint(135, 221), y + 260 + j * 16), c, 5)
        save("posters-again" if late else "posters", im)


def locker():
    y, x = np.mgrid[:768, :176].astype("float32")
    d = np.minimum(np.minimum(x, 175 - x), np.minimum(y, 767 - y))
    grain = pattern(768, 176, 1)
    stain = pattern(768, 176, 21)
    edge = (d < 6 + 2 * stain) & (grain > 0.32)
    paint = np.full((768, 176, 3), [48, 89, 121], dtype="float32")
    paint[edge] = [135, 129, 111]
    mask = np.hypot((x - 42) * 2, y - 375) < 55 + stain * 7
    paint[mask & (grain > 1.2)] = [137, 127, 104]
    paint *= ((0.64 + 0.36 * smooth(d / 9)) * (0.66 + 0.34 * smooth((768 - y) / 115)))[..., None]
    save("locker", paint + (grain * 4 + stain * 5)[..., None])
    gradient(0.035 * grain + 0.11 * stain + 0.65 * smooth(d / 8) - 0.13 * edge, "locker-n")


def build():
    global rng, rand
    rng = np.random.default_rng(8907)
    rand = random.Random(322)
    ASSETS.mkdir(parents=True, exist_ok=True)
    terrazzo()
    glass()
    signage()
    locker()
    natatorium()
    detention()
    fieldhouse()
    stacks()
    leftLane()
    cafeteria()


def natatorium():
    # Photons on a perturbed, periodic two-dimensional lattice. Accumulate
    # refracted ray endpoints to obtain the moving pool light, then low-pass.
    n = 1024
    y, x = np.mgrid[:n, :n].astype("float32") * (2 * np.pi / n)
    h = np.zeros_like(x)
    for i in range(29):
        a, b = rand.randint(1, 11), rand.randint(-11, 11)
        h += np.sin(a * x + b * y + rand.random() * 6) / (a * a + b * b)
    dy, dx = np.gradient(h)
    y, x = np.mgrid[:n, :n].astype("float32")
    uv = np.rint((y + dy * 7000) % n) * n + np.rint((x + dx * 7000) % n)
    density = np.bincount(uv.astype(int).ravel(), minlength=n * n)[: n * n].reshape((n, n))
    caustic = Image.fromarray(np.clip(density * 41, 0, 255).astype("uint8")).filter(ImageFilter.GaussianBlur(2))
    rays = np.asarray(caustic.resize((512, 512), Image.Resampling.LANCZOS)).astype("float32")
    light = smooth((rays - 26) / 67)
    save("caustic", light[..., None] * [96, 188, 212] + [1, 8, 11])
    smear = pattern(n, n, 33) * 0.8 + pattern(n, n, 16) * 0.6 + pattern(n, n, 4) * 0.22
    seam = 1 - smooth((np.minimum(grid(x, 32), grid(y, 32)) - 1) / 1.4)
    tile = np.asarray(
        Image.fromarray(rng.normal(0, 1, (32, 32)).astype("float32")).resize((n, n), Image.Resampling.NEAREST)
    )
    gradient((1 - seam) * 2 + smear * 0.09, "pool-n")
    value = 1 - seam * 0.43 + tile * 0.06 + smear * 0.045
    for side, key in [(True, "pool-wall"), (False, "pool")]:
        field = np.full((n, n, 3), [168, 202, 206], dtype="float32")
        if side:
            field[(y > 126) & (y < 223)] = [27, 77, 94]
            field[(y > 229) & (y < 258)] = [43, 125, 139]
            brightness = (
                0.52
                + 0.49 * (1 - y / n) ** 0.95
                + 0.19 * np.cos(3 * x / n * np.pi * 2) * np.exp(-(((y - 250) / 520) ** 2))
            )
        else:
            field[np.abs(x - 512) < 32] = [24, 67, 83]
            field[(np.abs(x - 512) < 144) & (np.abs(y - 510) < 20)] = [24, 67, 83]
            brightness = 0.64 + 0.31 * np.sin(x / n * np.pi)
            brightness += 0.42 * np.exp(-((grid(y - 256, 512) / 110) ** 2) - (np.minimum(x, n - x) / 115) ** 2)
        save(key, field * (brightness * value)[..., None])


def detention():
    # Blackboard chalk dust, ghost lettering and pools under pendant fixtures.
    n = 768
    y, x = np.mgrid[:n, :n].astype("float32")
    rgb = Image.new("RGB", (n, n), "#172b29")
    for i in range(15):
        text(
            rgb,
            (22, 8 + i * 51, 720, 35),
            "I will not run.   I will not run.   I will not run.",
            "#969888",
            "Chalkboard.ttc",
        )
    pat = pattern(n, n, 1) * 3 + pattern(n, n, 8) * 2 + pattern(n, n, 40) * 5
    z = np.asarray(rgb).astype("float32") * (1 + 0.1 * pattern(n, n, 12))[..., None] + pat[..., None]
    shade = 0.19 + 1.25 * np.exp(-(((x / n - 0.5) * 2.1) ** 2) - ((y / n - 0.5) * 3) ** 2)
    save("lines", z * shade[..., None])
    # Edge desks cast long soft shadows onto the polished blackboard.
    ax, ay = (x / n * 5.6), (y / n - 0.5) * 4
    shade = (
        0.28
        + 0.94 * np.exp(-(((ax - 0.58) / 1.45) ** 2) - (ay / 1.51) ** 2)
        + 0.66 * np.exp(-(((ax - 2.29) / 0.93) ** 2) - (ay / 1.3) ** 2)
    )
    for center in [0.57, 2.29]:
        shade *= 1 - 0.71 * np.exp(-(((ax - center + 0.09) / 0.59) ** 4) - (ay / 0.515) ** 4)
        for dx in [-0.21, 0.21]:
            for dy in [-0.345, 0.345]:
                shade *= 1 - 0.92 * np.exp(-(((ax - center - dx) / 0.088) ** 2) - ((ay - dy) / 0.08) ** 2)
    save("desks", z * shade[..., None])
    im = Image.new("RGB", (1024, 256), "#172b29")
    text(im, (47, 63, 930, 144), "I WILL NOT RUN", "#e7e4cd", "Chalkduster.ttf")
    save("blackboard", np.asarray(im) + (pattern(256, 1024, 1) * 8 + pattern(256, 1024, 22) * 8)[..., None])


def fieldhouse():
    n = 1024
    y, x = np.mgrid[:n, :n].astype("float32")
    grain = np.asarray(
        Image.fromarray(rng.normal(0, 1, (343, 25)).astype("float32")).resize((n, n), Image.Resampling.BICUBIC)
    )
    joint = grid(y, 12) < 0.55
    strips = (y // 12).astype(int)
    offsets = rng.integers(0, 144, 86)
    slices = ((x + offsets[strips]) // 144).astype(int)
    shade = rng.uniform(0.80, 1.11, (86, 10))[strips, slices]
    shade *= 1 - 0.2 * joint - 0.14 * (grid(x + offsets[strips], 144) < 1)
    field = shade[..., None] * [175, 133, 89]
    field += (grain * 6 + pattern(n, n, 1) * 5)[..., None]
    field[np.abs(x - n / 2) > n * 0.328] *= [0.31, 0.46, 0.63]
    ink = (
        (np.abs(np.hypot(x - 512, y - 512) - 140) < 2)
        | (np.abs(y - 512) < 2)
        | (np.abs(np.abs(x - 512) - 336) < 3)
    )
    field[ink] = [223, 211, 182]
    stripes = np.exp(-((grid(y + x * 0.47, 256) / 84) ** 8))
    save("court", field * (0.65 + 0.36 * stripes)[..., None])
    gradient(0.04 * grain - 0.31 * joint, "court-n")
    paint = np.abs(((x + np.abs(y % 192 - 96)) % 172) - 86) < 42
    velvet = np.where(paint[..., None], np.array([156, 149, 122]), np.array([22, 18, 20]))
    shade = 0.25 + 0.72 * np.exp(-(((x - 512) / 421) ** 2) - (grid(y - 256, 512) / 172) ** 2)
    save("red", velvet * shade[..., None] + (grain * 5 + pattern(n, n, 1) * 3)[..., None])
    for key in ("score", "score-late"):
        im = Image.new("RGB", (768, 302), "#131414")
        text(
            im,
            (48, 35, 672, 74),
            "OTTERS      VISITORS" if key == "score" else "HOME             YOU",
            "#eadfc5",
            "Arial Narrow Bold.ttf",
        )
        text(
            im, (72, 150, 620, 120), "18     22" if key == "score" else "0        ∞", "#f8542e", "Arial Bold.ttf"
        )
        save(key, im)


def stacks():
    im = Image.new("RGB", (1024, 1024), "#140e0b")
    d = ImageDraw.Draw(im)
    for r in range(8):
        x = 0
        base = 128 * r + 128
        while x < 1024:
            w = rand.randint(8, 31)
            h = rand.randint(76, 119)
            c = rand.choice(
                [
                    "#73533f",
                    "#8f8d70",
                    "#683426",
                    "#79694f",
                    "#345157",
                    "#3a463c",
                    "#552821",
                    "#c4ac7a",
                    "#383833",
                ]
            )
            d.rounded_rectangle((x + 1, base - h, x + w - 1, base), radius=3, fill=c)
            d.line((x + 3, base - h + 2, x + 3, base - 2), "#9d8055")
            if rand.random() < 0.54:
                for i in [9, 11, 35]:
                    d.line((x + 1, base - h + i, x + w - 1, base - h + i), "#c3ae70")
            if rand.random() < 0.28:
                d.rectangle((x + 1, base - 13, x + w - 1, base - 4), "#bcbeab")
            x += w
    y, x = np.mgrid[:1024, :1024]
    shade = 0.57 + 0.51 * np.sin(y % 128 / 128 * np.pi)
    save("books", np.asarray(im) * shade[..., None] + pattern(1024, 1024, 1)[..., None] * 4)
    n = 512
    y, x = np.mgrid[:n, :n].astype("float32")
    h = grid(np.abs(x - 256) + np.abs(y - 256), 64)
    red = np.full((n, n, 3), [93, 31, 32], dtype="float32")
    red[h < 2] = [149, 100, 53]
    red[(np.abs(x - 256) > 207) & (np.abs(x - 256) < 246)] = [38, 46, 41]
    red[(np.abs(x - 256) > 226) & (h < 6)] = [186, 135, 70]
    # Carpet under individual warm pendant lamps and a thin line of green
    # bounce from reading lamps at the edges of the rug.
    light = 0.46 + 0.83 * np.exp(-(((x / n - 0.5) * 2.1) ** 2) - ((y / n - 0.5) * 2.68) ** 2)
    trim = 17 * np.exp(-(((np.abs(x / n - 0.5) - 0.5) * 11) ** 2) - ((y / n - 0.25) * 9) ** 2)
    save(
        "carpet", red * light[..., None] + trim[..., None] * [0.22, 0.95, 0.31] + pattern(n, n, 1)[..., None] * 8
    )


def leftLane():
    n = 768
    y, x = np.mgrid[:n, :n].astype("float32")
    wet = smooth(0.42 + pattern(n, n, 49) * 0.65 + pattern(n, n, 8) * 0.21 + pattern(n, n, 1) * 0.06)
    base = np.full((n, n, 3), [81, 80, 75], dtype="float32")
    base[np.abs(np.abs(x - 384) - 342) < 5] = [199, 158, 82]
    base[(np.abs(np.abs(x - 384) - 109) < 3) & (y % 384 < 206)] = [210, 203, 185]
    wet *= 0.24 + 0.76 * smooth(np.abs(x / n - 0.5) * 3.8 - 0.39)
    reflected = wet[..., None] * [26, 31, 36]
    laneShadow = 0.6 + 0.4 * smooth((x / n - 0.03) * 4 + pattern(n, n, 12) * 0.12)
    save(
        "road",
        base * (laneShadow - wet * 0.31)[..., None]
        + reflected
        + (pattern(n, n, 1) * 13 + pattern(n, n, 18) * 3)[..., None],
    )
    save("road-r", 202 - wet * 166 + pattern(n, n, 1) * 10)


def cafeteria():
    # Sealed linoleum with tile-to-tile wear and baked shadow beneath each row.
    n = 768
    y, x = np.mgrid[:n, :n].astype("float32")
    dx, dy = (x / n - 0.5) * 10, (y / n - 0.5) * 8
    zone = (np.floor(dx / 0.5) + np.floor(dy / 0.5)) % 2 < 1
    field = np.where(zone[..., None], [165, 151, 123], [132, 98, 72])
    joint = smooth(0.85 - np.minimum(grid(dx, 0.5), grid(dy, 0.5)) * 105)
    grain = pattern(n, n, 1) * 4 + pattern(n, n, 14) * 3 + pattern(n, n, 66) * 8
    light = 0.74 + 0.37 * np.exp(-((dy / 2.98) ** 2)) + 0.06 * np.cos(dy * 6)
    light *= 1 - 0.66 * np.exp(-(((np.abs(dx) - 3.56) / 0.81) ** 4) - (dy / 2.69) ** 10)
    light *= 1 - 0.44 * np.exp(-(((np.abs(dx) - 4.84) / 0.55) ** 2))
    for index in [-1.46, 0, 1.46]:
        light *= 1 - 0.52 * np.exp(-(((np.abs(dx) - 2.78) / 0.31) ** 2) - ((dy - index) / 0.29) ** 2)
        light *= 1 - 0.62 * np.exp(-(((np.abs(dx) - 3.35) / 0.94) ** 4) - ((dy - index) / 0.09) ** 2)
    save("lunch", (field + grain[..., None]) * (light - 0.14 * joint)[..., None])
    save("lunch-r", 127 + joint * 56 + grain * 3 + pattern(n, n, 14) * 13)
    gradient(0.014 * grain - joint * 0.36, "lunch-n")


if __name__ == "__main__":
    build()
