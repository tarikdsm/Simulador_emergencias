# Desempenho do teste de vento

A balança opera a 120 Hz. Cada passo dispõe de 8,33 ms para todo o trabalho de física. A meta local é ficar abaixo de 1 ms no p95 da balança, inclusive com rajadas. O ensaio com imagem mira 16,67 ms no p95 do quadro em 1.600 × 900 e qualidade 1 nesta máquina. Os tempos dependem do equipamento. Os testes automáticos verificam também os resultados físicos e a atualização das linhas, sem exigir uma GPU específica.

As gravações atuais usam `pt-sdv/5` e as condições do túnel usam `bancada/1-pt-sdv/5`. A seção de estabilidade ao fim deste relatório usa esses dois formatos. As medições anteriores identificadas com `pt-sdv/4` documentam o desempenho daquela etapa. O jogo atual exige o modelo de física correspondente ao pacote.

## Como repetir

Na raiz do repositório, com o projeto já importado e o editor portátil instalado, execute os comandos a seguir separadamente. Feche janelas do jogo que estejam renderizando o mesmo cenário.

```powershell
.\tools\bench-tunnel.ps1 -Headless -Repeat 3
.\tools\bench-tunnel.ps1 -Resolution 1600x900 -Quality 1 -Repeat 3
```

O script grava um JSON e os logs de cada execução, além de `summary.csv`, em uma nova pasta de `.cache/bench`. Use `-OutputDirectory` para mudar a pasta-base. A opção `--test` do jogo impede a gravação do perfil. A versão rápida sem janela pode ser executada sem o relatório CSV.

```powershell
& .\.engine\Godot_v4.8-stable_win64_console.exe --headless --path game --script res://tests/perf_tunnel.gd -- --test
```

A linha `AUDIT_TUNNEL` contém o JSON. Confira `failures` igual a zero, `physics_hz` igual a 120 e `rendered` compatível com o modo escolhido. Os percentis usam o posto mais próximo, mantendo os quadros lentos. Ao combinar execuções, use a mediana de cada percentil e registre também o pior quadro. O teste gráfico pode ser repetido com `-Repeat 5` para conferir variações maiores entre as execuções.

## Hipóteses e critérios

| Hipótese | Caso repetível | Medida de sucesso |
| --- | --- | --- |
| O cálculo das linhas pode correr em paralelo com a balança | Amostrar o campo, mudar a direção antes de gerar os caminhos e comparar com a construção síncrona original | Traçados iguais, estado da balança inalterado e custo da cópia abaixo de 8,33 ms |
| Dividir os caminhos entre três tarefas reduz a espera por uma nova imagem do fluxo | Variar os quatro comandos aerodinâmicos, o diâmetro da hélice e a inclinação e a área de dois bocais. Usar as duas densidades, a pele do PT-SDV e a canópia | Mesma ordem, pontos, velocidade e buffers. Terminar inclusive com apenas um trabalhador e manter a balança abaixo de 1 ms no p95 |
| Um novo ângulo exige reprojeção da malha, mas uma rajada de mesma direção pode reutilizá-la | Comparar os passos a direção fixa com variações de azimute no paraquedas e em `visitante.glb` | O custo de reprojetar não aparece em cada passo da rajada |
| Remover alocações temporárias por ponto reduz o tempo de preparar as faixas de fluxo | Gerar os mesmos vértices, tangentes, cores, coordenadas UV e índices para os seis perfis do PT-SDV nas duas densidades | Igualdade de todos os arrays e redução do tempo mediano em pares alternados |
| Descartar partes de painéis já encobertas evita varrer toda a grade em modelos com muitas superfícies sobrepostas | Projetar 16, 64 e 256 placas de 1 m² em 8 ângulos em torno de três eixos | Reduzir o custo de mudar a direção do vento, reproduzindo a área projetada, a força e o momento |
| Percorrer todos os triângulos em uma chamada e reutilizar a posição de cada célula reduz o custo de reprojeção | Repetir 72 direções na canópia, no Visitante e no piloto, depois verificar superfícies abertas, sobrepostas, perfuradas e em várias escalas | Preservar os valores em todas as células, área, forças, momentos e pontos de aplicação. Reduzir a mediana pareada nos três modelos |
| Mover a câmera dispensa recalcular o campo | Órbita de uma volta com avião íntegro e com abertura de 50 cm. Depois variar a origem do vento | Nenhuma reconstrução em regime permanente, novas linhas durante a mudança de vento e dois passos físicos por imagem na bancada a 60 Hz |
| Deslocar a sonda é uma operação de leitura | Varrer 40 cm no interior de uma abertura de 50 cm | Obter as 49 velocidades do perfil e a pressão dinâmica no centro sem disparar uma nova integração das linhas |
| A montagem mais recente prevalece sobre o trabalho assíncrono anterior | Passar de dois turbojatos com rajada à canópia, mudar o ângulo do vento e reinstalar a asa perfurada | Conferir montagem, vento e chave do campo pronto, com a vazão novamente visível na asa |

## Custo da balança e do campo

Em `-Headless`, cada condição aquece por 120 passos e mede outros 2.400. Uma segunda instância repete a sequência e compara o estado final em bytes. Para cada densidade de linhas, a bancada também amostra 32 ângulos após um aquecimento. O ensaio rápido usa 360 passos e três ângulos por densidade.

- `step_us` mede um passo da balança e dos motores.
- `direction_us` mede a reavaliação depois de girar o vento.
- `snapshot_us` mede a cópia dos dados que a tarefa em segundo plano vai consultar.
- `probe_us` mede um perfil de 49 pontos, incluindo a leitura da balança, a oclusão e os extremos do módulo da velocidade.
- `normal_us` e `dense_us` medem a amostragem e a integração de todas as linhas, em série, com a superfície já montada. Excluem a preparação das faixas e o envio à GPU.

Medições em 30 de dezembro de 2026, no Godot 4.8, Core i7-11800H e Windows. A referência A corresponde à primeira versão instrumentada do túnel. A série B inclui a superfície do avião, o desvio junto à malha e a primeira versão da sonda. A otimização posterior da sonda é medida em pares na seção específica. Os tempos são medianas de três execuções por versão. A coluna A serve de referência para o passo. As demais colunas mostram B. Algumas condições da bancada mudaram durante a implementação, por isso os ensaios pareados a seguir isolam os efeitos de cada otimização.

| Cenário | Passo A p95 µs | Passo B p50 µs | B p95 µs | B p99 µs | Direção p95 ms | Cópia p95 µs | Sonda p95 µs | Normal p95 ms | Denso p95 ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Decolagem | 84 | 52 | 57 | 78 | 0,31 | 28 | 338 | 9,94 | 26,73 |
| Cruzeiro | 90 | 50 | 58 | 87 | 0,29 | 19 | 336 | 9,82 | 26,40 |
| Pouso | 82 | 51 | 80 | 109 | 0,27 | 24 | 320 | 10,96 | 24,96 |
| Estol | 90 | 52 | 59 | 84 | 0,27 | 18 | 314 | 10,18 | 27,75 |
| Vento cruzado | 88 | 51 | 56 | 72 | 0,30 | 20 | 342 | 9,80 | 26,85 |
| Asa perfurada | 102 | 59 | 73 | 98 | 0,44 | 47 | 562 | 25,11 | 42,42 |
| Dois turbojatos | 100 | 44 | 50 | 72 | 0,15 | 23 | 281 | 11,94 | 28,00 |
| Paraquedas | 34 | 14 | 17 | 25 | 5,72 | 94 | 301 | 3,93 | 14,37 |
| Visitante GLB | 20 | 11 | 12 | 16 | 1,89 | 21 | 148 | 3,19 | 10,80 |

A série B completou 64.800 passos cronometrados sem falhas. O maior p95 mediano ocupou 0,96% do intervalo de 8,33 ms. No paraquedas, mudar a direção exigiu 5,72 ms no p95, ante 10,74 ms em A. A rajada com direção fixa reutiliza essa projeção. A integração densa pode ocupar vários quadros, sobretudo perto do furo. A cena exibe a última solução disponível durante o cálculo seguinte.

## Preparação das faixas

No Godot 4.8 em um Core i7-11800H, o primeiro teste emparelhado percorreu os seis perfis em ordem cíclica, com variação senoidal de azimute. Foram 60 pares por densidade, após quatro aquecimentos, alternando a ordem dos métodos. O método original criava arrays temporários para os dois lados e os seis índices de cada trecho. A escrita direta com `append` preservou todas as saídas. Pré-dimensionar manualmente os cinco buffers teve um ganho adicional de até 0,04 ms na mediana.

| Densidade | Mediana original | Mediana com escrita direta | p95 original | p95 com escrita direta |
| --- | ---: | ---: | ---: | ---: |
| Normal | 2,32 ms | 0,94 ms | 2,66 ms | 1,10 ms |
| Densa | 6,66 ms | 2,71 ms | 7,14 ms | 2,99 ms |

A queda de cerca de 59% vale para a preparação das faixas na tarefa em segundo plano. Uma segunda série com a classe integrada ao projeto reproduziu o resultado, de 2,36 para 0,96 ms no modo normal e de 6,54 para 2,60 ms no denso. O ganho no quadro depende também da cena, da transferência de dados e da GPU.

## Atualização das linhas

A tela envia um único grupo ao Godot. A primeira tarefa prepara a superfície de leitura. As três tarefas integram trajetórias independentes e escrevem em posições distintas de uma lista já dimensionada. A última reúne os resultados na ordem de origem e prepara as faixas. Assim, nenhuma tarefa precisa esperar que um novo grupo consiga uma vaga. O teste de concorrência completou a mesma sequência de 543 linhas com os limites de 1, 2, 3, 4, 6, 8 e 16 trabalhadores.

Na comparação com uma única tarefa, foram 36 condições por modelo e densidade, as quatro primeiras para aquecimento e 24 passos da balança executados durante cada trabalho. Todos os 8.866 caminhos e os dados enviados para desenho foram idênticos. O tempo mediano do trabalho, incluindo a preparação das faixas, caiu de 13,80 para 9,56 ms no PT-SDV e de 39,14 para 21,00 ms com linhas densas. Na canópia passou de 5,39 para 3,61 ms e de 13,66 para 11,23 ms, respectivamente. O maior p95 da balança durante essa comparação foi 0,237 ms.

## Leitura da sonda e trocas de montagem

No ensaio com a sonda, cada ponto reutiliza uma única posição e um único cálculo de velocidade. O teste da abertura só é necessário dentro do intervalo oculto pela superfície. A comparação alternou a ordem dos métodos, variou o azimute e deslocou as estações nas direções X, Y e Z. Os 3.450 pares de perfis produziram os mesmos vetores, estados de visibilidade, extremos e pressões. Com a versão integrada, a mediana do tempo em microssegundos passou de 264 para 224 em cruzeiro, de 281 para 236 com abertura, de 211 para 186 com dois jatos, de 125 para 89 na canópia e de 138 para 101 no Visitante. O perfil totalmente dentro da fuselagem retorna zero nos extremos e indica falta de amostras externas.

Ao trocar a aeronave por outra malha, o laboratório oculta os traçados antigos enquanto o grupo anterior termina. Apenas a resposta da montagem atual pode chegar à tela. Dez trocas entre canópia e asa perfurada, cada uma logo após uma mudança de vento, mostraram o fluxo errado em 45 de 62 atualizações antes dessa verificação e em nenhuma de 60 depois. Em ambos os ensaios, a resposta final correspondeu ao último vento solicitado. No mesmo modelo, a tela conserva as linhas anteriores enquanto integra o novo vento.

## Velocidade junto às superfícies

A referência adotada é a [condição de impermeabilidade de uma parede fixa](https://web.mit.edu/13.021/demos/lectures/lecture10.pdf#page=1). A componente normal da velocidade junto à face deve tender a zero. A hipótese foi diminuir essa componente e o salto de velocidade com vento quase paralelo sem mudar as forças da balança, bloquear as aberturas ou elevar o p95 da sonda acima de 1 ms.

A estimativa usa a componente incidente do vento ao calcular o bloqueio da primeira face. Nas proximidades dessa face, retira aos poucos a parte da velocidade perpendicular ao painel. A distância ao plano vale dentro de uma faixa limitada também na direção do vento. Na calota a carga e a saia podem ocultar o tecido. Nessa região, a sonda e as linhas consultam um segmento curto na malha original. O procedimento conserva a tangência aproximada e não calcula a camada limite viscosa.

Em `-Headless`, `normal_fraction` dá a média do módulo da componente normal, ponderada pela área dos triângulos e dividida pela velocidade do vento. O ensaio usa 7 m/s e amostra cada centro de face a 0,01 mm a montante. Exclui faces menores que 1 mm² e incidências com cosseno abaixo de 0,04 em módulo. Para a esfera de 1 m, usa 64 segmentos, 31 anéis e o hemisfério frontal. Para o paraquedas, usa as faces a partir da altura da saia.

| Superfície e direção | Campo inicial | Apenas plano da primeira face | Correção integrada |
| --- | ---: | ---: | ---: |
| Esfera, vento em +Z | 51,10% | 1,66% | 1,66% |
| Calota, vento em +Y | 56,96% | 7,53% | 0,59% |
| Calota, vento em −Y | 37,25% | 2,40% | 0,93% |
| Calota, vento em −Z | 38,61% | 23,00% | 2,64% |

Para avaliar a velocidade inteira, comparamos a esfera com o [escoamento potencial ideal de uma esfera rígida](https://www.macs.hw.ac.uk/~simonm/lms-epsrc_short_course_2011/fluidsnotes.pdf#page=35). Em cada distância, o ensaio usou 16 meridianos e 21 ângulos entre o polo de ataque e o equador. O erro quadrático médio, com raiz e dividido pela velocidade do vento, caiu de 80,61% para 45,18% a 1,001 raio, de 54,64% para 36,49% a 1,1 raio e de 12,26% para 10,81% a dois raios. O erro tangencial perto da parede continua relevante. O modelo ideal serve para conferir o perfil frontal. Ele desconsidera a separação e o arrasto viscoso.

Uma placa de 2 × 2 m foi varrida de X = −1,20 a 1,20 m, a Y = 0,08 m, com 601 pontos. A 89,9° da normal, o maior salto entre pontos vizinhos caiu de 91,19% para 0,16% da velocidade do vento. A 90°, o campo permaneceu uniforme. Com incidência normal, a saída da borda ainda apresenta um salto de 1,27 vezes a velocidade do vento, ante 1,19 antes da correção. A face deixa de existir na célula vizinha e o valor passa diretamente ao vento livre. A resolução da grade limita a leitura nessas quinas.

Uma varredura em dez geometrias, com 65 orientações da canópia e oito nas demais, reuniu 16.166 linhas. Nenhum dos 971.239 segmentos atravessou a superfície de referência. As viradas superiores a 60° caíram de 1.018 para 868. Três linhas terminaram mais cedo em quinas, ante quatro no campo inicial. Os testes ampliados do projeto também passaram nas 958 verificações, incluindo os 84 percursos através da asa perfurada.

Nas 30 comparações alternadas por modelo, a balança reproduziu as mesmas forças, momentos e pontos de aplicação. O tempo mediano da integração densa em série passou de 10,48 para 11,52 ms na esfera e de 10,95 para 12,52 ms na calota vertical. A mediana da sonda passou de 63 para 79 µs e de 56 para 92 µs, respectivamente. O p95 mais alto da leitura nesses pares foi 137,4 µs. Usar somente o plano do primeiro painel no paraquedas teria levado 11,14 ms no modo denso e 61 µs na sonda, com o erro normal maior mostrado na tabela.

## Série temporal a 120 Hz

A hipótese de desempenho foi que o [gravador CSV](../game/play/tunnel_log.gd) caberia no orçamento de 8,33 ms por passo e conservaria os resultados da balança. Cada uma das nove condições usou três séries de 1.200 passos. Duas instâncias receberam os mesmos comandos, alternando a ordem de execução a cada passo. Uma gravou a amostra inicial com `start` e outra linha após cada `step` de 1/120 s. A outra executou só o passo. A conferência das saídas e a leitura dos arquivos ficaram fora do intervalo medido.

A tabela usa os tempos em microssegundos, agrupando as três séries por condição. A coluna de sincronização mede a gravação inteira nos passos múltiplos de 120, em que o arquivo também recebe `flush`. O dispositivo e a carga do sistema de arquivos influenciam os máximos.

| Cenário | Passo sem CSV p95 | Passo com CSV p95 | Linha p50 | Linha p95 | Linha com sincronização p95 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Decolagem | 84 | 336 | 146 | 257 | 335 |
| Cruzeiro | 73 | 259 | 146 | 193 | 398 |
| Pouso | 70 | 246 | 145 | 181 | 260 |
| Estol | 71 | 269 | 144 | 194 | 242 |
| Vento cruzado | 63 | 237 | 139 | 177 | 192 |
| Asa perfurada | 69 | 235 | 139 | 171 | 205 |
| Dois jatos | 58 | 257 | 156 | 202 | 195 |
| Canópia | 21 | 178 | 129 | 158 | 164 |
| Visitante GLB | 17 | 172 | 129 | 156 | 175 |
| Conjunto | 67 | 245 | 142 | 185 | 259 |

Nos 32.400 pares, o p95 do passo completo com registro usou 2,94% do período físico. A linha isolada chegou a 275 µs no p99 e 3,187 ms no pior caso. Outra série de 120 segundos simulados fez seis reinícios da condição, incluindo ar parado e trocas de modelo. A gravação encerrou sozinha na amostra 14.401, com 186 µs no p95 e um pico de 7,465 ms. Esse pico deixa pouca margem para outros trabalhos síncronos.

Em 46.800 passos, vento, forças, momentos, pontos de aplicação e estado do avião coincidiram em bytes na comparação pareada. Foram lidas 46.828 linhas de 141 colunas em 28 arquivos. A verificação incluiu índice de passo, tempo da série e segmento em todas as linhas, além de 111.504 campos da balança em 808 amostras de referência. Com pressão dinâmica abaixo de 0,01 Pa, os três coeficientes adimensionais ficam em branco.

## Reprojeção de malhas

A varredura agora percorre os triângulos em uma chamada por projeção. A posição de cada célula fica disponível para o cálculo do desvio após a determinação do centro geométrico das células visíveis. A referência usou a mesma grade de 48 × 48 e os mesmos coeficientes. O tempo mediano caiu de 5,18 para 4,07 ms na canópia de 3.584 painéis, de 2,43 para 1,54 ms no Visitante e de 4,95 para 3,52 ms no piloto. Nos 216 casos com os três modelos e 720 casos sintéticos, as profundidades, as faces visíveis, o campo de desvio e os valores da balança coincidiram exatamente.

## Malhas sobrepostas

As placas de teste ocupam XY, com Z de 0 até pouco menos de 1 m. A bancada aplicou vento de 40 m/s e densidade de 1,225 kg/m³. As rotações ao redor de X, Y e da diagonal XY foram 0, 0,15, 0,35, 0,60, −0,22, −0,50, π − 0,24 e π + 0,50 rad. Nos 72 casos, a varredura por intervalos reproduziu força, momento e área da varredura simples a seis casas decimais.

Na série integrada com 256 placas, a mediana por eixo caiu de 114–134 ms para 17–25 ms. Trata-se de uma geometria extrema que ainda pode ultrapassar o orçamento de um quadro durante a mudança de direção. A estimativa por painéis usa apenas a superfície exposta ao vento, sem calcular o escoamento entre todas as camadas.

## Girar o vento ao redor da canópia

O teste de mudança contínua da incidência chegou a gastar 9,52 ms no p95 por nova direção da canópia. Com a direção mantida e apenas a rajada mudando a velocidade, o p95 medido foi 0,026 ms. A hipótese foi que a diferença vinha das caixas de projeção das linhas de suspensão. Em uma vista oblíqua, apenas 112 dos 3.584 triângulos levaram o programa a examinar 34.790 das 41.347 posições candidatas.

O [cálculo da projeção](../game/sim/mesh_aero.gd) usa a aresta com maior extensão vertical a partir do primeiro vértice e uma paralela pelo terceiro ponto para restringir as colunas possíveis em cada linha. O teste geométrico final e a ordem das somas que dão a profundidade permanecem iguais. A meta foi melhorar a interação sem mudar célula, profundidade, área, vetor, momento, setor de pressão ou máscara. Testamos também aplicar o filtro no laço de todos os painéis. Nessa variante a mediana piorou cerca de 6% no visitante e no planador. A solução adotada preserva o caminho curto dos painéis pequenos e o tratamento das malhas sobrepostas.

A comparação em CPU usou 312 direções por série depois de oito amostras de aquecimento. A ordem das versões foi alternada a cada direção. Os valores da tabela são o p95 da avaliação da balança. A última coluna mostra a mediana da razão dos tempos de cada par.

| Caso | Antes | Depois | Tempo relativo |
|---|---:|---:|---:|
| Canópia, de −90° a quase 90° | 8,78 ms | 6,52 ms | 74,5% |
| Canópia, volta em azimute | 8,50 ms | 5,70 ms | 66,0% |
| Canópia, até 8,6° da vertical | 8,46 ms | 7,50 ms | 89,2% |
| Canópia, direções na esfera | 7,16 ms | 5,17 ms | 74,4% |
| Visitante, direções na esfera | 3,76 ms | 3,90 ms | 100,4% |
| Planador, direções na esfera | 3,32 ms | 3,35 ms | 100,1% |

A comparação acumulou 11.520 verificações sem diferença. Em 12.200 projeções sintéticas, incluindo bordas, inversões de vértices, sobreposições, diagonais e triângulos degenerados, as 24.400 verificações de face visível e profundidade também coincidiram. O [teste das malhas](../game/tests/lab_model_test.gd) com varredura de escoamento passou em 1.199 verificações. Nos 695.332 segmentos dos modelos externos e 108.819 da superfície do PT-SDV, o teste não detectou cruzamentos com as superfícies e confirmou 84 de 84 passagens previstas pela abertura da asa.

A prova de interação simulou 1.440 eventos de arraste nos controles de vento, em quatro passagens na ordem anterior, nova, nova, anterior. Foram usados Vulkan, qualidade 1, 1.600 × 900, passo de apresentação fixado em 60 Hz e linhas densas. O p95 do comando até o fim do primeiro desenho caiu de 12,77 para 10,77 ms na incidência e de 12,40 para 9,41 ms no azimute. Houve um pico isolado de 21,69 ms durante a mudança de incidência, com outros ensaios em paralelo. As sequências de força, momento, área projetada e vento e o traçado final coincidiram byte a byte.

## Quadro com renderização

O teste abre a cena do jogo, entra no laboratório e usa `--fixed-fps 60` com VSync desativado. Cada fase aquece por 300 imagens e mede 480, equivalentes a cinco e oito segundos simulados. Os tempos de quadro são intervalos de relógio real entre imagens concluídas. O percurso com renderização mede a resposta do conjunto. Os tempos internos do renderizador podem chegar com atraso.

Os cenários `fixed` e `orbit` usam cruzeiro. Em `hole`, a órbita aproxima a câmera do recorte. Em `probe`, o perfil vertical atravessa a abertura em dois ciclos laterais de ±0,20 m. Em `controls`, o vento oscila em duas passagens de ±0,35 rad. Em `dense`, a mesma manobra inclui dois turbojatos assimétricos, rajada e mais linhas. Em `canopy`, o ângulo do fluxo muda sobre o paraquedas. O contador `flow_updates` registra os novos conjuntos de linhas enviados à cena durante as imagens medidas.

Resultados em 30 de dezembro de 2026 com a RTX 3070 Laptop, Vulkan Forward+, qualidade 1 e janela de 1.600 × 900. A área 3D do laboratório mediu 927 × 707 pixels. A renderização da serra ficou suspensa até o retorno ao menu. A série A teve três execuções antes do desvio junto à malha, da divisão em tarefas e da sonda. A série B teve cinco execuções com esses recursos ativos antes do ajuste na amostragem da sonda e no descarte de modelos antigos, incluindo duas de confirmação após uma oscilação na terceira passagem. A série C repetiu o ensaio três vezes após os ajustes de leitura da sonda, descarte de trabalhos antigos e tangência junto às malhas. A captura de CSV ficou desativada nas medições gráficas. Os valores representam medianas, exceto o máximo, que conserva o pior quadro observado.

| Percurso | A p95 ms | B p95 ms | C p50 ms | C p95 ms | C p99 ms | C máximo ms | Chamadas p50 em C | Campos em 480 imagens em C |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Cruzeiro fixo | 7,675 | 7,893 | 2,758 | 8,567 | 12,407 | 22,120 | 514 | 0 |
| Órbita | 7,860 | 7,237 | 2,911 | 10,678 | 13,544 | 15,484 | 540 | 0 |
| Inspeção da abertura | 5,393 | 10,116 | 3,320 | 12,694 | 15,189 | 17,282 | 247 | 0 |
| Sonda em movimento | — | 8,217 | 4,302 | 7,641 | 10,815 | 13,648 | 525 | 0 |
| Ajuste de vento | 7,931 | 9,364 | 5,920 | 8,004 | 9,663 | 11,907 | 527 | 232 |
| Dois jatos e linhas densas | 8,525 | 10,047 | 5,622 | 7,698 | 8,843 | 13,927 | 542 | 91 |
| Paraquedas | 15,510 | 12,737 | 9,026 | 11,629 | 12,669 | 19,545 | 187 | 472 |

Em A, 48 dos 8.640 quadros passaram de 16,67 ms, um superou 33,33 ms e nenhum superou 50 ms. Em B, 173 dos 16.800 quadros passaram de 16,67 ms, 130 superaram 33,33 ms e um superou 50 ms. A terceira execução de B concentrou 164 dos 173 atrasos. O p95 nessa passagem chegou a 40,791 ms na sonda e 31,371 ms no ajuste de vento. As duas confirmações ficaram entre 8,217 e 9,364 ms nos mesmos percursos. A causa do pico permanece incerta. O p95 mediano de todos os percursos ficou abaixo de 16,67 ms.

O primeiro quadro levou 89–126 ms em A e 150–237 ms em B, fora do período cronometrado. A extração da pele do avião acrescenta trabalho na abertura. A memória de vídeo atingiu cerca de 846 MiB. No ensaio com dois jatos e mais linhas, o p95 do quadro subiu de 8,525 para 10,047 ms enquanto a quantidade de campos atualizados subiu de 69 para 109 em 480 imagens. O teste confere também a reinstalação da asa perfurada após mover o vento no paraquedas. A validação física dos coeficientes aerodinâmicos exige ensaios separados.

Em C, seis dos 10.080 quadros cronometrados passaram de 16,67 ms. O máximo foi 22,120 ms. Os 21 p95 individuais ficaram abaixo da meta e o maior foi 13,263 ms. A abertura até o primeiro quadro levou de 194 a 287 ms. A memória de vídeo chegou a 847 MiB. Na canópia a mediana foi de 472 respostas novas em 480 imagens. A câmera e a sonda se moveram sem recalcular as linhas. A troca de canópia por asa perfurada terminou com a assinatura, o vento e a linha de vazão da montagem mais recente.

### Verificação com o corte de 25 camadas

Após a integração do mapa, a bancada gráfica repetiu três vezes os sete percursos nas mesmas condições da série C. Todos os 21 p95 ficaram abaixo de 16,67 ms. Um dos 10.080 quadros superou esse alvo, com 16,798 ms na canópia. As medianas dos p95 foram 4,087 ms no cruzeiro, 4,836 ms na órbita, 3,106 ms na inspeção da abertura, 4,972 ms na sonda, 5,736 ms ao mudar o vento, 5,268 ms com os dois jatos e linhas densas, e 12,719 ms na canópia. O primeiro quadro chegou em 168 a 211 ms. A memória de vídeo chegou a 840 MiB.

A hipótese adicional foi manter o p95 abaixo de 16,67 ms com o cursor em movimento durante o cálculo e ao percorrer os cortes. O ensaio complementar partiu da asa perfurada com linhas densas e da sonda, após 300 quadros de aquecimento. Em cada orientação, iniciou a projeção e deslocou o cursor a cada imagem. A seguir, por 480 quadros, repetiu o movimento com uma troca de camada a cada seis quadros e alternância entre o campo inicial e o projetado a cada doze. Uma volta de 480 quadros em 3D também mudou de camada a cada seis imagens.

| Orientação | Projeção completa | p95 durante o cálculo | p95 no mapa 2D | p95 em 3D | Máximo no mapa 2D |
| --- | ---: | ---: | ---: | ---: | ---: |
| Perfil ZY | 4,41 s | 17,914 ms | 19,942 ms | 4,577 ms | 26,132 ms |
| Frontal XY | 3,64 s | 12,574 ms | 15,404 ms | 5,388 ms | 21,383 ms |
| Planta XZ | 4,50 s | 2,733 ms | 17,682 ms | 5,160 ms | 25,196 ms |

As 44 verificações passaram, incluindo o congelamento da bancada, a vazão no furo, o limite de divergência e a alternância sem nova tarefa. Dos 5.969 quadros, 180 excederam 16,67 ms e nenhum chegou a 33,33 ms. A meta de p95 falhou no mapa de perfil e de planta e no cálculo de perfil.

Para localizar o custo, o perfil foi repetido oito vezes com 240 quadros por medição, oito de aquecimento e ordem ABBA BAAB. Em A, as setas do mapa estavam ligadas. Em B, estavam desligadas. A mediana dos quatro p95 foi 21,061 ms em A e 7,032 ms em B. Com as setas, 188 de 960 quadros ultrapassaram 16,67 ms. Sem elas, nenhum passou do alvo. A comparação isolou o desenho das setas como um custo importante do mapa.

A versão final conserva os três segmentos de cada seta até a troca de corte. Desenha os contornos em conjunto e aplica o traço claro em uma segunda chamada a `draw_multiline`. Um novo ensaio na ordem ABBA BAAB comparou A, desenho original, com B, traços agrupados. Ambos mantiveram as setas e a suavização. A mediana dos p95 passou de 20,030 ms a 9,336 ms, com 127 e zero atrasos em 960 quadros por versão. No perfil projetado, 3.204 de 399.161 pixels da região medida mudaram, principalmente nas junções das pontas. A diferença absoluta média por canal foi 0,17 em 255. As capturas preservaram a legibilidade das direções e o contraste sobre o mapa.

| Orientação com as setas agrupadas | Projeção completa | p95 durante o cálculo | p95 no mapa 2D | p95 em 3D | Máximo no mapa 2D |
| --- | ---: | ---: | ---: | ---: | ---: |
| Perfil ZY | 2,71 s | 8,454 ms | 7,976 ms | 11,590 ms | 11,366 ms |
| Frontal XY | 2,59 s | 9,215 ms | 7,551 ms | 11,383 ms | 11,665 ms |
| Planta XZ | 3,04 s | 11,318 ms | 7,533 ms | 11,674 ms | 12,023 ms |

Na confirmação com o código integrado nenhum dos 6.054 quadros ultrapassou 16,67 ms e as 44 verificações passaram. Os tempos de projeção e de órbita também variaram entre as sessões. A mudança atingiu apenas o desenho 2D, portanto o ensaio alternado sustenta o ganho do mapa sem atribuir outras oscilações à otimização. Os ensaios complementares usaram adaptações locais de [volume_play.gd](../game/tests/volume_play.gd) com renderização e relógio de parede. O comando padrão da bancada mede os sete percursos. O teste permanente de volume verifica a máscara e a direção das setas antes e depois da troca de camada e ao retornar ao campo inicial.

## Controle no voo normal

O ensaio investigou se a nova simulação e o carregamento do laboratório poderiam elevar o p95 do quadro em mais de 10% no voo normal. A primeira comparação, com três execuções em cada versão em horários diferentes, indicou um aumento de 8,029 para 9,824 ms no conjunto. Para distinguir essa diferença de variações da máquina, a bancada repetiu a rota na ordem A, B, A. Usamos duas cópias independentes do jogo com os mesmos recursos importados e o mesmo código de medição. A corresponde à versão 0.2.0 em `fbd9d61`. B corresponde à 0.3.0 em desenvolvimento no momento do ensaio.

O comando equivalente em cada cópia é `.\tools\bench.ps1 -Mode Game -Resolution 1600x900 -Quality 1 -Warmup 5 -Seconds 8 -Repeat 1`. O jogo aquece por cinco segundos e mede oito segundos em cada uma das quatro fases. A coluna de diferença compara o quadro de B à média dos dois p95 de A. Todos os tempos estão em milissegundos.

| Rota | Quadro A1 p95 | B | A2 | Diferença | Física A1 p95 | B | A2 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Externa | 10,308 | 9,976 | 10,392 | −3,6% | 0,550 | 0,663 | 0,537 |
| Cabine | 9,408 | 9,223 | 9,479 | −2,3% | 0,656 | 0,694 | 0,677 |
| Rasante | 9,819 | 10,114 | 10,034 | +1,9% | 0,581 | 0,604 | 0,619 |
| Impacto | 9,220 | 9,597 | 9,723 | +1,3% | 1,080 | 1,063 | 1,046 |
| Conjunto | 9,724 | 9,689 | 9,904 | −1,3% | 0,778 | 0,784 | 0,799 |

O aumento superior a 10% no quadro não se repetiu. As duas passagens da versão antiga também ficaram acima de 9,7 ms. Os registros não permitem atribuir a diferença inicial a uma causa específica, como temperatura ou atividade concorrente. Houve um aumento de 0,120 ms no p95 da física na câmera externa, cerca de 22% sobre a média das referências. Essa fase merece acompanhamento em novas séries. No conjunto, a diferença da física foi de −0,6%. Todas as três passagens reproduziram a colisão da asa esquerda com o poste aos 3,383 s e nenhuma teve quadro acima de 33,33 ms.

### Custo do motor e da recuperação

Para isolar o aumento na câmera externa, repetimos a física de A e B no mesmo processo sem renderização, alternando a ordem em cada passo. Os comandos, as posições iniciais e a gravação a cada 30 passos seguem `benchmark_phase`. Acrescentamos a missão de ruptura da linha e um mergulho iniciado a 34 m/s com incidência de 42°. Cada versão percorreu sete vezes os 960 passos de cada caso após um aquecimento. Foram 40.320 pares por série. Os estados gravados se repetiram dentro de cada versão.

O p95 da simulação e o p95 com a caixa-preta vêm da primeira série. A segunda cronometrou funções internas para localizar a diferença média. Os tempos estão em microssegundos e cada célula indica A → B. A coluna de sistemas inclui o cofre e a hélice. O assistente inclui a previsão de tração.

| Condição | Simulação p95 | Com caixa-preta p95 | Sistemas, média | Assistente de arfagem, média | Aerodinâmica, média |
| --- | ---: | ---: | ---: | ---: | ---: |
| Externa | 76 → 87 | 102 → 112 | 8,87 → 13,72 | 6,65 → 7,58 | 17,81 → 20,71 |
| Cabine | 80 → 92 | 96 → 107 | 8,82 → 13,74 | 8,32 → 10,02 | 17,48 → 20,29 |
| Rasante | 74 → 85 | 88 → 101 | 8,96 → 13,90 | 6,67 → 7,76 | 17,87 → 20,93 |
| Impacto | 135 → 142 | 166 → 175 | 8,61 → 12,60 | 8,40 → 9,30 | 18,54 → 21,11 |
| Ruptura | 83 → 95 | 112 → 127 | 9,61 → 15,42 | 7,22 → 8,36 | 17,69 → 20,60 |
| Mergulho | 75 → 88 | 100 → 116 | 8,76 → 13,57 | 8,20 → 10,69 | 17,29 → 20,28 |

Na externa, o modelo térmico de B consumiu 3,61 µs por passo em média. A previsão de tração passou de 2,42 para 2,95 µs. Depois da ruptura aos 5 s, a média de sistemas passou de 10,83 para 18,19 µs. O cálculo da empenagem para incidências acima de 12° ficou inativo nas quatro rotas normais. No mergulho de B, a aerodinâmica exigiu em média 22,08 µs acima desse ângulo e 20,15 µs nos demais passos.

O laço contínuo mede um processador ocupado. Com os mesmos comandos no relógio de física a 120 Hz e limite de desenho em 180 Hz, quatro pares de 8 s por rota deram p95 de 434 → 495 µs na externa e 362 → 393 µs na cabine, incluindo a caixa-preta. A primeira simulação executada em cada par custou mais que a segunda nas duas versões. Houve outras tarefas na máquina durante essa série, inclusive uma interrupção de 148 ms. O teste evidencia o efeito do contexto de execução e não identifica a causa do pico gráfico anterior.

Três protótipos mantiveram os estados gravados e reduziram o custo típico em cerca de 1 µs por passo. O ganho não justificou dependências circulares de tipos, uma função térmica com nove argumentos nem novas variáveis para reutilizar cálculos. Mantivemos as equações e o ritmo de 120 Hz.

### Revisão térmica e vazão na asa

Para detectar uma regressão na transferência de calor, repetimos o ensaio sem imagem em duas revisões da 0.3.0 imediatamente antes e depois do ajuste térmico. Em 40.320 pares de voo, a diferença mediana do passo ficou entre 0 e 1 µs. O p95 da física na externa ficou em 129 µs nas duas revisões. Na missão de ruptura passou de 101 para 104 µs. As verificações de repetibilidade compararam cada revisão consigo mesma, pois as equações mudaram.

No túnel, cada uma das seis condições do avião, os dois jatos e quatro ensaios de ruptura passaram por cinco séries de 1.440 passos em ordem alternada após um aquecimento. Os casos de avaria incluíram fechar a válvula no passo 380, reabrir no 720 e iniciar a frio. Nos 79.200 pares a mediana da diferença também ficou entre 0 e 1 µs. Em ruptura com válvula aberta o p95 passou de 155 para 158 µs. Uma rodada separada de três execuções de `bench-tunnel.ps1 -Headless` somou 64.800 passos, sem falhas. O maior p95 individual do passo foi 65 µs. São ensaios em horários e cargas de máquina diferentes.

O jato da abertura é calculado apenas dentro de uma esfera que inclui a seção, o alargamento e a curva máxima do jato. O limite de distância longitudinal vale três comprimentos de decaimento e a fração de desvio chega a ¾ nesse ponto. Fora da esfera a fórmula completa também devolve o vento local. Em duas séries alternadas com abertura fixa ou variável e rotação dos comandos, 26.640 linhas e 216.000 amostras de velocidade coincidiram com a fórmula sem esse filtro. Na integração densa em série, as medianas passaram de 30,07 para 29,32 e 28,36 ms no furo fixo, e de 29,69 para 28,76 e de 29,87 para 28,42 ms com raios variáveis.

## Mapas de velocidade e oclusão

A hipótese foi reduzir o custo de um corte de 97 × 49 pontos sem modificar o campo, a máscara de oclusão nem os extremos. O mapa reutiliza as coordenadas das linhas. A busca de colisões testa primeiro se o segmento atinge a caixa de cada superfície móvel. O laboratório só compartilha a pele já calculada quando a montagem e a assinatura do campo correspondem ao comando em vigor.

No PT-SDV com abertura testamos a vizinhança do furo, o avião inteiro, o centro, a cauda e a borda da asa. O sexto caso foi a canópia. Cada vista foi medida nos três planos, com um aquecimento e cinco pares alternados. Nos 108 mapas, os 513.324 vetores e as máscaras coincidiram com a referência. No protótipo, em vista superior, o tempo mediano caiu de 52,27 para 34,51 ms em torno da abertura e de 39,84 para 19,94 ms no avião inteiro. No código integrado, o maior p95 para uma coluna de 49 pontos foi 0,91 ms e o máximo foi 1,64 ms. Desenhar o corte aos poucos evita executar o mapa inteiro em um único quadro.

O filtro de colisão preservou os 8.866 caminhos e os dados das faixas em outra comparação alternada. A varredura ampliada do projeto verificou 804.164 segmentos sem interseções indevidas e 84 passagens pela abertura. Para repetir essa parte, use o comando abaixo.

```powershell
& .\.engine\Godot_v4.8-stable_win64_console.exe --headless --path game --script res://tests/lab_model_test.gd -- --test --flow-sweep
```

### Vista superior de malhas externas

Uma coluna inteira de 49 pontos podia bloquear o quadro por mais de 20 ms em regiões de muitos triângulos. A hipótese foi que a espera vinha da unidade mínima de trabalho. Em planta, com malha externa, o mapa agora verifica o orçamento de 4,2 ms a cada quatro pontos. A barra de progresso avança somente ao terminar cada coluna. Os demais planos e a geometria do avião de série mantêm o orçamento anterior de 2 ms.

Com uma sonda livre central e largura de 67% da dimensão do modelo, comparamos a mesma grade de 97 × 49 em duas passagens por caso. A tabela registra o tempo de processamento por lote. A duração total em quadros depende da cadência de apresentação.

| Modelo | p95 anterior | p95 com lotes | Máximo anterior → atual | Quadros nas duas passagens |
| --- | ---: | ---: | ---: | ---: |
| Piloto GLB, 42.796 triângulos | 11,03 ms | 6,40 ms | 11,71 → 8,49 ms | 72 → 94 |
| PT-SDV GLB, 152.196 triângulos | 17,39 ms | 7,44 ms | 22,41 → 8,21 ms | 82 → 79 |
| STL, 349.200 triângulos | 4,07 ms | 4,65 ms | 4,59 → 4,80 ms | 84 → 49 |

O piloto exigiu mais quadros para terminar. No STL o custo individual subiu um pouco, mas o mapa ficou pronto mais cedo. O ensaio de 3,2 ms exigiu 111 quadros para o PT-SDV. A escolha de 4,2 ms manteve o pior lote desse modelo abaixo de 9 ms na bancada. As 66 comparações de dados passaram. O teste de regressão interrompe uma coluna, reinicia o corte e intercala dois mapas em blocos diferentes, exigindo máscaras, velocidades, densidades e limites iguais aos do cálculo inteiro.

### Conservação do fluxo no volume local

A hipótese foi reduzir o trabalho em cada iteração sem alterar a matriz, a tolerância, o pré-condicionador ou a ordem das operações em ponto flutuante. A preparação marca as células em que as seis faces usam os coeficientes completos dos seus eixos. No interior livre, a multiplicação e o pré-condicionador reutilizam os três valores. Junto às paredes e à vazão prescrita do furo, o código lê as seis condutâncias. O operador considera faces com condutância integral ou nula. Aberturas parciais em uma mesma face exigiriam incorporar a fração também à correção das velocidades.

```powershell
& .\.engine\Godot_v4.8-stable_win64_console.exe --headless --path game --script res://tests/sim_projection.gd -- --test
```

No ensaio em torno da abertura do PT-SDV, cada corte mediu 1,2 m na direção vertical do mapa. Os 97 × 49 × 25 volumes usaram espaçamentos de 0,025 m no mapa e 0,050 m na profundidade. A orientação da grade seguiu o corte. A planta usou incidência de −18° para inverter a vazão. Dois pares por corte alternaram a versão anterior e a atual. Os tempos representam a média das duas passagens, em segundos, na CPU.

| Corte | Células de coeficiente completo | Iterações | Projeção antes / depois | Volume inteiro antes / depois | Vazão no furo em m³/s |
| --- | ---: | ---: | ---: | ---: | ---: |
| Perfil ZY | 97,3% | 33 | 3,312 / 2,809 | 3,943 / 3,463 | 4,0557 |
| Frontal XY | 95,2% | 31 | 3,073 / 2,589 | 3,767 / 3,210 | 4,0557 |
| Planta XZ | 91,1% | 33 | 3,287 / 3,229 | 4,056 / 4,020 | −4,2867 |

A mediana da diferença relativa nos seis pares foi de −11,0% na projeção e −10,6% no volume inteiro. O ganho em planta ficou próximo da oscilação entre medições. A memória estática adicional por volume passou de 13,20 para 13,33 MiB. Em 171 verificações coincidiram as velocidades em todas as faces, potencial, máscara, iterações, divergência residual, vazão, extremos e resultado do corte. O teste independente passou em 56 verificações, inclusive as soluções conhecidas, a parede fina e a esfera. A comparação de grades com paredes distribuídas, caixa vazia, câmara fechada e camada única somou 440 verificações. A medição é opcional, executada em segundo plano e sem alterar o voo ou a balança.

Após a integração das 25 camadas por orientação e das linhas locais, o volume ainda retinha seis vetores numéricos da solução e a marcação das células regulares. Descartá-los depois da convergência liberou 6,37 MiB em 0,33 a 0,65 ms por volume. No primeiro corte a memória retida caiu de 16,31 para 9,94 MiB. As três orientações reproduziram os mesmos arquivos VTK, com 5.387.959 bytes em cada `.vti`. A conferência das faces, velocidades e arquivos somou 329.200 verificações. Ao repetir a projeção em 15 configurações de grade, 408 notificações de progresso, os cancelamentos e as 146.500 leituras de velocidades e divergência coincidiram com a referência.

A primeira integração sem renderizador passou em 65 verificações de exportação e 150 da interface do volume. Na revisão com a grade local para aberturas pequenas e as setas agrupadas, a interface passou em 170 verificações. Nos três cortes do PT-SDV, os 12.180 segmentos de trajetória calculados evitaram as paredes. Nove linhas por corte atravessaram o furo. A maior razão entre o resíduo por célula e a velocidade de referência foi 0,001741% na primeira integração e 0,001579% na revisão.

### Custo da grade junto à hélice

A primeira medição separou a amostragem do campo, a projeção de massa, a extração dos cortes e a integração das linhas. Nas três consultas de perfil ZY, com a hélice em ar parado, o avião a 54 m/s e o planador a 32 m/s, a projeção representou entre 71% e 75% do tempo total. As duas passagens triangulares e o produto matriz-vetor utilizaram juntos 1,28 a 1,43 s. Este diagnóstico antecedeu a revisão do escoamento da hélice. Os ensaios abaixo já usam a nova esteira e a posição da sonda calculada pelo diâmetro.

A hipótese foi aproveitar a continuidade das células de uma fileira sem mudar a matriz, as condições de parede, o critério de convergência nem a ordem dos cálculos. O [projetor](../game/sim/flux_projection.gd) agrupa índices consecutivos com o mesmo tipo de face. Cada interrupção da fileira ou mudança entre coeficientes regulares e faces especiais começa outro trecho. Na substituição triangular, o último valor calculado já é o vizinho para o próximo passo. O produto matriz-vetor também reaproveita dois vizinhos. O índice de trechos é temporário e sai da memória junto com as matrizes de trabalho. A [extração das camadas](../game/sim/flow_volume.gd) lê uma referência local à máscara e à densidade. O [corte](../game/sim/flow_slice.gd) lê cada faixa de valores uma vez por amostra.

A comparação alternou duas ordens de execução na CPU, sem renderização. Cada par usou a mesma grade de 97 × 49 × 25 células, com a mesma orientação, extensão da sonda e geometria. A hélice foi avaliada a 70% do raio com manete em 68%, altitude zero e incidência nula. Os tempos da tabela são as médias de duas passagens por versão, em segundos. Incluem a preparação do campo, a solução, a extração de todas as camadas e as linhas de corrente. A escrita VTI ficou fora do tempo.

| Consulta | Corte | Iterações | Projeção antes / depois | Volume antes / depois |
|---|---|---:|---:|---:|
| Hélice em tração a 54 m/s | XY | 33 | 3,482 / 2,845 | 4,425 / 3,883 |
| Hélice em molinete a 54 m/s | XY | 33 | 2,916 / 2,441 | 3,849 / 3,443 |
| Hélice em ar parado | XY | 32 | 2,603 / 2,399 | 3,362 / 3,108 |
| Vento de cauda de 54 m/s | XY | 33 | 2,558 / 2,229 | 3,335 / 2,997 |
| Frente do planador a 32 m/s | ZY | 29 | 2,358 / 2,350 | 3,366 / 3,388 |
| Asa perfurada a 42 m/s | XZ | 35 | 2,942 / 2,479 | 4,342 / 3,951 |
| Saída do turbojato a 54 m/s | XY | 21 | 1,895 / 2,004 | 3,444 / 3,630 |

A mediana da variação relativa nos 14 pares foi de −12,03% na projeção e −8,85% no volume. A primeira série coincidiu em parte com outros ensaios. Houve oscilação inclusive na amostragem do campo, cujo código era idêntico nas duas versões. A média do tempo total no planador e no turbojato aumentou 0,67% e 5,39%. Uma segunda medição desses dois casos usou os arquivos de produção em cópias separadas, sem temporizadores internos, com quatro pares em ordem alternada por modelo. A mediana do tempo total caiu de 3,531 para 3,263 s no planador e de 3,386 para 2,857 s no turbojato. A leitura estável do volume ainda exige alguns segundos em segundo plano.

Nas duas séries, 9.648 verificações compararam máscaras, campos nas faces, iterações, resíduos, pressões dinâmicas, extremos e vetores dos 25 pares de cortes, linhas e arquivos VTI. Os arquivos coincidiram byte a byte. A reaplicação da projeção e o cancelamento em 25 grades preservaram 648 avisos de progresso e 347.040 leituras de velocidade e divergência. A [regressão do operador](../game/tests/sim_projection.gd) incluiu uma fileira recortada por cinco paredes internas, com um trecho regular de uma única célula, e passou 63 verificações. A exportação passou 90. As quatro condições da hélice na interface passaram 57 verificações, com 12 linhas pelo disco em cada caso, 3.356 segmentos e nenhuma interseção encontrada. O maior resíduo relativo foi de 0,001322%.

```powershell
& .\.engine\Godot_v4.8-stable_win64_console.exe --headless --path game --script res://tests/sim_projection.gd -- --test
& .\.engine\Godot_v4.8-stable_win64_console.exe --headless --path game --script res://tests/volume_export.gd -- --test
& .\.engine\Godot_v4.8-stable_win64_console.exe --headless --path game --script res://tests/volume_play.gd -- --test --rotor
```

### Comparação de duas camadas

Ao abrir uma diferença de volumes, a [camada de comparação](../game/sim/flow_compare.gd) calcula a diferença de velocidade, a componente vertical e a pressão dinâmica. A escala deve atender ao campo inicial e ao projetado. A hipótese foi ler uma vez o vetor de cada ensaio por ponto e atualizar os máximos das três grandezas juntos. O arredondamento continua sendo o dos valores de 32 bits da camada.

O ensaio em CPU preparou previamente dois volumes com 25 níveis e alternou as chamadas às duas versões em 72 trocas por configuração. Cada chamada produziu a camada de 4.753 pontos e a escala comum. Os valores abaixo são tempos em milissegundos.

| Condição | p50 antes / depois | p95 antes / depois |
|---|---:|---:|
| Todos os pontos no ar, densidade uniforme | 3,30 / 2,59 | 5,89 / 4,22 |
| Máscaras diferentes, densidade local em um dos ensaios | 2,57 / 1,85 | 4,04 / 3,41 |
| Máscaras diferentes, densidade local nos dois ensaios | 2,46 / 1,85 | 4,29 / 3,47 |

As 1.944 verificações preservaram as máscaras, contagens de pontos, máximos e bytes dos vetores e das três grandezas. A troca de grandeza dentro do mesmo corte reutiliza a camada já calculada.

## Abertura e descarte de modelos CAD

A meta foi manter o p95 do quadro abaixo de 16,67 ms durante a leitura de arquivos grandes, preservando os triângulos, as forças, os momentos e a montagem anterior em caso de falha ou cancelamento. O leitor prepara arquivos locais OBJ e STL acima de 100 KiB e até o limite aceito pelo jogo em uma única tarefa. A cena monta o resultado ao final. A conversão usa o mesmo arredondamento nativo do caminho síncrono e evita manter uma segunda árvore de colisão na malha de desenho.

```powershell
& .\.engine\Godot_v4.8-stable_win64_console.exe --headless --path game --script res://tests/lab_model_import.gd -- --test
```

O teste `CAD_IMPORT` compara os leitores em 2.312 triângulos com escalas e eixos diferentes. Inclui OBJ, STL binário e textual, cancelamento antes e depois da conclusão, tentativa de sobreposição, encerramento e conteúdo inválido. As 79 verificações passaram tanto sem janela quanto em Vulkan. Uma segunda bateria com modelos de 4.096 a 349.200 triângulos e 11 direções de vento confirmou a geometria visual, os painéis, os contatos e a balança em 220 verificações.

| Triângulos no STL binário | Memória adicional síncrona | Memória adicional assíncrona |
| ---: | ---: | ---: |
| 4.096 | 1,95 MiB | 1,26 MiB |
| 36.864 | 14,95 MiB | 8,69 MiB |
| 147.456 | 58,69 MiB | 33,66 MiB |
| 349.200 | 138,68 MiB | 79,41 MiB |

A tabela mede a variação de `OS.get_static_memory_usage()` após a instalação em uma execução sem renderização, com a menor malha após aquecimento. O pico durante a conversão e a memória de vídeo ficam fora desses números. O tempo total pode aumentar. Por exemplo, um OBJ de 349.200 triângulos passou de 3,01 para 3,66 s nesse ensaio.

Em outra execução com a cena 3D isolada, câmera em movimento, indicador de progresso e Vulkan a 1.600 × 900, o STL de 349.200 triângulos abriu em 1,22 s. A cena exibiu 606 quadros com p95 de 14,50 ms e máximo de 18,52 ms. No OBJ equivalente, foram 3,06 s, 1.398 quadros, p95 de 14,03 ms e máximo de 18,43 ms. A instalação na cena levou 3,58 e 6,90 ms, respectivamente. Um cancelamento durante a leitura do OBJ levou 8,47 ms e outro no preparo final do STL levou 63,95 ms. O trabalhador verifica o pedido por blocos e entre operações nativas, que podem demorar para retornar. A troca de arquivo aguarda o encerramento da tarefa anterior.

Em 36 trocas de montagem testamos o fluxo oculto, o cálculo em andamento, a sonda, a substituição direta e o retorno ao treinador. A geometria antiga foi liberada quando deixou de ser necessária. As 18 comparações salvas conservaram a superfície de referência e reproduziram em bytes os 1.098 registros das varreduras. Em oito ciclos completos de pausa, retomada e saída com gravação ativa, a contagem de nós e recursos após fechar o laboratório permaneceu estável. O fechamento levou 10,46 ms na mediana. No ensaio integrado do leitor, as três aberturas bem-sucedidas exibiram a nova montagem sem traçados da anterior desde a primeira atualização.

### Importação de GLB no túnel

O GLB do PT-SDV, com 152.196 triângulos, podia deixar a interface sem resposta por quase meio segundo. A hipótese era distribuir a preparação da malha por várias atualizações, mantendo a geometria da balança idêntica à que o Godot desenha. O caminho de abertura pelo painel e por arraste usa essa divisão para arquivos acima de 100 KiB, até o limite de 64 MiB. A API síncrona continua disponível para os ensaios que precisam do retorno imediato da função.

O primeiro trabalho valida o GLB, conserva apenas os campos aceitos e prepara os recursos privados. A conversão para a malha final ocorre na tela principal, com conferência do prazo de 4 ms entre recursos e superfícies. O segundo trabalho centraliza os triângulos e prepara a balança e, quando houver, a ficha aerodinâmica rígida. Somente a tela cria e instala os nós, como orienta a [documentação de tarefas e renderização do Godot](https://docs.godotengine.org/en/stable/tutorials/performance/thread_safe_apis.html). A versão que lia posições diretamente de `ImporterMesh` foi descartada porque a representação de desenho podia arredondar as coordenadas de outro modo.

O GLB articulado conserva o documento validado para a montagem de suas dobradiças na tela. O limite de 5.200 triângulos vale para esse caso. Uma ficha sem dobradiças permite malhas maiores. No PT-SDV de teste com uma ficha rígida, a instalação na tela consumia 308,03 ms por recalcular a geometria e a linha sustentadora. Preparando a ficha no segundo trabalho, consumiu 0,59 ms. Repetindo com rotação oblíqua, passou de 341,24 para 0,36 ms. Os 746 testes da ficha incluíram forças, momentos, escala, centro de gravidade e identidade.

O prazo de 4 ms é verificado entre operações nativas, nunca durante uma delas. Em um GLB sintético de 349.200 triângulos numa única superfície, criar a malha e ler os dados no mesmo quadro levou 20,80 e 12,80 ms nas duas execuções de referência. Separar as etapas sempre que a primeira esgotou o prazo resultou em máximos de 6,97 e 8,31 ms. Os quatro ensaios foram feitos sem renderização, em ordem ABBA. Um pedido de cancelamento mantém a instalação anterior. O painel aguarda o trabalho em curso antes de aceitar o arquivo seguinte. Encerrar o jogo durante uma operação nativa também aguarda seu retorno.

O ensaio `CAD_IMPORT` passou a incluir o GLB grande, o planador articulado, uma ficha rígida, verificações da identidade de cada montagem, quatro momentos de encerramento ou cancelamento e o tratamento de arquivo truncado. Em ensaios complementares, 254 comparações cobriram hierarquias com pais rotacionados, instâncias de uma malha comum, nós fora da cena ativa, transformações oblíquas, materiais e 16 casos de arquivo inválido. Os dois caminhos devolveram os mesmos avisos.

Em processos separados, sem cena de voo nem GPU, medimos a memória estática do Godot acima do valor anterior à leitura. O pico vem de `OS.get_static_memory_peak_usage()`. A outra coluna usa `OS.get_static_memory_usage()` um quadro depois de instalar o modelo.

| Modelo | Pico síncrono → em lotes | Instalação síncrona → em lotes |
| --- | ---: | ---: |
| PT-SDV, 152.196 triângulos | 78,91 → 45,10 MiB | 55,30 → 29,50 MiB |
| Superfície única, 349.200 triângulos | 260,19 → 260,40 MiB | 135,00 → 75,92 MiB |

Na superfície única, o pico durante a leitura permaneceu em torno de 260 MiB. Após abrir, a versão em lotes evita manter uma segunda árvore de colisão junto à malha visual. Depois de liberar o modelo ficaram entre 0,31 e 0,54 MiB acima da leitura inicial nos quatro processos.

#### Abertura em Vulkan

Usamos Vulkan, 1.600 × 900, qualidade 1, linhas densas e bancada pausada. Antes de cada teste voltamos ao planador. Por modelo alternamos abertura síncrona e arraste para o painel na ordem ABBA. Os tempos de parede vão do pedido ao primeiro quadro com a montagem. As faixas abrangem as duas passagens. O p95 informado é o maior das duas passagens em lotes.

| GLB | Síncrono, um quadro | Total em lotes | Quadros nos dois ensaios em lotes | p95 em lotes | Pior quadro em lotes |
| --- | ---: | ---: | ---: | ---: | ---: |
| Piloto | 126–156 ms | 154–170 ms | 104 | 14,24 ms | 15,21 ms |
| Destroços | 200–238 ms | 238–299 ms | 169 | 10,95 ms | 21,32 ms |
| PT-SDV | 496–545 ms | 654–672 ms | 399 | 12,78 ms | 14,57 ms |
| PT-SDV com ficha rígida de teste | 512–607 ms | 578–760 ms | 391 | 13,06 ms | 18,12 ms |
| Superfície única, 349.200 triângulos | 1.154–1.252 ms | 1.277–1.340 ms | 908 | 13,10 ms | 25,61 ms |

A interface ficou disponível durante a leitura, ao custo de mais tempo total. Oito dos 1.971 quadros excederam 16,67 ms. As 60 verificações de estado, geometria e cargas passaram. A ficha rígida foi montada só para medir o leitor, sem valor de calibração para o PT-SDV.

Em três sessões adicionais, cancelamos por teclado ou controle, reabrimos o arquivo e interrompemos uma coluna do mapa. Depois trocamos de plano durante uma comparação e repetimos o corte com a base anterior. As 55 verificações passaram. Os 102 lotes de planta consumiram até 7,17 ms de CPU, com p95 de 6,84 ms. Nenhuma balança, tarefa ou nó adicional permaneceu ao final. O retorno normal ao menu levou 0,34 e 0,55 ms. Forçar o fechamento da bancada por código durante a leitura inicial levou 139 ms até o trabalhador terminar.

### Identidade da montagem e custo por pose

O identificador da instalação usa a geometria neutra completa. As dobradiças e a ficha também entram nessa identificação. Isso distingue dois corpos com a mesma caixa, sem registrar o caminho do arquivo. O código de uma nova pose entra em `geometry_id` da nova balança, enquanto `setup_id` continua associado à instalação original.

Para saber se compensava pular o cálculo nas mudanças de comando, comparamos 180 pares em ordem alternada no planador de 2.824 triângulos. A mediana de `configure` passou de 1,728 para 1,760 ms. A diferença pareada foi de 0,033 ms. Em 100 amostras, o p95 de `set_controls` completo foi de 2,026 ms. O cálculo isolado de `hash(faces)` levou 0,046 ms na mediana e 0,057 ms no p95. Incluir a lista de dobradiças na instalação levou 0,013 ms na mediana.

Nas malhas rígidas, a assinatura é calculada durante a leitura. O piloto de 42.796 triângulos levou 0,673 ms na mediana e o PT-SDV de 152.196 triângulos levou 2,245 ms, com p95 de 2,577 ms. Foram 824 verificações sem diferenças nas placas, nas normais ou na identificação esperada. Mantivemos o cálculo por pose. O ensaio de importação exige as mesmas identidades nas rotas síncrona e em segundo plano.

## Planador com linha sustentadora

A linha sustentadora calcula as cargas do planador a cada passo. A grade geométrica fornece a área projetada e o desvio do escoamento. A hipótese foi aplicar a tolerância de direção em cada avaliação e reconstruir a grade apenas na primeira leitura, preservando até as sequências com variações angulares próximas de 10⁻⁶ rad. Adiar também o teste da tolerância poderia selecionar outra direção.

O teste rápido `perf_tunnel.gd` compara área, direção, profundidade e desvio com a projeção imediata. Inclui vento zero, consulta direta, cópia do campo, leitura da balança e retorno ao modo de pressão. A comparação de desempenho usou 20 poses, oito sequências por pose e quatro instâncias em ordem alternada, duas da referência e duas com a mudança. Duas poses adicionais aqueceram o teste. Os valores abaixo são as medianas de uma instância de cada versão, em milissegundos.

| Operação | Projeção imediata | Sob demanda |
| --- | ---: | ---: |
| Uma nova direção, sem consultar a grade | 1,492 | 0,244 |
| Uma nova direção e cópia do campo | 1,497 | 1,476 |
| Uma nova direção e leitura para CSV | 1,509 | 1,490 |
| Quatro ajustes sucessivos e cópia final | 5,867 | 2,178 |
| 16 passos a direção constante | 0,221 | 0,154 |

As 2.024 verificações incluíram as cargas, os estados para CSV e 5.192 trajetórias sem divergências. A consulta direta retornou a área atual nas 176 sequências, inclusive o aquecimento. O ganho aparece principalmente quando o piloto ajusta várias vezes o vento entre duas consultas. Se o mapa, as linhas ou o CSV exigirem cada direção intermediária, o custo da projeção permanece na primeira leitura de cada uma. Remover a integração de pressão da grade economizou cerca de 5% em outro protótipo, à custa de manter dois caminhos de redução das células. A implementação conserva a mesma redução nos dois modos.

Outra bateria comparou duas cópias de `planador.glb` com 2.824 triângulos, uma delas sem `asset.extras.sdv_aero`. Foram 36 poses com os quatro comandos, a 32 m/s, incidência entre −14° e 26° e azimute entre −0,22 e 0,22 rad. As posições das peças coincidiram e as cargas variaram entre os dois modelos em todas as poses. Nenhum dos 510.428 segmentos atravessou a superfície. Com a linha sustentadora, a mediana para mover as peças e avaliar a balança foi 2,28 ms e o p95 do passo estável ficou em 16 µs. O campo com circulação requer mais trabalho. Com a grade já disponível, a mediana da integração em série passou de 2,90 para 6,92 ms no modo normal e de 9,20 para 22,39 ms no denso. As linhas são calculadas fora do passo de física.

## Série integral do ocupante

A hipótese foi preservar os picos entre dois estados da caixa-preta, com um custo inferior a 1 ms no p95 do passo completo. O ensaio compara o voo com sensores e sem sensores em cópias independentes. Cada cópia também percorre a rota com e sem gravação. Os comandos são os mesmos a 120 Hz. O teste verifica a repetição do voo em cada modo e compara todos os campos comuns dos estados completos entre as duas versões.

A caixa-preta continua guardando os comandos de voo a 120 Hz e estados completos a 4 Hz. O [anel do ocupante](../game/play/occupant_trace.gd) recebe 54 valores de 32 bits no início e a cada passo. São seis conjuntos de acelerações nos três eixos e temperatura, condições da cabine, esforço no pescoço, indicadores de carga e exposição, estado, causa, máscaras e seis doses térmicas. O instante deriva do índice do passo. A série serve para a análise do jogo e não para diagnóstico.

O anel normal tem 14.520 posições e ocupa 3.136.320 bytes. A margem de um segundo permite descartar amostras antigas junto com os marcos inteiros do gráfico. Ao assumir o controle na revisão, o limite final recua até o cursor antes de aceitar novos comandos. Após acidente o primeiro limite é de 60 s, com extensão condicional descrita abaixo. O arquivo `pt-sdv/5` guarda só o intervalo disponível em ordem temporal. Arquivos de outras versões não passam na verificação de modelo. Antes de alterar o voo em andamento, o leitor confere frequência, comprimento, finitude, temperaturas, pressões, códigos e máscaras.

```powershell
& .\.engine\Godot_v4.8-stable_win64_console.exe --headless --path game --script res://tests/occupant_trace.gd -- --test
& .\.engine\Godot_v4.8-stable_win64_console.exe --headless --path game --script res://tests/perf_checkpoint.gd -- --test
```

O ensaio `OCCUPANT_TRACE` inclui o instante inicial, a volta do anel, a ramificação durante a escrita em segundo plano, dados inválidos, o corte após acidente e a restauração do voo. A série de arquivos locais passou em 649 verificações, inclusive no trecho com 14.471 passos. O ensaio da caixa-preta reproduziu 1.591 verificações. A comparação dos métodos de captura incluiu 3.017 estados completos e quatro arquivos.

### Custo por passo

Foram 161.280 passos cronometrados em seis rotas, quatro combinações por rota, sete séries de 960 passos após um aquecimento, alternando a ordem a cada passo. A corresponde ao voo anterior à instrumentação. B inclui o ocupante e a gravação integral antes da otimização da leitura local. Os valores são p95 em microssegundos. Outras tarefas estavam em execução no computador. A comparação de interesse é entre colunas da mesma linha.

| Percurso | A sem gravar | B sem gravar | A gravando | B gravando |
| --- | ---: | ---: | ---: | ---: |
| Externa | 156 | 182 | 180 | 223 |
| Cabine | 158 | 183 | 166 | 200 |
| Rasante | 150 | 177 | 164 | 197 |
| Impacto | 234 | 259 | 240 | 273 |
| Ruptura | 122 | 145 | 141 | 168 |
| Mergulho | 164 | 192 | 184 | 218 |

A diferença mediana pareada com a série integral variou de 18 a 31 µs. Os 1.848 controles de repetibilidade e equivalência passaram. Uma medição anterior, com o ocupante salvo apenas nos estados completos, mostrou que agrupar 45 valores sintéticos em um `PackedFloat64Array` custaria 164.508 bytes brutos adicionais em 447 estados. Esse método omitiria 29 dos 30 instantes entre capturas completas. A série independente mantém as amostras necessárias para o gráfico e a exportação.

Em uma segunda comparação, as duas versões já usavam a série completa e o índice por pulso. A variante calculou uma vez por passo os termos comuns aos seis sensores e evitou criar uma lista no registro de eventos. Em 161.280 passos, a mediana pareada caiu 2 µs nas seis rotas, com gravação ativa ou desligada. Com gravação o p95 caiu de 184 para 180 µs na externa, de 173 para 168 µs na cabine, de 161 para 158 µs no rasante, de 247 para 246 µs no impacto, de 176 para 173 µs na ruptura e de 188 para 185 µs no mergulho. As 1.896 verificações mantiveram a série, os estados e os bytes finais idênticos.

### Memória e CSV

O ensaio usou os comandos da demonstração até o fim e conservou o último comando até completar 120 s. Foram 14.401 amostras incluindo a inicial e 481 estados completos. A variação da memória estática medida no processo passou de 13,16 para 16,62 MiB. Antes da compressão, o conteúdo do arquivo passou de 6.445.372 para 9.870.632 bytes. Após Zstd, passou de 519.256 para 1.829.905 bytes. Os limites são 32 MiB e 12 MiB, respectivamente. O tamanho compactado depende da trajetória e das avarias. Nos 14.400 passos de reprodução, os seis módulos de aceleração recuperados coincidiram com as medições da simulação.

O botão de exportação copia apenas a janela disponível. Um trabalhador escreve um arquivo temporário e publica o CSV em `user://ensaios` após completar todas as linhas. A tarefa usa uma cópia particular e não reposiciona nem avança a simulação. O jogo aguarda a conclusão ao sair. O arquivo contém o índice absoluto, o instante em segundos, os 54 canais e os nomes do estado e da causa em português. As acelerações estão em múltiplos de g padrão. Os nomes das colunas indicam K, Pa, mg/m³, W/m², N, N·m ou s quando aplicável.

Na demonstração com 13.398 amostras, o início da tarefa levou 0,625 a 0,789 ms e a exportação completa de 0,543 a 0,699 s em três repetições. O resultado ocupou 9.681.351 bytes. O maior erro absoluto na releitura dos 723.492 valores numéricos foi da ordem de 10⁻¹⁴. A caixa-preta permaneceu no mesmo instante e com o mesmo estado.

O trabalhador também libera a série privada ao terminar, mesmo que o relatório continue fechado ou a escrita falhe. A hipótese foi eliminar a retenção de até 6.246.720 bytes por uma exportação concluída sem aguardar outra consulta da interface. Antes de recolher a tarefa, o teste conferiu que a cópia estava vazia tanto após gravar 962 amostras quanto após tentar usar um arquivo existente como pasta. As duas verificações falharam na versão anterior e passaram na revisão, que preservou o arquivo anterior e completou 4.077 verificações.

### Coerência e tempo de abertura

O ensaio alterou um canal por vez no passo 600, preservando o formato e os limites isolados. O gráfico podia divergir do estado reproduzido. A leitura passou a reconstruir a linha de 54 valores a partir de cada estado completo, usando o mesmo arredondamento da gravação e uma instância independente do ocupante. O carregamento para antes de alterar a partida se houver diferença. A conferência cruzada cobre os instantes a 4 Hz. As amostras intermediárias recebem a checagem de limites e integridade da série. Para conferir cada instante contra a simulação seria preciso reproduzir o voo.

A leitura também verifica o tipo da frequência antes da comparação, inclusive para rejeitar texto sem erro de execução. O ensaio `OCCUPANT_TRACE` chegou a 4.024 verificações com os 54 canais alterados individualmente e frequências de tipo e valor incorretos. Os 649 testes de arquivo e a leitura da demonstração permaneceram válidos. Nessa etapa os ensaios ainda usavam o modelo `pt-sdv/4`.

A primeira otimização calculou os tipos esperados uma vez por arquivo e repôs os comandos por cópias de blocos contíguos. O objetivo era melhorar a mediana de abertura do voo completo mantendo os bytes do anel. Nas 216 comparações, com até 14.519 passos, deslocamentos de origem e voltas do anel, o vetor de comandos ficou idêntico. Para intervalos de ao menos 14.400 passos, a mediana da reposição passou de 12,237 para 0,484 ms. Na mistura com intervalos de 1 a 959 passos, a mediana passou de 0,161 para 0,611 ms por causa da alocação do anel completo.

Na demonstração com 447 estados e 13.398 amostras, nove pares alternados após aquecimento mediram o método anterior à extensão condicional.

| Operação | Mediana antes / depois em ms | p95 antes / depois em ms |
| --- | ---: | ---: |
| Validar os dados decodificados | 153,254 / 115,649 | 167,369 / 136,028 |
| Abrir, validar e instalar o voo | 224,774 / 177,391 | 241,551 / 197,858 |

A abertura do arquivo continua síncrona. Os tempos só se aplicam à entrada em uma gravação. Eles não se repetem no passo de voo, na navegação do cursor ou na atualização do gráfico.

### Desfecho tardio após acidente

A hipótese foi reter o instante da colisão e a evolução do ocupante sem ampliar o anel durante o voo normal. O primeiro minuto usa as mesmas 14.520 posições. Ao completar 60 s do acidente, verifica-se a inconsciência, a presença de radiação térmica e o aumento das doses de carga, privação, fumaça, imersão, frio ou calor. Um desfecho já registrado ou uma lesão estável sem exposição não estende o intervalo.

Quando há risco, o limite passa para 180 s após o acidente. O minuto anterior permanece disponível, com até 119 passos extras pelo alinhamento a segundos inteiros. O anel ampliado de 28.920 posições usa 6.246.720 bytes para os sensores. O acréscimo de comandos e sensores ocupa 3,96 MiB. A origem temporal dos blocos evita girar novamente os dados na abertura, na expansão e na retomada. A prática antes do acidente volta à janela normal de 120 s. O leitor da versão atual exige `pt-sdv/5` e só permite a extensão se a série comprovar o risco no fim do primeiro minuto. Continuam valendo os limites de 32 MiB brutos e 12 MiB compactados.

Em 20 pares por cenário, a realocação única passou de 4,52 para 3,58 ms na mediana com acidente logo após a partida e de 8,90 para 7,45 ms após a volta do anel. Os p95 atuais foram 5,60 e 12,57 ms. As 2.998 verificações de origem, leitura e retomada passaram. Em uma comparação separada com o gravador sem extensão, 161.280 passos das seis rotas resultaram em 1.896 verificações exatas. Nas seis rotas, a mediana da diferença pareada de tempo com gravação foi 0 µs. A variação de p95 ficou entre −2 e +1 µs.

O caso de jogo usa o toque a 14 m/s com a pressão de referência em 12.000 Pa. O acidente ocorreu no passo 2. A privação acumulada levou ao desfecho do piloto no passo 18.660, a 155,500 s. A gravação chegou ao passo 21.602. Abrir, buscar um passo antes, avançar, sair da revisão e praticar antes do acidente preservou os estados esperados. O teste `OCCUPANT_TRACE` chegou a 4.073 verificações, inclusive o CSV dos três instantes em torno do desfecho. Reiniciar o voo preserva a exportação pendente sem esperar por ela. A mensagem de conclusão pertence só ao voo que solicitou o CSV.

| Medida | Toque na pista | Janela máxima com sinais sintéticos |
| --- | ---: | ---: |
| Amostras / estados completos | 21.603 / 721 | 28.920 / 964 |
| Bytes brutos / arquivo em disco | 17.730.944 / 2.868.099 | 19.476.480 / 192.738 |
| Pico de memória durante gravação em MiB | 34,29 | 31,42 |
| Pico com dois voos durante reabertura em MiB | 104,01 | 91,34 |
| CSV em bytes | 16.905.377 | 10.677.353 |
| Lançamento / conclusão do CSV em ms | 1,23 / 1.268 | 1,68 / 1.131 |

Os picos são da memória estática do motor acima da cena de teste. O ensaio de abertura conservou simultaneamente o original e a cópia. A janela sintética testa os limites do anel. Sua repetição favorece a compressão. Nos dois CSV completos o cursor permaneceu fixo e o maior erro absoluto na releitura dos canais foi de aproximadamente 1,1 × 10⁻¹³.

No ensaio de tamanho com a janela máxima, oito peças separadas e 17 eventos de impulso repetidos nos estados posteriores à colisão, o arquivo bruto chegou a 27.328.080 bytes, abaixo dos 33.554.432 permitidos. O ensaio conservou os 13 controles de conteúdo, leitura e retomada de prática. Esse resultado não determina um tamanho máximo para combinações diferentes de eventos.

## Custo da empenagem no voo

A hipótese foi que usar a velocidade local no estabilizador e na deriva e redistribuir a reação axial também nas asas poderia tornar o estol caro ou introduzir uma interrupção do movimento horizontal. A meta foi manter os passos de 1/120 s, o erro dos impulsos linear e angular abaixo de 0,00001 m/s e 0,00001 rad/s por passo, respectivamente, e verificar a recuperação sem forçar uma velocidade horizontal mínima.

As duas versões da [aerodinâmica](../game/sim/aero.gd) rodaram lado a lado na mesma versão de `Flight.step`, com o [ambiente de ensaio](../game/tests/sim_env.gd) sem vento e altura inicial de 1.400 m. A ordem foi alternada a cada passo e invertida entre repetições. Cada linha reúne quatro repetições após o aquecimento. Em cruzeiro foram 16 s sem comando. A cabrada manteve arfagem máxima por 10 s. No ensaio cruzado os comandos foram +0,77 de arfagem, +0,68 de rolagem e −0,70 de guinada por 7 s. Cada manobra terminou com 8 s após soltar o comando. A tabela mede apenas o cálculo do passo em série, sem esperar pela apresentação.

| Condição | Pares de passos | p95 anterior | p95 com a nova empenagem | Menor velocidade horizontal atual |
|---|---:|---:|---:|---:|
| Cruzeiro assistido, 107 KIAS | 7.680 | 135 µs | 137 µs | 59,47 m/s |
| Cabrada manual, 85 KIAS | 8.640 | 124 µs | 127 µs | 9,33 m/s |
| Cabrada assistida, 65 KIAS | 8.640 | 170 µs | 172 µs | 27,60 m/s |
| Comandos cruzados, 85 KIAS | 7.200 | 121 µs | 123 µs | 0,87 m/s |
| Cabrada manual sem motor, 65 KIAS | 8.640 | 121 µs | 123 µs | 14,33 m/s |

A mediana do aumento por par variou de 1 a 2 µs. Com as duas simulações chamadas no sinal de física do motor a 120 Hz, mais 1.440 pares deram p95 de 0,737 ms no cruzeiro e 0,685 ms na cabrada manual com a versão nova. O intervalo entre chamadas do motor oscilou. Os 8,33 ms por passo de simulação permaneceram fixos.

As versões repetiram os respectivos estados a cada 30 passos nas quatro passagens. As trajetórias das duas versões já diferiram no primeiro passo, uma razão para identificar o modelo nas gravações. As cinco condições mantiveram os mesmos instantes de entrada e saída do estol. Os maiores resíduos de velocidade e rotação foram 4,4 × 10⁻⁶ m/s e 6,1 × 10⁻⁸ rad/s. Na recuperação sem motor, a energia específica diminuiu em todos os passos. A cabrada assistida permaneceu fora do estol.

Nos comandos cruzados, aos 11,55 s a atitude de arfagem chegou a −87,59° e a velocidade vertical foi −62,74 m/s no ponto de menor velocidade horizontal. A maior mudança horizontal por passo em toda a manobra foi 0,1623 m/s. Esse caso permite investigar uma passagem quase vertical sem atribuir a ela uma perda instantânea de velocidade.

Também testamos reutilizar valores escalares e referências tipadas no cálculo. Em 40.890 verificações a variante coincidiu byte a byte com os resultados amostrados. A mediana caiu só 1 µs por passo e o p95 não melhorou de forma consistente. Mantivemos a versão com os cálculos explícitos.

## Indicação de trajetória em voo

Na RTX 3070 Laptop, Vulkan a 1.600 × 900, qualidade 1 e `--fixed-fps 60`, cada rota do jogo aqueceu 300 quadros e reiniciou para a medição de 480 quadros. Três pares alternaram a indicação de trajetória com o painel básico, mantendo os sensores e a caixa-preta ativos. As 186 verificações incluíram estados da aeronave, colisões, transformações da câmera, série do piloto e todos os estados completos. O objetivo foi preservar esses resultados e manter o p95 do quadro abaixo de 16,67 ms.

| Rota | Quadro p95 básico → trajetória em ms | GPU p95 básico → trajetória em ms | Chamadas medianas | Marcador em 480 quadros |
| --- | ---: | ---: | ---: | ---: |
| Externa | 5,182 → 4,553 | 3,136 → 3,123 | 774 → 793 | 480 |
| Cabine | 4,809 → 5,708 | 3,901 → 3,964 | 696 → 696 | 0 |
| Rasante | 4,136 → 4,492 | 3,182 → 3,180 | 943 → 962 | 480 |
| Impacto | 4,684 → 5,613 | 3,088 → 3,075 | 874 → 874 | 167 |

A tabela usa a mediana dos três percentis. A cabine não exibe o marcador e serve de controle. A diferença do tempo de quadro completo oscilou até nesse controle. A camada acrescentou 19 chamadas nas duas rotas de exibição contínua. Em 11.520 imagens houve uma acima de 16,67 ms, na cabine com painel básico, de 18,652 ms. A colisão ocorreu no mesmo passo nas seis passagens de impacto.

## Revisão do voo e do piloto

A hipótese foi que a consulta do histórico a 120 Hz preservaria o cursor, os estados físicos e os comandos de câmera, com p95 de quadro abaixo de 16,67 ms. Na mesma máquina, resolução e qualidade do ensaio de trajetória, a demonstração `pt-sdv/4` foi aberta uma vez. A reprodução percorreu duas vezes cada combinação de câmera e painel. Cada repetição teve 300 quadros de aquecimento e 480 de medição. Na externa e na cabine o teste começou no passo 480 e terminou no 1.440. Na inspeção, o comando do 61º quadro recuou o cursor e acionou a câmera lenta de impacto. Essa rota terminou no passo 718.

A tabela mostra a média dos dois p95 em milissegundos. T exibe os dados do voo e P os sensores do piloto.

| Câmera | Sem painel | T | P | Chamadas medianas sem painel / T / P |
| --- | ---: | ---: | ---: | ---: |
| Externa | 6,72 | 8,90 | 9,86 | 886 / 976 / 976 |
| Cabine | 9,28 | 9,26 | 10,41 | 670 / 760 / 760 |
| Inspeção do impacto | 8,66 | 9,26 | 9,24 | 558 / 647 / 647 |

O maior p95 individual foi 12,396 ms. Em 8.640 imagens houve duas acima de 16,67 ms, ambas na primeira passagem em câmera externa com T. O máximo foi 43,284 ms. As seis trocas para inspeção levaram entre 4,259 e 6,535 ms no comando e entre 9,544 e 15,676 ms no quadro completo. Houve variação grande entre as passagens, inclusive sem painel. As diferenças pequenas entre T e P precisam de mais repetições para estimar seu custo isolado.

As 162 verificações passaram. Cada quadro preservou a posição do cursor, posição e velocidade do avião, rotação, orientação e câmera da referência. A amostra de carga na cabeça e no tórax coincidiu com o valor reproduzido em todas as 17.280 leituras. O estado completo final e a série gravada permaneceram iguais. A janela do piloto incluiu os 241 instantes dos dois segundos exibidos.

### Histórico de velocidade do centro de gravidade

A meta foi extrair o histórico de 4 Hz em menos de 1 ms no p95, sem restaurar estados ou mover o cursor. O gráfico lê, em cada quadro salvo, a velocidade de O, a orientação, a velocidade angular e a posição local do centro de gravidade. Usa a mesma expressão do HUD de trajetória, `v_C = v_O + R (ω × r_C)`. Quando o braço é zero, basta a velocidade de O. A comparação entre dois instantes usa os valores dos passos de 120 Hz escolhidos pelo jogador.

Três históricos sintéticos com 964 estados cada cobriram o limite da gravação prolongada. Após seis aquecimentos, foram 90 extrações por histórico. O p95 ficou em 0,433 ms com o centro de gravidade em O, 0,527 ms com deslocamento após o primeiro minuto e 0,507 ms com deslocamento em todos os pontos. Com 135 kg de carga a diferença instantânea de velocidade chegou a 0,449 m/s. Os 11.568 bytes da curva coincidiram com as leituras diretas de `Flight.cg_velocity()` e os estados salvos e o cursor permaneceram intactos nas 588 verificações da confirmação.

### Seletor de exemplos e abertura da gravação

A hipótese foi reduzir as buscas repetidas ao abrir a revisão e confirmar que mudar o exemplo em destaque exigia apenas a prévia. O teste por CPU usou o menu do jogo sem renderizador, com arquivos de teste em diretório isolado. Em 60 aberturas, o p95 da biblioteca foi 0,312 ms com os espaços de gravação vazios e 0,585 ms com os seis ocupados. Cada exemplo foi selecionado 120 vezes. O p95 de mudar a seleção ficou entre 0,141 e 0,350 ms. O seletor lê o cabeçalho e a descrição breve.

Ao confirmar, o arquivo inteiro precisa ser lido, descompactado e validado. A comparação alternou quatro caminhos em seis ciclos pelos quatro exemplos, descartando o primeiro ciclo para aquecimento. A tabela traz as medianas em milissegundos. A coluna de preparação sob demanda mostra a espera total entre a confirmação e a revisão pronta. A última coluna exclui os 200 ms de destaque antes do início de uma preparação antecipada.

| Exemplo | Original | Busca direta | Sob demanda, instalação / total | Antecipada, instalação / total |
| --- | ---: | ---: | ---: | ---: |
| Pedra no céu | 132,3 | 121,4 | 21,2 / 154,4 | 18,0 / 151,2 |
| Mergulho quase vertical | 28,1 | 29,9 | 9,7 / 42,8 | 8,8 / 49,5 |
| Fumaça na cabine | 68,3 | 62,9 | 10,7 / 90,0 | 10,4 / 93,6 |
| Impactos sucessivos | 128,2 | 125,4 | 19,7 / 136,2 | 23,3 / 140,2 |

Os dois protótipos assíncronos usaram uma sessão independente para validar os dados e mantiveram as buscas na simulação principal. O antecipado reconferiu a origem, o cabeçalho e os bytes do conteúdo comprimido. O ensaio de trocas rápidas passou em 51 verificações, inclusive arquivo substituído, removido ou alterado após a leitura. Dezesseis trocas com 45 ms de intervalo não iniciaram nenhuma decodificação. Uma seleção estável reteve de 3,82 a 19,16 MiB além da memória inicial e descartar o resultado anterior levou até 14,1 ms. A versão distribuída conserva a leitura síncrona. Isso evita manter outra gravação decodificada e conserva o tempo de abertura total menor. Ainda pode haver uma pausa perceptível ao confirmar.

A revisão passou a ir diretamente ao instante escolhido. Se houve travessia da asa, primeiro recupera o contato para a inspeção. Comparando os quatro exemplos na ordem da tabela, as buscas caíram de 5, 5, 4 e 6 para 3, 3, 2 e 3. Os passos reexecutados passaram de 77, 29, 43 e 94 para 43, 29, 26 e 47. As 288 verificações do ensaio alternado passaram. A repetição com o código integrado também conferiu os quatro arquivos como gravações locais. Os bytes do estado inicial, retorno, câmera, comandos, contato e amostras coincidiram nos oito caminhos. O [teste da biblioteca](../game/tests/archive_play.gd) confere a preservação do fim de cada voo e a reabertura do instante escolhido.

### Validação na leitura

A hipótese seguinte foi diminuir a pausa síncrona preservando todos os limites e as regras do arquivo. O teste separou a validação dos custos de decodificar e instalar a gravação. A versão integrada tipa a série de comandos, resolve uma vez as colunas de vetores que precisam de inspeção adicional e preserva em `Occupant.valid_field` a validação dos sensores. Os estados e as máscaras têm limites próprios. Um valor escalar comum é verificado diretamente quanto à finitude.

Em 132 execuções alternadas com o caminho original e duas variantes, a redução mediana pareada do tempo de validação da versão escolhida foi 22,5% na Pedra, 19,5% no Mergulho, 12,5% na Fumaça e 25,0% na Queda. Em uma segunda comparação, a decisão da versão integrada coincidiu com a anterior nas 1.258 entradas, incluindo 1.152 rejeições e 106 aceitações. O ensaio variou os tipos de cada campo, o tamanho dos vetores, valores não finitos, índices, comandos e amostras dos 54 canais. Os testes permanentes incluem um comando não finito na última posição e um pico de temperatura inválido no estado completo.

### Arraste na revisão

Para verificar a resposta do cursor, cada um dos quatro exemplos recebeu 240 movimentos distribuídos pela linha do tempo e outros 240 em passos de 1/120 s perto do instante inicial da apresentação. O ensaio usa o menu e a entrada do mouse do jogo, com Vulkan em 1.600 × 900 na qualidade 1, sem sincronização vertical. O tempo de quadro inclui a entrada, o salto e o desenho. Cada versão passou nas 1.955 verificações. A amostra fornece uma comparação local de duas execuções consecutivas.

A hipótese era evitar a reconstrução dos primeiros passos de um intervalo já percorrido sem omitir comandos ou eventos. O [gravador](../game/play/recorder.gd) aproveita uma busca anterior apenas ao avançar ou repetir um instante nos mesmos 0,25 s entre estados salvos. Ao recuar, atravessar esse limite ou sair de uma reprodução que avançou, restaura o estado completo. A busca direta continua reconstruindo a partir do arquivo. Cada série de 240 avanços finos passou de 3.480 passos e 240 restaurações para 231 passos e 8 restaurações.

| Exemplo | Quadro p95 antes, avanço fino | Quadro p95 depois, avanço fino | Quadro p95 antes, linha inteira | Quadro p95 depois, linha inteira |
|---|---:|---:|---:|---:|
| Pedra | 11,22 ms | 7,60 ms | 14,02 ms | 14,07 ms |
| Mergulho | 11,39 ms | 7,70 ms | 11,39 ms | 10,25 ms |
| Fumaça | 12,71 ms | 8,65 ms | 13,45 ms | 13,76 ms |
| Queda | 17,69 ms | 9,96 ms | 13,69 ms | 13,24 ms |

Nos 960 quadros de avanço fino houve 21 acima de 16,67 ms antes e nenhum depois. Na linha inteira ainda houve cinco, com máximo de 21,51 ms. A comparação de 2.680 resultados em CPU confirmou igualdade byte a byte no modelo, comando, câmera, pose, eventos e retorno. O [teste da biblioteca](../game/tests/archive_play.gd) repete a verificação ao sair do túnel, fechar o relatório do piloto e pausar após uma perfuração. Um ensaio complementar conferiu a fila de eventos ao atravessar três falhas manuais e a entrada na água, inclusive com meio passo pendente ao pausar.

Há pausas pontuais em outras ações. Nessas duas execuções, confirmar a abertura de uma gravação levou de 41 a 173 ms até o quadro desenhado. A primeira entrada no túnel levou de 185 a 219 ms, a segunda de 56 a 71 ms. A montagem de canópia ou planador levou de 42 a 75 ms. A varredura da canópia distribuiu 407 a 525 ms de trabalho por 61 quadros, nenhum acima de 12,31 ms.

### Custo de montar a canópia

A malha de tecido calcula a normal em cada ponto por diferenças finitas. Em cada gomo, os quatro painéis vizinhos podem ler o mesmo par de posição e normal. A nova [geração da calota](../game/aircraft/lab_model_canopy.gd) calcula uma grade de 7 × 12 por gomo e conserva a ordem dos triângulos. Na geração das cores, os três vértices sem sombreamento adicional recebem a cor linear diretamente. Os dados temporários são locais à geração.

A comparação de CPU alternou a ordem dos métodos em 24 pares após um par de aquecimento, montando também o planador entre as duas versões. O critério de aceitação foi igualdade em vértices, superfícies, cores, normais, células e cargas, com queda do p50 e p95 de construção. Passaram 125 verificações. O p50 de criação passou de 25,41 para 12,50 ms e o p95 de 31,06 para 13,46 ms. Da criação até a balança em equilíbrio a 6,1 m/s, o p50 passou de 46,08 para 34,67 ms e o p95 de 57,92 para 38,45 ms. Esses tempos excluem o painel e a renderização. O [teste de modelos](../game/tests/lab_model_test.gd) passou nas 929 verificações e registrou zero interseções em 291.221 segmentos.

Foi descartada a alternativa de substituir `Mesh.get_faces()` pelos vértices de construção. Os pontos diferiram em até 0,086 mm na extração desta malha, o suficiente para alterar a resposta numérica da grade.

### Forças em um intervalo da caixa-preta

**Hipótese.** A reprodução de um intervalo dispensa iniciar uma segunda gravação. Uma cópia dos comandos necessários deve bastar, incluindo o comando anterior ao estado inicial. A meta foi reduzir a memória do trabalhador e o tempo de preparação na interface, preservando todas as linhas, o arquivo e o cursor do usuário.

O [gravador](../game/play/recorder.gd) agora fornece `command_slice(first,limit)` com limite final exclusivo e cópia independente mesmo ao atravessar a borda física do anel. O arquivo completo usa a mesma rotina. A [análise de forças](../game/play/force_interval.gd) anexa o leitor ao estado privado do trabalhador sem iniciar a captura de comandos e de sensores. O cálculo do módulo horizontal em precisão dupla é o mesmo usado no [painel de comparação](../game/play/trajectory_delta.gd).

No ensaio de CPU, cada exemplo recebeu 18 pares de instantes próximos em ordem alternada. Variamos o caminho original, a preparação sem gravação e, por fim, a leitura parcial combinada com a preparação sem gravação. As medianas de preparação na interface incluem a cópia do estado e o agendamento do trabalho. O tempo interno de cópia é uma parte dessas medianas.

| Exemplo | Cópia dos comandos antes | Cópia depois | Preparação antes | Preparação depois |
|---|---:|---:|---:|---:|
| Pedra | 155 µs | 2 µs | 244 µs | 78 µs |
| Mergulho | 45 µs | 3 µs | 127 µs | 92 µs |
| Fumaça | 81 µs | 3 µs | 175 µs | 93 µs |
| Queda | 140 µs | 4 µs | 247 µs | 127 µs |

Após preparar o leitor, a alocação adicional medida pelo Godot passou de 4.228.328 para 20.696 bytes. Durante a integração da Pedra, a memória adicional medida desde a criação do leitor, incluindo a tabela de resultados, passou de 8.410.256 para 5.271.864 bytes. O tempo total dos voos completos variou nas duas direções. A maior parte continua sendo a própria simulação a 120 Hz, executada em segundo plano.

Para verificar a fidelidade, os quatro exemplos inteiros foram avaliados pelas duas versões. Coincidiram os 34.418 instantes com 49 campos por linha, e os arquivos CSV de cada par tiveram os mesmos bytes. Passaram 916 verificações. A variante integrada passou ainda por 600 intervalos simulados nas duas capacidades, 221 atravessando a extremidade do anel, e por um voo de 14.690 passos com duas falhas manuais e uma retomada de prática. As 1.273 verificações desse ensaio incluíram limites inválidos.

O [teste de forças](../game/tests/force_interval.gd) com `--test --all` conferiu ida, volta, cancelamento, divergência e releitura em pasta isolada. Foram 64 verificações válidas. O maior desvio de temperatura entre a repetição direta e o trabalhador foi inferior a 2 × 10⁻¹³ K. Não houve discrepância na velocidade do centro de gravidade. O [teste do gravador](../game/tests/recorder_test.gd) também compara a ordem, a independência do bloco e a rejeição de índices já descartados ou futuros.

### Fechar o túnel durante uma tarefa

A hipótese foi que a segunda pressão de Esc poderia devolver o controle imediatamente ao menu, mesmo com uma escrita ou um cancelamento em curso. A [janela de corte](../game/ui/tunnel_slice.gd) transfere à [raiz do jogo](../game/main.gd) apenas o identificador de cada trabalho e seus dados de cálculo ou exportação. A projeção recebe um pedido de interrupção. Uma gravação já iniciada termina normalmente. A raiz recolhe os resultados prontos entre quadros e aguarda os restantes ao encerrar o jogo. Na própria bancada, o aviso de sucesso só aparece após a publicação. Ao fechar a bancada, a confirmação ou o motivo da falha fica no registro do jogo e não aparece em outro ensaio.

O ensaio abriu a asa perfurada, solicitou o mapa e acionou Esc duas vezes, primeiro para fechar o mapa e depois para sair do túnel. O cronômetro mediu só o processamento do segundo comando, sem renderização. A meta foi manter a resposta abaixo de 16,67 ms com exportações idênticas e sem arquivos temporários abandonados. São observações pontuais na máquina de teste.

| Trabalho iniciado | Antes | Depois |
|---|---:|---:|
| CSV do corte, saída imediata | 92,38 ms | 0,45 ms |
| CSV e VTI, saída imediata | 244,51 ms | 0,34 ms |
| CSV e VTI, 75 ms antes de cada Esc | 96,21 ms | 0,27 ms |
| Cancelamento com 8,0% do cálculo | 6,99 ms | 0,21 ms |
| Cancelamento com 29,8% do cálculo | 282,46 ms | 0,43 ms |
| Cancelamento com 33,9% do cálculo | 69,76 ms | 0,24 ms |

O ensaio isolado passou nas 48 verificações de término, liberação de referências, reabertura e encerramento. O [teste completo do volume](../game/tests/volume_play.gd) passou nas 206 verificações. O CSV e o VTI da admissão do turbojato gerados com a janela aberta e os gerados durante o retorno ao menu coincidiram byte a byte. Encerrar o jogo com uma escrita e um cancelamento simultâneos publicou o CSV e não deixou um arquivo temporário.

### Retorno durante o traçado das linhas

Mesmo depois de separar a escrita e o cálculo do volume, o traçado ainda aguardava as três faixas de trabalho ao retirar a cena. A hipótese foi que [a própria cena](../game/aircraft/lab_trails.gd) poderia liberar o controle antes do término das linhas. Cada grupo usa apenas as cópias da geometria, poses, forças e parâmetros do ensaio. A [raiz](../game/main.gd) agora recolhe esses grupos em uma fila separada das tarefas individuais. Nenhuma linha antiga chega à bancada seguinte. A saída do aplicativo aguarda as duas filas.

A meta foi que o comando de fechar custasse menos de 16,67 ms e que nenhuma tarefa ficasse sem recolhimento. A bancada usou Vulkan, 1.600 × 900, qualidade 1 e apresentação com passo fixo de 60 Hz. Alternamos quatro passagens por variante e repetimos oito por caso depois de integrar. A tabela traz a mediana da chamada de fechamento. Na primeira linha ela ocorreu no mesmo quadro da abertura. Nos três casos seguintes ocorreu um quadro depois do início do traçado em alta densidade.

| Instante da saída | Antes | Protótipo | Integrado |
|---|---:|---:|---:|
| Primeiro traçado do PT-SDV | 61,52 ms | 0,26 ms | 0,26 ms |
| Perfuração da asa | 23,97 ms | 0,29 ms | 0,34 ms |
| Planador | 12,00 ms | 0,38 ms | 0,43 ms |
| Canópia | 5,09 ms | 0,37 ms | 0,40 ms |
| Perfuração com linhas prontas | 0,32 ms | 0,25 ms | 0,34 ms |

A montagem da cena ainda custou 39,74 ms na mediana de 40 aberturas, com p95 de 48,99 ms. O tempo até o próximo quadro depois do fechamento atingiu 16,24 ms no caso imediato, incluído o descarte dos nós. Nas 28 reaberturas seguidas já aquecidas, houve até dois grupos pendentes e 30,0 MiB de aumento temporário de memória. Depois do recolhimento, o número de nós voltou ao inicial e a memória ficou 24 KiB abaixo da medição anterior às repetições. A confirmação passou em 236 verificações. O [teste da interface](../game/tests/tunnel_play.gd) passou em 580, incluindo o retorno pela revisão e o isolamento da nova tarefa com F2.

Uma verificação sem renderização combinou a saída durante a exportação de CSV de 1.827.185 bytes e VTI de 5.387.959 bytes com a abertura de uma malha STL de 17.460.084 bytes na bancada seguinte. Sair durante a escrita custou 0,43 ms. Cancelar a importação durante a preparação da balança custou 0,037 ms e o trabalho terminou em 481 ms. A mediana e o p95 do processamento da interface durante a espera foram 0,029 e 0,053 ms. Encerrar o jogo durante uma nova gravação e a leitura do STL levou 240 ms, tempo que inclui aguardar a publicação dos arquivos. Passaram 43 verificações, com resultados idênticos byte a byte e sem arquivos temporários.

### Escrita de 74 colunas de forças

A análise ganhou 25 campos após o ensaio com 49 colunas, detalhando as parcelas de variação de velocidade e a máscara de separações. A hipótese foi reduzir o custo de escrita dos valores nulos e a retenção da tabela no painel. As metas foram manter idênticos os bytes dos arquivos de 74 colunas, preservar uma nova tentativa em caso de falha e devolver a memória da tabela após a publicação.

A [rotina de escrita](../game/play/force_interval.gd) preserva o cabeçalho CSV e os 14 dígitos decimais pedidos a `String.num`. A primeira amostra deixa vazias as colunas de força. A direção fica vazia quando a rapidez é nula. Cada campo de dados contém só um número ou está vazio, o que permite juntar a linha com vírgulas de uma vez. O sinal dos zeros foi preservado distinguindo `atan2(+0, -1)` de `atan2(-0, -1)`. A escrita segue em um arquivo temporário até finalizar.

O ensaio usou os mesmos números dos quatro exemplos antes e depois da mudança. Para comparar o custo anterior de 49 campos foram extraídas as primeiras 49 colunas. O cronômetro abrangeu o agendamento, a escrita, o fechamento e a publicação em pasta local. Em 16 séries de 640 linhas, o p50 foi de 36,11 ms com 49 campos, 48,92 ms com 74 campos na primeira versão e 30,17 ms na versão escolhida. A redução mediana pareada, entre as duas versões de 74 campos, foi de 38,4% nas séries curtas e 32,9% nos oito pares de gravações completas.

| Exemplo | Amostras | Tabela em memória | Arquivo | Escrita anterior, 74 campos | Escrita otimizada, 74 campos |
|---|---:|---:|---:|---:|---:|
| Pedra | 13.398 | 7.931.616 B | 11.704.387 B | 1.033–1.179 ms | 683–693 ms |
| Mergulho | 2.161 | 1.279.312 B | 1.876.429 B | 145–164 ms | 99–103 ms |
| Fumaça | 6.961 | 4.120.912 B | 6.013.812 B | 477–597 ms | 352–402 ms |
| Queda | 11.898 | 7.043.616 B | 10.385.568 B | 970–1.089 ms | 598–651 ms |

Passaram 476 verificações na comparação. O [teste de integração](../game/tests/force_interval.gd) ampliado passou em 117 verificações. O teste mantém uma referência local para confrontar cada coluna após a publicação. No jogo, o painel conserva o resumo e o caminho. Se a escrita falha, a tabela continua disponível para nova tentativa.

Um ensaio independente de 26 verificações incluiu destino inválido, repetição no local correto, comparação byte a byte dos quatro arquivos e uma série sintética no limite de 28.920 amostras. O tamanho da tabela do trabalho caiu de 17.120.640 bytes para zero após salvar essa série. Na Pedra, a diferença de memória alocada medida pelo Godot foi de 7.930.108 bytes. A tabela completa continua em memória durante o cálculo e a exportação.

### Marcação dos contatos na revisão

**Hipótese.** Guardar o contato predominante só quando há um evento permitiria localizar a peça e a superfície sem repetir a física. As metas foram preservar os comandos, sensores e estados completos, limitar o índice a uma entrada por passo e evitar um aumento perceptível no tempo de voo. A amostra do contato é a primeira que já contém o efeito da colisão.

O ensaio de CPU repetiu Pedra, Mergulho, Fumaça e Queda duas vezes e depois repetiu o conjunto em ordem inversa. Dois gravadores receberam o mesmo estado após cada passo de física. A referência omitiu apenas a inclusão dos contatos e seu descarte na rolagem. A ordem dos gravadores foi alternada a cada sete passos e entre repetições. Somar a duração comum do passo à de cada gravador permite comparar os dois caminhos sem a variação de outra simulação. A resolução do relógio é de 1 µs. Houve 137.656 passos, 4.584 estados completos, 192 passos com eventos e 52 marcas.

| Trecho medido | Referência, série 1 | Com contatos, série 1 | Referência, série 2 | Com contatos, série 2 |
|---|---:|---:|---:|---:|
| Gravação, p50 | 8 µs | 8 µs | 8 µs | 9 µs |
| Gravação, p95 | 13 µs | 15 µs | 15 µs | 15 µs |
| Gravação em passos com eventos, p50 | 9 µs | 15 µs | 9 µs | 15 µs |
| Física e gravação, p95 | 301 µs | 301 µs | 305 µs | 306 µs |

As médias combinadas de física e gravação foram 188,06 e 188,10 µs por passo. A diferença mudou de sinal entre as séries e ficou abaixo da resolução do relógio por amostra. Nas duas séries passaram 142.664 verificações, incluindo igualdade dos estados completos, comandos e sensores. A Pedra registrou a perfuração no passo 643 e o trem direito na pista em 11.993. O Mergulho ficou sem marca. A Fumaça registrou o motor em chamas em 5.987. A Queda registrou dez contatos, incluindo asa esquerda contra árvore em 11.657. Os pares de vetores serializados isoladamente ocuparam entre 24 e 104 bytes, antes da compressão.

**Limites artificiais.** Duas séries em ordens inversas injetaram um ou cinco eventos a cada passo, com prioridade entre toque, dano, acidente e separação. Foram 43.559 passos por caso no anel comum e 39.359 com cinco eventos e acompanhamento longo. As 253.356 verificações cobriram prioridade, rolagem, leitura, ramificação e descarte. Mesmo nesse limite, os dois vetores de inteiros de 32 bits usaram no máximo 116.160 bytes no anel comum ou 231.360 bytes no longo, fora a administração da memória. Com 28.920 contatos, o p95 de gravação foi de 17 a 33 µs e a mediana da consulta do passo e do rótulo ficou entre 1,73 e 2,61 µs. O preparo inicial da régua agrupou os 28.920 contatos em 144 traços visuais com mediana de 4,11 a 5,96 ms. O p95 chegou a 16,31 ms na série com outras tarefas concorrentes. Esse preparo ocorre uma vez ao abrir a revisão e preserva os instantes individuais para a consulta.

O [teste do gravador](../game/tests/recorder_test.gd) passou em 1.758 verificações e o [teste da série do ocupante](../game/tests/occupant_trace.gd) em 4.104. Eles cobrem também ave, entrada na água, acidente com acompanhamento de 180 s, legenda até 1,5 s, índices inválidos e prática iniciada antes ou no passo do contato. Um ensaio independente de arquivo passou nas 68 verificações. Foram recusados 15 índices malformados em arquivos com cabeçalhos e tamanhos corretos, mantendo a sessão em reprodução intacta. Antes da mudança para `pt-sdv/5`, uma gravação de teste `pt-sdv/4` sem esse campo abriu com o índice vazio, preservou o estado e passou a marcar novos contatos na prática.

### Primeira abertura dos relatórios e do túnel pela revisão

**Hipótese.** Um intervalo longo com colisões poderia provocar cópia integral dos sensores ou reconstruir o histórico a cada troca de painel. A meta foi manter o cursor, os estados gravados e os comandos iguais, verificar a liberação da memória após repetições e conferir se o primeiro campo do túnel corresponde à amostra escolhida.

A bancada gerou uma gravação de 240,99 s com 28.920 amostras a 120 Hz e 964 quadros completos. Foram usados o voo livre na final da 36, 2.400 m acima do terreno, 68 nós indicados, gravidade de 0,5 m/s², referência de 12.000 Pa e 288,15 K a 750 m e quatro comandos de impacto por ave nos passos de entrada 5.313, 6.340, 6.890 e 7.318. O modelo calculou a perda da asa esquerda no passo 7.319, os choques seguintes com solo e árvores e o desfecho do piloto aos 155,5 s. Essa condição extrema exerceu o limite de armazenamento, com 43 contatos. Os testes usaram teclado e eventos simulados de controle, Vulkan, 1.600 × 900, qualidade 1 e relógio de apresentação fixado em 60 Hz. Os tempos abaixo medem tempo real até o sinal de fim do primeiro desenho, com sincronização vertical desativada.

| Ação | Chamada inicial em CPU | Primeiro quadro | Mediana dos quadros de abertura |
|---|---:|---:|---:|
| Piloto pelo P | 0,063 ms | 9,20 ms | 5,36 ms |
| Piloto pelo R2 | 0,047 ms | 7,10 ms | 4,17 ms |
| Relatório completo | 0,050 ms | 9,42 ms | 6,60 ms |
| Dados do voo | 1,288 ms | 6,55 ms | 3,41 ms |
| Calcular forças de toda a gravação | 0,741 ms | 5,76 ms | Uma execução completa |

O cálculo das forças levou 6,74 s em segundo plano. Nos 1.734 quadros da espera, o p95 foi de 5,11 ms e o máximo foi de 8,70 ms. Fechar o resultado liberou 17,13 MB. Oito aberturas e cancelamentos seguidos conservaram a memória próxima da observada após o fechamento, com diferença de 6 KiB durante o próprio registro das medições. Não restaram nós órfãos nem tarefas pendentes. Passaram 134 verificações.

**Correção do primeiro fluxo.** Ao acionar F2 ou Create, o túnel iniciava o cálculo no cruzeiro padrão antes de receber o instante em revisão. A [abertura](../game/main.gd) agora informa a origem à [bancada](../game/ui/tunnel.gd) antes da montagem da cena. A cópia do instante antecede a primeira sincronização do avião, dos vetores e das linhas.

Na comparação alternada, quatro instantes de Pedra e quatro da gravação longa foram medidos após o aquecimento. O número de cálculos caiu de 16 para 8. Em conjunto, os oito casos exibiram 36 quadros com o fluxo padrão antes da correção e zero depois. A mediana até a solução correta caiu de 128,44 para 116,48 ms. O primeiro desenho ainda levou 67,23 e 75,50 ms, respectivamente, enquanto outras tarefas rodavam. A melhoria comprovada foi evitar a indicação errada e o trabalho duplicado. Os valores da balança, da referência, dos pontos e dos tipos de linha finais permaneceram idênticos byte a byte em 73 verificações. No [teste do túnel](../game/tests/tunnel_play.gd), a nova verificação foi a única a falhar na versão anterior. Após a correção, as 540 passaram, inclusive a presença dos sete filetes na abertura da asa desde o primeiro campo visível.

### Abertura de uma gravação longa

**Hipótese.** A pausa ao confirmar um voo vinha principalmente da reconstrução e da validação, com uma segunda parcela ao soltar os quadros do voo anterior. A meta foi manter a navegação responsiva com as mesmas verificações de arquivo e o mesmo estado final. A bancada usou a gravação de 240,99 s, com 3,44 MB compactados e 25,19 MB de dados serializados, e o exemplo Pedra.

A primeira aferição em Vulkan mostrou até 411 ms sem atualização da cena ao confirmar o voo longo. Uma medição de CPU separou as etapas de seis reaberturas. O p50 do caminho completo foi 374,66 ms, com 2,54 ms na leitura e conferência do arquivo, 11,80 ms na descompressão, 114,38 ms na conversão para dados do Godot, 93,86 ms na validação dos sensores, 84,52 ms na validação dos quadros, 8,60 ms na dos comandos e 43,51 ms ao reiniciar o gravador liberando o voo anterior. As medianas de cada etapa são independentes.

O [leitor](../game/play/archive_reader.gd) só começa na confirmação. A seleção continua visível. Após 100 ms surge a mensagem de abertura. Esc, Círculo ou a ação de voltar cancelam a entrega. O trabalho em curso termina sobre a cópia particular. Nenhuma segunda leitura começa até recolher o resultado anterior. Os testes síncronos continuam usando [a mesma validação de arquivos](../game/play/archive.gd). O trabalhador prepara o último estado em uma simulação isolada, compartilhando o terreno e os obstáculos para leitura. Antes de apresentar o voo, o menu verifica de novo a seleção, o cabeçalho e os bytes compactados. Os quadros antigos são destacados antes de sua liberação em outra tarefa.

A primeira tentativa ainda repetia os até 29 passos finais na thread principal. O p50 de entrega chegou a 24,17 ms com a máquina ocupada. Na segunda tentativa a reconstrução do fim passou para o trabalhador. A tabela compara seis pares alternados da segunda tentativa, medidos sem renderização, após aquecimento. O total inclui a espera pelo próximo quadro para publicar os dados.

| Gravação | Abertura síncrona, p50 | Iniciar leitura, p50 | Publicar, p50 | Publicar, máximo | Total assíncrono, p50 |
|---|---:|---:|---:|---:|---:|
| 240,99 s | 339,42 ms | 0,073 ms | 7,29 ms | 10,18 ms | 317,64 ms |
| Pedra | 122,57 ms | 0,052 ms | 6,49 ms | 8,14 ms | 122,03 ms |

A gravação anterior permanece disponível enquanto a nova passa pelas verificações. A memória adicional observada durante a leitura chegou a 86,88 MiB no ensaio longo já aquecido e 27,17 MiB na Pedra. O ensaio passou em 67 verificações, comparando comandos, sensores e estados dos dois caminhos e preservando a sessão ao cancelar ou detectar truncamento e alteração antes da entrega.

Na navegação em Vulkan a 1.600 × 900, qualidade 1, cada abertura do voo longo permitiu de 107 a 116 quadros durante a espera. O p95 dos tempos de quadro por execução variou de 3,31 a 4,81 ms. O primeiro desenho da revisão levou 21,51 ms na estreia e de 11,47 a 16,42 ms nas cinco reaberturas. A leitura completa levou de 347 a 394 ms. Após cancelar outra tentativa, a seleção continuou disponível e nenhuma gravação foi substituída. Não houve nós órfãos.

O [teste de navegação](../game/tests/archive_play.gd) passou em 110 verificações, incluindo cancelamento por teclado e controle, tentativas simultâneas, troca do arquivo após a leitura, versão truncada, correção e nova tentativa na mesma linha. A abertura pela atualização normal da cena preservou o instante inicial da apresentação e o fim gravado. Passaram também as 656 verificações de arquivo, as 700 de reprodução dos estudos, as 57 do relatório do piloto e as 540 do túnel.

### Pausar a caixa-preta e voltar a voar

A auditoria repetiu a gravação de 240,99 s na RTX 3070 Laptop em Vulkan, resolução de 1.600 × 900, qualidade 1 e passo visual de 1/60 s sem sincronização vertical. Os números medem tempo real. A primeira abertura do voo em duas execuções levou 22,84 e 24,02 ms no último quadro da transição. Nas ações seguintes, a primeira apresentação do piloto por P levou 13,92 ms, pelo gatilho direito simulado 7,07 ms, pelo relatório detalhado 12,66 ms, por T 7,58 ms e pelas forças do intervalo inteiro 7,84 ms.

Com o intervalo inteiro, a chamada de Forças copiou aproximadamente 2 MiB em 0,75 ms. O cálculo dos 28.920 passos terminou em 5,45 s. Nesse período o jogo apresentou 1.188 quadros, com p95 de 8,63 ms e máximo de 11,59 ms. Fechar a análise liberou aproximadamente 16,33 MiB. Depois de oito cancelamentos rápidos, o total estava a 5 KiB da leitura anterior. As duas execuções passaram 143 verificações do cursor, navegação e integridade dos comandos e sensores, sem nós órfãos.

O ensaio de arraste fez 108 movimentos de ponta a ponta por passagem na régua. Com o painel de dados aberto, o p95 por quadro chegou a 16,10 ms e o máximo a 19,78 ms. Com o painel do piloto o p95 variou de 12,26 a 15,44 ms. A reprodução a 2× cruzando o acidente manteve o p95 abaixo de 10 ms. Numa verificação separada em CPU, com 432 saltos por modo, a busca ampla consumiu 3,54 ms na mediana, sendo 2,66 ms para reproduzir os passos desde o último estado completo. O avanço de um único passo teve mediana de 0,43 ms e o recuo equivalente de 3,03 ms. Em 261 pontos, a restauração direta e a navegação produziram a mesma árvore de estado.

A espera mais longa ocorreu ao deixar a revisão. A hipótese foi que eliminar muitos estados de uma só vez bloqueava a retomada. Antes da alteração, retomar pelo F5 levou de 35,20 a 46,85 ms e iniciar outro voo levou de 43,75 a 51,71 ms em duas passagens cada. Agora o [leitor](../game/play/archive_reader.gd) conserva uma cópia superficial do índice durante a troca. Os quadros ainda usados na prática saem dessa cópia antes de transferi-la ao trabalhador. O gravador preserva a identidade dos estados compartilhados.

Sete retomadas e sete novos voos tiveram medianas de 1,48 e 2,72 ms, com máximos de 1,90 e 3,43 ms. Foram liberados 46,83 e 51,32 MiB, respectivamente. Em mais 80 reinícios rápidos, o número máximo de descartes pendentes foi um e o final foi zero. A memória estática se estabilizou em 12,265 MiB acima da cena inicial. O [teste da biblioteca](../game/tests/archive_play.gd) verificou a mesma referência na prática, quatro novos voos em sequência, cancelamento e encerramento com trabalho em curso.

### Tempo para salvar, substituir e cancelar um voo

A gravação local ainda bloqueava o menu durante a serialização e a compressão. No voo de 240,99 s, a mediana de três chamadas síncronas foi de 165,15 ms. As medianas por etapa somaram aproximadamente 107 ms para montar os bytes, 35 ms para comprimir e 22 ms para escrever e conferir a gravação. A hipótese foi isolar no instante da confirmação apenas os dados mutáveis e o índice dos quadros completos. Os quadros já capturados permanecem imutáveis.

O [gravador em segundo plano](../game/play/archive_writer.gd) usa o [mesmo formato pt-sdv/5](../game/play/archive.gd) da chamada síncrona. A publicação passa por um arquivo temporário na mesma pasta, com leitura de volta e confirmação de tamanho e soma de verificação. A última verificação do destino compara cabeçalho, tamanho e horário de modificação com os observados no pedido. A confirmação de substituição continua obrigatória no menu. Antes da troca, Esc, Círculo ou botão direito cancelam a gravação. Após a publicação, prevalece a mensagem de sucesso. Sair do jogo aguarda a gravação confirmada.

A tabela compara o tempo da chamada síncrona antiga, mediano de três saídas, com quatro chamadas do novo caminho. O ensaio de CPU consultou a publicação em intervalos de aproximadamente 2 ms. Na quarta passagem, a bancada também iniciou outro voo durante a escrita para verificar a independência dos dados. Os picos de memória são os maiores valores adicionais observados pelo Godot durante o trabalho.

| Voo | Chamada síncrona | Iniciar tarefa, mediana | Total até a entrega, mediana | Pico adicional |
|---|---:|---:|---:|---:|
| 240,99 s | 165,15 ms | 2,92 ms | 163,06 ms | 56,54 MiB |
| Pedra | 55,20 ms | 1,82 ms | 67,79 ms | 21,34 MiB |
| Mergulho | 18,60 ms | 0,50 ms | 16,31 ms | 3,48 MiB |

Com a mesma data de teste, os arquivos dos dois caminhos foram idênticos byte a byte. As 127 verificações independentes incluíram a alteração do arquivo de destino antes da troca, pedido duplicado, cancelamento e fechamento imediato. Outras 38 conferiram o menu por teclado, controle e mouse. Na gravação longa sem renderizador houve 30 a 32 atualizações entre pedido e confirmação. Encerrar durante a escrita levou 323,51 ms no ensaio, com publicação íntegra e sem arquivo temporário restante. A biblioteca passou 131 verificações e o arquivo passou 656.

A leitura também consulta o pedido de cancelamento entre as etapas de abertura. Ao cancelar e encerrar imediatamente, a espera do leitor caiu de 312,68 para 0,04 ms. Se a conversão de bytes ou a validação já tiver começado, a etapa atual pode terminar antes do descarte. Com cancelamentos entre 12 e 400 ms do início da leitura longa, ainda houve esperas de 35,78 a 197,89 ms ao encerrar. Nenhum estado parcial foi instalado.

## Sessão longa com alternância de telas e modelos

O teste procurou referências a cenas antigas, arquivos incompletos e tarefas em segundo plano que permanecessem ativas após voltar ao menu. Rodamos 180 ciclos seguidos no mesmo processo, com Vulkan em 1.600 × 900, qualidade 1 e 53.110 quadros. O roteiro percorreu os quatro exemplos de voo, os relatórios do piloto e de forças, a cabine e a câmera externa. Foram 45 retomadas pelo controle virtual, com 14.400 passos de voo. Os seis espaços de voo e os três de condição do túnel usaram pastas isoladas em `.cache`.

A cada visita ao túnel, o roteiro alternou PT-SDV com abertura, planador articulado, paraquedas e malha externa de 152.196 triângulos. Reabriu a condição anterior, conferiu a recusa de uma montagem incompatível, gravou e restaurou a nova condição e registrou uma série de 64 passos a 120 Hz mais o instante inicial. Também comparou cortes, deixou exportações terminarem no menu e interrompeu a projeção de volumes. A última saída ocorreu durante uma leitura da biblioteca.

As 6.439 verificações passaram. Cada retorno ao menu deixou 4.015 nós, 352 recursos, zero nós órfãos e nenhuma tarefa ativa. As referências fracas à cena, à balança e aos cálculos anteriores deixaram de apontar para objetos vivos. Em 23 retornos havia um recibo da exportação do piloto aguardando a próxima leitura do relatório. Todos os recibos tinham liberado a tabela de amostras. Ao encerrar a cena, restou apenas o nó raiz do teste.

O tamanho do histórico influencia a memória usada no menu. A tabela compara o primeiro e o último retorno de cada percurso após 12 ciclos de aquecimento. Os valores de memória estática pertencem ao contador do Godot. A amostra inicial de cada linha ocorreu no mesmo ponto de navegação que a final.

| Último voo | Marcos de 0,25 s | Primeiro retorno medido | Último retorno |
| --- | ---: | ---: | ---: |
| Prática da perfuração | 21 | 534,96 MiB | 535,70 MiB |
| Mergulho | 73 | 536,44 MiB | 537,18 MiB |
| Fumaça | 233 | 541,70 MiB | 542,44 MiB |
| Impactos sucessivos | 469 | 551,10 MiB | 551,84 MiB |

A variação no mesmo percurso chegou a 0,74 MiB. A memória de vídeo ao voltar ficou entre 795,90 e 795,96 MiB. O pico do contador estático do Godot foi de 613,08 MiB. O Windows inclui também outras alocações e bibliotecas do processo. Em 49 observações, a memória residente chegou a 3,15 GiB e o número de identificadores abertos variou entre 910 e 921.

Uma leitura separada confirmou as seis gravações, os instantes da retomada, as três condições da bancada, a exigência do mesmo modelo externo e a ausência de caminhos locais nos dados decodificados em 101 verificações. Também verificamos a largura e a sequência de 506.737 linhas em 294 CSV, os intervalos dos registros a 120 Hz, as diferenças onde havia ar nos dois cortes e a correspondência entre os planos centrais e os 15 VTI. Os volumes somaram 1.782.375 posições. As velocidades e pressões corresponderam à máscara e à densidade de cada ensaio. Não sobrou arquivo temporário.

#### Controle de memória e encerramento

Isolamos o movimento do cenário em 96 repetições por percurso, com 39.273 quadros e 2.502 verificações. Com o panorama fixo, outros 144 ciclos em Vulkan e 48 sem imagem separaram o custo da criação da malha do custo de desenhá-la. A leitura isolada de GLB, síncrona ou em tarefa, estabilizou nas duas configurações. Sem imagem, o retorno à mesma tela estabilizou também após o mapa e a comparação. A contagem de nós, recursos e tarefas pendentes permaneceu constante.

Em Vulkan, alternar uma malha de duas faces com as setas sobrepostas acrescentou tipicamente 1.344 bytes por visita ao contador estático, com memória de vídeo estável. As setas isoladas responderam por 336 bytes e a malha visível por 1.008 bytes. O efeito ocorreu também com a canópia gerada por código, sem leitura de GLB. Uma cena mínima reproduziu a variação e a eliminou ao manter um material de duas faces com cor por vértice registrado no renderizador. Essa alternativa ficou em avaliação. Na versão entregue, mil trocas equivalentes representam uma variação estimada de 1,28 MiB.

O encerramento da cena durante dez tipos de tarefa passou em 176 verificações. O teste cobriu leitura e gravação de um voo, sequência ativa, forças, importação de GLB em duas etapas, traçado em andamento, corte com volume, série e exportação de sensores. O jogo publicou os quatro arquivos solicitados e a árvore voltou a ter apenas o nó raiz. A saída mais demorada coincidiu com o início da exportação integral do piloto. Foram 2,22 s para incluir as 28.920 amostras no CSV e encerrar a cena sem perder a gravação.

### Busca durante a reprodução no túnel

A [sequência](../game/play/lab_sequence.gd) percorre a caixa-preta num segundo cursor. A cena de revisão fica pausada e conserva o próprio estado. O leitor compartilha a altura do terreno, os obstáculos estáticos, os comandos e os marcos. O voo, a balança e o estado mutável do ambiente são privados. Em 48 aberturas sem cena gráfica, a mediana da memória estática adicional foi de 119.284 bytes, com máximo de 128.040 bytes.

A hipótese era eliminar até 30 passos repetidos quando um avanço curto cruzava um marco de 0,25 s. O [gravador](../game/play/recorder.gd) já sabe usar o cursor se estiver no mesmo intervalo e reconstruir o movimento a partir do marco mais recente nos demais casos. Agora o leitor usa essa busca, que executa até 29 passos de física. A reprodução contínua segue avançando passo a passo a 120 Hz.

O primeiro ensaio alternou a ordem das versões nos quatro voos de exemplo. Houve 2.100 buscas e 7.896 verificações. O segundo comparou cada passo do trecho de 480 a 14.956, cruzando a volta do anel em 14.520. Foram 14.476 avanços e 1.861 buscas, inclusive sobre uma falha parcial do motor, a bomba e a tempestade. As 36.468 verificações passaram. A tabela mostra os tempos de busca do segundo ensaio, sem desenho.

| Deslocamento no histórico | Destinos | Mediana anterior → atual | p95 anterior → atual |
| --- | ---: | ---: | ---: |
| 30 passos até o marco | 482 | 4,911 → 0,263 ms | 6,384 → 0,383 ms |
| 29 passos | 499 | 4,697 → 2,529 ms | 5,813 → 5,159 ms |
| 1 passo perto dos eventos e da volta | 880 | 0,272 → 0,273 ms | 0,322 → 0,323 ms |

No [teste completo](../game/tests/lab_sequence.gd), as 10.821 verificações incluíram 1.700 marcos, 1.164 comparações com montagens independentes e a liberação do leitor e de seu ambiente. Nos 51.049 avanços contínuos, o p95 foi de 0,512 ms por passo. O comando de teste é `--headless --path game --script res://tests/lab_sequence.gd -- --test completo`.

#### Sessão com 240,99 s de histórico

Repetimos a sequência a partir de uma gravação própria em `pt-sdv/5` com 28.920 amostras e 964 marcos. O roteiro do voo longo acima produziu 31 contatos nesta versão. Cada entrada começou seis passos antes de o avião perder a asa esquerda. Percorremos a faixa de tempo, alteramos as quatro velocidades e voltamos à revisão por três caminhos, usando Congelar, Voltar sem aplicar ou o fechamento durante a reprodução.

As 42 entradas sem imagem passaram em 6.532 verificações. Nas 34 voltas após aquecimento, o contador de memória estática oscilou entre 656,361 e 656,388 MiB. Cada volta conservou 77.340 objetos, 3.174 nós e 355 recursos. As referências fracas ao voo auxiliar, ao gravador, ao ambiente e à balança se esvaziaram. O cursor, os comandos, o estado, os eventos e os marcos da revisão original ficaram intactos.

#### Da revisão à sequência em Vulkan

A medição percorreu os quatro exemplos e a gravação de 240,99 s, com 12 entradas por voo. Usamos Vulkan em 1.600 × 900, qualidade 1, sem sincronização vertical e com o relógio visual em 60 Hz. Os tempos medem até o sinal de fim de desenho, inclusive no primeiro quadro após cada tecla. T abriu Dados do voo quando necessário. F2 montou o túnel e F3 abriu a sequência.

| Ação ou modo | Quadros | Mediana | p95 |
| --- | ---: | ---: | ---: |
| Abrir túnel com F2 | 60 | 56,66 ms | 89,58 ms |
| Abrir sequência com F3 | 60 | 15,71 ms | 25,09 ms |
| Reproduzir em velocidade normal | 5.800 | 4,77 ms | 9,05 ms |
| Reproduzir com linhas densas | 2.900 | 4,90 ms | 8,84 ms |
| Reproduzir em velocidades reduzidas | 1.800 | 3,80 ms | 7,97 ms |
| Arrastar o cursor na faixa de tempo | 1.080 | 7,07 ms | 15,12 ms |

A espera perceptível concentra-se na abertura da cena. Na primeira entrada F2 levou 165,72 ms até o desenho. Durante a reprodução, quatro dos 10.500 quadros ultrapassaram 16,67 ms. No arraste, o máximo foi 24,53 ms. As 13.874 verificações passaram ao longo de 13.271 quadros. As 60 saídas liberaram o leitor e as dependências monitoradas. Ao encerrar, restava somente o nó raiz do teste.
