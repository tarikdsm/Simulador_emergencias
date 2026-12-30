# O que aconteceu com o piloto?

Na pausa, pressione **P** ou o **touchpad**. Outra opção é abrir **Relatório de voo → Piloto**. Durante uma partida, só o desmaio, a recuperação e a morte aparecem como alertas breves. Os instrumentos continuam registrando mesmo com o HUD oculto. A animação relaxa a postura ao perder a consciência e retoma o movimento se houver recuperação.

O estado vale **até o instante exibido**. Uma pessoa pode sobreviver ao impacto e depois perder a consciência pela fumaça. Para distinguir os dois eventos, compare a aba **Ocorrências** com os seis sensores e a evolução da cabine. No jogo, a instrumentação é passiva. Os comandos, a pontuação e a possibilidade de rever a partida ficam preservados mesmo em caso de incapacitação.

![Sensores do ocupante durante um ensaio de incêndio](imagens/piloto.png)

## Investigar um evento

1. Em **Sensores**, confira a região, a aceleração atual, o pico, seu instante e as temperaturas. Escolha uma região no desenho ou com ↑ / ↓. A vista é frontal. O lado esquerdo do piloto aparece à direita do observador.
2. Use ← / → ou **L1 / R1** para consultar **Cabine** e **Ocorrências**. O registro conserva a primeira exposição de cada tipo, as queimaduras por região, os episódios de perda e de retorno da consciência e o desfecho. Cabem até 24 registros. Quando enche, preserva o primeiro e os 23 mais recentes.
3. Em uma região ou ocorrência, **Enter / Cruz** volta à amostra correspondente da caixa-preta. Se o instante já saiu da janela de gravação, o histórico avisa. Um pico antigo continua no relatório.
4. Na revisão de um voo, **P / R2** alterna o gráfico do piloto. Clique na curva ou arraste na linha do tempo. Segure **Shift / L2** e use ← / → para percorrer amostras de 8,33 ms ou ↑ / ↓ para escolher a região. **Enter / L2 + Cruz** abre o relatório naquele instante. **Esc / Círculo** volta à revisão.
5. Para cruzar as medidas com o avião, use **T / touchpad** para trocar para os dados de voo. **F2 / Create** copia essa condição ao [túnel de vento](tunel.md). Ao sair do túnel, a revisão continua na amostra selecionada.
6. Marque um instante com **Enter / L2 + Cruz**, avance até depois do impacto e use **X / L2 + Quadrado** para calcular as [forças no trecho](manobras.md). Pressione de novo para exportar o CSV. Cruze os dois arquivos pela coluna `tick`. A velocidade do centro de massa e a carga filtrada em cada sensor usam pontos de medição diferentes.

Na revisão, **L2 + Quadrado** fica reservado à análise. Com o gráfico do piloto aberto ou os dados ocultos, a combinação preserva a marca e o restante da gravação. Para **Assumir daqui**, solte L2 e pressione **Quadrado** ou use **F5** antes do acidente. Isso inicia uma tentativa de treino e substitui o trecho seguinte da sessão atual. O arquivo salvo em disco fica intacto.

![Fumaça na cabine no instante do desmaio, com a câmera externa à esquerda e os comandos do controle. O gráfico mostra 0,98 g na cabeça e no tórax.](imagens/registro-piloto.png)

Na imagem, o desmaio acaba de ocorrer. O registro já conta um episódio e a duração ainda é 0,00 s. Para ver o mesmo instante em **Fumaça na cabine**, pressione → uma vez ao abrir o exemplo e use o analógico direito para girar a câmera.

### Comparar dois acidentes

Entre em **Voos salvos** e troque o exemplo da linha **EX** com ← / →. Os dois casos abaixo usam as mesmas regras e o mesmo gravador dos voos jogáveis. Os comandos sintéticos deixaram as emergências evoluir sem correção.

- **Fumaça na cabine** começa a revisão um segundo antes do desmaio. A primeira queimadura ocorreu nos pés aos 33,975 s. A fumaça levou à perda de consciência aos 41,217 s. Na falha estrutural aos 49,892 s, o avião ainda está a 266 m do terreno e o relatório indica **Inconsciente · Fumaça**. Aos 52,008 s a dose térmica atingiu o critério de **Morto · Calor**. Volte ao início com os saltos de cinco segundos e consulte **Dados do voo** para examinar a [ruptura da linha e a ignição](motores.md).
- **Impactos sucessivos** começa um segundo antes da perda da asa. No fim da revisão, aos 117,133 s, o piloto está vivo, consciente e ferido. Para acompanhar os choques, leia as marcas na faixa de tempo ou percorra as amostras de 1/120 s.

Para comparar os impactos no controle, comece em **Impactos sucessivos** no passo 11.536.

1. Pressione → duas vezes para chegar ao passo 11.776. Use **L2 + Cruz**, solte L2 e pressione **L1** para abrir **Ocorrências**. Confirme com **Cruz** para rever o desmaio em 11.770.
2. Use **L2 + Cruz** outra vez, solte L2 e pressione **L1**. Suba uma linha com ↑ e confirme com **Cruz** para rever a lesão em 11.765.
3. Pressione o **touchpad** para abrir **Dados do voo**. Marque 11.765 com **L2 + Cruz**. Segure L2 e pressione → cinco vezes para chegar a 11.770. Use **L2 + Quadrado** para estudar as forças nesses 41,67 ms.

| Tempo | Passo | Contato ou estado |
| ---: | ---: | --- |
| 92,150 s | 11.058 | Primeiro toque do trem esquerdo na grama |
| 97,133 s | 11.656 | Uma árvore atinge a asa esquerda. A asa se solta e o piloto ainda está em estado normal |
| 98,042 s | 11.765 | O motor bate numa árvore. Motor e hélice se soltam. O pescoço registra 56,81 g e ocorre a primeira lesão |
| 98,075 s | 11.769 | O trem dianteiro se solta |
| 98,083 s | 11.770 | A fuselagem bate numa árvore. O piloto desmaia por impacto. O pescoço registra 110,02 g e o tórax, 119,15 g |
| 98,100 s | 11.772 | A média de três amostras no tórax chega a 73,68 g |
| 113,100 s | 13.572 | O piloto recupera a consciência após 15,017 s. A lesão permanece |

O [pulso de impacto](pulso.md) indica qual região tem o índice dominante a cada passo. Os valores em g são dos sensores filtrados do jogo. A região que acusa o maior índice depende também da duração e da escala de cada sensor. Veja a curva e o máximo até o instante da mira no [painel offline](painel-ensaios.md).

No primeiro exemplo da lista, **Pedra no céu**, a mesma emergência de perfuração termina em pouso. Compare as reações do piloto e a trajetória do avião nos dois desfechos.

### Preservar a leitura

Use **X / Quadrado** no relatório para gravar em CSV todo o trecho disponível e **O / Triângulo** para abrir a pasta local de ensaios. O arquivo tem separador vírgula e ponto decimal. A gravação usa uma cópia dos dados e não move o cursor.

A série contém 61 colunas. Começa com o passo e o tempo de simulação, seguidos por 54 canais numéricos e os nomes do estado e da causa. As três últimas colunas indicam o pulso de impacto, a região e o intervalo em milissegundos. Há três componentes em g e uma temperatura em kelvin para cada ponto, medições da cabine e do pescoço, históricos de máximos e doses, tempos e identificadores. A máscara de queimaduras usa os bits 0 a 5 na ordem da tabela do jogo. A máscara de eventos identifica primeiras exposições. Para contar desmaios, use a coluna `desmaios`. Veja o [esquema do gravador](../game/play/occupant_trace.gd).

### Até onde vai a gravação

O [gravador](../game/play/recorder.gd) conserva os dois minutos mais recentes. Depois do primeiro acidente, o [registro do piloto](../game/play/occupant_trace.gd) compara as duas amostras que terminam o primeiro minuto. A decisão é tomada uma vez. Em todos os casos, salvar antes do limite inclui somente os passos já registrados.

| Condição aos 60 s após o primeiro acidente | Última amostra possível |
| --- | --- |
| Piloto morto ou condição sem evolução, inclusive lesão estabilizada | Passo do acidente + 7.200, aos 60 s |
| Piloto vivo com pelo menos uma destas condições — inconsciência, calor incidente ou aumento de carga acumulada, privação de O₂, fumaça, imersão, frio ou dose térmica | Passo do acidente + 21.600, aos 180 s |

A extensão preserva também o minuto anterior ao acidente, quando disponível. O relógio de simulação só avança em voo. A revisão e a pausa não estendem a exposição. O formato de arquivo é `pt-sdv/5`. Use a versão do jogo que gravou os voos antigos para revê-los.

O relatório da partida pode incluir eventos posteriores ao fim do arquivo. Em um ensaio com choque no passo 2 e pressão de referência de 23,84 kPa, a caixa-preta terminou em 180,017 s com o piloto inconsciente. A simulação continuou e registrou a morte por falta de O₂ aos 189,975 s. Ao selecionar esse evento, a interface avisou que ele estava fora do trecho gravado. A revisão mostrou a condição até o último passo salvo e, ao sair, o relatório recuperou o estado da partida.

**Teste de duração.** Entre a entrada e a saída da inconsciência, a duração precisa coincidir com a diferença entre os passos dividida por 120. O [teste do piloto](../game/tests/sim_occupant.gd) verifica a soma de dois episódios. Contamos um intervalo apenas quando o piloto começa o passo inconsciente. Em Impactos sucessivos o resultado de 1.802 intervalos coincide com os eventos. Ampliar a gravação para vinte segundos após o primeiro acidente permite acompanhar a recuperação.

## De onde vêm as medidas

- **Aceleração específica.** Os seis pontos ficam nas coordenadas do piloto sentado no [modelo original](../tools/aircraft/pilot_geometry.py). A velocidade de cada um é `v(O) + R (ω × r)`. A cada passo, o instrumento diferencia essa velocidade no mundo, desconta a gravidade local e transforma o resultado para os eixos do avião. Divide por 9,80665 m/s². X aponta para a direita, Y para cima e Z para a cauda. No solo, sob a gravidade padrão, o apoio marca aproximadamente 1 g. Em queda livre sem rotação, tende a zero. A rotação gera leituras diferentes entre a cabeça e os pés.
- **Acoplamento.** A resposta de primeira ordem tem constantes de 19, 16, 14, 10, 9 e 9 ms da cabeça aos pés. A força de suporte da cabeça usa 4,5 kg multiplicados pela aceleração medida. O braço entre o pescoço e a cabeça produz o momento. São pontos presos ao assento, sem colisão independente do crânio, movimento de vértebras ou malha deformável do corpo.
- **Cabine.** A pressão acompanha o exterior no PT-SDV sem pressurização. Um volume bem misturado de 3,2 m³ troca calor e ar com o exterior. A renovação varia com velocidade e dano. A fração nominal de O₂ é 0,20946. A pressão parcial cai com a altitude ou o consumo de oxigênio na combustão. A imersão só zera o O₂ disponível ao piloto quando a cabeça está abaixo da superfície da água.
- **Calor e fumaça.** A energia parte da massa realmente queimada no [cofre](motores.md). A entrada de fumaça depende da avaria e diminui com a ventilação. A temperatura superficial de cada região depende da proteção adotada e do ambiente. A dose térmica se acumula com intensidade e duração. A fuligem é um indicador de fumaça. Não há química de intoxicação por CO nem estimativa de temperatura interna de órgãos.

### Como ler os desfechos

As regras estão em [occupant.gd](../game/sim/occupant.gd). Os nomes **Normal**, **Sob estresse**, **Ferido**, **Inconsciente** e **Morto** descrevem o personagem. Os limiares foram escolhidos para comparar cenários de jogo. Não servem para prognóstico médico, avaliação de sobrevivência real ou certificação.

O [relatório](../game/ui/occupant_report.gd) mostra o estado e a causa no instante escolhido. A palavra **Sobreviveu** exige que o avião acidentado esteja no solo ou na água, parado há pelo menos 15 s e sem novo contato relevante nesse período. O piloto precisa estar consciente, em estado normal ou ferido, sem fogo, imersão da cabeça, exposição crítica persistente ou doses em aumento. Na caixa-preta, essa indicação só aparece no último passo. Em **Impactos sucessivos**, o relatório termina em **Sobreviveu · Ferido · Impacto**. A janela de observação serve apenas à legenda. Os estados, as regras físicas e os dados gravados permanecem os mesmos.

Para impacto, o indicador da cabeça maximiza `duração × média(|g|)^2,5` sobre janelas de uma a quatro amostras. São no máximo 33,33 ms. O tórax usa média de 25 ms. A pontuação de choque toma o maior entre o índice da cabeça dividido por 1.000 e as razões quadráticas do pescoço, tórax e pelve com escalas de 85, 60 e 120 g. A partir de 0,18 há lesão, de 1 há perda de consciência e de 3,4 há desfecho fatal. Cada choque usa sua janela atual. Um pico passado não causa novos desmaios. A frequência de 120 Hz e os filtros do jogo não resolvem pulsos de poucos milissegundos. A forma do indicador foi inspirada nas [seções S6.2 e S6.3 da norma automotiva 208](https://www.govinfo.gov/content/pkg/CFR-2024-title49-vol6/xhtml/CFR-2024-title49-vol6-sec571-208.html).

O modelo separa impacto de carga axial sustentada. Duração e sinal da carga, pressão parcial de O₂, fumaça, imersão e frio alimentam acumuladores com recuperação. Atingir uma dose unitária causa desmaio. A recuperação exige redução do estímulo e uma espera. Lesões e queimaduras persistem. O calor acumulado e a exposição crítica prolongada também podem ser fatais. A causa mostrada corresponde à regra acionada. As outras exposições continuam visíveis. O estado morto permanece até o fim daquela linha temporal.

A [FAA discute a variabilidade da resposta à carga G](https://www.faa.gov/sites/faa.gov/files/OAM202306.pdf#page=8) e a [relação entre hipóxia e pressão de oxigênio](https://www.faa.gov/pilots/training/airman_education/topics_of_interest/hypoxia). A curva do jogo interpola taxas a partir de ordens de grandeza do [tempo de consciência útil](https://www.faa.gov/sites/faa.gov/files/2022-11/Intro_Aviation_Physiology.pdf#page=21). Esse tempo descreve capacidade de agir e não determina um instante exato de desmaio. O [estudo do NIST sobre condições de incêndio](https://nvlpubs.nist.gov/nistpubs/Legacy/TN/nbstechnicalnote1644.pdf#page=37) orientou a distinção entre exposições térmicas e produtos da combustão. Os coeficientes de transferência e de dose são hipóteses do simulador.

## Ensaios reproduzíveis

A hipótese é que a medição por ponto e a duração separem situações com acelerações ou temperaturas de pico parecidas. O critério exige detectar apoio, ausência de peso, efeito de rotação, dois choques distintos e retorno à consciência sem alterar o avião. [sim_occupant.gd](../game/tests/sim_occupant.gd) verifica a física, [occupant_play.gd](../game/tests/occupant_play.gd) percorre a interface e [occupant_trace.gd](../game/tests/occupant_trace.gd) verifica gravação, leitura e retomada.

Para testar o relatório e as combinações do controle, execute `godot --headless --path game --script res://tests/occupant_play.gd -- --test` com o projeto importado. O ensaio verifica os passos 11.536, 11.765 e 11.770 de **Impactos sucessivos** e o cálculo de forças entre os dois choques. Na missão de incêndio, com 5.280 passos gravados, a combinação **L2 + Quadrado** no gráfico do piloto em 4.945 deve preservar os 335 passos seguintes e a marca em 4.946.

| Condição de teste | Resultado deste modelo |
| --- | --- |
| +6 g e −5 g axiais impostos em ensaios distintos | Primeiro desmaio aos 5,992 e 5,450 s |
| Pressão de 12 kPa, sem fumaça | Perda aos 10,5 s. Recuperação ao restaurar ar normal cedo. Em exposição contínua, desfecho fatal aos 155,5 s |
| Queda com 29 m/s para a frente e 1, 12, 17, 21, 28, 45 e 70 m/s de descida | Normal nas duas primeiras, ferido a 17, inconsciente a 21 e 28, morto a 45 e 70. Depende da atitude, da superfície e da deformação da estrutura |
| Mesma ruptura, combustível cortado aos 3 s, 15 s ou mantido por 50 s | Sem lesão no primeiro caso, exposição à fumaça sem queimadura no segundo e desfecho por calor no terceiro |
| Acidente com baixa pressão e gravação estendida | O passo 18.660 e o desfecho tardio foram preservados ao salvar, reabrir e exportar |

Veja também os [ensaios de contato](contato.md) e a [medição de custo do registro](otimizacao-tunel.md).

### Choques em três superfícies

Em 21 ensaios complementares, verificamos se o relatório distinguia uma perda temporária de consciência de um desfecho fatal e se a revisão voltava ao mesmo estado da sessão. A tabela mostra a condição do personagem **24 s após o início**. O asterisco indica perda e retorno da consciência antes desse instante.

| Descida inicial | Pavimento da 36 | Lago da Pedra | Pista de terra |
| ---: | --- | --- | --- |
| 1 m/s | Normal | Normal | Normal |
| 12 m/s | Normal | Normal | Ferido |
| 17 m/s | Ferido | Ferido | Ferido |
| 21 m/s | Ferido\* | Ferido | Ferido\* |
| 28 m/s | Ferido\* | Ferido\* | Morto |
| 45 m/s | Morto | Morto | Morto |
| 70 m/s | Morto | Morto | Morto |

Usamos as origens 0, 1 e 4 de [voo livre](../game/play/sortie.gd), com céu aberto, ar padrão, tanque cheio e sem panes programadas. Em bancada, inicializamos os sistemas a 80 KIAS e colocamos o avião nivelado a 1,35 m da superfície, apontando para −Z. Definimos a velocidade inicial como `(0, −descida, −29)` m/s e reiniciamos as leituras dos instrumentos e do piloto antes de gravar. Seguimos em manual por 2.880 passos com manete em zero e demais comandos neutros.

Nos cinco casos normais não houve acidente. Nove chegaram ao fim com **Sobreviveu · Ferido · Impacto** e sete com **Morto · Impacto**. Na terra a 28 m/s, o desmaio aos 0,033 s precedeu a morte aos 0,050 s. A consulta pelo controle voltou à última ocorrência, ao fim da gravação e à sessão original sem alterar seus estados. Esses resultados dependem do local, do movimento e da deformação calculada em cada contato. A tabela não define limites seguros de descida.
