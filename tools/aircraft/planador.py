# SPDX-License-Identifier: GPL-3.0-only
"""Planador original de ensaio. Eixos do túnel, em metros, comandos em graus no arquivo."""
import json
from math import atan, cos, degrees, sin, tau
from struct import pack, unpack_from

from mesh import ART, X, Y, Z, Part, material, mul, norm, sub, write_glb

PORCELAIN = "ecf1ee"
TEAL = "175e6b"
ORANGE = "ff732a"
NAVY = "103149"


def shell(part, name, rings, along, colors=None):
    """Loft com tampas planas. Cada seção é convexa e perpendicular ao eixo dado."""
    centers = [mul(tuple(sum(v) for v in zip(*row)), 1.0 / len(row)) for row in rings]

    def outside(j, i, p):
        return sub(p, centers[j])

    part.patch(name, rings, outside, wrap=True, c=colors or "ffffff")
    part.face(name, rings[0], mul(along, -1), colors(0, 0, rings[0][0]) if colors else "ffffff")
    part.face(name, rings[-1], along, colors(len(rings) - 1, 0, rings[-1][0]) if colors else "ffffff")


def pod(part, paint, glass):
    def section(z, y, rx, ry):
        angles = [tau * i / 20 for i in range(20)]
        return [(rx * cos(t), y + ry * sin(t), z) for t in angles]

    hull = [
        (-2.65, 0.014, .035, .040), (-2.58, .019, .157, .157),
        (-2.53, .018, .188, .188), (-2.51, .018, .198, .198),
        (-2.34, .017, .260, .264), (-1.81, .016, .323, .317),
        (-1.18, .010, .346, .338), (-.45, .014, .320, .329),
        (.19, .026, .264, .277), (.60, .044, .194, .201),
        (1.16, .075, .128, .132), (1.94, .112, .098, .117),
        (3.06, .174, .072, .088), (3.68, .209, .042, .056),
        (3.79, .218, .008, .022),
    ]

    def band(j, i, p):
        if j < 3:
            return ORANGE
        if i in [0, 1, 9, 10]:
            return TEAL
        return NAVY if 11 <= i <= 19 else PORCELAIN

    shell(part, paint, [section(*s) for s in hull], Z, band)
    cockpit = [
        (-2.21, .253, .079, .041), (-1.98, .266, .197, .143),
        (-1.60, .273, .269, .236), (-1.23, .281, .289, .282),
        (-.80, .272, .264, .262), (-.44, .267, .206, .175),
        (-.11, .265, .032, .030),
    ]
    shell(part, glass, [section(*s) for s in cockpit], Z)
    for j in [1, 4]:
        part.tube(paint, section(*cockpit[j]), .009, c=NAVY, n=5, closed=True)


def foil(x, y, nose, back, thickness, movable=False):
    """Perfil simétrico com borda de ataque arredondada ou nariz de dobradiça."""
    half = [(0, .4), (.04, 1.), (.36, .78), (1., .14)] if movable else [
        (0, .12), (.025, .46), (.105, .78), (.30, 1.), (.56, .93), (.83, .67), (1., .46)
    ]
    section = half + [(f, -h) for f, h in reversed(half)]
    return [(x, y + thickness * h, nose + f * (back - nose)) for f, h in section]


def aero_data():
    """Exemplo numérico para ensaios. Curvas assumidas, sem medições em voo."""
    # Centro da caixa neutra. Limites no nariz, leme, ventre e estabilizador.
    origin = (0., (-.328 + 1.637) / 2, (-2.65 + 4.261 + .015 * 1.436) / 2)

    def band(channel, start, end, span, effectiveness):
        return {"channel": channel, "span": [start / span, end / span], "effectiveness": effectiveness}

    # Preservar a área de planta bruta da asa real no trapézio equivalente.
    # Inclui a parte que atravessa a fuselagem e fecha as folgas de articulação.
    def chord(x):
        return 1.664 - .121 * x - .09 * (max(0., x - 5.78) / .22) ** 2

    stations = [0., 5.78, 5.95, 6.]
    area = sum((b - a) * (chord(a) + chord(b)) for a, b in zip(stations, stations[1:]))
    c0, c1 = chord(0.), area / 6. - chord(0.)
    root = sub((0., .052, -1.056 + .25 * c0), origin)
    tangent = (.608 - .022 * 6. - .75 * c1 - (-1.056 + .25 * c0)) / 6.
    mac = 2. * (c0 * c0 + c0 * c1 + c1 * c1) / (3. * (c0 + c1))
    arm = 6. * (c0 + 2 * c1) / (3. * (c0 + c1))
    # CG nominal no plano de simetria, a 28% da corda aerodinâmica média.
    cg = [0., .05 - origin[1], root[2] + tangent * arm + .03 * mac]
    wing = {
        "kind": "wing", "root": root, "span": 12., "chords": [c0, c1],
        "sweep_deg": degrees(atan(tangent)), "dihedral_deg": degrees(atan(.051)),
        "alpha0_deg": [0., 0.], "lift_slope": 6.05, "cl_max": 1.38, "cd0": .010, "cm0": 0.,
        "controls": [band("aileron", 2.975, 5.77, 6., .51), band("flaps", .37, 2.92, 6., .50)],
    }
    tail = {
        "kind": "tail", "root": sub((0., 1.575, 3.008 + .25 * 1.22), origin),
        "span": 3.87, "chords": [1.22, 1.22 - .201 * 1.935],
        "sweep_deg": degrees(atan(.142 - .25 * .201)), "dihedral_deg": 0.,
        "alpha0_deg": [0., 0.], "lift_slope": 6., "cl_max": 1.12, "cd0": .012, "cm0": 0.,
        "controls": [band("elevator", 0., 1., 1., .55)],
    }
    # Deriva trapezoidal com prolongamento do bordo de fuga do leme.
    y0, y1 = .151, 1.572
    lower, upper = 1.714 - .392 * y0, 1.714 - .392 * y1
    fin = {
        "kind": "fin", "root": sub((0., y0, 2.547 + .407 * y0 + .25 * lower), origin),
        "span": y1 - y0, "chords": [lower, upper],
        "sweep_deg": degrees(atan(.407 - .25 * .392)), "dihedral_deg": 0.,
        "alpha0_deg": [0., 0.], "lift_slope": 6., "cl_max": 1.15, "cd0": .012, "cm0": 0.,
        "controls": [band("rudder", .247 - y0, 1.436 - y0, y1 - y0, .60)],
    }
    return {"version": 1, "mass_kg": 245., "cg": cg, "body_cd_area": [.95, .8, .045],
            "surfaces": [wing, tail, fin]}


def main(path):
    paint = material("Esmalte", "ffffff", .43)
    glass = material("Cabine", "155575", .18, .42)
    orange = material("Comandos", ORANGE, .45)
    body = Part("Estrutura")
    pod(body, paint, glass)
    hinges = {}

    def control(name, pivot, channel, axis, lo, hi):
        hinges[name] = {"sdv_control": {"channel": channel, "axis": norm(axis), "travel_deg": [lo, hi]}}
        return Part(name, body, pivot)

    def hingeline(x):
        return .051 * x + .052, .165 + .009 * x

    for side, suffix in [(-1, "E"), (1, "D")]:
        def wing(x, moving=False):
            y, z = hingeline(x)
            if moving:
                return foil(side * x, y, z, z + .443 - .031 * x, .042 - .0036 * x, True)
            taper = max(0., x - 5.78) / .22
            return foil(side * x, y, -1.056 + .099 * x + .09 * taper ** 2, z - .023, .097 - .0085 * x)

        def tip(j, i, p):
            if j >= 8:
                return ORANGE
            if 5 <= j <= 6 or i in [0, 13]:
                return TEAL
            return PORCELAIN

        span = [.22, 1., 2.94, 4.5, 5.29, 5.30, 5.42, 5.43, 5.55, 5.78, 5.95, 6.]
        shell(body, paint, [wing(x) for x in span], mul(X, side), tip)
        shell(body, orange, [wing(x, True) for x in [5.815, 5.95, 6.]], mul(X, side))
        axis = (1., side * .051, side * .009)
        flap = control("Flap_" + suffix, (side * .37, *hingeline(.37)), "flaps", axis, 0, 35)
        shell(flap, orange, [wing(x, True) for x in (.37, 1.67, 2.92)], mul(X, side))
        limits = (-23, 16) if side < 0 else (-16, 23)
        aileron = control("Aileron_" + suffix, (side * 2.975, *hingeline(2.975)), "aileron", mul(axis, -side), *limits)
        shell(aileron, orange, [wing(x, True) for x in (2.975, 4.35, 5.77)], mul(X, side))

    def fin(y, moving=False):
        hinge = 3.666 + .09 * y
        section = foil(y, 0., hinge, hinge + .595 - .075 * y, .031, True) if moving else foil(
            y, 0., 2.547 + .407 * y, hinge - .021, .071 - .013 * y
        )
        return [(x, h, z) for h, x, z in section]

    def tail_mark(j, i, p):
        return TEAL if j in [3, 4] else PORCELAIN

    shell(body, paint, [fin(y) for y in (.151, .62, .98, .99, 1.16, 1.17, 1.572)], Y, tail_mark)
    rudder = control("Leme", (0., .247, 3.666 + .09 * .247), "rudder", (0., 1., .09), -28, 28)
    shell(rudder, orange, [fin(y, True) for y in (.247, .74, 1.436)], Y)
    elevator = control("Profundor", (0., 1.575, 3.824), "elevator", mul(X, -1), -19, 25)
    xs = [-1.935, -1.72, -1.71, -.64, 0., .64, 1.71, 1.72, 1.935]

    def tips(j, i, p):
        return TEAL if j in [0, 1, 7, 8] else PORCELAIN

    shell(body, paint, [foil(x, 1.575, 3.008 + abs(x) * .142, 3.804, .062 - abs(x) * .009) for x in xs], X, tips)
    shell(elevator, orange, [foil(x, 1.575, 3.824, 4.228 - abs(x) * .059, .027, True) for x in xs], X)

    write_glb(path, "Planador_Serra")
    # Acrescentar os parâmetros e as articulações sem mudar os vértices.
    raw = path.read_bytes()
    size = unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20:20 + size])
    doc["asset"]["extras"] = {"sdv_aero": aero_data()}
    for node in doc["nodes"]:
        if node["name"] in hinges:
            node["extras"] = hinges[node["name"]]
    for key in ("images", "textures"):
        if not doc[key]:
            del doc[key]
    header = json.dumps(doc, separators=(",", ":"), allow_nan=False).encode()
    header += b" " * ((-len(header)) % 4)
    binary = raw[20 + size:]
    path.write_bytes(pack("<4sIII4s", b"glTF", 2, 20 + len(header) + len(binary), len(header), b"JSON") + header + binary)


if __name__ == "__main__":
    main(ART / "planador.glb")
