# SPDX-License-Identifier: GPL-3.0-only
"""Cabin, cowling, tapered tail cone and glazing with individual weather seals."""

from itertools import pairwise
from math import cos, pi, sin

from finish import (
    ALU,
    BLACK,
    BONE,
    CHROME,
    ENAMEL,
    GLASS,
    MATTE,
    METAL,
    PEARL,
    SEAL,
    SHELL,
    SOFT,
    STEEL,
    TEAL,
    TRIM,
    side_uv,
)
from mesh import Part, X, Y, Z, add, mix, mul

# Longitudinal frames: station, half beam, lower skin, belt line, crown.
SECTIONS = [
    (-2.228, 0.359, -0.189, -0.021, 0.134),
    (-2.220, 0.384, -0.222, -0.014, 0.138),
    (-2.190, 0.408, -0.256, -0.003, 0.143),
    (-2.110, 0.433, -0.300, 0.010, 0.151),
    (-1.960, 0.452, -0.338, 0.038, 0.179),
    (-1.730, 0.467, -0.368, 0.062, 0.211),
    (-1.540, 0.483, -0.395, 0.085, 0.237),
    (-1.358, 0.496, -0.434, 0.096, 0.254),
    (-1.212, 0.511, -0.475, 0.104, 0.259),
    (-1.112, 0.521, -0.5, 0.108, 0.263),
    (-0.900, 0.541, -0.531, 0.113, 0.269),
    (-0.680, 0.557, -0.559, 0.113, 0.27),
    (-0.390, 0.568, -0.574, 0.113, 0.27),
    (-0.100, 0.572, -0.58, 0.113, 0.27),
    (0.200, 0.572, -0.579, 0.113, 0.27),
    (0.485, 0.566, -0.571, 0.113, 0.27),
    (0.770, 0.551, -0.546, 0.113, 0.29),
    (1.035, 0.532, -0.508, 0.114, 0.30),
    (1.285, 0.509, -0.461, 0.117, 0.31),
    (1.55, 0.474, -0.415, 0.122, 0.32),
    (1.848, 0.434, -0.363, 0.127, 0.35),
    (2.06, 0.402, -0.325, 0.130, 0.364),
    (2.47, 0.348, -0.262, 0.135, 0.357),
    (2.94, 0.295, -0.181, 0.144, 0.344),
    (3.39, 0.253, -0.112, 0.156, 0.339),
    (3.94, 0.209, -0.041, 0.168, 0.327),
    (4.38, 0.177, 0.013, 0.182, 0.316),
    (4.93, 0.143, 0.078, 0.197, 0.299),
    (5.29, 0.127, 0.132, 0.207, 0.291),
    (5.67, 0.102, 0.166, 0.219, 0.281),
    (5.86, 0.068, 0.183, 0.227, 0.267),
    (5.966, 0.022, 0.211, 0.229, 0.245),
    (5.98, 0.003, 0.225, 0.23, 0.234),
]
FIREWALL = -1.112
TAIL_JOIN = 2.94
FRONT = -2.228
AFT = 5.98


def frames(z):
    for a, b in pairwise(SECTIONS):
        if z <= b[0]:
            t = (z - a[0]) / (b[0] - a[0])
            return [a[i] + (b[i] - a[i]) * t for i in range(1, 5)]
    return SECTIONS[-1][1:]


def beam(z):
    return frames(z)[0]


def station(s, z, t, offset=0.0):
    """t ranges from -1 on the keel to 0 on the belt and +1 on the crown."""
    w, lo, mid, hi = frames(z)
    # Rounded square engine, parallel side walls and an oval tail section.
    k = 0.62 + 0.34 * min(1.0, max(0.0, (z - 1.0) / 1.9))
    if t > 0 and z < 0:
        k = 0.73 + 0.402 * min(1.0, max(0.0, (-z - 1.393) / 0.66))
    return (
        s * (w + offset) * cos(t * pi / 2) ** k,
        mid + ((hi + offset if t >= 0 else lo - offset) - mid) * sin(abs(t) * pi / 2) ** k,
        z,
    )


def stations(z0, z1):
    return [z0] + [q[0] for q in SECTIONS if z0 < q[0] < z1] + [z1]


def paint(p, s, grid, target):
    p.patch(SHELL, grid, target, uv=lambda j, i, v: side_uv(s, v))


def outline(s, z, n=16):
    return [station(s, z, i / n) for i in range(-n, n + 1)]


def loft(p, z0, z1, top=True):
    zz = stations(z0, z1)
    for s in (-1, 1):
        grid = [[station(s, z, t / 16) for t in range(-16, 17 if top else 1)] for z in zz]
        paint(p, s, grid, lambda j, i, v: (v[0], v[1] - frames(v[2])[2], 0.0))


def close_section(p, z, forward, c):
    pts = outline(1, z) + outline(-1, z)[::-1]
    p.face(TRIM, pts, mul(Z, -1 if forward else 1), c)


def canopy(s, t, v, rear):
    """Continuous wraparound windscreen and aft luggage window.

    t goes from the centreline to a pillar. v goes from belt to roof.
    """
    z0 = 1.848 if rear else FIREWALL
    dz = -0.462 if rear else 0.212
    z1 = 0.831 if rear else -0.555
    edge = 1.026 if rear else -0.446
    z = z0 + dz * t * t
    base = station(s, z, 1 - t)
    # At the rear, the glass starts a little higher toward the shoulder.
    base = (base[0], base[1] + (0.037 * (1 - t) if rear else 0.0), base[2])
    top = (s * t * (0.456 if rear else 0.48), 0.727 - 0.070 * t * t, z1 + (edge - z1) * t * t)
    x, y, z = mix(base, top, v)
    return (
        x + s * t * 0.0135 * sin(pi * v),
        y + (0.015 if rear else 0.006) * sin(pi * v),
        z + (0.079 if rear else -0.045) * (1.0 - t * t) * sin(pi * v),
    )


def wall(s, u, t):
    """Cabin sides: u follows the upper and lower window rails, t the height."""
    a = canopy(s, 1.0, t, False)
    b = canopy(s, 1.0, t, True)
    z = (1 - u) * a[2] + u * b[2]
    lo = frames(z)[2]
    x0 = beam(z)
    x1 = 0.480 - 0.024 * u + 0.037 * sin(pi * u)
    return s * ((1 - t) * x0 + t * x1 + 0.0135 * sin(pi * t)), lo * (1 - t) + t * 0.657, z


def glazing(root):
    glass = Part("Windows", root)
    for s in (-1, 1):
        for rear in (False, True):
            sides = 24
            grid = [[canopy(s, i / sides, j / 8, rear) for i in range(sides + 1)] for j in range(9)]
            glass.patch(
                GLASS,
                grid,
                lambda j, i, p, s=s, sides=sides, rear=rear: (s * i / sides, 0.5, 1 if rear else -1),
            )
            # Fill the small strip of compound curvature below the windshield.
            z0 = 1.848 if rear else FIREWALL
            base = [station(s, z0, 1 - i / sides) for i in range(sides + 1)]
            paint(root, s, [[mix(a, b, j / 5) for a, b in zip(base, grid[0])] for j in range(6)], Y)
            for row in (grid[0], grid[-1]):
                root.tube(TRIM, row, 0.017, SEAL, 10)
                root.tube(
                    ENAMEL, [add(p, (0.0, 0.004, 0.011 if rear else -0.011)) for p in row], 0.0125, PEARL, 10
                )
            rail = [row[-1] for row in grid]
            root.tube(TRIM, rail, 0.040, SEAL, 12)
            root.tube(
                ENAMEL, [add(p, (s * 0.014, 0.0, 0.013 if rear else -0.013)) for p in rail], 0.035, PEARL, 12
            )
            root.tube(
                TRIM, [add(p, (-s * 0.023, 0.0, -0.014 if rear else 0.014)) for p in rail], 0.029, SOFT, 10
            )
        for u0, u1, m, c in [
            (0.0, 0.527, GLASS, "ffffff"),
            (0.527, 0.576, ENAMEL, BONE),
            (0.576, 0.938, GLASS, "ffffff"),
            (0.938, 1.0, ENAMEL, BONE),
        ]:
            grid = [[wall(s, u0 + (u1 - u0) * i / 12, j / 8) for i in range(13)] for j in range(9)]
            (glass if m == GLASS else root).patch(m, grid, mul(X, s), c)
            for row in (grid[0], grid[-1]):
                root.tube(TRIM, row, 0.021, SEAL)
                root.tube(
                    ENAMEL,
                    [add(q, (s * 0.015, -0.012 if row is grid[0] else 0.012, 0)) for q in row],
                    0.017,
                    BONE,
                )
            for index in (0, -1):
                root.tube(TRIM, [row[index] for row in grid], 0.016, SEAL)
        for u in (0.552, 0.965):
            path = [wall(s, u, t / 8) for t in range(9)]
            root.tube(ENAMEL, [add(q, (s * 0.006, 0.0, 0.0)) for q in path], 0.036, BONE, 12)
            root.tube(TRIM, [add(q, (-s * 0.024, 0.0, 0.0)) for q in path], 0.033, SOFT, 12)
        # Door shut line follows the lower skin at a constant parametric offset.
        front = wall(s, 0.015, 0.0)[2]
        rear = wall(s, 0.543, 0.0)[2]
        path = [station(s, front, -0.514 * i / 14, 0.002) for i in range(14)]
        path += [station(s, front + (rear - front) * i / 24, -0.514, 0.002) for i in range(25)]
        path += [station(s, rear, -0.514 * i / 14, 0.002) for i in range(13, -1, -1)]
        root.tube(TRIM, path, 0.0035, SEAL, 6)
        for z in (front, rear):
            root.rod(
                METAL, (s * (beam(z) + 0.004), 0.042, z), (s * (beam(z) + 0.005), 0.093, z), 0.008, ALU, 8
            )
        # Chrome latch in a painted escutcheon.
        z = rear - 0.175
        w = beam(z)
        root.bead(METAL, (s * w, 0.024, z), (0.014, 0.029, 0.071), STEEL)
        root.rod(
            METAL,
            (s * (w + 0.013), 0.024, z - 0.053),
            (s * (w + 0.031), 0.024, z + 0.072),
            0.011,
            CHROME,
            10,
            0.007,
        )
        root.rod(TRIM, (s * w, -0.037, z + 0.043), (s * (w + 0.007), -0.037, z + 0.043), 0.011, BLACK)
        # Interior sill mouldings and fabric door liners.
        edge = [add(wall(s, i / 20, 0.0), (-s * 0.037, -0.008, 0.0)) for i in range(21)]
        root.tube(TRIM, edge, 0.044, SOFT, 12)
        inside = [[station(s, z, -j / 18, -0.019) for z in stations(FIREWALL, 1.849)] for j in range(19)]
        root.patch(MATTE, inside, mul(X, -s), "82796e")
        inner = [
            [station(s, z, -0.046 - j * 0.035, -0.071) for z in stations(-0.82, 0.353)] for j in range(14)
        ]
        root.patch(MATTE, inner, mul(X, -s), "806b54")
        root.tube(TRIM, inner[0], 0.012, "504136", 7)
        root.tube(TRIM, inner[8], 0.007, "504136", 7)
        root.box(TRIM, (s * 0.500, -0.121, -0.149), (0.073, 0.066, 0.51), PANEL_GREY, 0.022)
        root.rod(METAL, (s * 0.455, -0.08, -0.09), (s * 0.455, -0.069, 0.013), 0.009, STEEL)
        root.tube(
            TRIM, [add(wall(s, i / 20, 1.0), (-s * 0.009, 0.008, 0.0)) for i in range(21)], 0.044, SOFT, 10
        )
    # Roof bridge between the two main wing panels.
    grid = []
    for j in range(9):
        row = []
        for i in range(-24, 25):
            s = -1 if i < 0 else 1
            t = abs(i / 24)
            p = mix(canopy(s, t, 1.0, False), canopy(s, t, 1.0, True), j / 8)
            row.append(add(p, (s * 0.037 * t * sin(j * pi / 8), 0.023 * sin(j * pi / 8), 0.0)))
        grid.append(row)
    root.patch(ENAMEL, grid, Y, BONE)
    root.patch(MATTE, [[add(v, (0.0, -0.024, 0.0)) for v in row] for row in grid], mul(Y, -1), "8f8b82")


PANEL_GREY = "393b3b"


def intake(p, s):
    # Sculpted, chamfered cooling intakes. The front frame overhangs a dark,
    # recessed radiator with individual horizontal fins.
    o = (s * 0.220, 0.006, FRONT - 0.006)
    a = [
        (-0.104, -0.041),
        (-0.06, -0.052),
        (0.043, -0.054),
        (0.091, -0.043),
        (0.106, -0.021),
        (0.102, 0.012),
        (0.079, 0.038),
        (0.033, 0.05),
        (-0.062, 0.049),
        (-0.096, 0.035),
        (-0.107, 0.008),
    ]

    def ring(z, k):
        return [add(o, (s * x * k * 0.865, (y - 0.133 * x) * k * 0.876, z)) for x, y in a]

    p.patch(
        ENAMEL,
        [ring(0.013, 1.22), ring(-0.006, 1.145), ring(-0.011, 1.04), ring(-0.006, 0.995)],
        mul(Z, -1),
        BONE,
        wrap=True,
    )
    p.face(MATTE, ring(0.001, 1.06), mul(Z, -1), "0a1013")
    for i in range(4):
        p.box(TRIM, add(o, (0.0, 0.022 - 0.015 * i, -0.003)), (0.142, 0.003, 0.003), "434949")
    p.rod(METAL, add(o, (s * 0.026, -0.041, -0.003)), add(o, (s * 0.026, 0.036, -0.003)), 0.003, STEEL, 6)


def cowling():
    p = Part("engine", origin=(0.0, -0.024, -1.66))
    loft(p, FRONT, FIREWALL)
    close_section(p, FRONT, True, BONE)
    close_section(p, FIREWALL, False, SOFT)
    for s in (-1, 1):
        intake(p, s)
        p.tube(TRIM, [station(s, z, 0.019, 0.002) for z in stations(FRONT, FIREWALL)], 0.0024, SEAL, 6)
        p.tube(TRIM, outline(s, FIREWALL), 0.004, BLACK)
        p.tube(TRIM, outline(s, -2.115), 0.002, "afa99e")
        for i in range(6):
            z = -1.22 - i * 0.164
            for t in (-0.052, 0.048):
                b = station(s, z, t, 0.001)
                p.rod(METAL, b, add(b, (s * 0.005, 0.0, 0.0)), 0.006, STEEL, 7)
        # Fasteners and exhaust pipes with visible dark bores.
        for t in (-0.72, -0.45, -0.18, 0.165, 0.32, 0.62, 0.82):
            b = station(s, -1.154, t, 0.002)
            p.bead(METAL, b, (0.006, 0.006, 0.006), STEEL, 7, 4)
        a = (s * 0.238, -0.328, -1.44)
        b = (s * 0.248, -0.532, -1.359)
        p.rod(METAL, a, b, 0.041, "7a6a5a", 16, 0.036)
        p.rod(MATTE, b, add(b, (0.0, -0.004, 0.002)), 0.031, "0f1212", 16)
        # Lower cowl auxiliary intake.
        p.bead(TRIM, (s * 0.143, -0.127, FRONT - 0.003), (0.075, 0.025, 0.01), BLACK, 18, 6)
    p.rod(METAL, (0.0, 0.0, -2.207), (0.0, 0.0, -2.307), 0.079, STEEL, 32)
    # Dark anti-glare panel, curved tightly over the bonnet.
    for s in (-1, 1):
        zz = stations(-2.077, FIREWALL)
        grid = [
            [station(s, z, 1 - i * 0.031 * (0.45 + 0.55 * (z + 2.077) / 0.965), 0.004) for i in range(11)]
            for z in zz
        ]
        p.patch(TRIM, grid, Y, "233639")


def body():
    root = Part("fuselage")
    loft(root, FIREWALL, 1.848, False)
    loft(root, 1.848, TAIL_JOIN)
    close_section(root, FIREWALL, True, STEEL)
    close_section(root, TAIL_JOIN, False, SOFT)
    glazing(root)
    cowling()
    # Blade antennas, VHF whip, tie-down ring.
    for z, h in [(1.93, 0.32), (2.46, 0.22)]:
        b = frames(z)[3]
        root.bead(ENAMEL, (0.0, b, z), (0.048, 0.024, 0.103), PEARL)
        root.rod(ENAMEL, (0.0, b, z), (0.0, b + h, z + 0.113), 0.013, PEARL, 10, 0.004)
    root.bead(ENAMEL, (0.0, 0.78, 0.671), (0.119, 0.046, 0.151), PEARL)
    for s in (-1, 1):
        root.rod(METAL, (s * 0.033, -0.427, 1.354), (s * 0.059, -0.693, 1.464), 0.006, STEEL, 8, 0.002)
        # Step and its bracket.
        root.rod(METAL, (s * 0.44, -0.365, -0.473), (s * 0.7, -0.594, -0.423), 0.024, ALU, 10)
        root.box(TRIM, (s * 0.746, -0.581, -0.426), (0.228, 0.034, 0.183), TEAL, 0.013)
        for i in range(4):
            root.box(MATTE, (s * 0.746, -0.562, -0.48 + 0.036 * i), (0.207, 0.007, 0.017), BLACK)
    tail = Part("tail", origin=(0.0, 0.28, 5.04))
    loft(tail, TAIL_JOIN, AFT)
    close_section(tail, TAIL_JOIN, True, SOFT)
    tail.rod(METAL, (0.0, 0.168, 5.38), (0.0, 0.069, 5.415), 0.012, STEEL)
    return root, tail
