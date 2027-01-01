#!/usr/bin/env python3
"""Draws the leather bands, the target's own piece, the beam and the shield ring of the heal arch (ForeverGo/Art/heal-*.tga) from the agreed drawing's numbers.

Run from the repo root: python3 tools/heal-arch-art.py
Sizes are the drawing's px from the arch's centre, y up. Heal.lua has the same radii and angles, HealView.lua the same boxes.
"""
import math
import struct

ART = "app/src/main/assets/wow/addons/ForeverGo/Art/"
SHADOW, SHADOW_BLUR, SHADOW_OPACITY = (0, 0, 0), 5, 0.55
# The rim is the spellwheel border's (gamepad-actionbar-circleslot-border-normal) as measured on a phone. Outer to inner: how much wider than the
# band for a face of radius 38, and the colour. It grows with the face, as the face's own border does.
LAYERS = [(5, (0x2A, 0x21, 0x1A)), (3, (0x66, 0x54, 0x43)), (1, (0x85, 0x70, 0x5A)), (-2, (0x66, 0x54, 0x43)), (-4, (0x24, 0x1B, 0x15)), (-10, (0x19, 0x13, 0x10))]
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


def bands(name, size, left, bottom, side, face, arcs):
    step, grow = side / size, face / 38

    def pixel(col, row):
        x, y = left + (col + 0.5) * step, bottom + (row + 0.5) * step
        color, alpha = SHADOW, 0
        near = [(distance(x, y, radius, first, last), width / 2) for radius, first, last, width in arcs]
        near = [(d, half) for d, half in near if d <= half + 22]
        # All the shadows first: none falls on the next band's rim.
        for d, half in near:
            color, alpha = over(color, alpha, SHADOW, SHADOW_OPACITY * 0.5 * math.erfc((d - half - 7) / (SHADOW_BLUR * math.sqrt(2))))
        for d, half in near:
            for wider, shade in LAYERS:
                cover = max(0, min(1, (half + wider * grow / 2 - d) / step + 0.5))
                if cover:
                    color, alpha = over(color, alpha, shade, cover)
        return color, alpha * OPACITY

    write(name, size, pixel)


def beam(col, row):
    x, y = (col + 0.5 - 128) * 336 / 256, (row + 0.5 - 128) * 336 / 256
    r, a = math.hypot(x, y), abs(math.degrees(math.atan2(y, x)))
    edge = max(0, min(1, (9 - a) / 1.5)) * max(0, min(1, (r - 40) / 12)) * max(0, min(1, (168 - r) / 6))
    return (0xC9, 0xA0, 0x3F), 0.5 * edge


def shield(col, row):
    """A mask: white from just outside a face's border, which is 20 of HealView.lua's units from the centre, in a box of 46."""
    r = math.hypot(col - 63.5, row - 63.5) * 46 / 128
    return (255, 255, 255), max(0, min(1, (r - 20.4) * 128 / 46 + 0.5)) * max(0, min(1, (22 - r) * 128 / 46 + 0.5))


# The friends' band ends at the fifth one, 0.736 of the way to the target (Heal.SPOT), who has a round piece of the same leather. One picture of it
# serves every arch: scaled to their widths, its rim is less than half a px off theirs.
FIFTH = 0.736
bands("heal-spell.tga", 1024, -293, -293, 586, 38, [(215, -74 * FIFTH, 74 * FIFTH, 116)])
bands("heal-corner.tga", 1024, -327, -327, 654, 38, [(255, -61 * FIFTH, 61 * FIFTH, 104)])
bands("heal-thumb.tga", 1024, -415, -143, 558, 45, [(330, 85, 85 + 105 * FIFTH, 130)])
bands("heal-target.tga", 256, -80, -80, 160, 38, [(0, 0, 0, 116)])
bands("heal-raid.tga", 1024, -588, -132, 720, 33, [(310, 85, 85 + 105 * FIFTH, 96), (415, 85, 188, 96), (520, 84, 187, 96)])
write("heal-beam.tga", 256, beam)
write("heal-shield-mask.tga", 128, shield)
