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

No solo, cada sonda esférica tem uma normal local e uma penetração assinada. Para um centro na altura `y`, piso em `h`, normal unitária `n` e raio `r`, a penetração é `r − (y − h) n.y`. Projetar o próprio raio reduzia o tamanho efetivo da sonda em uma encosta. Na placa de teste com raio de 15 cm e declividade de 120%, isso enterrava o apoio em 5,4 cm.

O maior valor positivo determina a correção de posição e o primeiro impulso. Em aproximações abaixo de 0,5 m/s a restituição no piso é zero. Em baixa velocidade, todas as peças com várias sondas passam por uma projeção adicional dos contatos próximos. Uma segunda passagem nas manobras mais lentas corrige o efeito de um apoio sobre o outro. As normais e penetrações são reutilizadas dentro do subpasso. A água tem amortecimento próprio.

### Equilíbrio em encostas

O [passo de voo](../game/sim/flight.gd) fornece a gravidade e o fator de densidade do ar. Para decidir pelo repouso em solo seco, o simulador estima a reação por unidade de massa que equilibra o peso e o arrasto com a peça parada. A compressão normal precisa ser positiva. O módulo da carga tangencial deve ficar abaixo de 0,53 vezes essa compressão. Em ar parado, o limite corresponde a uma rampa de 53%.

Quando duas sondas tocam planos diferentes, a simulação estima a repartição de carga pela projeção do centro de massa sobre o segmento entre os apoios. Exige que a linha da carga passe a menos de um quarto de raio desse segmento. Em uma cunha entre o solo e um tronco, a correção de posição segue a parede. O teste admite uma reação lateral compressiva se a distância até o obstáculo for de até 3 mm e a carga restante couber no limite de atrito do piso. Os impulsos laterais mantêm atrito e deixam a peça deslizar ao longo do tronco.

O repouso exige 0,37 s em baixa velocidade com apoio. O teste com duas superfícies exige velocidade abaixo de 0,15 m/s e rotação abaixo de 0,20 rad/s. A posição e a orientação ficam registradas. Uma peça que já entrou em repouso não volta a se mover se o vento mudar.

### Coberturas e pontes

Quando uma sonda atinge a face superior plana de uma caixa, a [grade de obstáculos](../game/world/obstacles.gd) informa também o retângulo e a rotação dessa face. A esfera pode começar parcialmente sobreposta. Para haver apoio, ela precisa alcançar a face superior no início do passo e seu centro deve terminar dentro da projeção horizontal da caixa. O cálculo respeita os limites da superfície mesmo nas construções giradas. A lateral de uma parede, a parte inferior da ponte e a ponta arredondada de um tronco continuam recebendo a resposta de impacto.

O fragmento usa a sonda mais penetrada para corrigir a altura e aplicar o mesmo atrito e amortecimento do piso pavimentado. Se outra sonda atingir uma parede no mesmo passo, o cálculo resolve a batida e verifica novamente a posição de apoio. Isso permite à peça parar sobre o teto e cair ao ultrapassar a borda. A pressão contínua sobre o apoio deixa de gerar uma nova batida a cada passo.

## Testes

~~~powershell
$g = ".\.engine\Godot_v4.8-stable_win64_console.exe"
& $g --headless --path game --script res://tests/fragment_test.gd -- --test
& $g --headless --path game --script res://tests/plane_validation.gd -- --test
& $g --headless --fixed-fps 120 --path game --script res://tests/perf_fragment_rest.gd -- --test --slopes --trace
& $g --headless --fixed-fps 120 --path game --script res://tests/perf_fragments.gd -- --test --paired --endurance
& $g --headless --path game --script res://tests/crush_review.gd -- --test
& $g --windowed --path game --audio-driver Dummy --resolution 1280x720 --script res://tests/crush_review.gd -- --test --capture
~~~

O [ensaio de impactos e saltos no tempo](../game/tests/fragment_test.gd) separa o motor a 86 m/s contra uma parede de 5 cm e um tronco estreito. Confere a reversão da velocidade normal e a dissipação de energia em impulsos isolados. No pátio, uma asa atinge o poste. Sete conjuntos se separaram na revisão de 30/12/2026. A hélice e a asa direita colidiram com o hangar. O ensaio compara os estados de cada peça passo a passo e salta para nove instantes em ordem irregular. Também verifica o retorno ao voo original.

As 1.494 verificações dessa trajetória passaram na versão de desenvolvimento do Windows com a transferência de massa ativa. A caixa-preta preservou a trajetória em todas as buscas. A conferência independente da malha está no [teste do modelo](../game/tests/plane_validation.gd).

### Verificação do apoio

**Hipótese e critério.** Tratar o teto como apoio deve impedir a travessia da superfície e encerrar as colisões repetidas. O [teste de repouso](../game/tests/perf_fragment_rest.gd) solta as oito peças a partir de 2 m acima do piso e, em seguida, do teto do primeiro hangar. A velocidade inicial é de 1 m/s para baixo. Cada trajetória dura 20 s. A tolerância de penetração é de 5 mm em cada passo e o estado deve permanecer igual entre 10 e 20 s.

Antes da correção, cinco peças atravessavam a cobertura até o chão interno e três permaneciam ativas após 20 s. Com o apoio, todas ficaram sobre o topo a 10,36 m e entraram em repouso. As 70 verificações incluem também uma plataforma girada de 10 cm de espessura, um impacto a 86 m/s, sobreposições iniciais, descida pela borda, contato inferior e contato simultâneo com uma parede.

### Rampas e encostas em 30/12/2026

**Hipótese e critério.** O repouso deve eliminar a alternância espúria de contatos e preservar o deslizamento quando as forças superam a aderência. A placa de quatro apoios percorre 15 cenários de oito segundos a 120 Hz. O teste exige erro de contato inferior a 0,1 mm, imobilidade dos casos estáveis entre 4 e 8 s e perda de altura dos casos móveis. O maior erro nas rampas sintéticas ficou abaixo de 0,001 mm. Esse número mede a integração perto da origem, em planos conhecidos.

| Condição da placa | Resultado aos 8 s |
| --- | --- |
| Rampas de 52% e 54% em ar parado | Repouso e descida a 0,039 m/s, respectivamente |
| Declividades de 80%, 120% e 300% | Descida a 0,729, 1,482 e 2,691 m/s |
| Rampa de 80%, parede a jusante ou a montante | Parada após oito contatos ou descida livre, respectivamente |
| Rampa de 51%, vento de 15 m/s a favor da descida | 0,278 m/s com a densidade de referência e repouso a 10% dela |
| Rampa de 80%, vento contrário de 25 m/s | Repouso com a densidade de referência e 0,244 m/s com metade dela |
| Rampa de 45%, vento favorável de 10 m/s | Repouso com g = 9,80665 m/s² e 0,101 m/s com g = 2 m/s² |

A opção `--slopes` solta oito peças junto a cada uma de 32 árvores igualmente espaçadas no arquivo de posições. Entre 35 e 40 s, uma descida precisa perder mais de 10 cm de altura e percorrer em linha reta mais de metade do caminho acumulado. A opção `--trace` mostra os valores por peça. Na série fixa, o teste também exige ao menos uma descida e nenhuma peça acima de cem contatos com obstáculos.

| Versão | Em repouso aos 40 s | Descendo | Fora do critério de descida | Mais de 100 contatos |
| --- | ---: | ---: | ---: | ---: |
| Revisão de inércia | 215 | 38 | 3 | 0 |
| Projeção em todas as peças com teste de rampa | 197 | 59 | 0 | 1 |
| Normais por sonda e apoio lateral | 198 | 58 | 0 | 0 |

As 379 verificações passaram. Das 256 trajetórias, 189 tocaram algum obstáculo e 60 continuavam ativas aos 20 s. Nos cinco segundos finais, a menor queda das peças ainda móveis foi de 11,3 cm e a menor razão entre deslocamento e percurso foi 0,753. O máximo de contatos foi 54, na perna direita do trem junto à árvore de índice 0.

O trem dianteiro junto à árvore 27 exemplifica uma trava física. O terreno local exigia coeficiente de atrito de aproximadamente 0,56. A reação normal do tronco reduziu a demanda no piso para 0,13. O protótipo sem esse apoio acumulou 868 contatos. Com o ajuste completo, a perna parou aos 6,475 s após seis contatos. O contador de colisões laterais continuou ativo em cada impacto.

Uma busca suplementar usou os índices `(7919 i + 7883) mod N` para i de 0 a 111, onde N é o total de registros de `trees.bin`. Aos 40 s, 706 das 896 peças estavam em repouso e 189 atendiam ao critério de descida. A perna restante perdeu 9,38 cm entre 35 e 40 s, percorreu 19,1 cm sem inverter a descida e parou aos 48,97 s. Duas asas ultrapassaram cem contatos. A asa esquerda da amostra 20 percorreu 2,74 m entre 5 e 10 s enquanto tocava o tronco. A direita da amostra 44 caiu 13,15 m e parou aos 3,23 s. O contador inclui impulsos sucessivos durante uma raspagem. O limite de cem serve para detectar regressões na série fixa.

### Esmagamento da cabine

**Hipótese e critério.** Em uma compressão lateral, o painel rígido, as hastes dos pedais e as botas podiam atravessar a porta ou o piso. O [ensaio de esmagamento](../game/tests/crush_review.gd) aplica sequências espelhadas de um, dois, três e seis choques em cada conjunto. Os valores de trabalho usados na entrada do modelo são 75 kJ no motor, 68 kJ na cabine e 14 kJ na cauda. O integrador limita a energia transferida. Após a convergência, o ensaio acrescenta dano visual de 90% e, no caso de três choques, expõe as junções para inspeção. A montagem é uma prova de deformação controlada.

O [ajuste do painel](../game/aircraft/frame.gd) estima uma base comum a partir de dois apoios laterais, do piso e de uma seção junto ao assento. A transição ocorre entre 18 e 36 mm de compressão. Uma reserva de até 4 cm acomoda o vinco local. Os instrumentos e pedais acompanham a base. O [piloto](../game/aircraft/crew.gd) alcança as novas posições do manche e da manete, com as [botas ligadas aos pedais](../game/aircraft/crew.gdshader). O ajuste preserva a câmera, as dimensões das mãos e a posição do tronco.

O ensaio sem janela passou em 542 verificações. No caso de três choques, os deslocamentos medidos foram 33,2 cm no motor, 22,1 cm na fuselagem e 7,8 cm na cauda. A diferença entre os deslocamentos das duas metades nas junções ficou abaixo de 0,01 mm. O teste também verifica a continuidade da pose na ruptura, a visibilidade das faces internas, as pegas das mãos, os pedais nos batentes e a restauração após reinício.

Com `--capture`, as 616 verificações incluem 25 PNG em `.cache/ciclo03/destrocos/` e 24 comparações de oclusão a 1280 × 720. A câmera lateral observa a região abaixo das janelas com o interior visível e oculto, sem sombras solares. O ensaio conta pixels cuja diferença em algum canal RGB supera 0,15 e exige menos de 0,005% da imagem. Com o painel fixo, de 11.404 a 25.730 pixels ultrapassaram o limiar. Com o ajuste, 21 casos ficaram em zero e os outros três em um pixel. No avião íntegro, as imagens de controle no solo, no ar e na cabine foram idênticas antes e depois. As vistas das junções expostas não mostraram frestas novas no motor ou na cauda.

As 31 [sondas de deformação na GPU](danos-visuais.md) passaram em três execuções no Godot 4.8 Forward+ com uma GeForce RTX 3070 Laptop a 1920 × 1080. A comparação ABBA de 144 quadros por estado manteve 333 chamadas e 334.624 primitivas. A mediana dos três p50 da GPU foi 1,300 ms com a curva zerada e 1,296 ms com a curva ativa. A diferença de 0,004 ms é menor que a dispersão entre execuções.

### Tempo por passo e memória

O [ensaio de desempenho](../game/tests/perf_fragments.gd) cronometra o avanço da sessão e a gravação de comandos. A meta é manter o percentil 95 abaixo de 1 ms por passo a 120 Hz em voo e no impacto. A opção `--paired` repete as rupturas imobilizando os destroços já separados e compara a assinatura do movimento, dos danos e dos eventos da aeronave em cada passo. A opção `--endurance` preenche a gravação circular e mede a memória aos 60, 120 e 180 s.

Na execução pareada de 30/12/2026 em Godot 4.8 sem janela, os p95 foram 0,102 ms em voo, 0,342 ms no poste, 0,362 ms na encosta e 0,221 ms no rio. A assinatura do avião coincidiu passo a passo. Todas as peças pararam aos 7,70 s no poste, 8,96 s na encosta de desempenho e 4,80 s no rio. Esse percurso na encosta é distinto das 32 quedas de 40 s.

Uma comparação de custo avaliou a reutilização dos planos de contato. A hipótese era evitar repetir consultas de altura a cada projeção. Cada versão recebeu os mesmos 720 estados de uma encosta com oito peças móveis, em quatro passagens por versão na ordem ABBA BAAB. O p50 por passo das oito peças caiu de 472 para 423 µs e o p95 de 821 para 581 µs nessa execução. A bancada mediu apenas o avanço dos destroços entre 6 e 12 s na árvore 0. Os tempos variam com a carga da máquina.

Uma segunda execução com `--paired --endurance` manteve o p95 dos quatro percursos em até 0,414 ms. A gravação de 180 s reteve 481 estados. Com quatro peças separadas, o uso de memória acima do início foi de 16,80 MiB aos 120 e aos 180 s. No avião íntegro, foi de 12,24 MiB nos dois instantes. Houve passos isolados acima do intervalo de 8,33 ms da simulação, com máximos de 10,17 ms com peças e 40,27 ms no avião íntegro. O ensaio não identifica a causa desses picos.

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

O equilíbrio em dois apoios usa uma normal média ponderada. O cálculo não resolve simultaneamente todas as forças e torques de um conjunto de contatos. A busca próxima ao solo cobre até onze raios na vertical, com base nas inclinações da malha atual. O perfil aparente da cabine depende de uma transformação aproximada do painel e de um único vinco por conjunto. Os ensaios de oclusão cobrem duas vistas laterais. Outras direções de choque ou deformações extremas ainda podem causar sobreposição de bancos, cabos e chapas. A representação do piloto não modela forças no ocupante.

Os contatos são aproximados. O simulador usa um número pequeno de sondas por conjunto e resolve até um impacto de obstáculo por peça a cada subpasso, além dos apoios. O teto físico é o topo plano da caixa de colisão. Telhas e inclinações da cobertura visual não são representadas. O simulador não calcula força de retorno dos fragmentos sobre o avião, colisão entre destroços, deformação posterior à ruptura ou danos aos edifícios. O contato de um fragmento com a água é mais simples que a amerissagem do avião. A transferência de massa e momento é medida no instante de ruptura, antes das forças externas. Os parâmetros não equivalem a ensaios de materiais.
