# Desempenho e validação da Serra do Vento

O objetivo inicial é manter 60 quadros por segundo a 1920 × 1080 na RTX 3070 Laptop, com margem para a cabine, o relevo e as emergências. Para a versão de distribuição, acompanhe o tempo de quadro no percentil 95 (até 16,67 ms), no percentil 99 (até 25 ms) e a quantidade de pausas acima de 50 ms. A simulação roda a 120 Hz. A meta para cada passo de voo é ficar abaixo de 1 ms no percentil 95.

**Medições preliminares.** Os números das fases abaixo descrevem ensaios de desenvolvimento em versões intermediárias. A bateria completa no pacote Windows com as três qualidades ainda está pendente da integração final dos recursos.

## Como repetir no Windows

Execute a partir da raiz do repositório com o Godot 4.8 padrão em `.engine`. A primeira importação deve terminar antes dos testes.

```powershell
$godot = '.\.engine\Godot_v4.8-stable_win64_console.exe'
& $godot --headless --path game --import
& $godot --headless --path game --script res://tests/perf_samples.gd
& $godot --headless --path game --script res://tests/perf_obstacles.gd
& $godot --headless --path game --script res://tests/perf_contacts.gd
& $godot --headless --path game --script res://tests/perf_replay.gd
& $godot --headless --path game --script res://tests/perf_phases.gd -- --test
```

Os cinco testes retornam código diferente de zero se alguma verificação falhar. O modo sem janela verifica os cálculos, as colisões e a repetibilidade da simulação. Para medir gráficos, o [script de benchmark](../tools/bench.ps1) cria uma janela Vulkan fora da área de trabalho, informa a placa selecionada e salva os arquivos JSON, os logs e o resumo CSV em `.cache/bench/`. Cada repetição abre uma nova instância do processo.

```powershell
.\tools\bench.ps1 -Mode Cells -Warmup 4 -Seconds 5 -Repeat 3
.\tools\bench.ps1 -Mode Terrain -Warmup 4 -Seconds 5 -Repeat 3
.\tools\bench.ps1 -Mode Forest -Warmup 4 -Seconds 5 -Repeat 3
.\tools\bench.ps1 -Mode Forest -NoGroundShade -Warmup 4 -Seconds 5 -Repeat 3
.\tools\bench.ps1 -Mode Forest -FarRoute -Warmup 4 -Seconds 6 -Repeat 3
.\tools\bench.ps1 -Mode Game -Repeat 3
.\tools\bench.ps1 -Mode Meteor -Warmup 2 -Seconds 8 -Quality 1
.\tools\bench.ps1 -Mode Hazards -Warmup 3 -Seconds 32 -Quality 1
```

Para medir a versão distribuída, informe o caminho do executável do jogo em `-Executable`. Também é possível iniciar diretamente o jogo com `-- --benchmark`. O relatório padrão fica em `user://benchmark.json`. Para escolher outro arquivo, acrescente `--bench-output="C:\caminho\ensaio.json"` depois de `--benchmark`. O diretório deve existir.

| Opção do script | Uso |
| --- | --- |
| `-Mode Cells` | Compara cinco tamanhos de células com 65.536 instâncias sintéticas e inverte a ordem nas repetições pares. |
| `-Mode Terrain` | Percorre vale, mata, vista de cima e serra com terreno, água, atmosfera e luz. |
| `-Mode Forest` | Repete o percurso anterior com árvores. Aceita `-NoGroundShade` para isolar o custo da sombra suave. |
| `-FarRoute` | Seleciona o rio, a vista do vale e a encosta nos modos `Forest` e `Terrain`. |
| `-Mode Game` | Mede o jogo integrado nas fases externa, cabine, voo baixo e impacto. |
| `-Mode Meteor` | Compara a aproximação sem meteorito e a perfuração da asa nas vistas externa e interna. Aceita o executável exportado e exige pelo menos 7 s por fase. |
| `-Mode Hazards` | Mede granizo e microexplosão em oito fases, com e sem evento, nas duas câmeras. Aceita o executável exportado. O mínimo de 8 s cobre a entrada na célula. Use 32 s para incluir o vidro atingido e a corrente descendente. |
| `-Mode Trace` | Diagnostica compilações durante o impacto. Executa apenas o voo baixo e o impacto. |
| `-Quality 0`, `1` ou `2` | Altera o detalhe do jogo, do terreno ou da floresta. O padrão é 1. |
| `-Resolution 1920x1080` | Fixa o tamanho da janela. Compare o tamanho registrado e a escala 3D antes de comparar as taxas. |
| `-Warmup 10 -Seconds 12` | Descarta dez segundos iniciais e mede doze segundos por fase. |
| `-GpuIndex 0` | Seleciona uma GPU pelo índice do Godot. Confira o nome registrado no relatório. |

Para testar o impacto do jogo, reserve pelo menos quatro segundos por fase. O JSON inclui contagem, instante inicial em tempo simulado, primeira peça envolvida e gravidade máxima de cada tipo de evento. O modo automatizado preserva as preferências salvas. O script verifica a resolução e a qualidade efetivas. A partir de quatro segundos, ele também exige dano e acidente na fase `impact`.

### Como interpretar os números

O [coletor](../game/bench/benchmark.gd) usa um [relógio monotônico](https://docs.godotengine.org/en/stable/classes/class_time.html#class-time-method-get-ticks-usec) entre quadros, com VSync desligado e sem limite de FPS. O tempo inclui a espera pelo sistema, a troca de fase e a simulação. A taxa média é o número de quadros dividido pelo tempo acumulado. Os percentis usam o valor de posição `ceil(p × n)` na lista ordenada, contando a partir de um. A média de FPS pode esconder travamentos.

Os [tempos de renderização](https://docs.godotengine.org/en/stable/classes/class_renderingserver.html#class-renderingserver-method-viewport-get-measured-render-time-gpu) cobrem a janela principal. O tempo de CPU inclui a preparação do quadro. A GPU pode trabalhar simultaneamente com a CPU. O painel em uma subjanela e outros subsistemas podem acrescentar tempo ao quadro completo. Some apenas amostras do mesmo tipo. Campos vazios indicam uma medição indisponível.

Os [contadores do Godot](https://docs.godotengine.org/en/stable/classes/class_performance.html) incluem primitivas de passes adicionais, como sombras. O pico de memória de vídeo é uma estimativa da engine. A coluna `ProcessMiB` representa o pico de memória física residente do processo observado pelo Windows. A medição fora da tela pode sofrer esperas do compositor e mudanças de frequência do notebook. O teste usa o dispositivo de áudio simulado para não reproduzir som durante as repetições. Uma sessão interativa com a tela, o som e o controle do jogador continua relevante.

Cada fase registra em `slowest_over_33_ms` até oito dos maiores atrasos acima de 33,33 ms, com o instante final no relógio real e no simulado. Os valores mais recentes de CPU e GPU podem corresponder a quadros anteriores. O campo `pipeline_compilations` informa quantas [compilações de pipelines](https://docs.godotengine.org/en/stable/classes/class_performance.html#class-performance-constant-pipeline-compilations-draw) ocorreram na fase, separadas pelo motivo. Verifique `draw` e `surface` ao investigar uma pausa no primeiro uso de um material. Uma coincidência temporal isolada não comprova a causa.

O [diagnóstico do impacto](../game/tests/perf_impact.gd) consulta contadores adicionais a cada quadro e grava os pontos de interesse em `context.trace`. Compare [a mesma trajetória](../game/tests/perf_phases.gd) com `-Mode Trace`, `-Mode Trace -NoEffects` para retirar os efeitos visuais e `-Mode Trace -NoDamageView` para zerar a leitura dos níveis de dano durante a apresentação. As três execuções preservam a simulação, os contatos e as peças soltas. Use `-Mode Game` para divulgar tempos do jogo completo.

## Medições isoladas

Ensaios de 28/12/2026 no i7-11800H com 32 GB de RAM e RTX 3070 Laptop de 8 GB, Godot 4.8 padrão em modo de depuração, Forward+ e Vulkan. A janela mede 1920 × 1080 e a escala 3D é 1. Os testes isolados usam a configuração de suavização do projeto. O jogo aplica seus próprios ajustes gráficos. Cada linha abaixo mostra a mediana de três execuções, com quatro segundos de aquecimento e cinco por fase.

### Células de instâncias

O [teste sintético](../game/tests/perf_multimesh.gd) distribui a mesma malha em 4 × 4 km. Varia somente o agrupamento. A semente é 345129. O teste exclui sombras e troca de detalhe para isolar o descarte pelo campo de visão.

| Lado da célula | Chamadas por quadro, média | CPU de renderização p95 | GPU p95 |
| ---: | ---: | ---: | ---: |
| 64 m | 1.042 | 2,281 ms | 0,734 ms |
| 128 m | 282 | 0,702 ms | 0,741 ms |
| 256 m | 78 | 0,259 ms | 0,768 ms |
| 512 m | 23 | 0,169 ms | 0,822 ms |
| 4.096 m | 1 | 0,155 ms | 1,302 ms |

O grupo único exige desenhar toda a vegetação quando qualquer parte está em quadro. Células de 256 a 512 m equilibram CPU e GPU nesse teste uniforme. As copas próximas reais têm mais triângulos e se beneficiam de grupos menores. As árvores mais distantes usam só dois triângulos por instância, o que permite grupos maiores.

### Terreno e floresta

O [percurso de teste](../game/tests/perf_forest.gd) usou a qualidade 1 e 110 mil posições fixas. As duas medições de GPU cobrem o mesmo trajeto. Os demais tempos incluem a floresta. Os cenários isolam o relevo e a vegetação, sem aeronave, painel ou outros objetos do aeródromo.

| Vista | GPU p95 do terreno | GPU p95 com árvores | CPU de renderização p95 | Quadro p95 | Quadro p99 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Aproximação no vale | 1,25 ms | 1,51 ms | 0,73 ms | 12,15 ms | 13,72 ms |
| Encosta a 24 m do solo | 1,35 ms | 3,65 ms | 1,37 ms | 9,21 ms | 10,84 ms |
| Copas vistas de cima | 1,25 ms | 2,22 ms | 0,99 ms | 11,03 ms | 12,39 ms |
| Serra e lago | 1,34 ms | 1,49 ms | 0,71 ms | 12,41 ms | 14,07 ms |

Nas três repetições com árvores, foram 18.166 quadros sem pausas acima de 50 ms e pico de memória de vídeo próximo de 349 MiB. O tempo de quadro na encosta pôde ficar menor mesmo com custo de GPU maior. Houve esperas periódicas na janela fora da tela. Para avaliar o custo da vegetação, acompanhe os tempos específicos de renderização.

### Continuidade da mata ao longe

**Hipótese.** A filtragem automática suaviza demais os recortes do atlas quando a copa ocupa poucos pixels. A iluminação uniforme e a troca imediata de representação acentuam a mudança de forma e cor durante a aproximação. Uma projeção com relevo, iluminação local, recorte mais nítido e transição gradual pode melhorar a continuidade sem alterar a posição ou o raio de colisão dos troncos.

**Ensaio.** O teste `perf_forest.gd` aceita `-- --test --coverage --out=PASTA` para comparar a floresta e o solo na mesma câmera. A pasta precisa existir. As tomadas do rio e do vale usam a posição inicial e o campo de visão da inspeção do mundo. A tomada fechada das copas usa as qualidades 0 e 2 da floresta sem mudar a qualidade do terreno. Para medir tempos, use `-- --test --benchmark --far-route --quality=1 --bench-warmup=4 --bench-seconds=6` na mesma resolução de 1920 × 1080.

**Critérios.** Ampliar a cobertura aparente no rio e no vale, reduzir o salto de cor entre a copa distante e o modelo 3D e manter o acréscimo de GPU p95 de cada percurso abaixo de 1 ms nas mesmas condições. Conferir a aproximação, a cabine e o solo. A base precisa manter os mesmos 110 mil troncos colidíveis e a mesma sequência de contatos nas provas físicas.

**Resultados.** A comparação manteve o terreno e a iluminação diurna da revisão `6af1313` em uma cópia isolada do projeto. Os tempos mostram a mediana de três execuções de cada versão em Godot 4.8 de depuração, Vulkan, qualidade 1 e janela de 1920 × 1080 fora da área de trabalho. Cada percurso durou seis segundos, após quatro segundos de aquecimento inicial. O teste exclui fazendas, aeronave e painel.

| Percurso | Área de imagem anterior | Área nova | GPU p95 anterior | GPU p95 nova | Quadro p95 novo | Quadro p99 novo |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Rio | 9,02% | 12,82% | 2,27 ms | 2,79 ms | 10,27 ms | 12,53 ms |
| Vista do vale | 6,26% | 9,63% | 1,81 ms | 2,19 ms | 11,42 ms | 13,93 ms |
| Encosta a 24 m do solo | 39,30% | 45,42% | 3,66 ms | 3,73 ms | 10,04 ms | 12,46 ms |

O [comparador de capturas](../tools/forest/review.py) conta pixels em que algum canal de cor muda pelo menos 16 níveis em 255 quando se oculta a floresta. Essa área de imagem inclui os galhos e as sombras. Na vista de cima, passou de 25,69% para 34,25%. Para repetir a análise, use `python tools/forest/review.py CAMINHO_ANTES CAMINHO_DEPOIS` com as duas pastas de capturas.

Na metade superior da tomada fechada, a interseção dividida pela união das áreas detectadas nas duas qualidades subiu de 78,16% para 87,36%. Entre os pixels que ficaram mais verdes que o solo em ambas, a diferença média absoluta, considerando os três canais RGB, caiu de 13,03 para 11,17 níveis. As duas comparações usam quadros fixos e indicam a semelhança entre as representações.

Para medir mudanças abruptas, a opção `-- --test --transition --out=PASTA` mantém a câmera fixa e move apenas o limite de troca entre malha e projeção. São 25 capturas de 960 × 540 com limites de 480 até 672 m, a cada 8 m. O mesmo comparador calcula a variação absoluta média de RGB em blocos de 12 × 12 pixels entre imagens consecutivas. Nas 86.400 comparações, o percentil 99,9 caiu de 13,01 para 2,63 níveis em 255. A maior variação caiu de 25,36 para 6,37. O movimento das folhas continua ativo durante o ensaio.

A primeira versão das novas copas levou 8,60 ms de GPU no p95 da encosta. Ensaios separados com e sem sombras suaves apontaram custo alto nas leituras de profundidade. Ajustamos a área de desenho à projeção da sombra em cada eixo da câmera, reduzimos a sobreposição das malhas das folhas e usamos filtragem trilinear. O percurso da encosta passou de 2,21 para 1,91 milhão de primitivas por quadro. A nova versão registrou 13.437 quadros nos três percursos e três repetições, sem intervalos acima de 50 ms. O pico estimado de memória de vídeo aumentou de 349 para 376 MiB.

### Ensaio preliminar dos materiais durante o impacto

O primeiro teste do executável registrou um quadro de 64,76 ms na fase de impacto. Para investigar, repetimos o voo baixo e a colisão no modo de depuração com qualidade 1, dois segundos de aquecimento e cinco por fase. A tabela mostra as contagens do Godot apenas na fase de impacto, em uma execução por configuração.

| Configuração | Compilações ao desenhar (`draw`) | Compilações de superfície (`surface`) |
| --- | ---: | ---: |
| Material substituído na primeira deformação | 7 | 15 |
| Mesma versão sem efeitos visuais | 6 | 15 |
| Mesma versão sem leitura visual do dano | 1 | 0 |
| Material unificado com efeitos e danos ativos | 1 | 0 |
| Material unificado sem efeitos visuais | 0 | 0 |
| Material unificado sem efeitos e sem leitura visual do dano | 0 | 0 |

O trem de pouso sofreu uma pequena deformação no primeiro toque da grama, a 0,983 s. A asa esquerda atingiu o poste a 3,383 s. Na versão anterior, ambos os eventos exigiam compilações de superfície. O [novo material](../game/aircraft/coating.gdshader) recebe os parâmetros de deformação por peça e mantém a pintura no mesmo shader. Na repetição com tudo ativo, a única compilação durante o desenho acompanhou a poeira do primeiro toque. A colisão preservou o desprendimento das peças. Os 893 quadros da fase ficaram abaixo de 16,67 ms nessa execução. O estado dos caches e a carga do computador variaram entre os ensaios, por isso a tabela compara contagens sem atribuir todo o atraso inicial à compilação.

## Meteorito e tempo de resposta

O primeiro choque revelou uma pausa que o p95 da fase inteira ocultava. Em Q1, o passo com impacto levou 0,32 ms. A atualização da cena terminou 3,14 ms depois do evento e o sinal de desenho chegou após 2.868,75 ms. Na segunda execução, o cache reduziu esse intervalo para 11,47 ms, mas a janela de impacto ainda registrou quatro compilações de desenho e duas de superfície.

A hipótese era que as instâncias temporárias desapareciam durante a abertura, antes da configuração final de MSAA e TAA. O [pré-aquecimento](../game/world/weather_warmup.gd) mantém as superfícies invisíveis até dois desenhos com a cena e câmera principais. A pedra já tem a configuração de sombras correta na preparação. Para isolar o efeito do cache, usamos uma cópia de teste com duas variantes inéditas dos cinco shaders. Mudou apenas a posição em que os vértices colapsam no preparo, sem cobrir pixels. O descarte no primeiro desenho resultou em 255,20 ms e seis compilações de desenho ou superfície no choque externo. Com o descarte posterior, o sinal chegou em 11,65 ms e esses contadores ficaram zerados.

### Cena completa

O [ensaio integrado](../game/bench/meteor_trace.gd) usa a missão Pedra no céu com comandos neutros. Na fase de controle, adia o evento além do fim do ensaio. Cada fase mede três janelas consecutivas de meio segundo de simulação, centrando a janela intermediária no passo 643. O relatório `strike` registra a duração do passo, o intervalo entre o aviso de dano e o fim da atualização, o intervalo até o sinal [frame_post_draw](https://docs.godotengine.org/en/stable/classes/class_renderingserver.html#class-renderingserver-signal-frame-post-draw) e o tempo do quadro seguinte. O sinal do Godot mede a conclusão da etapa de desenho da engine. A latência até a exibição no monitor e a saída física do áudio não entram nessa medida.

Ensaios preliminares na RTX 3070 Laptop, 1920 × 1080, Vulkan, Godot 4.8 em depuração, dois segundos de aquecimento e oito por fase. Cada intervalo até o desenho representa um evento. O p95 e o máximo de quadro cobrem a janela de 0,5 s do impacto.

| Qualidade e câmera | Passo com choque | Evento até desenho | Quadro p95 | Quadro máximo |
| --- | ---: | ---: | ---: | ---: |
| Q0 externa | 0,43 ms | 4,54 ms | 7,02 ms | 11,50 ms |
| Q0 cabine | 0,55 ms | 7,83 ms | 12,45 ms | 20,11 ms |
| Q1 externa | 0,46 ms | 5,27 ms | 8,80 ms | 35,36 ms |
| Q1 cabine | 0,58 ms | 6,33 ms | 13,34 ms | 20,23 ms |
| Q2 externa | 0,60 ms | 11,42 ms | 12,90 ms | 43,09 ms |
| Q2 cabine | 0,46 ms | 9,64 ms | 8,31 ms | 11,86 ms |

As seis janelas registraram zero compilações nos contadores `draw`, `surface` e `specialization`. Em Q1 e Q2 houve cinco compilações de desenho na fase da cabine fora dessa janela. O p95 ficou abaixo de 16,67 ms, com quadros isolados acima desse limite. Na execução direta, use `-- --test --benchmark --bench-meteor`. O teste retorna erro se faltar o choque esperado, se a abertura não atingir o diâmetro previsto ou se a simulação terminar antes das janelas.

O [ensaio de inicialização](inicializacao.md) separa o tempo de chegada ao primeiro menu dos tempos de quadro em voo. Os ensaios de [mudança de centro de massa](inercia.md) e de [junções rompidas](avarias.md) documentam os custos adicionais nos acidentes.

### Passo crítico e caixa-preta

A [reavaliação com o gravador otimizado](otimizacao-caixa-preta.md) traz a comparação da captura de estado em lote, incluindo leitura, restauração e memória para a nova hélice.

O [teste de CPU](../game/tests/perf_meteor.gd) compara o mesmo choque com e sem gravação simultânea de um estado completo. Após a revisão da hélice, atrasar o lançamento em 17 passos mudou a trajetória e o instante da colisão. Agora o teste antecipa só o início da gravação em 17 passos, exige o impacto no passo 643 em ambos os casos e compara os estados byte a byte. O [ensaio do modelo de voo](otimizacao-estrutura.md) mede separadamente o custo das forças e da estrutura.

Os valores abaixo são a referência histórica anterior à nova hélice. São medianas dos p95 de cinco execuções com 128 impactos por condição, após duas repetições de aquecimento. O relógio em microssegundos teve custo médio de leitura abaixo de 0,06 µs. Os valores incluem a gravação do comando. Os passos com captura completa entram apenas na última linha.

| Etapa | Tempo p95 |
| --- | ---: |
| Aproximação intacta | 0,110 ms |
| Lançamento | 0,190 ms |
| Queda | 0,123 ms |
| Perfuração | 0,273 ms |
| Asa perfurada | 0,132 ms |
| Perfuração e captura completa | 0,583 ms |

O maior p95 com captura e choque juntos nessa configuração foi 0,939 ms. A busca antes, durante e depois do impacto teve p95 mediano de 2,62 ms e variação de 0 byte de memória estática ao repetir os ciclos, comparando o mesmo instante. A retomada um passo antes do choque preservou os estados gravados byte a byte.

Em cinco pares de voos sem evento com 182 s de simulação, alternando a ordem da revisão `15a867b` e da versão com meteorito, o patamar da caixa-preta passou de 11,13 para 11,47 MiB. Os valores ficaram estáveis entre 120 e 180 s. O p95 mediano da dinâmica passou de 96 para 76 µs e o das capturas de 459 para 372 µs. As faixas das execuções se sobrepõem e não permitem afirmar ganho de velocidade.

```powershell
& $godot --headless --path game --script res://tests/perf_meteor.gd -- --test --runs=128
& $godot --headless --path game --script res://tests/perf_runtime.gd -- --test
```

## Granizo e microexplosão

A hipótese é que os primeiros danos de granizo possam interromper o desenho mesmo com um bom p95 do voo inteiro. Já a microexplosão mantém a aeronave sob vento variável por muitos segundos. Os testes verificam se o p95 continua abaixo de 1 ms por passo físico e 16,67 ms por quadro, se os danos provocam novas compilações e se a caixa-preta restaura a mesma sequência de eventos.

O [ensaio integrado](../game/bench/hazard_trace.gd) repete a mesma aproximação com comandos neutros e adia o disparo nos controles. Verifica posição, velocidade, rotação e vento antes de cada disparo. O relatório `weather` inclui a entrada na célula, o primeiro impacto e a primeira marca no vidro. Os intervalos até `frame_post_draw` têm o mesmo significado do ensaio do meteorito. As janelas de 0,5 s em `peak` e `control_peak` comparam o instante de maior intensidade de granizo ou maior módulo de vento adicional observado com o mesmo instante no controle. A corrente descendente aparece separadamente em `downdraft`. O campo `active_compilations` conta compilações desde 0,25 s antes do disparo até o fim da fase.

### Cena completa, qualidade 1

Medição preliminar no Godot 4.8 em depuração, Vulkan, RTX 3070 Laptop e 1920 × 1080, antes da troca dos efeitos sonoros por PCM. Foram três segundos de aquecimento seguidos de oito fases de 32 s. Cada valor da coluna de entrada representa um único disparo. As duas últimas colunas mostram as medianas das leituras de GPU disponíveis na janela do pico. A GPU pode devolver a leitura com alguns quadros de atraso.

| Evento e câmera | Quadro p95 na fase | Entrada até desenho | GPU no controle | GPU com evento |
| --- | ---: | ---: | ---: | ---: |
| Granizo, externa | 9,35 ms | 3,21 ms | 3,41 ms | 5,05 ms |
| Granizo, cabine | 6,66 ms | 4,00 ms | 3,81 ms | 5,28 ms |
| Microexplosão, externa | 7,36 ms | 3,60 ms | 3,44 ms | 5,89 ms |
| Microexplosão, cabine | 7,11 ms | 4,32 ms | 4,12 ms | 5,71 ms |

O primeiro impacto do granizo levou 5,30 ms na vista externa e 5,25 ms na cabine até o desenho. A primeira marca no vidro levou 5,03 e 5,37 ms. Os contadores de compilação das duas fases com granizo ficaram zerados durante o evento. A intensidade do granizo atingiu o pico aos 12,19 s. Na microexplosão, o módulo do vento adicional atingiu o máximo aos 22,85 s e a corrente descendente aos 25,48 s. Entre 25,76 e 27,76 s houve duas compilações de desenho e especialização na vista externa e uma na cabine, com quadros abaixo de 18 ms nas duas fases.

O maior p95 de passo físico e gravação entre as oito fases foi 0,813 ms. Três quadros excederam 50 ms. Dois ocorreram no controle de cabine sem granizo e o terceiro aos 0,37 s, antes do disparo. As fases de controle também tiveram compilações durante o trajeto. Uma passagem por cenário não basta para atribuir os picos isolados à meteorologia.

### Passos físicos, busca e memória

O [teste sem renderização](../game/tests/perf_hazards.gd) usa o terreno e os obstáculos reais. Cada fase dura 55 s de simulação, com 6.600 passos a 120 Hz e 220 intervalos entre estados completos. A tabela mostra as medianas dos p95 em cinco execuções no i7-11800H com Godot 4.8 em depuração. O tempo do passo inclui a gravação do comando e as capturas a 4 Hz.

| Evento e câmera | Passo sem evento | Passo com evento | Passo com impacto de granizo | Busca na gravação com evento |
| --- | ---: | ---: | ---: | ---: |
| Granizo, externa | 0,188 ms | 0,209 ms | 0,334 ms | 4,872 ms |
| Granizo, cabine | 0,167 ms | 0,198 ms | 0,308 ms | 4,317 ms |
| Microexplosão, externa | 0,164 ms | 0,240 ms | — | 5,975 ms |
| Microexplosão, cabine | 0,189 ms | 0,271 ms | — | 6,089 ms |

O maior p95 de passo nas 40 fases foi 0,342 ms. O granizo produziu 101 impactos, até dois em um passo, 14 marcas à esquerda, sete à direita e cinco no vidro. O primeiro choque ocorreu aos 5,725 s e a primeira marca no vidro aos 9,925 s. A velocidade descendente máxima da célula foi de 4,32 m/s. As buscas incluíram pontos 29 passos após a última captura completa. Voltar ao voo um passo antes do disparo, avançar com os mesmos comandos e trocar a câmera entre execuções preservou os estados comparados byte a byte.

Reiniciar a gravação na mesma pose após 55 s liberou 4,78 MiB de memória estática nos controles, 4,91 MiB no granizo e 4,89 MiB na microexplosão. Essa diferença mede os estados e marcadores adicionais, com o primeiro estado e o espaço dos comandos ainda alocados. Em uma execução separada de 182 s sem evento, o patamar da gravação passou de 11,47 para 12,03 MiB com os novos campos meteorológicos e permaneceu estável entre 120 e 180 s.

```powershell
& $godot --headless --path game --script res://tests/perf_hazards.gd -- --test
```

## Inicialização, memória e gravação de voo

Estes diagnósticos de 28/12/2026 usam apenas CPU. Para repeti-los, execute na mesma pasta e com a variável `$godot` da primeira seção. A opção `--test` impede gravações de preferências e progresso. Cada execução imprime uma linha JSON com os tempos e os contadores.

```powershell
& $godot --headless --fixed-fps 120 --path game --script res://tests/perf_startup.gd -- --test
& $godot --headless --fixed-fps 120 --path game --script res://tests/perf_startup.gd -- --test --without-tree-index
& $godot --headless --fixed-fps 120 --path game --script res://tests/perf_startup.gd -- --test --compare-index
& $godot --headless --fixed-fps 120 --path game --script res://tests/perf_runtime.gd -- --test
& $godot --headless --fixed-fps 120 --path game --script res://tests/perf_runtime.gd -- --test --sparse-seek
& $godot --headless --path game --script res://tests/recorder_test.gd -- --test
```

### O que ocupa o tempo de abertura

O pacote Windows de teste anterior à mudança do gravador passou cinco vezes por `--headless --audio-driver Dummy --max-fps 120 --quit-after 500 -- --test --smoke`. A mediana da inicialização registrada pelo jogo foi 2,35 s. O processo completo, incluindo a entrada em voo, as verificações e o encerramento, levou 3,01 s de relógio e consumiu cerca de 2,64 s de CPU. O pico mediano de memória física residente foi 551 MiB, com leituras do processo a cada 25 ms. O teste não abre o dispositivo gráfico nem compila os materiais.

**Hipótese.** A montagem dos lotes de árvores e das colisões responde por uma parte importante da abertura. O [teste de inicialização](../game/tests/perf_startup.gd) executa a cena principal em depuração, cronometra `Forest.build` e mede a memória interna pelo Godot. O teste mantém as malhas e as posições ao desativar só a inserção dos troncos. As texturas importadas e os recursos pré-carregados antes de `build` ficam fora dessa diferença.

Antes de otimizar a inserção dos troncos, a mediana da montagem completa em cinco pares alternados foi 1.451 ms e 87,70 MiB. Sem inserir os troncos, foram 946 ms e 66,82 MiB. Carregar as oito malhas prontas ocupou cerca de 8 ms. O [gerador de modelos e texturas](../tools/forest/generate.py) é executado na preparação do projeto. O jogo lê o resultado pronto. Os tempos de CPU variaram entre as baterias, por isso a comparação direta vale dentro de cada série.

A cena pronta contabilizou cerca de 76 mil objetos e 2.763 nós em modo sem vídeo. A floresta acrescentou 68.231 objetos, entre eles 19.195 células de detalhe e 45.482 lotes por espécie. As 110.000 árvores da base e 711 das fazendas ocuparam 1.181 grupos distantes com uma segunda instância por grupo compartilhando os dados das sombras. Esses totais descrevem a estrutura em memória. No percurso Vulkan isolado da seção de continuidade, as médias foram 281 chamadas de desenho no rio, 181 no vale e 623 na encosta, incluindo o terreno.

A partir de 24 m de altura na encosta, o teste fez cem avanços de 22 m e liberou os nós descartados entre avanços. As medianas de cinco séries mostram o custo do método `update_view`. O custo inicial parte de uma vista a 4.000 m e inclui toda a ativação local. A medição exclui as tarefas posteriores do renderizador.

| Qualidade | Lotes próximos iniciais | Ativação inicial | Avanço p95 | Câmera parada, média |
| --- | ---: | ---: | ---: | ---: |
| 0 | 214 | 2,09 ms | 0,242 ms | 0,57 µs |
| 1 | 485 | 3,97 ms | 0,376 ms | 0,43 µs |
| 2 | 882 | 8,81 ms | 0,624 ms | 0,56 µs |

### Inserção dos troncos na grade

**Hipótese e critério.** Das 104.854 células que contêm troncos, 99.286 têm um único tronco. Criar o primeiro registro junto dos limites da célula deve reduzir o tempo de inserção e preservar todos os registros, limites e resultados das consultas. A mudança em [obstacles.gd](../game/world/obstacles.gd) mantém o formato e a precisão da grade e os mesmos métodos de busca.

O modo `--compare-index` captura as 110.711 inserções reais, repete as duas implementações em ordem alternada e confere todos os dados da grade e 6.513 contatos a cada repetição. Cada processo executou nove pares. Nas três execuções, a mediana das medianas de inserção caiu de 198,32 para 150,91 ms. As consultas levaram 37,12 e 37,67 ms por lote. Os contatos coincidiram em todas as execuções e as 7.667 verificações independentes de obstáculos passaram.

Em cinco pares adicionais de montagem completa, a mediana variou de 1.002 ms com `--legacy-allocation` a 1.014 ms com a versão nova, ambas com 87,70 MiB. O ganho demonstrado ficou restrito à inserção isolada. O custo total de abertura ainda inclui organizar as instâncias de detalhe e carregar os demais recursos. Para diminuir a memória, o próximo ensaio pode comparar os 45.482 lotes com blocos contíguos por espécie. Os critérios incluem manter os mesmos troncos e evitar aumento no p95 de ativação durante voo baixo.

### Busca na gravação

**Hipótese e critério.** Salvar quatro estados por segundo deve reduzir pelo menos à metade o p95 da busca no último passo de cada segundo, manter a memória estabilizada abaixo de 16 MiB na rota de teste e reproduzir os mesmos estados. As marcas do gráfico continuam espaçadas de um segundo e a simulação mantém 120 passos por segundo.

O [ensaio de execução](../game/tests/perf_runtime.gd) simula 182 segundos de voo livre a partir de 2.100 m sobre o terreno, com comandos neutros. Usa 32 buscas por posição dentro do segundo e compara estados serializados no trecho final. A tabela mostra a mediana dos p95 de cinco pares alternados, já com os campos de entrada na água. A memória é o aumento medido pelo Godot desde antes de iniciar o gravador, com os vetores de cronometragem já alocados.

| Estados por segundo | Busca no passo 30 | Passo 60 | Passo 119 | Memória aos 120 s | Aos 180 s |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1 | 4,42 ms | 7,36 ms | 13,23 ms | 3,19 MiB | 3,19 MiB |
| 4 | 0,42 ms | 0,31 ms | 3,68 ms | 10,02 MiB | 10,02 MiB |

O [gravador](../game/play/recorder.gd) adotou quatro estados por segundo. O limite de reintegração caiu de 119 para 29 passos por busca. O [teste funcional](../game/tests/recorder_test.gd) também confere o recuo na gravação circular, a retomada 17 passos após a marca mais antiga e a reprodução do novo trecho. Uma aproximação ao rio confere o estado antes da entrada na água, no contato inicial e após a flutuação. As 1.591 verificações passaram na revisão medida.

Na mesma série, o p95 mediano foi 15 µs para ler a entrada de teclado em repouso, 123 µs para o passo de simulação, 4 µs para o registro comum e 525 µs para o registro acompanhado de uma cópia de estado. A leitura de um controle físico e as vibrações dependem do dispositivo real.

O painel externo com valores constantes levou 2 µs no p95 da atualização e dispensou novos desenhos. A emissão de comandos de desenho do painel principal ficou em 338 µs com a ajuda aberta e 263 µs com o mapa. Esses números excluem o desenho interno da carta, o custo gráfico e as partículas, que dependem do teste com vídeo. O [sistema de efeitos](../game/world/effects.gd) inicializa os emissores na preparação da cena com vídeo e atualiza a fumaça e o fogo quando ativos. Os custos de entrada e painel ficaram baixos nesta série. O teste gráfico com a cabine sob chuva é o próximo ponto de verificação dos efeitos.

### Passos físicos e transições com som

O [ensaio de transições](../game/tests/perf_transitions.gd) executa dois passos de 1/120 s antes de chamar a apresentação uma vez com intervalo de 1/60 s. Cronometra a física junto com o gravador, a chamada completa de cada passo com os eventos, a atualização do áudio e a ativação da vegetação. A opção `--silent` conserva os mesmos comandos com o volume do jogo em zero. Use o mesmo dispositivo de áudio simulado nos dois casos.

~~~powershell
& $godot --headless --audio-driver Dummy --fixed-fps 120 --path game --script res://tests/perf_transitions.gd -- --test --quality=1
& $godot --headless --audio-driver Dummy --fixed-fps 120 --path game --script res://tests/perf_transitions.gd -- --test --quality=1 --silent
~~~

**Hipótese e critério.** O início de um som e a criação de grupos de árvores próximos podem concentrar trabalho nos primeiros passos de uma cena. A meta é manter o p95 do passo de física e gravação abaixo de 1 ms e obter o mesmo estado de voo com o áudio ligado e desligado. A sequência inclui partida no pátio à noite, corrida na grama, voo externo, cabine em tempestade, incêndio, colisão com poste e amerissagem assistida no lago.

Os 35 pares de assinaturas coincidiram nas cinco execuções de cada configuração em 28/12/2026. A tabela mostra a mediana dos p95 com áudio ativo no i7-11800H, Godot 4.8 em depuração, qualidade 1. As duas últimas colunas incluem dois passos e a apresentação. A primeira chamada após o início de cada situação aparece separada pela mediana das cinco amostras.

| Situação | Física e gravação | Passo com eventos | Dois passos e apresentação | Primeira chamada |
| --- | ---: | ---: | ---: | ---: |
| Pátio à noite | 0,163 ms | 0,165 ms | 0,598 ms | 2,224 ms |
| Corrida na grama | 0,201 ms | 0,204 ms | 0,607 ms | 3,717 ms |
| Voo externo | 0,083 ms | 0,086 ms | 0,451 ms | 2,085 ms |
| Cabine em tempestade | 0,086 ms | 0,088 ms | 0,436 ms | 2,659 ms |
| Incêndio | 0,087 ms | 0,089 ms | 0,455 ms | 1,395 ms |
| Colisão com poste | 0,235 ms | 0,241 ms | 0,648 ms | 1,540 ms |
| Lago | 0,189 ms | 0,191 ms | 0,512 ms | 2,810 ms |

No lago, a física e a gravação chegaram a 0,213 ms no p95 após o toque da cabine. O estado de entrada na água foi restaurado ao fechar a revisão e o som do toque foi acionado uma vez. Ao buscar o último passo de cada intervalo de 250 ms, o p95 da busca com reposicionamento do avião foi 5,35 ms no lago e 7,00 ms no impacto.

No uso regular, o p95 da atualização do áudio ficou entre 9 e 12 µs. A mediana dos maiores tempos acumulados em `sound.hit` por passo foi 0,987 ms na colisão e 0,475 ms no lago. Com volume zero, os mesmos eventos ocuparam 0,005 e 0,003 ms. A primeira apresentação na pista de grama gastou 3,019 ms ativando os setores de árvores próximos.

Essas medições cobrem as chamadas no fluxo principal da CPU. O modo de teste não reproduz som no dispositivo físico, não mede o atraso de saída e exclui trabalho da GPU, partículas, relva e luzes que exigem uma janela gráfica. A duração de um quadro da versão Windows deve ser verificada separadamente.

### Áudio do meteorito e do granizo

O som do meteorito inicia duas pancadas e dois ruídos contínuos no mesmo quadro. O granizo aciona repetidamente os sons de choque. A hipótese era que abrir os fluxos de áudio comprimido nesses momentos aumentava o tempo de apresentação. O critério foi reduzir esse custo em cada ordem de execução, preservando a sequência de chamadas, o estado de voo e os três sons em repetição.

O modo `--events` do [ensaio de transições](../game/tests/perf_transitions.gd) percorre as três missões na cabine, com dois passos físicos para cada apresentação. O campo `mix_us` soma as chamadas de atualização do som geral, da asa e da célula. O campo `event_mix_us` seleciona o quadro da perfuração, do primeiro impacto de gelo ou da primeira corrente descendente acima de 0,1 m/s em módulo.

```powershell
& $godot --headless --audio-driver Dummy --fixed-fps 120 --path game --script res://tests/perf_transitions.gd -- --test --quality=1 --events
& $godot --headless --audio-driver Dummy --fixed-fps 120 --path game --script res://tests/perf_transitions.gd -- --test --quality=1 --events --silent
```

Uma bancada isolada comparou os oito recursos de [wing_sound.gd](../game/audio/wing_sound.gd). Testou os Ogg existentes e duas importações dos WAV originais mono a 48 kHz, com [compressão QOA ou PCM sem compressão](https://docs.godotengine.org/en/stable/classes/class_resourceimporterwav.html). Depois do aquecimento, o teste percorreu as seis ordens possíveis entre os três formatos. A tabela mostra as medianas das seis passagens em cada formato. O p95 considera o áudio em todos os quadros de 21 s de granizo.

| Formato | Áudio na perfuração | Áudio no primeiro gelo | Áudio p95 no granizo | Recursos importados | Memória após carregar |
| --- | ---: | ---: | ---: | ---: | ---: |
| Ogg Vorbis | 2,689 ms | 0,699 ms | 0,668 ms | 318 KiB | 432 KiB |
| WAV com QOA | 0,199 ms | 0,077 ms | 0,071 ms | 441 KiB | 448 KiB |
| WAV com PCM de 16 bits | 0,066 ms | 0,042 ms | 0,038 ms | 2.165 KiB | 2.172 KiB |

A duração dos dois passos e da apresentação no choque do meteorito caiu de 3,273 para 0,641 ms com PCM. Trocar só os cinco efeitos breves por PCM manteve o áudio da perfuração em 1,495 ms. Os dois ruídos contínuos da asa também começam nesse quadro. A memória estática foi medida em 18 processos separados, seis por formato, depois de criar os reprodutores. Carregar os oito sons em PCM acrescentou 1,70 MiB em relação aos Ogg. Com os oito reprodutores iniciados, a diferença ficou em 1,68 MiB.

O jogo adotou PCM de 16 bits nos oito WAV, usando as gravações originais preparadas para o projeto com [Sound da OpenAI](../game/art/NOTICE.txt). A importação usa `compress/mode=0`. Os arquivos `buffet`, `edge` e `hail` repetem o som do início ao fim com `edit/loop_mode=2`. Os outros cinco tocam uma vez. O ensaio confere formato, canais, frequência e repetição dos recursos importados.

As assinaturas de voo e as contagens de sons coincidiram em todos os trios. O meteorito disparou uma passagem e dois sons de impacto. O granizo disparou 87 sons na estrutura e sete no vidro. A apresentação pode reunir impactos do mesmo quadro em um som. O teste mede o custo das chamadas na CPU, sem latência do dispositivo de áudio.

### Saltos longos na revisão de voo

**Hipótese e critério.** Alternar a câmera entre duas regiões distantes descarta e recria centenas de grupos de árvores. Reaproveitar os setores visitados recentemente deve reduzir o p95 dos saltos sem mudar a seleção de árvores, o estado do voo ou os contatos. O armazenamento precisa ter limite e ser liberado ao sair da revisão, mesmo com a câmera parada.

O modo `--large-seeks` do [ensaio de transições](../game/tests/perf_transitions.gd) grava dois minutos de voo a partir da encosta e visita 40 instantes, primeiro em ordem cronológica e depois alternando entre os mesmos dois trechos. O deslocamento mediano entre posições alternadas é de 3,13 km. Cada busca parte do estado salvo 29 passos antes do alvo. Repita os dois comandos com os mesmos valores de qualidade.

~~~powershell
& $godot --headless --audio-driver Dummy --fixed-fps 120 --path game --script res://tests/perf_transitions.gd -- --test --large-seeks --quality=2 --no-review-cache
& $godot --headless --audio-driver Dummy --fixed-fps 120 --path game --script res://tests/perf_transitions.gd -- --test --large-seeks --quality=2
& $godot --headless --audio-driver Dummy --fixed-fps 120 --path game --script res://tests/perf_forest_cache.gd -- --test
~~~

O protótipo examinava separadamente quais setores poderiam voltar à cena. A versão integrada à [floresta](../game/world/forest.gd) usa a seleção de setores que já ocorre na mudança de câmera. Durante a revisão, deslocamentos de pelo menos 256 m entre atualizações da floresta permitem esconder e reaproveitar grupos. A configuração baixa ficou sem reserva, pois o protótipo não mostrou ganho consistente no ciclo completo. A média guarda até 164 grupos de detalhe e a alta até 308. Cada grupo corresponde a uma célula e um nível de detalhe, com até quatro espécies. Os mais antigos saem primeiro. Ao retornar ao voo, a limpeza retira até oito grupos por chamada, em até 39 atualizações.

Os tempos abaixo mostram a mediana dos p95 de três pares por qualidade no percurso alternado. O ciclo começa na busca e termina na iteração seguinte do Godot. Inclui a apresentação e a liberação adiada de nós. A memória adicional é a diferença entre picos de memória interna amostrados durante os saltos. O ensaio sem vídeo não cobre a memória da GPU.

| Qualidade | Floresta sem reserva | Floresta com reserva | Ciclo sem reserva | Ciclo com reserva | Memória adicional |
| --- | ---: | ---: | ---: | ---: | ---: |
| Média | 4,49 ms | 0,91 ms | 10,88 ms | 5,86 ms | 1,68 MiB |
| Alta | 8,02 ms | 2,02 ms | 16,25 ms | 7,74 ms | 2,95 MiB |

As assinaturas dos grupos visíveis coincidiram nos nove pares. Na sequência cronológica, a variação foi maior que o ganho em alguns casos. Na qualidade alta, por exemplo, o p95 mediano do ciclo em ordem passou de 5,96 para 7,89 ms. Essa medição inclui o custo de recuperar o estado da aeronave e o tempo de espera do processo. A melhoria observada se concentra nas idas e voltas entre regiões distantes.

O [teste de integridade](../game/tests/perf_forest_cache.gd) compara, por 618 quadros, uma segunda floresta sem reaproveitamento com a mesma câmera e qualidade. Confere chaves, visibilidade, espécies, contagens de instâncias, limites das malhas, nós duplicados e liberação ao retomar o voo. Em cinco repetições adicionais com o método anterior da revisão `a5aa5c0` como referência, o p95 mediano da atualização normal a cada 22 m ficou em 0,74 e 0,57 ms, respectivamente. Em 191 trocas de qualidade por execução durante o voo, ficou em 4,80 e 4,74 ms. As diferenças entre essas séries estão sujeitas à variação de carga da CPU. Nenhum grupo foi reservado durante voo normal ou mudança de qualidade fora da revisão.

## Como o cenário evita trabalho desnecessário

A [floresta](../game/world/forest.gd) registra cada tronco no índice físico e distribui a geometria em dois conjuntos de células. Uma [MultiMesh](https://docs.godotengine.org/en/stable/tutorials/performance/using_multimesh.html) é descartada por inteiro quando o grupo sai do campo de visão. Células menores dão mais precisão ao descarte, com o custo de enviar mais comandos de desenho.

| Qualidade | Galhos detalhados | Copas 3D simplificadas | Última faixa visível |
| --- | ---: | ---: | ---: |
| 0 | 78 m | 370 m | 4,3 km |
| 1 | 145 m | 650 m | 6,8 km |
| 2 | 215 m | 920 m | 9,8 km |

As transições variam em até 14% de árvore para árvore. As células de 128 m próximas à câmera mantêm as malhas de galhos de cada espécie. As células distantes de 768 m usam um atlas de cor e outro de normais com oito direções e seis elevações por espécie. O shader interpola as quatro vistas vizinhas e orienta as normais para receber a luz da cena. Nos últimos 24% do alcance de cada malha 3D, as duas representações compartilham um padrão de recorte por pixel que substitui uma pela outra gradativamente. Os alcances nominais permanecem iguais. Veja a [comparação da paisagem](paisagem.md) para os resultados com as novas copas e sombras.

A malha intermediária projeta as sombras dinâmicas. Uma camada independente usa a [profundidade da cena](https://docs.godotengine.org/en/stable/tutorials/shaders/advanced_postprocessing.html) para escurecer o solo sob as árvores até 3,6 km em Q0 e 4,3 km em Q1 e Q2. O deslocamento da sombra acompanha a direção do sol e sua intensidade diminui em tempo encoberto. O passe é desenhado antes da névoa para que a sombra receba a mesma atenuação atmosférica do terreno.

O [gerador de árvores](../tools/forest/generate.py) cria a geometria, as folhas, as cascas e as projeções de araucária, eucalipto, canela e angico. São modelos artísticos procedurais. Os arquivos prontos em `game/art/forest/` bastam para jogar. Para gerá-los novamente, use as dependências de `tools/requirements.txt`, execute `python tools/forest/generate.py` e repita a importação. Inclua os arquivos `*.bin` na exportação do Godot.

### Cintilação, recorte e nitidez dos instrumentos

A hipótese era que o filtro de textura estreito e o recorte binário das folhas causavam flashes nas encostas. Aumentar o [MSAA](https://docs.godotengine.org/en/stable/tutorials/3d/3d_antialiasing.html) melhora as bordas geométricas, mas tem pouco efeito sobre esse tipo de recorte. Em Q1 e Q2 o atlas agora usa uma amostra mais larga dos níveis de textura e um limiar de opacidade menor. A cor segue a da árvore 3D durante a transição. A variação de matiz e a redução de brilho crescem gradualmente até 1.750 m. A sombra de contato mais larga tolera declives maiores. Q0 conserva os parâmetros anteriores, a escala de 80% e o FXAA.

O [ensaio de suavização](../game/tests/perf_aa.gd) usa uma câmera repetível a 60 Hz e dois passos físicos por quadro de voo. Em cada vista, excluímos 48 quadros de aquecimento, medimos 72 e só então capturamos 12 quadros em escala de cinza de 8 bits. Por pixel, a medida de oscilação é o módulo de `L[t] − 2 L[t−1] + L[t−2]`. Menor valor indica menos variação rápida, incluindo a causada pelo próprio movimento. A comparação vale para a mesma área e trajetória. Para detectar perda de nitidez, o ensaio também mede a diferença absoluta média entre pixels horizontalmente vizinhos nos mostradores da cabine.

Resultados preliminares de 28/12/2026 em Q1, 1920 × 1080, Vulkan e RTX 3070 Laptop. A meta era reduzir a oscilação na colina acima da asa no menu sem diminuir o contraste dos instrumentos. O teste inicial usa a mesma versão do terreno em todas as linhas.

| Configuração inicial | Oscilação média no menu | p99 | Gradiente nos mostradores | GPU mediana no menu |
| --- | ---: | ---: | ---: | ---: |
| MSAA 2× | 2,86 | 36 | 8,58 | 2,46 ms |
| MSAA 4× | 2,84 | 36 | 8,46 | 2,71 ms |
| MSAA 2× e SMAA | 2,54 | 24 | 7,93 | 2,69 ms |
| MSAA 2× e FXAA | 2,83 | 23 | 7,74 | 2,69 ms |
| TAA | 0,94 | 5 | 7,99 | 2,53 ms |
| MSAA 2× e TAA | 0,94 | 5 | 7,94 | 3,16 ms |
| MSAA 2× e folhagem revisada | 2,33 | 26 | 8,58 | 2,36 ms |

Uma experiência com cobertura por amostra nos dois materiais de folha reduziu a média para 2,58 e elevou a mediana de GPU sobre a mata de 4,21 para 5,30 ms. A técnica foi descartada. A folhagem revisada sozinha reduziu a oscilação na encosta da mata de 1,85 para 1,42, com medianas de GPU de 4,21 e 3,95 ms. Os instrumentos se mantiveram em 8,58.

Após a revisão do relevo, repetimos o menu e o voo externo com a folhagem nova. Em Q1, acrescentar TAA ao MSAA 2× levou a oscilação do menu de 2,26 para 0,82 e o p99 de 27 para 4. A mediana de GPU foi de 2,55 para 2,81 ms no menu e de 2,41 para 2,96 ms em voo externo. Em uma órbita de 96°/s, o TAA suavizou as letras da fuselagem. Não se observou imagem dupla persistente da hélice. Combinar os dois filtros preservou melhor os contornos das asas e das rodas.

Por isso, o jogo usa TAA no menu e na vista externa de Q1 e Q2, mantendo o MSAA de cada qualidade. Na cabine, desliga o TAA para preservar os mostradores. O teste sem renderização confere a alternância entre vistas e qualidades. As medidas de GPU acima comparam filtros em trajetórias curtas, sujeitas a variações de frequência da placa. O orçamento de quadro completo é avaliado separadamente no executável.

Para repetir, escolha uma pasta por variante e mantenha o passo fixo. O modo `game` segue o jogo. O modo `native` usa o MSAA da qualidade sem TAA. Outras opções são `taa`, `taa2` para combinar TAA com o MSAA da qualidade, `msaa4`, `fxaa` e `smaa`. As rotas opcionais `--routes=orbit,ground` geram capturas de inspeção sem métrica agregada.

```powershell
$dir = (New-Item -Force -ItemType Directory .cache\bench\aa\game).FullName
& $godot --headless --path game --script res://tests/perf_aa.gd -- --test --check-policy
& $godot --windowed --position 12000,12000 --resolution 1920x1080 --disable-vsync --fixed-fps 60 --audio-driver Dummy --path game --script res://tests/perf_aa.gd -- --test --quality=1 --aa=game --shots=12 "--out=$dir"
& $godot --headless --path game --script res://tests/perf_aa.gd -- --test "--analyze=$dir"
```

## Contato, danos e repetição

O [índice de obstáculos](../game/world/obstacles.gd) usa células horizontais de 12 m e limites de altura. Uma primeira consulta envolve o avião inteiro, incluindo o deslocamento causado pela rotação. Se houver algum candidato, cada sonda testa o segmento do passo com seu próprio raio. O tronco é uma cápsula vertical com pontas arredondadas. As casas usam caixas giradas em torno do eixo vertical. A distância às quinas é calculada para evitar impactos falsos no canto da caixa expandida. A folhagem é visual. O solo e a água têm tratamento próprio.

O resultado contém `t` entre zero e um, `position` na superfície do obstáculo, `normal` externa e `kind`. Entre dois contatos no mesmo passo vale o primeiro. Uma sobreposição inicial retorna `t = 0`. O teste de área conservador não produz um evento de dano por si só.

### Custo da consulta de obstáculos

No percurso sobre a mata, o teste percorreu as 29 sondas em 2 mil posições por altitude. As duas estratégias encontraram exatamente os mesmos pares de posição e sonda. Os números abaixo correspondem a uma execução sem renderização em modo de depuração.

| Altura sobre o terreno | Posições descartadas de início | Contatos | Média por posição sem filtro | Média por posição com filtro |
| ---: | ---: | ---: | ---: | ---: |
| 90 m | 2.000 | 0 | 47,29 µs | 1,84 µs |
| 23 m | 1.560 | 0 | 47,91 µs | 12,20 µs |
| 7 m | 605 | 210 | 50,44 µs | 37,28 µs |

Junto às copas, a primeira consulta frequentemente precisa das 29 verificações seguintes. A 7 m, o p95 passou de 68 para 64 µs. Os sete tamanhos de célula na cena sintética produziram 1.204 acertos cada. Todos os 110 mil pontos da base tinham colisão de tronco na metade da altura. O teste isolado exclui as árvores adicionais das fazendas.

### Cobertura dos testes

* [Amostras](../game/tests/perf_samples.gd) valida média, percentis, contagem de pausas e ausência de FPS em execução sem renderização.
* [Obstáculos](../game/tests/perf_obstacles.gd) compara 2.400 trajetórias com uma referência numérica independente e repete 30 mil consultas sobre 20 mil objetos com sete tamanhos de célula. Inclui contato tangencial, quinas, passagem pelo limite de célula, segmento parado e dois obstáculos alinhados.
* [Contato do avião](../game/tests/perf_contacts.gd) verifica todos os 110 mil troncos da base, repete as sondas do modelo em 2 mil posições por altitude sobre a mata e exige a mesma sequência de contatos com e sem o descarte inicial.
* [Repetição](../game/tests/perf_replay.gd) agrupa os passos de física como em quadros a 30, 60 e 144 Hz, alterna a cabine e a câmera externa e varia os três níveis de qualidade. Compara a cada passo posição, velocidade, orientação, rotação, combustível, flexão, danos, partes soltas e eventos. A colisão de teste usa um tronco inserido apenas durante a verificação.
* [Fases integradas](../game/tests/perf_phases.gd) carrega a cena principal e executa os quatro percursos por 12 s simulados. O voo baixo deve permanecer livre de acidentes. A fase de impacto precisa gerar um acidente, registrar uma colisão da asa esquerda com um poste e desprender a asa.
