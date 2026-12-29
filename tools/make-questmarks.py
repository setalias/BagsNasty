#!/usr/bin/env python3
"""Turns the painted "?" pictures in media/art into the quest marks:

    quest-green.png   media/ready.tga    hand it in here, with its green glow
    quest-pale.png    media/away.tga     hand it in elsewhere
    quest-yellow.png  media/turnin.tga   in the log, not done (and the map pins)
    quest-grey.png    media/unknown.tga  not in the log

In ready.tga the "?" fills two thirds as much of the picture, so Overlay.lua draws it 1.5 times as
big (GLOW) and it comes out the size of the others. Needs Pillow. Run from the repo root.
"""
from PIL import Image, ImageChops, ImageFilter

TALL = 0.92  # how much of the picture's height the "?" takes
GLOW = (0, 255, 0)
RIM, SOFT = 4, 5  # widens the painted glow, which is too thin to see on a bag slot: steps, softness


def mark(name, size, height):
    """The "?" cut out of its picture and centered on a clear square, shrunk without dark edges.

    height: of its black outline; a painted glow reaches past it."""
    art = Image.open(f"media/art/{name}.png").convert("RGBA")
    art.putalpha(art.getchannel("A").point(lambda v: v if v > 10 else 0))  # specks in the clear part
    red, green, blue, alpha = art.split()
    light = ImageChops.lighter(ImageChops.lighter(red, green), blue)
    black = ImageChops.multiply(light.point(lambda v: 255 if v < 40 else 0), alpha.point(lambda v: 255 if v > 200 else 0))
    box = black.getbbox()
    side = round((box[3] - box[1]) * size / height)
    x, y = (box[0] + box[2] - side) // 2, (box[1] + box[3] - side) // 2
    square = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    square.paste(art, (-x, -y))
    return square.convert("RGBa").resize((size, size), Image.LANCZOS).convert("RGBA")


for name, out in (("quest-pale", "away"), ("quest-yellow", "turnin"), ("quest-grey", "unknown")):
    mark(name, 64, 64 * TALL).save(f"media/{out}.tga")

SIZE = 128
layer = mark("quest-green", SIZE, SIZE * TALL / 1.5)
halo = layer.getchannel("A").point(lambda v: 255 if v > 128 else 0)
for _ in range(RIM):  # small steps keep the rim round
    halo = halo.filter(ImageFilter.GaussianBlur(2)).point(lambda v: 255 if v > 78 else 0)
halo = halo.filter(ImageFilter.GaussianBlur(SOFT))
# Fades out before the picture's edge, so the glow never ends in a straight line.
edge = Image.new("L", (SIZE, SIZE), 0)
edge.paste(255, (8, 8, SIZE - 8, SIZE - 8))
halo = ImageChops.multiply(halo, edge.filter(ImageFilter.GaussianBlur(4)))
glow = Image.new("RGBA", (SIZE, SIZE), GLOW + (0,))
glow.putalpha(halo)
Image.alpha_composite(glow, layer).save("media/ready.tga")
