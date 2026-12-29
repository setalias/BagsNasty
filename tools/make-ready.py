#!/usr/bin/env python3
"""Writes media/ready.tga, the "?" of media/turnin.tga in bright green with a soft glow around it,
and media/away.tga, the same "?" in pale green.

The "?" fills two thirds of the picture, so Overlay.lua draws it 1.5 times as big (GLOW) and it
comes out the size of the other marks. Needs Pillow. Run from the repo root.
"""
from PIL import Image, ImageChops, ImageFilter

SIZE = 128
GREEN = (0.25, 1.0, 0.25)
PALE = (0.62, 0.88, 0.62)
GLOW = (90, 255, 90)
STRENGTH = 1.5  # how full the glow is next to the outline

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
halo = layer.getchannel("A").filter(ImageFilter.GaussianBlur(7)).point(lambda v: min(200, int(v * STRENGTH)))
# Fades out before the picture's edge, so the glow never ends in a straight line.
edge = Image.new("L", (SIZE, SIZE), 0)
edge.paste(255, (8, 8, SIZE - 8, SIZE - 8))
halo = ImageChops.multiply(halo, edge.filter(ImageFilter.GaussianBlur(4)))
out = Image.new("RGBA", (SIZE, SIZE), GLOW + (0,))
out.putalpha(halo)
Image.alpha_composite(out, layer).save("media/ready.tga")
