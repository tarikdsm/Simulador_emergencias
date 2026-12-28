"""Bake height, biome, road and settlement data for the fictional Serra do Vento.

The coordinate system is shared with Godot. All outputs use metres and little endian
floats. No geographical survey or third-party satellite images are required.
"""
from pathlib import Path

import cv2
import numpy as np
from scipy.ndimage import map_coordinates
from watershed import join_edges, occlusion, sculpt

OUT = Path(__file__).resolve().parents[1] / "game/art/terrain"
OUT.mkdir(parents=True, exist_ok=True)
HALF = 16384
STEP = 16
N = 2 * HALF // STEP + 1
SEED = 783964
rng = np.random.default_rng(SEED)
cv2.setNumThreads(2)


def smooth(x):
    v = np.clip(x, 0, 1)
    return v * v * (3 - 2 * v)


def field(cell, n=N):
    side = round(HALF * 2 / cell) + 1
    a = rng.standard_normal((side, side), dtype=np.float32)
    return cv2.resize(a, (n, n), interpolation=cv2.INTER_CUBIC)


def sample(a, x, z):
    uv = (np.asarray([z, x]) + HALF) / STEP
    return map_coordinates(a, uv, order=1, mode="nearest")


def river_x(z):
    return -1460 + 360 * np.sin(z / 855) + 220 * np.sin(z / 337 + 1) + 70 * np.sin(z / 152)


def east_road(z):
    return 690 + 180 * np.sin(z / 630) + 90 * np.cos(z / 247)


def south_road(x):
    return 1270 + 186 * np.sin(x / 653) - 80 * np.sin(x / 390)


def west_road(z):
    return river_x(z) - 790 - 530 * np.exp(-((z + 3150) / 1380) ** 2)


def auxiliary_passes(h, trees, farms, road):
    """Carve passes through the two ridges and clear only the initial climb.

    Work after the seeded survey, so improving one strip cannot displace a
    building at another. Retain the southern bluff before the dirt strip.
    """
    rnd = np.random.default_rng(SEED + 21)
    coords = np.linspace(-HALF, HALF, N, dtype=np.float32)
    # Heights are capped only where a mountain blocks an exit. Meanders grow
    # away from the runway, with a small ungraded shoulder on the valley floor.
    for x0, z0, y, pad, north, south in [
        (2120, -260, 168, 435, 6000, 1800),
        (-3650, 1570, 115, 490, 5750, 0),
    ]:
        i = np.flatnonzero(abs(coords - x0) < 1450)
        j = np.flatnonzero((coords > z0 - pad - north) & (coords < z0 + pad + south))
        old = h[np.ix_(j, i)]
        x, z = coords[None, i] - x0, coords[j, None] - z0
        d = np.maximum(0., abs(z) - pad)
        active = 1 - smooth((d - north + 1350) / 1350)
        if south:
            active *= 1 - smooth((z - pad - south + 580) / 580)
        else:
            active *= 1 - smooth((z + pad) / 370)
        bend = smooth(d / 2100) * (84 * np.sin(z / 382) + 42 * np.sin(z / 213))
        slide = abs(x - bend)
        lip = 57 + 46 * smooth(d / 1700) + 0.7 * abs(bend)
        base = y + smooth(d / 275) * (
            .012 * d - 9 + 3 * np.sin(z / 144) + 1.6 * np.cos(x / 84 + z / 95)
        )
        channel = np.maximum(slide - lip, 0)
        flank = 485 + 418 * smooth(d / 2480) + 78 * np.sin(z / 314)
        shape = 1 - smooth(channel / flank)
        limit = base + 0.12 * channel
        correction = np.maximum(0., old - limit)
        h[np.ix_(j, i)] = old - active * shape * correction
        # Relocate only stems that project into the protected strip. This
        # preserves count, species, crown size and the rest of the survey.
        dx, dz = trees[:, 0] - x0, trees[:, 1] - z0
        restricted = (abs(dx) < 70) & (dz > -pad - 1530) & (dz < pad + min(1350, south))
        indices = np.flatnonzero(restricted)
        for index in indices:
            for _ in range(90):
                px = x0 + rnd.choice([-1, 1]) * rnd.uniform(104, 540)
                pz = trees[index, 1] + rnd.uniform(-55, 55)
                if sample(road, [px], [pz])[0] < 14 or sample(h, [px], [pz])[0] < -12:
                    continue
                if any((fx-px)**2+(fz-pz)**2<75**2 for fx, fz, _, _ in farms):
                    continue
                trees[index, :2] = (px, pz)
                break
            else:
                raise RuntimeError("No clear slope for tree relocation")
        print(f"Pass X={x0}, {len(indices)} trees moved")


def generate():
    coords = np.linspace(-HALF, HALF, N, dtype=np.float32)
    x, z = coords[None, :], coords[:, None]
    # The watershed curves with the river. Ridge crests share a displaced domain.
    wx = x + field(1730) * 330 + field(399) * 82 + field(138) * 14
    wz = z + field(1700) * 310 + field(362) * 69 + field(113) * 13
    valley = np.maximum(abs(wx + 590) - 1680, 0)
    outer = smooth((np.hypot(wx, wz * 0.82) - 4450) / 6900)
    ridge = smooth(valley / 3800)
    ridge += np.exp(-((wx - 2360) / 1260) ** 2 - ((wz + 2440) / 2300) ** 2) * 0.83
    ridge += np.exp(-((wx + 3500) / 1850) ** 2 - ((wz + 4500) / 1820) ** 2) * 0.63
    rugged = np.zeros((N, N), np.float32)
    for scale, strength in [(3300, 0.52), (1580, 0.26), (740, 0.2), (320, 0.105),
                            (157, 0.052), (73, 0.024), (37, 0.011)]:
        a = field(scale)
        a = cv2.remap(a, (wx + HALF) / STEP, (wz + HALF) / STEP, cv2.INTER_LINEAR,
                      borderMode=cv2.BORDER_REFLECT)
        rugged += strength * np.maximum(1 - np.abs(a) * 0.64, 0) ** 2
    rolling = field(833) * 40 + field(375) * 13 + field(174) * 5 + field(65) * 1.1
    h = (0.15 + rugged) * (820 * ridge + 830 * outer)
    h += np.maximum(6 + rolling + 0.52 * np.abs(wx) ** 0.55, -12 + 2 * field(253))
    # Long approaches to both ends of the strip. Leave mild slopes across pastures.
    corridor = smooth((abs(x) - 120) / 740) + smooth((abs(z) - 1130) / 3100)
    h *= 0.24 + 0.76 * np.minimum(corridor, 1)
    # Tributaries and two communicating basins at the local water level of -18 m.
    shore = np.abs(x - river_x(z)) - (43 + 15 * np.sin(z / 600) + 9 * field(268))
    north = np.hypot((wx + 1510) * 1.1, (wz + 3350) * 0.77) - 1110
    south = np.hypot((wx - 4110) * 0.91, (wz - 3820) * 1.55) - 940
    branch = np.abs(z - (3600 + 204 * np.sin(x / 535) + 162 * np.sin(x / 316))) - 23
    branch = np.maximum(branch, np.maximum(-1610 - x, x - 4200))
    feeder = np.maximum(np.abs(z + 6170 + 360 * np.sin(x / 736) + 130 * np.sin(x / 219)) - 41,
                        -1490 - x)
    shore = np.minimum.reduce([shore, north, south, branch, feeder])
    gap = smooth((shore + 15) / 640)
    h = h * gap + (1 - gap) * np.clip(-18 + 0.132 * shore, -56, 22)
    # Smooth slopes in the catchment. Preserve some broken ridges on summits
    # and the fine river banks in the last few metres above the waterline.
    high = smooth((h - 36) / 195)
    broad = cv2.GaussianBlur(h, (0, 0), 6.7)
    rough = cv2.GaussianBlur(h, (0, 0), 1.5)
    h += high * (0.87 * broad + 0.13 * rough - h)
    del broad, rough, high
    # Airport grading and two emergency landing strips.
    for cx, cz, half_x, half_z, y in [(60, 0, 186, 735, 0), (-3650, 1570, 67, 490, 115),
                                       (2120, -260, 58, 435, 168)]:
        d = np.hypot(np.maximum(abs(x - cx) - half_x, 0), np.maximum(abs(z - cz) - half_z, 0))
        h = y + smooth(d / (275 if cx == 60 else 490)) * (h - y)
    h = h.astype("<f4")
    del wx, wz, valley, outer, ridge, rolling, rugged, corridor, north, south, feeder, branch, gap
    # Farmland consists of distorted parcels with different planting directions.
    sx = x * 0.912 - z * 0.41 + 65 * field(1100) + 21 * field(420)
    sz = x * 0.41 + z * 0.912 + 57 * field(1300) + 15 * field(470)
    # Record the survey's two slow displacements in metres for headlands
    # and planting lines. Sample the existing field, consuming no random draws.
    ux, uz = x[:, ::4], z[::4]
    warp = np.stack((sx[::4, ::4] - (ux * .912 - uz * .41),
                     sz[::4, ::4] - (ux * .41 + uz * .912)), axis=2)
    warp.astype("<f2").tofile(OUT / "parcels.bin")
    u, v = sx / 411, sz / 281
    palette = np.array([[132, 145, 70], [142, 147, 81], [166, 156, 91], [173, 142, 83],
                        [144, 151, 78], [131, 129, 58], [121, 141, 74], [90, 119, 49],
                        [107, 128, 54], [170, 136, 81], [166, 108, 64], [161, 155, 76],
                        [113, 132, 70], [148, 154, 74], [143, 125, 70]], dtype=np.float32)
    ix, iz = np.floor(u).astype(int), np.floor(v).astype(int)
    parcel = rng.integers(0, len(palette), (256, 256), dtype=np.uint8)[ix % 256, iz % 256]
    seam = np.minimum((0.5 - np.abs(u % 1 - 0.5)) * 411, (0.5 - np.abs(v % 1 - 0.5)) * 281)
    slope = np.hypot(*np.gradient(h, STEP))
    forest = field(570) * 0.29 + field(245) * 0.21 + field(80) * 0.13
    forest += smooth((h - 40) / 220) * 0.68 + smooth((slope - 0.084) / 0.37) * 0.46
    forest += (1 - smooth((shore - 12) / 155)) * 0.54 + (1 - smooth(seam / 26)) * 0.38
    forest = smooth((forest - 0.205) * 2.8)
    road = np.minimum(np.abs(x - east_road(z)), np.abs(z - south_road(x)))
    road = np.minimum(road, np.abs(x - west_road(z)))
    airport = np.maximum(abs(x - 60) - 184, abs(z) - 705)
    strips = np.minimum(np.maximum(abs(x + 3650) - 42, abs(z - 1570) - 477),
                        np.maximum(abs(x - 2120) - 53, abs(z + 260) - 430))
    clear = np.minimum(airport, strips)
    forest *= smooth((clear - 12) / 91) * smooth((road - 8) / 21)
    forest *= smooth((h + 17) / 5) * (1 - smooth((slope - 0.45) / 0.45))
    rock = smooth((slope - 0.51) * 1.83) * (0.9 + 0.1 * field(268))
    del u, v, sx, sz, ix, iz
    # Farmsteads along the three valley roads. Coordinates are sampled on the same grid as flight.
    farms = []
    for k, route in enumerate([east_road, south_road, west_road]):
        for t in np.arange(-7250, 7350, 119):
            t += rng.uniform(-30, 30)
            if rng.random() < 0.23:
                continue
            center = route(t) + rng.choice([-1, 1]) * rng.uniform(30, 101)
            px, pz = (t, center) if k == 1 else (center, t)
            if (sample(h, [px], [pz])[0] < -13 or sample(slope, [px], [pz])[0] > 0.24
                    or sample(clear, [px], [pz])[0] < 42 or sample(road, [px], [pz])[0] < 24):
                continue
            yaw = np.arctan2(route(t + 1) - route(t - 1), 2)
            yaw = yaw if k != 1 else np.pi / 2 - yaw
            farms.append((px, pz, yaw, rng.random()))
            i, j = round((px + HALF) / STEP), round((pz + HALF) / STEP)
            forest[j - 2:j + 3, i - 2:i + 3] = 0
    np.asarray(farms, dtype="<f4").tofile(OUT / "farms.bin")
    # Store the forest as instanced geometry, dense near flight corridors.
    trees = []
    count = 0
    while count < 110000:
        xx, zz = rng.normal([0, 250], [3880, 4190], (74000, 2)).astype(np.float32).T
        p = sample(forest, xx, zz)
        ok = ((rng.random(len(xx)) < 0.65 * p + 0.001) & (np.abs(xx) < HALF - 300)
              & (np.abs(zz) < HALF - 300) & (sample(h, xx, zz) > -16)
              & (sample(clear, xx, zz) > 17) & (sample(road, xx, zz) > 10))
        xx, zz = xx[ok], zz[ok]
        trees.append(np.stack([xx, zz, rng.uniform(7, 19.6, len(xx)), rng.random(len(xx))], 1))
        count += len(xx)
    trees = np.concatenate(trees)[:110000].astype("<f4")
    # Preserve the deterministic survey of building and tree positions before
    # refining mountains. Collision bases use the final, eroded ground.
    h = sculpt(h, clear, SEED, STEP)
    auxiliary_passes(h, trees, farms, road)
    trees.tofile(OUT / "trees.bin")
    # The river rises in the mountains. Keep open water away from periodic seams.
    h += np.maximum(0, 546 + 0.17 * h - h) * smooth((np.maximum(abs(x), abs(z)) - 12400) / 3450)
    join_edges(h)
    h.tofile(OUT / "height.bin")
    slope = np.hypot(*np.gradient(h, STEP))
    alpine = smooth((h - 49) / 124)
    forest += (1 - forest) * alpine * 0.86
    high_grass = smooth((h - 681 + 125 * field(485)) / 612)
    rock = smooth((slope + 0.095 * field(168) - 0.51) / 0.73)
    rock = np.maximum(rock, high_grass * smooth((slope - 0.19) / 0.91) * 0.74)
    forest *= (1 - rock) * (1 - 0.6 * high_grass)
    # Ground albedo, biome and parcel borders are data maps sampled by the shader.
    albedo = palette[parcel]
    def tint(t, rgb):
        albedo[:] += (np.asarray(rgb, dtype=np.float32) - albedo) * t[:, :, None]
    tint((1 - smooth(seam / 17)) * 0.67, [66, 83, 48])
    tint(alpine, [92, 109, 68])
    tint(forest, [44, 77, 47])
    tint(high_grass * (1 - rock), [110, 114, 83])
    tint(rock, [132, 127, 113])
    tint(1 - smooth((h + 17) / 4), [184, 150, 98])
    tint((1 - smooth((road - 2) / 6)) * (1 - smooth((slope - 0.09) / 0.16)), [138, 112, 76])
    tint(1 - smooth((clear + 12) / 60), [108, 129, 69])
    # Vegetation shadows baked under actual crowns keep forests legible at long range.
    shadows = np.zeros((N, N), np.float32)
    np.add.at(shadows, (np.rint((trees[:, 1] + HALF) / STEP).astype(int),
                        np.rint((trees[:, 0] + HALF) / STEP).astype(int)), 1)
    albedo *= (1 - np.minimum(cv2.GaussianBlur(shadows, (3, 3), 0.73) * 0.19, 0.58))[:, :, None]
    albedo *= (1 + field(200) * 0.037 + field(55) * 0.051 + field(20) * 0.031)[:, :, None]
    # Crevice occlusion. Several baselines make the ridges read from cruise altitude.
    albedo *= occlusion(h, STEP)[:, :, None]
    data = np.stack([np.clip(rock, 0, 1), forest, parcel / 14], 2)
    for name, a in [("biome", data * 255), ("albedo", albedo)]:
        cv2.imwrite(str(OUT / (name + ".png")), np.clip(join_edges(a), 0, 255).astype(np.uint8)[:, :, ::-1],
                    [cv2.IMWRITE_PNG_COMPRESSION, 6])
    print(f"Elevation {h.min():.0f}..{h.max():.0f} m, {len(trees)} trees, {len(farms)} farms")
    print("Centreline every 250 m from -4 to +4 km", sample(h, np.zeros(33), np.arange(-4000, 4001, 250)).round(1))


if __name__ == "__main__":
    generate()
