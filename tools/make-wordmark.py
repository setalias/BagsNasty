"""Builds media/wordmark.tga, the name on the what's-new card, from media/banner.png (sandy's
banner): the painted "BagsNasty" without the bag.

Crops to the name, makes the near-black background clear (by brightness, like make-banner.py),
softens every edge along a cosine curve and scales it into the left of a 512x128 texture.
The size it uses is printed for Welcome.lua (MARK_W, MARK_H).

Usage: python3 tools/make-wordmark.py  (needs Pillow)
"""
import math

from PIL import Image

CROP = (735, 140, 2172, 556)  # left, top, right, bottom in banner.png
FEATHER_X, FEATHER_Y = 0.05, 0.16  # share of the width / height that fades out at each edge
DARK, BRIGHT = 0.16, 0.5  # brightness that is fully clear / fully solid

im = Image.open("media/banner.png").convert("RGBA").crop(CROP)
w, h = im.size


def ramp(i, n, share):
    edge = n * share
    d = min(i, n - 1 - i)
    if d >= edge:
        return 1.0
    return 0.5 - 0.5 * math.cos(math.pi * d / edge)


cols = [ramp(x, w, FEATHER_X) for x in range(w)]
rows = [ramp(y, h, FEATHER_Y) for y in range(h)]
px = list(getattr(im, "get_flattened_data", im.getdata)())


def solid(p):
    v = max(p[0], p[1], p[2]) / 255
    t = min(1.0, max(0.0, (v - DARK) / (BRIGHT - DARK)))
    return t * t * (3 - 2 * t)


alpha = Image.new("L", (w, h))
alpha.putdata([int(255 * solid(px[y * w + x]) * rows[y] * cols[x]) for y in range(h) for x in range(w)])
im.putalpha(alpha)

out_h = 128
out_w = round(w * out_h / h)
small = im.resize((out_w, out_h), Image.LANCZOS)
canvas = Image.new("RGBA", (512, 128), (0, 0, 0, 0))
canvas.paste(small, (0, 0))
canvas.save("media/wordmark.tga")
print("wordmark uses %dx%d of 512x128" % (out_w, out_h))
