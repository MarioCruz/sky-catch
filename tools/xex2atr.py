#!/usr/bin/env python3
"""Make a bootable ATR disk image that runs an Atari .xex program.

    xex2atr.py xexboot.bin program.xex out.atr

The disk is single density (720 sectors of 128 bytes). The boot loader
(xexboot.bin, built from src/xexboot.s) goes in the first sectors and
the .xex file, unchanged, in the sectors straight after it. There is no
filesystem: the disk holds that one program.
"""
import sys

SECTORS = 720
SIZE = 128


def header(sectors=SECTORS, size=SIZE):
    """The 16-byte ATR file header."""
    paragraphs = sectors * size // 16
    h = bytearray(16)
    h[0], h[1] = 0x96, 0x02
    h[2], h[3] = paragraphs & 0xFF, (paragraphs >> 8) & 0xFF
    h[4], h[5] = size & 0xFF, size >> 8
    h[6] = (paragraphs >> 16) & 0xFF
    return bytes(h)


LOADER_ADDR = 0x0700
BUFFER = (0x0400, 0x047F)  # the loader's sector buffer
POINTER = (0x0043, 0x0044)  # the loader's zero-page pointer


def segments(xex):
    """Yield (start, end) for each segment; raise ValueError if malformed."""
    if xex[:2] != b"\xff\xff":
        raise ValueError("not a .xex file: it does not start with FF FF")
    i = 0
    while i < len(xex):
        if xex[i : i + 2] == b"\xff\xff":
            i += 2
            continue
        if i + 4 > len(xex):
            raise ValueError("truncated segment header at byte %d" % i)
        start = xex[i] | xex[i + 1] << 8
        end = xex[i + 2] | xex[i + 3] << 8
        if end < start:
            raise ValueError("segment at byte %d ends before it starts" % i)
        i += 4 + end - start + 1
        if i > len(xex):
            raise ValueError("segment $%04X-$%04X runs past the end of the file" % (start, end))
        yield start, end


def build(loader, xex):
    loader_sectors = -(-len(loader) // SIZE)
    xex_sectors = -(-len(xex) // SIZE)
    if loader_sectors + xex_sectors > SECTORS:
        raise ValueError("program too big: %d bytes, the disk holds %d"
                         % (len(xex), (SECTORS - loader_sectors) * SIZE))
    if len(xex) > 0xFFFF:
        raise ValueError("program too big: the loader counts at most 65535 bytes")

    reserved = [
        (LOADER_ADDR, LOADER_ADDR + len(loader) - 1, "the boot loader"),
        BUFFER + ("the loader's sector buffer",),
        POINTER + ("the loader's pointer",),
    ]
    for start, end in segments(xex):
        for lo, hi, what in reserved:
            if start <= hi and end >= lo:
                raise ValueError("segment $%04X-$%04X would overwrite %s ($%04X-$%04X)"
                                 % (start, end, what, lo, hi))

    first = loader_sectors + 1  # sectors are numbered from 1
    boot = bytearray(loader)
    boot[1] = loader_sectors
    boot[9], boot[10] = first & 0xFF, first >> 8
    boot[11], boot[12] = len(xex) & 0xFF, len(xex) >> 8

    body = bytearray(SECTORS * SIZE)
    body[: len(boot)] = boot
    at = loader_sectors * SIZE
    body[at : at + len(xex)] = xex
    return header() + bytes(body), loader_sectors, xex_sectors


def main(argv):
    if len(argv) != 3:
        print(__doc__)
        return 2
    with open(argv[0], "rb") as f:
        loader = f.read()
    with open(argv[1], "rb") as f:
        xex = f.read()
    try:
        image, loader_sectors, xex_sectors = build(loader, xex)
    except ValueError as e:
        print("xex2atr: %s: %s" % (argv[1], e), file=sys.stderr)
        return 1
    with open(argv[2], "wb") as f:
        f.write(image)
    print("wrote %s: loader %d sectors, program %d sectors (%d bytes)"
          % (argv[2], loader_sectors, xex_sectors, len(xex)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
