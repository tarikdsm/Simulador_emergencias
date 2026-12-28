# Ruptura, contato e reprodução de peças soltas

Uma asa arrancada pode acertar outro obstáculo enquanto a fuselagem ainda se move. O [simulador de fragmentos](../game/sim/fragment.gd) avança no mesmo passo de 1/120 s do [avião](../game/sim/flight.gd). Ele funciona inclusive sem a cena 3D. A posição de uma peça solta depende dos passos simulados. Virar a câmera, mudar a qualidade gráfica ou voltar pela caixa-preta não altera a trajetória.

## Da estrutura à peça livre

O dano acumulado de cada semiasa, da empenagem, do motor, da hélice e das três pernas do trem pode provocar ruptura. Antes de criar o fragmento, o passo resolve o contato que causou a separação e a [deformação da estrutura](estrutura.md). O avião perde a contribuição aerodinâmica ou de apoio da peça. O [balanço de massa e inércia](inercia.md) transfere a cada fragmento a massa seca do componente, o combustível e a água que saíram com ele.

Cada parte tem um pivô conferido contra o GLB. A velocidade inicial soma a translação do avião e a rotação no braço do centro da peça. A variação da flexão pode acrescentar uma velocidade relativa limitada a 8 m/s e à energia cinética dos modos liberados. O avião recebe um impulso oposto. A hélice sai da posição efetiva do cubo, conserva a fase e recebe a rotação do eixo. A posição dos comandos e a forma das sondas ficam congeladas na separação.

O centro do motor e da empenagem incorpora a [deformação da célula](deformacao.md) no momento da ruptura. Cada sonda é deslocada conforme o ponto que representa. A origem da malha continua no pivô original, impedindo que a deformação seja aplicada uma segunda vez. O teste compara os dois referenciais e modifica as estações depois de salvar um instante, confirmando que uma restauração repetida preserva os mesmos vetores.

## Contatos

A integração usa gravidade, vento e resistência quadrática aproximada em relação ao ar. As sondas varrem o caminho entre duas orientações contra a grade de obstáculos da região. A primeira colisão de aproximação resolve um impulso normal no ponto, com atrito tangencial limitado. O cálculo combina a velocidade do centro e a de rotação do braço. O princípio está nas [notas de David Baraff sobre colisões entre corpos rígidos](https://www.cs.cmu.edu/~baraff/pbm/rigid2.pdf).

O modelo usa um tensor de inércia completo para as semiasas e uma aproximação isotrópica para as demais peças. Para direção normal unitária `n`, velocidade normal de aproximação `vn < 0`, braço de contato `r`, restituição `e`, massa `m` e tensor `I` em eixos mundiais no CG da peça, o impulso por unidade de massa é

~~~text
a = r × n
j = −(1 + e) vn / (1 + m a · I⁻¹ a)
~~~

No solo, a sonda mais penetrada identifica o ponto de apoio e o terreno fornece a normal local. Em uma semiasa lenta, a projeção adicional das velocidades das demais sondas próximas ao piso evita a oscilação de um apoio a outro. A água amortece mais o movimento. As peças podem entrar em repouso depois de 0,37 s com baixas velocidades de translação e rotação. A posição e a orientação permanecem registradas.

### Coberturas e pontes

Quando uma sonda atinge a face superior plana de uma caixa, a [grade de obstáculos](../game/world/obstacles.gd) informa também o retângulo e a rotação dessa face. A esfera pode começar parcialmente sobreposta. Para haver apoio, ela precisa alcançar a face superior no início do passo e seu centro deve terminar dentro da projeção horizontal da caixa. O cálculo respeita os limites da superfície mesmo nas construções giradas. A lateral de uma parede, a parte inferior da ponte e a ponta arredondada de um tronco continuam recebendo a resposta de impacto.

O fragmento usa a sonda mais penetrada para corrigir a altura e aplicar o mesmo atrito e amortecimento do piso pavimentado. Se outra sonda atingir uma parede no mesmo passo, o cálculo resolve a batida e verifica novamente a posição de apoio. Isso permite à peça parar sobre o teto e cair ao ultrapassar a borda. A pressão contínua sobre o apoio deixa de gerar uma nova batida a cada passo.

## Testes

~~~powershell
$g = ".\.engine\Godot_v4.8-stable_win64_console.exe"
& $g --headless --path game --script res://tests/fragment_test.gd -- --test
& $g --headless --path game --script res://tests/plane_validation.gd -- --test
& $g --headless --fixed-fps 120 --path game --script res://tests/perf_fragment_rest.gd -- --test --slopes
& $g --headless --fixed-fps 120 --path game --script res://tests/perf_fragments.gd -- --test --paired --endurance
~~~

O [ensaio de impactos e saltos no tempo](../game/tests/fragment_test.gd) separa o motor a 86 m/s contra uma parede de 5 cm e um tronco estreito. Confere a reversão da velocidade normal e a dissipação de energia em impulsos isolados. No pátio, uma asa atinge o poste a 3,38 s. Seis conjuntos se separam ao longo da queda. A hélice e a asa direita colidem com o hangar. O ensaio compara os estados de cada peça passo a passo e salta para nove instantes em ordem irregular. Também verifica o retorno ao voo original.

As 1.490 verificações dessa trajetória passaram na versão de desenvolvimento do Windows com a transferência de massa ativa. A caixa-preta preservou a trajetória em todas as buscas. A conferência independente da malha está no [teste do modelo](../game/tests/plane_validation.gd).

### Verificação do apoio

**Hipótese e critério.** Tratar o teto como apoio deve impedir a travessia da superfície e encerrar as colisões repetidas. O [teste de repouso](../game/tests/perf_fragment_rest.gd) solta as oito peças a partir de 2 m acima do piso e, em seguida, do teto do primeiro hangar. A velocidade inicial é de 1 m/s para baixo. Cada trajetória dura 20 s. A tolerância de penetração é de 5 mm em cada passo e o estado deve permanecer igual entre 10 e 20 s.

Antes da correção, cinco peças atravessavam a cobertura até o chão interno e três permaneciam ativas após 20 s. Com o apoio, todas ficaram sobre o topo a 10,36 m e entraram em repouso. As 70 verificações incluem também uma plataforma girada de 10 cm de espessura, um impacto a 86 m/s, sobreposições iniciais, descida pela borda, contato inferior e contato simultâneo com uma parede.

A opção `--slopes` solta cada peça junto a 32 árvores da base, em pontos igualmente espaçados no arquivo de posições. Na revisão de inércia, 187 de 256 trajetórias registraram uma ou mais colisões. Após 40 s, 215 peças tinham entrado em repouso e 41 ainda estavam ativas. Nenhuma ultrapassou cem contatos com obstáculos. Em piso e cobertura plana, todas as peças entraram em repouso.

### Tempo por passo e memória

O [ensaio de desempenho](../game/tests/perf_fragments.gd) cronometra o avanço da sessão e a gravação de comandos. A meta é manter o percentil 95 abaixo de 1 ms por passo a 120 Hz em voo e no impacto. A opção `--paired` repete as rupturas imobilizando os destroços já separados e compara a assinatura do movimento, dos danos e dos eventos da aeronave em cada passo. A opção `--endurance` preenche a gravação circular e mede a memória aos 60, 120 e 180 s.

A série histórica abaixo antecede a [transferência de massa e o tensor completo](inercia.md). Na revisão de inércia o teste pareado registrou o fim do movimento aos 7,59 s no poste, 9,96 s na encosta e 4,80 s no rio. A trajetória do corpo principal coincidiu em cada passo entre as execuções com os fragmentos livres e imobilizados após a separação.

Os tempos abaixo são medianas dos percentis 95 de cinco execuções em 28/12/2026, com Godot 4.8 em depuração no i7-11800H, sem renderização. O voo saudável dura 12 s. Os demais percursos duram 20 s cada. A encosta e o rio começam com os oito conjuntos soltos simultaneamente para testar a carga máxima de peças.

| Percurso | Passo completo | Com peças em movimento | Após repouso | Última parada |
| --- | ---: | ---: | ---: | ---: |
| Voo saudável | 0,123 ms | — | — | — |
| Colisão com poste | 0,228 ms | 0,270 ms | 0,097 ms | 9,07 s |
| Encosta com árvores | 0,174 ms | 0,192 ms | 0,118 ms | 7,67 s |
| Rio | 0,150 ms | 0,158 ms | 0,093 ms | 5,10 s |

Na janela de 0,1 s antes até 0,5 s após a colisão com o poste, o p95 mediano foi 0,234 ms. Entre os 12.000 passos das cinco repetições do poste, um chegou a 1 ms, durante uma cópia de estado. Na encosta, seis passos chegaram a 1 ms ou mais. Em nenhum percurso o p95 ultrapassou a meta. Nas quedas sobre o hangar, o cálculo isolado das oito peças em repouso entre 10 e 20 s levou 3 µs por passo no p95 mediano.

Nas buscas de 29 passos após o poste, o p95 mediano foi 6,92 ms. A gravação longa, com perda das três pernas do trem e da hélice em altitude, manteve 481 estados a cada segundo completo após encher o buffer. O aumento da memória interna do Godot foi de 12,27 MiB aos 120 s e 12,26 MiB aos 180 s. Sem ruptura, permaneceu em 10,08 MiB nas duas leituras. Esses valores excluem os recursos previamente carregados da cena e os vetores usados para cronometrar o teste.

## Limitações

Os contatos são aproximados. O simulador usa um número pequeno de sondas por conjunto e resolve até um impacto de obstáculo por peça a cada subpasso, além dos apoios. O teto físico é o topo plano da caixa de colisão. Telhas e inclinações da cobertura visual não são representadas. O simulador não calcula força de retorno dos fragmentos sobre o avião, colisão entre destroços, deformação posterior à ruptura ou danos aos edifícios. O contato de um fragmento com a água é mais simples que a amerissagem do avião. A transferência de massa e momento é medida no instante de ruptura, antes das forças externas. Os parâmetros não equivalem a ensaios de materiais.
