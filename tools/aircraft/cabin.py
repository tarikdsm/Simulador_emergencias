# SPDX-License-Identifier: GPL-3.0-only
"""Interior trim, control columns, pedals, seats and rails."""

from math import cos, pi, sin

from finish import (
    ALU,
    BLACK,
    BONE,
    CHROME,
    COPPER,
    MATTE,
    METAL,
    RED,
    SOFT_TOUCH,
    STEEL,
    TEAL,
    TRIM,
)
from mesh import Part, X, Z, add, cross
from panel import ABS, GAUGE, GRAPHITE, LEATHER, SAND, SLATE, engraved, screw


def steering(panel, x, key):
    y, z = -0.056, -0.501
    q = (x, y, z)
    yoke = Part("yoke_" + key, panel, q)
    yoke.rod(METAL, (x, y, GAUGE - 0.095), q, 0.016, CHROME, 20)
    yoke.revolve(TRIM, q, Z, [(-0.036, 0.038), (-0.012, 0.052), (0.037, 0.052), (0.044, 0.048)], BLACK, 32)
    yoke.box(TRIM, (x, y, z + 0.049), (0.118, 0.078, 0.034), GRAPHITE, 0.014, steps=2)
    yoke.box(TRIM, (x, y, z + 0.069), (0.092, 0.058, 0.011), BLACK, 0.005, steps=1)
    # Enamel medallion and a pair of visible fasteners.
    yoke.disc(METAL, (x, y, z + 0.0747), 0.023, ALU, 24)
    yoke.disc(MATTE, (x, y, z + 0.0751), 0.021, TEAL, 24)
    for off, c in ((0.0, BONE), (-0.007, COPPER)):
        yoke.face(
            MATTE,
            [
                (x - 0.016, y - 0.002 + off, z + 0.0756),
                (x, y + 0.010 + off, z + 0.0756),
                (x + 0.016, y - 0.002 + off, z + 0.0756),
                (x, y + 0.004 + off, z + 0.0756),
            ],
            Z,
            c,
        )
    for s in (-1, 1):
        screw(yoke, x + s * 0.034, y, z + 0.0747)
        path = [
            add(q, (s * px, py, pz))
            for px, py, pz in [
                (0.036, 0.0, 0.008),
                (0.062, -0.025, 0.0),
                (0.088, -0.049, -0.003),
                (0.119, -0.056, -0.001),
                (0.137, -0.049, 0.004),
                (0.15, -0.026, 0.008),
                (0.154, 0.0, 0.009),
                (0.152, 0.046, 0.007),
                (0.143, 0.088, 0.001),
            ]
        ]
        yoke.tube(TRIM, path, 0.019, BLACK, 12)
        yoke.tube(TRIM, [add(v, (0.0, -0.004, 0.0180)) for v in path[:6]], 0.0028, SLATE, 7)
        yoke.bead(SOFT_TOUCH, (x + s * 0.152, y + 0.048, z + 0.008), (0.022, 0.068, 0.025), "25272a", 14, 8)
        for i in range(5):
            yy = y + 0.006 + 0.014 * i
            yoke.bead(TRIM, (x + s * 0.152, yy, z + 0.016), (0.020, 0.006, 0.018), GRAPHITE, 10, 4)
        yoke.box(TRIM, (x + s * 0.144, y + 0.106, z + 0.009), (0.048, 0.045, 0.046), ABS, 0.012, steps=2)
        yoke.rod(
            METAL,
            (x + s * 0.141, y + 0.119, z + 0.003),
            (x + s * 0.141, y + 0.13, z + 0.003),
            0.012,
            STEEL,
            12,
        )
        yoke.rod(
            TRIM,
            (x + s * 0.141, y + 0.129, z + 0.003),
            (x + s * 0.141, y + 0.137, z + 0.003),
            0.009,
            RED if s < 0 else BLACK,
            12,
        )
        for i in (-1, 1):
            yoke.box(
                TRIM,
                (x + s * 0.144 + i * 0.007, y + 0.103, z + 0.033),
                (0.009, 0.016, 0.005),
                STEEL,
                0.002,
                steps=1,
            )
        # Rudder and toe brake pivot. The two sets move in parallel.
        a = (x + s * 0.093, -0.407, -0.855)
        pedal = Part("pedal_" + key + ("_l" if s < 0 else "_r"), panel, a)
        pedal.rod(METAL, add(a, (0.0, -0.073, -0.082)), a, 0.015, STEEL, 10)
        pedal.box(METAL, add(a, (0.0, 0.054, -0.007)), (0.127, 0.119, 0.024), "65706f", 0.007, steps=1)
        pedal.box(MATTE, add(a, (0.0, 0.063, 0.007)), (0.116, 0.104, 0.012), BLACK, 0.005, steps=1)
        for i in range(6):
            pedal.box(TRIM, add(a, (0.0, 0.022 + i * 0.015, 0.016)), (0.103, 0.006, 0.006), SLATE)
        pedal.rod(METAL, add(a, (-0.065, 0.0, 0.005)), add(a, (0.065, 0.0, 0.005)), 0.014, ALU, 10)


def seat(p, x, z, front):
    # Two-tone vinyl cushions with contrasting welts and raised ribbing.
    tilt = 0.126
    v = (0.0, cos(tilt), sin(tilt))
    basis = (X, v, cross(X, v))
    cushion = (x, -0.24, z)
    back = (x, 0.053, z + 0.212)
    p.box(SOFT_TOUCH, cushion, (0.414, 0.165, 0.477), LEATHER, 0.068, steps=3)
    p.box(SOFT_TOUCH, add(cushion, (0.0, 0.052, -0.04)), (0.325, 0.087, 0.341), "be996f", 0.036, steps=2)
    p.box(SOFT_TOUCH, back, (0.425, 0.636, 0.147), LEATHER, 0.063, basis, 3)
    p.box(SOFT_TOUCH, add(back, (0.0, 0.035, -0.055)), (0.323, 0.512, 0.094), "b28d65", 0.042, basis, 2)
    for s in (-1, 1):
        xx = x + s * 0.173
        p.bead(SOFT_TOUCH, (xx, 0.053, z + 0.174), (0.045, 0.298, 0.074), "906740", 12, 8, basis)
        p.tube(
            SOFT_TOUCH,
            [(x + s * 0.141, 0.053 + t, z + 0.107 + 0.126 * t) for t in (-0.212, -0.050, 0.114, 0.258)],
            0.0033,
            SAND,
            6,
        )
        p.rod(METAL, (x + s * 0.052, 0.351, z + 0.254), (x + s * 0.052, 0.426, z + 0.262), 0.008, STEEL, 10)
        if front:
            p.box(METAL, (x + s * 0.112, -0.397, z - 0.017), (0.033, 0.046, 0.742), "525655", 0.012, steps=1)
            p.box(TRIM, (x + s * 0.112, -0.347, z), (0.03, 0.123, 0.27), ABS, 0.011, steps=1)
    for i in range(5):
        a = 0.115 - 0.057 * i
        p.rod(SOFT_TOUCH, (x + a, -0.157, z + 0.087), (x + a, 0.312, z + 0.144), 0.007, "af8860", 7)
        p.rod(SOFT_TOUCH, (x + a, -0.151, z - 0.175), (x + a, -0.151, z + 0.103), 0.006, "b18d66", 7)
    p.box(SOFT_TOUCH, (x, 0.427, z + 0.263), (0.285, 0.171, 0.144), "89603f", 0.061, basis, 3)
    p.box(SOFT_TOUCH, (x, 0.427, z + 0.223), (0.248, 0.134, 0.083), "b58d63", 0.039, basis, 2)
    p.box(SOFT_TOUCH, (x, 0.096, z + 0.285), (0.322, 0.229, 0.035), "6c513a", 0.014, basis, 1)
    # Webbing runs along the door side down to the seat buckle.
    sign = 1 if x > 0 else -1
    p.box(MATTE, (x + sign * 0.159, 0.088, z + 0.105), (0.041, 0.497, 0.009), "363639", 0.004, basis, 1)
    p.box(TRIM, (x - sign * 0.197, -0.13, z + 0.034), (0.044, 0.079, 0.059), BLACK, 0.01, steps=1)
    p.box(TRIM, (x - sign * 0.197, -0.091, z + 0.034), (0.031, 0.008, 0.041), RED, 0.003, steps=1)


def console(p):
    p.box(TRIM, (0.0, -0.34, -0.528), (0.157, 0.283, 0.321), GRAPHITE, 0.025, steps=2)
    p.box(TRIM, (0.0, -0.428, -0.193), (0.141, 0.09, 0.42), ABS, 0.024, steps=2)
    # Trim wheel and fuel shutoff.
    shaft = (0.0, -0.308, -0.355)
    p.revolve(TRIM, shaft, X, [(-0.021, 0.086), (-0.018, 0.091), (0.018, 0.091), (0.021, 0.086)], BLACK, 32)
    for i in range(28):
        t = i * pi / 14
        o = add(shaft, (0.0, 0.091 * cos(t), 0.091 * sin(t)))
        p.rod(TRIM, add(o, (-0.017, 0.0, 0.0)), add(o, (0.017, 0.0, 0.0)), 0.003, SLATE, 6)
    engraved(p, 0.05, -0.271, -0.364, 0.044, 0.014, (1140, 925, 308, 77))
    p.rod(METAL, (0.0, -0.397, -0.127), (0.0, -0.377, -0.127), 0.044, STEEL, 24)
    selector = Part("fuel_selector", p, (0.0, -0.372, -0.127))
    selector.box(TRIM, (0.0, -0.368, -0.13), (0.027, 0.033, 0.095), RED, 0.009, steps=1)
    p.rod(METAL, (0.0, -0.385, -0.019), (0.0, -0.336, -0.019), 0.013, CHROME)
    p.bead(TRIM, (0.0, -0.34, -0.019), (0.044, 0.018, 0.018), RED, 12, 6)


def cockpit(cabin, panel):
    for s, key in ((-1, "l"), (1, "r")):
        steering(panel, s * 0.235, key)
    p = Part("upholstery", cabin)
    p.box(MATTE, (0.0, -0.441, -0.026), (0.713, 0.036, 1.736), "303131", 0.016, steps=1)
    for s in (-1, 1):
        p.box(MATTE, (s * 0.383, -0.298, -0.207), (0.099, 0.202, 1.157), "49443c", 0.044, steps=2)
        p.box(SOFT_TOUCH, (s * 0.447, -0.129, -0.198), (0.041, 0.082, 0.524), "584333", 0.017, steps=2)
        seat(p, s * 0.235, -0.017, True)
        seat(p, s * 0.210, 0.744, False)
        # Roof grab rail and sun visor.
        p.tube(
            TRIM,
            [
                (s * 0.429, 0.608, 0.268),
                (s * 0.419, 0.563, 0.256),
                (s * 0.414, 0.563, 0.053),
                (s * 0.429, 0.608, 0.032),
            ],
            0.011,
            SAND,
            8,
        )
        p.box(MATTE, (s * 0.241, 0.659, -0.301), (0.352, 0.023, 0.172), "7d7b73", 0.01, steps=1)
        p.rod(TRIM, (s * 0.093, 0.661, -0.381), (s * 0.424, 0.661, -0.381), 0.014, ALU)
        # Ribbed demister slots, just above the glare shield.
        for i in range(8):
            x = s * (0.176 + i * 0.017)
            p.box(MATTE, (x, 0.263, -0.801), (0.007, 0.003, 0.052), BLACK, 0.001, steps=1)
    p.box(TRIM, (0.0, 0.677, 0.053), (0.162, 0.045, 0.398), "a59a85", 0.019, steps=2)
    p.bead(TRIM, (0.0, 0.648, 0.071), (0.057, 0.019, 0.068), "c2b590", 16, 6)
    p.box(SOFT_TOUCH, (0.0, -0.014, 1.262), (0.866, 0.431, 0.028), "877864", 0.012, steps=2)
    console(p)
