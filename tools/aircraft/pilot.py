# SPDX-License-Identifier: GPL-3.0-only
"""Seated airman. Original clothing, restraints and articulated limbs."""

from itertools import pairwise
from math import cos, sin, tau

from mesh import ART, Part, Y, Z, add, mul, norm, write_glb
from pilot_arms import build_arms
from pilot_geometry import (
    BODY,
    FOAM,
    GOLD,
    GUN,
    HIP,
    NAVY,
    PORCELAIN,
    SATIN,
    SHAWL,
    SHIRT,
    SKIN,
    STEEL,
    Shape,
    curve,
    mm,
    sat,
    shaded,
)
from pilot_head import build_head

# Height, halfwidth, anterior/posterior extents of shirt in seated position.
TORSO = [
    (-69, 126, -133, 59),
    (-43, 142, -133, 58),
    (-21, 141, -139, 55),
    (-17, 143, -138, 53),
    (-9, 156, -149, 57),
    (11, 151, -145, 61),
    (20, 150, -137, 61),
    (29, 153, -143, 63),
    (54, 149, -134, 66),
    (81, 149, -131, 70),
    (118, 151, -134, 71),
    (152, 156, -145, 73),
    (191, 162, -153, 76),
    (216, 165, -152, 80),
    (248, 171, -146, 76),
    (275, 181, -142, 69),
    (302, 182, -127, 59),
    (324, 161, -105, 46),
    (339, 109, -91, 37),
    (351, 76, -81, 26),
    (357, 51, -76, 18),
]


def front(x, y, extra=0.0):
    for a, b in pairwise(TORSO):
        if b[0] >= y:
            t = sat((y - a[0]) / (b[0] - a[0]))
            w, f, r = [a[i] + (b[i] - a[i]) * t for i in range(1, 4)]
            return (x, y, 0.5 * (f + r - (r - f) * max(0.0, 1 - (abs(x) / w) ** 2.38) ** 0.42) - extra)
    return (x, y, -58 - extra)


def torso(s):
    n = 42
    rings = []

    def soften(x):
        return abs(x) ** 0.84 * (1 if x >= 0 else -1)

    for j, (y, w, f, r) in enumerate(curve(TORSO, 2)):
        row = []
        for i in range(n):
            a = tau * i / n
            fold = (sin(5 * a + j * 0.12) * 1.33 + sin(10 * a - j * 0.45) * 1.36) * (
                1 + 0.74 * sat((104 - y) / 80)
            )
            row.append(
                (
                    (w + fold) * soften(sin(a)),
                    y + fold * 1.91,
                    (r + f) * 0.5 - ((r - f) * 0.5 + fold) * soften(cos(a)),
                )
            )
        rings.append(row)
    s.patch(
        rings,
        lambda j, i, p: (sin(tau * i / n), 0, -cos(tau * i / n)),
        lambda j, i, p: shaded(
            SHIRT,
            0.83
            + 0.13 * cos(i * tau / n)
            + 0.05 * sin(10 * i * tau / n - 0.45 * j)
            - 0.3 * sat((40 - p[1] * 1000) / 58),
        ),
        closed=True,
    )
    # Neck enters a collar just beneath the chin.
    s.sweep(
        [
            (-5, 311, -44, 73, 62),
            (-6, 353, -42, 62, 55),
            (-7, 394, -36, 56, 52),
            (-7, 432, -41, 55, 51),
            (-7, 456, -44, 53, 51),
            (-7, 479, -42, 49, 50),
            (-7, 497, -41, 42, 48),
        ],
        lambda j, i, p: shaded(SKIN, 0.78 - 0.27 * sat((p[1] - 0.38) * 20)),
        n=25,
    )
    # Open collar, throat and placket.
    s.patch(
        [[front(-x, y, 6), front(x, y, 6)] for x, y in [(1, 269), (22, 304), (45, 333), (44, 359)]],
        (0, 0, -1),
        SKIN,
    )
    for d in (-1, 1):
        layers = [
            [
                (d * 9, 285, -148),
                (d * 31, 317, -135),
                (d * 52, 350, -109),
                (d * 67, 358, -59),
                (d * 65, 365, -12),
                (d * 38, 369, 12),
                (0, 372, 20),
            ],
            [
                (d * 43, 244, -151),
                (d * 74, 292, -133),
                (d * 90, 326, -105),
                (d * 88, 341, -52),
                (d * 80, 346, 0),
                (d * 48, 346, 28),
                (0, 346, 31),
            ],
        ]
        s.patch(layers, lambda j, i, p, d=d: (d * i * 0.2, 0.33, -1 + i * 0.35), PORCELAIN)
        s.patch(
            [[add(p, (0, -1, 1)) for p in row] for row in layers],
            lambda j, i, p, d=d: (-d * i * 0.2, -0.33, 1 - i * 0.35),
            SHAWL,
        )
        s.wire(layers[1], 1.93, SHAWL, 6)
        s.wire(layers[0], 1.37, PORCELAIN, 6)
        # Breast pockets with pointed flaps and press buttons.
        pock = [
            [front(d * x, y - 9 * (x == 84 and y < 221), 7) for x in (38, 60, 84, 108, 127)]
            for y in [118, 170, 195, 218, 222]
        ]
        s.patch(pock, (d * 0.32, 0, -1), "d8dccc")
        s.wire([r[0] for r in pock[::-1]] + pock[0][1:] + [r[-1] for r in pock[1:]], 1.37, SHAWL)
        flap = [
            [front(d * x, y - (12 if x == 84 and y < 202 else 0), 11) for x in (37, 60, 84, 108, 128)]
            for y in [196, 222]
        ]
        s.patch(flap, (d * 0.32, 0, -1), SHIRT)
        s.wire(flap[0], 1.91, SHAWL)
        s.bead(front(d * 84, 197, 13), (5, 5, 1.6), PORCELAIN, 10, 4)
        # Dark fabric epaulette with two woven bands, following shoulder slope.
        path = [(d * 87, 348, -68), (d * 135, 337, -64), (d * 165, 327, -62), (d * 201, 307, -65)]
        s.web(path, 43, NAVY, Y, FOAM, 3.8)
        for x, y in ((143, 338), (156, 333)):
            s.box(
                (d * x, y, -63),
                (7, 2.5, 43),
                GOLD,
                basis=(norm((1, -0.35 * d, 0)), norm((0.35 * d, 1, 0)), Z),
                m=SATIN,
            )
        s.bead((d * 104, 349, -67), (5, 2.4, 5), GOLD, 10, 5, m=SATIN)
    # Pen in a chest pocket.
    s.rod((107, 207, -139), (107, 244, -136), 4, NAVY, 8)
    s.rod((107, 239, -136), (107, 245, -135), 4.5, STEEL, 8, SATIN)
    s.wire([(107, 239, -136), (107, 239, -142), (107, 214, -143)], 1.1, GOLD, m=SATIN)
    strip = [[front(x, y, 6) for x in (-15, 0, 15)] for y in (0, 27, 56, 100, 160, 207, 236, 269)]
    s.patch(strip, (0, 0, -1), SHIRT)
    s.wire([r[0] for r in strip], 1.05, SHAWL)
    for y in (35, 102, 169, 236):
        s.bead(front(0, y, 9), (5.74, 5.74, 2.3), PORCELAIN, 12, 4)
    s.web([front(x, -28, 7) for x in range(-140, 141, 20)], 32, "362921", Z, FOAM, 3)
    s.box((0, -28, -149), (52, 33, 6), GUN, 2, m=SATIN)


def restraints(s):
    # The over-shoulder strap lays flat over the left clavicle, crosses the
    # breast and joins the lap belt at the right side of the pilot's seat.
    entries = [
        (-163, 290, 136),
        (-160, 320, 64),
        (-142, 341, 4),
        (-127, 350, -67),
        (-115, 336, -107),
        (-102, 318, -131),
    ]
    entries.extend(
        [front(-102 + (0.83 * (318 - y)), y, 22) for y in (294, 261, 223, 190, 153, 117, 91, 61, 36, 12)]
    )
    entries.extend([(158, -10, -119), (174, -34, -76), (184, -61, -23), (187, -82, 12)])
    ribbon = []
    for j, (x, y, z) in enumerate(entries):
        u = (
            (1.0, min(0.83, max(0.0, (j - 3) * 0.3)), 0.0)
            if j < 16
            else [
                (1, 0.45, 0.0),
                (0.85, -0.17, 0.38),
                (0.23, -0.5, 0.8),
                (0.03, -0.72, 0.75),
                (0.03, -0.72, 0.75),
            ][j - 16]
        )
        row = []
        for a in (-22, -18, 0, 18, 22):
            pt = add((x, y, z), mul(norm(u), a))
            if 6 <= j < 16:
                pt = front(pt[0], pt[1], 21)
            row.append(pt)
        ribbon.append(row)
    sides = lambda j, i, p: (sat((j - 13) / 3), sat(1 - abs(j - 2) / 3), 1 - sat(j / 4) * 2)
    s.patch(ribbon, sides, lambda j, i, p: ("33373c", "595952", "414347", "595952", "33373c")[i])
    s.patch(
        [[add(p, (0, -1, 3)) for p in row] for row in ribbon], lambda j, i, p: mul(sides(j, i, p), -1), FOAM
    )
    for k in (0, -1):
        s.wire([row[k] for row in ribbon], 1.65, FOAM)
    lap = [
        (-184, -98, 9),
        (-170, -35, -73),
        (-133, -14, -135),
        (-93, -8, -165),
        (-38, 1, -171),
        (28, 3, -172),
        (111, 3, -152),
        (163, -10, -114),
        (175, -34, -76),
    ]
    s.web(lap, 44, "383d3d", Z, FOAM, 3.8)
    s.box((138, 8, -153), (52, 59, 14), "87867d", 4, m=SATIN)
    s.box((137, 9, -160), (33, 43, 9), "2d2f2e", 4)
    s.box((137, 20, -165), (19, 11, 4), "912b23", 1)


def legs(s):
    trouser = "293340"
    s.bead((0, -68, -47), (167, 82, 125), trouser, 20, 10)
    for d in (-1, 1):
        x = 93 * d
        s.sweep(
            [
                (66 * d, -64, 5, 84, 77),
                (75 * d, -70, -86, 78, 74),
                (80 * d, -75, -161, 78, 70),
                (86 * d, -95, -225, 76, 67),
                (x, -122, -288, 68, 60),
                (x, -150, -335, 65, 61),
                (x, -170, -360, 63, 61),
                (x, -197, -397, 58, 57),
                (x, -225, -440, 59, 58),
                (x, -243, -461, 62, 58),
                (x, -269, -506, 56, 57),
                (x, -303, -566, 52, 54),
                (x, -337, -620, 49, 53),
                (x, -344, -636, 53, 56),
                (x, -349, -655, 49, 48),
                (x, -353, -670, 53, 53),
            ],
            trouser,
            n=18,
            wrinkle=0.049,
        )
        s.wire(
            [(x, -19, -89), (x, -26, -167), (x, -44, -223), (x, -73, -286), (x, -113, -350), (x, -148, -399)],
            1.15,
            "394653",
            5,
            steps=2,
        )
        s.sweep(
            [
                (x, -363, -629, 40, 51),
                (x, -375, -647, 44, 45),
                (x, -372, -695, 42, 36),
                (x, -361, -739, 43, 36),
                (x, -347, -779, 48, 30),
                (x, -338, -813, 44, 26),
                (x, -333, -834, 32, 18),
                (x, -333, -837, 8, 7),
            ],
            "312723",
            n=14,
        )
        s.sweep(
            [
                (x, -407, -634, 35, 9),
                (x, -413, -672, 45, 10),
                (x, -407, -725, 44, 11),
                (x, -383, -780, 48, 11),
                (x, -365, -821, 43, 10),
                (x, -350, -836, 28, 7),
            ],
            FOAM,
            n=12,
        )
        for t in range(4):
            s.wire(
                [(x + u, -329 - 4 * t + 0.01 * u * u, -744 + 13 * t) for u in (-21, 0, 21)], 1.8, "584941", 5
            )

    def smooth(x):
        t = sat(x)
        return t * t * (3.0 - 2.0 * t)

    def weights(p):
        side = -1.0 if p[0] < -0.235 else 1.0
        z = -p[2]
        knee = smooth((z - 0.094) / 0.179) * (1.0 - smooth((z - 0.391) / 0.186))
        pedal = smooth((z - 0.293) / 0.371)
        return (side * knee, -side * pedal)

    for group in s.p.groups.values():
        group.vertices = [(p, n, weights(p), c) for p, n, uv, c in group.vertices]


def fit_shirt(part):
    # Adjust the shirt pattern to the pilot's seated back length.
    def shift(p):
        return add(p, (0, 0.033 * sat((p[1] - 0.045) / 0.23) * sat((0.45 - p[1]) / 0.08), 0))

    for g in part.groups.values():
        g.vertices = [(shift(p), n, uv, c) for p, n, uv, c in g.vertices]


def build():
    build_arms()
    build_head()
    shirt = Shape(Part("uniform", origin=mm(HIP)), BODY)
    torso(shirt)
    restraints(shirt)
    fit_shirt(shirt.p)
    legs(Shape(Part("trousers"), BODY))
    write_glb(ART / "pilot.glb", "Aviador")


if __name__ == "__main__":
    build()
