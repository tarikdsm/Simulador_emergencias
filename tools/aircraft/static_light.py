# SPDX-License-Identifier: GPL-3.0-only
"""Low-wing visitors for the aeroclub. Single static model, individual liveries."""
from math import cos, sin, tau
from mesh import ART, Part, material, write_glb, X, Z

paint = material("Enamel", rough=0.38, metal=0.15)
accent = material("Livery", rough=0.33, metal=0.28)
canopy = material("Blue tinted glass", "244156", rough=0.12, metal=0.62)
cream, grey, rubber = "e4e1d2", "83888a", "1b1e22"
body = Part("Visitante")


def hull():
    # Elevation, half-width, crown depth, length station.
    stations = [(1.14, .18, .17, -2.02), (1.13, .39, .31, -1.94),
                (1.11, .438, .35, -1.54), (1.07, .49, .428, -.85),
                (1.064, .538, .43, -.33), (1.057, .517, .405, .7),
                (1.079, .436, .37, 1.23), (1.19, .298, .286, 2.25),
                (1.36, .123, .174, 3.91), (1.39, .073, .124, 4.58),
                (1.415, .002, .016, 4.75)]

    def ring(h, w, r, z):
        return [(w * cos(tau * i / 20), h + r * sin(tau * i / 20), z) for i in range(20)]
    rows = [ring(*section) for section in stations]
    body.patch(paint, rows, lambda j, i, p: (p[0], p[1] - stations[j][0], 0), cream, wrap=True)
    body.face(paint, rows[0], (0, 0, -1), grey)
    bubble = [(1.24, .33, .184, -.98), (1.21, .48, .444, -.63), (1.20, .487, .657, -.17),
              (1.20, .482, .684, .44), (1.19, .454, .60, .94), (1.24, .326, .365, 1.37),
              (1.26, .14, .157, 1.68)]
    panes = [ring(*section)[:11] for section in bubble]
    body.patch(canopy, panes, lambda j, i, p: (p[0], p[1] - 1.2, 0))
    for i in [0, 2, 4, 6]:
        body.tube(paint, panes[i], .027, cream, 5)
    body.tube(paint, [row[5] for row in panes], .039, cream, 6)
    for s in [-1, 1]:
        for d, mat, radius, tone in [(.0, accent, .048, "ffffff"), (-.092, paint, .018, "183143")]:
            body.tube(mat, [(s * w, h + d + max(z - .7, 0) * .016, z)
                            for h, w, r, z in stations[1:-1]], radius, tone, 5)


def aerofoil(x, y, z, chord, vertical=False):
    section = [(0, .0), (.027, .036), (.138, .059), (.35, .063), (.69, .041),
               (.94, .012), (1, .0), (.66, -.023), (.18, -.033), (.036, -.021)]
    if vertical:
        return [(x + dy * chord, y, z + dz * chord) for dz, dy in section]
    return [(x, y + dy * chord, z + dz * chord) for dz, dy in section]


def surfaces():
    for s in [-1, 1]:
        for endpoints in [[(.21, .83, -.76, 1.78), (2.49, .946, -.665, 1.56),
                           (4.39, 1.071, -.463, 1.21), (4.84, 1.1, -.42, 1.13),
                           (5.14, 1.202, -.379, 1.07)],
                          [(.06, 1.46, 3.44, 1.12), (1.44, 1.55, 3.686, .81), (1.73, 1.56, 3.78, .732)]]:
            wings = [aerofoil(s * x, y, z, c) for x, y, z, c in endpoints]
            skin = lambda j, i, p: (0, 1 if i < 6 else -1, 0)
            body.patch(paint, wings[:-1], skin, cream, wrap=True)
            body.patch(accent, wings[-2:], skin, wrap=True)
            body.face(accent, wings[-1], (s, 0, 0))
            body.tube(paint, [ring[4] for ring in wings], .008, grey, n=4)
        body.bead(paint, (s * 5.14, 1.202, -.23), (.054, .043, .172), "be2811" if s < 0 else "42ab68", 8, 4)
        body.rod(paint, (s * 1.22, .84, .51), (s * 1.402, .249, .47), .045, grey, 8)
    fin = [aerofoil(0, y, z, c, True) for y, z, c in [(1.37, 3.03, 1.68), (1.83, 3.645, 1.03),
            (2.27, 3.926, .68), (2.45, 4.07, .548), (2.59, 4.135, .491)]]
    outward = lambda j, i, p: (1 if i < 6 else -1, 0, 0)
    body.patch(paint, fin[:3], outward, cream, wrap=True)
    body.patch(accent, fin[2:], outward, wrap=True)
    body.face(accent, fin[-1], (0, 1, 0))


def hardware():
    body.rod(paint, (0, .99, -1.336), (0, .22, -1.45), .056, grey, 10)
    for s in [-1, 0, 1]:
        t = .92 if not s else 1
        p = (1.402 * s, t * .219, .47 if s else -1.45)
        body.revolve(paint, p, X, [(-.09, .122*t), (-.058, .207*t), (0, .221*t),
                     (.058, .207*t), (.09, .122*t)], rubber, n=16)
        body.revolve(paint, p, X, [(-.101, .102), (.101, .102)], grey, n=12)
        body.bead(paint, (p[0], p[1]+.108, p[2]+.053), (.126, .17, .37), cream, 12, 6)
    body.revolve(paint, (0, 1.14, -2.018), Z, [(-.294, .017), (-.23, .109), (-.084, .193),
                 (-.019, .202), (.02, .186)], grey, n=16)
    for s in [-1, 1]:
        body.rod(paint, (.035*s, 1.14, -2.11), (.847*s, 1.14+.235*s, -2.112), .072, rubber, 8, .041)
        body.rod(paint, (.847*s, 1.14+.235*s, -2.112), (.942*s, 1.14+.262*s, -2.11), .041, "fbb839", 8, .029)


if __name__ == "__main__":
    hull()
    surfaces()
    hardware()
    write_glb(ART / "visitante.glb")
