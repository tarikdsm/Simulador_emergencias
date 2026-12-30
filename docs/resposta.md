# Resposta do treinador em voo manual

O objetivo da bancada é detectar mudanças na resposta aos controles e nos modos naturais. O PT-SDV é fictício. Os valores de outro simulador ajudam a identificar diferenças e não constituem dados de ensaio de um avião real.

## Reprodução

Na raiz do projeto, estes comandos produzem um CSV local e identificam os modos. A simulação Godot pode rodar sozinha, sem Python e sem o argumento `csv`. A análise opcional usa Python 3.11, NumPy 2.3.5 e, com `--jsbsim`, JSBSim 1.3.1. Os pacotes ficam no cache e não entram no jogo.

```powershell
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/sim_response.gd -- csv
python -m pip install --target .cache/pythonlibs --only-binary=:all: numpy==2.3.5 jsbsim==1.3.1
$env:PYTHONPATH = "$PWD\.cache\pythonlibs"
python tools/dynamics/modes.py --jsbsim
```

O comando acima mede a [hélice dinâmica](helice.md). O argumento opcional `legacy` depois de `csv` seleciona o antigo modelo de hélice. As tabelas anteriores a 0.3 usam o estado do código na data da medição. Para repetir a versão 88518c7 inteira é necessário usar aquela revisão. O teste configura a hélice antes do reinício da aeronave. Guarde o CSV antes da execução seguinte se quiser comparar os dois.

Os arquivos ficam em `.cache/dynamics/response.csv` e `.cache/dynamics/reference.csv`. Para comparar uma série já salva, use `python tools/dynamics/modes.py caminho/do/arquivo.csv`. O CSV intercala sinais opostos a cada passo. Registra o estado inicial em `tick=0` e os estados ao fim de cada passo de 1/120 s. O campo `command` guarda a variação normalizada aplicada naquele passo. As velocidades estão em m/s, os ângulos em rad, as taxas em rad/s, a altura em m, a rotação em rpm e a tração em N. Os três últimos campos contêm a posição normalizada dos comandos no PT-SDV e a deflexão em rad no JSBSim.

## Hipótese e protocolo

Pequenas perturbações de sinais opostos em torno do mesmo equilíbrio devem revelar uma parcela quase linear, com oscilação rápida e lenta na arfagem e três modos laterais. A bancada testa a hipótese em três pontos de voo nivelado, limpo e sem vento. Não há assistência nem coordenação automática. A altura inicial é 900 m na atmosfera padrão e a massa fica em 1.156,66 kg, com reposição do combustível a cada passo. Os pontos de 65, 85 e 105 KIAS do jogo correspondem a 66, 82,5 e 102 KCAS. A conversão simplificada de CAS para TAS do jogo despreza compressibilidade.

1. Um método de Newton com diferenças finitas equilibra três acelerações e três acelerações angulares. As variáveis são incidência, banco, profundor, aileron, leme e potência. Cada avaliação relaxa as asas por 96 passos com pose fixa. A partida aceita resíduo máximo de 0,00003 em m/s² ou rad/s², conforme o eixo. Após 15 s sem pulso, a deriva admissível é 0,05 nó, 0,1 m e 0,1° de banco.
2. Cada comando recebe um pulso duplo de 0,35 s por sentido, observado por 10 s. A amplitude normalizada é 4% no profundor e 5% no aileron e no leme. Outros dois ensaios usam um único pulso de 2,5% no profundor por 2 s, observado por 96 s, ou 5% no aileron por 0,65 s, observado por 35 s. A taxa positiva inicial no eixo excitado deve ultrapassar 0,2°/s, com pico absoluto inferior a 20°/s e sem estol ou acidente.
3. Em cada par, a resposta é metade da diferença dos estados obtidos com sinais opostos. A convenção de taxas do PT-SDV é `p = −ωz`, `q = ωx`, `r = −ωy`. O JSBSim recebe o mesmo comando normalizado em torno do seu próprio equilíbrio, com sinais do profundor e do leme invertidos. Os cursos mecânicos e os modelos dos atuadores diferem.
4. A referência usa o modelo [c172r da versão instalada](https://github.com/JSBSim-Team/jsbsim/blob/3b25f25e49b42d0489c04ac805674fc1450ca579/aircraft/c172r/c172r.xml) em processo Python separado. O motor do arquivo é o IO360C de 180 hp, a hélice de 75 pol é de passo fixo. A carga nos dois pontos dianteiros foi ajustada para 237 lb por lado, totalizando 2.550 lb. Isso iguala massa total, sem igualar centro de gravidade nem inércias. Usamos equilíbrio completo, combustível congelado e as mesmas KCAS. Não se distribuem arquivos de aeronave ou dados de coeficientes do JSBSim.

## Identificação

Em cada grupo ajustamos por mínimos quadrados `X(t + h) ≈ X(t) A` a partir de estados livres, sem diferenciar o sinal. Cada coluna é escalada por sua norma. Os vetores são `[TAS, α, q, θ]` longitudinal e `[β, p, r, φ]` lateral. O passo de identificação é `h = 3/120 s`, com repetição a 1 e 6 passos para medir a sensibilidade dos polos. Excluímos os primeiros cinco passos após soltar o comando, cortamos os pulsos duplos em 8 s, o longo em 36 s e o de curva em 12 s. Assim limitamos a contaminação de manobras de maior amplitude.

O polo contínuo é `λ = log(autovalor de A) / h`. Para pares conjugados medimos período amortecido `2π/|Im λ|` e razão de amortecimento `ζ = −Re λ/|λ|`. Para polos reais, a constante de tempo é `1/|λ|` e o tempo para dobrar ou cair à metade é `ln(2)/|λ|`. Um polo real positivo indica crescimento.

O ajuste exige posto quatro, condicionamento menor ou igual a 100 e erro relativo por estado de até 10% na norma dos incrementos. Conferimos o período da fugoide pelos cruzamentos ascendentes da diferença de TAS enquanto o banco diferencial fica abaixo de 3° e aceitamos até 5% de diferença. Conferimos a espiral pela inclinação de `log|Δφ|` entre 13 e 30 s, até 6° de banco diferencial, fora da janela do ajuste. A diferença deve ficar abaixo de 0,004/s. São critérios de consistência da identificação. Mudanças na autoridade dos controles, inclusive diferenças para a referência, seguem visíveis no relatório.

## Medidas da versão 88518c7

Cada célula mostra **PT-SDV / JSBSim**. Para uma oscilação, são apresentados o período amortecido em segundos e ζ entre parênteses. Na espiral, + indica tempo de duplicação do banco e − indica tempo para cair à metade.

| KIAS | Fugoide | Curto período | Rolagem holandesa | Rolagem τ, s | Espiral, s |
|---|---|---|---|---|---|
| 65 | 20,51 (0,044) / 18,20 (0,070) | 2,52 (0,592) / 1,64 (0,496) | 2,82 (0,214) / 3,89 (0,213) | 0,153 / 0,289 | +10,72 / +16,39 |
| 85 | 24,68 (0,061) / 22,93 (0,076) | 2,00 (0,578) / 1,37 (0,528) | 2,31 (0,187) / 3,23 (0,186) | 0,122 / 0,226 | +24,75 / +44,57 |
| 105 | 29,86 (0,095) / 28,58 (0,102) | 1,61 (0,572) / 1,14 (0,533) | 1,91 (0,176) / 2,68 (0,164) | 0,099 / 0,179 | +73,26 / −70,23 |

| KIAS | Pico de q ao cabrar, °/s | Pico de p com aileron, °/s | Pico de r com leme, °/s | Pico cruzado de p com leme, °/s |
|---|---|---|---|---|
| 65 | 1,93 / 2,78 | 1,24 / 1,68 | 1,11 / 0,33 | 0,42 / 0,25 |
| 85 | 2,67 / 3,21 | 1,66 / 2,47 | 1,49 / 0,49 | 0,61 / 0,40 |
| 105 | 3,97 / 3,86 | 2,17 / 3,38 | 2,52 / 0,71 | 0,90 / 0,62 |

Em duas execuções com Godot 4.8 Standard no Windows, o CSV do PT-SDV teve SHA-256 `21c2de828a2f9a7ef892026168f80990d812ffb09fce55c802cba15788d8f0a0`. O maior resíduo de equilíbrio foi 0,00000191. O maior erro relativo dos incrementos foi 0,83% no PT-SDV e 2,81% na referência. A maior diferença de polo ao mudar o passo de identificação foi 0,0076/s. Esses números medem o ajuste local. A massa da fuselagem, a posição do centro de gravidade, o modelo de propulsão, os comandos e o tratamento do solo limitam a comparação.

O leme gera cerca de três vezes o pico de guinada do modelo de referência a 85 KIAS, enquanto a resposta de rolagem ao aileron é menor e decai mais depressa. A espiral manual cresce nos três pontos do PT-SDV. A 65 KIAS, após um pulso de profundor de 2 s e sem correção, o banco pode passar de 30° aos 90 s. A resposta tardia já sai da região linear. A assistência de jogo modifica esse comportamento e ficou desligada nestes ensaios.

## Resposta com a hélice dinâmica

O mesmo ensaio com o [novo eixo](helice.md) produziu os resultados abaixo. O período e a razão de amortecimento usam a mesma convenção das tabelas anteriores.

| KIAS | Fugoide | Curto período | Rolagem holandesa | Rolagem τ, s | Espiral, s | Equilíbrio, rpm |
|---|---|---|---|---:|---:|---:|
| 65 | 20,71 (0,056) | 2,53 (0,595) | 2,82 (0,215) | 0,153 | +10,60 | 1.900 |
| 85 | 24,86 (0,076) | 2,00 (0,578) | 2,31 (0,187) | 0,122 | +24,46 | 2.050 |
| 105 | 30,00 (0,110) | 1,61 (0,572) | 1,91 (0,177) | 0,099 | +72,46 | 2.359 |

O novo acoplamento giroscópico aparece no pulso de profundor a 85 KIAS. O pico cruzado de guinada passou de 0,0115°/s a 0,0697°/s, enquanto o JSBSim apresentou 0,0763°/s. O pico principal de arfagem ficou em 2,6748°/s, ante 2,6744°/s. Permanecem as diferenças na autoridade do leme e na espiral manual identificadas antes da mudança.

O maior erro relativo dos incrementos subiu para 6,22% em 65 KIAS. A representação por quatro estados não resolve separadamente o eixo e as oscilações das asas. A rotação reage ao ar sem um pulso próprio de potência, o que limita sua identificação como quinto estado. Os períodos da fugoide por cruzamento direto foram 20,76, 24,92 e 30,00 s. As inclinações da espiral medidas fora da janela de ajuste foram 0,06495, 0,02836 e 0,00973 por segundo.

Em duas execuções, a série da hélice dinâmica teve SHA-256 `8b46c22bd0a297f81c11b9c9abd6b5ca1b2af79fbb1eb073ce491e2c315a6970`. A opção `legacy` reproduziu o CSV da versão 88518c7 byte a byte. A série do JSBSim também se repetiu nas duas execuções locais. A comparação por hash é específica desta ferramenta e plataforma.

## Leme e estabilidade na alfa 0.3.0

**Hipótese.** Diminuir o momento de comando de guinada e rever o efeito diedro reduz o pico excessivo de leme e o crescimento da espiral manual. Repetimos os pares de pulsos sem assistência e os trajetos de pouso e de vento com e sem obstáculos. O critério foi encurtar as diferenças nos três pontos, preservando a resposta no solo e as trajetórias de jogo.

| KIAS | Pico de guinada em °/s, anterior → atual | Referência | Espiral em s, anterior → atual | Referência |
| --- | --- | ---: | --- | ---: |
| 65 | 1,1147 → 0,4873 | 0,33 | +10,596 → +11,630 | +16,39 |
| 85 | 1,4937 → 0,5926 | 0,49 | +24,461 → +28,984 | +44,57 |
| 105 | 2,5221 → 0,9591 | 0,71 | +72,458 → +115,512 | −70,23 |

A espiral positiva indica o tempo para dobrar a amplitude na aproximação linear. Na coluna negativa, é o tempo de redução à metade. A 105 KIAS, o crescimento ficou mais lento e ainda tem sinal oposto ao da referência. O ajuste de leme usa magnitude 0,020. Um efeito diedro mais intenso, de magnitude 0,076, aumentou de 3,49 para 11,68 m o desvio lateral no cenário de granizo e saiu da tolerância da rota. Ficou 0,060. A correção atua no modelo aerodinâmico. Os cursos e a curva dos analógicos ficaram preservados.

Os cruzamentos deram períodos de 20,75, 24,91 e 30,00 s. Sem cache de classes do editor o CSV teve SHA-256 `14575333a8d478c2e4033eecf65dc1d5a43810a44416f3589ebaf07e851bf837`, idêntico à segunda execução local. Veja também a [matriz de manobras e recuperação](manobras.md). Para ampliar a calibração ainda serão necessários dados independentes de dinâmica laterodirecional.

## Referências

As [aulas 6 a 8 de estabilidade e controle do MIT](https://ocw.mit.edu/courses/16-333-aircraft-stability-and-control-fall-2004/pages/lecture-notes/) apresentam a divisão modal. Os trabalhos da NASA sobre [identificação de sistemas aeronáuticos](https://ntrs.nasa.gov/citations/20230001945) e [planejamento de excitações](https://ntrs.nasa.gov/citations/20210018115) orientaram a separação de ensaios e a verificação das respostas. Os pulsos, tolerâncias, janelas e estimador deste projeto são escolhas próprias. A referência numérica usa [JSBSim 1.3.1](https://pypi.org/project/jsbsim/1.3.1/) e a análise usa [mínimos quadrados](https://numpy.org/doc/stable/reference/generated/numpy.linalg.lstsq.html) e [autovalores](https://numpy.org/doc/stable/reference/generated/numpy.linalg.eigvals.html) do NumPy.
