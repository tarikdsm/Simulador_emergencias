# SPDX-License-Identifier: GPL-3.0-only
"""End ribs, engine mount and systems exposed by a structural separation."""

from math import cos, pi, sin

from finish import ALU, BLACK, COPPER, MATTE, METAL, SEAL, STEEL, TRIM
from foils import main_point
from fuselage import FIREWALL, TAIL_JOIN, station
from mesh import Part, X, add, mul


def firewall(root):
    p = Part("break_engine", root)
    z = FIREWALL - 0.015
    for s in (-1, 1):
        # Steel tubular engine mount. The lower legs support the nose strut.
        for y in (0.125, -0.339):
            corner = (s * 0.332, y, z)
            p.box(METAL, corner, (0.093, 0.085, 0.032), "737a79", 0.009, steps=1)
            p.rod(METAL, corner, (s * 0.243, y * 0.45 - 0.10, z - 0.251), 0.019, "62645f", 9)
            for i in (-1, 1):
                a = (s * 0.332 + i * 0.034, y, z)
                p.rod(METAL, a, add(a, (0.0, 0.0, -0.024)), 0.009, ALU, 6)
        p.rod(METAL, (s * 0.304, -0.315, z), (0.0, -0.301, z - 0.285), 0.023, "5c6058", 10)
        p.rod(METAL, (s * 0.243, -0.26, z - 0.251), (0.0, -0.301, z - 0.285), 0.019, "5c6058", 10)
        p.rod(METAL, (s * 0.201, 0.056, z), (s * 0.032, -0.28, z - 0.227), 0.016, "656862", 8)
        for i in range(12):
            b = station(s, FIREWALL, -0.86 + 1.72 * i / 11)
            o = (b[0] * 0.938, b[1] * 0.938, z + 0.015)
            p.rod(METAL, o, add(o, (0.0, 0.0, -0.014)), 0.0085, STEEL, 7)
        # Severed pressure lines of unequal length.
        for i, color in enumerate([SEAL, "733529", "866f4d"]):
            x = s * (0.144 + 0.034 * i)
            p.tube(
                MATTE,
                [
                    (x, 0.093, z),
                    (x, 0.087, z - 0.119),
                    (x + s * 0.04, 0.071 - 0.02 * i, z - 0.184),
                    (x + s * 0.053, 0.06 - 0.043 * i, z - 0.23 - 0.064 * i),
                ],
                0.009,
                color,
                8,
            )
    p.box(TRIM, (0.121, -0.083, z - 0.049), (0.225, 0.207, 0.106), "303631", 0.012, steps=1)
    for i in range(5):
        p.box(METAL, (0.121, -0.15 + 0.031 * i, z - 0.105), (0.203, 0.009, 0.006), "93948c")
    p.rod(METAL, (-0.177, -0.236, z - 0.092), (-0.177, 0.048, z - 0.092), 0.073, "777269", 16)
    for y in (-0.19, -0.027):
        p.rod(METAL, (-0.177, y, z - 0.092), (-0.177, y + 0.021, z - 0.092), 0.076, "464844", 16)
    p.rod(TRIM, (0.0, -0.309, z - 0.284), (0.0, -0.273, z - 0.284), 0.067, SEAL, 12)


def rib(root, s, key):
    p = Part("break_wing_" + key, root)
    upper = [main_point(s, 0.423, i / 18, 1) for i in range(19)]
    lower = [main_point(s, 0.423, i / 18, -1) for i in range(19)]
    p.patch(METAL, [lower, upper], mul(X, s), "635f54")
    p.tube(METAL, upper, 0.007, STEEL, 6)
    p.tube(METAL, lower, 0.007, STEEL, 6)
    for i in range(9):
        t = 0.083 + i * 0.089
        b = main_point(s, 0.423, t, 0.0)
        r = 0.058 if i < 5 else 0.026
        p.rod(MATTE, b, add(b, (s * 0.005, 0.0, 0.0)), r, BLACK, 14)
        if i in (1, 5):
            p.box(METAL, b, (0.22, 0.101, 0.084), "6e685c", 0.009, steps=1)
            p.box(TRIM, add(b, (s * 0.11, 0.0, 0.0)), (0.009, 0.071, 0.058), SEAL)
    for i in range(3):
        a = main_point(s, 0.447, 0.44 + 0.043 * i, 0.0)
        p.tube(
            MATTE,
            [a, add(a, (s * 0.14, -0.04, -0.01)), add(a, (s * 0.203, -0.14 - 0.043 * i, 0.046))],
            0.007,
            COPPER if i == 1 else SEAL,
            7,
        )


def aft(root):
    p = Part("break_tail", root)
    z = TAIL_JOIN + 0.009
    axis = (0.0, 0.084, z)
    p.rod(MATTE, axis, add(axis, (0.0, 0.0, 0.013)), 0.200, BLACK, 24)
    for i in range(8):
        a = i * pi / 4
        o = (0.241 * cos(a), 0.084 + 0.211 * sin(a), z)
        p.rod(METAL, o, add(o, (0.0, 0.02 * cos(17 * a), 0.091 + 0.06 * sin(a))), 0.012, "656a67", 6)
    for i in (-1, 0, 1):
        p.tube(
            TRIM,
            [
                (0.04 * i, 0.17, z),
                (0.066 * i, 0.162, z + 0.19),
                (0.07 * i, 0.095, z + 0.28),
                (0.048 * i, -0.009 + 0.033 * i, z + 0.35),
            ],
            0.008,
            SEAL if i else COPPER,
            6,
        )


def build(root):
    firewall(root)
    rib(root, -1, "l")
    rib(root, 1, "r")
    aft(root)
