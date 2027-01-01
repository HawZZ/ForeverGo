#!/usr/bin/env python3
"""Draws the leather, the beam and the shield ring of the heal arch (ForeverGo/Art/heal-*.tga) from the agreed drawing's numbers.

Run from the repo root: python3 tools/heal-arch-art.py
Sizes are the drawing's px, y up. HealView.lua has the same share of BOX and WIDTH (PICTURE).
"""
import math
import struct

ART = "app/src/main/assets/wow/addons/ForeverGo/Art/"
# How much of the world the leather and its rim hide.
FILL, RIM = 0.45, 0.8
# Outer to inner: how much wider than the leather, its colour and its opacity. Each takes the place of the one before, none lies on another.
LAYERS = [(5, (0x2A, 0x21, 0x1A), RIM), (2, (0x85, 0x70, 0x5A), RIM), (-2, (0x2A, 0x21, 0x1A), RIM), (-5, (0x19, 0x13, 0x10), FILL)]
WIDTH, BOX, PIXELS = 96, 112, 256


def write(name, size, pixel):
    data = bytearray(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, size, size, 32, 8))
    for row in range(size):
        for col in range(size):
            (r, g, b), a = pixel(col, row)
            data += bytes((round(b), round(g), round(r), round(a * 255)))
    with open(ART + name, "wb") as f:
        f.write(data)


def band(col, row):
    """The end of a piece of leather: a half disc on the left, straight from the middle on. HealView.lua bends it to every arc and size."""
    x, y = (col + 0.5) * BOX / PIXELS - BOX / 2, (row + 0.5) * BOX / PIXELS - BOX / 2
    away = math.hypot(min(x, 0), y)
    color, alpha = LAYERS[0][1], 0
    for wider, shade, strength in LAYERS:
        cover = max(0, min(1, ((WIDTH + wider) / 2 - away) * PIXELS / BOX + 0.5))
        if cover:
            out = alpha + (strength - alpha) * cover
            color = tuple((c * alpha * (1 - cover) + t * strength * cover) / out for c, t in zip(color, shade))
            alpha = out
    return color, alpha


def beam(col, row):
    x, y = (col + 0.5 - 128) * 336 / 256, (row + 0.5 - 128) * 336 / 256
    r, a = math.hypot(x, y), abs(math.degrees(math.atan2(y, x)))
    edge = max(0, min(1, (9 - a) / 1.5)) * max(0, min(1, (r - 40) / 12)) * max(0, min(1, (168 - r) / 6))
    return (0xC9, 0xA0, 0x3F), 0.5 * edge


def shield(col, row):
    """A mask: white from just outside a face's border, which is 20 of HealView.lua's units from the centre, in a box of 46."""
    r = math.hypot(col - 63.5, row - 63.5) * 46 / 128
    return (255, 255, 255), max(0, min(1, (r - 20.4) * 128 / 46 + 0.5)) * max(0, min(1, (22 - r) * 128 / 46 + 0.5))


write("heal-band.tga", PIXELS, band)
write("heal-beam.tga", 256, beam)
write("heal-shield-mask.tga", 128, shield)
