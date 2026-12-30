# SPDX-License-Identifier: GPL-3.0-only
"""Gera e reabre nove pares CSV/VTI com o leitor externo do VTK."""

import argparse
import csv
import subprocess
import tempfile
from pathlib import Path

import numpy as np
from vtkmodules.util.numpy_support import vtk_to_numpy
from vtkmodules.vtkCommonCore import vtkVersion
from vtkmodules.vtkIOXML import vtkXMLImageDataReader

ROOT = Path(__file__).resolve().parent.parent
GODOT = ROOT / ".engine" / "Godot_v4.8-stable_win64_console.exe"
DIMS = {"ZY": (25, 49, 97), "XY": (97, 49, 25), "XZ": (97, 25, 49)}
LOCAL = "rho_local_kg_m3"


def require(ok, message):
    if not ok:
        raise ValueError(message)


def generate(godot):
    cache = ROOT / ".cache"
    cache.mkdir(exist_ok=True)
    folder = Path(tempfile.mkdtemp(prefix="vtk-", dir=cache))
    print(f"Gerando os pares em {folder}", flush=True)
    subprocess.run(
        [
            str(godot.resolve()), "--headless", "--path", "game",
            "--log-file", str(folder / "godot.log"),
            "--script", "../tools/volume_vtk_cases.gd", "--", f"--out={folder.as_posix()}",
        ],
        cwd=ROOT,
        check=True,
    )
    return folder


def read_csv(path, local, count):
    with path.open(encoding="utf-8-sig", newline="") as file:
        reader = csv.DictReader(file)
        cols = reader.fieldnames or []
        require((LOCAL in cols) == local and (not local or cols[-1] == LOCAL), "coluna de densidade")
        require(len(cols) == len(set(cols)), "cabeçalho duplicado")
        rows = list(reader)
    require(len(rows) == count, "quantidade de amostras")
    for row in rows:
        require(None not in row and None not in row.values(), "linha incompleta ou com campo extra")
        require(row["visivel"] in ("0", "1"), "máscara de visibilidade")
        if row["visivel"] == "0":
            for key in ("vx_ms", "vy_ms", "vz_ms", "v_ms", "q_local_pa", LOCAL):
                require(not row.get(key), "leitura no interior de um sólido")
    return rows


def velocity(row, suffix="_ms"):
    return np.array([float(row[f"v{axis}{suffix}"]) for axis in "xyz"])


def check_probe(path, local):
    rows = read_csv(path, local, 49)
    require(rows[24]["visivel"] == "1", "centro invisível")
    if local:
        require(float(rows[24][LOCAL]) < float(rows[24]["rho"]), "ausência do escape quente")
    for row in rows:
        if row["visivel"] == "1":
            v = velocity(row)
            rho = float(row.get(LOCAL, row["rho"]))
            require(rho > 0 and abs(0.5 * rho * (v @ v) - float(row["q_local_pa"])) < 0.01,
                    "pressão dinâmica da sonda")
    return float(rows[24]["rho"])


def check_pair(path, local, ambient):
    rows = read_csv(path.with_suffix(".csv"), local, 97 * 49)
    plane = rows[0]["plano"]
    reader = vtkXMLImageDataReader()
    reader.SetFileName(str(path))
    reader.Update()
    grid = reader.GetOutput()
    dims = np.array(grid.GetDimensions())
    require(tuple(dims) == DIMS[plane], "dimensões da grade")
    origin = np.array(grid.GetOrigin())
    step = np.array(grid.GetSpacing())
    require(np.all(step > 0), "passos da grade")
    data = grid.GetPointData()
    arrays = {data.GetArrayName(i): vtk_to_numpy(data.GetArray(i)) for i in range(data.GetNumberOfArrays())}
    require(data.GetVectors().GetName() == "velocidade_ms" and data.GetScalars().GetName() == "rapidez_ms",
            "campos ativos")
    require((LOCAL in arrays) == local and len(arrays) == 6 + int(local), "esquema do VTI")
    reference = vtk_to_numpy(grid.GetFieldData().GetArray("rho_kg_m3"))
    require(reference.shape == (1,) and abs(float(reference[0]) - ambient) < 1.e-8, "densidade ambiente")
    for field in ("ar", "ar_inicial"):
        mask = arrays[field]
        require(mask.dtype == np.uint8 and np.all(mask <= 1), "máscara binária")
    valid = arrays["ar"].astype(bool)
    raw = arrays["ar_inicial"].astype(bool)
    u = arrays["velocidade_ms"].astype(float)
    before = arrays["velocidade_inicial_ms"].astype(float)
    rho = arrays[LOCAL].astype(float) if local else float(reference[0]) * valid
    require(np.all(np.isfinite(u)) and np.all(np.isfinite(before)), "vetor inválido")
    require(not np.any(u[~valid]) and not np.any(before[~raw]) and not np.any(valid & ~raw), "máscara de ar")
    # Os dados de referência são lidos dos centros da grade antes de qualquer reordenação do VTK.
    cells = np.fromfile(path.with_suffix(".raw"), dtype="<f4").reshape(-1, 4)
    require(np.array_equal(u, cells[:, :3]), "vetores do projetor")
    require(np.array_equal(rho.astype(np.float32), cells[:, 3]), "densidade da grade")
    require(np.all(rho[valid] > 0) and not np.any(rho[~valid]), "densidade nos sólidos")
    speed = np.linalg.norm(u, axis=1)
    pressure = 0.5 * rho * speed**2
    require(np.allclose(speed, arrays["rapidez_ms"], rtol=3.e-7, atol=1.e-5), "módulo da velocidade")
    require(np.allclose(pressure, arrays["q_local_pa"], rtol=3.e-7, atol=1.e-5), "pressão dinâmica")
    deviations = np.zeros(5)
    seen = set()
    for row in rows:
        p = np.array([float(row[f"{k}_m"]) for k in "xyz"])
        indices = np.rint((p - origin) / step).astype(int)
        require(np.all((indices >= 0) & (indices < dims)), "coordenadas fora do volume")
        x, y, z = indices
        i = x + dims[0] * (y + dims[1] * z)
        require(i not in seen and valid[i] == int(row["visivel"]), "índice ou visibilidade da seção")
        seen.add(i)
        require(abs(float(row["rho_kg_m3"]) - ambient) < 1.e-8, "referência do CSV")
        deviations[0] = max(deviations[0], np.max(abs(p - (origin + step * indices))))
        if valid[i]:
            deviations[1] = max(deviations[1], np.max(abs(velocity(row) - u[i])))
            deviations[2] = max(deviations[2], abs(float(row["q_local_pa"]) - float(arrays["q_local_pa"][i])))
            if local:
                deviations[3] = max(deviations[3], abs(float(row[LOCAL]) - rho[i]))
        if raw[i]:
            deviations[4] = max(deviations[4], np.max(abs(velocity(row, "_inicial_ms") - before[i])))
        else:
            require(all(not row[f"v{k}_inicial_ms"] for k in "xyz"), "velocidade inicial no sólido")
    require(np.all(deviations < [1.e-6, 1.e-6, 0.01, 1.e-6, 1.e-6]), f"diferenças CSV/VTI {deviations}")
    print(f"{path.parent.name} {plane} | {len(valid)} pontos | erro máximo de q entre arquivos {deviations[2]:.6f} Pa")
    return plane


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, default=GODOT, help="Caminho do executável do Godot")
    parser.add_argument("--ler", type=Path, help="Reabrir os resultados de uma execução anterior")
    args = parser.parse_args()
    folder = args.ler or generate(args.godot)
    print(f"VTK {vtkVersion.GetVTKVersion()} em {folder}")
    for name in ("helice", "jato", "duplo"):
        work = folder / name
        local = name != "helice"
        ambient = check_probe(work / "sonda.csv", local)
        files = sorted(work.glob("*.vti"))
        require(len(files) == 3, f"Esperava três pares em {work}")
        planes = {check_pair(file, local, ambient) for file in files}
        require(planes == set(DIMS), f"Orientações incompletas em {work}")
    print("VTK aprovado em 9 pares e 3 perfis.")


if __name__ == "__main__":
    main()
