"""Bake a periodic, directional slope field for Serra do Vento's water material.

The blue channel carries elevation for wind streaks and the breakup of the
aircraft's wake. Red/green are derivatives, not colour or tangent normals.
This is a statistical model of small wind waves. No time stepping at runtime.
"""

from pathlib import Path

import cv2
import numpy as np

SIZE = 512
TARGET = Path(__file__).resolve().parents[1] / "game/art/terrain/waves.png"


def spectrum() -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    rng = np.random.default_rng(85473)
    noise = rng.normal(size=(SIZE, SIZE))
    w = np.fft.fftfreq(SIZE, d=1 / SIZE)
    x, z = np.meshgrid(w, w)
    f2 = np.maximum(1.0, x*x + z*z)
    # Opposing wave vectors carry equal energy. Prefer waves travelling on +X
    # with room for shorter ripples from all directions. Suppress the DC term
    # and the Nyquist fringe to preserve derivatives after quantization.
    along = (x * .96 + z * .28) ** 2 / f2
    envelope = np.exp(-225.0 / f2 - f2 / 16384.) * (.13 + .87 * along**2) / f2
    h = np.fft.fft2(noise) * envelope
    h[:, SIZE // 2] = 0
    h[SIZE // 2, :] = 0
    h[0, 0] = 0
    dx = np.fft.ifft2(1j * x * h).real
    dz = np.fft.ifft2(1j * z * h).real
    return dx, dz, np.fft.ifft2(h).real


def generate() -> None:
    dx, dz, level = spectrum()
    rms = np.sqrt(np.mean(dx*dx + dz*dz))
    assert np.isfinite(rms) and rms > 0
    data = np.stack([level / level.std(), dz / rms, dx / rms], axis=-1)
    assert np.max(np.abs(np.mean(data, axis=(0, 1)))) < 1e-6
    packed = np.clip(np.rint(127.5 + 34 * data), 0, 255).astype(np.uint8)
    assert cv2.imwrite(str(TARGET), packed)
    print(f"Periodic wave field {SIZE} x {SIZE}, {TARGET.name}")


if __name__ == "__main__":
    generate()
