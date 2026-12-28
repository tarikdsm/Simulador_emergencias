# SPDX-License-Identifier: GPL-3.0-only
"""Sewn and anatomical surfaces in millimetres; only Part receives metres."""

from math import cos, sin, tau

from mesh import O, X, Y, Z, add, cross, dot, material, mul, norm, rgb, sub

BODY = (-235, 0, 0)
HEAD = (-242, 545, -64)
HIP = (-235, -56, -41)
NECK = (-242, 421, -36)
CLOTH = material("Twil", rough=0.76)
SATIN = material("Brushed", rough=0.31, metal=0.56)
GLASS = material("Polaroid", rough=0.104, metal=0.44)
SKIN = "b47251"
TAN = "c8835f"
SHADE = "8d4d39"
PORCELAIN = "f5f2de"
SHIRT = "ececdd"
SHAWL = "bdbeb8"
NAVY = "173541"
GOLD = "dcaa60"
FOAM = "222323"
GUN = "4f5450"
STEEL = "c9d0c7"


def mm(p):
    return mul(p, 0.001)


def shaded(color, k):
    return mul(rgb(color), k)


def sat(x):
    return max(0.0, min(1.0, x))


def curve(points, steps=2, closed=False):
    """Uniform cubic cardinal spline, including all knots, no duplicate seam."""
    if steps < 2:
        return points

    def get(i):
        return points[i % len(points) if closed else max(0, min(len(points) - 1, i))]

    result = []
    for i in range(len(points) - int(not closed)):
        for t in (j / steps for j in range(steps)):
            row = []
            for a, b, c, d in zip(get(i - 1), get(i), get(i + 1), get(i + 2)):
                row.append(
                    b + 0.5 * t * (c - a + t * (2 * a - 5 * b + 4 * c - d + t * (3 * b - 3 * c + d - a)))
                )
            result.append(tuple(row))
    if not closed:
        result.append(points[-1])
    return result


class Shape:
    """All helpers work in the local coordinate frame set by centre."""

    def __init__(self, part, centre=O):
        self.p = part
        self.centre = centre

    def q(self, p):
        return mm(add(p, self.centre))

    def bead(self, p, size, color, n=14, k=7, basis=(X, Y, Z), m=CLOTH):
        self.p.bead(m, self.q(p), mm(size), color, n, k, basis)

    def box(self, p, size, color, r=0, basis=(X, Y, Z), m=CLOTH):
        self.p.box(m, self.q(p), mm(size), color, 0.001 * r, basis, 1)

    def rod(self, p, q, r, c, n=10, m=CLOTH, end=None):
        self.p.rod(m, self.q(p), self.q(q), 0.001 * r, c, n, None if end is None else 0.001 * end)

    def wire(self, points, r, c, n=6, m=CLOTH, closed=False, steps=1):
        path = curve(points, steps, closed)
        self.p.tube(m, [self.q(p) for p in path], r * 0.001, c, n, closed)

    def patch(self, grid, out, c, m=CLOTH, closed=False):
        self.p.patch(m, [[self.q(p) for p in row] for row in grid], out, c, wrap=closed)

    def sweep(self, path, c, m=CLOTH, n=14, steps=2, reference=X, wrinkle=0.0):
        """Rings of changing radii perpendicular to a centreline.

        The reference vector determines the axis along which the first
        radius lies. Parallel transport avoids odd twists near a bend.
        """
        sections = curve(path, steps)
        centers = [p[:3] for p in sections]
        grid = []
        across = reference
        for j, p in enumerate(centers):
            prev = centers[max(j - 1, 0)]
            after = centers[min(j + 1, len(centers) - 1)]
            axis = norm(sub(after, prev))
            across = norm(sub(across, mul(axis, dot(axis, across))))
            up = cross(axis, across)
            a = sections[j][3]
            b = sections[j][4] if len(sections[j]) > 4 else a
            row = []
            for i in range(n):
                t = tau * i / n
                ripple = 1.0 + wrinkle * (0.5 * sin(5 * t + j * 0.91) + 0.5 * sin(7 * t - j * 0.26))
                row.append(add(p, mul(add(mul(across, a * cos(t)), mul(up, b * sin(t))), ripple)))
            grid.append(row)
        self.patch(grid, lambda j, i, p: sub(p, self.q(centers[j])), c, m, True)
        for k, sign in [(0, -1), (-1, 1)]:
            outward = sub(centers[k], centers[k - sign])
            color = c(k, 0, self.q(centers[k])) if callable(c) else c
            self.p.face(m, [self.q(p) for p in grid[k]], outward, color)
        return grid

    def web(self, path, w, color, ref=Z, edge=None, thickness=2.5, steps=2):
        """Seatbelt or seam with parallel selvedges following an open path."""
        centers = curve(path, steps)
        bands = [[], []]
        normals = []
        for i, p in enumerate(centers):
            d = norm(sub(centers[min(i + 1, len(centers) - 1)], centers[max(0, i - 1)]))
            e = norm(cross(ref, d))
            normal = norm(cross(d, e))
            normals.append(normal)
            for k in [0, 1]:
                bands[k].append([add(add(p, mul(e, s * w)), mul(normal, k * thickness)) for s in (-0.5, 0.5)])
        for k in [0, 1]:
            self.patch(bands[k], lambda j, i, p, k=k: mul(normals[j], 2 * k - 1), color)
        for k in [0, 1]:
            path = [row[k] for row in bands[0]]
            self.wire(path, thickness * 0.58, edge if edge else color, n=5)
        return bands
