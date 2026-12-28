# Clima e iluminação

O menu oferece Céu aberto, Vento cruzado, Tempestade, Fim de tarde, Neblina matinal e Noite de lua. Céu aberto e Vento cruzado mantêm a iluminação original. A escolha de horário muda a visibilidade e as sombras sem criar vento adicional.

## Referências visuais

| Perfil | Referência | Composição no vale |
| --- | --- | --- |
| Dia | [Kloofendal 48d Partly Cloudy](https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky) | Luz alta, cores neutras e bruma de distância. |
| Fim de tarde | [Qwantani Sunset](https://polyhaven.com/a/qwantani_sunset_puresky) | Sol à esquerda da final da pista 36, sombras longas e reflexo no lago. |
| Manhã | [Kloppenheim 06](https://polyhaven.com/a/kloppenheim_06_puresky) | Sol filtrado pelas nuvens a nordeste. A névoa fria se acumula nas áreas baixas. |
| Tempestade | [Kloofendal Overcast](https://polyhaven.com/a/kloofendal_overcast_puresky) | Céu encoberto, nuvens baixas em movimento e áreas com cortinas de chuva. |
| Noite de lua | Céu gerado pelo jogo | Lua à esquerda da pista 36, cirros finos, estrelas e bruma azul sobre a serra. |

Os panoramas vêm da Poly Haven sob [CC0 1.0](https://polyhaven.com/license). Os dois novos arquivos HDR 4K foram obtidos sem edição das distribuições [Qwantani Sunset](https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/4k/qwantani_sunset_puresky_4k.hdr) e [Kloppenheim 06](https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/4k/kloppenheim_06_puresky_4k.hdr). As somas MD5 foram conferidas nos manifestos oficiais de [Qwantani](https://api.polyhaven.com/files/qwantani_sunset_puresky) e [Kloppenheim](https://api.polyhaven.com/files/kloppenheim_06_puresky). As origens também constam em `game/art/NOTICE.txt`.

O centro luminoso medido em Qwantani está no azimute 216° e na elevação 6,02°. Em Kloppenheim está a 220,3° e 4,61°. O material do céu reposiciona essas regiões para 331° e 10° ao entardecer, e 35° e 12° pela manhã. A luz direcional segue os mesmos ângulos. A exposição do céu visível é ajustada separadamente da luz refletida, para preservar o detalhe ao redor do sol.

### Noite de lua

Na final da pista 36, a lua aparece sobre a crista à esquerda, a 340° de azimute e 8,2° de elevação. O disco usa um diâmetro aparente estilizado de aproximadamente 1° para permanecer legível em movimento. A luz que projeta as sombras e o reflexo na água fornece a direção do disco. A bruma ganha densidade perto do solo e separa as silhuetas das encostas.

O desenho é original. A região visível do céu usa projeção estereográfica para distribuir as estrelas sem uma emenda no norte. O brilho de cada ponto considera a área do pixel. A distribuição é fictícia e permanece fixa durante o voo. O shader reutiliza o campo de ruído tridimensional das nuvens para criar os cirros, a faixa de estrelas mais densas e as manchas do disco lunar. Essa composição dispensa um panorama adicional e mantém o céu independente do relógio de renderização.

## Integração com o voo

`Landscape.set_weather(mode, daylight)` aceita dia (0), fim de tarde (1), manhã (2) e noite (3) em `daylight`. A opção Noite de lua usa o índice 5 no menu e começa com `mode == 0`. Uma tempestade manual ativa `mode == 2`. Durante o dia ela substitui o panorama. À noite, as nuvens encobrem o disco e as estrelas, a visibilidade diminui e a iluminação permanece noturna entre os clarões. Repetir o comando mantém os parâmetros. Os quatro arquivos HDR são carregados antes do voo, e a atualização do mapa de reflexos é incremental.

`Weather.sync` usa o relógio da região, inclusive com a câmera parada. A camada de ar é limitada pela profundidade da primeira superfície opaca. A névoa fica abaixo de 288 m na coordenada vertical do cenário. Na tempestade, o teto varia espacialmente, com nuvens até 1.520 m. Clarões difusos iluminam as nuvens e o avião. Cada pulso dura menos de meio segundo e retorna ao mesmo ponto ao recuar no replay.

A chuva usa uma única chamada de desenho com 23.552 partículas em um cubo periódico de 32 m. A velocidade relativa ao vento define a orientação e o comprimento das estrias. A água aderida segue a geometria do para-brisa e das janelas, com material próprio e teste de profundidade. O vidro original preserva o acabamento e sua visibilidade. O sol, o fim de tarde e a noite clara dispensam o desenho do volume, da chuva e das gotas.

O sistema visual lê a região e o avião. As rajadas, as correntes descendentes e o vento continuam a cargo de `Region.wind`. As nuvens e a água no vidro são aproximações visuais. O teto variável não altera a sustentação nem cria novas falhas.

## Validação

**Hipótese.** Concentrar os efeitos na tempestade e na manhã permite mudar a iluminação em voo sem travar o primeiro quadro com chuva. Preparar os três materiais de transparência durante a abertura evita a [compilação sob demanda do Godot](https://docs.godotengine.org/en/stable/tutorials/performance/pipeline_compilations.html). As instâncias usadas nesse preparo duram um quadro e têm área projetada nula.

**Percurso.** A câmera acompanha a mesma aproximação da pista 36 em todas as fases. A trajetória vai de 128 a 107 m de altitude, com Z de 2.610 a 2.270 m. Cada fase dura três segundos, após três segundos de aquecimento. O teste alterna dia e tempestade em oito intervalos e percorre os quatro céus em doze. Inclui avião, instrumentos, vegetação e cenário. A rota prescrita exclui o custo da dinâmica, da interface e do som.

**Critérios.** A meta em 1080p é manter o percentil 95 do quadro em até 16,67 ms e o percentil 99 em até 25 ms, sem pausa acima de 50 ms. A mudança de horário deve preservar exatamente posição, velocidade e atitude quando os comandos e o vento são iguais.

**Resultados.** Medição anterior à inclusão da noite, com Godot 4.8 estável, Windows, Forward+ Vulkan, i7-11800H e RTX 3070 Laptop. Qualidade 1, resolução nativa de 1.920 × 1.080, MSAA 2× e sincronização vertical desligada. Tempos em milissegundos.

| Fase | Quadro p95 | Quadro p99 | Máximo | GPU média |
| --- | ---: | ---: | ---: | ---: |
| Dia | 15,60 | 17,98 | 19,89 | 3,23 |
| Tempestade externa | 10,80 | 13,59 | 16,53 | 4,69 |
| Tempestade na cabine | 12,02 | 13,14 | 14,97 | 5,92 |
| Fim de tarde | 14,75 | 17,42 | 20,98 | 3,15 |
| Neblina matinal | 13,33 | 16,19 | 17,41 | 3,86 |
| Alternância entre dia e tempestade | 12,33 | 16,29 | 18,96 | 4,02 |
| Alternância dos quatro céus | 12,61 | 17,36 | 20,03 | 3,82 |

Foram 3.618 quadros, com p95 de 13,26 ms e p99 de 16,86 ms. Em 43 quadros a duração passou de 16,67 ms. Nenhum passou de 33,33 ms. A memória de vídeo medida pelo Godot atingiu 739,5 MiB. Não houve compilação de desenho nas sete fases. Na primeira versão dos efeitos, foram duas na entrada da tempestade e uma na primeira troca para a cabine.

Antes da revisão, o p99 na alternância entre dia e tempestade era de 26,81 ms e o máximo de 30,69 ms. Na referência diurna o p95 era de 14,28 ms e a média da GPU de 2,75 ms. O cenário e a aeronave também mudaram entre as medições, o que impede atribuir a diferença inteira ao clima. Em três rodadas de desenvolvimento, a média da GPU na tempestade externa foi de 4,71 ms com todos os efeitos, 3,45 ms sem o volume e 4,78 ms sem as gotas e a chuva. A última diferença ficou abaixo de 0,1 ms. São amostras curtas na máquina de referência.

O ensaio determinístico com a noite fez 6.158 verificações, incluindo 3.600 passos físicos a 120 Hz com horários distintos. Na segunda metade de cada voo, o teste ativou a mesma tempestade nas duas simulações. Não houve divergência.

Na revisão visual em 1080p e qualidade 1, o percurso produziu 34 capturas, 12 delas noturnas. Na final da pista 36, a luminância média de nove pixels na direção da lua foi de 0,914 com céu aberto e 0,091 na tempestade, na escala de 0 a 1 da captura. A verificação da direção do disco também passou em 720p nas qualidades 0 e 2.

Na final diurna, ao entardecer, na neblina e sob chuva, foram comparadas as cores do céu antes e depois da inclusão da noite. As 27.000 amostras coincidiram. A amostragem em 1080p usou um pixel a cada quatro em ambos os eixos, a partir de (460, 0), num retângulo de 1.000 × 108 pixels em cada imagem.

Na comparação da cabine em 1080p, a água alterou 1.870 amostras na visada e nenhuma nas áreas medidas do painel e da coluna. As verificações de 720p nos perfis 0 e 2 também passaram. A comparação usa o mesmo instante, uma amostra a cada dois pixels em cada eixo e diferença mínima de luminância de 0,035. A área verificada da coluna segue a inclinação e o estreitamento da borracha, sem avançar sobre o vidro ou a borda do painel.

## Como repetir

Na raiz do projeto, use o PowerShell após a importação dos recursos. As capturas e relatórios ficam em `.cache/weather`.

```powershell
$godot = ".engine/Godot_v4.8-stable_win64_console.exe"
& $godot --path game --headless --audio-driver Dummy --script res://tests/weather_validation.gd -- --test
$route = @("--path", "game", "--position", "4500,3000", "--audio-driver", "Dummy",
    "--disable-vsync", "--resolution", "1920x1080", "--script", "res://tests/weather_route.gd",
    "--", "--test", "--quality=1", "--extra")
& $godot @route --inspect
& $godot @route --inspect --moon-only
& $godot @route
```

O modo `--inspect` grava solo, final, cabine e altitude. A opção `--extra` inclui clarão, janela lateral, painel, topo da nuvem, visada oposta ao sol e final curta na névoa. O ensaio sem `--inspect` grava `route.json`. Use `--without-volume` ou `--without-rain` para isolar custos e `--out=CAMINHO` para separar rodadas.

Use `--moon` para acrescentar a noite clara e a tempestade noturna ou `--moon-only` para isolar essas duas condições. Com `--inspect --extra`, a sequência noturna inclui o reflexo no lago, o céu estrelado, a final curta na cabine e o pico de um clarão. A inspeção projeta a direção da luz sobre a imagem e verifica se o disco aparece no solo, na final e no para-brisa. Sob tempestade, a mesma região deve escurecer.
