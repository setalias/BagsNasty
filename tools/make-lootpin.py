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


def blur(a, sigma):
    """A soft copy of an array, exact, so slopes made from it have no steps."""
    fy_ = np.fft.fftfreq(a.shape[0])[:, None]
    fx_ = np.fft.rfftfreq(a.shape[1])[None, :]
    return np.fft.irfft2(np.fft.rfft2(a) * np.exp(-2 * (np.pi * sigma) ** 2 * (fx_**2 + fy_**2)), a.shape)


def relief(parts, bump=None, fine=0.0, wide=0.05, deep=2.2, tight=26):
    """The light on parts as if every one swelled in its middle, lit from the upper left and dark on the far
    side: how bright each dot is (1 off the parts), and how much it shines. bump: a picture whose light places
    stand higher (by fine)."""
    shade, gloss = np.ones((S, S)), np.zeros((S, S))
    low = None if bump is None else blur(np.asarray(bump, float) / 255, S * 0.005)
    for part in parts:
        m = np.asarray(part, float) / 255
        h = sum(blur(m, S * wide * k) * k for k in (0.4, 1, 2)) / 3.4
        h = np.sqrt(np.clip(h * 2 - 0.45, 0, None) + 0.02) * wide * deep * 2
        if low is not None:
            h = h + low * fine
        gy, gx = np.gradient(h, 1 / S)
        long = np.sqrt(1 + gx**2 + gy**2)
        lit = np.clip((gx * 0.46 + gy * 0.56 + 0.69) / long, 0, 1)
        half = np.clip((gx * 0.25 + gy * 0.305 + 0.919) / long, 0, 1)  # half way to the eye, for the shine
        on = m > 0.5
        shade[on] = (0.40 + 0.82 * lit)[on]
        gloss[on] = (half**tight)[on]
    return shade, gloss


def carve(name, tone, parts, shine=0.0, size=128, under=None, **how):
    """Saves a picture as if it were cut in the round (relief). With shine also <name>shine, the white light on
    it, which the game draws on top without the tint. under: a mask that shows around the parts."""
    shade, gloss = relief(parts, **how)
    base = np.asarray(tone, float) / 255
    whole = join(*parts, *([under] if under else []))
    grey(name, Image.fromarray((np.clip(base * shade, 0, 1) * 255).astype(np.uint8)), whole, size)
    if shine > 0:
        g = Image.fromarray((np.clip(gloss * shine * np.asarray(join(*parts), float) / 255, 0, 1) * 255).astype(np.uint8))
        save(name + "shine", np.asarray(g.resize((size, size), Image.Resampling.BOX), float) / 255)


def join(*masks):
    out = layer()
    for m in masks:
        out.paste(255, (0, 0), m)
    return out


def lines(strokes, width):
    im = layer()
    pen = ImageDraw.Draw(im)
    for stroke in strokes:
        pts = [(px * S, py * S) for px, py in stroke]
        pen.line(pts, fill=255, width=int(width * S), joint="curve")
        for px, py in pts:
            pen.ellipse([px - width * S / 2, py - width * S / 2, px + width * S / 2, py + width * S / 2], fill=255)
    return im


# A butterfly's right wings, their hinge in the middle of the left edge. Each field between two veins
# is a small cushion, the color fades from a dusky root to a bright middle, and the rim is dark with pale
# spots; the front wing throws a shadow on the other.
fore = [(0.00, 0.49), (0.16, 0.30), (0.42, 0.10), (0.74, 0.03), (0.95, 0.06), (0.955, 0.17), (0.87, 0.33), (0.76, 0.47), (0.45, 0.545)]
hind = [(0.00, 0.50), (0.34, 0.50), (0.66, 0.55), (0.79, 0.68), (0.76, 0.83), (0.62, 0.90), (0.55, 0.965), (0.47, 0.92), (0.27, 0.86), (0.10, 0.68)]
FORE = [[(0.02, 0.485), (0.40, 0.20), tip] for tip in ((0.72, 0.06), (0.90, 0.10))]
FORE += [[(0.02, 0.485), (0.44, 0.30), tip] for tip in ((0.92, 0.20), (0.86, 0.32))] + [[(0.02, 0.485), (0.42, 0.42), tip] for tip in ((0.80, 0.42), (0.66, 0.50))]
FORE += [[(0.40, 0.20), (0.45, 0.30), (0.42, 0.42)]]
HIND = [[(0.02, 0.51), (0.30, 0.60), tip] for tip in ((0.76, 0.64), (0.77, 0.78), (0.66, 0.88))] + [[(0.02, 0.51), (0.24, 0.66), tip] for tip in ((0.53, 0.94), (0.38, 0.89), (0.22, 0.80))]
HIND += [[(0.30, 0.60), (0.29, 0.66), (0.24, 0.66)]]
yy, xx = (np.mgrid[0:S, 0:S] + 0.5) / S
root = np.clip(np.hypot(xx, yy - 0.5) / 0.85, 0, 1)
tone, wings, veins = Image.new("L", (S, S), 0), [], layer()
for outline, nerves, dots in ((hind, HIND, [(0.735, 0.70), (0.725, 0.80), (0.635, 0.865), (0.50, 0.90), (0.37, 0.855)]),
                              (fore, FORE, [(0.80, 0.075), (0.895, 0.115), (0.885, 0.21), (0.825, 0.32), (0.745, 0.425)])):
    wing = shape(outline)
    inner = np.asarray(wing.filter(ImageFilter.GaussianBlur(S * 0.035)), float) / 255
    fill = (0.50 + 0.62 * np.clip(root / 0.55, 0, 1)) * (1 - 0.30 * np.clip((root - 0.6) / 0.4, 0, 1))
    margin = np.clip((inner - 0.70) / 0.20, 0, 1)
    fill = 0.13 + (fill - 0.13) * margin
    nerve = lines(nerves, 0.010)
    fill = fill * (1 - 0.62 * np.asarray(nerve.filter(ImageFilter.GaussianBlur(S * 0.002)), float) / 255)
    part = Image.fromarray((np.clip(fill, 0, 1) * 255).astype(np.uint8))
    for px, py in dots:
        oval(part, px, py, 0.017, 0.017, 240)
    if wings:  # the shadow of the front wing
        dark = np.asarray(shape([(px + 0.015, py + 0.03) for px, py in fore]).filter(ImageFilter.GaussianBlur(S * 0.02)), float) / 255
        tone = Image.fromarray((np.asarray(tone, float) * (1 - 0.45 * dark)).astype(np.uint8))
    tone.paste(part, (0, 0), wing)
    veins.paste(0, (0, 0), wing)
    veins.paste(255, (0, 0), nerve)
    wings.append(wing)
cushion = Image.fromarray(255 - np.asarray(veins.filter(ImageFilter.GaussianBlur(S * 0.012))))
carve("loot-wing", tone, wings, bump=cushion, fine=0.05, wide=0.05, deep=0.9, shine=0.5, tight=30)

# The body of a butterfly or moth: feelers, a head, a furry chest and a ringed tail. Not tinted.
bug = [lines([[(0.5, 0.16), (0.40, 0.03), (0.33, 0.015)], [(0.5, 0.16), (0.60, 0.03), (0.67, 0.015)]], 0.022), layer(), layer(), layer()]
oval(bug[1], 0.5, 0.64, 0.055, 0.30)
oval(bug[2], 0.5, 0.35, 0.085, 0.16)
oval(bug[3], 0.5, 0.18, 0.065, 0.06)
tone = Image.new("L", (S, S), 95)
for k in range(8):
    tone.paste(55, (0, 0), lines([[(0.4, 0.50 + 0.052 * k), (0.6, 0.50 + 0.052 * k)]], 0.012))
carve("loot-bug", tone, bug, wide=0.03, deep=1.6)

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
carve("loot-frog", tone, [thighs, feet, body, eyes], wide=0.06, deep=1.7, shine=0.55, tight=40)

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
carve("loot-bat", tone, [wing, trunk], bump=tone, fine=0.05, wide=0.05, deep=1.2)

# A heart.
a = np.linspace(0, 2 * np.pi, 200, endpoint=False)
hx, hy = 16 * np.sin(a) ** 3, 13 * np.cos(a) - 5 * np.cos(2 * a) - 2 * np.cos(3 * a) - np.cos(4 * a)
heart = shape(list(zip(0.5 + hx / 36, 0.47 - hy / 36)), smooth=False)
tone = Image.new("L", (S, S), 235)
carve("loot-heart", tone, [heart], wide=0.10, deep=2.0, shine=0.95, tight=38)

# A snowflake cut from ice: every arm is a ridge with two slopes, lit from the upper left, with cool shadows
# and a dark rim, so it stands out on bright ground. loot-snowshine is the white light on it, drawn on top.
M = 512
fx, fy = grid(M, M)
high = np.full((M, M), -1.0)  # how high the ice stands; below 0 there is none


def ridge(ax, ay, bx, by, wide, tall, tip=0.35):
    """Raises a roof-shaped bar from a to b, pointed at b."""
    global high
    dx, dy = bx - ax, by - ay
    long = np.hypot(dx, dy)
    along = ((fx - ax) * dx + (fy - ay) * dy) / long
    off = np.abs((fx - ax) * dy - (fy - ay) * dx) / long
    point = np.clip((long - along) / (wide * 2.2), -1, 1) * (1 - tip * np.clip(along / long, 0, 1))
    roof = np.minimum(wide * point - off, (along + wide) * 0.8)
    high = np.maximum(high, np.where(roof > 0, roof / wide * tall, roof))


for k in range(6):
    a = k * np.pi / 3
    d = np.array([np.sin(a), np.cos(a)])
    ridge(0, 0, *(d * 0.86), 0.095, 0.085)
    for at, length, wide in ((0.34, 0.27, 0.066), (0.56, 0.20, 0.058)):
        for turn in (-1, 1):
            e = np.array([np.sin(a + turn * np.pi / 3.2), np.cos(a + turn * np.pi / 3.2)])
            ridge(*(d * at), *(d * at + e * length), wide, 0.06)
# The plate in the middle: a six-sided cut stone.
plate = 0.25 - np.max([np.abs(fx * np.sin(q) + fy * np.cos(q)) for q in np.arange(3) * np.pi / 3 + np.pi / 6], axis=0)
high = np.maximum(high, np.where(plate > 0, np.minimum(plate * 1.1, 0.10), plate))
ice = np.clip(high * M / 2 + 0.5, 0, 1)
gy, gx = np.gradient(np.maximum(high, 0), 2 / M)
steep = np.sqrt(1 + gx**2 + gy**2)
light = np.clip((gx * 0.50 + gy * 0.60 + 0.62) / steep, 0, 1)
rim = np.clip(high / 0.022, 0, 1)
tone = (0.52 + 0.62 * light) * (0.72 + 0.28 * rim)
cool = np.stack([tone * 0.94 - 0.06 * (1 - light), tone * 0.98, tone * 1.0 + 0.16 * (1 - light)], axis=-1)
halo = np.asarray(Image.fromarray((ice * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(M * 0.018)), float) / 255
edge = np.clip((0.96 - np.maximum(np.abs(fx), np.abs(fy))) / 0.06, 0, 1)
cover = np.maximum(ice, 0.45 * halo) * edge  # a thin dark seam around it, not a glow
cool = cool * ice[..., None] + np.array([0.30, 0.38, 0.58]) * (1 - ice[..., None])


def small(channel, size=128):
    return Image.fromarray((np.clip(channel, 0, 1) * 255 + 0.5).astype(np.uint8)).resize((size, size), Image.Resampling.BOX)


Image.merge("RGBA", [small(cool[..., i]) for i in range(3)] + [small(cover)]).save("media/loot-snow.tga")
shine = np.clip((light - 0.62) / 0.33, 0, 1) ** 1.3 * ice * edge
save("loot-snowshine", np.asarray(small(shine), float) / 255)

# A tongue of flame, for light: bright low down, gone at the tip.
x, y = grid(64, 128)
up = (y + 1) / 2
wide = 0.62 * np.clip(up / 0.18, 0, 1) ** 0.5 * np.clip(1 - up, 0, 1) ** 0.85 + 1e-3
bend = 0.10 * np.sin(up * 5)
save("loot-flame", (np.exp(-(((x - bend) / wide) ** 2) * 2.2) + 0.6 * np.exp(-(((x - bend) / (wide * 0.45)) ** 2) * 2))
     * np.clip((1 - up) / 0.7, 0, 1) * np.clip(up / 0.06, 0, 1) * np.clip((1 - np.abs(x)) / 0.2, 0, 1))


def gold(name, mask, dark=(92, 48, 6), light=(255, 226, 120), extras=(), gems=()):
    """A gold piece with a dark rim, in the round. extras: (mask, color) drawn on it, gems: those of them
    that swell by themselves."""
    rim = Image.fromarray((np.clip(np.asarray(mask.filter(ImageFilter.GaussianBlur(S * 0.022)), float) / 255 * 4, 0, 1) * 255).astype(np.uint8))
    ground = Image.new("RGB", (S, S), (28, 14, 4))
    ground.paste(light, (0, 0), mask)
    for part, color in extras:
        ground.paste(color, (0, 0), part)
    shade, gloss = relief([mask, *gems], wide=0.05, deep=1.7, tight=30)
    warm = np.array(dark, float) / max(dark)  # shadows on gold are brown, not grey
    s_ = shade[..., None]
    rgb = np.asarray(ground, float) * np.where(s_ < 1, s_ + (1 - s_) * 0.35 * warm, 1) + 200 * gloss[..., None]
    ground = Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8))
    ground.putalpha(rim)
    ground.resize((128, 128), Image.Resampling.BOX).save(f"media/{name}.tga")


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
gold("loot-crown", join(crown, tips), extras=((band, (140, 82, 14)), (stones, (70, 150, 255)), (ruby, (225, 40, 50))), gems=(stones, ruby))


# ---- the second lot: pictures for LootMarks.lua


def tint(im, mask, tone):
    im.paste(tone, (0, 0), mask)


# An 8-bit coin, 16 by 16 dots.
COIN = """
.....######.....
...##======##...
..#==++++++==#..
.#=++++++++++o#.
.#=+++oooo+++o#.
#=+++o==##o+++o#
#=+++o==##o+++o#
#=+++o==##o+++o#
#=+++o==##o+++o#
#=+++o==##o+++o#
#=+++o==##o+++o#
.#=+++####+++o#.
.#=++++++++++o#.
..#o++++++++o#..
...##oooooo##...
.....######.....
""".split()
shades = {"#": 60, "=": 255, "+": 205, "o": 135}
coin = Image.new("LA", (16, 16), (255, 0))
for row, line_ in enumerate(COIN):
    for col, ch in enumerate(line_):
        if ch in shades:
            coin.putpixel((col, row), (shades[ch], 255))
coin = coin.resize((64, 64), Image.Resampling.NEAREST)
t, m = coin.split()
Image.merge("RGBA", [t, t, t, m]).save("media/loot-pixelcoin.tga")

# The "!" once more, without color.
bang = join(shape([(0.36, 0.10), (0.50, 0.06), (0.64, 0.10), (0.635, 0.30), (0.57, 0.64), (0.50, 0.67), (0.43, 0.64), (0.365, 0.30)]), dot)
fat = Image.fromarray((np.clip(np.asarray(bang.filter(ImageFilter.GaussianBlur(S * 0.022)), float) / 255 * 4, 0, 1) * 255).astype(np.uint8))
tone = Image.new("L", (S, S), 30)
tone.paste(245, (0, 0), bang)
carve("loot-bang", tone, [bang], under=fat, wide=0.05, deep=1.8, shine=0.8, tight=34)

# A scanner's square: corner brackets, thin lines, a faint fill.
scan = Image.new("L", (S, S), 0)
pen = ImageDraw.Draw(scan)
pen.rectangle([0.08 * S, 0.08 * S, 0.92 * S, 0.92 * S], fill=38)
for k in range(8, 92, 6):
    pen.line([0.08 * S, k / 100 * S, 0.92 * S, k / 100 * S], fill=85, width=S // 90)
for cx in (0.07, 0.93):
    for cy in (0.07, 0.93):
        dx, dy = (0.2 if cx < 0.5 else -0.2), (0.2 if cy < 0.5 else -0.2)
        pen.line([cx * S, cy * S, (cx + dx) * S, cy * S], fill=255, width=S // 22)
        pen.line([cx * S, cy * S, cx * S, (cy + dy) * S], fill=255, width=S // 22)
pen.ellipse([0.36 * S, 0.36 * S, 0.64 * S, 0.64 * S], outline=200, width=S // 40)
grey("loot-scan", Image.new("L", (S, S), 255), scan)

# A twenty-sided die, seen on a face; the number is written on it in the game.
out = [(0.5 + 0.46 * np.sin(k * np.pi / 3), 0.5 - 0.46 * np.cos(k * np.pi / 3)) for k in range(6)]
tri = [(0.5 + 0.29 * np.sin(k * 2 * np.pi / 3), 0.52 - 0.29 * np.cos(k * 2 * np.pi / 3)) for k in range(3)]
die = shape(out, smooth=False)
tone = Image.new("L", (S, S), 0)
pen = ImageDraw.Draw(tone)
for pts, shade_ in (((out[0], out[1], tri[0]), 200), ((out[1], tri[0], tri[1]), 165), ((out[1], out[2], tri[1]), 125),
                    ((out[2], out[3], tri[1]), 85), ((out[3], tri[1], tri[2]), 105), ((out[3], out[4], tri[2]), 90),
                    ((out[4], out[5], tri[2]), 140), ((out[5], tri[0], tri[2]), 185), ((out[5], out[0], tri[0]), 230), (tuple(tri), 215)):
    pen.polygon([(px * S, py * S) for px, py in pts], fill=shade_)
edges = [(out[k], out[(k + 1) % 6]) for k in range(6)] + [(tri[k], tri[(k + 1) % 3]) for k in range(3)]
edges += [(out[0], tri[0]), (out[1], tri[0]), (out[1], tri[1]), (out[2], tri[1]), (out[3], tri[1]), (out[3], tri[2]), (out[4], tri[2]), (out[5], tri[2]), (out[5], tri[0])]
tone.paste(255, (0, 0), lines(edges, 0.012))
grey("loot-d20", tone, join(die, lines([out + [out[0]]], 0.02)))

# Four runes side by side.
RUNES = (
    [[(0.35, 0.12), (0.35, 0.88)], [(0.35, 0.16), (0.70, 0.36), (0.35, 0.55)], [(0.48, 0.50), (0.72, 0.86)]],
    [[(0.50, 0.10), (0.50, 0.90)], [(0.22, 0.34), (0.50, 0.12), (0.78, 0.34)], [(0.28, 0.72), (0.72, 0.50)]],
    [[(0.28, 0.12), (0.28, 0.88)], [(0.72, 0.12), (0.72, 0.88)], [(0.28, 0.30), (0.72, 0.62)], [(0.28, 0.62), (0.72, 0.30)]],
    [[(0.50, 0.10), (0.78, 0.36), (0.50, 0.62), (0.22, 0.36), (0.50, 0.10)], [(0.42, 0.56), (0.24, 0.88)], [(0.58, 0.56), (0.76, 0.88)]],
)
strip = Image.new("L", (256, 64), 0)
for k, strokes in enumerate(RUNES):
    ink = lines(strokes, 0.075)
    halo = np.asarray(ink.filter(ImageFilter.GaussianBlur(S * 0.045)), float)
    strip.paste(Image.fromarray(np.maximum(np.asarray(ink, float), halo * 0.8).astype(np.uint8)).resize((64, 64), Image.Resampling.BOX), (k * 64, 0))
white = Image.new("L", (256, 64), 255)
Image.merge("RGBA", [white, white, white, strip]).save("media/loot-runes.tga")

# A snail, crawling to the right.
slug = join(shape([(0.04, 0.88), (0.20, 0.76), (0.55, 0.74), (0.70, 0.60), (0.76, 0.46), (0.88, 0.44), (0.95, 0.54), (0.90, 0.72), (0.78, 0.89), (0.45, 0.91)]),
            lines([[(0.82, 0.48), (0.78, 0.24)], [(0.89, 0.48), (0.93, 0.26)]], 0.03))
horns = layer()
oval(horns, 0.78, 0.22, 0.038, 0.038)
oval(horns, 0.93, 0.24, 0.038, 0.038)
shell = layer()
oval(shell, 0.40, 0.50, 0.30, 0.30)
tone = Image.new("L", (S, S), 60)
tone.paste(rounded(slug, 0.62, 1.0, 0.03), (0, 0), slug)
tone.paste(rounded(shell, 0.28, 0.72, 0.05), (0, 0), shell)
turns = np.linspace(0, 5.2 * np.pi, 160)
tone.paste(45, (0, 0), lines([[(0.40 + 0.047 * a / np.pi * np.cos(a) , 0.50 + 0.047 * a / np.pi * np.sin(a)) for a in turns]], 0.028))
tone.paste(40, (0, 0), horns)
oval(tone, 0.90, 0.58, 0.018, 0.018, 20)
carve("loot-snail", tone, [slug, shell, horns], bump=tone, fine=0.03, wide=0.07, deep=1.9, shine=0.6, tight=36)

# A soap bubble: a thin bright skin and two shines.
x, y = grid(64, 64)
r = np.hypot(x, y)
skin = np.exp(-((r - 0.86) / 0.06) ** 2) * (0.75 + 0.25 * np.sin(np.arctan2(y, x) * 2 + 1)) + 0.16 * (r < 0.86) + 0.25 * np.exp(-((r - 0.74) / 0.12) ** 2)
shine_ = 0.95 * np.exp(-(((x + 0.36) / 0.16) ** 2 + ((y - 0.42) / 0.11) ** 2)) + 0.5 * np.exp(-(((x - 0.42) / 0.09) ** 2 + ((y + 0.45) / 0.07) ** 2))
save("loot-bubble", (skin + shine_) * np.clip((1 - r) / 0.06, 0, 1))

# A shamrock: three hearts on a bent stem.
leaf = [(px * 13 / 36, -1.0 * (py + 17) / 36 * 0.88) for px, py in zip(hx / 13, hy)]
clover = []
for turn in (0, 2 * np.pi / 3, -2 * np.pi / 3):
    cs, sn = np.cos(turn), np.sin(turn)
    clover.append(shape([(0.5 + 0.60 * (px * cs - py * sn), 0.45 + 0.60 * (px * sn + py * cs)) for px, py in leaf], smooth=False))
stem = lines([[(0.50, 0.45), (0.51, 0.68), (0.56, 0.82), (0.64, 0.93)]], 0.045)
tone = Image.new("L", (S, S), 120)
for part in clover:
    tone.paste(rounded(part, 0.45, 0.95, 0.04), (0, 0), part)
for turn in (0, 2 * np.pi / 3, -2 * np.pi / 3):
    tone.paste(130, (0, 0), lines([[(0.5, 0.45), (0.5 + 0.24 * np.sin(turn), 0.45 - 0.24 * np.cos(turn))]], 0.012))
carve("loot-shamrock", tone, [stem, *clover], bump=tone, fine=0.03, wide=0.06, deep=1.5, shine=0.45, tight=30)

# A painted egg.
a = np.linspace(0, 2 * np.pi, 200, endpoint=False)
egg = shape([(0.5 + 0.33 * np.sin(t) * (1 - 0.14 * np.cos(t)), 0.53 - 0.43 * np.cos(t)) for t in a], smooth=False)
tone = Image.new("L", (S, S), 200)
bands = join(lines([[(px, 0.40 + 0.045 * (-1) ** k) for k, px in enumerate(np.linspace(0.1, 0.9, 12))]], 0.035), lines([[(0.1, 0.62), (0.9, 0.62)]], 0.03),
             lines([[(0.1, 0.74), (0.9, 0.74)]], 0.03))
for k in range(6):
    oval(bands, 0.2 + 0.12 * k, 0.68, 0.022, 0.022)
tone.paste(255, (0, 0), Image.fromarray(np.minimum(np.asarray(bands), np.asarray(egg))))
carve("loot-egg", tone, [egg], wide=0.15, deep=2.4, shine=0.8, tight=40)

# A feather, tip up, with a dark band.
quill = lines([[(0.47, 0.97), (0.50, 0.60), (0.53, 0.08)]], 0.02)
vane = shape([(0.53, 0.03), (0.68, 0.14), (0.71, 0.36), (0.62, 0.64), (0.51, 0.80), (0.38, 0.64), (0.32, 0.38), (0.39, 0.14)])
tone = rounded(vane, 0.55, 0.92, 0.04)
marks = layer()
pen = ImageDraw.Draw(marks)
pen.polygon([(0.2 * S, 0.24 * S), (0.53 * S, 0.17 * S), (0.8 * S, 0.24 * S), (0.8 * S, 0.33 * S), (0.53 * S, 0.26 * S), (0.2 * S, 0.33 * S)], fill=255)
tone.paste(70, (0, 0), Image.fromarray(np.minimum(np.asarray(marks), np.asarray(vane))))
barbs = [[(0.51, py), (0.51 + side * 0.22, py - 0.13)] for py in np.linspace(0.25, 0.78, 11) for side in (-1, 1)]
fine = np.asarray(lines(barbs, 0.006), float) / 255 * 0.35
tone = Image.fromarray((np.asarray(tone, float) * (1 - fine)).astype(np.uint8))
tone.paste(250, (0, 0), quill)
carve("loot-feather", tone, [vane, quill], bump=tone, fine=0.03, wide=0.05, deep=1.3)

# A searchlight: narrow at the foot, wide and gone at the top.
x, y = grid(64, 256)
up = (y + 1) / 2
wide = 0.16 + 0.72 * up
save("loot-search", (0.75 * np.exp(-(x / wide) ** 4) + 0.35 * np.exp(-(x / (wide * 0.45)) ** 2)) * np.clip((1 - up) / 0.9, 0, 1) ** 1.1
     * np.clip(up / 0.02, 0, 1) * np.clip((1 - np.abs(x)) / 0.12, 0, 1))

# One slice of a curtain of northern light: a bright foot, fading upwards for long. Its sides fall off in a
# straight line, so slices that lie half over each other make one smooth curtain.
x, y = grid(64, 256)
up = (y + 1) / 2
save("loot-aurora", np.clip(up / 0.09, 0, 1) ** 1.5 * (0.80 * np.clip(1 - up, 0, 1) ** 0.75 + 0.30 * np.exp(-((up - 0.1) / 0.16) ** 2))
     * np.clip(1 - np.abs(x), 0, 1))

# A slip of paper.
paper = layer()
ImageDraw.Draw(paper).rectangle([0.06 * S, 0.06 * S, 0.94 * S, 0.94 * S], fill=255)
grey("loot-paper", Image.new("L", (S, S), 255), paper)


# The key cap of the popup, from the painting media/art/key-cap.png. The popup stretches its middle
# column for a long key name. The rim is thin for a picture shown at 34 pixels, so a band of plain leather
# is taken out of the middle, both ways, which makes the rim and corners bigger. Its edge carries stray colors, so that is tightened first;
# then it is scaled down in linear light, weighted by alpha.
def scaled(channel, size):
    return np.array(Image.fromarray(channel.astype(np.float32)).resize((size, size), Image.LANCZOS))


art = np.array(Image.open("media/art/key-cap.png").convert("RGBA")).astype(float) / 255
art[..., 3] = np.clip((art[..., 3] - 0.35) / 0.5, 0, 1)


def cut(a, band, blend=120):
    """a without band columns in its middle; the two sides melt into each other over blend columns."""
    half = (a.shape[1] - band) // 2 + blend // 2
    left, right = a[:, :half], a[:, -half:]
    t = ((np.arange(blend) + 0.5) / blend)[None, :, None]
    return np.concatenate([left[:, :-blend], left[:, -blend:] * (1 - t) + right[:, :blend] * t, right[:, blend:]], 1)


art = cut(cut(art, 360).swapaxes(0, 1), 360).swapaxes(0, 1)
alpha = art[..., 3]
ys, xs = np.where(alpha > 0.5)
side, room = max(np.ptp(xs), np.ptp(ys)) + 1, 122 / 128  # the cap fills this much of the picture
full = round(side / room)
left, top = (xs.min() + xs.max() + 1 - full) // 2, (ys.min() + ys.max() + 1 - full) // 2
art, alpha = art[top:top + full, left:left + full], alpha[top:top + full, left:left + full]
small = np.clip(scaled(alpha, 128), 0, 1)
rgb = np.dstack([scaled(art[..., n] ** 2.2 * alpha, 128) for n in range(3)])
rgb = np.clip(rgb / np.maximum(small, 1e-3)[..., None], 0, 1) ** (1 / 2.2)
rgb[small < 0.02] = (0.45, 0.32, 0.08)  # the rim's color, so filtering brings no dark line in
Image.fromarray((np.dstack([rgb, small]) * 255 + 0.5).astype(np.uint8)).save("media/loot-cap.tga")
