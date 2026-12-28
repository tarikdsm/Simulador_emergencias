# Estrutura, danos e velocidade a 120 Hz

Na CPU de referência, o reaproveitamento dos pesos da estrutura reduziu o p95 de um passo de simulação em **13,35% no capotamento**, **11,65% no choque frontal** e **14,57% na ruptura da asa**. As três quedas apareceram nos 12 pares medidos. A busca nas tabelas de velocidade reduziu o p95 em 3,33% na curva em cruzeiro e em 1,90% com a asa perfurada. A comparação usa o modelo de voo isolado e preserva o passo de 1/120 s.

## Como repetir

Use uma cópia com as revisões no histórico do Git. Execute na raiz com PowerShell no Windows. A primeira linha prepara a engine e os modelos de exportação se ainda faltarem. Para a instalação inicial, prefira o PowerShell 7.

```powershell
.\tools\setup.ps1 -ExportTemplates -NoImport
.\tools\bench-solver.ps1 -Baseline 517fb02 -Candidate ecb2929
.\tools\bench-solver.ps1 -Baseline ecb2929 -Candidate 8673e4d -Pairs 20 -Cycles 6 -Block 12
```

O [script](../tools/bench-solver.ps1) extrai apenas os scripts de `game/sim` de cada revisão. As duas cópias dividem o mesmo processo de distribuição, com caminhos de recurso distintos. Ambas usam os arquivos locais `game/tests/sim_env.gd`, `game/world/obstacles.gd` e `game/bench/samples.gd`, idênticos nessas revisões. Mudanças simultâneas de câmera e interface ficam fora da medição.

- Use `-Candidate WORKTREE` para testar alterações locais e `-EngineDirectory` para indicar outra instalação portátil com os modelos Windows da versão 4.8. O padrão compara `517fb02` com os arquivos locais.
- A saída fica em `.cache/bench-solver/<execução>/`. `run.json` identifica as versões e os parâmetros, `result.json` guarda o relatório de igualdade e cada par, e `summary.csv` contém as medianas. O diretório inclui as cópias dos códigos medidos e o pacote temporário.
- Para verificar só a integração, acrescente `-Pairs 1 -Cycles 1 -Fuzz 3`. Uma única comparação não estabelece ganho de desempenho.

## O que a bancada verifica

**Critério de aceitação.** Exigir igualdade dos bytes serializados dos campos comuns a cada passo. Buscar quedas repetidas do p95 com orçamento de 1 ms por passo. O relógio mede apenas `Flight.step`, incluindo a assistência de voo quando habilitada. Carga, preparação de cenários, comparação, controle físico, gravação, som e renderização ficam fora do cronômetro.

Os [sete percursos](../tools/bench-solver/cases.gd) exercitam curva a 85 KIAS, voo a 82 KIAS após o impacto de um meteorito de 5 kg, aproximação a 68 KIAS com 20° de flapes, aceleração no asfalto, capotamento em terra e dois choques com troncos. Um choque arranca motor e hélice, o outro separa a asa esquerda. O caso de perfuração mede o voo com o furo aberto depois de 2 s de estabilização. O impulso inicial do meteorito ocorre antes do intervalo cronometrado.

O [comparador](../tools/bench-solver/runner.gd) verifica o estado inicial e cada passo. Aos 3.600 passos desses percursos somam-se 96 acidentes reproduzíveis de 150 passos, com diferentes atitudes, ventos, terrenos, obstáculos e falhas. Também compara as conversões nos dois sentidos entre velocidade indicada e calibrada de −1 a 240 kt a cada 0,01 kt em dez deflexões de flape, inclusive 9,999°, 10° e 10,001°.

Os estados incluem voo, contatos, água, aerodinâmica, fuselagem, coeficientes do sistema linear, asas, pernas, danos e eventos. O teste registra campos sem equivalente em `omitted`. Por exemplo, ao cruzar `40175de` com `517fb02`, a versão nova acrescenta `scrape_j` e `at_s` aos registros. Uma diferença nos campos comuns interrompe a comparação antes das medições.

**Amostragem.** Windows x86-64, Core i7-11800H, 32 GB, Godot 4.8 estável oficial (`6b1d9928d`), modelo de distribuição `--headless`. Após aquecer cada percurso uma vez por modelo, a ordem A/B se alterna entre blocos e entre pares. Cada percentil usa o posto arredondado para cima e inclui os passos lentos. As tabelas mostram a mediana de cada percentil entre pares. A coluna Δ p95 é a mediana de `100 × (p95 B / p95 A − 1)` calculada **dentro de cada par**. Empates ficam fora da contagem de vitórias. A resolução de 1 µs e a carga do sistema influenciam diferenças pequenas.

## Contatos e fuselagem · `517fb02` → `ecb2929`

**Hipótese.** Uma sonda da fuselagem ocupa as mesmas coordenadas na malha de repouso ao consultar a pose anterior e a atual. Calcular os pesos uma vez reduz o custo de um impacto sem mudar a sequência de impulsos.

A triagem instrumentada de `40175de` mediu 3.600 passos por caso. No capotamento, os contatos consumiram em média 254 dos 450 µs por passo. A fuselagem ocupou outros 79 µs, dos quais 33 µs no cálculo dos eixos aerodinâmicos. No cruzeiro e com a asa perfurada, a aerodinâmica ocupou 24 de 95 µs e 38 de 123 µs, respectivamente. Esses tempos incluem o custo da instrumentação e servem para localizar trabalho repetido.

A implementação usa `Airframe.Sample` para reaproveitar pesos entre as duas poses. Também prepara os pesos dos pontos fixos de motor e cauda e usa referências locais aos coeficientes da matriz. A deformação continua sendo lida em cada consulta. Sem obstáculo próximo, as sondas exclusivas de roda são dispensadas e a fuselagem deformada usa diretamente o ponto de apoio no solo. As varreduras de obstáculos e o cálculo de atrito continuam ativos nas situações em que se aplicam.

Esta coleta tem 12 pares de 2.880 passos por modelo e percurso, em blocos de 60.

| Percurso | p50 A → B (µs) | p95 A → B (µs) | p99 A → B (µs) | Δ p95 | B mais rápido no p95 |
|---|---:|---:|---:|---:|---:|
| Curva em cruzeiro | 75,0 → 74,5 | 103,0 → 107,0 | 158,5 → 160,5 | +2,88% | 3/12 |
| Asa perfurada | 88,0 → 88,0 | 122,5 → 118,0 | 187,0 → 178,0 | −4,47% | 8/12 |
| Aproximação | 73,0 → 73,0 | 107,0 → 109,0 | 187,0 → 177,5 | +1,92% | 4/12 |
| Corrida de decolagem | 149,5 → 144,0 | 211,5 → 199,5 | 286,0 → 264,5 | −3,27% | 11/12 |
| Capotamento | 293,0 → 249,5 | 487,0 → 426,0 | 612,5 → 550,0 | −13,35% | 12/12 |
| Impacto frontal | 364,0 → 356,5 | 594,5 → 536,5 | 730,0 → 668,5 | −11,65% | 12/12 |
| Ruptura da asa | 130,0 → 125,5 | 322,0 → 275,0 | 404,5 → 358,0 | −14,57% | 12/12 |

O efeito mais consistente aparece nos contatos com deformação. A corrida de decolagem também melhorou em 11 dos 12 pares. O p95 subiu um pouco na curva e na aproximação e caiu em oito pares com a asa perfurada. A mediana do tempo de passo nesses três voos variou até 0,5 µs. Não há ganho geral demonstrado em voo livre.

### Alternativas avaliadas

Em seis pares exploratórios de 1.440 passos por versão, preparar apenas os pontos fixos reduziu o p95 do capotamento em 4,2%. Compartilhar pesos entre as poses, separadamente, reduziu 5,1%. Cada alternativa venceu os seis pares. O filtro isolado das rodas ficou em +0,1%, com três vitórias. Tabelas extras por sonda e por asa aumentavam o código sem vantagem consistente. Esses resultados orientaram a escolha do conjunto e não devem ser somados.

Uma variante pulava o cálculo das pernas em equilíbrio. No acidente 72, passo 148, a componente vertical de velocidade da perna direita mudou entre +0,0 e −0,0. A distância numérica era zero, mas a serialização diferia. Essa variante foi descartada.

Como regressão adicional, a alteração de estrutura aplicada isoladamente sobre `40175de` passou em 21 testes. A bateria incluiu `sim_structure`, `sim_airframe`, `fragment_test`, `perf_fragment_rest`, `plane_validation`, `sim_stress`, `sim_validation`, `sim_meteor`, `sim_hazards`, `sim_propulsion`, `sim_wet`, `sim_water`, `sim_routes`, `recorder_test`, `perf_contacts`, `perf_replay`, `perf_phases`, `perf_meteor`, `perf_hazards`, `meteor_route` e `hazard_routes`.

## Conversões de velocidade · `ecb2929` → `8673e4d`

**Hipótese.** A assistência de voo consulta curvas ordenadas a cada passo. A busca binária pode localizar o mesmo intervalo com menos operações. `bsearch(kt, false)` seleciona o intervalo à direita em pontos exatos. O limite entre 1 e o último índice preserva a extrapolação nas duas pontas.

Em `calibrated`, a busca usa `INDICATED` para todos os flapes. Com flapes recolhidos, a interpolação lê `CLEAN` diretamente e `indicated` também usa busca binária nessa tabela. Quando a deflexão muda a curva, `indicated` conserva a busca original.

Uma triagem de 36 blocos alternados de 2.048 entradas entre 50 e 110 kt mediu a mediana por chamada, em µs.

| Conversão | Original | Duas buscas | Duas buscas e leitura direta |
|---|---:|---:|---:|
| Calibrada, 0° | 1,139 | 0,851 | 0,476 |
| Indicada, 0° | 1,606 | 0,411 | 0,448 |
| Calibrada, 20° | 1,125 | 0,740 | 0,785 |
| Indicada, 20° | 1,641 | 1,641 | 1,822 |

A leitura direta afeta apenas a velocidade calibrada com flapes recolhidos. A dispersão de chamadas com o mesmo caminho de código, como a indicada a 20°, limita a interpretação de diferenças pequenas. A coleta abaixo mede o passo completo em 20 pares de 4.320 passos por modelo e percurso, em blocos de 12.

| Percurso | p50 A → B (µs) | p95 A → B (µs) | p99 A → B (µs) | Δ p95 | B mais rápido no p95 |
|---|---:|---:|---:|---:|---:|
| Curva em cruzeiro | 80,0 → 76,5 | 92,5 → 88,0 | 124,0 → 120,0 | −3,33% | 20/20 |
| Asa perfurada | 90,0 → 87,0 | 107,5 → 105,0 | 150,5 → 149,0 | −1,90% | 18/20 |
| Aproximação | 78,5 → 78,0 | 95,0 → 94,5 | 130,5 → 124,5 | 0,00% | 8/20 |
| Corrida de decolagem | 137,0 → 137,0 | 157,5 → 158,5 | 212,0 → 207,0 | 0,00% | 8/20 |
| Capotamento | 227,0 → 226,0 | 371,0 → 371,5 | 429,5 → 425,0 | −0,13% | 10/20 |
| Impacto frontal | 343,0 → 343,5 | 471,0 → 470,5 | 604,5 → 619,5 | −0,53% | 12/20 |
| Ruptura da asa | 131,5 → 133,0 | 272,5 → 272,5 | 383,0 → 384,5 | −0,36% | 11/20 |

Na curva assistida e com a asa perfurada, o benefício apareceu tanto no p50 quanto no p95. Nos outros percursos, a variação mediana pareada do p95 ficou entre −0,53% e 0%, sem sinal consistente. A carga do processador pode mudar entre as duas sessões. Compare A e B dentro da mesma tabela.

## Preservação da trajetória e limites

Em **cada** comparação, 340 campos comuns, 3.336 eventos e 482.020 conversões passaram na verificação de bytes. Nenhum campo sem equivalente foi registrado. Em 18.000 passos e 103 estados iniciais, a diferença máxima foi zero em posição, velocidade linear e angular, colunas da matriz de orientação, deslocamento e torção nos cinco nós de cada asa. As velocidades indicadas e calibradas também tiveram diferença máxima de 0 kt.

O maior p95 de B entre todos os pares e percursos foi 567 µs na primeira coleta e 558 µs na segunda. Ambos ficaram abaixo de 1 ms por passo. Esse limite se refere ao percentil na bancada. Picos isolados podem ultrapassá-lo. O tempo de quadro em voo com cenário, áudio e gravação requer o [benchmark integrado](desempenho.md).
