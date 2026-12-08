"""Police: the sedan body in PoliceWhite with the v0.1 police parts from CarFactory.luau.

Sizes are Config.Vehicles.Types.Police (the Sedan, 0.5 studs longer). SirenRed and SirenBlue
keep their CarFactory names because EffectsController flashes them by name.
"""

import importlib
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sedan  # noqa: E402

importlib.reload(sedan)
car = sedan.car
style = sedan.style


def build():
    d = sedan.build("Police", length=15.5, paint=style.PALETTE["PoliceWhite"])
    part, hx, hy = d.part, d.hx, d.hy

    # navy band across the doors, stopping short of the wheel arches, wrapped onto the body
    clear = d.wheel_y - d.wheel_radius - 0.5
    for sx in (1, -1):
        car.decal(d, "DoorStripe", d.hull, sx, -clear, clear, -0.4, 0.5, "PoliceNavy", offset=0.025)

    # light bar on the flat of the roof
    base = part("LightBarBase", style.box((4.6, 1.2, 0.4), (0, d.cabin_offset, d.cabin_top + 0.2)), "Trim")
    style.polish(base, width=0.12, segments=2)
    # red on the car's left (+X here, Roblox -X), as in CarFactory
    for sx, name in ((1, "SirenRed"), (-1, "SirenBlue")):
        siren = part(name, style.box((2.0, 1.0, 0.5), (sx * 1.1, d.cabin_offset, d.cabin_top + 0.65)), name)
        style.polish(siren, width=0.16, segments=3)

    # push bar bolted to the front bumper
    y = -hy - 0.85
    bar = part("PushBar", style.box((0.3, 0.3, 1.7), (1.6, y, -0.15)), "Trim")
    pieces = [
        part("PushBarR", style.box((0.3, 0.3, 1.7), (-1.6, y, -0.15)), "Trim"),
        part("PushBarTop", style.box((3.8, 0.3, 0.25), (0, y, 0.55)), "Trim"),
        part("PushBarLow", style.box((3.8, 0.3, 0.25), (0, y, -0.55)), "Trim"),
    ]
    car.join(bar, pieces)
    style.polish(bar, width=0.08, segments=2)
    return d


if __name__ == "__main__":
    car.finish(build(), "Police")
