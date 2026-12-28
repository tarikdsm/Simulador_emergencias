# Amerissagem no Lago da Pedra

No PT-SDV, a água pode alcançar primeiro as rodas ou a ponta de uma asa. A força nas rodas tende a baixar o nariz. A asa que toca primeiro pode puxar o avião para esse lado, deformar ou se soltar. O casco recebe sustentação progressiva à medida que entra na água. Quando o avião perde velocidade, a flutuação passa a sustentar o peso.

São efeitos do treinador fictício de **Serra do Vento**. Os comandos, os limites de missão e as medições abaixo servem para testar o jogo. Não descrevem procedimentos de voo, resistência estrutural certificada ou probabilidade de sobrevivência.

## O que mudou na missão 10

O [ensaio com o piloto virtual](../game/tests/diversions.gd) usa o mesmo cenário, os mesmos comandos e a mesma regra de pontuação nas duas versões. O modelo anterior concentrava as forças da água num único ponto, sem atuação das rodas. O atual distribui as forças por **16 regiões**. Nos dois modelos, o primeiro contato da cabine determina a velocidade vertical avaliada e inicia a esteira.

| Medida | Anterior | Atual |
|---|---:|---:|
| Primeira reação da água | 27,450 s | 26,917 s |
| Entrada da cabine | 27,450 s | 27,400 s |
| Descida no toque | 300,75 pés/min | 386,90 pés/min |
| Distância do CG após o toque | 53,51 m | 42,41 m |
| Tempo até o resultado | 36,358 s | 34,500 s |
| Passos de 1/120 s | 4.363 | 4.140 |
| Descida no caso sem arredondamento | 763,51 pés/min | 753,69 pés/min |

O piloto cumpriu a missão nos dois casos com arredondamento. A variante sem arredondamento excedeu o limite de 500 pés/min do jogo e ficou com objetivo pendente. A nova corrida começou com as rodas tocando 0,483 s antes da cabine. A fuselagem acumulou 0,103 de dano numa escala até 1, sem perda de peças.

Na coluna atual, o centro de gravidade passou de Z = −3.463,06 m após o primeiro passo de contato para −3.505,47 m na parada. A distância de 43,30 m impressa em `sim_water.gd` parte do ponto de origem da esteira na superfície. Esse ponto fica atrás do CG quando a traseira da cabine entra primeiro.

## Referências e hipóteses

* A [investigação do NACA com modelo em escala do Northrop C-125](https://ntrs.nasa.gov/citations/20050030016) identificou o efeito de mergulho provocado pelo trem fixo. Usamos o sinal desse momento como referência qualitativa. A geometria e os esforços desse avião são diferentes dos do PT-SDV.
* [Iafrati, Siemann e Benítez Montañés](https://elib.dlr.de/92197/1/iwwwfb29_21.pdf) mediram pressão e forças durante a entrada de uma placa na água sob alta velocidade horizontal e diferentes atitudes. A [pesquisa de Siemann no DLR](https://elib.dlr.de/109791/1/2016_siemann_dissertation_print.pdf#page=24) descreve como pressão, sucção e interação com a estrutura afetam o movimento. O jogo aproxima a pressão em algumas seções, sem resolver o escoamento.
* O [princípio de Arquimedes](https://openstax.org/books/university-physics-volume-1/pages/14-4-archimedes-principle-and-buoyancy) fundamenta o empuxo por deslocamento de água. A parcela quadrática usa a [relação entre coeficiente de arrasto, área e pressão dinâmica](https://www.nasa.gov/aeronautics/aeronautics-stem/bga/drag-coefficient/). Os coeficientes e volumes efetivos são estimativas próprias para o comportamento do jogo.

## Forças por região

[contact.gd](../game/sim/contact.gd) chama [hydrodynamics.gd](../game/sim/hydrodynamics.gd) quando a origem O do avião está sobre água e a menos de 6 m da superfície, com uma margem para a flexão. Cada região também consulta a superfície sob seu próprio centro. Uma asa sobre terra não recebe força hidrodinâmica. A orla usa essa aproximação discreta, com O como condição de entrada. A pressão começa quando a parte inferior da região atravessa o plano da água.

O conjunto tem quatro regiões da cabine, uma no nariz, uma no cone traseiro, uma na empenagem, três rodas e três pontos por semiasa. A deformação de cada perna move seu eixo. Os pontos das asas, em |X| = 2,10, 3,75 e 5,25 m, seguem as [estações flexíveis](estrutura.md) com interpolação de deslocamento e torção. Uma peça destacada deixa de contribuir.

Cada região possui um volume efetivo `V`, um centro local `c` e uma meia-altura projetada `R`. O vetor unitário `n` é a vertical do mundo expressa nos eixos do avião. Para o casco, `R` é a norma do produto componente a componente dos semieixos da seção por `n`. Para a roda, é o raio. Nas asas, uma espessura efetiva aumenta com a inclinação. A altura de O sobre a água é `h`.

~~~text
profundidade = R − h − c · n
fração imersa b = limitar(profundidade / (2R), 0, 1)
braço de aplicação r = c − n R (1 − b)
velocidade local v = velocidade de O no corpo + ω × r
empuxo B = ρ g V b n
~~~

A fração linear equivale a uma coluna de volume efetivo. O braço passa pelo centro da porção submersa. A massa específica adotada é 1.000 kg/m³, com gravidade de 9,80665 m/s². A componente vertical da velocidade é `w = v · n`, positiva para cima. A velocidade tangencial à superfície é `u = v − w n`. O fator `a = min(1, 4b)` faz a resistência crescer progressivamente até imergir um quarto da altura. As forças dinâmicas, antes de limitar o impulso, são

~~~text
F_tangencial = −a (cₜ + ρ A |u| / 2) u
F_vertical = −a (cᵥ + k max(0, −w)) w n
F_pressão = a ρ S gₚ max(0, −v · p)² p / 2
~~~

O vetor `p` é a normal local de uma superfície inclinada da barriga, orientada para dentro do casco. É o vetor normalizado `(0, 1, inclinação)`. A parcela de pressão atua no nariz e nas quatro seções da cabine. O fator `gₚ` usa transição cúbica entre 0 e 1 para `p · n` entre 0 e 0,30. Assim a contribuição tende a zero quando o casco se aproxima da posição de lado ou invertida. A soma dos momentos usa `r × F` para cada força. A rotação modifica a velocidade de cada região e as próprias cargas amortecem o movimento.

| Região, por ponto | V em m³ | A em m² | cₜ em N·s/m | cᵥ em N·s/m | k em kg/m | Inclinação | S em m² |
|---|---:|---:|---:|---:|---:|---:|---:|
| Cabine dianteira, dois pontos | 0,95 | 0,013 | 105 | 2.100 | 500 | 0,09 | 0,075 |
| Cabine traseira, dois pontos | 0,95 | 0,013 | 105 | 2.100 | 500 | 0,01 | 0,075 |
| Nariz | 0,61 | 0,021 | 100 | 1.900 | 650 | 0,25 | 0,25 |
| Cone traseiro | 0,85 | 0,011 | 75 | 1.500 | 400 | 0 | 0 |
| Empenagem | 0,28 | 0,003 | 40 | 650 | 210 | 0 | 0 |
| Roda principal, duas | 0,010 | 0,00115 | 4 | 24 | 13 | 0 | 0 |
| Roda dianteira | 0,010 | 0,00090 | 4 | 24 | 13 | 0 | 0 |
| Asa, seis pontos | 0,065 | 0,012 | 46 | 380 | 240 | 0 | 0 |

As áreas `A` e `S` já incorporam os coeficientes de resistência e pressão. Em particular, a área de arrasto da roda é uma aproximação da força transmitida ao raspar e deslocar água. A simulação mantém a massa da aeronave e não estima a massa de água arrastada junto à estrutura.

## Estabilidade, dano e gravação

O passo fixo é 1/120 s. Para evitar que grandes forças de resistência invertam artificialmente o movimento do corpo, o integrador limita o impulso da soma das resistências. Para resistência resultante `F`, momento `M` em torno do CG instantâneo, velocidade do CG `U`, massa `m` e inércia `I`, define-se

~~~text
P = max(0, −F · U − M · ω)
Q = F · F / m + M · I⁻¹ M
λ = min(1, 0,85 P / (Δt Q))
~~~

Quando `Q` é desprezível usa-se `λ = 1`. A variação de energia cinética do corpo sob o impulso isolado é `−λ Δt P + λ² Δt² Q / 2`, não positiva. O empuxo hidrostático é somado separadamente, pois pode devolver energia ao elevar a aeronave.

As rodas transmitem a reação às pernas. Nas asas, a força dinâmica entrega impulso e trabalho aos nós flexíveis. Cada ponto também acumula avaria de revestimento pela potência dissipada acima de 25 kW, com escala de 18,5 kJ. No nariz e na cauda, a fração do trabalho acima dos limites de força de 25 e 12 kN usa escalas de 29 e 16 kJ, respectivamente. A avaria inicial da cabine continua dependendo da velocidade de descida e da atitude. Todos esses limiares são de jogo.

Somente a primeira imersão de uma das quatro seções da cabine registra o toque de água, corta o motor e fixa os campos da esteira. `ditch_entry` é a média dos centros da cabine ponderada pela imersão e projetada no nível do lago. `ditch_speed` é o vetor velocidade de O no mundo antes de aplicar as forças do passo. `ditch_time` é o tempo do primeiro contato. O objeto de hidrodinâmica recalcula seus temporários a cada passo. A [caixa-preta](../game/play/recorder.gd) inclui os campos de esteira e o [balanço de massa](inercia.md), que separa a origem O do CG instantâneo em caso de ruptura ou entrada de água na asa.

## Como verificar

Com os recursos do projeto já importados, execute na raiz do repositório. A opção `matrix` amplia a faixa de comandos, `stress` amplia os casos aleatórios com semente fixa e `perf` mede o passo completo enquanto o avião está na água. A bancada curta também pode ser executada sem essas opções.

~~~powershell
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/sim_water.gd -- matrix stress perf
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/diversions.gd -- populated
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/recorder_test.gd
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/sim_validation.gd
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/sim_stress.gd
~~~

A [bancada de amerissagem](../game/tests/sim_water.gd) passou em 298 verificações no modo ampliado.

| Hipótese | Caso e critério | Resultado observado |
|---|---|---|
| O trem fixo começa a frear antes da cabine | Avião nivelado a 35 m/s. O arrasto cresce com a imersão e o momento de arfagem deve ser negativo | 570 N a 1,28 m de altura do CG e 2.380 N a 1,16 m. Momento de −2.901 N·m na segunda amostra |
| A água sustenta parte do peso antes do equilíbrio | Sem avanço, o empuxo deve crescer com a imersão. Com avanço, a pressão da barriga aumenta a reação vertical | 4.094 N a 0,40 m e 12.260 N a 0,20 m em repouso. A 0,20 m e 35 m/s, 21.363 N no total |
| A atitude e a rotação afetam a reação | Inclinações de ±10° nos eixos de rolagem e arfagem, depois giro de ±1 rad/s | Momento restaurador nas quatro atitudes e amortecimento nos dois sentidos de giro |
| A asa mais baixa pode atingir a água sozinha | Ensaios espelhados a ±36°, 31 m/s de avanço e 3 m/s de descida | Momento de guinada com sinais opostos de 37,9 kN·m em módulo. Na queda desde 3 m, ruptura no lado baixo a 0,258 s e toque da cabine a 0,533 s |
| A avaria segue a região atingida | Entrada a −19° de arfagem, avanço de 40 m/s e descida de 8 m/s | Acidente com dano de 0,934 no motor e zero na cauda |
| A cabine flutua sem duplicar a esteira | Caso de 64 KIAS, 4 m sobre a água e descida inicial de 450 pés/min, observado por 17 s | Um toque, motor desligado, CG a 0,222 m e velocidade horizontal de 0,015 nó |
| A integração evita crescimento descontrolado de energia | 160 condições iniciais durante 4 s cada. Razão de energia mecânica do corpo abaixo de 1,15, altura acima de −0,8 m e rotação abaixo de 85 rad/s | 157 cabines alcançaram a água no intervalo. Razão máxima 0,9998, mínimo de −0,227 m e máximo de 10,08 rad/s |

Para avaliar a margem do comando no jogo, o piloto virtual iniciou o movimento de cabrar nas alturas de CG de 5 a 9 m, variando de metro em metro. Em cada altura, a bancada usou as intensidades normalizadas 0,40, 0,50, 0,58, 0,66 e 0,75, atualizadas a cada 12 passos. O critério exigiu êxito nas três intensidades centrais em todas as alturas. **Vinte das 25 combinações** cumpriram a missão. As cinco tentativas a 0,40 ultrapassaram o limite de descida. A 0,58, o resultado variou de 375 a 436 pés/min. Essa matriz cobre apenas uma trajetória inicial e as condições programadas da missão.

O teste de desvios com obstáculos passou nas 55 verificações, incluindo a reprodução passo a passo antes e depois da entrada na água. A bateria da caixa-preta passou em 1.591 verificações. A bancada de voo manteve suas 100 verificações e a bateria mista de 64 impactos permaneceu dentro dos limites existentes. Em uma execução do editor Godot 4.8 no Windows sem renderização, 1.886 passos completos após o toque tiveram mediana de 191 µs e percentil 95 de 243 µs. Os tempos dependem da carga da máquina.

## Limites

A superfície física é plana e a água está parada. Ondas visuais, correnteza, cavitação, bolsões de ar, contato com o fundo, inundação da cabine, vazamento de combustível na água e afundamento prolongado ficam fora do modelo. O volume de flutuação permanece disponível enquanto a peça correspondente estiver presa. A aerodinâmica reduzida continua ativa durante a desaceleração. A simulação de dano usa trabalho e forças locais sem resolver o campo de pressões nem o acoplamento completo entre fluido e estrutura. Os testes verificam estabilidade numérica e comportamento no jogo.
