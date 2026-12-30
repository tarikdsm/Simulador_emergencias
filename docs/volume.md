# Como o vento passa pela asa

Abra **Teste de vento → Asa perfurada → Sonda 3D → Mapa 2D**. Com o teclado, bastam **6** e **M** no túnel. O centro da sonda fica na abertura. O primeiro corte congela uma condição. Selecione **Volume 3D** e, após o cálculo, **Ver em 3D**. Gire a câmera até enxergar a face de baixo e procure as linhas rosas que entram na asa.

![Plano no centro da abertura e linhas do campo equilibrado](imagens/volume.png)

- Mude a camada para atravessar a asa lateralmente. Desligue o plano para ver somente as linhas. Desligue as linhas para examinar o gradiente de cores sem obstruções.
- Volte ao mapa. Em **Vertical**, confira o sinal da velocidade Y. Na configuração inicial ela é positiva no centro do furo. Compare **Campo inicial** com **Volume 3D** na mesma camada. A escala de cores permanece fixa entre as camadas e as duas soluções.
- Volte ao túnel e altere **Fluxo vertical** de +6° para −18°. Deixe o diâmetro em 50 cm e o vento em 42 m/s. Repita a medição. O jato muda de sentido com a diferença de pressão. Para comparar sustentação e momento de rolagem, use a opção **Comparar com asa íntegra** na aba **Avaria**.
- Para medir outro lugar, mova a mira no mapa e use **Levar à sonda**. Ajuste a extensão da régua e abra outro corte. Se a passagem ocupar poucas células, diminua a extensão. O ar fora do volume fica a cargo do campo inicial.

![Leitura da velocidade no plano central do volume](imagens/corte.png)

## Comparar o vento no mesmo ponto

Em **Asa perfurada → Avaria → Comparar com asa íntegra**, a bancada guarda como base o mesmo avião com a abertura fechada. Volte da análise com Esc ou Círculo. Abra o mapa e use **P / touchpad** para ver **Atual − base**. Calcule **Volume 3D** com B ou L3 e aguarde as duas medições. Em Z ou Create, gire a câmera e atravesse a asa com Q e E ou os gatilhos. Para conferir os valores volte ao mapa.

![Diferença de velocidade vertical em um ponto comum das duas medições](imagens/diferenca-asa.png)

Para comparar outras condições, marque uma base na bancada com **B / L1 + Cruz**. Também é possível marcar a primeira diretamente no mapa com **P / touchpad**. Feche o mapa, altere um comando e abra de novo. Um toque em **Comparar** usa a base, outro em **Ver atual** retorna aos valores absolutos. Substitua a base a qualquer momento na bancada. A marcação retém o vento naquele instante, as superfícies defletidas e os estados transitórios dos motores. A projeção da base só começa quando solicitada e pode ser cancelada.

| O que observar | Como ler |
| --- | --- |
| **Velocidade** | Diferença de rapidez em m/s. Uma mudança de direção com rapidez constante vale zero nesta leitura |
| **Vertical** | Diferença de velocidade no eixo Y da aeronave. Positivo significa que o ar se desloca mais para cima ou menos para baixo |
| **q local** | Variação de pressão dinâmica em Pa. Cada lado usa a densidade do seu próprio ponto |
| Setas | Direção da diferença vetorial no plano. Uma seta pode existir mesmo quando a diferença de rapidez é zero |
| Verde e roxo | Verde indica passagem de ar apenas no caso atual. Roxo indica ar só na base. Nos dois casos, a diferença fica sem valor |
| Vista em 3D | A cor do plano representa a mudança. As linhas seguem o escoamento atual do volume projetado. Ao voltar ao mapa a seleção de campo inicial é restaurada |

A escala das diferenças é simétrica e vale para a camada visível. Ela cobre tanto a solução inicial quanto a projetada dessa camada. O caso atual define a origem, a extensão, o espaçamento e a orientação para ambas as medições. A base volta a ser amostrada na mesma grade, mesmo quando o diâmetro do furo ou a posição do motor muda. A escala das leituras absolutas considera todo o volume.

Com a comparação visível, **Enter / Cruz** grava um CSV com 35 colunas, inclusive as máscaras de ar, os dois instantes, as duas densidades e as cinco diferenças. A tabela preserva os valores válidos em cada lado e deixa vazia a diferença sem amostras comuns. Para obter o VTI da condição atual, volte a **Ver atual** no volume e exporte novamente. O [painel offline](painel-ensaios.md) abre tanto o CSV de diferença quanto dois VTI compatíveis.

## O giro do ar atrás da hélice

Comece em **Cruzeiro → Motor** com a hélice instalada. Estabilize a rotação, marque a base, desligue a ignição e aguarde o regime de molinete. Abra o mapa com **M / R1 + Quadrado**. A posição **Hélice** usa **Frontal XY** e **Vertical**. Se já escolheu outro ponto, selecione **Hélice** na sonda. Pressione P ou toque no touchpad para comparar. O vento continua girando as pás e passa a fornecer trabalho ao eixo.

![Mudança no giro do ar entre tração e molinete](imagens/diferenca-helice.png)

A mira fica a 70% do raio, à esquerda do cubo, a 0,15 raio atrás do disco. Avance 28 pontos para a direita e compare com o lado simétrico. A diferença entre os lados revela o sentido do giro mesmo se o capô desviar parte do vento para cima. No volume, desligue o plano para seguir as doze linhas douradas da hélice. A [integração da esteira](motores.md) relaciona a mudança do vento à tração e ao torque das pás.

![Linhas de corrente na esteira da hélice com vento ambiente nulo](imagens/esteira-helice.png)

## Seguir o ar pelo motor

Em **Cruzeiro**, abra **Motor → Instalação → Um turbojato**. Ajuste a manete e selecione **Estabilizar rotação**. Abra **Sonda 3D** com **F2** ou três toques em **R1** a partir da aba Motor. Em **Posição**, escolha **Jato 1**. Abra o mapa e calcule o volume. A leitura abaixo de **Desequilíbrio máximo por célula** indica a vazão pela saída. A cor do mapa depende da grandeza escolhida. Com o motor em combustão, as linhas douradas saem do bocal.

![Densidade local, velocidade e vazão do escape na malha projetada](imagens/corte-escape.png)

Entre em **Ver em 3D**. Desligue o plano com **F / Quadrado** e gire a vista por baixo do avião. Volte duas vezes e escolha **Admissão 1** para repetir a medição na entrada de ar. Para comparar os valores no mesmo regime, mantenha o motor estabilizado e a rajada em zero. Use **Dois turbojatos** para estudar o efeito de uma instalação assimétrica.

![Linhas no escape e corte no eixo do turbojato](imagens/escape.png)

Entre as duas seções há acréscimo de massa do combustível. A [equação de empuxo](https://www1.grc.nasa.gov/beginners-guide-to-aeronautics/thrust-force/) usa as vazões mássicas e velocidades nas duas bocas e a diferença de pressão na saída. O [modelo do motor](motores.md) fornece as condições nas bocas. A velocidade no centro de uma célula próxima é uma amostra do campo externo, sujeita à discretização e à interação com o vento. Para calcular o momento de guinada, use as leituras da balança.

## Comandos

| Ação | DualSense | Teclado e mouse |
| --- | --- | --- |
| Abrir o mapa na bancada | R1 + Quadrado | M |
| Escolher o plano do mapa | L1 / R1 | Shift + C / C ou clique |
| Deslocar a mira no mapa | Direcional | Setas, Shift para avançar cinco posições ou mouse |
| Velocidade, componente vertical ou pressão dinâmica | Triângulo | V |
| Mostrar setas no mapa | Quadrado | F |
| Marcar base, comparar ou voltar ao atual no mapa | Touchpad | P |
| Calcular, cancelar ou comparar com o campo inicial | L3 | B |
| Escolher camada | L2 / R2 | Q / E ou roda no mapa |
| Ver em 3D ou retornar ao mapa | Create | Z |
| Girar e aproximar na vista 3D | Analógico direito e L1 / R1 | Arrastar e roda ou WASD e + / − |
| Exibir o plano e as linhas separadamente | Quadrado e Cruz | F e Espaço |
| Recentrar em 3D ou levar a mira do mapa à sonda | R3 | R |
| Guardar o mapa e, se projetado, o volume | Cruz | Enter |
| Voltar um nível | Círculo | Esc |

Trocar de plano inicia outra medição com a mesma condição congelada. Ao fechar o mapa, a bancada volta ao estado de pausa anterior. A câmera e a configuração dos vetores são restauradas. A projeção e a gravação em disco ocorrem em segundo plano. [Como ler o CSV e o VTI no ParaView](volume-vtk.md).

## O que a imagem representa

A [sonda](../game/sim/flow_probe.gd) e o [corte](../game/sim/flow_slice.gd) consultam uma hipótese inicial de vento externo com efeitos do corpo, circulação, propulsão e [passagem pela abertura](perfuracao.md). A pressão dinâmica local é `q = ρ |v|² / 2`. As setas desenham a direção **no plano**. O número da velocidade inclui as três componentes. Um ponto escuro indica interior ou trecho oculto. O eixo vertical do avião é +Y. Na planta, o nariz fica para cima e a ordenada é −Z.

Em **Volume 3D**, uma correção numérica busca equilibrar a [vazão de massa](https://www1.grc.nasa.gov/beginners-guide-to-aeronautics/mass-flow-rate/) nas faces de cada célula. Na ausência de turbojatos a densidade é uniforme. Com os jatos, a densidade local varia no espaço e fica congelada durante a projeção. A correção age sobre `U = ρ v / ρ∞`, em m/s, e a velocidade de leitura é recuperada com a densidade local. O cálculo preserva a balança, o motor e os comandos.

1. A [grade local](../game/sim/flow_volume.gd) tem 97 × 49 pontos em cada uma das 25 camadas, totalizando 118.825 células. A extensão da régua dividida por 48 dá o passo h. No eixo de profundidade o passo normal é 2h. Em perfil e na vista frontal, ele cai para h quando o raio da abertura mede entre 2h e 4h e a região de interesse ainda cabe no volume menor. Com uma régua de 1,2 m, as distâncias entre os centros extremos são 2,4 × 1,2 × 1,2 m.
2. Em uma grade escalonada MAC, u, v e w ficam nas faces ortogonais aos respectivos eixos. Cada face compartilha uma única vazão entre vizinhos. O preenchimento parte dos valores no centro, interpola para faces e fecha as conexões que cruzam uma superfície. Isso preserva chapas mais finas que a distância entre centros. A sonda examina os intervalos entre interseções sucessivas com a malha. Uma saída livre por um dos quatro sentidos perpendiculares identifica um vão de ar, por exemplo entre duas asas. Cavidades desconectadas do exterior saem do sistema.
3. A velocidade normal na parede é zero. Se todo o furo couber no volume e o raio alcançar pelo menos dois passos tanto em X quanto em Z, distribui-se a vazão assinada da balança sobre as faces Y livres que representam a seção. A soma usa a área real dessas faces. Se a condição não for satisfeita, a vazão do furo não é fixada na grade. Se a abertura ficar sem vazão imposta, centralize a sonda e ajuste a extensão. Para diâmetros de 30 a 99 mm, a sonda **Abertura** escolhe uma extensão de pelo menos 34 cm e uma seção com N = 13, 21, 29, 37 ou 45 faces. Nessas grades centradas, o disco de raio √(N/π) em unidades de h contém N centros. O passo é escolhido de modo que N h² = π r². Usar a área da passagem reduz o erro de velocidade que apareceria ao forçar a mesma vazão através de uma área muito diferente. A extensão continua ajustável.
4. O [projetor](../game/sim/flux_projection.gd) subtrai um gradiente do campo para reduzir a divergência. O potencial vale zero na camada auxiliar externa. As faces prescritas ficam fixas. A equação de Poisson discreta usa gradientes conjugados com Cholesky incompleta modificada de nível zero, fator 0,94 e até 180 iterações. A implementação segue os princípios de [Bridson e Müller-Fischer sobre projeção em grades MAC](https://www.cs.ubc.ca/~rbridson/fluidsimulation/fluids_notes.pdf#page=49).
5. A leitura **Desequilíbrio máximo por célula** é `100 × h × max |div U| / Uref`, com Uref igual ao maior módulo de uma componente inicial nas faces e mínimo de 0,001 m/s. A meta interna é 0,0018%. A soma assinada em m³/s equivalentes, multiplicada por ρ∞, dá o resíduo global em kg/s. Um resíduo pequeno mede o fechamento do balanço numérico. O erro em relação ao ar real depende de outros fatores.
6. As [linhas de corrente](../game/sim/volume_lines.gd) usam interpolação trilinear, integração pelo ponto médio e passos de 0,7 h. Há até 42 sementes a montante, nove no furo, doze no disco da hélice e nove em cada boca de turbojato resolvida no volume. A integração para no limite, em regiões obstruídas ou perto da estagnação. A fase luminosa mostra o sentido. A animação não mede tempo de transporte.

### Admissão, escape e mistura

A [sonda](../game/sim/flow_probe.gd) fica 15 mm antes da entrada ou 25 mm depois do bocal. A grade próxima tem passo h nos três eixos. Para um motor alinhado e no centro, a entrada ocupa 325 faces e a saída 37. No bocal de 0,008 m², h = 14,70 mm. O passo da entrada é 20,65 mm. A [condição de contorno](../game/sim/jet_port.gd) soma as áreas das faces multiplicadas pelo módulo da componente da normal em cada eixo. Só participam faces entre a carenagem e ar conectado ao exterior.

A seção deve caber inteira, ter ao menos sete faces, estar livre e apresentar área projetada entre 68% e 136% do disco. Com esses critérios numéricos, a integral imposta coincide com a vazão calculada no motor. O programa confere a integral novamente após a projeção. Com recorte, obstrução ou resolução insuficiente, o mapa avisa e a carga por área fica limitada ao valor correspondente à maior das duas áreas. Assim uma única célula visível não recebe todo o escape. Duas bocas tentando usar a mesma face interrompem o cálculo.

A [esteira](../game/sim/jet_pod.gd) fornece velocidade e fração local de contribuição de cada motor. A entrada tem a densidade do ambiente e a saída usa `p / (R T)` do bocal. Para dois jatos, uma massa ambiente unitária e os pesos `mᵢ = |fᵢ| / max(1 − |fᵢ|, 10⁻⁹)` dão as médias abaixo. É uma hipótese de mistura por massa e [volume específico](https://www.ipc.kit.edu/download/A10_2015_english.pdf#page=2), sem equação de energia no volume externo.

```text
v = (v∞ + Σ mᵢ vᵢ) / (1 + Σ mᵢ)
ρ = (1 + Σ mᵢ) / (1/ρ∞ + Σ mᵢ/ρᵢ)
```

### Limites

A solução é local e instantânea. O potencial de correção não é uma medição de pressão estática. As vazões prescritas vêm dos modelos de perfuração e de motor. A projeção conserva essas hipóteses sem validá-las por uma segunda medição. A parede é aproximada por faces cartesianas e o campo depende da posição da fronteira. A classificação é conservadora em dutos sinuosos sem saída visível nas direções amostradas e em retas com mais de 64 interseções. Uma malha com aberturas involuntárias também pode expor seu interior. A malha não resolve viscosidade, camada limite, turbulência, ondas de choque, combustão nem a evolução física completa de um [jato em escoamento transversal](https://ntrs.nasa.gov/api/citations/19830018547/downloads/19830018547.pdf#page=22). Use para comparar configurações do simulador. Ainda faltam medições físicas de referência para validar previsões de engenharia.

## Testes

A hipótese é que se possa reduzir o desequilíbrio local, preservar um campo uniforme e respeitar o furo e a parede sem realimentar a dinâmica de voo. A meta de aceitação é um resíduo normalizado inferior a 0,0001, vazão normal nula nas paredes e nenhuma interseção com a pele nos segmentos examinados.

| Ensaio | Resultado medido |
| --- | --- |
| [Campo inicial no furo](../game/tests/flow_slice.gd), 6 incidências, 3 ventos laterais, 3 diâmetros | A integral de 15.552 amostras em 54 condições reduziu o erro relativo máximo de 0,0481 para 0,000000136 após o ajuste do perfil |
| [Campo uniforme e gradiente conhecido](../game/tests/sim_projection.gd) | Uniforme preservado sem iteração. Resíduo absoluto máximo de velocidade após remoção do gradiente inferior a 0,000012 m/s nas quatro grades |
| [Escoamento potencial em torno da esfera](https://people.tamu.edu/~abanov/courses/P303/2015_Spring/LectureNotes.pdf#page=70) | Entre 1,5 e 2,5 raios, erro quadrático médio relativo em raiz de 1,205%, 1,032% e 0,727% com raio de 3, 5 e 7 células. Na grade mais fina, 17.630 amostras e erro máximo de 2,676%. Fluxo normal nulo na parede |
| [Asa perfurada em três orientações](../game/tests/volume_play.gd) | Em perfil e vista frontal a +6°, +4,05566 m³/s. Em planta a −18°, −4,28675 m³/s. Desequilíbrios máximos de 0,00131%, 0,00158% e 0,00141%. Saldo absoluto global abaixo de 0,00030 m³/s |
| Corpos sobrepostos | O teste com duas caixas separadas falhava nos três eixos de sonda e nos três planos. A busca de saídas laterais recuperou o ar no vão, conservou os interiores sólidos nas 25 camadas e manteve fechada uma caixa dentro de outra. |
| Linhas e interface | Nove linhas pela abertura em cada caso. Nenhum dos 12.180 segmentos cruzou uma face sólida. A câmera, as 25 camadas, o cancelamento e a gravação foram exercitados no jogo |
| [Turbojato estático](../game/tests/jet_volume.gd), nível do mar, potência total | Entrada de 1,99438 kg/s e saída de 2,02899 kg/s. Velocidade axial projetada na mira de 11,46 e 580,87 m/s para 11,75 e 575,07 m/s antes da correção. Motor desligado em ar parado permaneceu sem corrente |
| Duas seções no mesmo domínio, vento a 20 m/s, bocal de 0,018 m² | 81 faces na entrada e 9 na saída. Saíram 4,57368 kg/s e entraram 4,49568 kg/s. A diferença de 0,07800 kg/s corresponde ao combustível. O teste exige erro de vazão inferior a 0,000001 kg/s em cada seção |
| Inverter a ordem de dois jatos convergentes em 3.198 pontos comuns | A interpolação sucessiva alterava a velocidade em até 22,32 m/s e a densidade em 0,01125 kg/m³. A soma ponderada preservou as duas grandezas. A componente lateral no centro de dois jatos iguais caiu de −6,94 para 0 m/s |
| Malha parcialmente bloqueada ou grosseira | A cobertura de 15 das 37 faces deixou 22 abertas. O cálculo distinguiu a placa, o disco cortado pela fronteira e a saída com uma única face. A matriz completa passou nas 126 verificações |

### Validação da diferença

**Hipótese.** O mesmo ponto físico deve ser comparado nos dois ensaios sem inferir uma velocidade nula dentro de um sólido. A [bateria de comparação](../game/tests/flow_compare.gd) confere os 4.753 pontos da camada, o sentido de cada seta, os extremos, o cancelamento e o retorno à bancada. A diferença numérica deve reproduzir a subtração das duas leituras com erro inferior a `10⁻⁷ × max(1, |diferença|)`. Com duas cópias idênticas do planador, a diferença máxima e a contagem de setas são zero.

- Abertura de 50 cm no treinador, 42 m/s, +6°. No corte central de perfil havia 4.503 pontos comuns, 115 pontos onde o ar passou a circular e nenhum fechado. A mira central deixa a diferença vazia. A vazão imposta na solução atual foi de 4,056 m³/s. Na base a chapa estava fechada.
- Em vento frontal de 54 m/s, a hélice em molinete e a motorizada tiveram 4.626 pontos em comum na seção frontal. A passagem entre os regimes muda o sinal da diferença entre os lados do disco. O teste exige mais de 4,9 m/s num regime e menos de −0,92 m/s no outro antes da projeção.
- Após a retirada de um turbojato, 1.313 pontos da cápsula deram lugar a ar e 3.440 pontos permitiram subtração. A [troca entre dois OBJ](modelos-tunel.md) também distingue ausência de material de variação de velocidade.

### Aberturas pequenas e outras montagens

Para os diâmetros de 30, 40, 50 e 60 mm a +6°, repetimos a projeção nos três planos. Com a extensão fixa de 34 cm, o centro variou de 20,07 a 24,63 m/s. Com a adaptação de área, a componente vertical ficou entre 20,655 e 20,657 m/s nas 12 projeções. Em 30 mm a vazão foi 0,0146004 m³/s em cada plano. O ensaio geométrico varre os diâmetros de 30 a 99 mm de milímetro em milímetro nos três planos. A área discretizada deve diferir em menos de uma parte por milhão na configuração centrada. A velocidade central do caso de 30 mm deve ficar a menos de 0,2% de Q/A. A troca manual de extensão pode mudar a resolução e essa diferença.

Também testamos ar parado, um jato do conjunto duplo, o planador em duas posições de aileron, a canópia, um GLB comum, a asa íntegra, uma condição de vento lateral e um fluxo vertical. A máscara e a geometria impediram interseções nas linhas examinadas. Na esteira imediata do bocal, a velocidade local elevada excede a faixa de validade da aproximação incompressível. A projeção nessa região tem utilidade visual. Para a tração, consulte o [cálculo compressível do propulsor](motores.md). Para reproduzir os testes, use [tools/test.ps1](../tools/test.ps1) no modo completo. [Custo do cálculo e da interação](otimizacao-tunel.md) · [Túnel de vento](tunel.md).
