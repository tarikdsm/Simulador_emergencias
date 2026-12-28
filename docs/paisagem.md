# Leitura da paisagem em voo

**Hipótese** — Os campos pareciam planos porque uma mesma faixa de cor atravessava toda a encosta. As árvores distantes se repetiam e várias casas brancas ficavam mais visíveis que a estrada. Reaproveitar os limites de cada talhão, a forma de cada copa e a posição das casas permite dar referências ao piloto sem mover obstáculos nem acrescentar milhares de instâncias.

**Critérios** — Comparar fotos do mesmo lugar e verificar a aproximação em movimento. A pista deve continuar legível na cabine. A mediana de GPU deve crescer menos de 1 ms na rota em 1080p. A troca de copa deve ficar abaixo de 12 níveis de cor em cada bloco de 12 × 12 pixels com a animação congelada. As dimensões e posições das colisões devem permanecer idênticas.

## Onde olhar

| Tomada | O que observar |
| --- | --- |
| `campos`, `rio`, `alto` | Os sulcos acompanham a encosta e mudam de direção nas divisas. Faixas largas de colheita continuam visíveis quando as linhas finas desaparecem. |
| `mata`, `copas`, `serra` | As araucárias têm galhos em andares, os eucaliptos têm copa estreita, a canela cresce em várias pontas e o angico se abre nas laterais. As sombras seguem a luz. |
| `sitios`, `terreiro`, `casa20`, `casa27`, `casa93` | Telhas avermelhadas, telhados cinza, tijolos aparentes, reboco ao sol, beirais sombreados, manchas junto ao solo e hortas. |
| `solo`, `externa`, `cabine`, `tarde`, `noite` | Contraste das pistas pela janela e na vista externa, leitura dos caminhos e luz nas fachadas. |

## O que muda no desenho

O [gerador do terreno](../tools/terrain.py) guarda em `parcels.bin` os deslocamentos horizontais que já usava para curvar as divisas. A grade tem 513 × 513 amostras a cada 64 m, com dois valores de 16 bits por ponto em metros. A semente 783964 e a sequência de sorteios permanecem iguais. O [material das lavouras](../game/world/crops.gdshaderinc) recupera o talhão de 411 × 281 m e varia eixo, curvatura, umidade aparente, trilhos de rodas e espaçamento de 1,84 a 4,16 m. A largura projetada de um pixel determina quando fundir as marcas menores. Máscaras protegem as pistas e limitam o plantio a terrenos pouco inclinados. Em pastagens planas o material dispensa as seis leituras de rocha.

O [gerador da mata](../tools/forest/generate.py) produz os galhos, os atlas de folhagem, cor e normais e o mapa contínuo `undergrowth.png`. O mapa reúne inclinação local e oclusão da vegetação rasteira em 1024 × 1024 pixels. Ele também dá relevo às folhas das hortas. São recursos originais do projeto, sem novas fontes externas. As texturas de solo e desgaste mantêm os créditos de [arte](../game/art/NOTICE.txt).

Cada copa recebe dois raios estáveis. Eles se aplicam à malha, à projeção distante e à sombra. Perto do tronco há sombra dinâmica e uma pequena mancha de contato. Ao longe a [projeção](../game/world/forest_shade.gdshader) escolhe a vista da copa mais próxima da direção da luz entre 48 ângulos por espécie. Ela recupera a posição do solo pela profundidade e limita o deslocamento quando o sol está baixo. A sombra é aproximada em encostas íngremes.

A troca entre representações ocupa os últimos 24% do alcance de cada malha. Em cada bloco de 2 × 2 pixels, as duas versões escolhem amostras complementares com uma fase fixa. As folhas perdem movimento antes da troca para a projeção distante. O alcance das células e a contagem de árvores permanecem iguais.

Nas [casas](../game/world/farm_house.gd), a mesma série de três sorteios escolhe a parede, a guarnição e o telhado. O tom do reboco e o envelhecimento da telha variam com a posição na encosta e com o lote. As sete cores de terra dos pátios se misturam ao terreno até 1.950 m. Não houve alteração no contorno das construções, nas vias, na cota do terreno ou no voo.

## Verificação

Com a mesma versão do Godot, `--survey` produziu arquivos idênticos na revisão `88518c7` e na paisagem nova. O ensaio serializa os 110.711 troncos e os 3.187 volumes de colisão do cenário. Após regenerar o terreno, os arquivos `height.bin`, `trees.bin`, `farms.bin`, `biome.png` e `albedo.png` também permaneceram idênticos.

### Custo da rota

O teste usou Godot 4.8 estável em depuração no Windows com Forward+, Vulkan, Core i7-11800H e RTX 3070 Laptop. Resolução de 1920 × 1080 em janela fora da tela, qualidade 1, MSAA 2×, TAA ativo e sincronização vertical desligada. Houve 4 s de aquecimento e 4 s em cada uma das cinco vistas móveis. O teste desenha o cenário com as fazendas e a mata, sem o avião, o som e a interface e sem avançar a física.

Valores em milissegundos. Cada coluna mostra a mediana do indicador em seis execuções, com ordem alternada entre as duas revisões.

| Trecho | GPU p50 antes | GPU p50 depois | GPU p95 antes | GPU p95 depois |
| --- | ---: | ---: | ---: | ---: |
| Campos | 3,74 | 3,96 | 6,75 | 5,63 |
| Rio | 3,21 | 3,38 | 4,60 | 4,87 |
| Alto | 2,90 | 3,03 | 4,28 | 4,48 |
| Sítios | 3,08 | 3,34 | 4,50 | 4,96 |
| Mata | 5,04 | 5,57 | 9,59 | 10,23 |
| Rota inteira | 3,41 | 3,67 | 6,52 | 6,83 |

O custo mediano de GPU aumentou 0,26 ms. O pico estimado de memória de vídeo passou de 799,27 para 805,89 MiB. O tempo total entre quadros passou de 4,65 para 5,12 ms na mediana e de 15,48 para 18,81 ms no p95. Esse último indicador variou bastante entre rodadas, de 12,53 a 20,45 ms no original e de 7,53 a 22,55 ms na revisão.

Houve 1 intervalo acima de 33,33 ms em 18.566 quadros no original e 14 em 17.299 na revisão. Treze desses 14 se concentraram em uma execução nas fases de campos e sítios. Nenhuma dessas fases registrou compilação de desenho ou superfície. As amostras da GPU chegam com atraso e não permitem identificar a causa. A medição não garante 60 quadros por segundo em todas as condições.

### Movimento

Em `perf_aa.gd`, cada sequência de 12 quadros avançou a 60 Hz simulados. A câmera e a animação das folhas avançaram em passos iguais nas duas revisões. A medida é a diferença absoluta entre duas variações sucessivas de luminância, em níveis de luminância de imagens de 8 bits. Ela também responde ao movimento de detalhes que passaram a aparecer. A última coluna mostra o contraste médio entre pixels vizinhos.

| Região | Oscilação média antes → depois | p99 antes → depois | Contraste antes → depois |
| --- | ---: | ---: | ---: |
| Menu | 0,814 → 0,805 | 4 → 4 | 1,436 → 1,457 |
| Vista externa | 0,788 → 0,818 | 7 → 7 | 2,625 → 2,838 |
| Mata | 0,590 → 0,608 | 3 → 3 | 2,164 → 2,410 |
| Painel na cabine | 3,925 → 3,925 | 64 → 64 | 8,578 → 8,578 |

O p99 se manteve nas quatro regiões. Houve um pequeno aumento da oscilação média na mata e na vista externa, com maior contraste. Em uma pausa, ainda é possível perceber granulação nas folhas que atravessam a faixa de troca de malha.

O teste de mudança de malha mantém a câmera parada e move apenas o limite entre os modelos de 480 a 672 m em passos de 8 m. O relógio dos materiais ficou congelado durante as 25 capturas para separar a troca de modelo do balanço das folhas. Nos 345.600 blocos comparados, o p99 de variação média de cor passou de 1,13 para 1,25 níveis, o p99,9 de 2,85 para 2,98 e a maior variação de 7,95 para 7,31. Nenhum bloco superou 12 níveis.

A comparação estática das qualidades 0 e 2 na metade superior do enquadramento das copas mostrou menor coincidência entre as silhuetas. A interseção sobre a união das máscaras de vegetação e sombra caiu de 86,53% para 80,71%. Nos pixels mais verdes que o solo nas duas imagens, a diferença média absoluta de cor subiu de 11,30 para 12,83 níveis. A média por canal, porém, ficou mais próxima entre as duas representações. A projeção distante era 4,87 níveis mais clara no verde e passou a ser 0,18 nível mais escura.

## Como repetir

Use a mesma versão de [landscape_views.gd](../game/tests/landscape_views.gd) nas duas revisões. Execute cada rodada em outra pasta de saída. O modo de inspeção salva 23 imagens. Acrescente `--only=campos,mata,externa,cabine` para uma seleção curta.

~~~powershell
$godot = '.\.engine\Godot_v4.8-stable_win64_console.exe'
$out = (New-Item -ItemType Directory -Force .cache/paisagem-teste).FullName
$test = 'res://tests/landscape_views.gd'
$window = @('--path','game','--resolution','1920x1080','--position','4500,3000','--disable-vsync','--audio-driver','Dummy')
& $godot --headless --path game --import
& $godot --headless --path game --script $test -- --test --survey "--out=$out"
Get-FileHash "$out/survey.bin"
& $godot @window --fixed-fps 60 --time-scale 0 --script $test -- --test --inspect --quality=1 "--out=$out"
& $godot @window --script $test -- --test --inspect --benchmark --quality=1 --bench-warmup=4 --bench-seconds=4 "--out=$out"
& $godot @window --fixed-fps 60 --time-scale 0 --script res://tests/perf_forest.gd -- --test --transition --quality=1 "--out=$out"
python tools/forest/review.py $out
& $godot @window --fixed-fps 60 --script res://tests/perf_aa.gd -- --test --shots=12 --routes=home,external,cockpit,grove,ground "--out=$out"
& $godot --headless --path game --script res://tests/perf_aa.gd -- --test --shots=12 "--analyze=$out"
~~~

Para medir a cobertura, repita a linha de `perf_forest.gd` em outra pasta vazia substituindo `--transition` por `--coverage`. A [descrição dos ensaios](desempenho.md) explica a diferença entre cobertura na tela e área física de mata.
