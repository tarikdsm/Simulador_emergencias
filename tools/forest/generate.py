"""Original procedural Atlantic forest assets. Run with python tools/forest/generate.py.

Generates textured, branching meshes and projects the intermediate geometry
from eight azimuths and six elevations. Uses NumPy and OpenCV.
"""
from math import cos, pi, sin, sqrt, tau
from pathlib import Path
from random import Random
import struct

import cv2
import numpy as np

OUT = Path(__file__).resolve().parents[2] / "game/art/forest"
TILE = 512
VIEW = 128
AZIMUTHS = 8
ELEVATIONS = 6
FRAME = 1.52
PAD = 0.025
NAMES = ("araucaria", "eucalyptus", "canela", "angico")
FOLIAGE = ((66, 88, 54), (99, 116, 78), (88, 112, 59), (108, 125, 63))
BARK = ((94, 78, 59), (155, 143, 120), (106, 89, 72), (122, 108, 81))
UP = np.array([0., 1., 0.])


def unit(v):
    return v / max(1e-9, np.linalg.norm(v))


def radial(a):
    return np.array([cos(a), 0., sin(a)])


def color(rgb, value):
    return tuple(min(255, int(x * value)) for x in rgb) + (255,)


def leaf(canvas, origin, a, length, width, rgb):
    """A tapered leaf with an asymmetrical midrib, defined around its stem."""
    x, y = origin
    dx, dy = cos(a) * length, sin(a) * length
    ox, oy = -sin(a) * width, cos(a) * width
    points = np.array([(x, y), (x + dx * .3 + ox, y + dy * .3 + oy),
                       (x + dx * .7 + ox * .7, y + dy * .7 + oy * .7),
                       (x + dx, y + dy), (x + dx * .6 - ox, y + dy * .6 - oy),
                       (x + dx * .18 - ox * .55, y + dy * .18 - oy * .55)], np.int32)
    cv2.fillConvexPoly(canvas, points, rgb)
    if length > 29:
        cv2.line(canvas, (int(x), int(y)), (int(x + dx * .85), int(y + dy * .85)),
                 color(rgb[:3], 1.18), 1)


def branch(species, variant):
    rng = Random(291 + species * 43 + variant * 107)
    image = np.zeros((TILE, TILE, 4), np.uint8)
    palette = FOLIAGE[species]
    # Primary, secondary and terminal stems. Different foliage aspect ratios
    # give the eucalyptus its hanging leaves and araucaria its needle sprays.
    stems = []
    for j in range(6):
        x0, y0 = (255, 495)
        x1 = 82 + j * 70 + rng.uniform(-18, 18)
        y1 = 65 + abs(2.5 - j) ** 2 * 26 + rng.uniform(-25, 28)
        stems.append((x0, y0, x1, y1))
    for x, y, u, v in stems:
        cv2.line(image, (x, y), (int(u), int(v)), color(BARK[species], .9), 5)
        for n in range(2, 12):
            t = n / 12
            px, py = x + (u - x) * t, y + (v - y) * t
            sign = 1 if n % 2 else -1
            angle = -pi / 2 + sign * rng.uniform(.6, 1.6)
            length = rng.uniform(48, 113)
            x2 = np.clip(px + cos(angle) * length, 58, 454)
            y2 = np.clip(py + sin(angle) * length, 68, 440)
            cv2.line(image, (int(px), int(py)), (int(x2), int(y2)), color(BARK[species], .85), 2)
            for k in range((29, 19, 18, 22)[species]):
                f = rng.uniform(.08, 1.1)
                start = px + (x2 - px) * f, py + (y2 - py) * f
                a = angle + (-1 if k % 2 else 1) * rng.uniform(.25, 1.48)
                if species == 1:
                    a = pi / 2 + rng.uniform(-1.08, 1.08)
                size = rng.uniform(.48, 1) * (35, 54, 42, 32)[species]
                width = size * (.087, .10, .275, .237)[species]
                rgb = color(palette, rng.uniform(.61, 1.45) * (.77 + .37 * f))
                leaf(image, start, a, size, width, rgb)
    return image


def crown(species):
    """Composite crown lobes for the intermediate silhouette, no source photos."""
    rng = Random(193 + species * 599)
    tile = np.zeros((TILE, TILE, 4), np.uint8)
    for j in range(34):
        a = j * 2.399 + rng.uniform(-.25, .25)
        r = sqrt(rng.random()) * (155 + 29 * sin(3 * a + species))
        center = (255 + cos(a) * r, 253 + sin(a) * r)
        size = min(rng.uniform(57, 101), 234 - r)
        value = rng.uniform(.69, 1.2) * (1.29 - .52 * center[1] / TILE)
        for k in range(156):
            b = rng.random() * tau
            rr = rng.uniform(0, size)
            xy = (center[0] + rr * cos(b), center[1] + rr * sin(b))
            brightness = value * rng.uniform(.66, 1.36) * (1. - .18 * sin(b))
            leaf(tile, xy, b, rng.uniform(10, 25), rng.uniform(3, 9), color(FOLIAGE[species], brightness))
    return tile


def bark(species):
    rng = np.random.default_rng(939 + species)
    tile = np.ones((TILE, TILE, 4), np.uint8) * 255
    v = np.ones((TILE, TILE))
    widths = (12, 35, 92, 234, TILE)
    for i, w in enumerate(widths):
        grain = rng.normal(0, .095, (max(3, int(w * .17)), w))
        v += cv2.resize(grain, (TILE, TILE), interpolation=cv2.INTER_CUBIC)
    grain = rng.random((TILE, TILE))
    v += (grain - .5) * .11
    tile[:, :, :3] = np.clip(v[:, :, None] * np.array(BARK[species]), 0, 255)
    return tile


def atlas():
    textures = np.zeros((4 * TILE, 4 * TILE, 4), np.uint8)
    for species in range(4):
        for i, image in enumerate([branch(species, 0), branch(species, 1), crown(species), bark(species)]):
            y, x = species * TILE, i * TILE
            textures[y:y + TILE, x:x + TILE] = image
    return textures


def undergrowth():
    """Periodic slopes and occlusion for a 246 m patch of mixed understorey."""
    rng = np.random.default_rng(4725)
    side = 1024
    # Painted into a periodic relief rather than extra stems. Large, loose
    # groups alternate with the smaller lobes of bushes around their edges.
    height = np.zeros((side, side), dtype=np.float32)
    for count, radius, elevation in ((1800, 23, 14), (3700, 11, 6)):
        for _ in range(count):
            group = rng.uniform(0, side, 2)
            span = rng.uniform(.55, 1.42) * radius
            peak = rng.uniform(.57, 1.34) * elevation
            for k in range(5):
                center = group + rng.normal(0, span * .44, 2)
                radii = span * rng.uniform(.33, .72, 2)
                altitude = peak * rng.uniform(.68, 1.)
                x, y = (np.arange(np.floor(c - r), np.ceil(c + r) + 1, dtype=int)
                        for c, r in zip(center, radii))
                d2 = ((x - center[0]) / radii[0]) ** 2 + ((y[:, None] - center[1]) / radii[1]) ** 2
                dome = altitude * np.sqrt(np.clip(1. - d2, 0, 1))
                indices = np.ix_(y % side, x % side)
                height[indices] = np.maximum(height[indices], dome)

    def blur(data, sigma):
        ext = int(4 * sigma)
        wrapped = np.pad(data, ext, mode="wrap")
        return cv2.GaussianBlur(wrapped, (0, 0), sigma)[ext:-ext, ext:-ext]

    # Rough silhouettes, no directional light baked into the colour.
    noise = rng.standard_normal(height.shape, dtype=np.float32)
    height = blur(height, 1.25) + .49 * noise + 2.7 * blur(noise, 1.1)
    surface = blur(height, .82)
    dx = np.roll(surface, 1, 1) - np.roll(surface, -1, 1)
    dz = np.roll(surface, 1, 0) - np.roll(surface, -1, 0)
    magnitude = np.sqrt(1. + dx * dx + dz * dz)
    shade = .50 + .041 * (height - blur(height, 7)) + .018 * (height - 5.)
    values = np.stack((dx / magnitude * .5 + .5, dz / magnitude * .5 + .5, shade), axis=2)
    rgb = np.clip(values * 255 + .5, 0, 255).astype(np.uint8)
    cv2.imwrite(str(OUT / "undergrowth.png"), cv2.cvtColor(rgb, cv2.COLOR_RGB2BGR))


class Mesh:
    """One ArrayMesh surface. The same UV atlas serves wood and foliage."""
    def __init__(self, species):
        self.species = species
        self.vertices = []
        self.normals = []
        self.uv = []
        self.tints = []
        self.faces = []

    def vertex(self, p, normal, tile, uv, value=1):
        self.vertices.append(p)
        self.normals.append(unit(normal))
        self.uv.append(((tile + PAD + uv[0] * (1 - 2 * PAD)) / 4,
                        (self.species + PAD + uv[1] * (1 - 2 * PAD)) / 4))
        self.tints.append(value)

    def limb(self, start, end, r0, r1, sides, value):
        axis = unit(end - start)
        u = unit(np.cross(axis, [1., 0., 0.] if abs(axis[0]) < .9 else UP))
        v = np.cross(axis, u)
        count = len(self.vertices)
        for i in range(sides + 1):
            a = tau * i / sides
            n = cos(a) * u + sin(a) * v
            self.vertex(start + n * r0, n, 3, (i / sides, 1.), value)
            self.vertex(end + n * r1, n, 3, (i / sides, 0.), value)
            if i < sides:
                j = count + i * 2
                self.faces.extend([(j, j + 1, j + 2), (j + 1, j + 3, j + 2)])

    def spray(self, center, u, v, tile, value, bent=True):
        count = len(self.vertices)
        for du, dv in [(-1, 1), (1, 1), (1, -1), (-1, -1)]:
            offset = u * du + v * dv
            n = unit(offset) * .83 + UP * .88 + unit(center * [1, 0, 1]) * .31
            self.vertex(center + offset, n, tile, ((du + 1) * .5, (1 - dv) * .5),
                        value * (.84 + .12 * dv))
        if bent:
            facing = UP + unit(center * [1, 0, 1]) * .30
            self.vertex(center + UP * np.linalg.norm(u) * .32, facing, tile, (.5, .5), value)
            for j in range(4):
                self.faces.append((count + j, count + (j + 1) % 4, count + 4))
        else:
            self.faces.extend([(count, count + 1, count + 2), (count, count + 2, count + 3)])

    def write(self, file):
        file.write(struct.pack("<II", len(self.vertices), len(self.faces) * 3))
        for data in [self.vertices, self.normals, self.uv, self.tints]:
            file.write(np.asarray(data, dtype="<f4").tobytes())
        file.write(np.asarray(self.faces, dtype="<i4").tobytes())


def tree(species):
    """Coordinates are normalized by height, from root flare to crown tip."""
    rng = Random(871 + species * 51)
    near = Mesh(species)
    mid = Mesh(species)
    radius = (.018, .013, .020, .019)[species]
    bend = radial(rng.random() * tau) * (.008, .026, .034, .031)[species]

    def trunk(y):
        return UP * y + bend * y * y

    def stem_radius(y):
        return radius * max(.19, 1 - y * .82) * (1.38 if y < .05 else 1.)

    path = [-.045, .037, .12, .23, .47, .68, .88]
    for y, h in zip(path, path[1:]):
        near.limb(trunk(y), trunk(h), stem_radius(y), stem_radius(h), 9, .85 if h > .5 else .98)
    for y, h in [(-.045, .46), (.46, .85)]:
        mid.limb(trunk(y), trunk(h), stem_radius(y), stem_radius(h), 4, .85)
    for i in range(7):
        near.limb(trunk(.051), radial(tau * i / 7) * rng.uniform(.034, .061) - UP * .014,
                  radius * .71, .003, 4, .69)

    count = (23, 19, 22, 20)[species]
    clusters = Random(746 + species * 465)
    for i in range(count):
        angle = i * 2.39996 + rng.uniform(-.28, .28)
        f = i / (count - 1)
        out, side = radial(angle), radial(angle + pi / 2)
        if species == 0:  # umbrella-like, upswept whorls
            tier = (i // 7) / 3
            y = .48 + tier * .34
            spread = (.286 * (1 - tier ** 1.52) + .02) * rng.uniform(.73, 1.20)
            tip = .696 + tier * .244 + rng.uniform(-.03, .032)
            cluster = rng.uniform(.081, .135)
            arch = -.055
        elif species == 1:  # slender trunk, irregular dangling sprays
            y = .30 + f * .48
            spread = (.144 * (1 - f ** 3) + .018) * rng.uniform(.49, 1.38)
            tip = .48 + f * .4 + rng.uniform(-.08, .055)
            cluster = rng.uniform(.072, .145)
            arch = .015
        elif species == 2:  # taller, with staggered secondary leaders
            y = .19 + f * .49
            spread = .272 * sqrt(max(.018, 1 - ((f - .38) * 1.64) ** 2))
            spread *= rng.uniform(.61, 1.12) * (.91 + .17 * cos(3 * angle))
            tip = .335 + f * .561 + rng.uniform(-.076, .072)
            cluster = rng.uniform(.112, .184)
            arch = -.026
        else:  # spreading, lower crown with gaps between the forks
            y = .145 + f * .43
            spread = .317 * (1 - .81 * f ** 3) * rng.uniform(.76, 1.12)
            spread *= .93 + .14 * sin(4 * angle + .41)
            tip = .448 + f * .39 + rng.uniform(-.095, .077) + .051 * cos(2 * angle)
            cluster = rng.uniform(.125, .180)
            arch = .047
        # Broader lateral growth closes gaps between adjacent tree crowns.
        # Keep the same stem, root flare and random sequence in both LODs.
        spread *= (1.17, 1.22, 1.30, 1.30)[species]
        cluster *= (1.12, 1.17, 1.25, 1.25)[species]
        start = trunk(y)
        end = trunk(tip) + out * spread
        end += radial(2.04 * species) * (.082 * f * f)
        elbow = start * .52 + end * .48 + side * rng.uniform(-.036, .036) + UP * arch
        thick = radius * (.4 if species == 0 else .56) * (1 - f * .59)
        # Round each elbow and offset the lateral branches into a shallow arc.
        knee = start * .17 + elbow * .66 + end * .17
        neck = elbow * .68 + start * .32
        wrist = elbow * .64 + end * .36
        near.limb(start, neck, thick, thick * .85, 5, .77)
        near.limb(neck, knee, thick * .85, thick * .74, 5, .74)
        near.limb(knee, wrist, thick * .74, thick * .59, 5, .71)
        near.limb(wrist, end, thick * .59, .0017, 4, .69)
        mid.limb(start, end, thick, .002, 3, .70)
        value = min(1., .72 + .34 * f + rng.uniform(-.075, .085)) * clusters.uniform(.83, 1.17)
        flat = (.52, 1.33, .98, .74)[species] * clusters.uniform(.86, 1.12)
        slope = sin(angle * 8) * .46 + (.2 if species == 0 else -.12)
        mid.spray(end, (out + UP * slope) * cluster,
                  (side + UP * cos(angle * 3) * .41) * cluster, 2, value)
        # Keep the upper spray curved, but avoid subdividing the two side
        # sprays which overlap each other and project into the same canopy.
        mid.spray(end - out * .19 * cluster, side * cluster,
                  UP * (flat * cluster) + out * cluster * .47, 2, value, False)
        mid.spray(end + side * .23 * cluster, out * cluster,
                  UP * (flat * cluster) - side * cluster * .54, 2, value, False)
        for k in range(5):
            a = angle + k * 1.2566
            vec = radial(a)
            fork = end + cluster * (vec * rng.uniform(.23, .59) + UP * rng.uniform(-.31, .31) * flat)
            near.limb(wrist * .37 + end * .63, fork, thick * .44, .00065, 3, .69)
            width = cluster * rng.uniform(.44, .67)
            n = radial(a + pi / 2)
            near.spray(fork, n * width, vec * width + UP * (.34 * flat * cluster), k % 2, value)
            near.spray(fork, vec * width, UP * (flat * width) + n * (.32 * cluster),
                       (k + 1) % 2, value)
            if k == 0:
                near.spray(fork, n * width, UP * (flat * width) - vec * (.34 * cluster),
                           k % 2, value)
    # The feet and main forks stay at the same heights in both meshes.
    # Compress only the upper sprays so a high shoot fits the surveyed tree.
    for level in (near, mid):
        scale = min(1., .30 / (max(point[1] for point in level.vertices) - .72))
        for point in level.vertices:
            if point[1] > .72:
                point[1] = .72 + scale * (point[1] - .72)
    return near, mid


def bake(mesh, textures, pitch, yaw):
    """Orthographic depth test in local space, with albedo and normal outputs."""
    size = VIEW * 2
    right = np.array([cos(yaw), 0., -sin(yaw)])
    front = np.array([sin(yaw), 0., cos(yaw)])
    matrix = np.array([right, -cos(pitch) * UP + sin(pitch) * front, sin(pitch) * UP + cos(pitch) * front])
    vertices = np.asarray(mesh.vertices)
    normals = np.asarray(mesh.normals)
    pts = (vertices - UP * .5) @ matrix.T * (size / FRAME) + size * .5
    uv = np.array(mesh.uv) * (textures.shape[0] - 1)
    # Match the vertex shading of forest_detail.gdshader before direct light.
    bark = np.asarray(mesh.uv)[:, 0] > .75
    t = np.clip(vertices[:, 1] / np.where(bark, .31, .80), 0, 1)
    ambient = np.where(bark, .26, .36) + np.where(bark, .96, .64) * t * t * (3. - 2. * t)
    shade = np.array(mesh.tints) * ambient
    depth = np.full((size, size), -np.inf)
    image = np.zeros((size, size, 7), np.float32)
    for face in np.array(mesh.faces):
        p = pts[face]
        lo = np.maximum(np.floor(p[:, :2].min(axis=0)).astype(int), 0)
        hi = np.minimum(np.ceil(p[:, :2].max(axis=0)).astype(int) + 1, size)
        if np.any(lo >= hi):
            continue
        d1, d2 = p[1, :2] - p[0, :2], p[2, :2] - p[0, :2]
        det = d1[0] * d2[1] - d1[1] * d2[0]
        if abs(det) < 1e-5:
            continue
        x = np.arange(lo[0], hi[0])[None, :] - p[0, 0]
        y = np.arange(lo[1], hi[1])[:, None] - p[0, 1]
        b = (x * d2[1] - y * d2[0]) / det
        c = (d1[0] * y - d1[1] * x) / det
        iy, ix = np.nonzero((b >= 0) & (c >= 0) & (b + c <= 1))
        if not len(iy):
            continue
        weights = np.stack((1 - b[iy, ix] - c[iy, ix], b[iy, ix], c[iy, ix]), axis=1)
        ix, iy = ix + lo[0], iy + lo[1]
        z = weights @ p[:, 2]
        tx, ty = (weights @ uv[face]).astype(int).T
        pixels = textures[ty, tx]
        visible = (pixels[:, 3] > 81) & (z > depth[iy, ix])
        if not np.any(visible):
            continue
        iy, ix = iy[visible], ix[visible]
        depth[iy, ix] = z[visible]
        image[iy, ix, :3] = (pixels[visible, :3] / 255.) ** 2.2 * (weights[visible] @ shade[face])[:, None]
        image[iy, ix, 3] = 1.
        image[iy, ix, 4:] = weights[visible] @ normals[face]
    small = cv2.resize(image, (VIEW, VIEW), interpolation=cv2.INTER_AREA)
    alpha = small[:, :, 3:4].copy()
    small[:, :, :3] /= np.maximum(1.e-6, alpha)
    small[:, :, 4:] /= np.maximum(1.e-6, np.linalg.norm(small[:, :, 4:], axis=2, keepdims=True))
    # Extend opaque colours into transparent texels. Mipmaps may otherwise
    # average a leaf with a large black neighbourhood at normal flying height.
    for step in (1, 2, 4, 8, 16, 32, 64):
        for axis in (0, 1):
            for shift in (step, -step):
                neighbour = np.roll(small, shift, axis=axis)
                use = (small[:, :, 3] == 0) & (neighbour[:, :, 3] > 0)
                small[use] = neighbour[use]
    small[:, :, 3:4] = alpha
    small[:, :, :3] = small[:, :, :3] ** (1. / 2.2)
    small[:, :, 4:] = small[:, :, 4:] * .5 + .5
    pixels = np.clip(small * 255. + .5, 0, 255).astype(np.uint8)
    return pixels[:, :, :4], pixels[:, :, 4:]


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    cv2.setNumThreads(2)
    undergrowth()
    textures = atlas()
    shape = (VIEW * ELEVATIONS * 2, VIEW * AZIMUTHS * 2)
    distant = np.zeros((*shape, 4), np.uint8)
    normals = np.zeros((*shape, 3), np.uint8)
    with (OUT / "branches.bin").open("wb") as f:
        f.write(b"SVF1")
        for species, name in enumerate(NAMES):
            near, mid = tree(species)
            print(name, "triangles", len(near.faces), len(mid.faces), flush=True)
            near.write(f)
            mid.write(f)
            for row in range(ELEVATIONS):
                for col in range(AZIMUTHS):
                    y = ((species // 2) * ELEVATIONS + row) * VIEW
                    x = ((species % 2) * AZIMUTHS + col) * VIEW
                    colour, normal = bake(mid, textures, (row - 1) * pi / 8, col * tau / AZIMUTHS)
                    distant[y:y + VIEW, x:x + VIEW] = colour
                    normals[y:y + VIEW, x:x + VIEW] = normal
    for key, pixels in (("foliage", textures), ("distant", distant)):
        cv2.imwrite(str(OUT / (key + ".png")), cv2.cvtColor(pixels, cv2.COLOR_RGBA2BGRA))
    cv2.imwrite(str(OUT / "distant_normals.png"), cv2.cvtColor(normals, cv2.COLOR_RGB2BGR))


if __name__ == "__main__":
    main()
