# SPDX-License-Identifier: GPL-3.0-only
"""Fixed tricycle gear, compression pivots, wheel pants and twisted propeller."""

from math import cos, pi, radians, sin

from finish import (
    ALU,
    BLACK,
    BONE,
    CHROME,
    COPPER,
    DARK,
    ENAMEL,
    GOLD,
    MATTE,
    METAL,
    PEARL,
    RUBBER,
    SEAL,
    STEEL,
    TEAL,
    TRIM,
)
from mesh import Part, X, Z, add, cross, mix, mul, norm, sub


def wheel_assembly(key, s):
    nose = s == 0
    radius = 0.165 if nose else 0.203
    width = 0.113 if nose else 0.152
    pos = (s * 1.27, -1.25 + radius, -1.27 if nose else 0.38)
    mount = (s * 0.401, -0.287, -1.415 if nose else 0.219)
    base = Part("gear_" + key, origin=mount)
    spring = Part("spring_" + key, base, mount)
    truck = Part("bogie_" + key, base, pos)
    tire = Part("wheel_" + key, truck, pos)
    if nose:
        a = (0.0, -0.48, -1.377)
        b = (0.0, -0.715, -1.324)
        spring.rod(METAL, mount, a, 0.071, ALU, 20)
        spring.rod(ENAMEL, a, b, 0.055, BONE, 20)
        spring.rod(METAL, b, pos, 0.037, CHROME, 20)
        spring.rod(METAL, b, mix(b, pos, 0.12), 0.063, STEEL, 20)
        for j in (-1, 1):
            truck.rod(METAL, (0.0, -0.839, -1.279), (j * 0.076, -0.91, -1.225), 0.025, ALU)
            truck.rod(METAL, (j * 0.076, -0.91, -1.225), (j * 0.074, -1.081, -1.27), 0.022, ALU)
        spring.tube(METAL, [b, (0.0, -0.771, -1.201), (0.0, -0.858, -1.286)], 0.013, STEEL)
    else:
        a = add(mount, (s * 0.113, -0.133, 0.012))
        b = add(pos, (-s * 0.143, 0.121, -0.008))
        # Streamlined leg fairing with an oval leading edge, a brake hose
        # and a flexible joint where the spring enters the fuselage.
        side = norm(cross(sub(b, a), Z))
        rows = []
        for t, w in ((0.0, 1.48), (0.125, 1.06), (0.81, 0.87), (0.97, 0.80), (1.0, 0.84)):
            v = mix(a, b, t)
            rows.append(
                [
                    add(v, add(mul(side, w * 0.045 * cos(i * pi / 8)), mul(Z, w * 0.1 * sin(i * pi / 8))))
                    for i in range(16)
                ]
            )
        spring.patch(
            ENAMEL,
            rows,
            lambda j, i, p: add(mul(side, cos(i * pi / 8)), mul(Z, sin(i * pi / 8))),
            BONE,
            wrap=True,
        )
        spring.bead(ENAMEL, a, (0.115, 0.09, 0.168), PEARL)
        spring.rod(METAL, b, add(pos, (-s * 0.087, 0.0, 0.0)), 0.034, STEEL)
        spring.rod(TRIM, add(a, (0.0, -0.01, 0.111)), add(b, (0.0, 0.0, 0.083)), 0.006, BLACK, 6)
        truck.rod(METAL, add(pos, (-s * 0.144, 0.0, 0.0)), pos, 0.041, STEEL)
        truck.bead(ENAMEL, b, (0.09, 0.066, 0.133), BONE)
    section = [(-0.48, 0.442), (-0.53, 0.64), (-0.51, 0.79), (-0.47, 0.883), (-0.38, 0.959), (-0.29, 0.998)]
    for t in (-0.186, 0.0, 0.186):
        section.extend([(t - 0.032, 1.0), (t - 0.018, 0.978), (t + 0.018, 0.978), (t + 0.032, 1.0)])
    section.extend([(0.29, 0.998), (0.38, 0.959), (0.47, 0.883), (0.51, 0.79), (0.53, 0.64), (0.48, 0.442)])
    tire.revolve(MATTE, pos, X, [(x * width, t * radius) for x, t in section], RUBBER, 40)
    for j in (-1, 1):
        axis = mul(X, j)

        def p(t, axis=axis):
            return add(pos, mul(axis, width * t))

        tire.rod(METAL, p(0.392), p(0.53), radius * 0.457, ALU, 24)
        tire.rod(TRIM, p(0.53), p(0.536), radius * 0.36, SEAL, 20)
        tire.rod(METAL, p(0.536), p(0.588), radius * 0.19, ALU, 20, radius * 0.145)
        for i in range(6):
            q = add(p(0.535), (0.0, radius * 0.268 * sin(i * pi / 3), radius * 0.268 * cos(i * pi / 3)))
            tire.rod(METAL, q, add(q, mul(axis, 0.009)), 0.008, STEEL, 6)
        # A short stripe is useful for judging rotation and braking.
        tire.box(ENAMEL, add(p(0.522), (0.0, -0.136 if nose else -0.158, 0.0)), (0.004, 0.041, 0.012), PEARL)

    # Wheel pant lofted along Z. Open bottom exposes the contacting tread.
    def spat(t):
        result = []
        for dz, w, lo, hi in [
            (-1.48, 0.03, 0.15, 0.18),
            (-1.43, 0.27, 0.0, 0.52),
            (-1.266, 0.51, -0.122, 0.852),
            (-1.06, 0.640, -0.196, 1.056),
            (-0.68, 0.686, -0.234, 1.17),
            (-0.225, 0.696, -0.233, 1.237),
            (0.224, 0.689, -0.219, 1.204),
            (0.71, 0.634, -0.163, 1.048),
            (1.146, 0.531, -0.042, 0.838),
            (1.51, 0.374, 0.105, 0.682),
            (1.79, 0.206, 0.245, 0.54),
            (1.96, 0.002, 0.405, 0.409),
        ]:
            # The first and second side walls blend smoothly into the crown.
            theta = t * 1.84
            for_y = (cos(theta) - cos(1.84)) / (1.0 - cos(1.84))
            result.append(
                add(pos, (0.94 * w * radius * sin(theta), radius * (lo + (hi - lo) * for_y), radius * dz))
            )
        return result

    for j in (-1, 1):
        for a, b, c, k in [
            (0.0, 0.465, BONE, 6),
            (0.465, 0.51, COPPER, 2),
            (0.51, 0.568, BONE, 2),
            (0.568, 0.803, TEAL, 5),
            (0.803, 0.845, GOLD, 2),
            (0.845, 1.0, DARK, 3),
        ]:
            rows = [spat(j * (a + (b - a) * i / k)) for i in range(k + 1)]
            truck.patch(ENAMEL, rows, lambda r, i, p: (p[0] - pos[0], p[1] - pos[1] - 0.322 * radius, 0.0), c)
        truck.tube(TRIM, spat(j), 0.004, SEAL, 6)
        for z in (-0.131, 0.115):
            p = add(pos, (j * 0.656 * radius, 0.056, z))
            truck.rod(METAL, p, add(p, (j * 0.006, 0.0, 0.0)), 0.006, STEEL, 6)


def propeller():
    pivot = (0.0, 0.0, -2.30)
    hub = Part("prop", origin=pivot)
    # Polished spinner blends forward into the pointed nose.
    hub.revolve(
        METAL,
        pivot,
        Z,
        [
            (-0.187, 0.005),
            (-0.18, 0.032),
            (-0.165, 0.052),
            (-0.131, 0.080),
            (-0.077, 0.105),
            (-0.036, 0.118),
            (0.03, 0.127),
            (0.071, 0.127),
        ],
        CHROME,
        40,
    )
    hub.revolve(ENAMEL, pivot, Z, [(0.062, 0.132), (0.073, 0.132)], DARK, 40)
    blade = Part("blades", hub, pivot)
    for side in (-1, 1):
        blade.rod(METAL, pivot, (0.0, side * 0.155, -2.30), 0.052, STEEL, 16)
        # span, chord, depth, twist in degrees, sweep
        stations = [
            (0.109, 0.087, 0.083, 42.0, 0.0),
            (0.157, 0.111, 0.057, 39.0, 0.005),
            (0.265, 0.147, 0.038, 33.0, 0.009),
            (0.398, 0.155, 0.026, 27.0, 0.008),
            (0.559, 0.143, 0.021, 21.0, 0.003),
            (0.735, 0.12, 0.016, 17.0, -0.006),
            (0.826, 0.104, 0.014, 14.0, -0.013),
            (0.868, 0.098, 0.013, 13.0, -0.016),
            (0.886, 0.095, 0.012, 12.0, -0.017),
            (0.942, 0.081, 0.010, 11.0, -0.019),
            (0.961, 0.048, 0.008, 10.0, -0.016),
            (0.965, 0.005, 0.005, 10.0, -0.016),
        ]

        def ring(frame, side=side):
            span, chord, depth, angle, sweep = frame
            theta = radians(angle)
            result = []
            for i in range(16):
                a = i * pi / 8
                x = 0.5 * chord * cos(a)
                z = 0.5 * depth * sin(a)
                result.append(
                    (
                        side * (sweep + x * cos(theta) + z * sin(theta)),
                        side * span,
                        -2.30 + z * cos(theta) - x * sin(theta),
                    )
                )
            return result

        for start, end, c in ((0, 6, BLACK), (6, 7, BONE), (7, 8, BLACK), (8, 11, COPPER)):
            frames = stations[start : end + 1]
            grid = [ring(q) for q in frames]
            blade.patch(
                ENAMEL,
                grid,
                lambda j, i, p, side=side, frames=frames: sub(p, (side * frames[j][-1], p[1], -2.3)),
                c,
                wrap=True,
            )
        for i in range(6):
            t = (i + 0.5) * pi / 3
            hub.bead(METAL, (0.127 * cos(t), 0.127 * sin(t), -2.264), (0.005, 0.005, 0.005), ALU, 7, 4)
