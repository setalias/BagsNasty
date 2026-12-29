#!/usr/bin/env python3
"""Turns the painted "?" pictures in media/art into the quest marks:

    quest-green.png   media/ready.tga    hand it in here, with a soft green glow
    quest-pale.png    media/away.tga     hand it in elsewhere (mint turned light green)
    quest-yellow.png  media/turnin.tga   in the log, not done (and the map pins)
    quest-grey.png    media/unknown.tga  not in the log

On a bag slot a mark is about 20 pixels tall and the game shrinks textures without smoothing, so
thin lines break up. Hence small textures, and a fatter "?" and outline than in the paintings.
In ready.tga the "?" takes half as much of the picture, to leave room for the glow: Overlay.lua
draws it twice as big (GLOW). Needs Pillow. Run from the repo root.
"""
from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter

SIZE = 32  # of a plain mark; ready.tga is twice that
TALL = 0.96  # how much of the picture's height a mark takes
FATTER, OUTLINE = 6, 21  # how far color and outline grow, in steps of 2 pixels of the painting
GLOW = (90, 255, 90)
RIM, SOFT = 2, 2.2  # the glow outside the black outline: steps at full strength, softness of its end


def grow(image, steps):
    """Bright parts of a picture made wider by 2 pixels a step, keeping corners round."""
    for step in range(steps):
        image = image.filter(ImageFilter.MaxFilter(5 if step % 3 else 3))
    return image


def mark(name, size, height):
    """The "?" alone, without any painted glow, fattened, on a clear square of that size."""
    art = Image.open(f"media/art/{name}.png").convert("RGBA")
    big = Image.new("RGBA", (art.width + 200, art.height + 200), (0, 0, 0, 0))
    big.paste(art, (100, 100))
    red, green, blue, alpha = big.split()
    light = ImageChops.lighter(ImageChops.lighter(red, green), blue).point(lambda v: 255 if v < 60 else 0)
    black = ImageChops.multiply(light, alpha.point(lambda v: 255 if v > 128 else 0))
    ImageDraw.floodfill(black, (0, 0), 128)  # everything outside the painted outline
    shape = black.point(lambda v: 0 if v == 128 else 255)
    clear = Image.new("RGB", big.size, (0, 0, 0))
    color = grow(Image.composite(big.convert("RGB"), clear, shape), FATTER)
    shape = grow(shape, OUTLINE).filter(ImageFilter.GaussianBlur(3))
    out = color.convert("RGBA")
    out.putalpha(shape)
    box = shape.point(lambda v: 255 if v > 128 else 0).getbbox()
    side = round((box[3] - box[1]) * size / height)
    x, y = (box[0] + box[2] - side) // 2, (box[1] + box[3] - side) // 2
    square = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    square.paste(out, (-x, -y))
    return square.convert("RGBa").resize((size, size), Image.LANCZOS).convert("RGBA")


def greener(image):
    """The mint of the painting turned to a light green, black and highlights as they are."""
    hue, saturation, value = image.convert("RGB").convert("HSV").split()
    hue = hue.point(lambda v: max(0, v - 28))
    saturation = saturation.point(lambda v: int(v * 0.8))
    out = Image.merge("HSV", (hue, saturation, value)).convert("RGB").convert("RGBA")
    out.putalpha(image.getchannel("A"))
    return out


greener(mark("quest-pale", SIZE, SIZE * TALL)).save("media/away.tga")
for name, out in (("quest-yellow", "turnin"), ("quest-grey", "unknown")):
    mark(name, SIZE, SIZE * TALL).save(f"media/{out}.tga")

layer = mark("quest-green", 2 * SIZE, SIZE * TALL)
# The painting's green is pure neon: a little calmer, like the other three.
alpha = layer.getchannel("A")
layer = ImageEnhance.Brightness(ImageEnhance.Color(layer.convert("RGB")).enhance(0.78)).enhance(0.95)
layer.putalpha(alpha)
halo = grow(alpha, RIM).filter(ImageFilter.GaussianBlur(SOFT))
glow = Image.new("RGBA", layer.size, GLOW + (0,))
glow.putalpha(halo)
Image.alpha_composite(glow, layer).save("media/ready.tga")
