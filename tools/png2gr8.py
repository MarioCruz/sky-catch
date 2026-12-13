#!/usr/bin/env python3
"""Convert a picture to an Atari hi-res bitmap (ANTIC mode F, "GRAPHICS 8").

    png2gr8.py [--invert] logo.png out.gr8 [preview.png]

The output is 7680 bytes: 192 rows of 40 bytes, one bit per pixel, top row
first, a set bit where the picture is dark. With --invert a set bit means
light instead (the preview is unchanged). The picture is scaled to the
full screen height and centred. Atari hi-res pixels are narrower than they
are tall (about 6:7 on NTSC), so the picture is widened to look right on
the screen.
"""
import sys

from PIL import Image

WIDTH, HEIGHT = 320, 192
PIXEL_ASPECT = 6 / 7  # width / height of one hi-res pixel, NTSC


def convert(src):
    img = Image.open(src).convert("RGBA")
    white = Image.new("RGBA", img.size, (255, 255, 255, 255))
    grey = Image.alpha_composite(white, img).convert("L")

    h = HEIGHT
    w = round(h * grey.width / grey.height / PIXEL_ASPECT)
    if w > WIDTH:
        w, h = WIDTH, round(WIDTH * PIXEL_ASPECT * grey.height / grey.width)
    grey = grey.resize((w, h), Image.LANCZOS)

    screen = Image.new("L", (WIDTH, HEIGHT), 255)
    screen.paste(grey, ((WIDTH - w) // 2, (HEIGHT - h) // 2))
    return screen.point(lambda v: 0 if v < 128 else 255).convert("1")


def pack(screen, invert=False):
    px = screen.load()
    out = bytearray()
    for y in range(HEIGHT):
        for xb in range(0, WIDTH, 8):
            byte = 0
            for bit in range(8):
                if not px[xb + bit, y]:
                    byte |= 0x80 >> bit
            out.append(byte ^ 0xFF if invert else byte)
    return bytes(out)


def main():
    args = sys.argv[1:]
    invert = "--invert" in args
    if invert:
        args.remove("--invert")
    if len(args) not in (2, 3):
        sys.exit(__doc__)
    screen = convert(args[0])
    with open(args[1], "wb") as f:
        f.write(pack(screen, invert))
    if len(args) == 3:
        screen.save(args[2])


if __name__ == "__main__":
    main()
