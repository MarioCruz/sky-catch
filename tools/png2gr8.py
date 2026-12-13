#!/usr/bin/env python3
"""Convert a picture to an Atari full-screen bitmap.

    png2gr8.py [--invert] logo.png out.gr8 [preview.png]
    png2gr8.py --shades   logo.png out.gr15 [preview.png]
    png2gr8.py --badge=R  logo.png out.gr15 [preview.png]

Either way the output is 7680 bytes: 192 rows of 40 bytes, top row first.
The picture is scaled to the full screen height and centred. Atari pixels
are not square, so the picture is widened to look right on an NTSC screen.

Default: hi-res (ANTIC mode F, "GRAPHICS 8"), 320 pixels a row, one bit
per pixel, a set bit where the picture is dark. With --invert a set bit
means light instead (the preview is unchanged).

--shades: four-colour mode (ANTIC mode E, "GRAPHICS 15"), 160 pixels a
row, two bits per pixel: 0 where the picture is light, 3 where it is dark,
1 and 2 in between. The in-between values smooth the edges, which makes
up for the lower resolution.

--badge=R: four-colour mode again, for a round badge whose rim should be
one colour and whose middle another. R is the radius of the middle, as a
fraction of the picture's width (for example 0.31). Dark parts outside
that circle become value 1 (the rim). Dark parts inside it become 3, with
2 on their edges for smoothing (the middle). The program showing the
picture can then colour the rim and the middle separately.
"""
import sys

from PIL import Image

HEIGHT = 192
PIXEL_ASPECT = 6 / 7  # width / height of one hi-res pixel, NTSC


def flatten(src):
    """The picture as greyscale, transparent parts white."""
    img = Image.open(src).convert("RGBA")
    white = Image.new("RGBA", img.size, (255, 255, 255, 255))
    return Image.alpha_composite(white, img).convert("L")


def fit(src, width, pixel_aspect):
    """A picture (file name or greyscale image) on a white width x HEIGHT canvas."""
    grey = src if isinstance(src, Image.Image) else flatten(src)

    h = HEIGHT
    w = round(h * grey.width / grey.height / pixel_aspect)
    if w > width:
        w, h = width, round(width * pixel_aspect * grey.height / grey.width)
    grey = grey.resize((w, h), Image.LANCZOS)

    screen = Image.new("L", (width, HEIGHT), 255)
    screen.paste(grey, ((width - w) // 2, (HEIGHT - h) // 2))
    return screen


def pack(values, bits):
    """Pack rows of small numbers, `bits` bits each, leftmost first."""
    out = bytearray()
    per_byte = 8 // bits
    for row in values:
        for i in range(0, len(row), per_byte):
            byte = 0
            for v in row[i : i + per_byte]:
                byte = byte << bits | v
            out.append(byte)
    return bytes(out)


def hires(src, invert):
    screen = fit(src, 320, PIXEL_ASPECT)
    px = screen.load()
    dark = [[1 if px[x, y] < 128 else 0 for x in range(320)] for y in range(HEIGHT)]
    preview = Image.new("L", (320, HEIGHT))
    preview.putdata([0 if v else 255 for row in dark for v in row])
    if invert:
        dark = [[1 - v for v in row] for row in dark]
    return pack(dark, 1), preview


def shades(src):
    screen = fit(src, 160, PIXEL_ASPECT * 2)
    px = screen.load()
    # 0 = light ... 3 = dark, in four even steps
    level = [[min(3, (255 - px[x, y]) * 4 // 256) for x in range(160)] for y in range(HEIGHT)]
    preview = Image.new("L", (160, HEIGHT))
    preview.putdata([v * 85 for row in level for v in row])  # as on the Atari: dark paper
    return pack(level, 2), preview.resize((320, HEIGHT), Image.NEAREST)


def badge(src, radius):
    grey = flatten(src)
    w, h = grey.size
    cx, cy, r2 = w / 2, h / 2, (radius * w) ** 2
    inside = Image.new("L", (w, h), 0)
    inside.putdata([255 if (x - cx) ** 2 + (y - cy) ** 2 <= r2 else 0
                    for y in range(h) for x in range(w)])
    white = Image.new("L", (w, h), 255)
    middle = Image.composite(grey, white, inside)   # only what is in the circle
    rim = Image.composite(white, grey, inside)      # only what is outside it
    m = fit(middle, 160, PIXEL_ASPECT * 2).load()
    o = fit(rim, 160, PIXEL_ASPECT * 2).load()

    level = []
    for y in range(HEIGHT):
        row = []
        for x in range(160):
            if o[x, y] < 128:
                row.append(1)                       # rim
            elif m[x, y] < 96:
                row.append(3)                       # middle
            elif m[x, y] < 176:
                row.append(2)                       # middle, edge
            else:
                row.append(0)
        level.append(row)
    colours = {0: (0, 0, 0), 1: (90, 140, 255), 2: (120, 120, 120), 3: (255, 255, 255)}
    preview = Image.new("RGB", (160, HEIGHT))
    preview.putdata([colours[v] for row in level for v in row])
    return pack(level, 2), preview.resize((320, HEIGHT), Image.NEAREST)


def main():
    args = sys.argv[1:]
    flags = {a for a in args if a.startswith("--")}
    args = [a for a in args if not a.startswith("--")]
    radius = [f.split("=", 1)[1] for f in flags if f.startswith("--badge=")]
    flags = {f for f in flags if not f.startswith("--badge=")}
    if len(args) not in (2, 3) or flags - {"--invert", "--shades"} or len(radius) > 1:
        sys.exit(__doc__)
    if radius:
        data, preview = badge(args[0], float(radius[0]))
    elif "--shades" in flags:
        data, preview = shades(args[0])
    else:
        data, preview = hires(args[0], "--invert" in flags)
    assert len(data) == 40 * HEIGHT
    with open(args[1], "wb") as f:
        f.write(data)
    if len(args) == 3:
        preview.save(args[2])


if __name__ == "__main__":
    main()
