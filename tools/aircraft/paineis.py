# SPDX-License-Identifier: GPL-3.0-only
"""Exemplos OBJ para comparar o vento em uma placa de 2,40 × 1,20 × 0,12 m."""

from collections import Counter
from math import hypot, isclose, pi
from pathlib import Path

PATH = Path(__file__).resolve().parents[2] / "game" / "art" / "plane" / "ensaios"
X, Y, Z = 1.2, 0.06, 0.6
R = 0.2
CORNERS = ((X, -Z), (-X, -Z), (-X, Z), (X, Z))
COUNT = (32, 16, 32, 16)


def panel(opening: bool) -> str:
    rim = []
    for i, (x, z) in enumerate(CORNERS):
        a, b = CORNERS[(i + 1) % 4]
        for j in range(COUNT[i]):
            t = j / COUNT[i]
            rim.append((x + t * (a - x), z + t * (b - z)))
    hole = [(x * R / hypot(x, z), z * R / hypot(x, z)) for x, z in rim]
    vertices = [(x, y, z) for y in (Y, -Y) for ring in (rim, hole) for x, z in ring]
    n = len(rim)
    faces = []
    if not opening:
        vertices.extend([(0.0, Y, 0.0), (0.0, -Y, 0.0)])
    for i in range(n):
        j = (i + 1) % n
        # Duas peles com nós idênticos nos dois arquivos.
        for face in ((i, j, n + j), (i, n + j, n + i)):
            faces.append(face)
            faces.append(tuple(k + 2 * n for k in reversed(face)))
        faces.extend([(i, 2*n + i, 2*n + j), (i, 2*n + j, j)])
        if opening:
            faces.extend([(n + i, n + j, 3*n + j), (n + i, 3*n + j, 3*n + i)])
        else:
            faces.extend([(n + i, n + j, 4*n), (3*n + j, 3*n + i, 4*n + 1)])

    # Cada aresta tem exatamente duas faces orientadas em sentidos opostos.
    edges = Counter((t[i], t[(i+1) % 3]) for t in faces for i in range(3))
    assert all(count == edges[b, a] == 1 for (a, b), count in edges.items())
    volume = 0.0
    for face in faces:
        (x, y, z), (a, b, c), (p, q, r) = [vertices[i] for i in face]
        volume += (x * (b*r-c*q) + y * (c*p-a*r) + z * (a*q-b*p)) / 6
    expected = 2 * Y * (4 * X * Z - (pi * R**2 if opening else 0))
    assert isclose(volume, expected, rel_tol=0.0001)
    print(f"{len(vertices)} vértices, {len(faces)} triângulos, {volume:.6f} m³")
    lines = ["# Serra do Vento | SPDX-License-Identifier: GPL-3.0-only",
             "# Unidade m | +Y acima | -Z frente | tools/aircraft/paineis.py"]
    lines.extend(f"v {x:.9f} {y:.9f} {z:.9f}" for x, y, z in vertices)
    lines.extend(f"f {i+1} {j+1} {k+1}" for i, j, k in faces)
    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    PATH.mkdir(exist_ok=True)
    (PATH / ".gdignore").write_bytes(b"")
    for perforated, name in ((False, "painel-integro.obj"), (True, "painel-perfurado.obj")):
        (PATH / name).write_bytes(panel(perforated).encode("ascii"))
