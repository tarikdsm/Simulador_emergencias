# SPDX-License-Identifier: GPL-3.0-only
"""Upper arms, forearms, wristwatch and hands fitted to PT-SDV flight controls."""

from math import cos, pi, sin, sqrt

from mesh import Part, X, Y, add, cross, dot, mix, mul, norm, sub
from pilot_geometry import (
    GOLD,
    NAVY,
    SATIN,
    SHAWL,
    SHIRT,
    SKIN,
    STEEL,
    TAN,
    Shape,
    mm,
    shaded,
)

# The origin is at the centre of the object being held. Wrists, elbows and
# shoulders become GLB nodes, so Godot can read the rest pose unambiguously.
GRIP = [(-387, -17, -493), (-19, -113, -612)]
OFFSET = [(-15, -17, 78), (10, 26, 92)]
SHOULDER = [(-402, 302, -65), (-68, 302, -84)]
UPPER = 318
LOWER = 294


def rest_elbow(shoulder, wrist, left):
    d = sub(wrist, shoulder)
    length = sqrt(dot(d, d))
    axis = norm(d)
    hint = (-0.04 if left else 0.27, -1.0, 0.31)
    outward = norm(sub(hint, mul(axis, dot(hint, axis))))
    along = (UPPER**2 - LOWER**2 + length**2) / (2 * length)
    bend = sqrt(UPPER**2 - along**2)
    return add(add(shoulder, mul(axis, along)), mul(outward, bend))


def fingers_left(s):
    # The index finger and little finger wrap the narrower ends of the grip.
    s.sweep(
        [
            (-15, -17, 93, 12, 16),
            (-16, -16, 74, 26, 30),
            (-16, -9, 55, 25, 36),
            (-19, -3, 32, 23, 41),
            (-28, -1, 11, 16, 41),
            (-30, 0, -5, 12, 36),
            (-26, 0, -19, 4, 26),
        ],
        SKIN,
        n=19,
    )
    for k, (row, r) in enumerate(((29, 10.3), (10, 10.6), (-9, 9.6), (-27, 8.4))):
        path = [
            (-26, 11, r * 1.18),
            (-32, -5, r * 1.12),
            (-29, -18, r),
            (-17, -29, r * 0.94),
            (-2, -32, r * 0.89),
            (11, -29, r * 0.86),
            (19, -22, r * 0.81),
            (22, -15, r * 0.71),
            (22, -12, 1),
        ]
        s.sweep(
            [(x - k * 0.59, row + sin(i * 0.45) * 1.66, z + k * 0.97, a) for i, (x, z, a) in enumerate(path)],
            TAN if k == 0 else SKIN,
            n=9,
            reference=Y,
        )
        s.bead((25.3 - k * 0.59, row + 1, -19 + k * 0.97), (3.1, 4.8, 5.6), "d79577", 8, 5)
    # Thenar eminence and thumb laid on the PTT side, below the button.
    s.sweep(
        [
            (-12, -7, 58, 12),
            (-4, 4, 45, 18),
            (5, 14, 38, 17),
            (18, 20, 29, 13),
            (23, 24, 19, 11),
            (28, 28, 8, 10),
            (29, 28, 0, 9),
            (28, 28, -6, 3),
        ],
        TAN,
        n=12,
        reference=Y,
    )
    s.bead((36, 28, 2), (2.7, 6.3, 7.1), "da9a7f", 8, 5)


def fingers_right(s):
    # The heel of the palm rests against the black throttle knob. All four
    # fingers curl over the rim on the panel side of the knob.
    s.sweep(
        [
            (10, 26, 108, 13, 11),
            (10, 26, 90, 30, 24),
            (9, 27, 68, 32, 25),
            (8, 31, 44, 39, 23),
            (6, 35, 24, 42, 20),
            (4, 34, 10, 41, 17),
            (4, 33, 1, 28, 12),
        ],
        SKIN,
        n=18,
    )
    for j, (x, r) in enumerate([(-24, 10), (-5, 10.5), (13, 9.6), (30, 8.4)]):
        path = [
            (36, 29, r),
            (36, 12, r * 1.13),
            (33, -6, r),
            (26, -17, r),
            (15, -23, r * 0.96),
            (3, -25, r * 0.92),
            (-6, -24, r * 0.81),
            (-13, -21, r * 0.64),
            (-16, -20, 0.9),
        ]
        s.sweep(
            [
                (x + (3 * j - 4) * sin(0.33 * i), y + (j - 1) * -2.6, z, r0)
                for i, (y, z, r0) in enumerate(path)
            ],
            SKIN,
            n=9,
        )
        s.bead((x + (3 * j - 4) * 0.95, -5 + (j - 1) * -2.6, -30), (4.2, 5.9, 2.4), "ce8e70", 9, 4)
    s.sweep(
        [
            (-4, 23, 61, 10),
            (-15, 12, 42, 18),
            (-22, -2, 32, 17),
            (-21, -16, 21, 13),
            (-14, -25, 13, 11),
            (-3, -30, 7, 10),
            (5, -31, 3, 8),
            (10, -31, 2, 3),
        ],
        TAN,
        n=12,
        reference=Y,
    )
    s.bead((0, -39, 4), (7.2, 3.2, 5.8), "dca085", 9, 5)


def sleeve(s, a, b):
    def point(t):
        return mix(a, b, t)

    s.sweep(
        [
            (*point(t), x, y)
            for t, x, y in [
                (0.34, 48, 52),
                (0.51, 49, 56),
                (0.62, 45, 54),
                (0.71, 41, 45),
                (0.79, 37, 40),
                (0.91, 35, 41),
                (1, 34, 36),
                (1.07, 28, 28),
                (1.113, 7, 9),
            ]
        ],
        lambda j, i, p: shaded(SKIN, 0.73 + min(0.28, j / 28.0)),
        n=16,
    )
    s.sweep(
        [
            (*point(t), x, y)
            for t, x, y in [
                (-0.185, 14, 22),
                (-0.16, 37, 47),
                (-0.09, 56, 65),
                (0.0, 64, 72),
                (0.11, 68, 74),
                (0.22, 67, 71),
                (0.3, 64, 64),
                (0.33, 59, 64),
                (0.38, 64, 67),
                (0.45, 57, 59),
                (0.51, 59, 64),
                (0.566, 61, 64),
                (0.58, 59, 62),
                (0.581, 47, 56),
            ]
        ],
        lambda j, i, p: shaded(SHIRT, 0.85 + 0.052 * sin(j * 0.56) + 0.06 * cos(i * pi / 2 + j * 0.57)),
        n=22,
        wrinkle=0.052,
    )
    arm = norm(sub(b, a))
    side = norm(cross(arm, X))
    across = norm(cross(side, arm))
    s.wire(
        [
            add(point(0.545), add(mul(across, 61 * cos(i * pi / 10)), mul(side, 65 * sin(i * pi / 10))))
            for i in range(20)
        ],
        1.2,
        SHAWL,
        5,
        closed=True,
    )


def forearm(s, a, b, left):
    def point(t):
        return mix(a, b, t)

    s.sweep(
        [
            (*point(t), x, y)
            for t, x, y in [
                (-0.122, 9, 9),
                (-0.102, 23, 23),
                (-0.053, 33, 34),
                (0.018, 35, 35),
                (0.13, 40, 38),
                (0.27, 41, 39),
                (0.46, 38, 35),
                (0.61, 32, 32),
                (0.78, 27, 29),
                (0.89, 24, 28),
                (0.97, 24, 29),
                (1.03, 24, 25),
                (1.063, 14, 15),
            ]
        ],
        lambda j, i, p: shaded(SKIN, 0.93 + 0.08 * cos(i * pi / 8 + 0.3)),
        n=16,
    )
    if not left:
        return
    # Strap and brushed case on the dorsal (outboard) side of the left wrist.
    t = norm(sub(b, a))
    n = norm(cross(t, Y))
    v = norm(cross(t, n))
    out = mul(n, -1.0)
    s.sweep(
        [(*point(u), r, r + 2) for u, r in ((0.79, 25), (0.794, 30), (0.865, 29), (0.87, 24))],
        "382c29",
        n=17,
        steps=1,
    )
    dial = add(point(0.83), mul(out, 27))

    def d(x, y, z):
        return add(dial, add(mul(t, x), add(mul(v, y), mul(out, z))))

    s.rod(d(0, 0, -5), d(0, 0, 5), 19.7, STEEL, 24, SATIN)
    s.rod(d(0, 0, 5), d(0, 0, 6), 17.5, NAVY, 24, SATIN)
    for i in range(12):
        a0 = i * pi / 6
        s.rod(d(13 * cos(a0), 13 * sin(a0), 6.4), d(16 * cos(a0), 16 * sin(a0), 6.4), 0.7, STEEL, 5)
    for x, y in [(5, 7), (-12, 5)]:
        s.rod(d(0, 0, 7), d(x, y, 7), 1.12, GOLD, 6)
    s.rod(d(0, -18, 0), d(0, -22, 0), 3.4, STEEL, 7, SATIN)


def build_arms():
    for i, side in enumerate(("l", "r")):
        anchor = GRIP[i]
        shoulder = SHOULDER[i]
        wrist = add(anchor, OFFSET[i])
        elbow = rest_elbow(shoulder, wrist, i == 0)
        sleeve(Shape(Part("arm_" + side, origin=mm(shoulder))), shoulder, elbow)
        forearm(Shape(Part("forearm_" + side, origin=mm(elbow))), elbow, wrist, i == 0)
        hand = Part("hand_" + side, origin=mm(anchor))
        Part("wrist_" + side, hand, mm(wrist))
        (fingers_left if i == 0 else fingers_right)(Shape(hand, anchor))
