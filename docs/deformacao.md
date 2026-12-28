# Deformação da cabine, do berço do motor e da empenagem

No PT-SDV, uma colisão fora do centro pode desalojar o motor, comprimir um lado da cabine ou dobrar uma ponta do estabilizador. A malha e as sondas de colisão recebem a mesma forma. O avião continua voando com a linha de tração, os braços e os eixos aerodinâmicos resultantes. Ao romper uma peça, a forma fica congelada no instante da separação.

O [modelo da célula](../game/sim/airframe.gd) acrescenta **65 coordenadas relativas** aos seis graus de liberdade do corpo e aos [41 das asas e do trem](estrutura.md). A rede só começa a se mover após um impulso físico. Danos impostos por cenário, fogo ou falha de sistemas que não informam um impulso continuam afetando a integridade da peça. Os parâmetros abaixo foram estimados para este treinador fictício.

## Referências e alcance

O [manual de células da FAA, capítulo 1](https://www.faa.gov/documentLibrary/media/Advisory_Circular/AC_65-15A.pdf#page=15) explica a função das cavernas, longarinas e reforços de uma fuselagem semimonocoque. O jogo representa os caminhos de carga por dois trilhos longitudinais unidos em sete seções. A forma combina deslocamento, compressão vertical e inclinação entre os lados.

Os [ensaios em escala real da NASA Langley, conclusão na página 41](https://ntrs.nasa.gov/api/citations/20160006503/downloads/20160006503.pdf#page=41) descrevem um pouso duro em superfície rígida e duas capotagens em terra com danos concentrados no conjunto dianteiro e na cauda. Esses resultados orientam a comparação qualitativa. A [análise posterior por elementos finitos](https://ntrs.nasa.gov/citations/20220019355) trata o solo e a fuselagem com muito mais detalhe. A bancada deste projeto verifica a estabilidade da simulação e os sinais das respostas. Ela não reproduz a geometria de cada chapa, o solo granular, a ruptura de cada rebite ou a aceleração de ocupantes.

## Forma e comunicação com o desenho

Cada seção tem um nó esquerdo e um direito, nesta ordem. X cresce para a direita, Y para cima e Z para a cauda. O referencial é o centro de gravidade do avião intacto, em metros. A rigidez longitudinal da tabela é a da conexão com a seção anterior. A rigidez da caverna liga os lados entre si e a do apoio prende os nós centrais ao corpo rígido.

| Z (m) | Meia largura (m) | Massa modal por nó (kg) | Raio modal (m) | Longitudinal (kN/m) | Caverna (kN/m) | Apoio (kN/m) |
|---:|---:|---:|---:|---:|---:|---:|
| −2,228 | 0,400 | 36 | 0,35 | 0 | 139 | 0 |
| −1,112 | 0,520 | 48 | 0,40 | 315 | 177 | 0 |
| −0,100 | 0,570 | 63 | 0,46 | 460 | 229 | 425 |
| 1,350 | 0,500 | 45 | 0,39 | 540 | 190 | 284 |
| 2,940 | 0,295 | 18 | 0,27 | 270 | 106 | 0 |
| 4,450 | 0,180 | 8 | 0,20 | 119 | 66 | 0 |
| 5,980 | 0,130 | 5 | 0,17 | 88 | 52 | 0 |

Cada nó tem três translações e um gradiente vertical adimensional W. A massa conjugada a W é `m r²`. As rigidezes das quatro componentes multiplicam a coluna longitudinal por `(1, 1, 1,55, 0,72 r²)`, a caverna por `(1,35, 1, 0,85, r²)` e o apoio por `(1, 1, 1,35, r²)`. Nas conexões longitudinais, vale o raio da seção posterior. Cada ponta do estabilizador e o topo da deriva têm ainda três translações relativas com 3,6 kg por modo e rigidez de 42 kN/m em X e Y e 56,7 kN/m em Z. As massas modais representam inércias locais, sem aumentar a massa do avião.

Em [Flight](../game/sim/flight.gd), `frame_flex.engine` contém os pares das duas primeiras seções, `frame_flex.fuselage` os pares da segunda à quinta e `frame_flex.tail` os da quinta à sétima. Cada junção compartilha a mesma seção até a ruptura. Na cauda, os índices 6, 7 e 8 são os acréscimos XYZ da ponta esquerda, ponta direita e topo da deriva. Neles W é zero.

Para obter o deslocamento, a função `frame_offset(part, p, old)` interpola os dois lados de cada seção por `clamp(0,5 + 0,5 x / meia_largura, 0, 1)`. Depois interpola em Z entre as seções consecutivas e adiciona `W (y − 0,10)` ao deslocamento vertical. Os modos extras da cauda usam os pesos abaixo, com `sat` limitado ao intervalo de zero a um.

~~~text
continuidade = sat((z − 2,94) / 1,51)
ponta = continuidade × sat((|x| − 0,18) / 1,54)
deriva = continuidade × sat((y − 0,34) / 1,10)
~~~

O primeiro peso mantém a emenda fechada, inclusive onde o cone tem largura maior que a raiz do estabilizador. A hélice acompanha a translação do centro do cubo em `(0, 0, −2,30)`.

## Impulso, dissipação e deformação permanente

Nos [contatos terrestres](../game/sim/contact.gd), o trabalho disponível é `E = j (c − j / (2 mₑ))`. O impulso normal efetivo `j` já considera a separação da peça. A velocidade de fechamento do ponto rígido é `c` e a massa efetiva do avião é `mₑ`. O dano escalar do revestimento preserva seus limiares de choque. Ele não constitui uma segunda fonte de energia mecânica.

Se `G` interpola o deslocamento da pele e `n` é a normal local, o vetor de pesos conjugados é `g = Gᵀ n`. Assim o trabalho virtual do contato iguala o trabalho sobre os modos. A projeção inclui o braço `y − 0,10` para W. Com velocidade modal `v`, a velocidade na normal vale `b = gᵀ v` e a massa inversa local é `a = gᵀ M⁻¹ g`. O impulso modal escalar J obedece a dois limites.

~~~text
0 ≤ J ≤ j
b J + a J² / 2 ≤ min(0,30 E, teto)
~~~

O teto é 4,2 kJ na cauda e 32 kJ nas demais peças. Apenas 15% do impulso e trabalho de uma pá chegam ao cubo. Abaixo de 20 J o contato só pode amortecer movimento local existente. Na [amerissagem](amerissagem.md), a grade preserva suas 16 regiões. As seções do casco seguem os novos centros e apenas a sobrecarga hidrodinâmica nas extremidades alimenta os modos de nariz e cauda.

O [passo implícito](https://www.cs.cmu.edu/~baraff/papers/sig98.pdf) resolve as quatro componentes em paralelo. Para cada conexão, D calcula a diferença de coordenadas ou o deslocamento em relação ao apoio. O vetor p armazena a referência permanente e k, a rigidez diagonal.

~~~text
K = Dᵀ k D
C = 7 M + 0,0016 K
(M + h C + h² K) v' = M v + g J − h Dᵀ k (D u − p)
u' = u + h v'
~~~

Ordenar os nós por seção e lado limita a matriz a duas subdiagonais. A fatoração direta LDLᵀ é reutilizada enquanto o passo h e o conjunto de peças presas permanecerem iguais. Os coeficientes e temporários podem ser reconstruídos após restaurar uma gravação.

Após cada passo, o [retorno à região elástica](https://comet-fenics.readthedocs.io/en/latest/demo/2D_plasticity/vonMises_plasticity.py.html) atua por coordenada. O incremento permanente é o excesso de `D u' − p` além do limite positivo ou negativo. A energia plástica contabilizada soma `k limite |Δp|`. É uma lei idealizada com escoamento independente nos eixos. A rigidez elástica da célula permanece constante até que o dano acumulado libere a peça.

| Elemento | Limites elásticos XYZ (mm) | Limite W |
|---|---|---:|
| Longitudinal | 22, 24, 32 | 0,060 |
| Caverna | 26, 24, 26 | 0,075 |
| Apoio e ponta | 30, 36, 40 | 0,080 para os apoios |

Os batentes limitam XYZ por nó a 0,36, 0,38 e 0,46 m em módulo, W a 0,44 e as dobras extras a 0,48 m por eixo. Após cinco passos com norma de velocidade generalizada inferior a 0,001, a forma adormece. Sem escoamento, retorna exatamente à origem. A rigidez das chapas individuais, a flambagem e o autocontato da malha ficam fora do modelo.

## Resposta aos comandos

O [modelo aerodinâmico](../game/sim/aero.gd) traça a linha do motor entre o centro do painel corta-fogo e o cubo. A força atua na nova direção com o momento do respectivo braço. Na empenagem, a corda deformada entre Z 4,45 e 5,98 m e as novas direções de envergadura e altura definem as normais dos estabilizadores. A inclinação horizontal corrige a incidência em até 0,20 rad. As projeções de envergadura e altura limitam a fração eficaz das forças. A velocidade da deriva inclui a rotação no ponto deslocado. Desse modo, um comando de profundor pode provocar rolagem depois de uma pancada unilateral, mesmo conservando o dano escalar.

## Hipóteses e medições

A [bancada da célula](../game/tests/sim_airframe.gd) executou 354 verificações sem falhas no Godot 4.8 portátil. Valores calculados para a simulação em precisão simples.

| Hipótese | Caso e critério | Medição |
|---|---|---|
| A matriz representa os esforços das conexões | Recompor os impulsos sem usar a fatoração, em quatro configurações de ruptura e três passos. Resíduo menor que 0,0001 | Máximo de 0,00001921 |
| Pele e contato são recíprocos | 144 pontos, diferença de trabalho virtual inferior a 0,000001 | Máximo de 0,000000037 |
| O contato não injeta mais energia que a disponível | 72 impulsos, energia modal somada à plástica dividida pela energia injetada nos modos até 1,0002 após integração | Máximo de 0,649129. O amortecimento e o integrador dissipam o restante |
| A cabine recupera toques leves e acumula golpes fortes | 180 J sem deformação residual, três choques de 68 kJ aumentando o amassamento local em pelo menos 1 cm por golpe | 0, 36, 69 e 100 mm no lado atingido. Ao fim, 10 mm no lado oposto |
| O dano unilateral afeta os comandos | Golpes espelhados de 13,5 kJ nas pontas. Momentos espelhados com erro inferior a 0,01 N·m | 206 mm na ponta atingida contra 8 mm na outra. Variações de guinada de ±102 N·m |
| A peça solta guarda sua forma | Árvore deslocada 33 cm à direita, a 80 nós. Congelamento por 48 passos após soltar | Recuo de 150 mm à direita e 50 mm à esquerda do motor |
| Permanecem os resultados de pouso, voo e água | Executar as suítes existentes sem mudar suas tolerâncias | 100 verificações de voo, 91 de asas e trem, 123 de pista molhada, 298 de água, 64 impactos e as rotas de referência aprovados |

~~~powershell
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/sim_airframe.gd
& ".\game\tests\sim_benchmark.ps1" -Baseline ed64003 -Runs 3
~~~

O [comparador de distribuição](../game/tests/sim_benchmark.gd) usa Windows x86-64 sem renderização, 7.200 passos de 1/120 s por cenário e três rodadas com ordem de execução alternada. O tempo inclui a integração, as sondas e os fragmentos. Exclui reset e cálculo do registro de trajetória. A meta é acréscimo de até 350 µs na mediana do percentil 95 por cenário. As medições dependem da carga local e diferenças negativas isoladas não demonstram ganho.

| Cenário | Referência ed64003 (µs) | Com célula (µs) | Variação (µs) |
|---|---:|---:|---:|
| Cruzeiro em curva | 96 | 114 | +18 |
| Corrida em pista | 155 | 196 | +41 |
| Asa em árvore, 48 passos | 256 | 269 | +13 |
| Primeiro impacto da asa | 425 | 354 | −71 |
| Capotagem | 222 | 417 | +195 |
| Primeiro impacto do motor | 425 | 485 | +60 |
| Impacto do motor, 48 passos | 356 | 510 | +154 |

Em todas as rodadas o registro acumulado de 720 estados de cruzeiro foi 3655031864 nas duas versões. Em pista, o registro dos 720 estados foi 2800413677 em ambas. Também coincidiram os dois cenários de asa. Esse diagnóstico compara posição, orientação, velocidades, comandos, potência e combustível por passo no mesmo executável de distribuição. Após impacto no motor e capotagem, as trajetórias passaram a diferir, como esperado.
