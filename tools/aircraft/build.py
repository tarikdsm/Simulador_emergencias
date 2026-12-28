# SPDX-License-Identifier: GPL-3.0-only
"""Build the PT-SDV art assets. Requires Python >=3.10, Pillow and Barlow."""

import dials
import finish
import foils
import fuselage
import hardware
import panel
import structure
from cabin import cockpit
from mesh import ART, write_glb


def build():
    ART.mkdir(exist_ok=True, parents=True)
    finish.fuselage()
    finish.wings()
    finish.grain()
    dials.build()
    cabin, tail = fuselage.body()
    cockpit(cabin, panel.dashboard(cabin))
    foils.wing_center(cabin)
    structure.build(cabin)
    for s, key in ((-1, "l"), (1, "r")):
        foils.wing(s, key)
        hardware.wheel_assembly(key, s)
    foils.empennage(tail)
    hardware.wheel_assembly("n", 0)
    hardware.propeller()
    write_glb(ART / "pt_sdv.glb")


if __name__ == "__main__":
    build()
