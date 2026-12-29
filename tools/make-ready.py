#!/usr/bin/env python3
"""Writes media/ready.tga, the "?" of media/turnin.tga in bright green with a white glow around it,
and media/away.tga, the same "?" in pale green.

The "?" fills two thirds of the picture, so Overlay.lua draws it 1.5 times as big (GLOW) and it
comes out the size of the other marks. Needs Pillow. Run from the repo root.
"""
from PIL import Image, ImageChops, ImageFilter

SIZE = 128
GREEN = (0.25, 1.0, 0.25)
PALE = (0.62, 0.88, 0.62)
GLOW = (255, 255, 255)
RIM, SOFT = 8, 4  # how far the full white reaches past the outline (steps), and how softly it ends

mark = Image.open("media/turnin.tga").convert("RGBA")
grey = mark.convert("L")


def tinted(color):
    return Image.merge("RGBA", [grey.point(lambda v, k=k: int(v * k)) for k in color] + [mark.getchannel("A")])


tinted(PALE).save("media/away.tga")
mark = tinted(GREEN)
inner = round(SIZE / 1.5)
mark = mark.resize((inner, inner), Image.LANCZOS)
at = (SIZE - inner) // 2
layer = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
layer.paste(mark, (at, at))
halo = layer.getchannel("A").point(lambda v: 255 if v > 128 else 0)
for _ in range(RIM):  # small steps keep the rim round
    halo = halo.filter(ImageFilter.GaussianBlur(2)).point(lambda v: 255 if v > 78 else 0)
halo = halo.filter(ImageFilter.GaussianBlur(SOFT))
# Fades out before the picture's edge, so the glow never ends in a straight line.
edge = Image.new("L", (SIZE, SIZE), 0)
edge.paste(255, (8, 8, SIZE - 8, SIZE - 8))
halo = ImageChops.multiply(halo, edge.filter(ImageFilter.GaussianBlur(4)))
out = Image.new("RGBA", (SIZE, SIZE), GLOW + (0,))
out.putalpha(halo)
Image.alpha_composite(out, layer).save("media/ready.tga")
