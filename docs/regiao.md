# Serra do Vento e o vale do Rio das Antas

A região foi criada para voar a baixa altura e escolher locais de pouso. O aeroporto, as coordenadas e os arredores são fictícios. Na final da 36, o rio acompanha o lado esquerdo do avião até o Lago da Pedra, além do aeródromo. As colinas ao sul escondem parte da pista de terra. Perto da pista de grama, a serra fica à direita de quem decola para o norte.

## Ler a carta

A carta abre com Create ou Tab e mantém o norte para cima. O centro da pista asfaltada é a origem da simulação. Um metro para leste acrescenta um metro em X. Um metro para o norte subtrai um metro em Z. As cotas abaixo incluem os 750 m de elevação da origem. A altura AGL no HUD acompanha o terreno sob o centro de gravidade. O altímetro no painel usa a altitude sobre o nível de referência do mapa.

| Local | Centro X, Z em metros | Dimensões | Elevação |
| --- | --- | --- | --- |
| Pista principal 36/18 | 0, 0 | 1.200 × 30 m | 750 m |
| Pista de terra | −3.650, 1.570 | 880 × 26 m | 865 m |
| Pista de grama | 2.120, −260 | 770 × 28 m | 918 m |
| Posição de partida no pátio | 111, 150 | Aeronave orientada para oeste | 750 m |
| Superfície dos lagos e rios | Variável | Varia conforme a margem | 732 m |

### Aeroclube

A via de táxi corre paralela à pista, a 57 m do eixo. O pátio tem cinco aeronaves visitantes, vagas, hangares, torre, veículos estacionados, bomba de abastecimento, tanques e portão. Os aviões visitantes e a bomba são cenográficos. A posição dos obstáculos maiores é testada com as mesmas consultas usadas no voo.

Há quatro luzes de aproximação à esquerda de cada cabeceira, 257 m além do início da pista. Elas sinalizam o ângulo da linha entre o olho do piloto e o conjunto de luzes. Uma câmera externa mais alta não muda a leitura. Neste jogo, abaixo de 2°30′, as quatro luzes ficam vermelhas. A cada limiar de 2°30′, 2°50′, 3°10′ e 3°30′, uma luz fica branca. Duas vermelhas e duas brancas correspondem à faixa central. O ajuste segue a descrição do [PAPI pela FAA](https://www.faa.gov/about/office_org/headquarters_offices/ato/service_units/techops/navservices/lsg/papi) e a [especificação de instalação da CAAP](https://caap.gov.ph/wp-content/uploads/2024/10/Bid-No.-24-096-10-ALPHA-PurchaseInstallation-of-PAPI-System-at-San-Jose-Airport-Bid-Documents.pdf#page=46). A indicação virtual é um auxílio visual do jogo e não avalia obstáculos no caminho.

### Balizamento noturno

Selecione **Noite de lua** no voo livre ou no editor. As pistas de terra e de grama ficam às escuras. A pista principal tem luzes de borda brancas. Cada cabeceira mostra verde na entrada e vermelho visto de dentro da pista. As luzes azuis acompanham a via de táxi e sete barras de aproximação estão voltadas para quem chega de cada lado. As cores tomam por referência o [AIM da FAA, seções 2-1-4 e 2-1-10](https://www.faa.gov/air_traffic/publications/atpubs/aim_html/chap2_section_1.html). A disposição é própria do aeródromo fictício.

![Luzes da pista 36 no início da decolagem](imagens/noite.png)

Os [pontos luminosos](../game/world/night_lights.gd) de pista, pátio, mastros e casas usam uma única malha com 322 instâncias. A largura aparente depende da projeção de cada ponto e da altura em pixels do quadro. Isso deixa o balizamento visível a distância sem atravessar o terreno ou o painel. A tempestade atenua o alcance. Os quatro refletores do pátio iluminam o piso e os aviões próximos. Na versão diurna o lote e os refletores ficam ocultos.

O [teste de luzes](../game/tests/night_validation.gd) executa 63 verificações sem janela. Com a GPU, adiciona dez medidas de cor nos pixels da cabeceira, das bordas e do táxi nas duas direções. A borda é amostrada a 1.245 m e 4.056 m, com o circuito isolado sobre fundo preto. A avaliação das obstruções usa as capturas de aproximação da cena completa.

~~~powershell
& .\.engine\Godot_v4.8-stable_win64_console.exe --path game --resolution 1280x720 --script res://tests/night_validation.gd -- --test
~~~

## Relevo, campos e água

O mapa ocupa 32.768 × 32.768 m, ou cerca de 1.074 km². A [semente 783964](../tools/terrain.py) define as serras, duas bacias, o rio principal e afluentes, a posição das fazendas e dos grupos de árvores. A máscara do aeródromo nivela as pistas e protege a área de manobra. O gerador traça as estradas, separa os talhões, atribui uma direção de plantio e distribui 110.000 árvores. Os [pomares e jardins](fazendas.md) acrescentam 711. A densidade concentra-se no vale e nas rotas próximas ao aeródromo.

O [refinamento do terreno](../tools/watershed.py) amostra ruído ao longo da direção local de escoamento e escava sulcos em mais de uma escala. A técnica se inspira em [Real-Time Terrain Enhancement](https://onlinelibrary.wiley.com/doi/10.1111/cgf.14992). O processo gera relevo estilizado. Ele não modela transporte de sedimentos nem reproduz dados topográficos do Brasil.

Na primeira malha, o [teste das pistas auxiliares](../game/tests/auxiliary.gd) detectou colisão com o morro 188 m após o fim da pista de terra e 136 m depois da pista de grama. O gerador agora esculpe passagens nas serras e redistribui 818 árvores, sem alterar a encosta ao sul da pista de terra. Com o mesmo roteiro e a mesma carga, as rodas deixam a terra após 543,6 m e a grama após 453,6 m. A partir de 100 m depois da pista, a altura mínima sobre o terreno foi de 14,9 m e 13,0 m, respectivamente. A medição vai até 4,65 km depois de cada pista.

A grade de 2.049 × 2.049 amostras tem espaçamento de 16 m e armazena elevações em ponto flutuante. A [consulta física](../game/world/region.gd) e a [malha visual](../game/world/landscape.gd) mais próxima usam a mesma diagonal em cada célula. Ao longe o terreno simplifica para 32, 64 e 128 m entre vértices. Sulcos, material do pavimento, marcas, tufos, pequenas peças das fazendas e cercas decorativas não criam um obstáculo por pixel. Árvores têm volumes simplificados e os edifícios usam caixas orientadas.

O terreno se repete ao cruzar a borda. As fileiras opostas compartilham alturas. Ao passar de 16.384 m para qualquer lado, o jogo recentraliza a posição horizontal sem mudar altitude, atitude ou velocidade. Os detalhes da área habitada reaparecem ao voltar ao vale. Não há cobertura contínua do planeta.

O [gerador de ondas](../tools/waves.py) cria um campo periódico de alturas e inclinações. O [material de água](../game/world/water.gdshader) combina quatro escalas e orientações, com variação de velocidade e intensidade por clima. O princípio de separar ondulações amplas da variação fina da normal é explicado por [Mark Finch em GPU Gems](https://developer.nvidia.com/gpugems/gpugems/part-i-natural-effects/chapter-1-effective-water-simulation-physical-models). Na amerissagem a esteira usa tempo, posição de entrada do casco, velocidade inicial e posição atual para acompanhar a frenagem, inclusive na caixa-preta. Ondas pequenas e espuma são visuais. A física usa a superfície média.

## Reproduzir os recursos

Todos os arquivos necessários para jogar já fazem parte do projeto. Para experimentar com os geradores, execute na raiz em um ambiente Python isolado. Os comandos regravam os recursos correspondentes em `game/art`. Revise a diferença e as posições de colisão antes de aceitar uma semente nova.

~~~powershell
python -m venv .cache/geradores
$python = ".\.cache\geradores\Scripts\python.exe"
& $python -m pip install -r tools/requirements.txt
& $python tools/terrain.py
& $python tools/waves.py
& $python tools/forest/generate.py
& $python tools/farm/surfaces.py
& $python tools/aircraft/static_light.py
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\test.ps1 -BothTerrains
~~~

O [ensaio de região](../game/tests/world_validation.gd) compara bordas, altitudes, pista, sinalização de aproximação e colisões no pátio. Para uma inspeção visual, use a cena [world_views.gd](../game/tests/world_views.gd) com a pasta de saída explícita.

~~~powershell
$null = New-Item -ItemType Directory -Force .cache/vistas
& .\.engine\Godot_v4.8-stable_win64_console.exe --path game --resolution 1600x900 --script res://tests/world_views.gd -- --test "--out=$((Resolve-Path .cache/vistas).Path)"
~~~
