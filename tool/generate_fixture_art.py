"""Generate original abstract placeholder artwork for UI screenshots.

These images are synthetic colour studies, not artwork from pixiv. They exist
only so documentation screenshots can be rendered offline without network.
Run with the bundled Python (Pillow + numpy).
"""
from pathlib import Path
import math
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parent / "fixtures"
OUT.mkdir(parents=True, exist_ok=True)
W, H = 720, 900


def lerp(a, b, t):
    return a + (b - a) * t


def gradient(c1, c2, c3, cr, power=1.4):
    y, x = np.mgrid[0:H, 0:W].astype(np.float32)
    u = x / (W - 1)
    v = y / (H - 1)
    top = np.zeros((H, W, 3), dtype=np.float32)
    for k in range(3):
        top[:, :, k] = lerp(lerp(c1[k], c2[k], u), lerp(c2[k], c3[k], u), v) * 255
    # radial horizon glow
    dx = (u - 0.62) / 0.55
    dy = (v - 0.64) / 0.42
    glow = np.clip(1 - np.sqrt(dx * dx + dy * dy), 0, 1) ** power
    for k in range(3):
        top[:, :, k] = top[:, :, k] * (1 - glow * 0.55) + cr[k] * 255 * glow * 0.55
    return top


def finish(arr, name, grain=4.0, seed=1):
    rng = np.random.default_rng(seed)
    arr = np.clip(arr + rng.normal(0, grain, (H, W, 1)), 0, 255).astype(np.uint8)
    im = Image.fromarray(arr, "RGB")
    im.save(OUT / name, quality=90, optimize=True)
    return im


def add_stars(im, seed, count=180, top=0.7):
    rng = random.Random(seed)
    draw = ImageDraw.Draw(im, "RGBA")
    for _ in range(count):
        x = rng.uniform(0, W)
        y = rng.uniform(0, H * top)
        r = rng.choice([0.8, 1.0, 1.4, 2.0, 2.8])
        a = rng.randint(70, 230)
        draw.ellipse((x - r, y - r, x + r, y + r), fill=(255, 248, 228, a))
    return im


def soft_shape(im, layer):
    layer = layer.filter(ImageFilter.GaussianBlur(26))
    return Image.alpha_composite(im.convert("RGBA"), layer)


# 01 — starry night
arr = gradient((0.05, 0.08, 0.23), (0.15, 0.19, 0.42), (0.27, 0.23, 0.48), (0.86, 0.78, 0.64))
im = add_stars(finish(arr, "art_01.jpg", 3, 11), 11, 240, 0.78)
im.save(OUT / "art_01.jpg", quality=91)
lg = Image.new("RGBA", (W, H), (0, 0, 0, 0))
d = ImageDraw.Draw(lg)
d.ellipse((410, 90, 650, 330), fill=(253, 238, 198, 190))
d.ellipse((450, 130, 690, 370), fill=(18, 20, 43, 245))
d.ellipse((140, 560, 590, 900), fill=(8, 10, 24, 170))
soft_shape(im, lg).convert("RGB").save(OUT / "art_01.jpg", quality=91)

# 02 — dawn city
arr = gradient((0.25, 0.13, 0.33), (0.92, 0.43, 0.36), (0.99, 0.77, 0.54), (1.0, 0.91, 0.68), 1.0)
arr += (np.linspace(1, 0, H)[:, None, None] - 0.4) * 12
im = finish(arr, "art_02.jpg", 2.5, 12)
lg = Image.new("RGBA", (W, H), (0, 0, 0, 0))
d = ImageDraw.Draw(lg)
d.ellipse((390, 280, 615, 505), fill=(255, 238, 175, 245))
# horizon and city silhouette
d.rectangle((0, 700, W, H), fill=(30, 27, 53, 255))
x = -10
rng = random.Random(2)
while x < W:
    bw = rng.randint(34, 74)
    bh = rng.randint(55, 210)
    d.rectangle((x, 720 - bh, x + bw, 760), fill=(25, 24, 48, 255))
    for wy in range(720 - bh + 16, 720, 24):
        for wx in range(x + 10, x + bw - 8, 18):
            if rng.random() < 0.55:
                d.rectangle((wx, wy, wx + 6, wy + 9), fill=(255, 205, 112, 180))
    x += bw + rng.randint(2, 12)
d.rectangle((0, 700, W, H), fill=(25, 24, 48, 255))
im = Image.alpha_composite(im.convert("RGBA"), lg.filter(ImageFilter.GaussianBlur(0.8))).convert("RGB")
im.save(OUT / "art_02.jpg", quality=91)

# 03 — underwater light
arr = gradient((0.02, 0.19, 0.25), (0.06, 0.39, 0.45), (0.03, 0.14, 0.22), (0.45, 0.87, 0.8), 0.8)
y, x = np.mgrid[0:H, 0:W].astype(np.float32)
u = x / W
v = y / H
for k, phase in enumerate([0, 1.8, 3.4]):
    ray = np.clip(np.sin(u * 19 + phase + v * 3.0), 0, 1) ** 9
    arr[:, :, k] += ray * np.clip(1 - v * 1.05, 0, 1) * 58
im = finish(arr, "art_03.jpg", 3, 13)
rng = random.Random(3)
d = ImageDraw.Draw(im, "RGBA")
for _ in range(52):
    x = rng.uniform(40, W - 40)
    y = rng.uniform(80, H - 60)
    r = rng.uniform(4, 23)
    d.ellipse((x - r, y - r, x + r, y + r), outline=(188, 243, 238, rng.randint(35, 125)), width=max(1, int(r / 6)))
im.save(OUT / "art_03.jpg", quality=91)

# 04 — emerald forest
arr = gradient((0.04, 0.18, 0.15), (0.17, 0.42, 0.3), (0.05, 0.16, 0.13), (0.91, 0.82, 0.53), 1.0)
y, x = np.mgrid[0:H, 0:W].astype(np.float32)
u = x / W
v = y / H
arr += (np.sin(u * 20 + v * 7) * np.sin(v * 13 - u * 4))[:, :, None] * np.array([14, 24, 11], dtype=np.float32)
im = finish(arr, "art_04.jpg", 4, 14)
rng = random.Random(4)
d = ImageDraw.Draw(im, "RGBA")
for _ in range(24):
    x = rng.uniform(20, W - 20)
    y = rng.uniform(50, H * 0.72)
    r = rng.uniform(8, 28)
    a = rng.randint(15, 60)
    d.ellipse((x - r * 4, y - r, x + r * 4, y + r), fill=(220, 245, 190, a))
im = im.filter(ImageFilter.GaussianBlur(0.5))
im.save(OUT / "art_04.jpg", quality=91)

# 05 — petals and paper
arr = gradient((0.99, 0.92, 0.9), (0.96, 0.77, 0.78), (0.87, 0.8, 0.88), (1.0, 0.94, 0.8), 1.0)
im = finish(arr, "art_05.jpg", 1.2, 15)
rng = random.Random(5)
layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
d = ImageDraw.Draw(layer)
for _ in range(42):
    cx, cy = rng.uniform(0, W), rng.uniform(0, H)
    ang = rng.uniform(0, math.pi)
    ln = rng.uniform(12, 36)
    wd = rng.uniform(4, 10)
    pts = []
    for dx, dy in [(-ln, 0), (0, -wd), (ln, 0), (0, wd)]:
        rx = dx * math.cos(ang) - dy * math.sin(ang)
        ry = dx * math.sin(ang) + dy * math.cos(ang)
        pts.append((cx + rx, cy + ry))
    d.polygon(pts, fill=(255, rng.randint(190, 240), rng.randint(198, 242), rng.randint(60, 140)))
im = Image.alpha_composite(im.convert("RGBA"), layer.filter(ImageFilter.GaussianBlur(0.6))).convert("RGB")
im.save(OUT / "art_05.jpg", quality=91)

# 06 — winter memory
arr = gradient((0.12, 0.19, 0.35), (0.51, 0.67, 0.82), (0.88, 0.9, 0.95), (0.98, 0.98, 1.0), 1.1)
im = finish(arr, "art_06.jpg", 1.5, 16)
layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
d = ImageDraw.Draw(layer)
for i, (base, amp) in enumerate([(680, 42), (750, 58), (820, 50)]):
    pts = [(0, H), (0, base)]
    for xx in range(0, W + 20, 20):
        pts.append((xx, base + math.sin(xx / 95.0 + i * 1.8) * amp - math.sin(xx / 37.0) * 10))
    pts.append((W, H))
    d.polygon(pts, fill=(244, 248, 253, 230 - i * 18))
im = Image.alpha_composite(im.convert("RGBA"), layer).convert("RGB")
d = ImageDraw.Draw(im, "RGBA")
rng = random.Random(6)
for _ in range(100):
    x, y, r = rng.uniform(0, W), rng.uniform(0, H), rng.uniform(1, 3)
    d.ellipse((x - r, y - r, x + r, y + r), fill=(255, 255, 255, rng.randint(80, 190)))
im.save(OUT / "art_06.jpg", quality=91)

# 07 — midnight train lights
arr = gradient((0.07, 0.05, 0.2), (0.36, 0.16, 0.37), (0.78, 0.3, 0.31), (1.0, 0.64, 0.37), 1.0)
y, x = np.mgrid[0:H, 0:W].astype(np.float32)
u = x / W
v = y / H
streak = np.exp(-(((u - 0.52) + (v - 0.6) * 0.12) * 17) ** 2) * np.clip(1 - abs(v - 0.56) * 1.8, 0, 1)
arr += streak[:, :, None] * np.array([46, 48, 25], dtype=np.float32)
im = finish(arr, "art_07.jpg", 2.5, 17)
layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
d = ImageDraw.Draw(layer)
d.rectangle((0, 735, W, H), fill=(15, 12, 30, 255))
d.ellipse((365, 550, 540, 585), fill=(255, 220, 142, 220))
im = Image.alpha_composite(im.convert("RGBA"), layer.filter(ImageFilter.GaussianBlur(1.5))).convert("RGB")
im.save(OUT / "art_07.jpg", quality=91)

# 08 — golden afternoon
arr = gradient((0.93, 0.62, 0.27), (0.99, 0.82, 0.43), (0.59, 0.29, 0.19), (1.0, 0.95, 0.72), 0.9)
im = finish(arr, "art_08.jpg", 2.5, 18)
layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
d = ImageDraw.Draw(layer)
d.ellipse((450, 155, 610, 315), fill=(255, 247, 205, 245))
for k in range(5):
    yy = 620 + k * 42
    pts = [(0, H), (0, yy)]
    for xx in range(0, W + 15, 15):
        pts.append((xx, yy + math.sin(xx / 70.0 + k * 0.8) * 24))
    pts.append((W, H))
    d.polygon(pts, fill=(73 + k * 7, 36 + k * 4, 27 + k * 3, 240))
im = Image.alpha_composite(im.convert("RGBA"), layer.filter(ImageFilter.GaussianBlur(1.0))).convert("RGB")
im.save(OUT / "art_08.jpg", quality=91)

# A larger hero/page image for detail preview, plus one alternate page.
for source, target in [("art_01.jpg", "page_01_a.jpg"), ("art_02.jpg", "page_01_b.jpg")]:
    im = Image.open(OUT / source).resize((900, 1125), Image.Resampling.LANCZOS)
    im.save(OUT / target, quality=91)

print("generated", len(list(OUT.glob("*.jpg"))), "fixture images in", OUT)
