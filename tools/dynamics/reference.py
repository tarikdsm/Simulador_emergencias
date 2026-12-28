# SPDX-License-Identifier: GPL-3.0-only
"""Comparação opcional em processo Python, sem integrar JSBSim ao jogo."""
from __future__ import annotations

import csv
import os
from pathlib import Path

os.environ.setdefault("JSBSIM_DEBUG", "0")
import jsbsim

RATE = 120
ROOT = Path(jsbsim.__file__).resolve().parent
CAS = {65: 66., 85: 82.5, 105: 102.}
COMMANDS = {"q": ("elevator", -1), "p": ("aileron", 1), "r": ("rudder", -1)}
COMMANDS.update(slow=COMMANDS["q"], turn=COMMANDS["p"])
FT = .3048
LBF = 4.4482216152605


def trim(ias):
    f = jsbsim.FGFDMExec(str(ROOT))
    f.set_debug_level(0)
    f.set_dt(1 / RATE)
    if not f.load_model("c172r"):
        raise RuntimeError(f"Modelo c172r ausente em {ROOT}")
    f["ic/h-sl-ft"] = 900 / FT
    f["ic/vc-kts"] = CAS[ias]
    f["ic/gamma-deg"] = 0
    f["ic/psi-true-deg"] = 0
    f["inertia/pointmass-weight-lbs"] = 237
    f["inertia/pointmass-weight-lbs[1]"] = 237
    f["propulsion/set-running"] = -1
    if not f.run_ic():
        raise RuntimeError(f"run_ic({ias})")
    f["propulsion/set-running"] = -1
    f["propulsion/fuel_freeze"] = 1
    f.do_trim(1)
    if abs(f["inertia/weight-lbs"] - 2550) > .01:
        raise RuntimeError("Massa de referência mudou")
    return f


def snapshot(f):
    return (f["velocities/vt-fps"] * FT, f["aero/alpha-rad"], f["velocities/q-rad_sec"],
            f["attitude/theta-rad"], f["aero/beta-rad"], f["velocities/p-rad_sec"],
            f["velocities/r-rad_sec"], f["attitude/phi-rad"], f["position/h-sl-ft"] * FT,
            f["propulsion/engine/engine-rpm"], f["propulsion/engine/thrust-lbs"] * LBF,
            f["fcs/elevator-pos-rad"], f["fcs/left-aileron-pos-rad"], f["fcs/rudder-pos-rad"])


def generate(source: Path, target: Path):
    """Reproduz os comandos e instantes exatos registrados em sim_response.gd."""
    print(f"JSBSim {jsbsim.__version__}, c172r, {RATE} Hz")
    for ias, cas in CAS.items():
        f = trim(ias)
        initial = snapshot(f)
        power = f["fcs/throttle-cmd-norm"]
        for _ in range(15 * RATE):
            f.run()
        print(f"TRIM {ias} CAS {cas:.1f} RPM {initial[9]:.1f} throttle {power:.4f} "
              f"T {initial[10]:.1f} N dCAS {f['velocities/vc-kts'] - cas:.5f} "
              f"dh {f['position/h-sl-ft'] * FT - 900:.5f} m")
        if abs(f["velocities/vc-kts"] - cas) > .05 or abs(f["position/h-sl-ft"] * FT - 900) > .1:
            raise RuntimeError("Referência sem equilíbrio inicial")
    with source.open(encoding="utf-8", newline="") as src, target.open(
            "w", encoding="utf-8", newline="") as dst:
        reader, writer = csv.reader(src), csv.writer(dst)
        writer.writerow(next(reader)[:-3] + ["elev_rad", "left_ail_rad", "rudder_rad"])
        flights = {}
        for row in reader:
            ias, trial, sign, tick, u = row[:5]
            axis, direction = COMMANDS[trial]
            prop = f"fcs/{axis}-cmd-norm"
            key = (ias, trial, sign)
            if int(tick) == 0:
                f = trim(int(ias))
                flights[key] = f, f[prop]
            else:
                f, offset = flights[key]
                f[prop] = offset + direction * float(u)
                if not f.run():
                    raise RuntimeError((key, tick))
            writer.writerow(row[:5] + list(snapshot(f)))
            # O arquivo de entrada intercala pares + e − a cada passo.
            if len(flights) > 2:
                flights.pop(next(iter(flights)))
