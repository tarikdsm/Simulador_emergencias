# SPDX-License-Identifier: GPL-3.0-only
"""Mesh authoring primitives. All dimensions in m, +Y up, -Z forward.

All vertices are specified in the same coordinate system as sim/API.md, even
when their parent moves. The GLB writer puts the origin at each part's pivot.
A single material batch can contain many unrelated components.
"""

import array
import json
import sys
from collections import defaultdict
from functools import lru_cache
from math import cos, pi, sin, sqrt, tau
from pathlib import Path
from struct import pack

ART = Path(__file__).resolve().parents[2] / "game" / "art" / "plane"
O = (0.0, 0.0, 0.0)
X, Y, Z = (1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0)
WHITE = (1.0, 1.0, 1.0)
MATS = {}
PARTS = {}


def add(a, b):
    return a[0] + b[0], a[1] + b[1], a[2] + b[2]


def sub(a, b):
    return a[0] - b[0], a[1] - b[1], a[2] - b[2]


def mul(a, k):
    return a[0] * k, a[1] * k, a[2] * k


def mix(a, b, t):
    return add(a, mul(sub(b, a), t))


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def norm(a):
    n = dot(a, a)
    return mul(a, 1 / sqrt(n)) if n > 1.0e-26 else Y


@lru_cache(None)
def rgb(color):
    """sRGB hex to linear RGB."""
    if not isinstance(color, str):
        return color

    def linear(v):
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4

    return tuple(linear(n / 255.0) for n in bytes.fromhex(color.strip("#")))


def axes(n):
    a = norm(cross(Y if abs(n[1]) < 0.98 else Z, n))
    return a, cross(n, a)


def material(name, color="ffffff", rough=0.45, metal=0.0, alpha=1.0, light=0.0, texture=None, double=False):
    base = rgb(color)
    val = {
        "name": name,
        "pbrMetallicRoughness": {
            "baseColorFactor": (*base, alpha),
            "roughnessFactor": rough,
            "metallicFactor": metal,
        },
    }
    if texture:
        val["uri"] = texture
    if double:
        val["doubleSided"] = True
    if alpha < 1:
        val["alphaMode"] = "BLEND"
    if light:
        val["emissiveFactor"] = mul(base, light)
    MATS[name] = val
    return name


class Batch:
    def __init__(self):
        self.vertices = []
        self.indices = []

    def put(self, p, n, uv, c):
        self.vertices.append((p, n, uv, c))
        return len(self.vertices) - 1

    def tri(self, a, b, c):
        va, vb, vc = (self.vertices[i] for i in (a, b, c))
        product = cross(sub(vb[0], va[0]), sub(vc[0], va[0]))
        if dot(product, product) < 1e-24:
            return
        # Both handednesses occur on mirrored wings. Pick the side indicated
        # by the authored normals, independent of the parameter orientation.
        if dot(product, add(add(va[1], vb[1]), vc[1])) < 0.0:
            b, c = c, b
        self.indices.extend((a, b, c))

    def quad(self, a, b, c, d):
        self.tri(a, b, c)
        self.tri(a, c, d)


class Part:
    def __init__(self, name, parent=None, origin=O):
        assert name not in PARTS, name
        self.name = name
        self.parent = parent
        self.origin = origin
        self.groups = defaultdict(Batch)
        PARTS[name] = self

    def face(self, m, pts, n, c=WHITE, uv=None):
        """Flat convex face, arbitrary corner count, facing the given normal."""
        g = self.groups[m]
        n = norm(n)
        ii = [g.put(p, n, uv[i] if uv else (0.0, 0.0), rgb(c)) for i, p in enumerate(pts)]
        for i in range(2, len(ii)):
            g.tri(ii[0], ii[i - 1], ii[i])

    def patch(self, m, grid, outside, c=WHITE, uv=None, wrap=False, normals=None):
        """Loft consecutive rings with shared smooth normals.

        'outside' selects the normal at each vertex, computed if no explicit
        field is supplied. A closed ring does not duplicate its last point.
        """
        g = self.groups[m]
        v = len(grid)
        u = len(grid[0])
        prev = None
        for j, row in enumerate(grid):
            curr = []
            for i, p in enumerate(row):
                if normals:
                    n = norm(normals(j, i, p))
                else:
                    a = row[(i - 1) % u if wrap else max(i - 1, 0)]
                    b = row[(i + 1) % u if wrap else min(i + 1, u - 1)]
                    d = grid[max(j - 1, 0)][i]
                    e = grid[min(j + 1, v - 1)][i]
                    # Angle-weighted sum reduces shading kinks at tight fillets.
                    ds = add(norm(sub(p, a)), norm(sub(b, p))) if wrap or i not in (0, u - 1) else sub(b, a)
                    dt = add(norm(sub(p, d)), norm(sub(e, p))) if j not in (0, v - 1) else sub(e, d)
                    n = norm(cross(ds, dt))
                    target = outside(j, i, p) if callable(outside) else outside
                    if dot(n, target) < 0:
                        n = mul(n, -1.0)
                curr.append(
                    g.put(p, n, uv(j, i, p) if uv else (0.0, 0.0), rgb(c(j, i, p) if callable(c) else c))
                )
            if prev:
                for i in range(0 if wrap else 1, u):
                    g.quad(prev[i - 1], prev[i], curr[i], curr[i - 1])
            prev = curr

    def box(self, m, center, size, c=WHITE, r=0.0, basis=(X, Y, Z), steps=2):
        """Box or rounded rectangular solid with analytical bevel normals."""
        half = mul(size, 0.5)
        r = min(r, min(half) * 0.99)

        def orient(q):
            return add(add(mul(basis[0], q[0]), mul(basis[1], q[1])), mul(basis[2], q[2]))

        for k in range(3):
            for s in (-1, 1):
                i = (k + 1) % 3
                j = (k + 2) % 3
                grid = []
                normals = []

                def bounds(d):
                    if not r:
                        return [-half[d], half[d]]
                    f = [half[d] - r + t * r / steps for t in range(steps + 1)]
                    return [-v for v in reversed(f)] + f

                for b in bounds(j):
                    row = []
                    dirs = []
                    for a in bounds(i):
                        q = [0.0, 0.0, 0.0]
                        q[i], q[j], q[k] = a, b, s * half[k]
                        inner = [max(r - h, min(h - r, t)) for t, h in zip(q, half)]
                        n = norm(sub(q, inner)) if r else mul((X, Y, Z)[k], s)
                        row.append(add(center, orient(add(inner, mul(n, r)))))
                        dirs.append(orient(n))
                    grid.append(row)
                    normals.append(dirs)
                self.patch(m, grid, O, c, normals=lambda y, x, p, normals=normals: normals[y][x])

    def revolve(self, m, pivot, axis, profile, c=WHITE, n=24, cap=True):
        """Lathed part. Pairs (distance along axis, radius) from bottom to top."""
        axis = norm(axis)
        a, b = axes(axis)
        ring = [add(mul(a, cos(tau * i / n)), mul(b, sin(tau * i / n))) for i in range(n)]
        grid = [[add(add(pivot, mul(axis, z)), mul(q, r)) for q in ring] for z, r in profile]

        def normal(j, i, p):
            def direction(k):
                return norm((profile[k][0] - profile[k - 1][0], profile[k - 1][1] - profile[k][1], 0.0))

            axial, radial, _ = (
                direction(1)
                if j == 0
                else direction(j)
                if j == len(grid) - 1
                else add(direction(j), direction(j + 1))
            )
            return add(mul(ring[i], axial), mul(axis, radial))

        self.patch(m, grid, None, c, wrap=True, normals=normal)
        if cap:
            self.face(m, grid[0], mul(axis, -1), c)
            self.face(m, grid[-1], axis, c)

    def rod(self, m, a, b, r, c=WHITE, n=12, end=None):
        d = sub(b, a)
        self.revolve(m, a, norm(d), [(0.0, r), (sqrt(dot(d, d)), r if end is None else end)], c, n)

    def bead(self, m, center, radii, c=WHITE, n=16, k=8, basis=(X, Y, Z)):
        """Ellipsoid with poles on the third basis vector."""

        def pt(lat, lon):
            return (cos(lat) * cos(lon), cos(lat) * sin(lon), sin(lat))

        def orient(q):
            return add(add(mul(basis[0], q[0]), mul(basis[1], q[1])), mul(basis[2], q[2]))

        qs = [[pt(pi * (j / k - 0.5), tau * i / n) for i in range(n)] for j in range(k + 1)]
        grid = [[add(center, orient(tuple(a * b for a, b in zip(q, radii)))) for q in row] for row in qs]
        self.patch(
            m,
            grid,
            None,
            c,
            wrap=True,
            normals=lambda j, i, p: orient(tuple(a / b for a, b in zip(qs[j][i], radii))),
        )

    def tube(self, m, path, r, c=WHITE, n=8, closed=False):
        """Swept tube with parallel transported local coordinate frame."""
        grid = []
        dirs = []
        a = None
        for i, p in enumerate(path):
            t0 = norm(sub(p, path[i - 1])) if i or closed else O
            t1 = norm(sub(path[(i + 1) % len(path)], p)) if i < len(path) - 1 or closed else O
            t = norm(add(t0, t1))
            if a is None:
                a, b = axes(t)
            else:
                a = norm(sub(a, mul(t, dot(t, a))))
                b = cross(t, a)
            dirs.append([add(mul(a, cos(tau * u / n)), mul(b, sin(tau * u / n))) for u in range(n)])
            grid.append([add(p, mul(q, r)) for q in dirs[-1]])
        if closed:
            grid.append(grid[0])
            dirs.append(dirs[0])
        self.patch(m, grid, None, c, wrap=True, normals=lambda j, i, p: dirs[j][i])

    def disc(self, m, center, r, c=WHITE, n=48, uv=None):
        theta = [tau * i / n for i in range(n)]
        pts = [add(center, (r * cos(t), r * sin(t), 0.0)) for t in theta]
        coords = [uv(cos(t), sin(t)) for t in theta] if uv else None
        self.face(m, pts, Z, c, coords)

    def plate(self, m, center, w, h, uv=(0.0, 0.0, 1.0, 1.0), c=WHITE, across=X, up=Y):
        p = [
            add(center, add(mul(across, s * w / 2), mul(up, t * h / 2)))
            for s, t in ((-1, 1), (1, 1), (1, -1), (-1, -1))
        ]
        l, t, r, b = uv
        self.face(m, p, cross(across, up), c, [(l, t), (r, t), (r, b), (l, b)])


def write_glb(path, scene_name="PT_SDV"):
    doc = {
        "asset": {
            "version": "2.0",
            "generator": "Serra do Vento / tools/aircraft",
            "copyright": "GPL-3.0-only",
        },
        "scene": 0,
        "scenes": [{"name": scene_name, "nodes": []}],
        "nodes": [],
        "meshes": [],
        "accessors": [],
        "buffers": [],
        "bufferViews": [],
        "materials": [],
        "images": [],
        "textures": [],
    }
    buf = bytearray()
    matids = {}
    for name, src in MATS.items():
        if not any(name in part.groups for part in PARTS.values()):
            continue
        m = src.copy()
        if "uri" in m:
            tex = {"index": len(doc["textures"])}
            doc["textures"].append({"source": len(doc["images"])})
            doc["images"].append({"uri": m.pop("uri")})
            m["pbrMetallicRoughness"]["baseColorTexture"] = tex
            if "emissiveFactor" in m:
                m["emissiveTexture"] = tex
        matids[name] = len(doc["materials"])
        doc["materials"].append(m)

    def accessor(data, kind="VEC3", codec="f", pos=False):
        n = {"VEC3": 3, "VEC2": 2, "SCALAR": 1}[kind]
        values = array.array(codec, data)
        if sys.byteorder != "little":
            values.byteswap()
        byt = values.tobytes()
        spec = {
            "bufferView": len(doc["bufferViews"]),
            "type": kind,
            "count": len(values) // n,
            "componentType": {"f": 5126, "I": 5125, "H": 5123}[codec],
        }
        if pos:
            spec.update(min=[min(values[i::3]) for i in range(3)], max=[max(values[i::3]) for i in range(3)])
        doc["bufferViews"].append(
            {
                "buffer": 0,
                "byteOffset": len(buf),
                "byteLength": len(byt),
                "target": 34963 if codec != "f" else 34962,
            }
        )
        buf.extend(byt)
        buf.extend(bytes((-len(buf)) % 4))
        doc["accessors"].append(spec)
        return len(doc["accessors"]) - 1

    ntris = 0
    ids = {}
    for p in PARTS.values():
        node = {"name": p.name, "translation": sub(p.origin, p.parent.origin if p.parent else O)}
        ids[p.name] = len(doc["nodes"])
        doc["nodes"].append(node)
        if p.parent:
            doc["nodes"][ids[p.parent.name]].setdefault("children", []).append(ids[p.name])
        else:
            doc["scenes"][0]["nodes"].append(ids[p.name])
        primitives = []
        for m, g in p.groups.items():
            if not g.indices:
                continue
            v = g.vertices
            attrs = {
                "POSITION": accessor((f for a in v for f in sub(a[0], p.origin)), pos=True),
                "NORMAL": accessor(f for a in v for f in a[1]),
            }
            if "uri" in MATS[m] or any(a[2] != (0.0, 0.0) for a in v):
                attrs["TEXCOORD_0"] = accessor((f for a in v for f in a[2]), "VEC2")
            if any(a[3] != WHITE for a in v):
                attrs["COLOR_0"] = accessor(f for a in v for f in a[3])
            indices = accessor(g.indices, "SCALAR", "H" if len(v) < 65536 else "I")
            primitives.append({"attributes": attrs, "indices": indices, "material": matids[m]})
            ntris += len(g.indices) // 3
        if primitives:
            node["mesh"] = len(doc["meshes"])
            doc["meshes"].append({"name": p.name, "primitives": primitives})
    doc["buffers"].append({"byteLength": len(buf)})
    raw = json.dumps(doc, separators=(",", ":")).encode()
    raw += b" " * ((-len(raw)) % 4)
    # Each chunk starts with a 32-bit length followed by its ASCII type.
    glb = (
        pack("<4sII", b"glTF", 2, len(raw) + len(buf) + 28)
        + pack("<I4s", len(raw), b"JSON")
        + raw
        + pack("<I4s", len(buf), b"BIN\0")
        + buf
    )
    path.write_bytes(glb)
    print(f"{path.name}: {len(PARTS)} nodes / {ntris:,} triangles / {len(glb) / 1048576:.2f} MiB")
