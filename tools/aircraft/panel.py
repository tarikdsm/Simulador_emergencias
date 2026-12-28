# SPDX-License-Identifier: GPL-3.0-only
"""Cockpit bezel, flight instruments, avionics rack, controls and placards."""

from math import asin, cos, pi, radians, sin, tau

from dials import (
    ATTITUDE,
    DIAL,
    LUBBER,
    NEEDLE,
    PANEL_PRINT,
    SCREENS,
    TAPE,
    item_uv,
    label_uv,
)
from finish import (
    ALU,
    BLACK,
    BONE,
    CHROME,
    LENS,
    MATTE,
    METAL,
    PANEL,
    PEARL,
    RED,
    SEAL,
    SOFT_TOUCH,
    STEEL,
    TRIM,
)
from fuselage import canopy
from mesh import Part, X, Y, Z, add, mix, mul

FASCIA = -0.676
GAUGE = -0.654
PILOT = -0.235
STACK = 0.063
ABS = "21282d"
VINYL = "484944"
GRAPHITE = "2e3537"
SLATE = "50595a"
GASKET = "151a1b"
SAND = "b5a590"
LEATHER = "634932"


def screw(p, x, y, z, r=0.0034):
    a = (x, y, z)
    p.rod(METAL, a, (x, y, z + 0.0019), r, STEEL, 8)
    p.box(MATTE, (x, y, z + 0.0021), (r * 1.55, r * 0.24, 0.0004), BLACK)
    p.box(MATTE, (x, y, z + 0.0021), (r * 0.24, r * 1.55, 0.0004), BLACK)


def engraved(p, x, y, z, w, h, rect):
    p.plate(PANEL_PRINT, (x, y, z), w, h, label_uv(*rect))


def bezel(p, x, y, idx):
    # Four captive screws, countersunk square base, spun bezel, recess and lip.
    p.box(TRIM, (x, y, FASCIA + 0.006), (0.116, 0.116, 0.011), ABS, 0.0047, steps=1)
    p.revolve(
        TRIM,
        (x, y, FASCIA + 0.011),
        Z,
        [(0.0, 0.056), (0.004, 0.0555), (0.008, 0.0535), (0.010, 0.0515), (0.010, 0.0485), (0.006, 0.0475)],
        GASKET,
        44,
        False,
    )
    p.revolve(
        METAL,
        (x, y, FASCIA + 0.013),
        Z,
        [(0.005, 0.055), (0.0063, 0.0545), (0.007, 0.053)],
        "697276",
        44,
        False,
    )
    for sx in (-1, 1):
        for sy in (-1, 1):
            screw(p, x + sx * 0.0488, y + sy * 0.0488, FASCIA + 0.0117)
    if idx in (-1, 1, 3):
        p.revolve(
            TRIM,
            (x - 0.037, y - 0.045, FASCIA + 0.01),
            Z,
            [(0.0, 0.008), (0.008, 0.007), (0.017, 0.008), (0.020, 0.006)],
            BLACK,
            12,
        )
        p.disc(METAL, (x - 0.037, y - 0.045, FASCIA + 0.0302), 0.003, STEEL, n=10)
    return (x, y, FASCIA + 0.016)


def indicator(p, name, x, y, scale=1.0, z=GAUGE, short=False):
    q = (x, y, z)
    n = Part(name, p, q)
    w = 0.0031 if short else 0.0018
    h = 0.028 if short else 0.042
    pts = [
        (-w * 0.5, -0.012),
        (-w * 1.2, -0.010),
        (-w * 0.95, 0.018),
        (-w * 1.15, h * 0.77),
        (0.0, h),
        (w * 1.15, h * 0.77),
        (w * 0.95, 0.018),
        (w * 1.2, -0.010),
        (w * 0.5, -0.012),
    ]
    n.face(NEEDLE, [add(q, (a * scale, b * scale, 0.0)) for a, b in pts], Z)
    if short:
        n.face(
            MATTE,
            [
                add(q, (a * scale, b * scale, 0.00015))
                for a, b in [(-0.001, 0.0), (0.0, h * 0.75), (0.001, 0.0)]
            ],
            Z,
            BLACK,
        )
    p.rod(TRIM, (x, y, z + 0.0003), (x, y, z + 0.0026), 0.0057, BLACK, 14)
    p.rod(METAL, (x, y, z + 0.0026), (x, y, z + 0.003), 0.0033, STEEL, 12)


def mini_airplane(p, x, y, z, front_view):
    q = (x, y, z)
    if front_view:
        p.box(NEEDLE, q, (0.064, 0.0038, 0.001))
        p.box(NEEDLE, (x, y + 0.006, z), (0.0028, 0.011, 0.001))
        p.box(NEEDLE, (x, y + 0.007, z), (0.024, 0.0025, 0.001))
        p.disc(NEEDLE, (x, y, z + 0.0006), 0.005, n=12)
    else:
        pts = [
            (0.0, 0.021),
            (-0.002, 0.017),
            (-0.002, 0.007),
            (-0.019, 0.001),
            (-0.019, -0.002),
            (-0.002, 0.001),
            (-0.001, -0.012),
            (-0.008, -0.014),
            (-0.008, -0.016),
            (0.0, -0.015),
        ]
        pts += [(-a, b) for a, b in reversed(pts[1:-1])]
        # A silhouette is star shaped as viewed from the centre.
        for i, point in enumerate(pts):
            p.face(LUBBER, [q, add(q, (*point, 0.0)), add(q, (*pts[i - 1], 0.0))], Z)


def gauges(p):
    for idx, x, y, key in [
        (0, -0.361, 0.172, "indicated"),
        (-1, PILOT, 0.172, "attitude"),
        (1, -0.109, 0.172, "altitude"),
        (2, -0.361, 0.047, "turn"),
        (3, PILOT, 0.047, "compass"),
        (4, -0.109, 0.047, "vertical"),
        (5, 0.235, 0.172, "tach"),
        (6, 0.36, 0.172, "fuel_quantity"),
        (7, 0.235, 0.047, "bus"),
        (8, 0.36, 0.047, "flow"),
    ]:
        q = bezel(p, x, y, idx)
        p.disc(LENS, (x, y, GAUGE + 0.004), 0.0473, n=40)
        if idx == -1:
            p.disc(ATTITUDE, q, 0.0488, n=64, uv=lambda u, v: (0.5 + 0.498 * u, 0.5 - 0.25 * v))
            for a in (-60, -45, -30, -20, -10, 0, 10, 20, 30, 45, 60):
                theta = radians(a)
                d = (sin(theta), cos(theta), 0.0)
                t = (cos(theta), -sin(theta), 0.0)
                major = a % 30 == 0
                p.box(
                    NEEDLE,
                    add((x, y, GAUGE), mul(d, 0.044)),
                    (0.0019 if major else 0.0012, 0.007 if major else 0.004, 0.0004),
                    basis=(t, d, Z),
                )
            for sign in (-1, 1):
                p.box(TRIM, (x + sign * 0.022, y, GAUGE), (0.025, 0.005, 0.001), BLACK)
                p.box(LUBBER, (x + sign * 0.022, y, GAUGE + 0.0007), (0.024, 0.0025, 0.0006))
                p.box(LUBBER, (x + sign * 0.011, y - 0.002, GAUGE + 0.0007), (0.002, 0.006, 0.0006))
            p.disc(LUBBER, (x, y, GAUGE + 0.0007), 0.0025, n=12)
            bank = Part("bank_index", p, q)
            bank.face(
                LUBBER,
                [(x - 0.0035, y + 0.033, GAUGE), (x, y + 0.04, GAUGE), (x + 0.0035, y + 0.033, GAUGE)],
                Z,
            )
            continue
        card = Part(key, p, q) if idx == 3 else p
        card.disc(DIAL, q, 0.0488, n=64, uv=lambda u, v, idx=idx: item_uv(idx, u, v))
        if idx == 2:
            turn = Part("turn", p, q)
            mini_airplane(turn, x, y, GAUGE, True)
            b = (x, y - 0.0176, GAUGE)
            ball = Part("slip", p, b)
            ball.bead(METAL, b, (0.0037, 0.0037, 0.0016), "161819", 12, 6)
        elif idx == 3:
            mini_airplane(p, x, y, GAUGE, False)
            p.face(
                LUBBER,
                [(x - 0.004, y + 0.048, GAUGE), (x, y + 0.04, GAUGE), (x + 0.004, y + 0.048, GAUGE)],
                Z,
            )
        else:
            if idx == 1:
                indicator(p, "thousands", x, y, z=GAUGE - 0.0012, short=True)
            indicator(p, key, x, y)


def vent(p, x, y):
    p.revolve(
        TRIM, (x, y, FASCIA), Z, [(0.0, 0.032), (0.015, 0.031), (0.019, 0.028), (0.02, 0.024)], SEAL, 20
    )
    p.disc(MATTE, (x, y, FASCIA + 0.0204), 0.0235, BLACK, n=24)
    for i in range(-2, 3):
        p.box(TRIM, (x, y + 0.007 * i, FASCIA + 0.021), (0.041 - 0.002 * i * i, 0.003, 0.004), SLATE)


def knob(p, x, y, z, r, depth, c=BLACK):
    q = (x, y, z)
    p.revolve(TRIM, q, Z, [(0.0, r * 0.81), (depth * 0.14, r), (depth * 0.82, r), (depth, r * 0.82)], c, 18)
    p.disc(METAL, (x, y, z + depth + 0.0001), r * 0.69, "51565b", n=16)
    p.box(MATTE, (x, y + r * 0.44, z + depth + 0.0003), (0.0018, r * 0.7, 0.0004), BONE)
    for i in range(10):
        a = tau * i / 10
        p.rod(
            TRIM,
            (x + 0.975 * r * cos(a), y + 0.975 * r * sin(a), z + depth * 0.21),
            (x + 0.975 * r * cos(a), y + 0.975 * r * sin(a), z + depth * 0.83),
            0.00064,
            SLATE,
            5,
        )


def rack(p):
    # A single viewport feeds these three independent glass screens.
    p.box(TRIM, (STACK, 0.098, FASCIA + 0.004), (0.211, 0.271, 0.019), BLACK, 0.007, steps=1)
    for i, (y, h) in enumerate([(0.162, 0.135), (0.06, 0.065), (-0.004, 0.054)]):
        p.box(TRIM, (STACK, y, FASCIA + 0.016), (0.206, h, 0.013), GRAPHITE, 0.004, steps=1)
        for s in (-1, 1):
            screw(p, STACK + s * 0.097, y + h / 2 - 0.006, FASCIA + 0.023)
    for y, h, v0, v1 in [(0.161, 0.108, 0.0, 0.6), (0.060, 0.043, 0.60, 0.844), (-0.004, 0.028, 0.844, 1.0)]:
        p.box(MATTE, (STACK, y, GAUGE + 0.0014), (0.155, h + 0.006, 0.0055), BLACK, 0.002, steps=1)
        p.plate(SCREENS, (STACK, y, GAUGE + 0.0045), 0.148, h, (0.0, v0, 1.0, v1))
    for s in (-1, 1):
        x = STACK + s * 0.089
        for i in range(5):
            p.box(TRIM, (x, 0.204 - 0.016 * i, GAUGE + 0.003), (0.012, 0.009, 0.007), SEAL, 0.002, steps=1)
            p.box(MATTE, (x, 0.204 - 0.016 * i, GAUGE + 0.007), (0.006, 0.001, 0.0005), PEARL)
        for y in (0.113, 0.054):
            knob(p, x, y, GAUGE, 0.010, 0.012)
        p.disc(NEEDLE, (x, -0.004, GAUGE + 0.001), 0.003, n=10)
    engraved(p, STACK, 0.222, GAUGE + 0.001, 0.053, 0.011, (670, 0, 570, 130))
    for y in (0.095, 0.026):
        p.box(TRIM, (STACK, y, GAUGE), (0.201, 0.002, 0.003), BLACK)
    for i in range(7):
        p.box(
            TRIM,
            (STACK + (i - 3) * 0.019, 0.100, GAUGE + 0.001),
            (0.015, 0.006, 0.006),
            BLACK,
            0.001,
            steps=1,
        )


def controls(p):
    for i, label in enumerate(["bat", "alt", "avionics", "nav", "taxi", "heat", "pump"]):
        x = -0.435 + 0.035 * i
        y = -0.127
        q = (x, y, GAUGE)
        p.box(MATTE, q, (0.032, 0.044, 0.012), BLACK, 0.003, steps=1)
        key = Part("switch_" + label, p, add(q, (0.0, 0.0, 0.008)))
        key.box(
            TRIM, add(q, (0.0, 0.0, 0.008)), (0.028, 0.038, 0.015), RED if i < 2 else PEARL, 0.004, steps=1
        )
        key.box(TRIM, add(q, (0.0, 0.011, 0.016)), (0.018, 0.002, 0.001), SLATE)
        engraved(p, x, y + 0.037, GAUGE, 0.031, 0.021, (188 * i, 148, 188, 125))
    for i in range(6):
        x = -0.444 + i * 0.035
        p.rod(TRIM, (x, -0.181, FASCIA), (x, -0.181, GAUGE + 0.004), 0.010, BLACK, 10)
        p.disc(MATTE, (x, -0.181, GAUGE + 0.005), 0.006, STEEL, n=10)
    # Twin push-pull controls with different shapes and colours.
    for i, name in enumerate(("throttle", "mixture")):
        x = -0.019 + 0.086 * i
        y = -0.113
        q = (x, y, GAUGE)
        engraved(p, x, y + 0.05, GAUGE, 0.069, 0.022, (330 * i, 285, 330, 102))
        p.rod(TRIM, (x, y, FASCIA), q, 0.032, SEAL, 24)
        p.rod(METAL, q, (x, y, GAUGE + 0.012), 0.024, STEEL, 20)
        k = Part(name, p, q)
        k.rod(METAL, (x, y, GAUGE - 0.079), (x, y, GAUGE + 0.038), 0.009, CHROME, 12)
        k.revolve(
            TRIM,
            q,
            Z,
            [(0.025, 0.018), (0.03, 0.023), (0.049, 0.025), (0.054, 0.022)],
            BLACK if not i else RED,
            20,
        )
        if i:
            for a in range(9):
                b = tau * a / 9.0
                k.rod(
                    TRIM,
                    (x + 0.023 * cos(b), y + 0.023 * sin(b), GAUGE + 0.032),
                    (x + 0.023 * cos(b), y + 0.023 * sin(b), GAUGE + 0.049),
                    0.004,
                    RED,
                    6,
                )
            k.rod(METAL, (x, y, GAUGE + 0.054), (x, y, GAUGE + 0.061), 0.009, ALU, 16)
        else:
            k.disc(TRIM, (x, y, GAUGE + 0.0545), 0.015, "33373b", n=20)
    x = 0.149
    engraved(p, x, -0.063, GAUGE, 0.067, 0.022, (660, 285, 330, 102))
    engraved(p, x - 0.014, -0.129, GAUGE, 0.021, 0.094, (1560, 415, 211, 430))
    p.box(TRIM, (x + 0.008, -0.129, FASCIA + 0.014), (0.015, 0.093, 0.024), BLACK, 0.006, steps=1)
    lever = Part("flaps", p, (x + 0.008, -0.094, GAUGE))
    lever.rod(METAL, (x + 0.008, -0.094, GAUGE), (x + 0.008, -0.094, GAUGE + 0.031), 0.005, ALU, 10)
    lever.box(TRIM, (x + 0.008, -0.094, GAUGE + 0.033), (0.037, 0.011, 0.029), BONE, 0.005)
    # Magneto key and dimmer.
    engraved(p, -0.142, -0.073, GAUGE, 0.068, 0.023, (990, 285, 330, 102))
    p.rod(METAL, (-0.142, -0.123, FASCIA), (-0.142, -0.123, GAUGE), 0.026, STEEL, 24)
    key = Part("ignition", p, (-0.142, -0.123, GAUGE))
    key.box(TRIM, (-0.142, -0.116, GAUGE + 0.019), (0.018, 0.035, 0.022), BLACK, 0.004, steps=1)
    for i in range(6):
        a = radians(-100.0 + i * 40.0)
        p.disc(MATTE, (-0.142 + 0.03 * sin(a), -0.123 + 0.03 * cos(a), GAUGE + 0.001), 0.002, PEARL, n=8)
    knob(p, -0.074, -0.120, GAUGE, 0.019, 0.026)


def dashboard(cabin):
    p = Part("panel", cabin)
    p.box(TRIM, (0.0, 0.006, -0.811), (1.02, 0.434, 0.237), GRAPHITE, 0.066, steps=3)
    p.box(TRIM, (0.0, 0.015, FASCIA - 0.017), (0.986, 0.464, 0.043), GRAPHITE, 0.02, steps=3)
    for x, w in [(-0.237, 0.397), (0.297, 0.26)]:
        p.box(TRIM, (x, 0.111, FASCIA - 0.008), (w, 0.267, 0.018), SLATE, 0.008, steps=2)
    for s in (-1, 1):
        vent(p, s * 0.464, 0.137)
        for i in range(3):
            knob(p, s * 0.451, 0.062 - i * 0.035, FASCIA, 0.012, 0.021)
    # Raised anti-glare brow with a stitched edge, curved into the side rails.
    rim = []
    for i in range(33):
        x = (i - 16) / 16.0
        rim.append((x * 0.515, 0.256 - 0.056 * x**12, -0.653 - 0.072 * x**8))
    grid = []
    for j in range(10):
        t = j / 9.0
        row = []
        for a in rim:
            # Invert the rounded cross-section to meet the windscreen seal.
            u = 2 / pi * asin(abs(a[0] / 0.515) ** (1 / 0.73))
            q = add(canopy(-1 if a[0] < 0.0 else 1, u, 0.0, False), (0.0, 0.003, 0.001))
            row.append(mix(a, q, t))
        grid.append(row)
    p.patch(MATTE, grid, Y, "282d2e")
    p.tube(SOFT_TOUCH, rim, 0.013, "22272a", 12)
    p.tube(TRIM, [add(a, (0.0, -0.004, 0.0122)) for a in rim], 0.0012, "827f73", 5)
    for s in (-1, 1):
        edge = [row[0 if s < 0 else -1] for row in grid]
        p.tube(TRIM, edge, 0.023, GRAPHITE, 10)
        p.patch(TRIM, [edge, [(x, y - 0.267, z) for x, y, z in edge]], mul(X, s), GRAPHITE)
    for i in range(96):
        x = -0.43 + i * 0.009
        z = -0.6408 - 0.072 * (x / 0.515) ** 8
        p.rod(SOFT_TOUCH, (x, 0.261, z), (x + 0.0045, 0.261, z), 0.0007, "a0927d", 5)
    # Card compass on a low bracket, clear of the pilot's approach sightline.
    x = 0.204
    p.box(TRIM, (x, 0.268, -0.764), (0.143, 0.017, 0.095), BLACK, 0.007, steps=2)
    p.rod(METAL, (x, 0.272, -0.763), (x, 0.288, -0.763), 0.041, "555954", 20)
    p.box(SOFT_TOUCH, (x, 0.319, -0.767), (0.127, 0.085, 0.113), ABS, 0.02, steps=3)
    p.box(TRIM, (x, 0.323, -0.712), (0.113, 0.065, 0.022), GRAPHITE, 0.009, steps=2)
    p.box(MATTE, (x, 0.320, -0.699), (0.099, 0.045, 0.011), BLACK, 0.005, steps=1)
    p.plate(TAPE, (x, 0.321, -0.6931), 0.092, 0.035, (-0.088, 0.0, 0.088, 1.0))
    p.box(TRIM, (x, 0.318, -0.6925), (0.0018, 0.038, 0.0008), "e6a051")
    p.face(LUBBER, [(x - 0.005, 0.340, -0.692), (x + 0.005, 0.340, -0.692), (x, 0.334, -0.692)], Z)
    for s in (-1, 1):
        screw(p, x + s * 0.047, 0.346, -0.700, 0.0028)
        screw(p, x + s * 0.047, 0.299, -0.700, 0.0028)
    gauges(p)
    rack(p)
    controls(p)
    # Glove box, placards and column holes.
    p.box(TRIM, (0.329, -0.112, FASCIA + 0.008), (0.256, 0.146, 0.014), SEAL, 0.006, steps=1)
    p.box(TRIM, (0.329, -0.112, FASCIA + 0.015), (0.247, 0.137, 0.011), PANEL, 0.005, steps=1)
    engraved(p, 0.352, -0.113, GAUGE, 0.165, 0.083, (0, 413, 1072, 570))
    p.rod(METAL, (0.231, -0.116, FASCIA), (0.231, -0.116, GAUGE + 0.012), 0.012, STEEL)
    for x in (-0.235, 0.235):
        p.rod(TRIM, (x, -0.056, FASCIA), (x, -0.056, GAUGE), 0.028, BLACK, 24)
    engraved(p, -0.368, -0.055, GAUGE, 0.106, 0.025, (0, 0, 611, 147))
    return p
