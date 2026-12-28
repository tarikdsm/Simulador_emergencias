# Granizo e microexplosão no vale

A final da pista 36 começa com o céu aberto nas missões 14 e 15. As nuvens se formam sobre a célula, e a luz continua atingindo os terrenos fora da sombra. Da cabine, a posição das pedras, as marcas no vidro e a direção das gotículas ajudam a perceber a travessia. A pista permanece uma referência visual, inclusive à noite.

## De onde vêm os efeitos

`HazardFX.bind(plane, landscape)` prepara as malhas quando a aeronave e o terreno já existem. As texturas de altura e de ruído tridimensional vêm de `Landscape` e `Weather`. O gelo, o relevo das mossas, as fraturas e as nuvens são gerados pelo jogo, sem arquivos de arte adicionais.

A cada quadro, `sync` lê o estado de `Region.hazards` e a pose exibida do avião. O relógio vem da simulação de 120 Hz. A taxa do replay regula a extensão dos rastros. Os impactos, o vento e as alterações de trajetória pertencem ao [modelo físico](fenomenos.md). A câmera e o volume desenhado dependem dessa simulação e não aplicam forças ao avião.

O escalar `local_rain` representa a chuva local na aeronave. Alimenta a água no vidro e o som. Na tempestade geral, o lote de chuva de fundo já cobre a região e o lote local de riscos fica oculto.

## Granizo assimétrico

As pedras próximas são icosaedros irregulares. Cada uma gira em torno de um eixo próprio e leva uma cauda translúcida orientada pela velocidade do gelo em relação ao avião. A malha inicial representa pedras com diâmetro de 20 a 42 mm. Há um tamanho aparente mínimo à distância para conservar a leitura em movimento. A posição usa uma célula periódica de 36 m no mundo, com atenuação nas extremidades. O eixo longitudinal e a faixa de concentração seguem os da célula física.

O campo de pedras é uma amostragem visual. Os ricochetes usam os seis contatos mais recentes registrados no voo. O cálculo parte do ponto de choque na superfície fletida e considera a rotação da aeronave, o vento relativo e a gravidade. Para cada contato, um grupo de lascas e um sopro de gelo pulverizado se dissipam em até 237 ms. O desenho se recompõe diretamente no instante solicitado pelo replay.

A física guarda até 14 mossas por asa e cinco marcas no para-brisa. A passagem adicional de material usa os mesmos vértices do revestimento. A normal, o brilho, a sombra e a tinta exposta dão relevo à depressão. Essa representação preserva a silhueta da malha. O recorte do meteorito continua aberto porque fica atrás do bordo de ataque e tem superfície própria. As fissuras acompanham a inclinação e a curvatura do vidro. As marcas somem ao recuar para antes do impacto ou iniciar outro voo.

## Microexplosão

A camada volumétrica integra a densidade entre a câmera e a primeira superfície opaca, limitada ao volume da célula. A amostragem varia com a qualidade gráfica. A base irregular da nuvem alimenta cortinas verticais mais densas perto do núcleo. O terreno sob a célula recebe uma sombra difusa que se dissipa até a borda. O perfil noturno preserva o azul da lua e a leitura do balizamento.

Perto do solo, as partículas de névoa e poeira consultam o mapa de elevação. O escoamento radial usa a velocidade e a escala de alcance do modelo, com movimento aproximado ao longo da vida de cada partícula. A fração de poeira diminui sobre o lago. Os efeitos não simulam erosão, suspensão individual de grãos ou deformação das árvores.

## Verificação

**Hipótese.** Reutilizar as texturas, agrupar a precipitação e preparar as variantes de material durante a abertura deve evitar compilações no instante do encontro. Fora dos eventos, os lotes ficam ocultos e os materiais originais são preservados. Depois do granizo, só as superfícies efetivamente marcadas precisam da passagem adicional.

**Critérios.** O teste deve reencontrar as mesmas marcas e ricochetes após recuar, limpar os materiais ao recomeçar e manter os instrumentos livres. O custo é comparado com os controles da mesma trajetória, resolução e qualidade no ensaio de desempenho. A meta é não compilar novas superfícies ou chamadas de desenho durante o encontro.

**Ensaio.** Na raiz do projeto, após a importação dos recursos, use o PowerShell.

```powershell
$godot = ".engine/Godot_v4.8-stable_win64_console.exe"
& $godot --path game --audio-driver Dummy --position 4500,3000 --resolution 1920x1080 `
    --script res://tests/hazard_visuals.gd -- --test --inspect --quality=1 --extra
```

Os arquivos ficam em `.cache/hazards`. Os argumentos `--hail-only` e `--burst-only` selecionam uma das missões. As vistas laterais e junto ao solo usam câmeras de inspeção. A opção `--extra` inclui a noite, a tempestade noturna com granizo e a combinação de perfuração com mossas. O teste acrescenta uma abertura na asa esquerda especificamente para verificar a sobreposição dos dois danos.

### Resultados

As 17 vistas passaram em 1080p na qualidade 1 e em 720p nas qualidades 0 e 2. No percurso com comandos neutros houve 101 contatos, 14 mossas à esquerda, sete à direita e cinco marcas no vidro. A primeira marca do para-brisa surgiu no passo 1.191, aos 9,925 s. A verificação de replay avançou e recuou sobre o choque no bordo de ataque, recuperando os mesmos dados de marcas e ricochetes.

Para isolar as fissuras, a câmera ficou imóvel aos 41 s, após a dissipação da célula. A segunda captura removeu apenas as marcas de vidro. A comparação usou uma amostra a cada dois pixels em cada eixo e um limiar de 0,045 na luminância de 0 a 1. Em 1080p, 1.118 amostras mudaram na janela. Nenhuma das três configurações apresentou mudanças na área medida do painel.

No [ensaio de desempenho](desempenho.md) em 1080p e qualidade 1, o p95 do tempo de quadro variou de 6,66 a 9,35 ms entre as quatro fases com fenômenos. A meta de ausência de compilações foi alcançada para o granizo. Na microexplosão, o Godot registrou duas compilações tardias de desenho na vista externa e uma na cabine. Não houve novas compilações de superfície nessas fases. A medição inclui a aproximação completa e não identifica qual objeto gerou cada compilação.
