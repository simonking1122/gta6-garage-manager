"""Draws scripts/garages/icon.png: a 128x128 dark rounded square with a white car silhouette.
Pure Python (zlib + struct); run: python -I tools/gen_icon.py [out.png]"""
import struct
import sys
import zlib

SIZE = 128
BG = (28, 32, 40, 255)
CAR = (240, 240, 240, 255)
WHEEL = (28, 32, 40, 255)


def in_rounded_square(x, y, r=26, pad=4):
    lo, hi = pad, SIZE - 1 - pad
    if x < lo or x > hi or y < lo or y > hi:
        return False
    cx = lo + r if x < lo + r else (hi - r if x > hi - r else x)
    cy = lo + r if y < lo + r else (hi - r if y > hi - r else y)
    return (x - cx) ** 2 + (y - cy) ** 2 <= r * r


def in_car(x, y):
    # body: rounded box 20..108 x 62..88; cabin: trapezoid 40..92 x 42..62
    if 20 <= x <= 108 and 62 <= y <= 88:
        return True
    if 42 <= y <= 62:
        t = (y - 42) / 20.0
        left = 52 - 12 * t
        right = 84 + 8 * t
        if left <= x <= right:
            return True
    return False


def in_wheel(x, y):
    for cx in (40, 90):
        if (x - cx) ** 2 + (y - 86) ** 2 <= 11 * 11:
            return True
    return False


def pixel(x, y):
    if not in_rounded_square(x, y):
        return (0, 0, 0, 0)
    if in_wheel(x, y):
        return WHEEL
    if in_car(x, y):
        return CAR
    return BG


def chunk(tag, data):
    body = tag + data
    return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "scripts/garages/icon.png"
    raw = bytearray()
    for y in range(SIZE):
        raw.append(0)
        for x in range(SIZE):
            raw.extend(pixel(x, y))
    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", SIZE, SIZE, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    png += chunk(b"IEND", b"")
    with open(out, "wb") as f:
        f.write(png)
    print("wrote %s (%d bytes)" % (out, len(png)))


if __name__ == "__main__":
    main()
