# SPDX-License-Identifier: GPL-3.0-only
"""Cambered main wing and symmetric tail surfaces with separate controls."""

from math import cos, pi, sin, sqrt

from finish import (
    AERO,
    ALU,
    BEACON,
    BLACK,
    BONE,
    COPPER,
    DARK,
    ENAMEL,
    FLASH,
    GREEN_NAV,
    LAMP,
    METAL,
    PEARL,
    RED_NAV,
    SEAL,
    SHELL,
    STEEL,
    TEAL,
    TRIM,
    side_uv,
    wing_uv,
)
from mesh import Part, X, Y, Z, add, cross, mix, mul, norm, sub


def thickness(t):
    """NACA 4-digit thickness polynomial, retaining a finite trailing edge."""
    return 0.2969 * sqrt(t) - 0.126 * t - 0.3516 * t * t + 0.2843 * t**3 - 0.1015 * t**4


def camber(t):
    return 0.125 * (0.8 * t - t * t) if t < 0.4 else (0.2 + 0.8 * t - t * t) / 18.0


def wing_section(x):
    k = min(1.0, max(0.0, (x - 2.37) / 2.94))
    lead = -0.633 + 0.158 * k
    trail = 0.971 - 0.220 * k
    tip = max(0.0, (x - 5.305) / 0.196)
    f = 1.0 - 0.95 * tip**3
    lead += 0.274 * (1.0 - f)
    trail -= 0.242 * (1.0 - f)
    return lead, trail - lead, 0.778 + 0.029 * (x - 0.46), f


def main_point(s, x, t, k):
    lead, chord, h, f = wing_section(x)
    y = h + chord * (
        camber(t) + (k * 0.60 * thickness(t)) * f + (0.4 - t) * (0.027 - 0.021 * (x - 0.46) / 5.04)
    )
    return s * x, y, lead + chord * t


def stabilizer(s, x, t, k):
    a = (x - 0.046) / 1.685
    tip = min(1.0, max(0.0, (x - 1.592) / 0.137)) ** 3
    lead = 4.484 + 0.29 * a + 0.155 * tip
    chord = 1.212 - 0.364 * a - 0.287 * tip
    return (s * x, 0.23 + k * chord * 0.488 * thickness(t) * (1.0 - 0.94 * tip), lead + chord * t)


def fin(s, y, t, k):
    # Dorsal fillet blends into the top of the tail cone. Hinge sweeps aft.
    a = max(0.0, min(1.0, (y - 0.29) / 1.14))
    fillet = 0.558 * max(0.0, (0.683 - y) / 0.415) ** 3
    tip = min(1.0, max(0.0, (y - 1.347) / 0.086)) ** 3
    lead = 4.372 + 0.727 * a - fillet + 0.100 * tip
    trail = 5.949 - 0.234 * a - 0.05 * tip
    return (k * (trail - lead) * 0.472 * thickness(t) * (1.0 - 0.7 * tip), y, lead + (trail - lead) * t)


def panel(part, s, section, span, start, end, steps=14):
    """Close all faces of a foil segment, including the visible cut at the hinge."""
    u = [0.5 - 0.5 * cos(pi * i / steps) for i in range(steps + 1)]
    vert = section == fin
    normal = X if vert else Y
    rows = []
    for k in (-1, 1):
        grid = []
        for d in span:
            t0 = start(d) if callable(start) else start
            t1 = end(d) if callable(end) else end
            grid.append([section(s, d, t0 + (t1 - t0) * t, k) for t in u])
        rows.append(grid)
        if section == main_point:
            part.patch(AERO, grid, mul(normal, k), uv=lambda j, i, p, k=k: wing_uv(p, k < 0))
        elif vert:
            part.patch(SHELL, grid, mul(normal, k), uv=lambda j, i, p, k=k: side_uv(k, p))
        else:

            def paint(j, i, p):
                if abs(p[0]) > 1.676:
                    return COPPER
                if abs(p[0]) > 1.562:
                    return TEAL
                return BONE

            part.patch(ENAMEL, grid, mul(normal, k), paint)
    # A narrow seam shadows adjacent control surfaces, capped in a darker finish.
    for idx in (0, -1):
        if not idx and start == 0.0:
            continue
        edge = [[line[idx] for line in grid] for grid in rows]
        part.patch(TRIM, edge, mul(Z, -1 if idx == 0 else 1), SEAL if end != 1.0 or idx == 0 else PEARL)
    for j in (0, -1):
        part.patch(
            TRIM,
            [grid[j] for grid in rows],
            mul(Y if vert else X, (-1 if j == 0 else 1) * s),
            PEARL if j == -1 else TEAL,
        )


def wing_center(cabin):
    # The wing carry-through forms the cabin ceiling. The lower skin blends
    # into the upholstered window rails before reaching the root rib.
    for s in (-1, 1):
        panel(cabin, s, main_point, [0.0, 0.212, 0.376, 0.412], 0.0, 1.0, 28)
        for x in (0.393, 0.425):
            path = [main_point(s, x, i / 28, 1) for i in range(1, 29)]
            cabin.tube(TRIM, path, 0.002, "878b82", 6)
        rail0 = [(s * 0.507, 0.655, -0.435 + 1.383 * t / 12.0) for t in range(13)]
        rail1 = [main_point(s, 0.525, 0.12 + 0.845 * t / 12.0, -1) for t in range(13)]
        cabin.patch(ENAMEL, [rail0, rail1], (s * 0.7, -0.7, 0.0), BONE)
        cabin.tube(ENAMEL, rail0, 0.023, BONE, 8)


def wing(s, key):
    w = Part("wing_" + key, origin=(s * 2.91, 0.853, 0.084))
    ss = [
        0.412,
        0.556,
        0.666,
        1.02,
        1.45,
        1.85,
        2.184,
        2.37,
        2.59,
        2.79,
        3.036,
        3.3,
        3.62,
        4.04,
        4.42,
        4.81,
        5.128,
        5.301,
    ]
    panel(w, s, main_point, ss, 0.0, 0.739, 24)
    panel(w, s, main_point, ss[:3], 0.739, 1.0, 8)
    panel(w, s, main_point, [5.301, 5.34, 5.38, 5.42, 5.45, 5.47, 5.485, 5.495], 0.0, 1.0, 25)
    # Control origins correspond to points on the swept, inclined hinge line.
    for name, span in (
        ("flap", [0.673, 1.02, 1.45, 1.85, 2.184, 2.37, 2.59, 2.79, 3.029]),
        ("aileron", [3.043, 3.30, 3.62, 4.04, 4.42, 4.81, 5.128, 5.294]),
    ):
        pivot = main_point(s, span[0], 0.742, 0.0)
        part = Part(name + "_" + key, w, pivot)
        panel(part, s, main_point, span, 0.745, 1.0, 10)
        for i in (0, len(span) // 2, -1):
            x = span[i] + (0.063 if i == 0 else -0.063 if i == -1 else 0.0)
            p = main_point(s, x, 0.728, -1)
            w.bead(ENAMEL, add(p, (0.0, 0.003, 0.0)), (0.026, 0.02, 0.065), PEARL, 10, 5)
            w.rod(METAL, add(p, (0.0, -0.004, -0.03)), add(p, (0.0, -0.017, 0.05)), 0.007, STEEL, 8)
        for i in range(1, int((span[-1] - span[0]) / 0.107)):
            x = span[0] + i * 0.107
            # Flutings pressed into the aluminium trailing-edge skin.
            path = [main_point(s, x, 0.761 + j * 0.036, 1) for j in range(7)]
            part.tube(ENAMEL, path, 0.0033, PEARL, 5)
    # Airfoil-shaped lift strut. The chord axis is approximately fore and aft.
    base = (s * 0.526, -0.35, -0.523)
    tip = main_point(s, 3.32, 0.27, -1)
    up = norm(sub(tip, base))
    side = norm(cross(up, Z))
    fore = norm(cross(side, up))
    grid = []
    for frac, wid in ((0.0, 1.33), (0.056, 1.0), (0.42, 0.98), (0.95, 0.84), (1.0, 1.04)):
        row = []
        for i in range(20):
            t = i * pi / 10.0
            row.append(
                add(
                    mix(base, tip, frac),
                    add(
                        mul(side, 0.020 * wid * cos(t) * (1.0 - 0.22 * sin(t))),
                        mul(fore, 0.079 * wid * sin(t)),
                    ),
                )
            )
        grid.append(row)
    w.patch(
        ENAMEL,
        grid,
        lambda j, i, p: add(mul(side, cos(i * pi / 10)), mul(fore, sin(i * pi / 10))),
        BONE,
        wrap=True,
    )
    for pos, radii in ((base, (0.093, 0.066, 0.124)), (tip, (0.104, 0.069, 0.135))):
        w.bead(ENAMEL, pos, radii, PEARL, 16, 8)
    # Filler caps, retaining rings, inspection port.
    for x0, t, r in ((1.357, 0.273, 0.069), (0.903, 0.363, 0.041)):
        pos = main_point(s, x0, t, 1)
        w.rod(METAL, add(pos, (0.0, -0.005, 0.0)), add(pos, (0.0, 0.008, 0.0)), r, STEEL, 24)
        w.rod(TRIM, add(pos, (0.0, 0.008, 0.0)), add(pos, (0.0, 0.012, 0.0)), r * 0.76, SEAL, 24)
        w.box(METAL, add(pos, (0.0, 0.015, 0.0)), (0.017, 0.01, r * 1.1), STEEL, 0.003, steps=1)
    # Tip, strobes and coloured navigation lamps.
    lamp = main_point(s, 5.475, 0.128, 0)
    w.bead(METAL, lamp, (0.037, 0.046, 0.142), STEEL, 16, 8)
    w.bead(RED_NAV if s == -1 else GREEN_NAV, add(lamp, (s * 0.016, 0.0, -0.045)), (0.035, 0.033, 0.088))
    w.bead(FLASH, add(lamp, (s * 0.015, 0.0, 0.081)), (0.029, 0.029, 0.052), n=12, k=6)
    if s < 0:
        # Pitot tube under left panel.
        pos = main_point(s, 2.102, 0.19, -1)
        w.bead(ENAMEL, pos, (0.053, 0.025, 0.071), BONE)
        w.rod(METAL, pos, add(pos, (0.0, -0.176, 0.036)), 0.014, STEEL, 12, 0.011)
        w.rod(METAL, add(pos, (0.0, -0.176, 0.036)), add(pos, (0.0, -0.174, -0.218)), 0.012, ALU, 12, 0.007)
        w.rod(TRIM, add(pos, (0.0, -0.174, -0.220)), add(pos, (0.0, -0.174, -0.231)), 0.006, BLACK, 8)
        pos = main_point(s, 3.61, 0.017, 0)
        w.box(TRIM, pos, (0.36, 0.104, 0.055), SEAL, 0.019)
        for dx in (-0.081, 0.081):
            p = add(pos, (dx, 0.0, -0.027))
            w.rod(METAL, p, add(p, (0.0, 0.0, -0.004)), 0.049, ALU, 24)
            w.bead(LAMP, add(p, (0.0, 0.0, -0.004)), (0.042, 0.041, 0.012))
    return w


def empennage(tail):
    elevator = Part("elevator", tail, (0.0, 0.23, 5.212))
    for s in (-1, 1):
        span = [
            0.046,
            0.161,
            0.285,
            0.485,
            0.695,
            0.92,
            1.126,
            1.39,
            1.537,
            1.592,
            1.647,
            1.688,
            1.708,
            1.724,
        ]

        def split(x, s=s):
            lead = stabilizer(s, x, 0.0, 0.0)[2]
            trail = stabilizer(s, x, 1.0, 0.0)[2]
            return (5.212 - lead) / (trail - lead)

        panel(tail, s, stabilizer, span, 0.0, split, 18)
        panel(elevator, s, stabilizer, span, lambda x: split(x) + 0.01, 1.0, 12)
        for x in (0.31, 0.92, 1.54):
            tail.rod(METAL, (s * x - 0.035, 0.214, 5.216), (s * x + 0.035, 0.214, 5.216), 0.015, STEEL)
        for i in range(15):
            x = 0.182 + i * 0.094
            a = split(x) + 0.043
            path = [stabilizer(s, x, a + (0.985 - a) * j / 5, 1.0) for j in range(6)]
            elevator.tube(ENAMEL, path, 0.0026, PEARL, 5)
        # Static wicks and V-shaped radio antenna.
        for x in (1.526, 1.62):
            pos = stabilizer(s, x, 0.98, 0.0)
            elevator.rod(TRIM, pos, add(pos, (0.0, 0.0, 0.117)), 0.004, BLACK, 6, 0.0025)
        tail.rod(METAL, (0.0, 1.30, 5.33), (s * 0.49, 1.30, 5.61), 0.005, ALU, 8, 0.003)

    def hinge(y):
        z = 5.231 + 0.132 * (y - 0.29)
        lead = fin(1, y, 0.0, 0.0)[2]
        trail = fin(1, y, 1.0, 0.0)[2]
        return (z - lead) / (trail - lead)

    span = [
        0.262,
        0.31,
        0.377,
        0.433,
        0.508,
        0.58,
        0.668,
        0.77,
        0.90,
        1.03,
        1.16,
        1.287,
        1.347,
        1.394,
        1.418,
        1.432,
    ]
    panel(tail, 1, fin, span, 0.0, hinge, 18)
    rudder = Part("rudder", tail, (0.0, 0.29, 5.231))
    panel(rudder, 1, fin, span, lambda y: hinge(y) + 0.012, 1.0, 12)
    for y in (0.36, 0.92, 1.336):
        p = fin(1, y, hinge(y), 0.0)
        tail.rod(METAL, add(p, (0.0, -0.024, -0.003)), add(p, (0.0, 0.024, 0.003)), 0.022, STEEL)
    for s in (-1, 1):
        for i in range(10):
            y = 0.39 + 0.091 * i
            u = hinge(y) + 0.05
            path = [fin(1, y, u + (0.977 - u) * j / 6, s) for j in range(7)]
            rudder.tube(ENAMEL, path, 0.0034, DARK, 5)
    tail.bead(TRIM, (0.0, 1.422, 5.33), (0.047, 0.023, 0.084), SEAL)
    tail.bead(BEACON, (0.0, 1.442, 5.33), (0.035, 0.029, 0.049))
    tail.bead(LAMP, (0.0, 0.233, 5.974), (0.023, 0.019, 0.028), n=12, k=6)
