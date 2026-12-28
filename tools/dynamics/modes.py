# SPDX-License-Identifier: GPL-3.0-only
"""Identificação local de polos a partir dos pulsos gravados em sim_response.gd."""
from __future__ import annotations

import argparse
import csv
import math
from collections import defaultdict
from pathlib import Path

import numpy as np

RATE = 120
BASE = Path(__file__).resolve().parents[2] / ".cache" / "dynamics"
# Dois grupos de quatro estados, após conversão para unidades SI.
FIELDS = ("tas", "alpha", "q", "pitch", "beta", "p", "r", "bank")
RELEASE = {"q": 84, "p": 84, "r": 84, "slow": 240, "turn": 78}


def paired(path):
    traces = defaultdict(list)
    with path.open(encoding="utf-8", newline="") as file:
        reader = csv.reader(file)
        header = next(reader)
        if tuple(header[5:13]) != FIELDS:
            raise ValueError("Cabeçalho inesperado")
        for line in reader:
            ias, trial, sign, tick = line[:4]
            if sign not in {"1", "-1"}:
                raise ValueError(sign)
            samples = traces[int(ias), trial, int(sign)]
            if int(tick) != len(samples):
                raise ValueError(f"Sequência incompleta {ias} {trial} {sign} {tick}")
            samples.append(line[4:13])
    for ias in (65, 85, 105):
        response = {}
        for name, end in RELEASE.items():
            a, b = (np.asarray(traces[ias, name, sign], dtype=float) for sign in (1, -1))
            if not np.array_equal(a[:, 0], -b[:, 0]) or np.any(a[end + 1:, 0]):
                raise ValueError("Pulsos incompatíveis")
            response[name] = (a[:, 1:] - b[:, 1:]) / 2.
            if not np.all(np.isfinite(response[name])):
                raise ValueError("Estados inválidos")
        yield ias, response


def estimate(data, longitudinal, lag=3):
    """Ajuste discreto, pós-comando. Conversão dos autovalores ao tempo contínuo."""
    names = ("q", "slow") if longitudinal else ("p", "r", "turn")
    indices = slice(0, 4) if longitudinal else slice(4, 8)
    x, y = [], []
    for name in names:
        # Pouco mais de um período da fugoide mais longa. Evitar a espiral já não linear.
        last = {"slow": 36, "turn": 12}.get(name, 8) * RATE
        free = data[name][RELEASE[name] + 5:last, indices]
        x.append(free[:-lag])
        y.append(free[lag:])
    x, y = np.vstack(x), np.vstack(y)
    scales = np.linalg.norm(x, axis=0)
    if np.any(scales < 1e-8):
        raise ValueError("Excitação insuficiente")
    x, y = x / scales, y / scales
    step, _, rank, singular = np.linalg.lstsq(x, y, rcond=None)
    if rank != 4:
        raise ValueError("Posto insuficiente para quatro estados")
    poles = np.log(np.linalg.eigvals(step).astype(complex)) * (RATE / lag)
    error = np.linalg.norm(y - x @ step, axis=0) / np.linalg.norm(y - x, axis=0)
    return sorted((p for p in poles if p.imag >= 0), key=abs), max(error), singular[0] / singular[-1]


def crossing_period(response):
    """Cruzamentos ascendentes de delta TAS em trecho aproximadamente linear."""
    tas = response["slow"][:, 0]
    bank = abs(response["slow"][:, 7])
    stop = next(iter(np.flatnonzero(bank > math.radians(3))), len(tas))
    idx = np.flatnonzero((tas[1:stop] > 0) & (tas[:stop - 1] <= 0))
    idx = idx[idx > RELEASE["slow"]]
    times = (idx - tas[idx] / (tas[idx + 1] - tas[idx])) / RATE
    return float(np.median(np.diff(times))) if len(times) >= 2 else math.nan


def spiral_fit(response):
    """Crescimento logarítmico do desvio de banco, fora da janela de identificação."""
    phi = abs(response["turn"][13 * RATE:30 * RATE, 7])
    t = np.arange(len(phi)) / RATE
    valid = (phi > 1e-6) & (phi < math.radians(6.))
    if np.count_nonzero(valid) < RATE:
        return math.nan
    return np.polyfit(t[valid], np.log(phi[valid]), 1)[0]


def report(path):
    print(f"{path.name} | NumPy {np.__version__}")
    issues = []
    for ias, response in paired(path):
        period = crossing_period(response)
        growth = spiral_fit(response)
        print(f"{ias:3d} IAS | cruzamentos T={period:.2f}s | espiral log(banco)={growth:+.5f}/s")
        for name in ("q", "p", "r"):
            rates = np.degrees(response[name][:, [2, 5, 6]])
            peak = np.max(np.abs(rates), axis=0)
            at = np.argmax(np.abs(rates[:, "qpr".index(name)])) / RATE
            print(f"  {name} pico q,p,r={peak[0]:.4f} {peak[1]:.4f} {peak[2]:.4f} deg/s t={at:.3f}s")
        for long_axis, label in ((True, "long."), (False, "lat. ")):
            poles, error, cond = estimate(response, long_axis)
            alt = [estimate(response, long_axis, stride)[0] for stride in (1, 6)]
            print(f"  {label} kappa {cond:.2f} erro relativo max. dos incrementos {error:.3%}")
            if cond > 100 or error > .10:
                issues.append((ias, label, "ajuste sem precisão"))
            if long_axis:
                if len(poles) != 2 or poles[0].imag <= 0 or not abs(period * poles[0].imag / math.tau - 1) < .05:
                    issues.append((ias, label, "período inconsistente"))
            elif len(poles) != 3 or poles[0].imag != 0 or not abs(poles[0].real - growth) < .004:
                issues.append((ias, label, "espiral inconsistente"))
            for pole in poles:
                delta = max(min(abs(other - pole) for other in run) for run in alt)
                if pole.imag > 1e-8:
                    mode = f"T={math.tau / pole.imag:6.3f}s zeta={-pole.real / abs(pole):+.4f}"
                else:
                    mode = f"tau={1 / abs(pole):6.3f}s t2={math.log(2) / abs(pole):6.3f}s"
                print(f"    {pole.real:+.5f} {pole.imag:+.5f}j {mode} d_polo={delta:.5f}/s")
    if issues:
        raise ValueError(issues)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("csv", type=Path, nargs="?", default=BASE / "response.csv")
    parser.add_argument("--jsbsim", action="store_true", help="Gerar e analisar a referência c172r")
    args = parser.parse_args()
    report(args.csv)
    if args.jsbsim:
        from reference import generate
        ref = BASE / "reference.csv"
        generate(args.csv, ref)
        report(ref)
