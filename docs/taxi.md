# Do pátio à pista 36

Este percurso usa o avião fictício do jogo, a assistência padrão e o tempo aberto. Em **Voo livre**, escolha **Pátio • motor desligado** e pressione **Options**. Para chegar a essa opção a partir da seleção inicial, pressione o direcional para baixo e depois para a esquerda.

## Como fazer o percurso no DualSense

1. **Ligue o motor.** O jogo já deixa **Partida** selecionada. Segure o direcional para cima por um segundo e solte. Se precisar rever a seleção, toque à esquerda ou à direita. O primeiro toque mostra o sistema atual e os seguintes percorrem a lista.
2. **Saia do pátio.** R2 aumenta a potência, L2 reduz e soltar o gatilho mantém a manete. Use pouca potência e procure chegar à primeira curva com 6 a 8 nós de velocidade no solo. A faixa amarela leva até a via paralela à pista.
3. **Vire à esquerda com L1.** Comece após cerca de 39 m, ainda uns 15 m antes do encontro das faixas. Solte o botão pouco antes da proa 180°. O avião ainda vira por um instante. Mantenha a faixa sob o nariz com toques curtos de L1 ou R1.
4. **Vire à direita com R1.** Após cerca de 326 m na reta, a faixa dobra em direção à placa **36 A**. Entre na curva a 6 a 8 nós e solte o leme pouco antes de 270°. A placa fica do outro lado do acesso.
5. **Vire à direita novamente.** Ao cruzar a borda branca da pista, use R1 para apontar o nariz para 000°. Procure o eixo branco tracejado. Reduza a potência com L2 e freie com a cruz para conferir o alinhamento.
6. **Decole.** Solte o freio e segure R2 até atingir potência máxima. Ao passar de 55 nós indicados, puxe o analógico esquerdo para trás e alivie quando as rodas saírem do chão.

O **Touchpad** abre ou fecha a ajuda com velocidade no solo e dicas da próxima curva. **Create** mostra o mapa. Ambos continuam disponíveis com o HUD oculto por **L3**. O avião continua andando enquanto esses painéis estão abertos. Feche a ajuda para enxergar a placa à direita. Na cabine, a tela central indica a velocidade no solo como **GS**. Na vista externa, **IAS** mostra a velocidade indicada, que pode diferir da velocidade no solo.

Use **Triângulo** para trocar de câmera. O analógico direito permite olhar para os lados. Na vista externa, a câmera volta gradualmente após soltar o analógico. Na cabine, ela mantém o olhar até o piloto centralizar com **R3**.

## Como reproduzir os ensaios

Com o projeto importado, execute estes comandos na raiz pelo PowerShell.

```powershell
$godot = ".\.engine\Godot_v4.8-stable_win64_console.exe"
& $godot --headless --path game --script res://tests/taxi_route.gd -- --test
& $godot --headless --path game --script res://tests/taxi_route.gd -- --test atraso
& $godot --headless --path game --script res://tests/play_usability.gd -- --test
```

O argumento `--test` isola as preferências e os recordes do jogador. Acrescente `telemetria` após `--test` no [ensaio de táxi](../game/tests/taxi_route.gd) para acompanhar a posição a cada segundo e a ajuda em cada etapa. Os testes usam a cena principal, as colisões da região e eventos de controle virtual. O programa de teste lê posição, proa e velocidade para decidir os comandos a cada 0,1 s. O avião avança pelos mesmos 120 passos de física por segundo usados no jogo.

### Referência no Windows com Godot 4.8

A hipótese era que o leme digital permitisse fazer as três curvas sem sair do pavimento, inclusive com algum atraso na resposta do piloto. Nas duas rodadas, o ensaio soltou o leme cerca de 7° antes da proa desejada. Nas retas, usou toques de 0,1 s com intervalo mínimo de 0,85 s entre os inícios das correções. A segunda rodada acrescentou 300 ms de atraso a cada pressão e soltura de L1 ou R1.

| Medida | Sem atraso extra | Com atraso de 300 ms |
|---|---:|---:|
| Táxi até parar no eixo | 472,7 m | 476,4 m |
| Maior desvio lateral na reta paralela | 0,74 m | 1,68 m |
| Velocidade máxima no táxi | 11,61 nós | 11,61 nós |
| Ações de leme até 50 m de altura | 27 | 26 |
| Corrida até sair do chão | 379,6 m | 379,7 m |
| Tempo desde o início até 50 m de altura | 162,5 s | 163,7 s |

Com o novo [modelo de hélice](helice.md), o avião manteve mais velocidade em marcha lenta. No primeiro ensaio com atraso, chegou à segunda curva a 11 nós, teve 102 amostras de rodas na grama e reprovou. O piloto de teste passou a usar menos manete na reta e a frear antes dessa curva se ainda estiver acima de 7,9 nós. As duas entradas na curva ficaram perto de 7 nós. Os limites de aprovação permaneceram iguais.

As duas rodadas passaram nas 32 verificações. As três rodas permaneceram sobre o pavimento nas amostras em solo, com as 110.711 árvores e os aviões estacionados presentes. O teste também confere a orientação das placas 36 e 18, as dicas, a parada antes da corrida e a subida sem danos. Os limites de regressão incluem desvio inferior a 3 m na reta, táxi abaixo de 13 nós e corrida entre 300 e 450 m. As medições não avaliam o conforto do controle físico nem a latência de uma conexão Bluetooth.

O [ensaio de uso](../game/tests/play_usability.gd) percorre o menu das 12 missões. Confere câmera, HUD, mapa, ajuda, partida pelo direcional e pela tecla I. Confirmar uma pane mantendo o botão pressionado deve deixar o motor desligado até uma nova pressão. Na missão 12, o teste compara a parada com e sem redução de potência. Em seguida retoma a gravação, consegue uma parada mais curta e verifica que o treino preserva o recorde anterior.
