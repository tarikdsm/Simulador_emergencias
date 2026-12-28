# Jogabilidade e reprodução dos pousos

As quinze missões e os três casos inspirados em ocorrências reais tiveram solução com a assistência padrão. O [ensaio da pista 36](../game/tests/gameplay_routes.gd) reproduz as nove primeiras missões e os dois primeiros casos. O [ensaio de água, terra e grama](../game/tests/diversions.gd) cobre as missões 10 a 12. Há testes específicos para o [meteorito](../game/tests/meteor_route.gd), os [fenômenos meteorológicos](../game/tests/hazard_routes.gd) e o [caso brasileiro](../game/tests/brazil.gd). As rotas podem ser comparadas com terreno vazio ou com as 110.711 árvores e as construções. Os casos adaptam relevo, aeronave e tempos. Os comandos abaixo servem exclusivamente para o simulador.

## Como repetir no jogo

O analógico esquerdo comanda inclinação e arfagem. R2 aumenta a potência e L2 reduz. Solte o gatilho para manter a manete. Quadrado estende os flaps em etapas de 10°, círculo recolhe e X freia. L1 e R1 comandam o leme. A [carta e os instrumentos](interface.md) mostram a posição relativa à pista, a proa e a altura sobre o terreno em pés.

- **1 · Primeiro circuito.** Acelere a fundo, puxe o manche ao passar de 55 nós e alivie quando sair do chão. O circuito testado subiu acima de 100 m (328 pés), fez duas curvas à esquerda de meia volta separadas por um trecho para o sul e voltou à 36 com 20° de flaps.
- **2 e 3 · O último litro e Silêncio no vale.** Com a potência inicial, o motor para perto de 5 s. Na missão 2, mudar a potência altera a duração da reserva. Com as asas niveladas e os flaps recolhidos, o assistente busca 68 nós em planeio. O teste começou a puxar o manche para o arredondamento a cerca de 26 pés de altura.
- **4, 6 e 7 · Bomba, fogo e pitot.** Partindo da seleção inicial, use o direcional para a direita uma vez para mostrar a bomba auxiliar, duas para escolher combustível ou três para escolher o aquecimento do pitot. Pressione para cima para acionar. No ensaio, a ação veio aos 9 s, cerca de quatro segundos após a falha. Na 4, a potência voltou a superar 25%. Na 6, fechar a válvula extinguiu o fogo e o pouso ocorreu sem tração. Na 7, o indicador levou cerca de 10 s de aquecimento para voltar.
- **5 · Chuva na final.** O avião já começa com a proa voltada contra o vento lateral e 20° de flaps. O ensaio conservou a configuração na descida e usou toques de R1 perto do solo para alinhar o nariz com o eixo.
- **8 · Asa avariada.** Compense com o analógico para a direita após o choque. O piloto de teste chegou a cerca de 80 nós com baixa potência e flaps recolhidos. Manteve o comando à direita durante o arredondamento. Puxar demais e perder velocidade nessa fase dificulta manter as asas niveladas.
- **9 · Freio assimétrico.** Após o toque, alterne pressão e soltura de X. A referência usou ciclos de 0,7 s de freio e 0,3 s livre, com toques de L1 quando o nariz começou a desviar para a direita. A corrida chegou a 338 m.
- **10 · Entre duas margens.** Mantenha as asas niveladas na direção do lago. O ensaio reduziu a potência e puxou pouco mais de meio curso do manche nos últimos 7 m. A missão usa 500 pés/min como limite de descida no toque.
- **11 · Flaps travados.** O avião cruza uma encosta antes da pista de terra. O piloto de teste conservou cerca de um terço da manete até cruzá-la, reduziu e fez o arredondamento a cerca de 9 m sobre a cabeceira.
- **12 · Decolagem interrompida.** Acelere na pista de grama. A perda do motor ocorre ao passar de 44 nós de velocidade no solo. O ensaio usou L2 e X juntos um segundo depois, até parar na pista com a manete recolhida.
- **13 · Pedra no céu.** Compense a queda da asa esquerda com o analógico levemente à direita. A referência reduz a potência e corrige o rumo durante a descida. No toque, o desvio foi de 45 cm do eixo e a descida de 392 pés/min. O [ensaio de perfuração](perfuracao.md) compara nove massas e doze tempos de reação.
- **14 · Granizo na asa.** O dano se acumula enquanto o avião cruza a faixa. O piloto de referência começou a corrigir aos 12 s, recebeu 99 impactos e parou a 3,01 m do eixo. Aplicar a mesma correção aos 7 s resultou em excesso de comando e parada fora da pista.
- **15 · Microexplosão.** A corrente descendente se espalha perto do solo. A referência manteve potência máxima após avançar a manete aos 25 s e começou a reduzi-la aos 39 s. Tocou a pista a 431 pés/min. Sem reação, houve contato com o terreno antes da cabeceira.
- **Campo à vista.** Aos 9 s, a potência disponível cai para 5%. O teste alinhou com a pista, estendeu os flaps por etapas e reduziu a manete antes do arredondamento.
- **O motor voltou.** A irregularidade começou aos 6 s, a alimentação cessou aos 14 s e voltou aos 36 s. O motor retomou com a hélice ainda girando. A pane seca veio aos 58 s. A aproximação aproveitou a altura conservada durante a recuperação.
- **Após o toque.** Pouse na grama. Compare a parada direta com a tentativa de arremetida após o toque. A [análise das trajetórias](caso-brasileiro.md) mostra como uma decisão tardia consome a margem restante.

## Como comparar os pousos

Após importar o projeto, execute na raiz pelo PowerShell. O primeiro comando usa a região com o relevo e o vento do jogo. O segundo acrescenta as colisões da floresta e das construções. A última linha mostra as diferenças nos resultados impressos.

```powershell
$godot = ".\.engine\Godot_v4.8-stable_win64_console.exe"
$ensaio = "res://tests/gameplay_routes.gd"
$relevo = & $godot --headless --path game --script $ensaio
if ($LASTEXITCODE) { $relevo; throw "Falha no ensaio com relevo" }
$completo = & $godot --headless --path game --script $ensaio -- populated
if ($LASTEXITCODE) { $completo; throw "Falha no ensaio completo" }
$completo
Compare-Object ($relevo -match '^(ROTA|Alternativa) ') ($completo -match '^(ROTA|Alternativa) ')
```

Para inspecionar uma aproximação, use `-- populated 8` ou `-- populated report-1`. Os identificadores disponíveis são `1` a `9`, `report-0` e `report-1`. É possível indicar vários na mesma execução. A saída detalhada inclui altitude local, altura sobre o solo, velocidades, atitude, potência, flaps, comandos e danos.

### Referência no Windows com Godot 4.8

Cada rodada teve 29 voos, com onze trajetórias de referência, onze reproduções e sete variações. A rodada com o relevo também foi executada numa cópia mínima, sem cache de classes do editor. Os resultados impressos coincidiram com os da rodada com obstáculos. Uma varredura independente na cerca oeste confirmou que a grade de colisões estava carregada.

O tempo vai da partida à avaliação de parada. Z diminui de +600 m na cabeceira 36 até −600 m na 18. A corrida soma a distância horizontal desde o primeiro toque. O desvio é o maior afastamento lateral do centro de gravidade em relação ao eixo desde esse toque. A razão vertical é a maior descida registrada nos toques e entra no histórico de missões. Em cada linha, valores menores nessa coluna representam um toque mais suave.

| Rota | Tempo (s) | Z no toque (m) | Descida (pés/min) | Corrida (m) | Desvio (m) | Z na parada (m) |
|---|---:|---:|---:|---:|---:|---:|
| 1 · Primeiro circuito | 330,4 | 136,0 | 56,3 | 227,7 | 1,70 | −91,6 |
| 2 · O último litro | 122,4 | 325,3 | 389,7 | 160,4 | 0,35 | 165,0 |
| 3 · Silêncio no vale | 123,3 | 284,5 | 392,5 | 155,0 | 0,39 | 129,6 |
| 4 · Bomba de combustível | 102,7 | −105,6 | 302,2 | 211,4 | 1,16 | −316,9 |
| 5 · [Chuva na final](aderencia.md) | 77,6 | 238,2 | 191,1 | 217,8 | 3,09 | 20,6 |
| 6 · Fumaça no capô | 98,5 | 185,3 | 355,8 | 184,2 | 0,41 | 1,2 |
| 7 · Indicação congelada | 111,9 | 136,1 | 301,5 | 246,2 | 0,08 | −110,0 |
| 8 · Asa avariada | 80,6 | 220,8 | 461,2 | 253,6 | 9,01 | −32,6 |
| 9 · Freio assimétrico | 68,1 | 152,9 | 341,4 | 367,8 | 4,11 | −214,8 |
| report-0 · Campo à vista | 87,8 | 335,8 | 323,1 | 232,4 | 0,95 | 103,5 |
| report-1 · O motor voltou | 163,6 | 424,7 | 364,7 | 190,4 | 0,45 | 234,3 |

### Outros pisos

Rode também `& $godot --headless --path game --script res://tests/diversions.gd -- populated`. O ensaio verifica o estado final, registra os comandos, compara posição e velocidade a cada passo da reprodução e retrocede pelo contato com a água.

| Missão | Tempo até a avaliação | Referência | Variação sem a correção |
|---|---:|---|---|
| Lago | 34,69 s | 382,52 pés/min e 42,67 m na água | 753,02 pés/min sem arredondar |
| Terra | 65,07 s | 15,9 m de folga na encosta e toque a 314,78 pés/min | Impacto na encosta ao cortar a potência cedo |
| Grama | 30,12 s | Parada em 321,58 m desde o início da corrida | Frear sem reduzir a manete deixa o objetivo pendente |

O motor já está inoperante ao frear na grama. Por isso a distância nas duas tentativas é a mesma. O resultado da missão também exige reduzir a manete. Os limites são regras deste jogo.

## Hipótese e critérios

A hipótese é que cada cenário possa ser concluído desde a posição inicial por meio dos comandos disponíveis no controle. O piloto de teste decide a cada 0,1 s com acesso à telemetria do avião e ao eixo da pista. O analógico virtual tem valores em passos de 1/127. Os gatilhos, o leme e o freio usam entradas pressionadas ou soltas. [Pilot.sample](../game/play/pilot.gd) aplica zona morta, curva e velocidade de atuação a 120 Hz. Os botões de flaps e sistemas passam por [Commands.handle](../game/play/commands.gd). A dinâmica só avança por [Sortie.step](../game/play/sortie.gd). O código do ensaio fica fora da pilotagem do jogo.

O teste exige “Missão cumprida”, contato e parada na pista, velocidade no solo abaixo de 0,5 nó, desvio inferior a 12 m, toque abaixo de 550 pés/min e ausência de estol, excesso de velocidade ou desprendimento. Os únicos danos admitidos são até 10% no motor da missão 6 e 31% na asa esquerda da 8. Esses limites servem para detectar regressões nas trajetórias de referência. O jogo aceita outros pousos conforme o objetivo de cada missão.

O ensaio confere também os instantes das falhas, a sequência de paradas e retomadas do motor e a entrega de um único aviso de dano no passo do choque com ave. Em seguida, reinicia cada cenário e reutiliza as entradas gravadas em memória, sem recalcular comandos. Compara a cada passo posição, orientação, velocidades linear e angular e eventos da aeronave. Ao fim compara resultado, ocorrências, relógio, toques, danos e combustível. A igualdade exata vale para a reprodução dentro da mesma execução. A comparação pelo PowerShell usa os números impressos, sujeitos a arredondamento.

### Sete voos alternativos

| Variação | Resultado observado |
|---|---|
| Missão 3, pouso na grama 50 m a oeste do eixo | Objetivo pendente, a missão exige pista |
| Missão 6, fogo apagado e pouso na mesma faixa | Missão cumprida, pouso fora de pista |
| Missão 4, bomba auxiliar desligada | Objetivo pendente, motor parado mesmo na pista |
| Missão 7, aquecimento desligado | Objetivo pendente, indicador ainda obstruído |
| Missão 8, controle neutro até três segundos após o choque | Missão cumprida, parada a 8,2 m à esquerda do eixo e nenhum dano adicional |
| Missão 9, freio contínuo sem corrigir com o leme | Objetivo pendente, parada 124,9 m à direita do eixo |
| Campo à vista, redução e arredondamento tardios | Pouso com avarias, hélice desprendida |

A bancada verifica o caminho de entrada e os efeitos simulados. Reconhecimento USB ou Bluetooth, vibração percebida, legibilidade da cabine e dificuldade para uma pessoa dependem de ensaios com o dispositivo físico. Para comparar o desempenho aerodinâmico em condições controladas, consulte [Física e validação](fisica.md).
