"""Draw the TR Pixiv app icon (no external assets, no trademark artwork)."""
from pathlib import Path
import math

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent


def lerp(a, b, t):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


def star_polygon(cx, cy, outer, inner, points=4, rotation=-math.pi / 2):
    vertices = []
    for i in range(points * 2):
        radius = outer if i % 2 == 0 else inner
        angle = rotation + i * math.pi / points
        vertices.append((cx + math.cos(angle) * radius, cy + math.sin(angle) * radius))
    return vertices


size = 1024
image = Image.new("RGBA", (size, size), (0, 0, 0, 0))
start, end = (10, 92, 222), (61, 179, 255)
gradient = Image.new("RGBA", (size, size))
pixels = gradient.load()
for y in range(size):
    for x in range(size):
        t = max(0.0, min(1.0, (x * 0.52 + y * 0.48) / size))
        pixels[x, y] = (*lerp(start, end, t), 255)

mask = Image.new("L", (size, size), 0)
ImageDraw.Draw(mask).rounded_rectangle((48, 48, size - 48, size - 48), radius=224, fill=255)
image.paste(gradient, (0, 0), mask)

# Soft highlight in the upper-left makes the flat icon feel more dimensional.
highlight = Image.new("RGBA", (size, size), (0, 0, 0, 0))
d = ImageDraw.Draw(highlight)
d.ellipse((-210, -330, 680, 560), fill=(255, 255, 255, 40))
highlight = highlight.filter(ImageFilter.GaussianBlur(130))
image = Image.alpha_composite(image, Image.composite(highlight, Image.new("RGBA", image.size), mask))

# Main sparkle and two companions.
foreground = Image.new("RGBA", (size, size), (0, 0, 0, 0))
d = ImageDraw.Draw(foreground)
glow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
dg = ImageDraw.Draw(glow)
dg.polygon(star_polygon(438, 538, 284, 78), fill=(255, 255, 255, 110))
glow = glow.filter(ImageFilter.GaussianBlur(34))
foreground = Image.alpha_composite(foreground, glow)
d = ImageDraw.Draw(foreground)
d.polygon(star_polygon(438, 538, 270, 76), fill=(255, 255, 255, 255))
d.polygon(star_polygon(734, 322, 92, 27), fill=(255, 255, 255, 245))
d.polygon(star_polygon(728, 724, 57, 17), fill=(255, 255, 255, 225))
image = Image.alpha_composite(image, foreground)

# Save master.
docs = ROOT / "docs"
docs.mkdir(exist_ok=True)
image.resize((512, 512), Image.Resampling.LANCZOS).save(docs / "icon.png")

# Windows multi-resolution icon.
ico = ROOT / "windows" / "runner" / "resources" / "app_icon.ico"
sizes = [(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)]
image.save(ico, format="ICO", sizes=sizes)

# Android legacy launcher icons.
for folder, px in {
    "mdpi": 48,
    "hdpi": 72,
    "xhdpi": 96,
    "xxhdpi": 144,
    "xxxhdpi": 192,
}.items():
    target = ROOT / "android" / "app" / "src" / "main" / "res" / f"mipmap-{folder}" / "ic_launcher.png"
    if target.parent.exists():
        image.resize((px, px), Image.Resampling.LANCZOS).save(target)

print("icon assets written")
