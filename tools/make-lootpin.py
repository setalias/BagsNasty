#!/usr/bin/env python3
"""Draws the light the loot popup's markers are made of: media/loot-*.tga.

White with alpha, so the game can tint it. Run from the repo root: python3 tools/make-lootpin.py
"""
import numpy as np
from PIL import Image, ImageDraw, ImageFilter


def save(name, alpha):
    a = (np.clip(alpha, 0, 1) * 255 + 0.5).astype(np.uint8)
    white = np.full_like(a, 255)
    Image.merge("RGBA", [Image.fromarray(c) for c in (white, white, white, a)]).save(f"media/{name}.tga")


def grid(w, h):
    """Pixel centres from -1 to 1, both ways; y runs up."""
    x = (np.arange(w) + 0.5) / w * 2 - 1
    y = 1 - (np.arange(h) + 0.5) / h * 2
    return np.meshgrid(x, y)


x, y = grid(64, 64)
r = np.hypot(x, y)
rim = np.clip((1 - r) / 0.25, 0, 1)  # nothing may touch the edge of the picture

# A soft round glow.
save("loot-glow", np.exp(-(r / 0.38) ** 2) * rim)

# A ball: a crisp round edge, smooth at any size, lit a little from the upper left.
edge = np.clip((0.88 - r) * 32 / 1.5 + 0.5, 0, 1)
shade = np.clip(1.08 - 0.45 * np.hypot(x + 0.3, y - 0.3) ** 1.5, 0.55, 1)
c = Image.fromarray((shade * 255 + 0.5).astype(np.uint8))
Image.merge("RGBA", [c, c, c, Image.fromarray((edge * 255 + 0.5).astype(np.uint8))]).save("media/loot-ball.tga")

# A star: a small core, four long thin rays, four short faint ones between them.
u, v = (x + y) / 2**0.5, (x - y) / 2**0.5


def ray(along, across, length, width):
    taper = np.clip(1 - np.abs(along) / length, 0, 1)
    return taper**1.5 * np.exp(-(across / (width * (0.25 + taper))) ** 2)


rays = ray(x, y, 0.97, 0.055) + ray(y, x, 0.97, 0.055) + 0.5 * (ray(u, v, 0.5, 0.05) + ray(v, u, 0.5, 0.05))
save("loot-star", (np.exp(-(r / 0.13) ** 2) + rays + 0.25 * np.exp(-(r / 0.35) ** 2)) * rim)

# A shaft of light: a bright middle in a wide haze, strongest at the foot, gone at the top.
x, y = grid(64, 256)
up = (y + 1) / 2
shaft = 0.7 * np.exp(-(x / 0.2) ** 2) + 0.55 * np.exp(-(x / 0.5) ** 2)
save("loot-beam", shaft * np.clip((1 - up) / 0.85, 0, 1) ** 0.7 * np.clip(up / 0.03, 0, 1) * np.clip((1 - np.abs(x)) / 0.3, 0, 1))

# A ring with a soft inside.
x, y = grid(128, 128)
r = np.hypot(x, y)
save("loot-ring", (np.exp(-((r - 0.8) / 0.07) ** 2) + 0.4 * np.exp(-((r - 0.72) / 0.16) ** 2)) * np.clip((1 - r) / 0.08, 0, 1))


# A butterfly's right wings, their hinge in the middle of the left edge: a dark rim with pale spots
# and thin veins, white inside, so the game can tint it. Drawn large and scaled down.
def curve(points, steps=24):
    """A smooth closed outline through the points (Catmull-Rom)."""
    out, n = [], len(points)
    for i in range(n):
        p0, p1, p2, p3 = (np.array(points[(i + k) % n], float) for k in (-1, 0, 1, 2))
        for t in np.linspace(0, 1, steps, endpoint=False):
            out.append(tuple(0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t**2
                                    + (3 * p1 - p0 - 3 * p2 + p3) * t**3)))
    return out


S = 1024
upper = curve([(0.00, 0.50), (0.22, 0.26), (0.58, 0.07), (0.92, 0.07), (0.93, 0.25), (0.78, 0.46), (0.45, 0.55)])
lower = curve([(0.00, 0.50), (0.40, 0.53), (0.72, 0.62), (0.74, 0.80), (0.52, 0.95), (0.28, 0.86), (0.10, 0.66)])
ink = Image.new("L", (S, S), 0)
mask = Image.new("L", (S, S), 0)
for wing, hinge, tips, dots in (
    (lower, (0.02, 0.50), [(0.62, 0.66), (0.62, 0.80), (0.46, 0.88), (0.28, 0.80)], [(0.66, 0.72), (0.61, 0.84), (0.49, 0.90)]),
    (upper, (0.02, 0.50), [(0.80, 0.12), (0.85, 0.24), (0.72, 0.42), (0.50, 0.12)], [(0.86, 0.13), (0.87, 0.24), (0.80, 0.36)]),
):
    shape = Image.new("L", (S, S), 0)
    ImageDraw.Draw(shape).polygon([(px * S, py * S) for px, py in wing], fill=255)
    inner = np.asarray(shape.filter(ImageFilter.GaussianBlur(S * 0.045)), float) / 255
    tone = Image.fromarray((np.clip(0.16 + (inner - 0.62) / 0.16, 0.16, 1) * 255).astype(np.uint8))
    pen = ImageDraw.Draw(tone)
    for tip in tips:
        pen.line([hinge[0] * S, hinge[1] * S, tip[0] * S, tip[1] * S], fill=95, width=S // 60)
    for px, py in dots:
        pen.ellipse([(px - 0.022) * S, (py - 0.022) * S, (px + 0.022) * S, (py + 0.022) * S], fill=235)
    ink.paste(tone, (0, 0), shape)
    mask.paste(255, (0, 0), shape)
ink, mask = (im.resize((64, 64), Image.Resampling.BOX) for im in (ink, mask))
Image.merge("RGBA", [ink, ink, ink, mask]).save("media/loot-wing.tga")
