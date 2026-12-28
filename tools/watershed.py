"""Detail at the scale of the relief grid. All distances and heights in metres."""

import cv2
import numpy as np


def smooth(t):
    u = np.clip(t, 0, 1)
    return u * u * (3 - 2 * u)


def blur(a, sigma):
    return cv2.GaussianBlur(a, (0, 0), sigma)


def follow_slope(h, noise, stride, passes):
    """Convolve a noise field along streamlines, from both sides of each sample."""
    gz, gx = np.gradient(blur(h, 0.57 * stride))
    length = np.maximum(np.hypot(gx, gz), 0.4)
    u, v = gx / length, gz / length
    y, x = np.indices(h.shape, dtype=np.float32)
    total = noise.copy()
    for sign in [-1, 1]:
        px, py = x.copy(), y.copy()
        for i in range(1, passes + 1):
            def at(a):
                return cv2.remap(a, px, py, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REFLECT)
            shift_x = at(u) * (stride * sign)
            shift_y = at(v) * (stride * sign)
            px += shift_x
            py += shift_y
            total += (1 - i / (passes + 1)) * at(noise)
    return total / np.float32(passes + 1)


def sculpt(original, clearance, seed, step):
    """Cut successive sets of convergent gullies into high ground, keeping the runway grades."""
    rng = np.random.default_rng(seed + 103)
    h = original.copy()
    roughness = smooth((original - 62) / 194) * smooth((clearance - 96) / 326)
    for size, strength, stride in [(238, 62, 3.25), (116, 30, 2.1), (54, 14, 1.14)]:
        side = round(h.shape[0] * step / size)
        grains = rng.standard_normal((side, side), dtype=np.float32)
        noise = cv2.resize(grains, h.shape[::-1], interpolation=cv2.INTER_CUBIC)
        oriented = follow_slope(h, noise, stride, 4)
        # The narrow troughs deepen on steep slopes. Crests retain a broken silhouette.
        slope = np.hypot(*np.gradient(h, step))
        relief = 0.34 + 0.66 * smooth((slope - 0.087) / 0.53)
        gully = 0.45 - np.exp(-np.square(oriented / 0.48))
        shape = 0.4 * oriented + 0.13 * noise + 0.55 * gully
        h += strength * roughness * relief * shape
    return h.astype("<f4")


def occlusion(h, step):
    """Multi-scale valley light loss plus a soft far shadow from the southeast."""
    valley = np.clip((blur(h, 11.0) - h) / 107., -0.18, 1)
    ravine = np.clip((blur(h, 1.9) - h) / 21., -0.15, 1)
    shading = (1 - 0.21 * valley) * (1 - 0.20 * ravine)
    shadow = np.zeros_like(h)
    for offset in [2, 4, 6, 9, 13, 19, 25, 33, 44, 57, 77]:
        dx, dz = int(round(offset * 0.672)), int(round(offset * 0.740))
        direct = (h[dz:, dx:] - h[:-dz, :-dx]) / (offset * step)
        shadow[:-dz, :-dx] = np.maximum(shadow[:-dz, :-dx], smooth((direct - 0.78) / 0.58))
    return shading * (1 - 0.32 * blur(shadow, 0.71))


def join_edges(a, width=132):
    """Feather the outermost ridges, with identical samples at opposite edges."""
    for axis in (0, 1):
        b = np.swapaxes(a, 0, axis)
        w = (0.5 * smooth(1. - np.arange(width, dtype=np.float32) / width))
        w = w.reshape((width,) + (1,) * (a.ndim - 1))
        other = b[::-1]
        delta = (other[:width] - b[:width]) * w
        b[:width] += delta
        other[:width] -= delta
        b[0] = other[0]
    return a
