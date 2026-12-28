# SPDX-License-Identifier: GPL-3.0-only
"""Eight original, periodic material swatches. R stores value, GB tangent slope."""

from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

OUT = Path(__file__).resolve().parents[2] / "game/art/farm"
SIZE = 256
PAD = 8
RNG = np.random.default_rng(592401)
v, u = np.indices((SIZE, SIZE), dtype=float) / SIZE


def noise(scale):
    field = gaussian_filter(RNG.standard_normal((SIZE, SIZE)), scale, mode="wrap")
    return field / max(field.std(), 0.00001)


def ridge(p, w):
    return np.exp(-((np.abs(p + 0.5 - np.floor(p + 0.5) - 0.5) / w) ** 2))


def patch(value, relief, normal_power=1.0):
    d = gaussian_filter(relief, 0.62, mode="wrap")
    slope_x = (np.roll(d, 1, axis=1) - np.roll(d, -1, axis=1)) * normal_power
    slope_y = (np.roll(d, 1, axis=0) - np.roll(d, -1, axis=0)) * normal_power
    field = np.stack([value, 1.0 + slope_x, 1.0 + slope_y], axis=2)
    pixels = np.rint(field.clip(0, 2) * 127.5).astype("uint8")
    return np.pad(pixels, ((PAD, PAD), (PAD, PAD), (0, 0)), "wrap")


def lime():
    broad = noise(17) * 0.053
    flecks = noise(0.54)
    spalls = np.clip(1.62 * (noise(4) * 0.73 + flecks * 0.45 - 1.92), 0.0, 1.0)
    stains = np.clip(-noise((23, 3)) - 1.38, 0, 1) * 0.101
    return patch(
        0.98 + broad + 0.041 * noise(3.0) + flecks * 0.039 - spalls * 0.26 - stains,
        flecks * 0.058 + 0.113 * broad - spalls * 0.30,
    )


def clay():
    # Arched barrel caps on alternating channels with an overlap on each course.
    lane = u * 9 + noise((13, 9)) * 0.016
    row = v * 6 + 0.039 * np.sin(2 * np.pi * lane) + noise((6, 16)) * 0.014
    crest = 0.5 + 0.5 * np.cos(2 * np.pi * lane)
    joint = ridge(row, 0.049)
    tooth = np.maximum(0.0, 0.46 - crest)
    tiles = RNG.normal(0.0, 0.096, (6, 9))
    patina = tiles[np.floor(row).astype(int) % 6, np.floor(lane + 0.5).astype(int) % 9]
    mould = 0.15 * np.maximum(0.0, noise((23, 3)) - 0.64)
    lift = crest * 1.13 + 0.79 * np.mod(row, 1.0) - 0.25 * joint
    tone = 0.85 + 0.32 * crest - 0.53 * joint - 0.36 * tooth + patina
    return patch(tone + noise(0.76) * 0.05 + noise(9) * 0.046 - mould, lift, 2.1)


def stone():
    mortar = np.ones((SIZE, SIZE))
    colour = np.zeros_like(mortar)
    warp = noise(6) * 0.043 + 0.022 * noise(1.3)
    for row in range(9):
        y = (v * 9 + warp) % 9
        count = int(RNG.integers(4, 7))
        x = (u * count + warp * 0.55 + RNG.uniform(0.0, 0.99)) % count
        select = (y >= row) & (y < row + 1)
        tilt = np.minimum(
            np.minimum(np.mod(x, 1.0), 1.0 - np.mod(x, 1.0)) * 2.0,
            np.minimum(np.mod(y, 1.0), 1.0 - np.mod(y, 1.0)),
        )
        mortar[select] = np.clip(tilt[select] / 0.107, 0.0, 1.0)
        colour[select] = RNG.normal(1.0, 0.159, count)[np.floor(x[select]).astype(int)]
    relief = 0.65 * mortar + noise(2) * 0.094 + noise(0.58) * 0.12
    return patch((0.53 + 0.47 * mortar) * colour + noise(3.3) * 0.067 + noise(0.6) * 0.084, relief)


def plank():
    x = u * 11 + noise((53, 6)) * 0.038
    gap = ridge(x, 0.042)
    boards = RNG.uniform(0.87, 1.14, 11)[np.floor(x).astype(int) % 11]
    grain = noise((31, 0.79))
    wear = np.maximum(0.0, noise((14, 2.8)) - 1.0) * 0.215
    nails = ridge(v * 2 + 0.1, 0.016) * ridge(x + 0.5, 0.077)
    return patch(
        boards + grain * 0.074 + noise(1) * 0.035 - gap * 0.69 - wear - nails * 0.3,
        0.084 * grain - 0.76 * gap - 0.4 * nails,
    )


def zinc():
    x = np.cos(2 * np.pi * u * 19)
    rust = np.maximum(0.0, noise((16, 3)) - 1.11)
    seam = ridge(u * 2, 0.006)
    edge = ridge(v, 0.006)
    return patch(
        1.03 + x * 0.142 - rust * 0.147 - seam * 0.34 - edge * 0.21 + noise(1) * 0.041,
        0.56 * x + 0.32 * seam - 0.15 * edge,
    )


def patio():
    crack = np.maximum(ridge(2 * u + 0.008 * noise(1.75), 0.012), ridge(2 * v, 0.013))
    return patch(
        0.986 - 0.38 * crack + noise(0.5) * 0.066 + noise(7) * 0.047, 0.076 * noise(0.66) - 0.31 * crack
    )


def brick():
    y = v * 26 + noise(3.0) * 0.063
    x = u * 9 + 0.5 * np.floor(y) + noise(2.0) * 0.018
    gap = np.maximum(ridge(x, 0.041), ridge(y, 0.122))
    tints = RNG.normal(0.0, 0.084, (26, 9))[np.floor(y).astype(int) % 26, np.floor(x).astype(int) % 9]
    return patch(0.97 + tints + gap * 0.22 + noise(0.4) * 0.062, 0.32 * (1.0 - gap) + 0.05 * noise(0.51))


def panes():
    a = np.maximum(ridge(u * 6, 0.024), ridge(v * 10, 0.036))
    b = np.maximum(ridge(u, 0.012), ridge(v, 0.018))
    return patch(0.81 + a * 0.53 + b * 0.64 + noise(12) * 0.033, b * 0.25)


def build():
    sheet = np.vstack(
        [np.hstack([lime(), clay(), stone(), plank()]), np.hstack([zinc(), patio(), brick(), panes()])]
    )
    OUT.mkdir(exist_ok=True, parents=True)
    Image.fromarray(sheet).save(OUT / "surfaces.png", optimize=True)
    print("farm surface atlas", sheet.shape)


if __name__ == "__main__":
    build()
