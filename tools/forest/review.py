"""Compare the paired, fixed-camera captures from perf_forest.gd --coverage.

Usage: python tools/forest/review.py .cache/bench/before .cache/bench/after
The screen-space coverage metric includes foliage, branches and their shadows.
It does not estimate physical land cover.
"""

from pathlib import Path
from sys import argv

import cv2
import numpy as np


def load(directory, label):
    path = directory / (label + ".png")
    image = cv2.imread(str(path), cv2.IMREAD_COLOR)
    if image is None:
        raise FileNotFoundError(path)
    return image[:, :, ::-1].astype(np.int16)


def covered(forest, bare):
    return np.max(np.abs(forest - bare), axis=2) >= 16


def review(directory):
    print(directory)
    if (directory / "swap_00.png").is_file():
        transition(directory)
        return
    for label in ("river", "valley_far", "woodland", "overhead"):
        forest, bare = load(directory, label), load(directory, label + "_bare")
        fraction = 100. * covered(forest, bare).mean()
        print(f"  {label}: {fraction:.2f}% screen coverage")
    # Use the upper half of the close-up, where both views show the same slope
    # at a distance beyond the low preset's 3D mesh range.
    bare = load(directory, "canopy_bare")
    half = bare.shape[0] // 2
    near = load(directory, "canopy_2")[:half]
    far = load(directory, "canopy_0")[:half]
    a = covered(near, bare[:half])
    b = covered(far, bare[:half])
    overlap = (a & b).sum() / (a | b).sum()
    # Ignore darker ground shadows in the colour comparison by requiring
    # green to be brighter than the ground in both captures.
    bright = a & b & (near[:, :, 1] > bare[:half, :, 1]) & (far[:, :, 1] > bare[:half, :, 1])
    if not np.any(bright):
        raise ValueError("No bright canopy pixels available for comparison")
    delta = far[bright] - near[bright]
    print(f"  canopy: overlap={100. * overlap:.2f}% bright_pixels={bright.sum()}")
    print(f"  signed_rgb={delta.mean(axis=0).round(2)} abs_rgb={np.abs(delta).mean():.2f}")
    print(f"  near_rgb={near[bright].mean(axis=0).round(2)} far_rgb={far[bright].mean(axis=0).round(2)}")


def transition(directory):
    # A single tree switching abruptly changes many neighbouring pixels at
    # once. Mean colours in 12x12 blocks reduce sensitivity to leaf movement.
    previous = None
    deltas = []
    for index in range(25):
        image = load(directory, f"swap_{index:02d}")
        h, w = image.shape[:2]
        blocks = image[:h // 12 * 12, :w // 12 * 12].reshape(h // 12, 12, w // 12, 12, 3)
        current = blocks.mean(axis=(1, 3))
        if previous is not None:
            deltas.append(np.abs(current - previous).mean(axis=2))
        previous = current
    changes = np.array(deltas)
    print(f"  transition: blocks={changes.size} p99={np.percentile(changes, 99):.2f}"
          f" p99.9={np.percentile(changes, 99.9):.2f} max={changes.max():.2f}"
          f" over_12={np.count_nonzero(changes > 12.)}")


if __name__ == "__main__":
    if len(argv) < 2:
        raise SystemExit(__doc__)
    cv2.setNumThreads(1)
    for folder in argv[1:]:
        review(Path(folder))
