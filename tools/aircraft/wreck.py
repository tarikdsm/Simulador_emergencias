# SPDX-License-Identifier: GPL-3.0-only
"""Opposite sides of the PT-SDV fracture planes. Generate with Python 3.10+.

The intact trainer stays in its own GLB. Every group here is a rigid child
of its own pivot in the trainer. All colours are baked with the geometry.
"""

from math import cos, pi, sin, tau
from random import Random

from finish import ALU, BLACK, METAL, SEAL, STEEL, TRIM
from foils import main_point
from fuselage import FIREWALL, TAIL_JOIN, frames, outline
from mesh import (
    ART,
    O,
    Part,
    X,
    Y,
    Z,
    add,
    cross,
    dot,
    mix,
    mul,
    norm,
    rgb,
    sub,
    write_glb,
)

ZINC = "74715a"
BRASS = "ac8657"
ALLOY = "696f71"
OXIDE = "4c493f"
RAW = "bec7c8"
RUBBER = "1a2023"
SHADOW = "101419"
FIRE = "953f27"
JACKET = "a68d62"
WIRE = "b47138"
COWL = "b1b1a9"
IGNITION = (FIRE, JACKET, RUBBER)


def step(p, axis, depth):
    return add(p, mul(axis, depth))


def polar(p, r, a):
    return add(p, (r * cos(a), r * sin(a), 0.0))


def bar(p, a, b, width, depth, colour, up=Z):
    direction = sub(b, a)
    h = norm(direction)
    across = norm(cross(up, h))
    p.box(
        METAL,
        mix(a, b, 0.5),
        (width, dot(direction, h), depth),
        colour,
        basis=(across, h, cross(across, h)),
    )


def screw(p, a, axis, radius=0.008, shade=STEEL):
    if radius < 0.006:
        # Flush rivets have no washer. Only one chamfered head is visible.
        p.rod(
            METAL,
            step(a, axis, -0.001),
            step(a, axis, radius),
            radius,
            "959890",
            6,
            radius * 0.74,
        )
        return
    p.rod(METAL, a, step(a, axis, radius * 0.39), radius * 1.27, OXIDE, 8)
    p.rod(METAL, step(a, axis, radius * 0.38), step(a, axis, radius), radius, shade, 6)


def socket(p, o, axis, r, shade=ZINC, depth=0.015, n=16):
    """Rolled edge of the skin and a capped, shadowed bore below the lip."""
    outer = [(0.0, r), (depth * 0.26, r), (depth, r * 0.96), (depth, r * 0.85)]
    p.revolve(METAL, o, axis, outer, shade, n, cap=False)
    p.revolve(
        TRIM, o, axis, [(depth, r * 0.85), (0.002, r * 0.83)], SHADOW, n, cap=False
    )
    p.rod(TRIM, o, step(o, axis, 0.003), r * 0.86, "090c10", n)


def hose(p, line, r, colour, copper=False):
    """Capped ferrules and dark bores or exposed conductor at severed end."""
    p.tube(TRIM, line, r, colour, 8)
    t = norm(sub(line[1], line[0]))
    base = line[0]
    p.rod(METAL, step(base, t, -r), step(base, t, 1.6 * r), r * 1.44, BRASS, 6)
    p.rod(METAL, step(base, t, 1.52 * r), step(base, t, 2.04 * r), r * 1.29, RAW, 8)
    t = norm(sub(line[-1], line[-2]))
    cap = line[-1]
    p.rod(TRIM, step(cap, t, -0.43 * r), step(cap, t, 0.04 * r), r * 1.01, colour, 8)
    if copper:
        p.rod(METAL, cap, step(cap, t, 2.24 * r), r * 0.56, WIRE, 7, r * 0.41)
    else:
        p.rod(TRIM, cap, step(cap, t, r * 0.12), r * 0.69, "090b0f", 8)


def _fold(p, row, normal, shade):
    a, b, c, d = row
    # Facet pairs catch different reflections along a buckled strip.
    for tri in ((a, b, c), (c, d, a)):
        face = norm(cross(sub(tri[1], tri[0]), sub(tri[2], tri[0])))
        if dot(face, normal) < 0:
            face = mul(face, -1.0)
        p.face(METAL, tri, face, shade)


def petals(p, contour, centre, axis, seed, reach, paint, wall=0.0024):
    """Irregular, two-sided rolled fragments. All strip bases sink inside
    the original closed section. The final edge has actual thickness.
    """
    rng = Random(seed)
    count = len(contour)
    i = 0
    while i < count:
        span = min(count - i, rng.randint(2, 6))
        tall = rng.random() > 0.68
        run = reach * rng.uniform(0.9, 1.5) if tall else reach * rng.uniform(0.19, 0.73)
        curl = rng.uniform(-0.36, 0.60)
        drift = rng.uniform(-0.20, 0.19)
        old = None
        for j in range(span + 1):
            k = (i + j) % count
            q = contour[k]
            tangent = norm(sub(contour[(k + 1) % count], contour[k - 1]))
            outward = norm(cross(tangent, axis))
            if dot(outward, sub(q, centre)) < 0:
                outward = mul(outward, -1)
            m = (j / span - 0.5) * 2
            length = run * (1.0 - 0.64 * abs(m)) * rng.uniform(0.61, 1.32)
            # Leave a thin crack between neighbouring tongues.
            inset = 0.0014 if j == 0 else -0.0014 if j == span else 0.0
            a = step(step(q, outward, -0.0034), tangent, inset)
            base = step(a, axis, -0.009)
            mid = step(
                step(a, axis, 0.41 * length), outward, rng.uniform(0.0014, 0.006)
            )
            rim = step(
                step(mid, axis, 0.55 * length),
                outward,
                length * (0.46 * curl + 0.08 * m),
            )
            tip = step(
                step(rim, axis, 0.08 * length),
                outward,
                length * (0.16 * curl - 0.04 * m),
            )
            tip = step(tip, tangent, length * drift * 0.23)
            outer = [base, mid, rim, tip]
            inner = [step(x, outward, -wall) for x in outer]
            if old:
                top, low = old
                for l in range(3):
                    tone = (
                        paint(q)
                        if l == 0 or (l == 1 and rng.random() > 0.33)
                        else rng.choice((RAW, ALLOY, STEEL))
                    )
                    _fold(
                        p, [top[l], outer[l], outer[l + 1], top[l + 1]], outward, tone
                    )
                    _fold(
                        p,
                        [low[l], inner[l], inner[l + 1], low[l + 1]],
                        mul(outward, -1),
                        ZINC if l < 2 else ALLOY,
                    )
                _fold(p, [top[-1], outer[-1], inner[-1], low[-1]], axis, ALU)
            if j in (0, span):
                side = mul(tangent, -1 if j == 0 else 1)
                for l in range(3):
                    _fold(
                        p, [outer[l], outer[l + 1], inner[l + 1], inner[l]], side, STEEL
                    )
            old = outer, inner
        i += span


def section(p, z, s, seed):
    tail = z == TAIL_JOIN
    d = mul(Z, s)
    _, lo, _, hi = frames(z)
    centre = (0.0, (lo + hi) / 2, z)
    ring = outline(1, z)[:-1] + outline(-1, z)[:0:-1]

    def strip(t, dz):
        return [step(mix(centre, q, t), d, dz) for q in ring]

    def colour(q):
        h = q[1]
        if tail and -0.03 < h < 0.019:
            return "975132"
        if tail and -0.103 < h < 0.01:
            return "123638"
        if not tail and h > 0.211 and s > 0:
            return "34413f"
        return COWL

    # The solid cap is never removed. Step a dark recess and flanged
    # structural frame out of it. No second face lies on the cap plane.
    p.face(TRIM, strip(0.995, 0.003), d, "212324" if not tail and s < 0 else SHADOW)
    outer = [
        strip(1.0, -0.002),
        strip(0.993, 0.012),
        strip(0.973, 0.021),
        strip(0.912, 0.025),
        strip(0.861, 0.018),
        strip(0.844, 0.002),
    ]
    tones = ("303332", "7e857e", ZINC if tail else ALLOY, "534f40", "363937")
    # Split normals around the pressed flange so the crown reads as folded
    # sheet rather than as a polished tubular rail.
    for index, base in enumerate(tones):

        def tint(j, i, q, base=base):
            return mul(rgb(base), 0.78 + 0.21 * sin(17 * i) + 0.09 * j)

        p.patch(METAL, outer[index : index + 2], d, tint, wrap=True)
    if tail:
        petals(p, ring, centre, d, seed, 0.094 if s > 0 else 0.075, colour)
    else:
        petals(p, ring, centre, d, seed, 0.081 if s < 0 else 0.103, colour)
    for i, a in enumerate(strip(0.932, 0.023)):
        if i % 3 == 1:
            screw(p, a, d, 0.004 if tail else 0.0054)
    return centre


def control_bay(p, s):
    z = TAIL_JOIN
    d = mul(Z, s)
    o = section(p, z, s, 136 if s > 0 else 182)
    # Two stiffening rings separated in depth. The second is a reinforced
    # opening into the dark cone. Attach longitudinal stringers to its rim.
    center = step(o, d, 0.009)
    socket(p, center, d, 0.179, OXIDE, 0.021, 32)
    p.revolve(
        METAL,
        center,
        d,
        [(0.014, 0.171), (0.028, 0.175), (0.035, 0.171), (0.035, 0.165)],
        ZINC,
        36,
        False,
    )
    rng = Random(781 + s)
    outline_points = outline(1, z)[:-1] + outline(-1, z)[:0:-1]
    for i in range(12):
        a = tau * (i + 0.44) / 12
        ray = (cos(a), sin(a), 0.0)
        edge = max(outline_points, key=lambda v, ray=ray: dot(norm(sub(v, o)), ray))
        q = step(mix(o, edge, 0.89), d, 0.018)
        t = step(polar(center, 0.172, a), d, 0.016)
        bar(p, q, t, 0.026, 0.016, "5b5a46")
        screw(p, step(t, d, 0.008), d, 0.005)
        if i in (2, 4, 6, 8, 9, 11):
            turn = rng.uniform(-0.065, 0.056)
            end = step(q, d, rng.uniform(0.064, 0.151))
            end = add(end, (turn * sin(a), -turn * cos(a), 0.0))
            bar(p, q, end, 0.014, 0.011, "7e8072", Y if abs(sin(a)) < 0.45 else X)
            p.rod(METAL, end, step(end, d, 0.006), 0.009, RAW, 6)
    # Cross-braced pitch cable fairleads. Thin lower pair pass through to
    # the rudder. A separate insulated lead goes to the beacon.
    for k in (-1, 1):
        a = add(center, (k * 0.151, -0.086, s * 0.028))
        b = add(center, (-k * 0.065, 0.153, s * 0.026))
        bar(p, a, b, 0.012, 0.01, ALLOY)
        t = add(center, (k * 0.084, -0.04, s * 0.027))
        p.rod(METAL, step(t, d, -0.015), step(t, d, 0.023), 0.028, ALLOY, 12)
        p.rod(TRIM, step(t, d, 0.022), step(t, d, 0.029), 0.022, RUBBER, 12)
        screw(p, step(t, d, 0.029), d, 0.007)
        for j in (-1, 1):
            q = add(t, (0.024 * j, 0.0, s * 0.016))
            b = add(q, (k * 0.005, j * 0.011, s * 0.064))
            c = add(q, (k * 0.017, j * 0.023 - 0.014, s * (0.11 + 0.036 * j)))
            e = add(
                c,
                (
                    k * rng.uniform(0.014, 0.068),
                    j * 0.016 - rng.uniform(0.043, 0.081),
                    s * (0.05 + 0.018 * k),
                ),
            )
            p.tube(METAL, [q, b, c, e], 0.0034, STEEL, 6)
            p.rod(METAL, e, step(e, norm(sub(e, c)), 0.012), 0.0035, ALU, 5, 0.001)
            if j == k:
                p.rod(METAL, mix(b, c, 0.19), mix(b, c, 0.76), 0.0068, BRASS, 6)
    for i in range(3):
        x = 0.075 + i * 0.015
        line = [
            (x, 0.198, z + s * 0.015),
            (x - 0.011, 0.196, z + s * 0.112),
            (x - 0.028, 0.21 - 0.026 * i, z + s * 0.175),
            (x - 0.049, 0.21 - 0.034 * i, z + s * (0.194 + 0.014 * i)),
            (x - 0.049 - s * 0.065, 0.134 - 0.058 * i, z + s * (0.26 + 0.029 * i)),
        ]
        p.rod(METAL, step(line[0], d, -0.009), step(line[0], d, 0.012), 0.009, OXIDE, 8)
        hose(p, line, 0.006, (FIRE, JACKET, BLACK)[i], True)


def firewall(p):
    """Dished stainless firewall, dynafocal truss, oil filter and loom."""
    section(p, FIREWALL, -1, 234)
    z = FIREWALL
    d = mul(Z, -1)
    for x, w in ((-0.268, 0.289), (0.101, 0.445)):
        c = (x, -0.092, z - 0.009)
        p.box(METAL, c, (w, 0.468, 0.008), "79776a")
        for k in (-1, 1):
            x0 = x + k * (w * 0.5 - 0.021)
            p.box(METAL, (x0, -0.096, z - 0.016), (0.009, 0.444, 0.012), "8d897b")
            for i in range(5):
                screw(p, (x0, 0.086 - 0.093 * i, z - 0.020), d, 0.006)
    for s in (-1, 1):
        # Two real anchor pads and a bent steel tube from each pad.
        for j, y in enumerate((0.117, -0.307)):
            point = (s * 0.348, y, z - 0.019)
            p.box(TRIM, point, (0.108, 0.091, 0.024), RUBBER, 0.005, steps=1)
            p.box(METAL, step(point, d, 0.014), (0.099, 0.083, 0.014), ALLOY)
            for k in (-1, 1):
                screw(
                    p, add(point, (k * 0.035, 0.019 if j else -0.019, -0.019)), d, 0.009
                )
            a = step(point, d, 0.018)
            b = (s * 0.316, y * 0.76 - 0.021, z - 0.124)
            c = (s * (0.235 + 0.025 * s), y * 0.49 - 0.052, z - 0.229 - 0.029 * j)
            p.tube(METAL, [a, b, c], 0.018, "555950", 10)
            p.rod(METAL, a, mix(a, b, 0.46), 0.022, ZINC, 10)
            socket(p, c, norm(sub(c, b)), 0.019, RAW, 0.009, 10)
            if j:
                anchor = (0.0, -0.284, z - 0.276)
                p.rod(METAL, b, anchor, 0.016, "56564e", 9)
                p.rod(METAL, c, anchor, 0.014, ALLOY, 8)
            else:
                end = (s * 0.121, -0.213, z - 0.211)
                p.rod(METAL, mix(a, b, 0.38), end, 0.012, ALLOY, 8)
                socket(p, end, norm(sub(end, b)), 0.013, STEEL, 0.007, 8)
        p.rod(
            METAL,
            (s * 0.31, -0.28, z - 0.076),
            (s * 0.306, 0.092, z - 0.105),
            0.013,
            "626259",
            9,
        )
        # Penetrations. Ferrules at the firewall, then chafing loops with
        # different radii and lengths of exposed copper at each end.
        port = (0.195 * s, 0.085, z - 0.013)
        socket(p, port, d, 0.055, ALLOY, 0.025, 16)
        for i, colour in enumerate(IGNITION):
            x = s * (0.165 + 0.026 * i)
            hose(
                p,
                [
                    (x, 0.085, z - 0.02),
                    (x, 0.095, z - 0.095),
                    (x + s * 0.014, 0.113 - 0.006 * i, z - 0.168),
                    (x + s * 0.038, 0.106 - 0.024 * i, z - 0.203),
                    (
                        x + s * (0.072 + 0.024 * i),
                        0.083 - 0.051 * i,
                        z - 0.229 - 0.049 * i,
                    ),
                ],
                0.009,
                colour,
                i != 1,
            )
        for j in range(3):
            a = (s * (0.252 + j * 0.018), -0.211, z - 0.014)
            b = (s * (0.211 + j * 0.013), -0.284, z - 0.153)
            hose(
                p,
                [
                    a,
                    (a[0], -0.253, z - 0.069),
                    b,
                    (b[0] - 0.039, -0.318, z - 0.228 - 0.045 * j),
                ],
                0.0055,
                [BLACK, "6e4935", SEAL][j],
                True,
            )

    # Fuel strainer on a folded bracket. Battery case and braided ground.
    p.box(TRIM, (-0.147, -0.119, z - 0.034), (0.181, 0.286, 0.034), OXIDE)
    base = (-0.153, -0.252, z - 0.089)
    p.revolve(
        METAL,
        base,
        Y,
        [
            (0.0, 0.039),
            (0.013, 0.061),
            (0.038, 0.067),
            (0.20, 0.067),
            (0.208, 0.06),
            (0.218, 0.06),
        ],
        "878376",
        20,
    )
    for t in (0.04, 0.174):
        p.rod(TRIM, step(base, Y, t), step(base, Y, t + 0.021), 0.069, SEAL, 16)
    p.rod(METAL, step(base, Y, 0.206), step(base, Y, 0.224), 0.073, ALLOY, 16)
    hose(
        p,
        [
            (-0.149, -0.029, z - 0.094),
            (-0.142, 0.013, z - 0.091),
            (-0.073, 0.017, z - 0.091),
            (-0.03, 0.029, z - 0.127),
            (0.006, 0.019, z - 0.238),
        ],
        0.013,
        FIRE,
    )
    p.box(
        TRIM,
        (0.116, -0.103, z - 0.064),
        (0.221, 0.192, 0.124),
        "303534",
        0.009,
        steps=1,
    )
    p.box(METAL, (0.116, -0.101, z - 0.13), (0.205, 0.177, 0.009), "524e42")
    for i in range(6):
        p.box(
            METAL,
            (0.118, -0.17 + 0.026 * i, z - 0.141),
            (0.178, 0.009, 0.019),
            "8d958a",
        )
    for i in range(2):
        y = -0.193 + 0.184 * i
        for x in (0.022, 0.209):
            screw(p, (x, y, z - 0.126), d, 0.006)
    hose(
        p,
        [
            (0.152, -0.014, z - 0.092),
            (0.152, 0.024, z - 0.094),
            (0.141, 0.035, z - 0.131),
            (0.135, 0.038, z - 0.192),
            (0.084, 0.011, z - 0.27),
            (0.064, -0.112, z - 0.311),
        ],
        0.011,
        BLACK,
        True,
    )
    p.revolve(
        METAL,
        (0.0, -0.318, z - 0.275),
        Y,
        [(0, 0.063), (0.024, 0.065), (0.043, 0.059), (0.052, 0.058)],
        "393c3a",
        14,
    )
    socket(p, (0.0, -0.312, z - 0.275), mul(Y, -1), 0.048, ALLOY)


def motor(p):
    """Accessory case and two banks of air-cooled opposed cylinders."""
    section(p, FIREWALL, 1, 412)
    z = FIREWALL
    for s in (-1, 1):
        # Ventilated cooling fins and cylinder head. Darker recesses down
        # the middle keep both banks visually separate in oblique light.
        hub = (s * 0.164, -0.087, z + 0.009)
        axis = mul(X, s)
        p.rod(TRIM, hub, step(hub, axis, 0.225), 0.098, "272e30", 16)
        for j in range(13):
            a = step(hub, axis, 0.01 + j * 0.0154)
            r = 0.128 if j > 8 else 0.116
            p.rod(
                METAL, a, step(a, axis, 0.0054), r, "767973" if j > 8 else "52565b", 14
            )
        end = step(hub, axis, 0.207)
        p.rod(METAL, end, step(end, axis, 0.044), 0.116, ALLOY, 10, 0.102)
        for y in (-0.176, 0.002):
            a = (s * 0.121, y, z + 0.079)
            b = (s * 0.377, y - 0.012, z + 0.117)
            p.rod(METAL, a, b, 0.014, STEEL, 10)
            for x in (a, b):
                p.rod(TRIM, step(x, X, -0.011), step(x, X, 0.011), 0.021, BLACK, 10)
        # Ripped mounting lugs with rubber bushings and capped bores.
        for y in (-0.276, 0.104):
            a = (s * 0.279, y, z + 0.021)
            b = (s * 0.197, y * 0.88, z + 0.074)
            bar(p, b, a, 0.035, 0.04, OXIDE)
            p.rod(METAL, step(a, Z, -0.024), step(a, Z, 0.021), 0.061, "505352", 10)
            p.rod(TRIM, step(a, Z, 0.017), step(a, Z, 0.037), 0.053, BLACK, 12)
            socket(p, step(a, Z, 0.035), Z, 0.031, STEEL, 0.021, 10)
        # Exhaust elbow and broken collector stub.
        elbow = [
            (s * 0.329, -0.177, z + 0.034),
            (s * 0.341, -0.231, z + 0.047),
            (s * 0.344, -0.292, z + 0.073),
            (s * 0.313, -0.332, z + 0.107),
            (s * 0.238, -0.358, z + 0.118),
        ]
        p.tube(METAL, elbow, 0.033, "655147", 12)
        socket(
            p, elbow[-1], norm(sub(elbow[-1], elbow[-2])), 0.034, "948673", 0.009, 12
        )
        for i in range(2):
            hose(
                p,
                [
                    (s * (0.309 + i * 0.041), -0.024, z + 0.079),
                    (s * (0.324 + i * 0.052), 0.025, z + 0.117),
                    (s * (0.292 + i * 0.065), 0.079, z + 0.159),
                    (s * (0.213 + i * 0.053), 0.073, z + 0.176),
                    (s * (0.126 + i * 0.04), 0.067 - 0.049 * i, z + 0.208 + 0.042 * i),
                ],
                0.008,
                "7c412f" if i else RUBBER,
                True,
            )

    # Rear case with an eccentric oil filter and ignition housings.
    hub = (0.0, -0.067, z + 0.014)
    p.revolve(
        METAL,
        hub,
        Z,
        [(0, 0.212), (0.054, 0.211), (0.096, 0.168), (0.139, 0.154)],
        "525855",
        16,
    )
    for i in range(10):
        a = i * tau / 10
        c = polar(step(hub, Z, 0.137), 0.147, a)
        screw(p, c, Z, 0.009)
        bar(p, c, polar(step(hub, Z, 0.151), 0.072, a), 0.011, 0.012, "70706a")
    p.revolve(
        METAL,
        hub,
        Z,
        [(0.136, 0.09), (0.164, 0.086), (0.17, 0.078), (0.184, 0.074)],
        ALLOY,
        14,
    )
    socket(p, step(hub, Z, 0.182), Z, 0.061, BRASS, 0.015, 14)
    for s in (-1, 1):
        o = add(hub, (s * 0.125, 0.073, 0.086))
        p.revolve(
            TRIM,
            o,
            Z,
            [(0, 0.065), (0.048, 0.066), (0.057, 0.052), (0.104, 0.047)],
            "303236",
            10,
        )
        for j in range(3):
            a = polar(step(o, Z, 0.1), 0.029, j * 2 * pi / 3)
            hose(
                p,
                [
                    a,
                    step(a, Z, 0.037),
                    add(a, (s * (0.067 + j * 0.029), -0.013, 0.061)),
                    add(a, (s * (0.116 + j * 0.024), -0.11 - j * 0.029, 0.038)),
                ],
                0.0066,
                (RUBBER, "713927", SEAL)[j],
                True,
            )
    o = add(hub, (-0.094, -0.113, 0.102))
    p.rod(METAL, o, step(o, Z, 0.039), 0.068, "564940", 14)
    p.revolve(
        TRIM,
        o,
        Z,
        [(0.034, 0.053), (0.041, 0.059), (0.155, 0.059), (0.163, 0.052)],
        "9f9f8b",
        18,
    )
    for i in range(2):
        a = step(o, Z, 0.101 + 0.016 * i)
        p.rod(TRIM, a, step(a, Z, 0.006), 0.06, "5b2f24", 18)
    screw(p, step(o, Z, 0.162), Z, 0.015)
    o = add(hub, (0.111, -0.174, 0.035))
    p.box(TRIM, o, (0.114, 0.135, 0.078), "525650", 0.009, steps=1)
    socket(p, step(o, Z, 0.037), Z, 0.044, ALLOY, 0.052, 12)
    hose(
        p,
        [
            (0.084, -0.287, z + 0.054),
            (0.084, -0.318, z + 0.091),
            (0.034, -0.331, z + 0.124),
            (0.002, -0.302, z + 0.181),
            (0.033, -0.281, z + 0.211),
            (0.049, -0.217, z + 0.234),
        ],
        0.0114,
        FIRE,
    )
    for k in (-1, 1):
        hose(
            p,
            [
                (0.011 * k, -0.103, z + 0.138),
                (0.096 * k, -0.184, z + 0.142),
                (0.177 * k, -0.228, z + 0.153),
                (0.171 * k, -0.283, z + 0.144),
                (0.113 * k, -0.376, z + 0.089),
                (0.081 * k, -0.391, z + 0.058),
            ],
            0.009,
            RUBBER,
        )


def rib(p, s, root):
    d = mul(X, s if root else -s)
    x = 0.412
    o = main_point(s, x, 0.4, 0.0)
    ring = [
        main_point(s, x, 0.5 - 0.5 * cos(pi * i / 28), side)
        for side in (1.0, -1.0)
        for i in (range(29) if side > 0 else range(28, 0, -1))
    ]
    # Carry-through and the panel rib show the same fastener positions.
    # Both spar locations also agree with the meteorite bay.
    for k in (-1, 1):
        edge = [main_point(s, x, 0.5 - 0.5 * cos(pi * i / 24), k) for i in range(25)]
        p.tube(METAL, [step(q, d, 0.008) for q in edge], 0.0052, "746e55", 6)
    profile = [
        [
            step(main_point(s, x, 0.5 - 0.5 * cos(pi * i / 28), k), d, 0.006)
            for i in range(29)
        ]
        for k in (-1, 1)
    ]
    p.patch(
        METAL, profile, d, lambda j, i, q: mul(rgb(ZINC), 0.56 + 0.14 * cos(5 * i + j))
    )
    petals(
        p,
        ring,
        o,
        d,
        390 + 4 * s + int(root),
        0.074 if root else 0.083,
        lambda q: COWL if q[1] > 0.773 else "949589",
        0.0017,
    )
    for j, t in enumerate(
        (0.065, 0.152, 0.352, 0.467, 0.572, 0.625, 0.78, 0.842, 0.904)
    ):
        a = step(main_point(s, x, t, 0.0), d, 0.006)
        r = (0.031, 0.052, 0.061, 0.056, 0.04, 0.026, 0.031, 0.02, 0.014)[j]
        socket(p, a, d, r, ALLOY if j % 3 else ZINC, 0.013, 14)
    for k in (-1, 1):
        for i in range(15):
            t = 0.064 + i * 0.055
            screw(p, step(main_point(s, x, t, k * 0.844), d, 0.006), d, 0.004, "8d8e7a")

    for i, t in enumerate((0.25, 0.70)):
        a = step(main_point(s, x, t, 0.0), d, 0.018)
        h = 0.142 if i == 0 else 0.083
        end = 0.14 if root else 0.088
        p.box(METAL, a, (0.021, h, 0.111), ALLOY)
        for k in (-1, 1):
            b = step(a, Y, k * (h * 0.5 - 0.009))
            p.box(METAL, step(b, d, end * 0.47), (end, 0.012, 0.083), "898774")
            bar(
                p,
                b,
                add(step(b, d, end), (0.0, -0.012 * k, 0.019)),
                0.009,
                0.019,
                ALLOY,
            )
        p.box(TRIM, step(a, d, 0.019), (0.039, h * 0.69, 0.058), RUBBER)
        p.box(METAL, step(a, d, end * 0.63), (end * 0.92, h * 0.571, 0.021), "746f62")
        b = step(a, d, end)
        p.rod(METAL, step(b, Z, -0.018), step(b, Z, 0.018), 0.021, OXIDE, 10)
        socket(p, step(b, Z, 0.017), Z, 0.017, BRASS, 0.006, 8)
        socket(p, step(b, Z, -0.017), mul(Z, -1), 0.017, BRASS, 0.006, 8)

    # Fuel and electrical runs. The braids recede into apertures in the rib.
    for i in range(3):
        t = 0.445 + 0.019 * i if root else 0.34 + 0.017 * i
        a = step(main_point(s, x, t, 0.0), d, 0.011)
        b = add(step(a, d, 0.079), (0.0, 0.017 - 0.011 * i, -0.009))
        c = add(step(a, d, 0.146), (0.0, -0.011 - 0.028 * i, -0.017))
        e = add(step(a, d, 0.192 + 0.022 * i), (0.0, -0.086 - 0.053 * i, 0.02))
        if not root:
            e = add(step(a, d, 0.171 + 0.023 * i), (0.0, -0.078 - 0.043 * i, -0.056))
        hose(p, [a, b, c, e], 0.006 if i else 0.01, (FIRE, RUBBER, JACKET)[i], i != 0)

    # A broken strut fitting at the lower door rail.
    base = (s * 0.526, -0.35, -0.523)
    strut = norm(sub(main_point(s, 3.32, 0.27, -1.0), base))
    axis = strut if root else mul(strut, -1.0)
    p.rod(METAL, step(base, axis, -0.056), step(base, axis, 0.031), 0.037, "62665c", 10)
    b = step(base, axis, 0.044)
    p.box(METAL, b, (0.062, 0.067, 0.043), "87897f")
    socket(p, step(b, Z, 0.02), Z, 0.018, OXIDE, 0.008, 8)


def flange(p, hub):
    d = Z if hub else mul(Z, -1.0)
    z = -2.227 if hub else -2.307
    a = (0.0, 0.0, z)
    p.revolve(
        METAL,
        a,
        d,
        [(-0.006, 0.079), (0.005, 0.091), (0.011, 0.093), (0.02, 0.094)],
        "4f5152",
        22,
    )
    p.revolve(METAL, a, d, [(0.018, 0.057), (0.025, 0.056), (0.033, 0.048)], ALLOY, 20)
    socket(p, step(a, d, 0.032), d, 0.039, "858578", 0.021, 14)
    for k in range(6):
        b = polar(step(a, d, 0.019), 0.072, (k + 0.26) * tau / 6)
        if k % 2 == int(hub):
            screw(p, b, d, 0.011, RAW)
        else:
            socket(p, b, d, 0.009, OXIDE, 0.006, 8)


def leg(p, s, root):
    nose = s == 0
    a = (0.0, -0.375, -1.391) if nose else (s * 0.514, -0.42, 0.231)
    d = norm((0.0, -1.0, 0.215) if nose else (s * 0.64, -0.77, 0.12))
    if not root:
        d = mul(d, -1.0)
        a = step(a, d, 0.074)
    if root:
        p.box(METAL, a, (0.154, 0.048, 0.173), "433e34")
        p.box(TRIM, step(a, d, 0.016), (0.113, 0.037, 0.134), RUBBER)
    socket(p, step(a, d, 0.024), d, 0.061 if nose else 0.049, ALLOY, 0.038, 12)
    for k in (-1, 1):
        b = step(a, Z, k * 0.072)
        p.rod(METAL, step(b, d, -0.036), step(b, d, 0.052), 0.017, OXIDE, 8)
        screw(p, step(b, d, 0.051), d, 0.013)
    t = step(a, Z, 0.054)
    hose(
        p,
        [
            t,
            step(t, d, 0.072),
            step(step(t, d, 0.094), X, 0.034),
            step(step(t, d, 0.151), X, 0.047),
        ],
        0.006,
        BLACK,
    )


def build():
    firewall(Part("break_engine"))
    engine = (0.0, -0.024, -1.66)
    motor(Part("break_back_engine", origin=engine))
    control_bay(Part("break_tail"), 1)
    control_bay(Part("break_back_tail", origin=(0.0, 0.28, 5.04)), -1)
    for s, key in ((-1, "l"), (1, "r")):
        rib(Part("break_wing_" + key), s, True)
        rib(Part("break_back_wing_" + key, origin=(s * 2.91, 0.853, 0.084)), s, False)
    for s, key in ((-1, "l"), (1, "r"), (0, "n")):
        mount = (s * 0.401, -0.287, -1.415 if s == 0 else 0.219)
        leg(Part("break_gear_" + key, origin=engine if s == 0 else O), s, True)
        leg(Part("break_back_gear_" + key, origin=mount), s, False)
    flange(Part("break_prop", origin=engine), False)
    flange(Part("break_back_prop", origin=(0.0, 0.0, -2.30)), True)
    write_glb(ART / "wreck.glb", "Wreck")


if __name__ == "__main__":
    build()
