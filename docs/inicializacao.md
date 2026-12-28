# Da partida ao primeiro voo

Na mesma exportação Windows, o contador de inicialização registrou **21,43 s** com perfil vazio. As três partidas seguintes do mesmo perfil levaram **3,21 s, 2,85 s e 2,88 s** nesse contador. A primeira entrada na cena 3D ainda pode levar vários segundos depois dessa mensagem. Para estimar a espera de quem joga, a referência é o primeiro desenho do menu.

## Como foi medido

O teste usou `1be2a3d`, Godot 4.8 estável para Windows x86-64, Vulkan Forward+, Core i7-11800H, 32 GB e RTX 3070 Laptop. A resolução foi 1920 × 1080, qualidade 1, em janela fora da tela com VSync desligado. Os testes usaram diretórios privados e vazios ou reutilizaram apenas arquivos produzidos pela própria bancada na mesma máquina. Nenhum cache do jogador ou do sistema foi apagado ou substituído.

A hipótese foi separar a primeira preparação dos shaders e pipelines do custo de construir a cena. A primeira série usou o export sem instrumentação com `-- --test --quality=1 --smoke`. Seu roteiro inclui a abertura do exemplo e a entrada em voo. A segunda usou uma cópia temporariamente instrumentada para medir a distância entre o lançamento do processo, a entrada em `boot.gd`, a mensagem de fim da carga e o primeiro `frame_post_draw` do menu. O sinal marca o desenho do motor, sem medir a apresentação física no monitor.

| Perfil | Antes de `boot.gd` | Dentro de `boot.gd` | Até o primeiro desenho após a mensagem | Total até o menu |
|---|---:|---:|---:|---:|
| Vazio, partida 1 | 3,29 s | 21,60 s | 20,05 s | 44,94 s |
| Vazio, partida 2 | 3,05 s | 16,39 s | 16,03 s | 35,46 s |
| Reutilizado, faixa de quatro partidas | 1,28–1,83 s | 2,84–3,12 s | 0,50–0,79 s | 4,65–5,35 s |

Nos dois perfis vazios, as quatro esperas de quadro entre as etapas de montagem somaram 17,55 e 12,76 s. Construir a floresta levou 0,87 e 0,73 s. Carregar o recurso da cena principal levou 1,59 e 1,43 s. O atraso variou principalmente nas esperas de renderização e no primeiro desenho após a carga.

Em um controle exploratório, copiar apenas o diretório de shaders da bancada para um novo perfil levou a 42,12 s até o menu. Com apenas o cache Vulkan da mesma placa, o tempo caiu para 11,62 s. Com ambos ficou em 7,08 s. Foi uma observação por condição e havia variação de carga. O resultado aponta para o custo de criação dos pipelines específicos do driver. A [documentação do Godot sobre pré-compilação](https://docs.godotengine.org/en/stable/tutorials/performance/pipeline_compilations.html) explica por que essa etapa depende da placa e do driver.

## Primeiras transições

A cópia instrumentada usou `--fixed-fps 60` para repetir o caminho com dois passos físicos por quadro. Os tempos abaixo vêm do relógio real entre desenhos consecutivos. A sequência abriu o menu, iniciou a missão de meteorito, alternou para a cabine, voltou à câmera externa, acompanhou o impacto, voltou à cabine e saiu ao menu. O primeiro quadro com abertura de 0,50 m foi o mesmo nas seis partidas e abrange os passos físicos 643 e 644. O pré-aquecimento permaneceu ligado.

A tabela reúne quatro partidas com perfil reutilizado. Percentis pelo posto arredondado para cima, tempos em ms. A primeira imagem da abertura está na tabela anterior. O primeiro quadro de cada transição subsequente está incluído.

| Fase | Quadros | p50 | p95 | p99 | Máximo | Acima de 16,67 ms |
|---|---:|---:|---:|---:|---:|---:|
| Menu depois da abertura | 236 | 6,01 | 11,73 | 13,22 | 14,30 | 0 |
| Primeiro voo externo | 360 | 3,90 | 9,44 | 27,79 | 34,01 | 4 |
| Primeira cabine | 360 | 4,42 | 9,77 | 11,67 | 17,10 | 1 |
| Retorno ao exterior | 360 | 3,96 | 9,06 | 10,83 | 18,52 | 1 |
| Queda e perfuração | 420 | 4,04 | 9,14 | 10,02 | 10,89 | 0 |
| Segunda cabine | 240 | 4,37 | 9,19 | 9,74 | 10,29 | 0 |
| Retorno ao menu | 240 | 3,67 | 9,77 | 16,16 | 21,62 | 2 |

O quadro mais lento da entrada em voo coincidiu com a transição inicial. O contador de compilações de desenho aumentou em 11 na primeira vista externa e em cinco na primeira cabine. Não houve aumento durante a janela do impacto. A janela de 15 quadros centrada no impacto teve p95 de 8,78 ms e máximo de 9,30 ms. Já nos perfis vazios, seis dos 118 quadros seguintes à abertura do menu ultrapassaram 16,67 ms, com máximo de 46,97 ms. Em voo, o maior tempo nessas duas partidas foi 29,45 ms.

## Comparação com shaders pré-compilados

O [exportador para Windows](https://docs.godotengine.org/en/stable/classes/class_editorexportplatformwindows.html) oferece `shader_baker/enabled`. O [guia de compilação](https://docs.godotengine.org/en/stable/tutorials/performance/pipeline_compilations.html) descreve a necessidade de acesso à GPU durante a exportação e a dependência do driver para concluir os pipelines. Na bancada, habilitar a opção com `--headless` manteve o tamanho do pacote instrumentado inalterado. A exportação com Vulkan e a mesma opção ativa incorporou 92 arquivos de shaders e acrescentou 6,35 MiB ao PCK.

Nesse pacote, a primeira abertura em perfil vazio levou **43,19 s** até o primeiro desenho do menu e a segunda, **5,52 s**. O pico na entrada em voo foi 35,70 ms na primeira partida e 31,43 ms na seguinte. Foi um par exploratório e não demonstrou redução consistente. A preparação dos materiais da cabine e do meteorito continuou ativa.

**Decisão.** Manter o fluxo de exportação e o pré-aquecimento. Para avaliar a espera de abertura, registrar separadamente o primeiro desenho do menu e o contador de `boot.gd`. Tratar perfis novos e reutilizados como condições distintas. Os resultados cobrem a máquina e o driver do ensaio, com variação de carga. A amostra de partidas é pequena, por isso os percentis descrevem apenas os quadros dentro das transições.
