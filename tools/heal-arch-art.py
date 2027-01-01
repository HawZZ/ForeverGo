#!/usr/bin/env python3
"""Draws the leather bands and the beam of the heal arch (ForeverGo/Art/heal-*.tga) from the agreed drawing's numbers.

Run from the repo root: python3 tools/heal-arch-art.py
Sizes are the drawing's px from the arch's centre, y up. Heal.lua has the same radii and angles, HealView.lua the same boxes.
"""
import math
import struct

ART = "app/src/main/assets/wow/addons/ForeverGo/Art/"
GLOW, GLOW_BLUR = (0xA8, 0x86, 0x2F), 5
# Outer to inner: how much wider than the band, and the colour.
LAYERS = [(6, (0x8F, 0x75, 0x36)), (2, (0x14, 0x10, 0x0E)), (-5, (0x5A, 0x50, 0x48)), (-9, (0x1E, 0x17, 0x14))]
OPACITY = 0.95


def distance(x, y, radius, first, last):
    """From a point to an arc from angle first to last (degrees, last > first)."""
    at = (math.degrees(math.atan2(y, x)) - first) % 360
    if at <= last - first:
        return abs(math.hypot(x, y) - radius)
    ends = ((radius * math.cos(math.radians(a)), radius * math.sin(math.radians(a))) for a in (first, last))
    return min(math.hypot(x - ex, y - ey) for ex, ey in ends)


def over(color, alpha, top, cover):
    """Plain colours with alpha, top laid over the rest."""
    out = cover + alpha * (1 - cover)
    if out <= 0:
        return color, 0
    return tuple((t * cover + c * alpha * (1 - cover)) / out for t, c in zip(top, color)), out


def write(name, size, pixel):
    data = bytearray(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, size, size, 32, 8))
    for row in range(size):
        for col in range(size):
            (r, g, b), a = pixel(col, row)
            data += bytes((round(b), round(g), round(r), round(a * 255)))
    with open(ART + name, "wb") as f:
        f.write(data)


def bands(name, size, left, bottom, side, arcs):
    step = side / size

    def pixel(col, row):
        x, y = left + (col + 0.5) * step, bottom + (row + 0.5) * step
        color, alpha = GLOW, 0
        for radius, first, last, width in arcs:
            d = distance(x, y, radius, first, last)
            half = width / 2
            if d > half + 22:
                continue
            color, alpha = over(color, alpha, GLOW, 0.5 * math.erfc((d - half - 4.5) / (GLOW_BLUR * math.sqrt(2))))
            for wider, shade in LAYERS:
                cover = max(0, min(1, (half + wider / 2 - d) / step + 0.5))
                if cover:
                    color, alpha = over(color, alpha, shade, cover)
        return color, alpha * OPACITY

    write(name, size, pixel)


def beam(col, row):
    x, y = (col + 0.5 - 128) * 336 / 256, (row + 0.5 - 128) * 336 / 256
    r, a = math.hypot(x, y), abs(math.degrees(math.atan2(y, x)))
    edge = max(0, min(1, (9 - a) / 1.5)) * max(0, min(1, (r - 40) / 12)) * max(0, min(1, (168 - r) / 6))
    return (0xC9, 0xA0, 0x3F), 0.5 * edge


bands("heal-spell.tga", 512, -293, -293, 586, [(215, -74, 74, 116)])
bands("heal-corner.tga", 512, -327, -327, 654, [(255, -61, 61, 104)])
bands("heal-thumb.tga", 512, -415, -143, 558, [(330, 85, 190, 130)])
bands("heal-raid.tga", 1024, -588, -132, 720, [(310, 85, 190, 96), (415, 85, 188, 96), (520, 84, 187, 96)])
write("heal-beam.tga", 256, beam)
