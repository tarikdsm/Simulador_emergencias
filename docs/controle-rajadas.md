# Controle, rajadas e percepção de velocidade

No PT-SDV `pt-sdv/5`, a câmera pode dar a impressão de queda quase vertical. Para conferir, selecione **Configurações → HUD externo → Trajetória**. A mira menta acompanha a velocidade em relação ao solo e o sinal dourado aponta o nariz. A faixa mostra as componentes horizontal e vertical em m/s. Em uma curva com vento forte, a velocidade indicada em nós pode continuar alta mesmo quando o avanço sobre o terreno diminui.

A hipótese do ensaio foi que a orientação da trajetória, a variação do vento ou o movimento da câmera poderiam explicar o pouco avanço aparente. Procuramos também mudanças de velocidade sem impulso correspondente e novas entradas em estol depois de aliviar o manche. Os resultados abaixo são do jogo, sem validação em aeronave real.

## Quatro casos reproduzíveis

Com o projeto importado, rode o [ensaio do controle virtual](../game/tests/control_gust.gd) na raiz do repositório.

```sh
godot --headless --path game --script res://tests/control_gust.gd
```

O ensaio usa **Voo livre**, assistência completa, altura inicial de 450 m, tanque cheio, flapes recolhidos e nenhuma pane. Cada posição do analógico é arredondada para múltiplos de 1/127 e mantida por 0,1 s. O jogo aplica a zona morta de 11%, a sensibilidade de 0,84 e a curva de resposta de [Pilot](../game/play/pilot.gd) a 120 Hz. As porcentagens a seguir indicam o deslocamento físico solicitado ao controle virtual.

* **Retomada no Lago da Pedra.** Mantenha o manche no centro por 1 s, avance até 72% entre 1,0 e 1,4 s e mantenha. De 3,3 a 3,65 s, inverta até cabrar 100%. Segure R2 de 3,2 a 5,6 s. Solte o manche aos 6 s. O ensaio termina aos 14 s.
* **Curva no Passo da Serra.** Selecione Tempestade e acrescente +12 m/s ao vento. Partindo do centro, de 1,0 a 1,4 s, leve o analógico a 72% para a direita e 68% para trás. Inverta a rolagem de 5,0 a 5,6 s, mantendo a cabrada. Solte aos 9,5 s. A manete permanece na posição de partida. O ensaio termina aos 15,5 s.

Chamamos de H a velocidade horizontal do centro de massa sobre o solo. H no ar é a norma da componente horizontal após subtrair o vetor do vento **no instante em que H foi mínima**. O excesso local é o maior valor da incidência de uma semiasa menos seu limite de estol durante o ensaio. Quando negativo, a semiasa ainda tem margem.

| Partida e tempo | H mínima (m/s) | H no ar (m/s) | Excesso local | Entradas em estol |
| --- | ---: | ---: | ---: | ---: |
| Retomada, 56 KIAS, céu aberto | 32,15 | 32,15 | −0,49° | 0 |
| Retomada, 56 KIAS, tempestade | 37,03 | 32,08 | +0,78° | 2 |
| Retomada, 66 KIAS, tempestade | 38,28 | 33,60 | −1,28° | 0 |
| Curva, 66 KIAS, tempestade e +12 m/s | 13,13 | 31,93 | −0,88° | 0 |

A curva passa pelo menor avanço aos **7,708 s**, ainda subindo a 3,73 m/s. Nos eixos horizontais X e Z, a velocidade no ar é aproximadamente (−31,88, +1,78) m/s. Somar o vento (+19,12, +1,33) m/s dá (−12,76, +3,11) m/s no solo. A trajetória de descida mais inclinada ocorre depois, aos 11,167 s, com H de 17,74 m/s, vertical de −5,25 m/s e ângulo de −16,49°. Aos 15,5 s, H chega a 20,77 m/s e a vertical a +0,45 m/s.

### Rajada durante a retomada

A 56 KIAS iniciais, o estol aparece de 3,925 a 4,200 s e de 4,733 a 5,008 s. Nos dois intervalos o jogador ainda pede cabrada máxima e o avião avança mais de 40 m/s. Na primeira entrada a carga chega a 1,68 g. Entre 3,800 e 4,000 s, a velocidade ascendente do ar passa de 1,27 a 2,07 m/s. O profundor já está aliviando de +0,614 a +0,074, no limite de 2,7 unidades de curso por segundo. A incidência global ainda aumenta de 12,81° para 15,55°.

Para separar os efeitos, em bancada mantivemos o vetor de vento constante a partir de 3,2 s, com o valor exato desse instante. As duas entradas desapareceram. Ao fixar só o vento vertical ou só as componentes horizontais, restou uma entrada em cada caso. No voo sem essa intervenção, reduzir a cabrada para 88% produziu um único episódio de 0,167 s. Esses resultados são compatíveis com a mudança do vento relativo, a inércia de arfagem e o tempo de resposta do profundor.

A [simulação](../game/sim/flight.gd) usa a incidência local que gerou a força do passo. A leitura de ataque do painel já usa a orientação e o vento ao fim dele. A rolagem, o aileron, a deformação e a derrapagem também afetam as semiasas. Assim, o ângulo do painel pode diferir da incidência que disparou o estol. O aviso começa 4,1° antes do limite local. Para sair do estado de estol, a margem precisa voltar a pelo menos 0,9°. A sinalização depende de haver mais de 18 KCAS em voo.

## Alcance da verificação

A bancada ampliada usou 704 trajetórias. Parte delas repete condições de outras séries para isolar uma variável. Os números são contagens de ensaios, sem interpretação probabilística.

| Série | Voos | Resultado |
| --- | ---: | --- |
| Assistência, 66, 88, 104 e 120 KIAS, céu aberto e tempestade | 136 | 22 voos com aviso, nenhum estol. H mínima de 28,88 m/s e margem mínima de 0,65° |
| Extensões com baixa velocidade, vento cruzado, rajadas, cortes de potência e variação de altura ou comando | 426 | 19 voos com estol e 21 entradas. Nenhuma entrada após soltar. H mínima de 13,13 m/s |
| Variação de massa e centragem em bancada | 70 | Três estóis, todos com a carga mais à ré. Nenhuma nova entrada após soltar |
| Início manual e alívio no mesmo modo ou com transferência para a assistência | 72 | Três novas entradas em 36 alívios ainda em manual. Nenhuma nas 36 transferências assistidas |

A primeira série inclui curvas e oitos, inversões rápidas, rolagem, picada e retomada, cabrada, redução e reposição de potência e pedal oposto. A maior variação do vetor horizontal foi de 0,0801 m/s em um passo. Para verificar o impulso, comparamos a variação da velocidade do centro de massa à integral das forças aerodinâmicas, da hélice e da gravidade no passo, considerando a atualização de massa. O maior resíduo nessa série foi inferior a 0,000004 m/s. Essa comparação verifica o integrador. Ela não mede a precisão das polares ou do campo de vento.

A massa inicial da série de centragem variou de 1.019 a 1.292 kg. Com 135 kg a 1,5 m à ré, o centro de massa se deslocou 0,157 m. A mesma carga central ou a 1,5 m à frente não produziu estol nos 14 casos de cada montagem. A velocidade da origem da célula diferiu em até 0,078 m/s da velocidade do centro de massa pela rotação. Medido no centro de massa, o resíduo por passo ficou abaixo de 0,000006 m/s. Essas cargas são condições experimentais.

Em manual, a partir de 120 KIAS no Lago da Pedra, 1.400 m acima do terreno e céu aberto, aplicamos R2 de 1,0 a 3,5 s e cabrada de 88% de 1,0 a 6,0 s, com a rampa inicial de 0,4 s. Aos 5,042 s, H chegou a 1,24 m/s. O avião ainda subia a 36,53 m/s. O ângulo da trajetória era +88,05° e o nariz apontava +74,77°. Ao soltar o manche e ativar a assistência aos 6 s, o estol existente cessou aos 6,433 s. Aos 11,208 s a trajetória passou por −68,70° com H de 14,34 m/s. Para inspecionar uma queda quase vertical gravada, veja [Mergulho quase vertical](manobras.md).

### Limite com cabrada prolongada

Em outros 32 ensaios, mantivemos de 88% a 100% de cabrada por aproximadamente 14 a 17 s, com potência elevada. Houve seis entradas após soltar, distribuídas por quatro voos, todos na tempestade. O assistente ainda pode chegar a uma condição de baixa energia e estolar novamente com uma rajada.

No caso de **88 KIAS iniciais**, repita a retomada de 100% no Lago da Pedra e só solte o manche aos **18 s**. Nesse instante a indicação caiu para 45,60 KIAS. O estol apareceu aos 18,008, 19,392 e 20,325 s. A segunda entrada ocorreu a 42,56 KIAS. A última terminou aos 20,692 s. Ao manter o vento constante desde o alívio, restou somente a primeira entrada, por cerca de 0,2 s. O estado aerodinâmico que originou essa primeira leitura já existia no instante do alívio. Nenhum desses eventos exigiu cancelar a velocidade de translação ou alterar a sinalização.

## Retorno da câmera externa

A [câmera](../game/play/view.gd) mantém a direção por 1,35 s após o último comando. O retorno automático agora acelera durante 0,18 s por `smoothstep`. O deslocamento do vetor angular em cada quadro é o fator dessa rampa multiplicado por `min(4π Δt / 3, |olhar| (1 − exp(−5,75 Δt)))`, em radianos. Isso limita o retorno a 240°/s e conserva a desaceleração perto do centro. O acompanhamento da aeronave pode somar rotação a esse movimento.

O analógico ou o mouse retoma o comando imediatamente. R3 ou V centraliza a vista sem esperar a rampa. Na cabine a direção escolhida permanece fixa em relação ao avião.

Em voo nivelado a 88 KIAS com a câmera externa a 60 Hz, medimos o maior giro entre quadros e o tempo total com a direção do movimento fora do campo de visão de 16∶9, incluindo a órbita manual e a espera.

| Analógico direito | Giro anterior | Giro atual | Tempo fora antes | Tempo fora agora |
| --- | ---: | ---: | ---: | ---: |
| 70% à direita por 1 s | 7,16° | 4,00° | 1,93 s | 2,07 s |
| 100% à direita por 1,2 s | 16,08° | 4,00° | 2,53 s | 2,92 s |

O limite de 180°/s também foi testado. Reduzia o giro a 3° por quadro, mas demorava 3,12 s para reenquadrar a direção após olhar para trás, contando o período em que o vetor ficou fora de vista. O limite escolhido reduz o tranco e antecipa esse reenquadramento.

A comparação em bancada repetiu nove rotas sem câmera, na cabine a 60 Hz e na externa a 30, 60 e 120 Hz, com três órbitas e uma vista sem intervenção. As 126 execuções preservaram os estados finais e as assinaturas de movimento a cada 0,1 s. Em 35.235 quadros sem órbita, a transformação da câmera foi idêntica à anterior. A verificação foi geométrica, sem renderizar imagens ou medir fluidez da GPU.

Também conferimos 13 capturas Vulkan a 1.600 × 900, qualidade 1, com avanço fixo de 60 quadros por segundo e dois passos de física por quadro. A órbita externa de 1,2 s chegou a 176,01° na pista e no ar. Ao soltar o analógico, o retorno atingiu 240,00°/s nos dois casos. A mira de trajetória reapareceu quando entrou no campo de visão em voo. Na cabine, uma deflexão de 72% por 1,2 s deixou a vista a 98,62° até o toque em R3, 2,5 s após soltar o analógico. Os comandos foram enviados pela interface de controle virtual do jogo.

Há dois limites de interpretação. Na curva de menor avanço, sem mover o olhar, a velocidade horizontal do olho a 60 Hz permaneceu acima de 95% da do centro de massa. Durante uma órbita, a câmera pode se deslocar contra a trajetória. Em alguns ensaios o olho avançou a menos de 20% da velocidade horizontal do avião por até 0,10 s, mesmo com H acima de 10 m/s. Em um mergulho, o vetor do movimento pode também apontar para baixo na tela enquanto há avanço sobre o terreno. Para examinar essa diferença, compare as duas velocidades do HUD e o ângulo da trajetória na gravação.
