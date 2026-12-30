# Jogabilidade e reprodução dos pousos

As quinze missões e os três casos inspirados em ocorrências reais tiveram solução com a assistência padrão. O [ensaio da pista 36](../game/tests/gameplay_routes.gd) reproduz as nove primeiras missões e os dois primeiros casos. O [ensaio de água, terra e grama](../game/tests/diversions.gd) cobre as missões 10 a 12. Há testes específicos para o [meteorito](../game/tests/meteor_route.gd), os [fenômenos meteorológicos](../game/tests/hazard_routes.gd) e o [caso brasileiro](../game/tests/brazil.gd). As rotas podem ser comparadas com terreno vazio ou com as 110.711 árvores e as construções. Os casos adaptam relevo, aeronave e tempos. Os comandos abaixo servem exclusivamente para o simulador.

## Como repetir no jogo

O analógico esquerdo comanda inclinação e arfagem. R2 aumenta a potência e L2 reduz. Solte o gatilho para manter a manete. Quadrado estende os flaps em etapas de 10°, círculo recolhe e X freia. L1 e R1 comandam o leme. A [carta e os instrumentos](interface.md) mostram a posição relativa à pista, a proa e a altura sobre o terreno em pés.

- **1 · Primeiro circuito.** Acelere a fundo, puxe o manche ao passar de 55 nós e alivie quando sair do chão. O circuito testado subiu acima de 100 m (328 pés), fez duas curvas à esquerda de meia volta separadas por um trecho para o sul e voltou à 36 com 20° de flaps.
- **2 e 3 · O último litro e Silêncio no vale.** Com a potência inicial, o motor para perto de 5 s. Na missão 2, mudar a potência altera a duração da reserva. Com as asas niveladas e os flaps recolhidos, o assistente busca 68 nós em planeio. O teste começou a puxar o manche para o arredondamento a cerca de 26 pés de altura.
- **4, 6 e 7 · Bomba, fogo e pitot.** Partindo da seleção inicial, use o direcional para a direita uma vez para mostrar a bomba auxiliar, duas para escolher combustível ou três para escolher o aquecimento do pitot. Pressione para cima para acionar. No ensaio, a ação veio aos 9 s, cerca de quatro segundos após a falha. Na 4, a potência voltou a superar 25%. Na 6, fechar a válvula extinguiu o fogo e o pouso ocorreu sem tração. Na 7, o indicador levou cerca de 10 s de aquecimento para voltar.
- **5 · Chuva na final.** O avião já começa com a proa voltada contra o vento lateral e 20° de flaps. O ensaio conservou a configuração na descida e usou toques de R1 perto do solo para alinhar o nariz com o eixo.
- **8 · Asa avariada.** Compense com o analógico para a direita após o choque. O piloto de teste chegou a cerca de 80 nós com baixa potência e flaps recolhidos. Manteve o comando à direita durante o arredondamento e deu toques de leme após o pouso para voltar ao eixo. Puxar demais e perder velocidade nessa fase dificulta manter as asas niveladas.
- **9 · Freio assimétrico.** Após o toque, alterne pressão e soltura de X. A referência usou ciclos de 0,7 s de freio e 0,3 s livre, com toques de L1 quando o nariz começou a desviar para a direita. A corrida chegou a 368 m.
- **10 · Entre duas margens.** Mantenha as asas niveladas na direção do lago. O ensaio reduziu a potência e puxou pouco mais de meio curso do manche nos últimos 7 m. A missão usa 500 pés/min como limite de descida no toque.
- **11 · Flaps travados.** O avião cruza uma encosta antes da pista de terra. O piloto de teste conservou cerca de um terço da manete até cruzá-la, reduziu e fez o arredondamento a cerca de 9 m sobre a cabeceira.
- **12 · Decolagem interrompida.** Acelere na pista de grama. A perda do motor ocorre ao passar de 44 nós de velocidade no solo. O ensaio usou L2 e X juntos um segundo depois, até parar na pista com a manete recolhida.
- **13 · Pedra no céu.** Compense a queda da asa esquerda com o analógico levemente à direita. A referência reduz a potência e corrige o rumo durante a descida. No toque, o desvio foi de 78 cm do eixo e a descida de 359 pés/min. O [ensaio de perfuração](perfuracao.md) compara nove massas e doze tempos de reação.
- **14 · Granizo na asa.** O dano se acumula enquanto o avião cruza a faixa. O piloto de referência começou a corrigir aos 12 s, recebeu 99 impactos e parou a 2,18 m do eixo. Aplicar a mesma correção aos 7 s resultou em excesso de comando e parada fora da pista.
- **15 · Microexplosão.** A corrente descendente se espalha perto do solo. A referência manteve potência máxima após avançar a manete aos 25 s e começou a reduzi-la aos 39 s. Tocou a pista a 423 pés/min. Sem reação, houve contato com o terreno antes da cabeceira.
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

### Referência da alfa 0.3.0 no Windows com Godot 4.8

Cada rodada teve 29 voos, com onze trajetórias de referência, onze reproduções e sete variações. A rodada com o relevo também foi executada numa cópia mínima, sem cache de classes do editor. Os resultados impressos coincidiram com os da rodada com obstáculos. Uma varredura independente na cerca oeste confirmou que a grade de colisões estava carregada.

O tempo vai da partida à avaliação de parada. Z diminui de +600 m na cabeceira 36 até −600 m na 18. A corrida soma a distância horizontal desde o primeiro toque. O desvio é o maior afastamento lateral do centro de gravidade em relação ao eixo desde esse toque. A razão vertical é a maior descida registrada nos toques e entra no histórico de missões. Em cada linha, valores menores nessa coluna representam um toque mais suave.

| Rota | Tempo (s) | Z no toque (m) | Descida (pés/min) | Corrida (m) | Desvio (m) | Z na parada (m) |
|---|---:|---:|---:|---:|---:|---:|
| 1 · Primeiro circuito | 330,6 | 132,1 | 71,6 | 223,7 | 1,52 | −91,5 |
| 2 · O último litro | 122,4 | 325,3 | 389,7 | 160,5 | 0,35 | 164,9 |
| 3 · Silêncio no vale | 123,3 | 284,6 | 392,6 | 155,0 | 0,39 | 129,7 |
| 4 · Bomba de combustível | 102,7 | −105,8 | 302,5 | 210,9 | 1,02 | −316,6 |
| 5 · [Chuva na final](aderencia.md) | 77,6 | 236,0 | 170,1 | 214,1 | 2,16 | 22,1 |
| 6 · Fumaça no capô | 98,6 | 185,0 | 353,8 | 186,0 | 0,39 | −0,9 |
| 7 · Indicação congelada | 111,9 | 136,1 | 301,5 | 246,1 | 0,06 | −109,9 |
| 8 · Asa avariada | 80,2 | 214,2 | 353,5 | 238,8 | 1,44 | −24,4 |
| 9 · Freio assimétrico | 68,4 | 152,7 | 342,7 | 368,3 | 2,93 | −215,6 |
| report-0 · Campo à vista | 87,8 | 335,8 | 323,0 | 232,2 | 0,69 | 103,7 |
| report-1 · O motor voltou | 163,6 | 424,4 | 365,1 | 189,8 | 0,47 | 234,7 |

### Margem de comando no pouso com a asa avariada

Na primeira execução após a mudança da empenagem, a trajetória com atraso tocou a 533,46 pés/min e deixou uma avaria de 0,0145% no trem dianteiro. A hipótese foi que iniciar o arredondamento 0,5 m mais alto e corrigir o rumo enquanto as rodas desaceleram daria margem em torno dos dois perfis de reação. Somente o piloto virtual do teste mudou. O avião, os limites de dano e os comandos do jogador permaneceram iguais.

Para repetir, use `& $godot --headless --path game --script $ensaio -- populated margens-8`. O teste combina cinco alturas de 7,3 a 7,7 m com três valores de manche (0,46, 0,48 e 0,50 do curso) e reação normal ou com três segundos de atraso. Acima de 10 nós em solo, o piloto dá toques de leme quando o erro supera 1,5°. A correção depende da distância ao eixo e se limita a 5° em cada sentido.

O critério adicional para a varredura é desvio inferior a 2 m, com a missão cumprida e sem dano adicional. Nos 30 pousos, o maior desvio foi 1,476 m e a maior descida no toque, 507,823 pés/min. Com 7,5 m e 0,48 de manche, a alternativa com atraso tocou a 429,17 pés/min.

### Outros pisos

Rode também `& $godot --headless --path game --script res://tests/diversions.gd -- populated`. O ensaio verifica o estado final, registra os comandos, compara posição e velocidade a cada passo da reprodução e retrocede pelo contato com a água.

| Missão | Tempo até a avaliação | Referência | Variação sem a correção |
|---|---:|---|---|
| Lago | 34,69 s | 385,37 pés/min e 42,46 m na água | 752,95 pés/min sem arredondar |
| Terra | 65,29 s | 15,9 m de folga na encosta e toque a 315,78 pés/min | Impacto na encosta ao cortar a potência cedo |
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
| Missão 8, controle neutro até três segundos após o choque | Missão cumprida, parada a 0,4 m à esquerda do eixo e nenhum dano adicional |
| Missão 9, freio contínuo sem corrigir com o leme | Objetivo pendente, parada 150,2 m à direita do eixo |
| Campo à vista, redução e arredondamento tardios | Pouso com avarias, hélice desprendida |

A bancada verifica o caminho de entrada e os efeitos simulados. Reconhecimento USB ou Bluetooth, vibração percebida, legibilidade da cabine e dificuldade para uma pessoa dependem de ensaios com o dispositivo físico. Para comparar o desempenho aerodinâmico em condições controladas, consulte [Física e validação](fisica.md).
