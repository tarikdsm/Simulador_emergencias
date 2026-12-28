# Após o toque

Em **Cenários → Após o toque**, o objetivo é parar o PT-SDV dentro da pista de grama. Há duas maneiras de concluir o estudo. Você pode pousar direto ou tentar arremeter depois do toque e interromper a manobra ao perceber pouca potência. Os comandos e as medidas abaixo valem exclusivamente para o jogo.

## O que consta no relatório

Em 24 de junho de 2020, um instrutor e um aluno voavam no Piper PA-28-140 de matrícula PT-IZO. Durante o treino na Fazenda Irohy, em Biritiba Mirim (SP), o avião tocou no primeiro terço de uma pista de grama de 750 × 23 m. A tripulação relatou pouca aceleração quando avançou a manete para arremeter. Ao tentar parar, o avião ultrapassou o limite da pista e terminou em uma vala com vegetação. Os dois ocupantes saíram ilesos. [Relatório A-077/CENIPA/2020, pp. 1 a 3](https://sistema.cenipa.fab.mil.br/cenipa/paginas/relatorios/rf/pt/RFS-PT-IZO_24_06_2020-AC..pdf#page=1).

O CENIPA registrou que os exames não permitiram estabelecer a causa da possível perda de potência. A simulação representa a resposta insuficiente relatada pelos pilotos e deixa a causa em aberto. [Conclusões do CENIPA, p. 9, itens k a o](https://sistema.cenipa.fab.mil.br/cenipa/paginas/relatorios/rf/pt/RFS-PT-IZO_24_06_2020-AC..pdf#page=9) e [cópia publicada pela ANAC](https://www.gov.br/anac/pt-br/assuntos/seguranca-operacional/gerenciamento-da-seguranca-operacional/relatorio-de-acidentes/arquivos/2020/PTIZO_24_06_2020AC..pdf).

## O que muda no jogo

O estudo usa o treinador fictício PT-SDV e a pista de grama de 770 × 28 m no vale leste. Você começa a 1.475 m da cabeceira, na proa 000°, com 190 m sobre o terreno local, 64 nós indicados, descida de 380 pés/min, 30° de flaps e 98 litros de combustível. O terreno sobe entre a posição inicial e a pista.

Com o motor funcionando e as rodas no solo após o toque, avançar a manete acima de 30% limita a potência disponível a 30%. A manete continua acompanhando o comando do jogador. Ao reduzir para 30% ou menos, o limite deixa de atuar. A caixa-preta marca a primeira tentativa. Uma arremetida iniciada e mantida em voo conserva a potência normal.

Esse limite é uma escolha do jogo para que a diferença entre a posição da manete e a potência seja perceptível. O relatório não fornece essa porcentagem. A versão jogável também usa outros flaps, relevo e configuração de pista. A distância de parada depende da dinâmica do treinador e das ações do jogador.

## Compare duas decisões no DualSense

1. **Aproxime-se.** Com a assistência padrão, mantenha a configuração inicial e observe a pista à frente. No voo de referência, a cerca de 13 pés de altura, o piloto de teste reduziu a potência com L2 e puxou o analógico esquerdo até pouco mais da metade do curso. Ao tocar, soltou o manche.
2. **Experimente a arremetida.** Após o toque, pressione Círculo uma vez para recolher uma posição dos flaps. Avance a manete com R2. Compare a posição da manete com a potência no HUD. Para interromper a manobra, reduza com L2 e freie com a cruz. O ensaio iniciou a frenagem cerca de quatro segundos depois do toque.
3. **Volte à decisão.** Entre em **Pausa → Rever voo**. Use L1 para voltar cinco segundos por vez e o direcional para ajustar um segundo por vez. Selecione um instante pouco antes do toque e pressione Quadrado para assumir o controle. Essa retomada conta como treino.
4. **Pouse direto.** Mantenha a potência reduzida e freie ao tocar. Compare o local de parada e a ausência do marcador de potência insuficiente. O [guia da caixa-preta](cenarios.md#rever-voo) também traz os comandos de teclado.

O jogo verifica a parada após um toque, com a manete em até 5% e o centro do avião dentro dos limites da pista. Também valem os critérios gerais de acidente e desprendimento de peças. O primeiro terço da pista e os instantes usados no ensaio são referências para comparar as trajetórias.

## Ensaio reproduzível

A hipótese é que o jogador possa concluir o estudo pelas duas escolhas e que demorar a reagir possa levar o avião além da pista. O [ensaio](../game/tests/brazil.gd) controla a aeronave com entradas virtuais a cada 0,1 s, mantendo os 120 passos de física por segundo do jogo. Para repetir no Windows depois de importar o projeto, execute na raiz pelo PowerShell.

```powershell
$godot = ".\.engine\Godot_v4.8-stable_win64_console.exe"
& $godot --headless --path game --script res://tests/brazil.gd
& $godot --headless --path game --script res://tests/brazil.gd -- populated
```

A segunda rodada inclui as construções e 110.711 árvores da região. Acrescente `telemetria` depois de `populated` para acompanhar a aproximação, a potência entregue e a posição da manete.

Nas duas rodadas, as três trajetórias tocaram 105 m após a cabeceira, com descida de 343 pés/min. A tabela mostra os resultados no Godot 4.8. A margem é a distância que restou entre o centro do avião e o fim da pista.

| Decisão após o toque | Potência máxima durante a corrida | Margem na parada | Avaliação |
|---|---:|---:|---|
| Frear direto | Menos de 1% | 406,3 m | Missão cumprida |
| Tentar arremeter e frear aos 4 s | 30% | 295,7 m | Missão cumprida |
| Tentar arremeter e frear aos 18 s | 30% | 49,3 m além do limite | Objetivo pendente |

Na revisão, o teste compara posição, orientação e potência a cada passo, além dos eventos e do resultado. Duas retomadas verificam se a decisão do jogador realmente muda o voo.

- Oito segundos antes do toque de referência, avançar a manete em voo levou a potência acima de 99%. O avião voltou a subir sem tocar a pista.
- Cerca de um segundo antes do toque, assumir o controle e optar por frear direto levou o avião exatamente ao ponto de parada da primeira trajetória, sem registrar a perda de potência.

O [teste dos controles](../game/tests/play_input.gd) também percorre o menu **Cenários**, inicia o estudo e repete a interrupção pela cena principal. Usa os eventos dos gatilhos, do analógico e dos botões do controle virtual até o registro da pontuação.
