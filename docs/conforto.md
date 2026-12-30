# Conforto visual

O modo **Essencial** deixa a área central livre durante o voo. No teste de vento, escolha **Vista ampla** para olhar de perto uma superfície ou **Mais detalhes** para acompanhar todas as forças, os momentos e os dados da aba. A câmera, a medição e a gravação continuam no ponto em que estavam ao trocar de vista.

## Durante o voo

| Situação | Informação disponível |
|---|---|
| Cabine | Instrumentos do avião. Os avisos temporários e as consultas continuam disponíveis. |
| Vista externa | A faixa essencial reúne velocidade indicada, altura sobre o solo, potência, manete, proa e flaps. **H** ou **L3** oculta e recupera a última opção da faixa. |
| Trajetória | Escolha **Configurações → HUD externo → Trajetória**. A indicação adicional mostra a direção do movimento sobre o solo e a direção do nariz. Ela se recolhe no solo, em água, após acidente, em baixa velocidade e durante consultas. |
| Mapa e ajuda | **Tab** ou **Create** abre a carta. **F1** ou **Touchpad** abre a ajuda. Uma consulta substitui a outra. O avião continua em movimento. |
| Sistemas e panes | O primeiro toque do direcional para um lado revela a seleção. O seletor de sistemas se recolhe após alguns segundos. O seletor de panes manuais pertence ao voo livre. |
| Pausa e relatório | Clique em **Piloto** no rodapé ou use **P** ou **Touchpad**. Consulte **Sensores**, **Cabine** e **Ocorrências** por vez. As regras e os sensores representam situações do jogo. |

No menu, os detalhes de missão e as orientações de configuração acompanham a seleção. A atmosfera personalizada aparece no voo livre quando uma referência do túnel está em uso. O ajuste de meteorito aparece apenas quando o evento faz parte da configuração. Use o direcional na tela de calibração para testar os analógicos sem mover a seleção.

Na revisão, a faixa inferior se recolhe após três segundos de reprodução contínua sem interação quando as consultas estão fechadas. A posição no tempo e os avisos recentes permanecem visíveis. Mova a câmera ou o mouse, ou pause para recuperar os controles. **T** ou **Touchpad** mostra os dados do voo. **P** ou **R2** abre a consulta do piloto. Em **Dados do voo**, **F2** ou **Create** leva uma cópia do instante à bancada. Ao voltar, o voo gravado continua disponível no mesmo ponto.

Na consulta do piloto, segure **Shift** ou **L2** e use esquerda ou direita para percorrer as amostras, cima ou baixo para trocar a região. A dica no rodapé do gráfico acompanha o dispositivo em uso.

### Depois de um acidente

Com o HUD ligado, uma dica de pausa pode aparecer na faixa de avisos nos cinco segundos depois do acidente. Alertas do piloto ou do motor têm prioridade. A mesma orientação fica disponível na ajuda e no mapa. Pause com **Esc / Options** e abra **Piloto** ou **Rever voo**.

Em **Sensores**, **Rever pico de g** leva ao instante de maior aceleração na região selecionada. Em **Ocorrências**, escolha o evento para rever o momento de uma lesão, um desmaio ou a exposição à fumaça. Os dois instantes podem ser diferentes. A condição do piloto vale até a amostra exibida e pode mudar após o primeiro contato.

Na caixa-preta, use **←** para recuar até antes do acidente. **Assumir daqui** reaparece quando o instante permite retomar o voo com **F5 / Quadrado**. Se a gravação começa depois do acidente, você pode rever o trecho e consultar o piloto.

### Entender a perda de velocidade horizontal

Para conhecer a consulta, abra **Voos salvos → Mergulho quase vertical**. A demonstração já tem um trecho marcado até o instante de menor velocidade horizontal. O menu indica o atalho de **Forças** para o dispositivo em uso.

1. Na revisão da caixa-preta, abra **Dados do voo** com **T** ou **Touchpad**. Escolha um instante e marque **Comparar a partir daqui** com **Enter** ou **L2 + Cruz**.
2. Avance ou recue no gráfico. Use **Shift + ← →** ou **L2 + ← →** para ajustar uma amostra por vez. A comparação separa a mudança de velocidade total do efeito da inclinação da trajetória.
3. Com dois instantes distintos, abra **Forças** com **X** ou **L2 + Quadrado**. O cálculo usa uma cópia do trecho gravado. A barra de progresso ocupa o espaço das leituras até o resultado ficar pronto.

Leia primeiro **Δ horizontal total**. Um número negativo indica perda de velocidade sobre o solo entre o instante mais antigo e o mais recente. As quatro linhas abaixo mostram quanto cada parcela contribuiu, em **m/s**. **Ar transversal** e **Ar paralelo** separam a ação do ar nas direções perpendicular e paralela à velocidade do avião em relação ao ar. **Hélice** mostra o efeito da propulsão. **Apoios e outros** reúne os contatos e a variação restante. A soma das parcelas arredondadas na tela pode diferir do total em alguns centésimos.

Use **X** ou **L2 + Quadrado** para **Salvar CSV** e, depois da gravação, **Abrir pasta**. O arquivo traz os valores por passo com mais casas decimais. **Enter**, **L2 + Cruz**, **Esc** ou **Círculo** voltam à comparação. Mudar de instante também retorna à comparação e mantém a marca. **F2** ou **Create** continua levando o instante ao túnel.

Se aparecer **Falha ao salvar o CSV**, corrija o acesso à pasta de ensaios e escolha **Tentar de novo**. A consulta mantém os valores calculados e repete apenas a gravação. Se aparecer **Falha na análise**, a mesma opção recalcula o trecho.

Consulte também [a interface em voo](interface.md) e [a caixa-preta](cenarios.md).

## Teste de vento

As leituras da direita acompanham a aba. A balança completa e os ajustes de exibição ficam disponíveis em **Mais detalhes**. As grandezas de uma base marcada permanecem guardadas quando as leituras são recolhidas.

| Aba | Leitura principal | Acompanhe também |
|---|---|---|
| Vento | Sustentação, arrasto, força lateral e saldo vertical | Ataque, derrapagem e pressão dinâmica |
| Atmosfera | Pressão dinâmica, velocidade do som, Mach e Reynolds | Sustentação, arrasto e saldo vertical |
| Comandos | Rolagem, arfagem e guinada em torno do centro de gravidade | Efeito vertical e arrasto |
| Motor | Medidas da instalação, do motor selecionado ou do ensaio de vazamento | Tração, guinada e saldo vertical |
| Avaria | Pressão entre as faces, vazão, perda de sustentação e arrasto extra no PT-SDV | Sustentação, arrasto e rolagem do modelo |
| Modelo | Geometria e massa ou escala e orientação durante a montagem | Peso, rolagem e arfagem |
| Sonda 3D | Velocidade local em três eixos e pressão dinâmica | Curva lateral do perfil, mínimo e máximo |

A curva da sonda fica na lateral no resumo. A mira e o vetor de velocidade continuam sobre o modelo. Uma parte oculta da curva indica uma interseção com a geometria. O cálculo do campo e seus limites estão no [guia do túnel](tunel.md).

Para comparar a admissão com o escape, abra **Motor → Instalação** e escolha **Um turbojato** ou **Dois turbojatos**. Pressione **F2** ou toque em **R1** três vezes para chegar à **Sonda 3D**. Na linha **Posição**, use **← →** no teclado ou no direcional. **Admissão** mede a entrada e **Jato** mede a saída. Na instalação dupla, **1 · E** identifica o motor esquerdo e **2 · D** o direito.

A sonda começa no jato do motor em ajuste. Se você já escolheu uma estação ou moveu a mira, os cinco primeiros ensaios mantêm a posição enquanto ela existir. **Asa perfurada** começa na abertura. Para ver o corte da posição atual, mesmo a partir de **Motor**, use **M** ou **R1 + Quadrado**. No mapa, escolha **Volume 3D** com **B** ou **L3**. Depois do cálculo, **Z** ou **Create** abre a vista espacial.

Na instalação a pistão, **F2** em **Motor** leva à estação **Hélice**, a 70% do raio, logo após o disco. **M** ou **R1 + Quadrado** abre o mapa em **Frontal XY** com a leitura **Vertical**. **Esc** ou **Círculo** volta à sonda. O nome da estação acompanha a leitura em m/s na vista ampla. O mapa respeita uma posição escolhida anteriormente. Mudar de ensaio na sonda mantém a hélice quando disponível.

No mapa, **P** ou **Touchpad** marca a base e, quando ela já existe, alterna entre **Atual − base** e a medição atual. A vista espacial usa o volume projetado. No modo de comparação, as cores do plano representam a diferença e as linhas mostram o fluxo atual. Se a entrada foi pelo campo inicial, **Voltar ao inicial** restaura esse campo na camada escolhida, sem repetir a projeção.

O título **Hélice em molinete** aparece no painel de motor e na caixa-preta quando há rotação e o torque resistente das pás é negativo. Na revisão, a mesma linha mostra a tração em N e a rotação em rpm. No túnel, **Parâmetros do motor** separa o torque do eixo do torque das pás. Os dois podem diferir durante uma aceleração.

Abra **Ajuda** com **F1** ou **Touchpad** para rever o caminho. O trecho **Medição e fluxo** acompanha a troca entre teclado e controle. No DualSense, a aba **Sonda 3D** vem logo depois de **Modelo**.

Com os painéis visíveis, mantenha **L1** ou **R1** pressionado para ver as combinações no rodapé. Um toque curto continua trocando a aba. A dica aparece depois de 0,18 s, sem atrasar os comandos. O tempo de um aviso temporário fica suspenso durante a consulta.

Ao chegar da caixa-preta com **Create**, o instante copiado já é a base. Altere uma condição e segure **R1**. **Cruz** abre a análise das forças e **Quadrado** abre o mapa. Dentro do mapa, **Touchpad** mostra a diferença em relação à base. Para escolher outra referência, feche o mapa com **Círculo** e use **L1 + Cruz** na bancada.

| Ação | Teclado ou mouse | DualSense |
|---|---|---|
| Mais detalhes ou Resumir | **I** ou botão lateral | **L1 + Triângulo** |
| Vista ampla | **Z** ou botão inferior | **R1 + Triângulo** |
| Reabrir os painéis | **Z**, **Esc**, uma seta ou **Mostrar painéis** | **Círculo**, direcional, **Cruz**, **L1** ou **R1** |
| Escala, rótulos, piso e ritmo | **X**, **H**, **G** e **T**, ou faixa de detalhes | Em **Mais detalhes**, suba além do primeiro item ou desça além do último. Escolha com esquerda e direita, altere com **Cruz** e retorne com cima, baixo ou **Círculo**. |
| Ajuda | **F1** | **Touchpad** |

Na vista ampla, o primeiro toque de navegação reabre a seleção sem alterar um valor escondido. Girar, deslocar, aproximar, trocar a câmera, pausar, alternar vetores e alternar o fluxo continuam disponíveis. A vista mostra o estado do ensaio, a velocidade do vento e, quando aplicável, a sonda, a gravação, os avisos de limite e a condição do motor. O botão de retorno é a única área de botão ativa sobre a cena.

Ao entrar na vista ampla ou trocar os vetores (**V / Quadrado**) e as linhas (**F / L3**), a faixa de estado identifica os dois modos por três segundos. **Linhas ocultas** mantém o vento e as medições. Em **Asa perfurada**, **M / R1 + Quadrado** abre o mapa na sonda da abertura.

Ao passar da vista fixa da abertura para **Componentes** ou **Resultante**, a câmera volta à **Órbita** para mostrar o centro de massa. Continuar até **Carga nas asas** enquadra as duas semiasas de frente. Se você já girou, aproximou ou deslocou a câmera, o jogo preserva o ângulo e a distância escolhidos. A escala inicial reduz as setas em conjunto quando necessário para liberar o espaço das barras. A [leitura dos sinais](tunel.md) segue a balança.

Os rótulos de força se recolhem durante o giro, o deslocamento e o zoom. Após 0,42 s em repouso, voltam se estiverem habilitados. As setas permanecem nos pontos de aplicação. Em uma ignição, o desenho reserva espaço ao redor das chamas. Na análise, as colunas de comparação aparecem quando há uma base. Os dados em CSV preservam o conjunto completo de campos.

### Rever uma sequência da caixa-preta

Em **Dados do voo**, use **F2 / Create** para copiar o instante ao túnel. Escolha **Rever sequência** no alto da bancada ou pressione **F3 / L1 + Create**. Se estiver gravando uma série de comandos, encerre a série antes de abrir a sequência.

A cena começa em pausa e recolhe as abas. O avião fica fixo no suporte enquanto o ar relativo, os comandos, a perfuração e o estado do motor acompanham a gravação. O aviso **Célula de referência** indica que faltavam peças do avião naquele instante do voo. A montagem no suporte conserva a forma de referência.

| Ação na sequência | Teclado e mouse | DualSense |
|---|---|---|
| Reproduzir ou pausar | **Espaço** ou botão junto à régua | **Cruz** |
| Recuar ou avançar um segundo | **← →** | **← →** |
| Recuar ou avançar um passo de 1/120 s | **↓ ↑** ou **Shift + ← →** | **↓ ↑** |
| Alterar ritmo entre 1×, 0,5×, 0,25× e 0,1× | **T** ou botão de ritmo | **R1** |
| Alternar vento e trajetória | **I** ou clique no cabeçalho | **L1** |
| Congelar na bancada | **Esc** ou botão superior | **Círculo** |
| Voltar sem aplicar | **F3** ou botão superior | **Create** |

O triângulo branco acima da régua indica o instante de entrada pela caixa-preta. O laranja, abaixo, indica a marca de **Dados do voo**, quando existe. Clique em um dos triângulos para ir ao passo exato. Arraste na régua para pausar e percorrer o trecho. Um gesto iniciado na imagem continua girando a câmera mesmo ao cruzar a régua. Os comandos de câmera, zoom, vetores e fluxo continuam disponíveis.

Para examinar o **Mergulho quase vertical**, alterne para **Trajetória**. A leitura **Sobre o solo** usa a velocidade do centro de gravidade do voo gravado. A inclinação negativa indica descida. Aos 11,242 s, a velocidade horizontal é 0,028 m/s e a vertical é −62,66 m/s. O vento da bancada continua sendo o ar relativo ao avião.

**Congelar na bancada** instala a condição escolhida em pausa para você testar ajustes, comparar com a base ou salvar. **Voltar sem aplicar** recupera os ajustes anteriores. As duas saídas preservam o instante e a marca da revisão original.

### Guardar uma condição da bancada

Abra **Vento → Salvar ou abrir condição…**. No resumo, com **Velocidade** em foco, uma seta para cima leva ao último botão. A janela **Condições salvas** suspende o relógio da bancada enquanto você escolhe.

1. Selecione um dos três espaços com **← →** no teclado ou no direcional. Confira o modelo, o vento, o motor e a data.
2. Use **↑ ↓** para escolher **Salvar aqui** ou **Restaurar**. Confirme com **Enter / Cruz**. Com o mouse, clique no espaço e depois no botão.
3. Se o espaço estiver ocupado, a confirmação começa em **Cancelar**. Escolha **Substituir** para concluir. **Esc / Círculo** volta um passo de cada vez.

Salvar conserva a pausa ou o funcionamento do ensaio. Para restaurar durante uma série, volte à bancada e encerre a gravação. A condição restaurada abre em pausa. Para um modelo externo, monte primeiro o mesmo arquivo, com a escala e os eixos originais. As escolhas de câmera e de voo livre ficam fora do registro.

### Comparar as semiasas

No PT-SDV ou no planador de ensaio, alterne **Vetores** com **V** ou **Quadrado** até **Carga nas asas**. Use a câmera **Frontal** para ver os dois lados. No resumo de **Avaria** ou **Comandos**, o gráfico ocupa a coluna da direita. A sonda, o motor e os ajustes de montagem mantêm seus próprios dados.

As barras verdes mostram a asa esquerda do piloto, as azuis mostram a direita. Na câmera frontal, a esquerda do piloto aparece à direita da tela. Os totais de cada semiasa ficam acima das barras. A altura de uma barra representa a sustentação daquela estação em newtons, com sinal. As barras seguem a ordem da raiz à ponta. A distância real entre estações pode variar.

- No **PT-SDV**, escolha **Asa perfurada**. Observe os cinco pontos de cada lado. As marcas rosas identificam os pontos que recebem a perda de carga do furo. Mova o furo e acompanhe a diferença **E − D**. Para ver os dez valores sobre o avião, abra **Mais detalhes** ou **Vista ampla** com os rótulos ligados.
- No **Planador**, mova os ailerons em **Comandos**. As 16 parcelas de cada lado vêm da [linha sustentadora](asa-finita.md). Ao alterar o centro de gravidade, o momento no CG pode variar mesmo que a sustentação permaneça igual. A rolagem exibida inclui o modelo inteiro.

O resumo destaca o par de maior diferença em módulo. Em caso de simetria, destaca a maior carga em módulo. Aponte uma barra para consultar outro par. No DualSense, suba além do primeiro ajuste ou desça além do último. Use esquerda e direita para percorrer as estações. Cima, baixo ou **Círculo** devolvem o foco ao ajuste de origem. A consulta mantém as deflexões e o ensaio em andamento.

## Critérios e verificações

**Hipótese.** Selecionar leituras por atividade e retirar os controles durante a inspeção deve facilitar a observação do modelo sem modificar o ensaio, interromper gravações ou perder o acesso aos controles.

| Medida em 16∶9 | Resultado |
|---|---|
| Faixa externa na composição de 1920 × 1080 | 464 × 92, equivalentes a 2,06% da tela. Com Trajetória ativa, a faixa mede 464 × 128, ou 2,86%. Os símbolos projetados ficam fora dessa conta. |
| Faixa inferior da revisão | A altura passa de 260 para 78 unidades ao recolher. A área correspondente passa de 24,07% para 7,22%. |
| Leituras permanentes do túnel em cruzeiro | A balança, o cabeçalho central e o rodapé reuniam 21 valores. O resumo de Vento mostra sete leituras à direita e o vento no rodapé. Essa contagem exclui controles, rótulos no modelo e alertas. |
| Área de projeção 3D | A bancada usa 1112 × 848 unidades, 45,48% da tela. Em Vista ampla a projeção ocupa a janela inteira, cerca de 2,20 vezes a área anterior. Os avisos e os rótulos habilitados são sobrepostos. |

O [teste de navegação](../game/tests/tunnel_play.gd) envia eventos de teclado, mouse e controle. Verifica os comandos existentes, o foco, o cancelamento de gestos, a posição da sonda, as áreas clicáveis e a igualdade da amostra de bancada antes e depois de trocar os painéis. O ensaio de contraste exige razão de luminância de pelo menos 4,5 para 1 em 14 combinações de texto e fundo, incluindo uma estimativa de sobreposição sobre branco. Esse cálculo de paleta não mede iluminação do monitor, reflexos ou percepção individual.

O [teste das condições salvas](../game/tests/tunnel_archive.gd) usa uma pasta temporária para verificar a reabertura da bancada, a proteção contra clique duplo, os três espaços, a gravação de uma série e o retorno a um modelo local. A conferência visual percorreu 11 estados da janela em 1024 × 768 com eventos do controle e em 1280 × 720 com teclado. O resumo separa os valores do vento dos dados do motor e da avaria.

O [teste da sequência](../game/tests/sequence_play.gd) verifica o isolamento entre a bancada e a revisão, a pausa, o deslocamento no tempo e as duas saídas. A conferência visual dos quatro exemplos registrou 57 imagens e 215 verificações em 1024 × 768 e 1280 × 720. Incluiu o mergulho, a perfuração, o fogo no motor e o aviso de peças ausentes. O cabeçalho de trajetória ocupou até 1.030 das 1.055 unidades reservadas em 968 combinações de velocidade. O menor contraste estimado entre os textos e seus fundos em dez pares de cores foi de 5,2 para 1. Um ensaio separado conferiu os cliques nos triângulos da régua, inclusive com marcas separadas por apenas um passo.

No percurso com eventos simulados do DualSense, o voo **Pedra no céu** foi aberto na caixa-preta aos 6,86 s. A sequência levou o instante à bancada, exibiu as combinações de **L1** e **R1**, abriu a análise, guardou uma condição, comparou o fluxo no mapa e voltou ao mesmo passo da gravação. O percurso passou em 42 verificações nas duas resoluções. A medição de 324 combinações de valores e estados de motor ocupou até 519 × 58 das 650 × 87 unidades reservadas ao resumo da condição.

O [ensaio visual](../game/tests/tunnel_visual.gd) percorre o menu, o túnel, a vista ampla, a sonda, a análise com e sem base, o mapa, a instalação de motores e a tela de ajuda. Com `--voo`, inclui pista, voo, cabine, relatório e cópia de um instante da revisão. Os eventos de controle são simulados. A confirmação do conforto com o controle físico depende do jogador e da tela em uso.

Na revisão deste ciclo, o ensaio visual gerou 40 imagens por resolução em 1280 × 720 e 1600 × 900. Também foram conferidas a posição da mira, a projeção e as legendas em 1024 × 768 e 1920 × 800. Em 1024 × 768, as letras menores exigem mais atenção. A vista ampla aproveita a área adicional acima e abaixo dos painéis.

Com o gráfico de carga, o ensaio passou a incluir uma captura adicional do planador. A inspeção em 1280 × 720 abrangeu a asa perfurada, o foco pelo direcional, os ailerons defletidos, as cargas negativas e o vento nulo. Após encurtar o título ao lado da indicação de furo, uma verificação complementar percorreu 120 estados do gráfico e 7.319 textos sem detectar corte ou sobreposição.

Uma verificação complementar mediu as larguras das fontes e estimou os limites das linhas de texto em 537 estados do túnel, com 32.139 textos, e em 294 estados de menus e revisão, com 10.112 textos. A verificação abrangeu o foco no controle, as três abas do relatório do piloto, os tipos de motor e nomes de arquivo com letras largas. A primeira rodada revelou um botão apertado e um nome de arquivo que excedia a coluna. Após os ajustes, o único encontro de caixas de texto nos menus foi o das duas linhas do título inicial, que têm espaçamento próprio. A inspeção visual confirmou que as letras ficam separadas.

A meta para **Componentes** e **Resultante** foi manter as pontas dentro da área livre nas câmeras fixas sem alterar a balança nem a proporção dos comprimentos. Uma varredura no PT-SDV combinou três velocidades, seis incidências, quatro azimutes, quatro câmeras, dois modos de vetores e três disposições dos painéis. As 3.725 pontas geradas em 1.728 condições ficaram dentro da área reservada. Em perfil a 54 m/s com incidência de −12°, a seta de sustentação negativa terminava atrás da barra. O fator de desenho comum de 0,703 levou a ponta até a coordenada vertical 787, acima da barra em 809. O teste de navegação confere o sinal, a escala e a igualdade das leituras antes e depois do desenho.

Em 58 capturas adicionais a 1024 × 768 e 1280 × 720, foram exercitados teclado, eventos de controle, vista ampla, abertura, sonda e propulsão inclinada. No exemplo com dois jatos, o módulo de 1.322 N e a parcela de 1.019 N no eixo do nariz aparecem com nomes distintos. Em uma vista alinhada com uma força, a projeção na tela pode parecer curta. Gire a câmera para ver sua direção.

### Cortes de fluxo e sensores

O ensaio de legibilidade combinou as capturas em 1600 × 900 com a medição de textos e botões no Godot sem janela. A meta foi manter cada texto dentro da área de leitura e preservar espaço entre rótulos, números e controles. Os estados sintéticos exercitam o desenho da interface com teclado e controle.

| Telas | Estados | Textos | Cortes ou sobreposições detectados |
|---|---:|---:|---:|
| Corte, volume e vista espacial | 756 | 25.812 | 0 |
| Comparação do fluxo no mapa e em 3D | 630 | 19.350 | 0 |
| Motor e estações da sonda | 288 | 14.448 | 0 |
| Sensores, Cabine, Ocorrências e revisão do piloto | 284 | 10.290 | 0 |
| Comparação e forças na caixa-preta | 96 | 2.532 | 0 |

No túnel, a verificação incluiu seis escalas, três planos, três grandezas e as etapas do cálculo. O ajuste de espaço entre a última coordenada e o nome do eixo corrigiu uma colisão em modelos pequenos. A legenda **Exportar CSV + VTI** deixou 72 unidades de margem horizontal total no botão, na escala de referência da interface. As 25 camadas de cada plano mostraram coordenadas distintas nas seis escalas, inclusive com passo de 1,04 micrômetro.

A medição de **Motor** e **Sonda 3D** percorreu os seis ensaios, as duas instalações de turbojato, cada admissão e saída, resumo, detalhes e vista ampla. As dicas de acesso e posição ocuparam até três linhas. O teste de navegação também verificou se a mira acompanha a admissão ao trocar de instalação e conserva uma posição livre ao mudar o vento.

O percurso com teclado em 1280 × 720 e eventos simulados do DualSense em 1024 × 768 gerou 48 capturas e passou em 126 verificações. O ensaio de dimensões cobriu três planos, três grandezas, cinco escalas e sete estados do mapa e da vista espacial. A legenda **Linhas atuais** passou de 16 para 20 unidades de fonte no espaço de referência, com margem horizontal mínima de 24 unidades no botão.

Para conferir o roteiro da demonstração sem gravar vídeo, execute `./tools/film-tunnel.ps1 -CheckOnly`. A comparação da asa usa o mesmo instante para a asa íntegra e a perfurada. A segunda comparação mostra a diferença entre a hélice em molinete e em cruzeiro com potência. O roteiro aguarda os cálculos com o relógio de simulação parado antes de mostrar os resultados.

Uma verificação da hélice combinou sete velocidades, cinco condições de rotação e dois estados de ignição. Dos 70 casos, 24 atenderam ao critério de molinete. Foram conferidos os rótulos e valores da revisão e 280 estados do painel de motor sem cortes. A 54 m/s em cruzeiro, o motor ligado entregou 757 N a 2.169 rpm. Com a ignição cortada e a rotação estabilizada, a balança indicou −462 N a 1.429 rpm e a potência no eixo foi de −9,1 kW.

Na consulta do piloto, o teste percorreu as regiões e ocorrências com dados de voo normal, de impacto e com valores extremos usados para forçar a largura das colunas. A dica de seleção de amostra e região coube nos dois tipos de controle. Os testes de tamanho verificam a apresentação dos dados. A precisão física e a resposta aos comandos exigem ensaios próprios.

Em **Impactos sucessivos**, a verificação visual percorreu oito estados em 1024 × 768 e 1280 × 720. A tela de sensores separou o pico de aceleração da ocorrência de lesão. O [teste da interface do piloto](../game/tests/occupant_play.gd) conferiu o clique no rodapé da pausa e do relatório, o bloqueio da retomada no instante do acidente e a recuperação do comando ao recuar. O [teste do HUD](../game/tests/hud_validation.gd) conferiu o recolhimento da dica, a prioridade dos avisos e o espaço disponível na ajuda.

Na caixa-preta, o ensaio do painel de forças combinou três faixas de tempo, seleção nos dois sentidos, teclado e controle. Foram conferidos oito estados, inclusive instantes iguais, cálculo em andamento, gravação e erro. Os botões da comparação ficam na mesma faixa do comando original. As capturas isoladas em 1280 × 720 e 1600 × 900 usaram valores sintéticos para avaliar o espaço das legendas e dos sinais de cada parcela.

Uma segunda rodada usou o voo gravado **Mergulho quase vertical** e a bancada de um turbojato. Os percursos com teclado e eventos simulados do DualSense em 1024 × 768 e 1920 × 800 geraram 92 capturas e passaram nas 304 verificações. A dica do menu coube nos dois dispositivos e **Medição e fluxo** ocupou três das quatro linhas disponíveis. Em 1024 × 768, os atalhos menores ainda exigem atenção. Os percursos incluíram admissão e escape, alternância entre o corte e a vista espacial, mudança de camada e exportação CSV e VTI.

O [teste da revisão](../game/tests/occupant_play.gd) usa um arquivo existente no lugar da pasta de destino para provocar uma falha de gravação. Depois de restabelecer a pasta, **L2 + Quadrado** gravou um novo CSV com o mesmo cálculo e preservou o arquivo anterior.

O terreno claro atrás da tabela dificultava a leitura da temperatura máxima em vermelho na linha selecionada. Com o fundo da seleção mais opaco, o menor contraste medido nessa célula passou de **3,56:1 para 4,88:1**. A medição comparou a luminância relativa da cor dos algarismos com 610 amostras de fundo acima e abaixo do valor, na mesma cena em 1600 × 900. O resultado se aplica à cena medida.

### Custo observado

Uma medição local alternou quatro passagens da versão anterior e quatro da nova, com resolução de 1600 × 900, qualidade Equilibrada, sincronização vertical desligada e Godot 4.8 Forward+ em uma RTX 3070 Laptop. Em cada trecho, a câmera girou 0,0085 rad por quadro e a bancada recebeu dois passos de 1/120 s. A coleta começou depois de 32 quadros de aquecimento por trecho. Cada linha resume 384 intervalos de quadro por versão.

| Trecho | Mediana anterior | Mediana atual | P95 anterior | P95 atual |
|---|---:|---:|---:|---:|
| Cruzeiro | 2,50 ms | 2,63 ms | 4,40 ms | 4,17 ms |
| Sonda na abertura | 3,38 ms | 3,30 ms | 5,30 ms | 7,89 ms |
| Comandos | 2,42 ms | 2,17 ms | 4,52 ms | 3,58 ms |

A meta local foi manter o percentil 95 abaixo de 16,67 ms nesses percursos. A cauda da distribuição cresceu na sonda e merece acompanhamento. Em trajetos adicionais, a Vista ampla registrou P95 de 3,23 ms e Mais detalhes, de 3,99 ms. Esses tempos incluem o trabalho de desenho, a simulação e o agendamento do sistema na máquina de teste. Outras máquinas e modelos podem apresentar valores diferentes.

Na raiz do projeto, após importar os recursos, os ensaios podem ser repetidos em PowerShell.

```powershell
& .engine/Godot_v4.8-stable_win64_console.exe --headless --path game --script res://tests/tunnel_play.gd -- --test
& .engine/Godot_v4.8-stable_win64_console.exe --headless --path game --script res://tests/tunnel_archive.gd -- --test
& .engine/Godot_v4.8-stable_win64_console.exe --path game --resolution 1600x900 --script res://tests/tunnel_visual.gd -- --test --quality=1 --voo --out=res://../.cache/conforto
```
