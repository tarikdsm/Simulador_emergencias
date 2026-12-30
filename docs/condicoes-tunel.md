# Repetir uma condição no túnel

Uma condição guarda o estado do corpo de prova, do ar e da propulsão em um instante. A **base** é a medição com que você compara a atual. A **série** acompanha mudanças no tempo. Uma condição salva pode virar base ou ponto de partida de várias séries.

## Fazer um par de ensaios

1. Abra **Teste de vento**. Escolha **Cruzeiro** e ajuste o vento. Em **Vento → Salvar ou abrir condição…**, escolha o primeiro espaço e use **Salvar aqui**.
2. Mude a velocidade ou mova um comando. Guarde o segundo caso em outro espaço. O seletor mostra modelo, data, velocidade, direção e motor. Em um espaço ocupado é necessário confirmar **Substituir**. A seleção inicial dessa confirmação é **Cancelar**.
3. Restaure o primeiro caso. Marque a base com **B / L1 + Cruz**. Restaure o segundo sem trocar de modelo. O ensaio fica pausado. A comparação conserva a primeira medição.
4. Abra **Análise** com **R1 + Cruz**. Para comparar o escoamento em um ponto, volte à bancada e use **M / R1 + Quadrado**, depois **P / Touchpad**. Veja os [comandos de corte e volume](volume.md#comandos).

As setas ou o direcional mudam o espaço na horizontal e a ação na vertical. **Cruz / Enter** confirma. **Círculo / Esc** cancela. Ao manter L1 ou R1 pressionado, o rodapé mostra os atalhos. Durante uma série, você pode salvar um instante. Encerre a série antes de restaurar outro.

## Rever uma sequência de voo

Em **Voos salvos → EX**, escolha **Mergulho quase vertical**. Em **Dados do voo** (T ou Touchpad), leve a amostra ao túnel com **F2 / Create**. Abra **Rever sequência** com **F3 / L1 + Create**. A câmera continua livre e a bancada acompanha os comandos, a propulsão, o ar relativo e a abertura na asa da gravação.

![Velocidade no instante de menor deslocamento horizontal](imagens/sequencia.png)

| O que fazer | Teclado | Controle |
| --- | --- | --- |
| Reproduzir ou pausar | Espaço | Cruz |
| Alternar ritmo, de 1× a 0,1× | T | R1 |
| Recuar ou avançar um segundo | ← / → | Direcional esquerdo / direito |
| Avançar ou recuar um passo de 1/120 s | ↑ / ↓ | Direcional para cima / baixo |
| Trocar vento e trajetória | I | L1 |
| Alternar vetores, fluxo e câmera | V, F, C | Quadrado, L3, Triângulo |
| Congelar o instante para editar na bancada | Esc | Círculo |
| Voltar ao ensaio anterior sem aplicar | F3 | Create |

Clique no cabeçalho para alternar as leituras. Arraste a régua ou clique no triângulo branco para voltar ao instante de entrada. O laranja recupera a marca de comparação. No mergulho, a componente horizontal atinge 0,028 m/s aos 11,242 s porque a trajetória está a −89,974°. A componente vertical é −62,66 m/s. A [análise de forças](manobras.md) separa a mudança de direção da variação de rapidez.

As velocidades sobre o solo vêm do gravador. A balança calcula as forças de cada condição com o modelo nivelado e fixo. Ao saltar de instante, as linhas de corrente podem precisar de alguns quadros para acompanhar o novo vento. A base de comparação permanece disponível ao congelar. A gravação original continua no ponto de entrada nas duas saídas.

## Levar um incêndio ao túnel

Em **Voos salvos → EX → Fumaça na cabine**, use **T / Touchpad** para abrir **Dados do voo**. Escolha um instante na linha do tempo. Use **Shift / L2** com as setas para refinar a seleção em passos de 1/120 s. Pressione **F2 / Create**. A posição fica guardada na revisão durante todo o ensaio.

Em **Motor → Ensaio de vazamento**, altere **Combustível** para **Fechado** e retire a pausa com **Espaço / Options**. Observe a vazão cair, o consumo da película e o fim da chama. Para comparar com outra decisão, salve o ponto de partida em **Vento** antes de mudar a válvula. O exemplo **Balança → Corte após 10 s de voo** do [painel offline](painel-ensaios.md) mostra o ensaio completo.

| Instante do voo | O que a bancada recebe | Resultado observado |
| --- | --- | --- |
| 5,000 s | Linha ainda íntegra no fim da amostra 600 | O evento da missão não dispara de novo dentro do túnel |
| 5,008 s | Primeira leitura de vazamento | O combustível chega ao escape |
| 5,300 s | Película, metal quente e tempo acumulado de ignição | Com alimentação, a chama aparece dois passos depois, em 5,317 s no relógio original. Cortando antes, a chama não aparece |
| 10,000 s | Chama ativa e 1,213 g de combustível na superfície | Após o corte, a última queima termina aos 0,275 s. O indicador de dissipação zera aos 1,908 s |
| 36,000 s | Motor já avariado | A proteção do suporte pode cortar a alimentação ao avançar |

![Linha rompida e queima ativa no instante trazido do voo](imagens/cofre.png)

Ao buscar outra amostra, a [cena da bancada](../game/aircraft/tunnel_stage.gd) limpa as partículas anteriores e recompõe uma pluma aproximada a partir do vento e da intensidade naquele ponto. A operação de [avanço local das partículas no Godot](https://docs.godotengine.org/en/stable/classes/class_gpuparticles3d.html#class-gpuparticles3d-method-request-particles-process) mantém o relógio do ensaio em pausa. A pluma é uma indicação visual. O calor e o dano vêm da massa consumida pelo modelo do cofre.

O [modelo de motor](motores.md) distingue o instante de uma pane da resposta do equipamento. Ao copiar uma linha já rompida, o painel conta o tempo no suporte. Se houver chamas na entrada, informa que a ignição já ocorreu no voo. A ruptura no voo pode ter origem em missão, comando, evento programado, sorteio do cenário ou impacto. O registro do voo conserva a causa e a cronologia.

A cópia inclui o motor a pistão e a hélice ainda presos ao avião. Conserva potência, rotação, configuração do eixo, fluido acumulado, aquecimento, ignição, válvulas, bomba, estado elétrico, danos no conjunto e falhas de motor, potência parcial, bomba e alternador. O relógio da falha intermitente conserva sua fase. O comando **Reiniciar com escape frio** instala um conjunto reparado. Se o motor ou a hélice se desprendeu, o suporte abre sem propulsão.

O corpo permanece nivelado e sem giro. O suporte usa a célula e a distribuição de massa de referência com a carga, o combustível e a perfuração escolhidos. Não reproduz o impacto, alagamento, deformação, outras peças ausentes nem o vazamento do tanque. Mantém a quantidade de combustível selecionada por reposição. O ar acompanha o instante escolhido dentro da faixa de operação. A trajetória, os acontecimentos seguintes da missão, o piloto e os danos do voo original ficam na caixa-preta.

## O que fica salvo

- Velocidade, direção do vento, altura sobre o piso, altitude de referência, gravidade, propriedades do gás, amplitude, período e fase de rajada.
- Deflexões, carga, massa, centro de gravidade, área e comprimento de referência. No PT-SDV, posição e diâmetro da abertura.
- Instalação e estado do motor. Um ou dois jatos preservam individualmente a rotação, a posição da válvula, o braço, a orientação e os parâmetros de resposta.
- O PT-SDV, o paraquedas e o planador incluído são remontados pelo jogo. Para uma [malha externa](modelos-tunel.md), monte o mesmo arquivo antes de restaurar, com as mesmas unidades, frente e topo. A identificação depende da geometria neutra, dos eixos e das articulações. Uma alteração da triangulação pode exigir novo registro.

A câmera, as ferramentas de visualização, a base e o ajuste de atmosfera do voo livre ficam fora do arquivo. As três posições são independentes das seis gravações de voo. Elas ficam em `%APPDATA%\Godot\app_userdata\Serra do Vento\ensaios\condicoes`. O formato local `bancada/1-pt-sdv/5` grava apenas dados, sem malhas ou caminhos para reabrir arquivos. Um registro inválido ou incompatível é recusado. O jogo relê e confere a cópia temporária antes de substituir o espaço escolhido.

### Colunas adicionais da balança

O [gravador](../game/play/tunnel_log.gd) acrescenta seis medidas ao CSV de análise, perfil ou série. `motor_origin_s` dá o instante de origem do motor no voo, ou −1 no ensaio comum. `carried_line` vale 1 quando o ensaio recebeu uma linha já rompida. Nesse caso, `rupture_s = 0` marca o início da bancada. `flame_s = 0` identifica uma ignição já registrada na entrada, inclusive durante a dissipação. Valores −1 indicam eventos ainda não registrados na bancada.

`ignition_s` é a duração efetiva de aquecimento acumulada para a ignição, ponderada pelo oxigênio disponível. `prop_damage` é a fração de dano à hélice. `interlock` identifica o corte de proteção. `motor_faults` soma os códigos de avaria do motor (1), potência parcial (2), bomba (4) e alternador (8). `series_s` é o relógio da gravação. O arquivo contém o estado inicial e mais uma linha por passo simulado.

## Como conferir

A hipótese é que uma condição possa reproduzir um transiente sem deslocar sua fase ou o ponto do voo. O critério é igualdade de todas as leituras da balança na abertura e a cada avanço do par de ensaios. Uma tentativa inválida deve deixar o estado atual intacto. O objetivo de tempo para a ação de salvar é p95 inferior a um quadro de 60 Hz, com leitura de três resumos em menos de 5 ms.

- [Leitura de sequência](../game/tests/lab_sequence.gd) compara a balança a montagens independentes e preserva o gravador. O ensaio completo percorreu 51.049 passos, 1.700 marcos e 1.164 comparações de bancada nos quatro exemplos. A [interface](../game/tests/sequence_play.gd) passou em 46 verificações sem renderização e 53 com Vulkan, incluindo o retorno antes da ignição.
- [Estado do suporte](../game/tests/lab_conditions.gd) conferiu 27 pares e 6.190 verificações. Inclui seis predefinições, quatro modos de gás, motores em transição, vazamento, queima residual, falhas transferidas do voo, malhas, truncamento, erro de soma e substituição.
- [Controles da janela](../game/tests/tunnel_archive.gd) exercita o controle virtual, o mouse e o teclado, inclusive depois de fechar a bancada. Verifica proteção da série, confirmação de troca, abertura pausada e recusa de outra montagem.
- [Transferência do voo de fumaça](../game/tests/tunnel_replay.gd) abre a gravação distribuída em seis instantes, testa o corte, a restauração e o retorno. As 72 verificações sem renderização preservaram cada estado completo da caixa-preta.
- Em dois processos do Godot 4.8 no Windows, painel OBJ, planador e visitante GLB recuperaram a identificação e o estado dos dois jatos. Os registros mediram 2.584 a 2.588 bytes. Em 100 ciclos sem renderização, depois de cinco aquecimentos, alternando hélice e dois jatos nos seis ensaios, salvar levou 4,05 ms na mediana, 12,33 ms no p95 e 19,53 ms no pior caso. Os p95 dos três resumos e da restauração foram 1,84 e 1,99 ms. A gravação é síncrona, somente sob comando, e pode demorar mais em outros discos.

Os resultados são do simulador. Não constituem instruções de operação de uma aeronave.
