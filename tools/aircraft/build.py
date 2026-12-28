# SPDX-License-Identifier: GPL-3.0-only
"""Build the PT-SDV art assets. Requires Python >=3.10, Pillow and Barlow."""
import finish
from mesh import ART, write_glb
import fuselage
import foils
import hardware
import panel
import dials
import structure
from cabin import cockpit


def build():
    ART.mkdir(exist_ok=True, parents=True)
    finish.fuselage()
    finish.wings()
    finish.grain()
    dials.build()
    cabin,tail=fuselage.body()
    cockpit(cabin,panel.dashboard(cabin))
    foils.wing_center(cabin)
    structure.build(cabin)
    for s,key in ((-1,"l"),(1,"r")):
        foils.wing(s,key)
        hardware.wheel_assembly(key,s)
    foils.empennage(tail)
    hardware.wheel_assembly("n",0)
    hardware.propeller()
    write_glb(ART/"pt_sdv.glb")


if __name__=="__main__":
    build()
