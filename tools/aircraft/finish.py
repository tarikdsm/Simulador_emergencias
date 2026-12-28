# SPDX-License-Identifier: GPL-3.0-only
"""Original enamel finish and stencils. Coordinates of the livery are in metres."""

from functools import lru_cache
from random import Random

from mesh import ART, material
from PIL import Image, ImageDraw, ImageFont

BONE = "f5f4ea"
PEARL = "e9e7de"
TEAL = "0b3b47"
DARK = "072b35"
MINT = "4c9b99"
COPPER = "d57136"
GOLD = "efaa55"
SEAL = "202932"
BLACK = "13181c"
PANEL = "343d41"
STEEL = "a8b0b0"
ALU = "d1d4ce"
CHROME = "d2d9d9"
RED = "c62d28"
TAN = "ac8260"
RUBBER = "1c2023"
SOFT = "454443"

# Vertex colour provides small variations of tone without fragmenting batches.
ENAMEL = material("Enamel", "bab9b4", rough=0.33, metal=0.13)
TRIM = material("Trim", rough=0.54, metal=0.08)
METAL = material("Aluminium", rough=0.30, metal=0.7)
MATTE = material("Matte", rough=0.81)
SOFT_TOUCH = material("Upholstery", rough=0.69)
GLASS = material("Glazing", "417a85", 0.10, 0.18, 0.35, double=True)
SHELL = material("Fuselage", "bcbab3", rough=0.33, metal=0.13, texture="enamel.png", double=True)
AERO = material("Airfoil", "bcbab3", rough=0.34, metal=0.11, texture="wings.png", double=True)
LENS = material("Lens", "8d9c99", 0.16, 0.18, 0.054, double=True)
RED_NAV = material("Port", "ff2313", 0.18, 0.1, light=1.0)
GREEN_NAV = material("Starboard", "0aff94", 0.18, 0.1, light=1.0)
LAMP = material("Taxi", "fff4d7", 0.16, 0.1, light=0.88)
FLASH = material("Strobe", "f8fcff", 0.12, 0.1, light=1.0)
BEACON = material("Beacon", "ff3520", 0.17, 0.1, light=1.0)


@lru_cache(None)
def font(size, condensed=True):
    face = "BarlowCondensed-SemiBold.ttf" if condensed else "Barlow-SemiBold.ttf"
    return ImageFont.truetype(str(ART.parent / "fonts" / face), size)


def side_uv(s, p):
    return ((p[2] + 2.48) / 8.64, ((1.52 - p[1]) / 2.16 + (1 if s == 1 else 0)) * 0.5)


def wing_uv(p, under=False):
    return (abs(p[0]) / 5.6, ((p[2] + 0.80) / 1.90 + int(under)) * 0.5)


def arc(points, n=72):
    """Cubic Bézier segment, in the same space as the input control points."""

    def coord(t, a, b, c, d):
        return a * (1 - t) ** 3 + 3 * b * t * (1 - t) ** 2 + 3 * c * t * t * (1 - t) + d * t**3

    return [tuple(coord(i / n, *q) for q in zip(*points)) for i in range(n + 1)]


def fuselage():
    # Two side projections. Only the alphanumeric stencils need flipping.
    canvas = Image.new("RGB", (4096, 2048), "#" + BONE)
    d = ImageDraw.Draw(canvas)
    for side in (-1, 1):

        def pt(z, y, side=side):
            u, v = side_uv(side, (0.0, y, z))
            return round(u * 4096), round(v * 2048)

        def poly(points, c):
            d.polygon([pt(*xy) for xy in points], "#" + c)

        def line(points, c, w=1):
            d.line([pt(*xy) for xy in points], "#" + c, width=w)

        def stamp(z, y, string, size, c, slope=0, skew=0.0, condensed=False, side=side):
            img = Image.new("RGBA", (size * 12, size * 2))
            ImageDraw.Draw(img).text(
                (img.width / 2, img.height / 2), string, font=font(size, condensed), fill="#" + c, anchor="mm"
            )
            if skew:
                img = img.transform(
                    img.size,
                    Image.Transform.AFFINE,
                    (1, skew, -skew * size, 0, 1, 0),
                    Image.Resampling.BICUBIC,
                )
            if side > 0:
                img = img.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
            if slope:
                img = img.rotate(slope, Image.Resampling.BICUBIC, expand=True)
            x, y = pt(z, y)
            canvas.paste(img, (x - img.width // 2, y - img.height // 2), img)

        # Keel, broad rising ribbon, contrasting pinline and a copper spear.
        ridge = arc([(-2.46, -0.076), (-0.70, -0.32), (1.54, -0.26), (5.46, 0.23)])
        poly(ridge + [(6.10, 0.14), (6.10, -0.636), (-2.46, -0.636)], TEAL)
        poly(
            arc([(-2.46, -0.17), (0.56, -0.53), (2.5, -0.03), (5.6, 0.208)])
            + [(6.10, 0.14), (6.10, -0.636), (-2.46, -0.636)],
            DARK,
        )
        upper = arc([(-2.46, -0.003), (-0.15, -0.192), (2.20, -0.13), (5.46, 0.24)])
        poly(upper + list(reversed([(z, y + 0.04) for z, y in ridge])), TEAL)
        line([(z, y - 0.012) for z, y in upper], MINT, 2)
        poly(
            arc([(-2.46, -0.062), (-0.2, -0.17), (2.83, -0.28), (5.4, 0.30)])
            + list(reversed(arc([(-2.46, -0.073), (0.95, -0.40), (2.84, -0.16), (5.4, 0.30)]))),
            COPPER,
        )
        line(arc([(-2.46, -0.062), (-0.2, -0.17), (2.83, -0.28), (5.4, 0.30)]), GOLD, 5)
        # Sweep on the empennage, crossing the rudder hinge.
        poly(
            arc([(3.47, -0.002), (4.78, 0.10), (5.29, 0.74), (5.96, 1.41)])
            + [(6.12, 1.38), (6.12, 0.025), (5.76, 0.135), (3.47, -0.008)],
            TEAL,
        )
        poly(
            arc([(4.05, 0.101), (5.43, 0.22), (5.99, 0.99), (6.14, 1.0)]) + [(6.14, -0.25), (4.05, -0.25)],
            DARK,
        )
        poly(
            arc([(4.36, 0.258), (4.76, 0.356), (5.38, 0.74), (5.87, 1.40)])
            + list(reversed(arc([(4.36, 0.258), (4.86, 0.323), (5.49, 0.73), (6.0, 1.22)]))),
            COPPER,
        )
        line(arc([(4.45, 0.28), (4.84, 0.36), (5.41, 0.76), (5.93, 1.29)]), GOLD, 6)
        # Faceted serra motif, split by a glimpse of clear sky.
        poly([(4.60, 1.455), (6.14, 1.455), (6.14, 1.054), (5.72, 0.84), (5.37, 1.075), (5.15, 0.947)], TEAL)
        poly([(5.105, 1.156), (5.37, 1.285), (5.65, 1.144), (5.48, 1.193), (5.37, 1.238)], BONE)
        poly([(5.34, 1.19), (5.48, 1.252), (5.765, 1.067), (5.465, 1.20), (5.365, 1.17)], GOLD)
        poly([(4.68, 0.655), (5.04, 1.455), (5.1, 1.455), (4.76, 0.65)], GOLD)
        poly([(4.96, 1.477), (6.14, 1.477), (6.14, 1.388), (4.96, 1.388)], COPPER)
        # Skin seams and raised rivet highlights. Restrained contrast survives mipmaps.
        for z, top in [
            (-1.68, 0.287),
            (-1.15, 0.298),
            (1.70, 0.40),
            (2.15, 0.328),
            (3.86, 0.32),
            (4.47, 0.40),
        ]:
            line([(z, top), (z, -0.1)], "bcbcb8")
            line([(z, -0.105), (z, -0.62)], "203e45")
            for j in range(26):
                y = top - j * 0.041
                if y < -0.626:
                    break
                x0, y0 = pt(z + 0.015, y)
                d.ellipse((x0 - 1, y0 - 1, x0 + 1, y0 + 1), fill="#9ca5a4" if y > -0.065 else "#173038")
                d.point((x0, y0 - 1), fill="#e4e7db" if y > -0.065 else "#748183")
        stamp(2.97, 0.162, "PT-SDV", 142, TEAL, 2.2, 0.20)
        stamp(-1.49, 0.048, "SERRA", 36, TEAL, 0, 0.2)
        stamp(-1.488, -0.002, "D O    V E N T O", 14, TEAL)
        stamp(0.72, -0.075, "EXPERIMENTAL", 17, TEAL, condensed=True)
        stamp(5.58, 0.585, "BRASIL", 28, BONE)
        # Small Brazilian tricolour next to the access door.
        z, y = 0.72, 0.014
        poly(
            [(z - 0.084, y - 0.053), (z + 0.084, y - 0.053), (z + 0.084, y + 0.053), (z - 0.084, y + 0.053)],
            "137447",
        )
        poly([(z - 0.071, y), (z, y + 0.045), (z + 0.071, y), (z, y - 0.045)], "f4c84c")
        cx, cy = pt(z, y)
        d.ellipse((cx - 12, cy - 12, cx + 12, cy + 12), fill="#1b3a6a")
        line([(z - 0.024, y + 0.004), (z + 0.022, y - 0.004)], BONE, 2)
    canvas.save(ART / "enamel.png")


def wings():
    canvas = Image.new("RGB", (2048, 1024), "#" + BONE)
    d = ImageDraw.Draw(canvas)
    for under in (False, True):

        def pt(x, z, under=under):
            u, v = wing_uv((x, 0.0, z), under)
            return round(u * 2048), round(v * 1024)

        def poly(points, c):
            d.polygon([pt(*xy) for xy in points], "#" + c)

        def line(points, c, w=1):
            d.line([pt(*xy) for xy in points], "#" + c, width=w)

        for i in range(12):
            x = 0.62 + i * 0.394
            line([(x, -0.79), (x, 0.99)], "9da8a2", 2)
            line([(x + 0.004, -0.79), (x + 0.004, 0.99)], "fffef4")
            for j in range(38):
                z = -0.74 + j * 0.044
                a, b = pt(x + 0.016, z)
                d.line((a, b, a + 1, b), fill="#99a39f")
        for z in (-0.45, -0.12, 0.31, 0.486):
            line([(0.0, z), (5.5, z)], "9da5a4", 2)
        # Tank and inspection doors.
        if not under:
            d.rounded_rectangle([pt(0.65, -0.40), pt(2.03, 0.172)], radius=10, outline="#9ba4a3", width=2)
            for i in range(2):
                d.text(
                    pt(1.55, -0.28 + i * 0.041), ["AVGAS 100LL", "   100 L"][i], font=font(11), fill="#a94c32"
                )
        else:
            for i in range(4):
                x = 0.88 + i * 0.86
                d.ellipse([pt(x - 0.071, 0.19), pt(x + 0.071, 0.33)], outline="#9eaaa9", width=2)
        for i in range(2):
            x = 2.44 + i * 1.4
            d.text(pt(x, 0.39), "NÃO PISE", font=font(13), fill="#8a938b", anchor="mm")
        # Scalloped wing tip blocks. Port and starboard share a mirrored atlas.
        poly(
            arc([(4.65, -0.79), (5.35, -0.35), (5.21, 0.42), (5.085, 1.07)]) + [(5.6, 1.07), (5.6, -0.79)],
            TEAL,
        )
        poly(
            arc([(5.11, -0.79), (5.42, -0.29), (5.40, 0.49), (5.21, 1.07)]) + [(5.6, 1.07), (5.6, -0.79)],
            COPPER,
        )
        for i in range(2):
            a = 0.05 * i
            line(
                arc([(4.54 + a, -0.79), (5.24 + a, -0.35), (5.10 + a, 0.42), (4.975 + a, 1.07)]),
                COPPER if i == 0 else GOLD,
                10 if i == 0 else 4,
            )
    canvas.save(ART / "wings.png")


def grain():
    """Tileable three-channel grain field for paint, vinyl and glazing."""
    sequence = Random(172)

    def octave(n):
        buf = bytes(sequence.randrange(256) for i in range(n * n))
        if n == 512:
            return Image.frombytes("L", (n, n), buf)
        pixels = bytes(buf[(j % n) * n + (i % n)] for j in range(-2, n + 2) for i in range(-2, n + 2))
        tile = Image.frombytes("L", (n + 4, n + 4), pixels)
        return tile.resize((512, 512), Image.Resampling.BICUBIC, box=(2, 2, n + 2, n + 2))

    detail = Image.merge("RGB", (octave(512), octave(91), octave(17)))
    detail.save(ART / "grain.png")
