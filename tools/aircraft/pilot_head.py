# SPDX-License-Identifier: GPL-3.0-only
"""Original portrait, cap, wraparound aviators and aviation headset."""

from math import cos, exp, pi, sin, sqrt, tau

from mesh import Part, Y, Z, add, mix, mul, norm, rgb, sub
from pilot_geometry import (
    FOAM,
    GLASS,
    GOLD,
    GUN,
    HEAD,
    NAVY,
    NECK,
    SATIN,
    SKIN,
    TAN,
    Shape,
    curve,
    mm,
    sat,
    shaded,
)

# Chin to vertex. The cheek, nasal and oral landmarks are embossed before
# computing the normals. Width and anterior/posterior distances in mm.
CRANIUM = [
    (-119, 4, -64, -58),
    (-117, 21, -77, -40),
    (-112, 32, -85, -22),
    (-104, 42, -89, -7),
    (-97, 49, -90, 5),
    (-87, 56, -87, 20),
    (-79, 61, -86, 39),
    (-70, 64, -90, 54),
    (-61, 66, -92, 65),
    (-51, 67, -91, 72),
    (-38, 69, -90, 81),
    (-28, 71, -89, 87),
    (-13, 73, -88, 92),
    (0, 74, -85, 95),
    (14, 74, -83, 97),
    (27, 74, -88, 97),
    (37, 75, -90, 96),
    (58, 69, -86, 86),
    (76, 61, -74, 72),
    (91, 49, -56, 57),
    (100, 30, -39, 41),
    (104, 2, 0, 3),
]


def bell(u, v):
    return exp(-u * u - v * v)


def portrait(s):
    geometry = curve(CRANIUM, 2)
    n = 68
    skin = []
    tones = []
    for y, w, front, back in geometry:
        points = []
        colors = []
        for i in range(n):
            a = tau * i / n
            x = w * sin(a)
            u = abs(x)
            z = 0.5 * (front + back - (back - front) * cos(a))
            mask = sat(3 * cos(a))
            nose = (
                24 * bell(x / 11.4, (y + 21) / 15)
                + 15 * bell(x / 9.3, (y - 3) / 28)
                + 6 * bell((u - 10) / 6, (y + 26) / 6)
            )
            cheek = 6 * bell((u - 43) / 19, (y + 13) / 19)
            orbit = 5 * bell((u - 33) / 16, (y - 11) / 9)
            lip = 4 * bell(x / 23, (y + 60) / 13)
            angle = exp(-(((u - 21 - (y + 49) * -0.48) / 3.7) ** 2)) * bell(0, (y + 49) / 22)
            z -= mask * (nose + cheek + lip - orbit - 1.9 * angle + 1.8 * bell(x / 14, (y + 99) / 11))
            # Wider and squarer at the jaw and temples than an ellipse.
            x *= 1 + 0.113 * mask * sat((40 - y) / 40) * cos(a)
            points.append((x, y, z))
            tone = mix(rgb(SKIN), rgb(TAN), sat(0.31 + mask * 0.34 + 0.041 * cheek - 0.08 * orbit))
            under_cap = 0.22 * sat((y - 11) / 31)
            under_nose = 0.31 * mask * bell(u / 20, (y + 35) / 6)
            shade = 1 - under_cap - under_nose - 0.26 * sat((-96 - y) / 18) - 0.078 * angle
            tone = mul(tone, shade)
            # Trimmed facial hair, interrupted at the corners of the mouth.
            beard = sat((-y - 84 + u * 0.69) / 7) * sat((16 - z) / 29)
            beard = max(beard, 0.86 * bell((u - 11) / 15, (y + 49 + u * 0.25) / 6.5) * mask)
            beard = max(beard, 0.64 * bell(u / 13, (y + 78) / 5) * mask)
            beard = max(beard, sat((u - 61) / 6) * sat((z + 54) / 9) * sat((8 - z) / 12) * sat((y + 74) / 28))
            beard = max(beard, sat((z - 11) / 12) * sat((y + 41 - 0.17 * z) / 9))
            colors.append(mix(tone, rgb("382b27"), 0.87 * beard))
        skin.append(points)
        tones.append(colors)
    s.patch(
        skin,
        lambda j, i, p: (sin(tau * i / n), 0, -cos(tau * i / n)),
        lambda j, i, p: tones[j][i],
        closed=True,
    )
    # Alae, columella and nasal apertures.
    for d in (-1, 1):
        s.bead((d * 7.9, -31.1, -102), (3.8, 1.65, 2.1), "623427", 10, 6)
        s.sweep(
            [
                (d * x, y, z, r)
                for x, y, z, r in [
                    (10, 27, -91, 0.4),
                    (19, 28, -89, 3.1),
                    (36, 31, -82, 3.3),
                    (49, 30, -70, 2.4),
                    (57, 26, -60, 0.4),
                ]
            ],
            "42302a",
            n=7,
            reference=Y,
        )
    # Subtle cupid's bow and neutral, closed mouth.
    for upper in (0, 1):
        grid = []
        for k in range(5):
            row = []
            for i in range(23):
                x = (i - 11) / 11.0
                weight = 1 - x * x
                lip = 4.4 + 2.6 * bell((abs(x) - 0.3) / 0.14, 0) if upper else 6.6
                y = -61 + x * x * 1.15 + (2 * upper - 1) * lip * weight * k / 4
                z = -97.4 + 7 * x * x + 1.93 * k / 4 - 1.87 * weight * sin(pi * k / 4)
                row.append((21.6 * x, y, z))
            grid.append(row)
        s.patch(grid, (0, 0, -1), "9e5140" if upper else "af634e")
    s.wire(
        [(x, -61.04 + 0.00245 * x * x, -97.81 + 0.015 * x * x) for x in range(-21, 22, 3)], 0.69, "5f3029", 5
    )
    # Close crop, dark hair under the cap behind the ears.
    for d in (-1, 1):
        s.sweep(
            [
                (d * x, y, z, r, t)
                for x, y, z, r, t in [
                    (64, -30, -12, 3, 5),
                    (69, -15, -15, 5, 11),
                    (71, 10, -14, 6, 26),
                    (67, 33, -10, 6, 43),
                    (61, 61, 0, 7, 38),
                ]
            ],
            "302727",
            n=12,
        )


def glasses(s):
    for d in (-1, 1):
        edge = curve(
            [
                (7, 20),
                (13, 27),
                (34, 29),
                (54, 27),
                (64, 22),
                (66, 15),
                (62, 4),
                (55, -8),
                (44, -16),
                (34, -17),
                (21, -11),
                (13, 0),
                (8, 11),
            ],
            2,
            True,
        )

        def lens(x, y, k, d=d):
            return (d * x, y, -105 + 0.0064 * x * x - 0.061 * y + 3.2 * k * k)

        grid = []
        for k in (0.003, 0.28, 0.58, 0.83, 1.0):
            grid.append([lens(34 + (x - 34) * k, 7 + (y - 7) * k, k) for x, y in edge])
        s.patch(
            grid,
            (0.35 * d, 0, -1),
            lambda j, i, p: mix(rgb("213937"), rgb("12212b"), sat((1000 * p[1] - 532) / 32)),
            GLASS,
            True,
        )
        s.wire(grid[-1], 1.18, "d3b17d", 6, SATIN, True)
        s.wire(
            [(d * 63, 21, -81), (d * 70, 20, -74), (d * 78, 15, -48), (d * 79, 10, -3)],
            1.51,
            GOLD,
            6,
            SATIN,
            steps=2,
        )
        s.rod((d * 77, 15, -49), (d * 79, 10, -1), 2.16, FOAM, 8)
        s.box((d * 67, 21, -77), (5, 4, 7), GOLD, 1, m=SATIN)
    for y in (16, 26):
        s.wire(
            [
                (-13, y, -102),
                (-6, y + (4 if y == 16 else 1), -104),
                (6, y + (4 if y == 16 else 1), -104),
                (13, y, -102),
            ],
            1.23,
            "ceb78f",
            7,
            SATIN,
            steps=2,
        )


def cap(s):
    # Six-panel twill dome with stitched seams. The rear sits low over the nape.
    n = 36

    def crown(a, t, extra=0.0):
        rr = (1 + extra * 0.011) * (1 + 0.005 * cos(6 * a))
        h = 21 + 23 * cos(a)
        return (
            (81 * rr * cos(t) ** 0.75 + 0.5) * sin(a),
            h + (110 - h) * sin(t),
            -102 * rr * cos(t) ** 0.78 * cos(a),
        )

    dome = [[crown(i * tau / n, t * pi / 20) for i in range(n)] for t in range(11)]
    for k in [0, 1]:
        row = [(x * 0.964, y - 2, z * 0.964) if k == 0 else (x, y + 3, z) for x, y, z in dome[0]]
        if k == 0:
            dome.insert(0, row)
        else:
            dome.insert(2, row)
    s.patch(
        dome,
        lambda j, i, p: sub(p, s.q((0, 18, 0))),
        lambda j, i, p: shaded(NAVY, (0.63 if j < 2 else 0.92 + 0.08 * cos(tau * i / 6))),
        closed=True,
    )
    s.wire(dome[1], 1.15, "3c535b", 6, closed=True)
    for i in range(6):
        a = i * tau / 6
        s.wire([crown(a, t * pi / 20, 0.3) for t in range(11)], 0.77, "355161", 5)
        point = crown(a + pi / 6, 0.82, 0.7)
        unit = norm((sin(a + pi / 6), 0.92, -cos(a + pi / 6)))
        s.rod(point, add(point, mul(unit, 0.7)), 2.51, "756c55", 9, SATIN)
        s.rod(point, add(point, mul(unit, 1.04)), 1.37, "131718", 8)
    s.bead((0, 110, 0.7), (6, 2.5, 6), NAVY)
    # Curved sandwich visor with orange binding visible edge-on.
    surface = []
    for j in range(6):
        t = j / 5
        row = []
        for i in range(29):
            x = (i - 14) / 14
            v = sqrt(max(0, 1 - x * x))
            row.append(
                (x * (77 + t * 7), 51 - 14 * x * x - t * (8 + 6 * x * x), -41 - 55 * v - t * (5 + 74 * v))
            )
        surface.append(row)
    under = [[(x, y - 4.4, z) for x, y, z in row] for row in surface]
    s.patch(surface, Y, "1d3f4c")
    s.patch(under, (0, -1, 0), "102231")
    s.patch([under[-1], surface[-1]], (0, 0, -1), "ad612d")
    s.wire(surface[-1], 1.02, "d28947", 6)
    s.wire(under[-1], 1.1, "1d353c", 6)
    s.wire([(x * 0.96, y + 0.98, z + 4.8) for x, y, z in surface[-1]], 0.54, "42616a", 5)


def headset(s):
    def band(a, offset):
        return ((109 + offset) * sin(a), 13 + (108 + offset) * cos(a), 5 + 3 * cos(a))

    s.sweep([(*band(t * 0.095, 0), 19, 6.45) for t in range(-9, 10)], FOAM, n=12, steps=1, reference=Z)
    for z in (-9, 9):
        s.wire([add(band(t * 0.1, 6), (0, 0, z)) for t in range(-12, 13)], 1.86, GUN, 6, SATIN)
    for d in (-1, 1):
        # Foam seal, moulded earcup with a recessed shell and swivel yoke.
        profile = [(65, 40, 29), (72, 50, 38), (82, 52, 40), (91, 49, 36), (92, 44, 34)]
        s.sweep([(d * x, -4, 1, r, t) for x, r, t in profile], "252827", n=24, reference=Y)
        shell = [
            (88, 44, 32),
            (94, 47, 36),
            (106, 47, 36),
            (112, 46, 35),
            (121, 40, 31),
            (124, 34, 26),
            (125, 9, 8),
        ]
        s.sweep([(d * x, -4, 1, r, t) for x, r, t in shell], "8c9d88", n=24, reference=Y)
        for x, r, t, color in [(95, 47, 36, "424d4a"), (122, 39, 30, "67776a")]:
            s.wire(
                [(d * x, -4 + r * cos(i * tau / 28), 1 + t * sin(i * tau / 28)) for i in range(28)],
                1.58,
                color,
                6,
                closed=True,
            )
        s.box((d * 102, 68, 5), (15, 27, 36), FOAM, 4)
        for z in (-1, 1):
            s.wire(
                [
                    (d * x, y, 1 + z * w)
                    for x, y, w in [
                        (100, 77, 8),
                        (107, 54, 9),
                        (110, 48, 13),
                        (108, 44, 26),
                        (106, 31, 39),
                        (105, 2, 39),
                    ]
                ],
                2.57,
                "999f99",
                7,
                SATIN,
                steps=2,
            )
            s.rod((d * 105, 0, 1 + z * 33), (d * 105, 0, 1 + z * 43), 6.7, GUN, 12, SATIN)
        s.rod((d * 124, 1, -4), (d * 127, 1, -4), 10.1, "323f3e", 20)
        s.rod((d * 127, 1, -4), (d * 128.5, 1, -4), 6.1, GUN, 20, SATIN)
        s.bead((d * 124, -20, 2), (2.7, 3.1, 3.1), FOAM, 10, 5)
        s.wire(
            [(d * 90, 81, 17), (d * 101, 68, 30), (d * 94, 52, 38), (d * 92, 40, 18), (d * 101, 38, 8)],
            2.12,
            FOAM,
            6,
            steps=3,
        )
    # Mic swivel and boom bend around the left cheek, clear of the jaw.
    s.rod((-105, -25, -20), (-124, -25, -20), 8, GUN, 13, SATIN)
    s.wire(
        [
            (-124, -25, -20),
            (-121, -30, -33),
            (-100, -43, -67),
            (-82, -53, -91),
            (-59, -58, -110),
            (-28, -61, -121),
        ],
        3.2,
        FOAM,
        8,
        steps=3,
    )
    s.rod((-51, -59, -113), (-34, -60, -119), 4.3, GUN, 10, SATIN)
    s.sweep(
        [
            (-37, -61, -119, 4),
            (-32, -61, -120, 10.7),
            (-13, -61, -123, 10.4),
            (-6, -61, -123, 7),
            (-5, -61, -123, 1),
        ],
        "252727",
        n=14,
        reference=Y,
    )
    s.wire(
        [
            (-108, -40, 11),
            (-105, -76, 30),
            (-91, -102, 48),
            (-95, -158, 65),
            (-108, -185, 50),
            (-106, -229, 32),
        ],
        2.17,
        FOAM,
        7,
        steps=3,
    )


def build_head():
    s = Shape(Part("portrait", origin=mm(NECK)), HEAD)
    portrait(s)
    glasses(s)
    cap(s)
    headset(s)
