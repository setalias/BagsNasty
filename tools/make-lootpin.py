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


# ---- pictures drawn large on a unit square and scaled down; y runs down


def layer():
    return Image.new("L", (S, S), 0)


def oval(im, cx, cy, rx, ry, fill=255):
    ImageDraw.Draw(im).ellipse([(cx - rx) * S, (cy - ry) * S, (cx + rx) * S, (cy + ry) * S], fill=fill)


def shape(points, smooth=True):
    im = layer()
    ImageDraw.Draw(im).polygon([(px * S, py * S) for px, py in (curve(points) if smooth else points)], fill=255)
    return im


def rounded(mask, low, high, soft=0.05):
    """A tone that is dark at the edge of the mask and light inside, and lighter towards the top."""
    inner = np.asarray(mask.filter(ImageFilter.GaussianBlur(S * soft)), float) / 255
    down = (np.arange(S) / S)[:, None]
    return Image.fromarray(np.clip((low + (high - low) * np.clip((inner - 0.5) * 2, 0, 1)) * (1.12 - 0.3 * down) * 255, 0, 255).astype(np.uint8))


def grey(name, tone, mask, size=64):
    t, m = (im.resize((size, size), Image.Resampling.BOX) for im in (tone, mask))
    Image.merge("RGBA", [t, t, t, m]).save(f"media/{name}.tga")


def join(*masks):
    out = layer()
    for m in masks:
        out.paste(255, (0, 0), m)
    return out


# A frog from the front: thighs, front legs, a wide head with two high eyes.
thighs, body, eyes, feet = layer(), layer(), layer(), layer()
for side in (-1, 1):
    oval(thighs, 0.5 + side * 0.28, 0.72, 0.17, 0.17)
    oval(feet, 0.5 + side * 0.37, 0.88, 0.12, 0.05)
    oval(feet, 0.5 + side * 0.14, 0.90, 0.09, 0.045)
    oval(eyes, 0.5 + side * 0.18, 0.27, 0.115, 0.115)
oval(body, 0.5, 0.63, 0.25, 0.28)
oval(body, 0.5, 0.45, 0.32, 0.19)
tone = Image.new("L", (S, S), 60)
for part, low, high in ((thighs, 0.35, 0.72), (feet, 0.45, 0.72), (body, 0.42, 0.95), (eyes, 0.42, 0.95)):
    tone.paste(rounded(part, low, high), (0, 0), part)
pen = ImageDraw.Draw(tone)
belly = layer()
oval(belly, 0.5, 0.72, 0.15, 0.16)
tone.paste(255, (0, 0), belly.filter(ImageFilter.GaussianBlur(S * 0.02)))
pen.arc([0.27 * S, 0.30 * S, 0.73 * S, 0.56 * S], 25, 155, fill=60, width=S // 45)
for side in (-1, 1):
    oval(tone, 0.5 + side * 0.185, 0.265, 0.075, 0.075, 255)
    oval(tone, 0.5 + side * 0.185, 0.275, 0.05, 0.055, 15)
    oval(tone, 0.5 + side * 0.185 - 0.02, 0.25, 0.018, 0.018, 255)
grey("loot-frog", tone, join(thighs, body, eyes, feet))

# The right half of a bat: head with an ear, body and one ribbed wing.
wing = shape([(0.0, 0.42), (0.18, 0.40), (0.42, 0.18), (0.62, 0.14), (0.97, 0.42), (0.90, 0.56), (0.80, 0.50), (0.70, 0.66),
              (0.55, 0.55), (0.42, 0.72), (0.28, 0.58), (0.0, 0.66)], smooth=False)
trunk = layer()
oval(trunk, 0.0, 0.52, 0.13, 0.24)
oval(trunk, 0.0, 0.30, 0.12, 0.11)
trunk = join(trunk, shape([(0.02, 0.24), (0.10, 0.06), (0.125, 0.30)], smooth=False))
tone = rounded(wing, 0.45, 0.85, 0.03)
pen = ImageDraw.Draw(tone)
for tip in ((0.95, 0.44), (0.80, 0.50), (0.55, 0.55), (0.28, 0.58)):
    pen.line([0.60 * S, 0.16 * S, tip[0] * S, tip[1] * S], fill=70, width=S // 70)
tone.paste(rounded(trunk, 0.35, 0.6, 0.03), (0, 0), trunk)
oval(tone, 0.055, 0.29, 0.025, 0.025, 255)
grey("loot-bat", tone, join(wing, trunk))

# A heart with a shine.
a = np.linspace(0, 2 * np.pi, 200, endpoint=False)
hx, hy = 16 * np.sin(a) ** 3, 13 * np.cos(a) - 5 * np.cos(2 * a) - 2 * np.cos(3 * a) - np.cos(4 * a)
heart = shape(list(zip(0.5 + hx / 36, 0.47 - hy / 36)), smooth=False)
tone = rounded(heart, 0.62, 0.95, 0.06)
shine = layer()
oval(shine, 0.31, 0.29, 0.07, 0.05)
tone.paste(255, (0, 0), shine.filter(ImageFilter.GaussianBlur(S * 0.015)))
grey("loot-heart", tone, heart)

# A snowflake: six feathered arms in a faint glow.
flake = layer()
pen = ImageDraw.Draw(flake)
for k in range(6):
    d = np.array([np.sin(k * np.pi / 3), np.cos(k * np.pi / 3)])
    pen.line([0.5 * S, 0.5 * S, *((0.5 + d * 0.43) * S)], fill=255, width=S // 24)
    for at, length in ((0.20, 0.13), (0.31, 0.10)):
        for turn in (-1, 1):
            e = np.array([np.sin((k + turn) * np.pi / 3), np.cos((k + turn) * np.pi / 3)])
            pen.line([*((0.5 + d * at) * S), *((0.5 + d * at + e * length) * S)], fill=255, width=S // 34)
glow = np.asarray(flake.filter(ImageFilter.GaussianBlur(S * 0.04)), float) / 255
x, y = grid(S, S)
alpha = np.clip(np.maximum(np.asarray(flake, float) / 255, glow * 0.7) * np.clip((1 - np.hypot(x, y)) / 0.1, 0, 1), 0, 1)
grey("loot-snow", Image.new("L", (S, S), 255), Image.fromarray((alpha * 255).astype(np.uint8)))

# A tongue of flame, for light: bright low down, gone at the tip.
x, y = grid(64, 128)
up = (y + 1) / 2
wide = 0.62 * np.clip(up / 0.18, 0, 1) ** 0.5 * np.clip(1 - up, 0, 1) ** 0.85 + 1e-3
bend = 0.10 * np.sin(up * 5)
save("loot-flame", (np.exp(-(((x - bend) / wide) ** 2) * 2.2) + 0.6 * np.exp(-(((x - bend) / (wide * 0.45)) ** 2) * 2))
     * np.clip((1 - up) / 0.7, 0, 1) * np.clip(up / 0.06, 0, 1) * np.clip((1 - np.abs(x)) / 0.2, 0, 1))


def gold(name, mask, dark=(92, 48, 6), light=(255, 226, 120), extras=()):
    """A gold piece with a dark rim, lit from above. extras: (mask, color) drawn on it."""
    rim = Image.fromarray((np.clip(np.asarray(mask.filter(ImageFilter.GaussianBlur(S * 0.022)), float) / 255 * 4, 0, 1) * 255).astype(np.uint8))
    inner = np.asarray(mask.filter(ImageFilter.GaussianBlur(S * 0.03)), float)[..., None] / 255
    down = (np.arange(S) / S)[:, None, None]
    lit = np.clip((inner - 0.5) * 2, 0, 1) ** 0.7 * (1.05 - 0.35 * down)
    rgb = np.array(dark) * (1 - np.clip(lit, 0, 1)) + np.array(light) * np.clip(lit, 0, 1)
    im = Image.fromarray(np.broadcast_to(rgb, (S, S, 3)).astype(np.uint8))
    ground = Image.new("RGB", (S, S), (28, 14, 4))
    ground.paste(im, (0, 0), mask)
    for part, color in extras:
        ground.paste(color, (0, 0), part)
    ground.putalpha(rim)
    ground.resize((64, 64), Image.Resampling.BOX).save(f"media/{name}.tga")


# The quest mark and the crown.
dot = layer()
oval(dot, 0.5, 0.82, 0.095, 0.095)
gold("loot-quest", join(shape([(0.36, 0.10), (0.50, 0.06), (0.64, 0.10), (0.635, 0.30), (0.57, 0.64), (0.50, 0.67), (0.43, 0.64), (0.365, 0.30)]), dot),
     light=(255, 222, 60))
crown = shape([(0.12, 0.82), (0.07, 0.34), (0.29, 0.55), (0.50, 0.17), (0.71, 0.55), (0.93, 0.34), (0.88, 0.82)], smooth=False)
tips, stones, band = layer(), layer(), layer()
for px, py in ((0.07, 0.32), (0.50, 0.15), (0.93, 0.32)):
    oval(tips, px * 0.94 + 0.03, py, 0.06, 0.06)
for px in (0.30, 0.70):
    oval(stones, px, 0.72, 0.04, 0.045)
ruby = layer()
oval(ruby, 0.5, 0.70, 0.06, 0.07)
ImageDraw.Draw(band).line([0.13 * S, 0.61 * S, 0.87 * S, 0.61 * S], fill=255, width=S // 50)
gold("loot-crown", join(crown, tips), extras=((band, (140, 82, 14)), (stones, (70, 150, 255)), (ruby, (225, 40, 50))))
