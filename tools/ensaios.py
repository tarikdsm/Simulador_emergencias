# SPDX-License-Identifier: GPL-3.0-only
"""Reproduz os exemplos, confere CSV e VTI e monta o leitor local da alfa 0.3."""

import argparse
from array import array
import base64
import csv
import hashlib
import io
import json
import math
from pathlib import Path
import re
import struct
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
import zipfile

ROOT = Path(__file__).resolve().parent.parent
GODOT = ROOT / ".engine" / "Godot_v4.8-stable_win64_console.exe"
DEST = ROOT / "build" / "SerraDoVento-Ensaios"
FLIGHTS = {
    0: ("pedra", "Pedra no céu", 13398),
    1: ("mergulho", "Mergulho quase vertical", 2161),
    2: ("fumaca", "Fumaça na cabine", 6961),
    3: ("queda", "Impactos sucessivos", 14057),
}
CUTS = {
    "asa-50cm": "Asa · Furo de 50 cm",
    "integra": "Asa íntegra",
    "asa-30mm": "Asa · Furo de 30 mm",
    "helice": "Hélice com potência",
    "molinete": "Hélice em molinete",
    "escape": "Saída do turbojato",
    "admissao": "Admissão do turbojato",
}
FORCES = """horizontal_ms vy_ms rapidez_ms trajetoria_rad em_estol carga_continua_y_g
    rpm tanque_l escape_k linha_l_s chama no_solo acidente
    dv_choque_x_ms dv_choque_y_ms dv_choque_z_ms dv_externo_x_ms dv_externo_y_ms dv_externo_z_ms
    dh_ms dh_transversal_ms dh_paralela_ms dh_helice_ms dh_apoio_ms dh_outros_ms
    dh_externo_ms dh_massa_ms dh_choque_ms dh_troca_cg_ms dh_separacao_ms dh_residuo_ms
    mascara_separacoes""".split()
SENSORS = """cabine_pa cabine_k oxigenio_pa fumaca_mg_m3 radiacao_w_m2
    pescoco_fx_n pescoco_fy_n pescoco_fz_n pescoco_momento_nm estado_id causa_id
    mascara_queimaduras desmaios indice_cabeca torax_25ms_g trauma sobrecarga privacao_o2
    dose_fumaca imersao_s dose_frio exposicao_s inconsciente_s mascara_eventos pulso_impacto pulso_janela_ms pulso_regiao""".split()
BODY = "cabeca pescoco torax pelve pe_esquerdo pe_direito".split()
SENSORS += [part + suffix for part in BODY for suffix in ("_x_g", "_y_g", "_z_g", "_k", "_dose_termica")]
VOLUME = ("velocidade_ms", "velocidade_inicial_ms", "ar", "ar_inicial", "rho_local_kg_m3")


def require(ok, message):
    if not ok:
        raise ValueError(message)


def generate(godot):
    cache = ROOT / ".cache"
    cache.mkdir(exist_ok=True)
    work = Path(tempfile.mkdtemp(prefix="ensaios-", dir=cache))
    print(f"Fontes dos ensaios em {work}", flush=True)
    for script, flags in (("force_interval", ["--paired"]), ("volume_play", []), ("flow_compare", ["--jet"]),
                          ("ensaios_bancada", [])):
        log = work / (script + ".log")
        runner = "../tools/ensaios_bancada.gd" if script == "ensaios_bancada" else f"res://tests/{script}.gd"
        cmd = [str(godot.resolve()), "--headless", "--path", "game", "--quit-after", "6000",
               "--script", runner, "--", "--test", *flags,
               "--out=" + work.as_posix()]
        with log.open("wb") as output:
            subprocess.run(cmd, cwd=ROOT, check=True, stdout=output, stderr=subprocess.STDOUT, timeout=240)
    return work


def checked_log(work, name, tag):
    raw = (work / (name + ".log")).read_bytes()
    text = raw.decode("utf-16" if raw[:2] in (b"\xff\xfe", b"\xfe\xff") else "utf-8-sig")
    require(re.search(rf"^{tag} checks=\d+ failures=0\s*$", text, re.M) and
            not re.search(r"^(SCRIPT ERROR|ERROR:|FAIL )", text, re.M), f"Verifique {name}.log")
    return text


def binary(values):
    # A versão ilustrada usa precisão simples. Os CSV são os próprios arquivos do jogo.
    packed = values if isinstance(values, array) else array("f", values)
    if sys.byteorder != "little":
        packed.byteswap()
    return base64.b64encode(packed.tobytes()).decode("ascii")


def columns(rows, keys):
    return {k: binary(float(row[k]) if row.get(k) else math.nan for row in rows)
            for k in keys if k in rows[0]}


def table(path, count, width):
    with path.open(newline="", encoding="utf-8-sig") as file:
        records = csv.DictReader(file)
        keys = records.fieldnames or []
        require(len(keys) == len(set(keys)) == width, f"Cabeçalho divergente em {path.name}")
        rows = list(records)
    require(len(rows) == count and all(None not in r and None not in r.values() for r in rows),
            f"Linhas inválidas em {path.name}")
    return rows


def markers(name, data, seat, contacts):
    """Os atalhos devem apontar para o que ocorreu nesta simulação a 120 Hz."""
    end = len(data)-1

    def first(rows, key, lower=0.0, start=0):
        for i in range(start, len(rows)):
            if float(rows[i][key]) > lower:
                return i
        raise ValueError(f"Evento ausente em {name}, campo {key}")

    def contact(label):
        for tick, mark in contacts:
            if label in mark:
                return tick
        raise ValueError(f"Contato ausente em {name}, esperado {label}")

    if name == "mergulho":
        enter = first(data, "em_estol")
        leave = next(i for i in range(enter+1, end) if float(data[i]["em_estol"]) == 0)
        cursor = min(range(len(data)), key=lambda k: float(data[k]["horizontal_ms"]))
        pin = 7 * 120
        require(pin < cursor and float(data[cursor]["horizontal_ms"]) < .1, "Mínimo do mergulho")
        items = [(enter, "Aviso de estol"), (pin, "Referência"), (leave, "Fim do aviso"),
                 (cursor, "Horizontal mínima"), (end, "Saída do mergulho")]
    elif name == "pedra":
        cursor, pin = contact("meteorito"), 0
        items = [(cursor, "Asa perfurada"), (contact("pavimento"), "Toque na pista"), (end, "Parada")]
    elif name == "fumaca":
        cursor = first(seat, "desmaios")
        pin = first(data, "linha_l_s")
        items = [(pin, "Vazamento"), (first(data, "chama"), "Ignição"),
                 (first(seat, "mascara_queimaduras"), "Queimaduras"), (cursor, "Desmaio"),
                 (contact("Motor"), "Perda do motor"), (first(seat, "estado_id", 3), "Morte")]
    else:
        wing = contact("Asa esquerda  ·  árvore")
        pin = wing-1
        cursor = next(i for i, sample in enumerate(seat) if int(float(sample["mascara_eventos"])) & 2)
        peak = max(range(len(seat)), key=lambda k: sum(float(seat[k][f"torax_{d}_g"])**2 for d in "xyz"))
        require(wing < cursor <= peak and float(seat[cursor]["causa_id"]) == 2, "Trauma nos impactos")
        lost = first(seat, "desmaios")
        awake = next(i for i in range(lost+1, end) if float(seat[i]["estado_id"]) == 2)
        require(cursor < peak == lost < awake and abs(float(seat[-1]["inconsciente_s"]) -
                (awake-lost)/120) < 2.e-6, "Intervalo de inconsciência nos impactos")
        require(seat[cursor]["pulso_regiao"] == seat[lost]["pulso_regiao"] == "Pescoço" and
                seat[lost+1]["pulso_regiao"] == "Tórax", "Regiões nos impactos")
        items = [(contact("meteorito"), "Asa perfurada"), (contact("grama"), "Toque na grama"),
                 (wing, "Perda da asa"), (cursor, "Primeira lesão"), (peak, "Pico e desmaio"),
                 (awake, "Recuperou os sentidos"), (end, "Fim do registro")]
    # Dois fatos no mesmo passo ocupam apenas um botão.
    groups = {}
    for step, label in sorted(items):
        groups.setdefault(step, []).append(label)
    print(f"  {name} | " + ", ".join(f"{step} {' / '.join(notes)}" for step, notes in groups.items()))
    return {"pin": pin, "cursor": cursor, "jumps": [[k, " e ".join(v).lower().capitalize()
              if len(v) > 1 else v[0]] for k, v in groups.items()]}


def flight(work, log, idx, entries):
    name, title, size = FLIGHTS[idx]
    found = re.findall(rf"^PAR {idx} (forcas-[\dT-]+\.csv) (piloto-[\dT-]+\.csv)\s*$", log, re.M)
    require(len(found) == 1, f"Par ausente ou duplicado em {title}")
    fa, pa = (work / file for file in found[0])
    data = table(fa, size, 74)
    seat = table(pa, size, 61)
    body_ids = {"": 0, "Cabeça": 1, "Pescoço": 2, "Tórax": 3, "Pelve": 4}
    largest, worst = 0., 0.
    for i, (a, b) in enumerate(zip(data, seat)):
        require(float(a["tick"]) == float(b["tick"]) == i and
                max(abs(float(x["instante_s"]) - i/120) for x in (a, b)) < 1.e-8,
                f"Amostras fora de ordem em {title}")
        require(b["pulso_regiao"] in body_ids, "Região de impacto desconhecida")
        worst = max(worst, float(b["pulso_impacto"]))
        require(abs(worst - float(b["trauma"])) < 2.e-6, "Trauma acumulado divergente")
        for row in (a, b):
            require(all(math.isfinite(float(val)) for key, val in row.items()
                        if val and key not in ("estado", "causa", "pulso_regiao")), "Valor não finito")
        h = math.hypot(float(a["vx_ms"]), float(a["vz_ms"]))
        require(abs(h - float(a["horizontal_ms"])) < 1.e-8, "Velocidade horizontal")
        if not i:
            require(not a["massa_kg"] and not a["dh_ms"], "Intervalo antes da amostra zero")
            continue
        terms = [float(a["dh_" + k + "_ms"]) for k in ("transversal", "paralela", "helice", "apoio", "outros")]
        sub = [float(a["dh_" + k + "_ms"]) for k in ("externo", "massa", "choque", "troca_cg", "separacao", "residuo")]
        require(abs(sum(sub) - terms[-1]) < 1.e-9 and abs(sum(terms) - float(a["dh_ms"])) < 1.e-9
                and abs(sum(terms) - h + float(data[i-1]["horizontal_ms"])) < 1.e-8, "Parcelas horizontais")
        for axis in "xyz":
            mass = float(a["massa_kg"])
            force = sum(float(a[k + "_" + axis + "_n"]) for k in ("transversal", "paralela", "helice", "apoio"))
            dv = force / (mass * 120) + float(a["dv_outros_" + axis + "_ms"])
            if axis == "y":
                dv -= float(a["gravidade_ms2"]) / 120
            key = f"v{axis}_ms"
            largest = max(largest, abs(float(a[key]) - float(data[i-1][key]) - dv))
    require(largest < .00002, f"Impulso divergente em {title}")
    contacts = [[int(t), label.strip()] for t, label in re.findall(rf"^CONTATO {idx} (\d+) (.+)$", log, re.M)]
    require(all(0 <= t < size for t, _ in contacts), "Contato fora do trecho")
    marks = markers(name, data, seat, contacts)
    for sample in seat:
        sample["pulso_regiao"] = str(body_ids[sample["pulso_regiao"]])
    entries[f"voos/{name}-forcas.csv"] = fa.read_bytes()
    entries[f"voos/{name}-piloto.csv"] = pa.read_bytes()
    print(f"{title} | {size} instantes | resíduo por eixo {largest:.3g} m/s | piloto {seat[-1]['estado']}")
    return {"title": title, "contacts": contacts, "n": size, "first": 0, **marks,
            "fields": {**columns(data, FORCES), **columns(seat, SENSORS)}}


def bench_measurements(folder, contents):
    """Os CSV vêm das mesmas rotinas de gravação usadas na bancada."""
    checked_log(folder, "ensaios_bancada", "BENCH_DATA")
    data = {}
    for key, title, count, width in (
        ("polar-asa", "Asa íntegra e perfurada", 164, 145),
        ("jatos", "Corte do jato direito", 1201, 147),
        ("linha", "Vazamento no cofre", 841, 147),
        ("corte-voo", "Corte após 10 s de voo", 481, 147),
        ("polar-decolagem", "Flaps na decolagem", 164, 145),
        ("polar-pouso", "Flaps no pouso", 164, 145),
        ("perfil-asa", "Perfil pelo furo", 49, 154),
    ):
        if key in ("linha", "jatos", "corte-voo"):
            files = list((folder / key).glob("serie-*.csv"))
            require(len(files) == 1, f"Série {title} ausente ou duplicada")
            path = files[0]
        else:
            path = folder / (key + ".csv")
        rows = table(path, count, width)
        for i, record in enumerate(rows):
            x = {k: float(v) for k, v in record.items() if v and k != "amostra"}
            require(all(map(math.isfinite, x.values())), "Leitura inválida em " + title)
            require(abs(x["q_pa"] - .5*x["rho"]*x["speed"]**2) < .001, "Pressão dinâmica")
            require(abs(x["lift_n"] - x["q_pa"]*x["ref_area_m2"]*x["cl"]) < .0001, "Escala de sustentação")
            require(abs(x["vertical_n"] - x["fy_n"] - x["gravity_y_n"]) < .0001, "Balança vertical")
            if "series_s" in x:
                require(x["tick"] == i and abs(x["series_s"] - i/120.) < 1.e-8, "Relógio da série")
                if key == "jatos":
                    for jet in ("jet1_", "jet2_"):
                        require(abs(x[jet+"gross_n"] - x[jet+"ram_n"] + x[jet+"pressure_n"]
                                    - x[jet+"n"]) < 1.e-6, "Empuxo do turbojato")
                    require(abs(x["thrust_n"] - x["jet1_n"] - x["jet2_n"]) < .001,
                            "Empuxo axial dos motores paralelos")
        if key.startswith("polar"):
            require([r["amostra"] for r in rows] == ["base", "atual"] + ["varredura"]*81 +
                    ["varredura_base"]*81, "Ordem das curvas")
            for i in range(81):
                for j in (2+i, 83+i):
                    require(abs(math.degrees(float(rows[j]["elevation_rad"])) + 14 - .5*i) < 1.e-6,
                            "Ângulos da varredura")
            delta = float(rows[1]["lift_n"]) - float(rows[0]["lift_n"])
            require(delta < -200. if key == "polar-asa" else delta > 1500., "Sinal da sustentação")
        elif key == "jatos":
            require(float(rows[120]["jet2_n"]) > 900. and float(rows[600]["jet2_n"]) < 0. and
                    float(rows[-1]["jet2_n"]) > 800., "Corte e retomada de um turbojato")
        elif key == "corte-voo":
            require(all(abs(float(x["motor_origin_s"]) - 10.) < 1.e-7 and float(x["carried_line"]) == 1.
                        for x in rows), "Origem da linha de combustível")
            require(float(rows[0]["line_lps"]) > 0. == float(rows[1]["line_lps"]) and
                    float(rows[33]["ignition_s"]) >= .12 and float(rows[33]["film_kg"]) == 0. and
                    all(float(x["ignition_s"]) == 0. and x["engine_damage"] == rows[33]["engine_damage"]
                        for x in rows[34:]) and
                    float(rows[228]["fire"]) > 0. == float(rows[229]["fire"]) and
                    abs(float(rows[-1]["extinguished_s"]) - 229/120.) < 1.e-7, "Corte no suporte")
        elif key == "linha":
            require(float(rows[120]["line_lps"]) == 0. and float(rows[121]["line_lps"]) > 0. and
                    float(rows[157]["fire"]) == 0. < float(rows[158]["fire"]) and
                    float(rows[361]["line_lps"]) == 0. < float(rows[361]["fire"]) and
                    float(rows[629]["fire"]) > 0. == float(rows[630]["fire"]), "Sequência do fogo")
        else:
            require(sum(r["visivel"] == "1" for r in rows) == 19 and float(rows[24]["vy_ms"]) > 20.,
                    "Abertura na posição da sonda")
            require(all(bool(r["v_ms"]) == (r["visivel"] == "1") for r in rows), "Leitura na parede")
        print(f"Balança {title} | {count} amostras | {width} colunas")
        raw = path.read_bytes()
        contents[f"bancada/{key}.csv"] = raw
        data[key] = {"title": title, "csv": raw.decode("utf-8-sig")}
    return data


def read_vti(vti, dims):
    tree = ET.parse(vti)
    domain = tree.find("ImageData")
    require(domain is not None and tree.getroot().get("byte_order") == "LittleEndian", "VTI inválido")
    require(domain.get("WholeExtent") == " ".join(f"0 {n-1}" for n in dims), "Dimensão da seção de referência")
    values = {}
    for field in domain.findall("./Piece/PointData/DataArray"):
        block = base64.b64decode(field.text.strip(), validate=True)
        size, = struct.unpack_from("<I", block)
        require(size == len(block)-4, "Seção binária incompleta")
        fmt = "f" if field.get("type") == "Float32" else "B"
        data = array(fmt)
        data.frombytes(block[4:])
        if sys.byteorder != "little":
            data.byteswap()
        require(len(data) == 118825 * int(field.get("NumberOfComponents", "1")), "Forma do volume")
        values[field.get("Name")] = data
    return values, [float(n) for n in domain.get("Origin").split()]


def section(vti, entries, samples, named):
    plane = vti.with_suffix(".csv")
    with plane.open(encoding="utf-8-sig") as file:
        width = len(next(csv.reader(file)))
    require(width in (31, 32), "Seção sem projeção")
    rows = table(plane, 97*49, width)
    center = rows[24*97+48]
    if plane.name in named:
        key = named[plane.name]
    elif width == 32:
        key = "escape" if float(center["rho_local_kg_m3"]) < .9*float(center["rho_kg_m3"]) else "admissao"
    else:
        key = "asa-50cm" if float(center["vazao_imposta_m3s"]) > 1 else "asa-30mm"
    prefix = "tunel/" + key
    if key in samples:
        require(entries[prefix+".csv"] == plane.read_bytes() and entries[prefix+".vti"] == vti.read_bytes(),
                "Uma segunda exportação da mesma seção divergiu")
        return
    front = key in ("helice", "molinete")
    dims = [97, 49, 25] if front else [25, 49, 97]
    axes = "XY" if front else "ZY"
    require([int(center["n"+axis]) for axis in "xyz"] == dims, "Dimensões da grade")
    volume, origin = read_vti(vti, dims)
    if front:
        require(abs(float(center["vz_livre_ms"])-54.) < .001 and float(center["vx_livre_ms"]) == 0,
                "Vento frontal de 54 m/s")
        side = rows[24*97+76]
        for channel in ("vy_ms", "vy_inicial_ms"):
            diff = float(center[channel]) - float(side[channel])
            require(abs(diff) > .5 and (diff > 0) == (key=="helice"), "Sentido do giro no disco")
    for xy, row in enumerate(rows):
        j, i = divmod(xy, 97)
        k = i+97*(48-j+49*12) if front else 12+25*(48-j+49*i)
        require(row["plano"] == axes and (int(row["i"]), int(row["j"])) == (i, j)
                and int(row["visivel"]) == volume["ar"][k], "Máscara da seção")
        if row["visivel"] == "1":
            for suffix in ("", "_inicial"):
                vel = [float(row["v"+axis+suffix+"_ms"]) for axis in "xyz"]
                field = volume["velocidade"+suffix+"_ms"]
                require(max(abs(vel[c]-field[3*k+c]) for c in range(3)) < 1.e-6,
                        "Velocidade da seção no volume")
            require(abs(float(row["q_local_pa"])-volume["q_local_pa"][k]) < .01,
                    "Pressão dinâmica da seção")
            if width == 32:
                require(abs(float(row["rho_local_kg_m3"])-volume["rho_local_kg_m3"][k]) < 1.e-6,
                        "Densidade do gás")
    entries[prefix+".csv"] = plane.read_bytes()
    entries[prefix+".vti"] = vti.read_bytes()
    samples[key] = {
        "title": CUTS[key], "plane": axes, "dims": dims, "origin": origin,
        "step": [float(center["d" + axis + "_m"]) for axis in "xyz"],
        "density": float(center["rho_kg_m3"]), "bore": float(center["vazao_imposta_m3s"] or 0),
        "fields": {field: binary(volume[field]) for field in VOLUME if field in volume},
    }
    print(f"{CUTS[key]} | 4.753 pontos da camada central conferidos no VTI")


README = """SERRA DO VENTO  /  ALFA 0.3.0
Amostras de investigação do PT-SDV

Abra Ensaios.html no navegador. O painel funciona localmente e mostra as
quatro gravações e os sete volumes de vento. Os exemplos ficam no
próprio arquivo. Use Abrir arquivo para ler suas próprias exportações
de forças, piloto, corte (CSV) ou volume (VTI).

No painel de voo, clique no gráfico ou escolha uma ocorrência. As setas
andam um passo de 1/120 s. Compare os dois instantes em Mergulho ou procure
os picos de carga em Impactos sucessivos. Em Fumaça na cabine, acompanhe a
temperatura e o O₂ até o desmaio e a morte. Em Piloto, Medição traz o
trauma, o esforço no pescoço e a dose térmica da região selecionada.
Em Cabine, Doses acumuladas compara falta de oxigênio, frio e fumaça.
Os índices são regras internas do jogo. Em Pedra no céu veja o pouso.

Em Túnel, escolha a seção lateral, frontal ou superior. Clique para mover
a mira e ajuste a camada no controle de profundidade. Compare o campo
inicial com o projetado. Com a mesma grade, compare também dois ensaios
pela opção Atual − base. É possível abrir dois VTI ou dois cortes CSV
compatíveis. Confira a ordem no topo e use Inverter comparação para trocar
a base. Outra opção é abrir o CSV de diferença salvo pelo simulador.
A cor mostra a grandeza escolhida. As setas indicam a direção do ar no
plano ou a mudança do vetor na comparação. A rapidez considera também
a componente perpendicular ao plano.

A pasta voos contém um CSV da aeronave e outro do piloto por gravação.
A coluna tick identifica o mesmo instante no par. Os vetores do avião usam
os eixos do mundo. As acelerações do piloto usam os eixos do corpo.
A velocidade horizontal vem do centro de massa. A carga contínua em Y
exclui os impulsos instantâneos. A primeira linha de forças contém somente
o estado inicial. O painel ilustra as séries em precisão simples. Use os
CSV originais para recalcular os balanços, com vírgula entre campos e ponto
decimal. Só combine arquivos que tenham vindo do mesmo voo.

Em tunel, o CSV corresponde à seção central de cada volume. O VTI contém
os campos inicial e projetado em 25 camadas. É possível abrir o VTI no
ParaView. A sonda de escape fica 25 mm depois da saída. A de admissão
fica 15 mm antes da entrada. A grade da asa distingue 50 cm e 30 mm.
Os cortes frontais da hélice usam o mesmo vento de 54 m/s. Na camada
central, compare o eixo vertical a 70% do raio nas duas metades do disco.

Em Balança, percorra as curvas com e sem flaps e compare a asa perfurada
com a íntegra. Na série dos dois jatos, a ignição do segundo é desligada
e religada. Na série do cofre, o combustível continua queimando depois
do fechamento da linha. Em Corte após 10 s de voo, o motor vem de
Fumaça na cabine. A válvula é fechada no suporte no primeiro passo.
O último passo de queima termina em 0,275 s. O indicador residual zera
1,908 s depois do corte. O voo de origem fica intacto.
Os CSV originais estão em bancada. No perfil,
a ausência de uma leitura indica uma posição dentro do modelo.

Para comparar malhas, abra tunel/diferenca-paineis.csv. O centro da placa
de 2,40 × 1,20 m passa a ter uma abertura circular de 40 cm. Os dois OBJ
de modelos foram gerados pelo projeto com tools/aircraft/paineis.py.
Use metros, topo +Y e frente −Z ao abri-los no simulador.

Os registros saem do simulador, sem medições em pessoas ou aeronaves reais.
Os desfechos são regras do jogo. A projeção do túnel é aproximada.
As quatro demonstrações foram gravadas com entradas sintéticas.

Use o código do projeto para repetir os testes com python tools/ensaios.py.
Veja docs/painel-ensaios.md, docs/manobras.md, docs/piloto.md e docs/volume.md.
Serra do Vento. GPL-3.0-only. Consulte LICENSE.
"""


def write_release(items, sample, folder):
    sources = Path(__file__).with_name("ensaios")
    template = (sources / "painel.html").read_text(encoding="utf-8")
    for name in ("painel.css", "painel.js", "curvas.js", "voos.js", "tunel.js", "bancada.js", "arquivo.js"):
        tag = "__" + name + "__"
        require(template.count(tag) == 1, f"Inclusão de {name} ausente ou duplicada")
        template = template.replace(tag, (sources / name).read_text(encoding="utf-8"))
    marker = "__SDV_AMOSTRAS__"
    require(template.count(marker) == 1, "Modelo do painel incompleto")
    raw = json.dumps(sample, separators=(",", ":"), ensure_ascii=False, allow_nan=False).replace("<", "\\u003c")
    items["Ensaios.html"] = template.replace(marker, raw).encode("utf-8")
    items["LEIA-ME.txt"] = README.replace("\n", "\r\n").encode("utf-8-sig")
    items["LICENSE"] = (ROOT / "LICENSE").read_bytes()
    items["SHA256SUMS.txt"] = "".join(
        f"{hashlib.sha256(blob).hexdigest()}  {name}\n" for name, blob in sorted(items.items())).encode()
    temp = folder / "ensaios.zip"
    with zipfile.ZipFile(temp, mode="w", compression=zipfile.ZIP_DEFLATED) as archive:
        for name, blob in sorted(items.items()):
            entry = zipfile.ZipInfo(name, date_time=(2026, 12, 30, 0, 0, 0))
            archive.writestr(entry, blob, compress_type=zipfile.ZIP_DEFLATED, compresslevel=6)
    with zipfile.ZipFile(temp) as reader:
        require(set(reader.namelist()) == set(items) and reader.testzip() is None, "ZIP incompleto")
        for name, blob in items.items():
            require(reader.read(name) == blob, f"Erro no ZIP em {name}")
    package = DEST.with_suffix(".zip")
    page = DEST.with_suffix(".html")
    digest = hashlib.sha256(temp.read_bytes()).hexdigest()
    DEST.parent.mkdir(exist_ok=True)
    for path, blob in [(page, items["Ensaios.html"]), (package, temp.read_bytes()),
                       (package.with_suffix(".zip.sha256"), f"{digest}  {package.name}\n".encode())]:
        part = path.with_suffix(path.suffix + ".part")
        part.write_bytes(blob)
        part.replace(path)
    print(f"ENSAIOS {len(items)} arquivos | SHA-256 {digest}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, default=GODOT, help="Godot portátil com o projeto já importado")
    parser.add_argument("--ler", type=Path, help="Reutilizar uma pasta anterior dos testes pareados e de volume")
    parser.add_argument("--conferir", action="store_true", help="Validar somente as simulações")
    args = parser.parse_args()
    folder = args.ler or generate(args.godot)
    log = checked_log(folder, "force_interval", "INTERVAL")
    cuts = checked_log(folder, "volume_play", "VOLUME_PLAY")
    comparison = checked_log(folder, "flow_compare", "COMPARE_FLOW")
    cuts += "\n" + comparison
    named = {filename: name for name, filename in re.findall(
        r"^CORTE (helice|molinete|integra) (corte-[\dT-]+\.csv)\s*$", cuts, re.M)}
    contents = {}
    flights = {FLIGHTS[i][0]: flight(folder, log, i, contents) for i in (1, 3, 2, 0)}
    maps = {}
    for path in sorted(folder.glob("corte-*.vti")):
        section(path, contents, maps, named)
    require(set(maps) == set(CUTS) and len(contents) == 2*(len(FLIGHTS)+len(CUTS)), "Amostras incompletas")
    for key in ("plane", "dims", "step", "origin", "density"):
        require(maps["helice"][key] == maps["molinete"][key], "Volumes da hélice incompatíveis")
        require(maps["integra"][key] == maps["asa-50cm"][key], "Volumes da asa incompatíveis")
    pairs = {"helice": "molinete", "asa-50cm": "integra"}
    for now, base in pairs.items():
        maps[now]["pair"], maps[base]["pair"] = base, now
    for label, csv_name in re.findall(r"^TABELA (\w+) (diferenca-[\dT-]+\.csv)\s*$", comparison, re.M):
        path = folder / csv_name
        rows = table(path, 97*49, 35)
        matched = 0
        for row in rows:
            available = row["ar_base"] == row["ar_atual"] == "1"
            for prefix, unit in (("vx", "ms"), ("vy", "ms"), ("vz", "ms"), ("v", "ms"), ("q", "pa")):
                delta = row[f"delta_{prefix}_{unit}"]
                if not available:
                    require(delta == "", "Valor dentro da parede")
                else:
                    a = float(row[f"{prefix}_atual_{unit}"])
                    b = float(row[f"{prefix}_base_{unit}"])
                    require(abs(float(delta)-a+b) < 1.e-6*max(1., abs(a-b)), "Diferença fora de tolerância")
            matched += int(available)
        print(f"Comparação {label} | {matched} amostras com ar nos dois casos")
        contents[f"tunel/diferenca-{label}.csv"] = path.read_bytes()
    require(all(f"tunel/diferenca-{key}.csv" in contents for key in ("asa", "asa3d", "helice", "turbojato", "paineis")),
            "Tabelas de comparação incompletas")
    for model in ("painel-integro.obj", "painel-perfurado.obj"):
        contents[f"modelos/{model}"] = (ROOT / "game/art/plane/ensaios" / model).read_bytes()
    balance = bench_measurements(folder, contents)
    if not args.conferir:
        with tempfile.TemporaryDirectory(prefix="sdv-", dir=ROOT / ".cache") as tmp:
            write_release(contents, {"flights": flights, "cuts": {k: maps[k] for k in CUTS}, "bench": balance}, Path(tmp))


if __name__ == "__main__":
    main()
