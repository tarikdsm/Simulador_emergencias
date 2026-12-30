# Teste de vento

O túnel do Serra do Vento permite fazer uma pergunta por vez. Quanto a asa perde se eu abrir um furo? Qual é o momento de guinada quando corto o motor direito? Por que há vazamento, mas o motor ainda não pegou fogo?

No menu inicial, escolha **Teste de vento**. A aeronave fica presa ao centro da bancada. Mova a câmera para observar os dois lados. As setas e as leituras se atualizam enquanto você altera os comandos. **F1** ou o touchpad mostra a ajuda.

![PT-SDV em cruzeiro na bancada](imagens/tunel.png)

A bancada começa com as leituras essenciais da aba atual. **Mais detalhes** mostra os dados adicionais. **Vista ampla** esconde os dois painéis laterais. Em movimento, algumas etiquetas somem para deixar a aeronave livre. Quando a câmera para, elas voltam. A aba **Motor** prioriza o diagnóstico da linha e do cofre. A aba da sonda reserva o painel para o perfil. Consulte a [organização das telas](conforto.md).

Use **Z / R1 + Triângulo** para observar o fluxo com a tela livre. **I / L1 + Triângulo** abre ou recolhe os dados adicionais. Você pode alternar a câmera, as linhas e os vetores mesmo com os painéis ocultos. A faixa superior mostra os modos selecionados por três segundos ao entrar ou fazer uma troca. **Linhas ocultas** esconde o desenho do fluxo e mantém o vento do ensaio.

![Vista ampla da bancada com a região central desobstruída](imagens/ampla.png)

## Comece por uma comparação

1. Selecione **Asa perfurada** ou pressione **6**. A câmera aproxima a asa esquerda. As linhas rosas indicam o ar que passa pela abertura. A seta rosa combina a perda de sustentação e o arrasto adicional. Gire a vista ou selecione **Inspecionar por baixo**. Para abrir diretamente o mapa na abertura, use **M / R1 + Quadrado**.
2. Abra **Sonda 3D** ou pressione **F2**. A mira começa no centro do furo. Varie o eixo, a extensão da régua e a posição da mira. O gráfico apresenta o módulo da velocidade em 49 pontos. A leitura de pressão local é dinâmica, calculada a partir da velocidade estimada. Trechos bloqueados ficam em branco.
3. Escolha **Mapa 2D → Volume 3D → Ver em 3D** para percorrer 25 camadas de ar. Pressione Q ou E para avançar em profundidade. **F** oculta o plano, **Espaço** oculta as linhas. Volte ao mapa para comparar o campo antes e depois da projeção ou para exportar o volume. Veja o [guia de cortes](volume.md).
4. Volte à aba **Avaria**. Selecione **Comparar com asa íntegra**. O jogo mede uma cópia da condição com o furo fechado e apresenta as diferenças. O vento, a rotação, os comandos e o centro de massa ficam iguais na comparação.
5. Feche a análise, abra o mapa e pressione **P / touchpad**. A vista **Atual − base** destaca a área por onde o ar passou a circular. Selecione **Vertical**, calcule o volume e pressione **Z / Create** para ver a mudança no avião. As linhas seguem o vento atual. Consulte [como ler a diferença](volume.md).
6. Volte à bancada e altere o diâmetro. Compare de novo. Para ver a distribuição, alterne os vetores até **Carga nas asas**. Na vista frontal, E e D são os lados do piloto. A numeração 0 a 4 vai da raiz à ponta. Os pontos afetados estão em rosa.

Com a montagem inicial, a 42 m/s, o furo de 50 cm produziu uma diferença de pressão estimada de **608 Pa**. O ar passou pela abertura a aproximadamente **20,66 m/s**. A vazão foi **4,06 m³/s**. A sustentação total diminuiu 204,6 N, o arrasto aumentou 69,5 N e o momento de rolagem variou em −810,7 N·m. Ao reduzir o diâmetro à metade, a vazão cai a um quarto se a pressão se mantiver.

![Mira e perfil de velocidade na abertura](imagens/sonda.png)

## Comparar entrada e saída de um motor

Em **Cruzeiro → Motor → Instalação**, escolha **Um turbojato**. Ajuste a manete, use **Estabilizar rotação** e abra **Sonda 3D**. Com o controle, são três toques em **R1** a partir de Motor. Em **Posição**, escolha **Admissão 1** ou **Jato 1**. Abra o mapa e calcule o volume para ver a vazão em kg/s, a densidade local e a pressão dinâmica. A [leitura da admissão e do escape](volume.md) explica a diferença entre a velocidade medida na mira e o empuxo da balança.

![Perfil de velocidade junto ao turbojato](imagens/sonda-motor.png)

Na aba **Motor**, experimente **Dois turbojatos**. Selecione manetes diferentes e observe a guinada. Mude a distância entre os dois motores e acompanhe o efeito do braço sobre o momento. Cada motor tem tomada de ar, vazão de combustível, rotação, inércia e direção próprias. A análise dos jatos é feita na bancada. Em voo o PT-SDV continua com o seu conjunto a pistão.

## Controles no túnel

| Ação | DualSense | Teclado e mouse |
| --- | --- | --- |
| Selecionar uma condição | Create percorre a lista | 1 a 6 ou botões superiores |
| Escolher aba e linha | L1 / R1 e direcional vertical | Tab / Shift + Tab e ↑ / ↓ |
| Ajustar | Direcional horizontal | ← / →, roda sobre o valor ou arrastar a barra. Shift acelera os passos |
| Ativar | Cruz | Enter ou clique |
| Informar um número exato | Teclado opcional | Duplo clique no valor ou Enter, digite com vírgula ou ponto, Enter confirma e Esc cancela |
| Girar, deslocar e aproximar | Analógico direito, esquerdo, R2 / L2 | Arrastar, botão central e roda. WASD e + / − também funcionam |
| Trocar vista ou recentralizar | Triângulo ou R3 | C ou R |
| Vetores e linhas de corrente | Quadrado e L3 | V e F |
| Vista ampla | R1 + Triângulo | Z |
| Mais detalhes | L1 + Triângulo | I |
| Sonda e corte | Aba Sonda 3D e R1 + Quadrado | F2 e M |
| Marcar base e comparar dentro do mapa | Touchpad | P |
| Calcular o volume no mapa e exibir no modelo | L3 e depois Create | B e depois Z |
| Pausar | Options | Espaço |
| Gravar ou encerrar a série em CSV | Segure L1 e pressione Quadrado | L ou botão Gravar série |
| Guardar uma base | Segure L1 e pressione Cruz | B |
| Abrir a análise | Segure R1 e pressione Cruz | P |
| Percorrer amostras e curvas | Direcional horizontal e vertical | ← / → e ↑ / ↓ ou apontar no gráfico |
| Exportar análise concluída | Cruz | Enter ou Exportar CSV |
| Ajuda e retorno | Touchpad e Círculo | F1 e Esc |

Em **Mais detalhes**, os controles adicionais permitem alterar a escala das setas (**X**), rótulos (**H**), piso (**G**) e velocidade da animação e dos sistemas (**T**). A tecla **E** estabiliza a rotação pela solução de equilíbrio. Com a bancada pausada ainda é possível editar as grandezas e medir as forças instantâneas. Para observar a aceleração do eixo ou a ação de uma rajada, retome a simulação.

## O que muda em cada aba

- **Vento** controla a velocidade relativa, a origem horizontal, o fluxo vertical, uma rajada senoidal e a altura para o efeito solo. Zero grau horizontal significa ar vindo do nariz. +90° vem da direita. Fluxo vertical positivo sobe por baixo da aeronave. A rajada varia o módulo, sem inverter a direção.
- **Atmosfera** usa ar seco. Escolha o padrão ISA por altitude ou fixe dois valores entre pressão, temperatura e densidade. O terceiro acompanha a equação do gás ideal. A gravidade muda o peso. A altura sobre o solo é independente da altitude atmosférica.
- **Comandos** movimenta ailerons, profundor, leme e flaps do treinador. **Equilibrar no suporte** procura fluxo vertical, profundor e manete para anular a força longitudinal, o saldo vertical e o momento de arfagem. Use vento de frente sem rajadas, hélice operante e linha íntegra. Uma tentativa sem solução mantém os valores anteriores.
- **Motor** alterna a hélice, um turbojato, dois turbojatos e a montagem sem motor. Ajuste manetes, ignição, mistura, características de cada motor e posições dos jatos. Consulte os [ensaios de motor](motores.md).
- **Avaria** recorta as duas faces da asa esquerda no vão modelado. O diâmetro mínimo efetivo é 3 cm. As longarinas e a margem de borda limitam o máximo local a até 50 cm. Restaurar a asa remove o recorte.
- **Modelo** muda combustível, carga e posição da carga no PT-SDV. Também monta o planador articulado, um paraquedas de carga ou um arquivo local GLB, OBJ ou STL. Veja [preparação, restrições e calibração das malhas](modelos-tunel.md).
- **Sonda 3D** mede o campo aproximado de velocidade no exterior. Escolha uma estação, use coordenadas ou arraste a mira no plano da câmera. Para mudar a profundidade, rode a câmera e arraste de novo. O botão da aba exporta o perfil em CSV.

Na aba **Vento**, use **Salvar ou abrir condição…** para guardar até três ensaios e restaurá-los em pausa. Abra o [guia de condições](condicoes-tunel.md) para repetir um instante, inclusive no meio da partida ou da extinção de uma chama. Manter **L1** ou **R1** pressionado revela os atalhos no rodapé.

Ao escolher um dos seis ensaios iniciais, o túnel ajusta vento, atmosfera, comandos e regime do motor. A instalação escolhida e a carga permanecem. Ao montar outro modelo, a propulsão volta à configuração inicial desse corpo. A condição **Asa perfurada** sempre monta o PT-SDV.

Para observar a hélice com o motor cortado, escolha **Cruzeiro** e desligue o motor na aba **Motor**. Quando o vento faz girar as pás, o título muda para **Hélice em molinete**. A tração negativa indica que a hélice freia a aeronave. **Potência no eixo** usa o torque do motor e a rotação. Um valor negativo indica que o motor absorve trabalho. Em **Parâmetros do motor**, a dica mostra separadamente o torque resistente das pás. Na aba **Motor**, use **M / R1 + Quadrado** para abrir o mapa da hélice. Na **Sonda 3D**, escolha **Hélice → Mapa 2D → Frontal XY → Vertical** para observar o giro do ar. Para medir o efeito do corte, marque a base com o motor ligado e compare os dois regimes na [mesma posição do disco](volume.md).

Para experimentar uma geometria própria, arraste um arquivo sobre o túnel ou use **Modelo → Abrir GLB, OBJ ou STL**. O GLB abre diretamente em metros. No OBJ ou STL, confira a unidade, o eixo que aponta para cima e o eixo da frente no arquivo de origem. O painel começa em metros, +Y e −Z no OBJ e em milímetros, +Z e +Y no STL. Há opções de centímetros, pés e polegadas. Selecione **Montar modelo**. Confira a extensão em metros, a massa e o centro de gravidade. **Escala e orientação** permite repetir a montagem dos três formatos.

Uma malha simples representa a geometria em uma pose estática. O jogo não deduz juntas, massa ou características de um motor pela aparência. GLBs preparados podem informar articulações nos nós por `extras.sdv_control` e parâmetros de aerodinâmica no campo `asset.extras.sdv_aero`. Em **Modelo → Centro de massa e referências**, confira a montagem, a área e o comprimento usados nos coeficientes.

Para testar as articulações, abra **Modelo → Montar planador de ensaio**. Em **Comandos**, mova o leme e os dois ailerons, depois os flaps e o profundor. Em **Vetores → Carga nas asas**, compare os lados na estação de maior diferença. O exemplo tem seis dobradiças e 16 estações por semiasa. A [linha sustentadora](asa-finita.md) usa a geometria e os dados aerodinâmicos fornecidos pelo autor. O arquivo `modelos/planador.glb` acompanha o pacote para servir de referência.

![Comparação entre estações do planador com ailerons defletidos](imagens/planador.png)

A abertura ajustável pertence ao PT-SDV. Para comparar outro objeto com e sem uma abertura, prepare as duas malhas no modelador, mantenha a mesma montagem e use **Marcar base** na primeira antes de abrir a segunda. Com a mesma caixa externa em metros, o mapa retém a primeira geometria e repete vento e comandos na segunda. [Os dois painéis OBJ](modelos-tunel.md) demonstram esse percurso. Se as dimensões mudarem, resta a comparação da balança. Confirme a mesma área de referência antes de comparar coeficientes. Forças e momentos mostram o efeito absoluto na balança.

### Condições iniciais do treinador

Valores de referência com tanque cheio, conjunto a pistão original e sem carga extra. Tração é a componente longitudinal do propulsor. O saldo vertical inclui o peso.

| Condição | Ar (m/s) | Fluxo vertical | Flaps | Sustentação (N) | Arrasto (N) | Tração (N) | Saldo (N) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Decolagem | 31 | 9° | 10° | 11.834 | 1.207 | 2.055 | +535 |
| Cruzeiro | 54 | 1,57° | 0° | 11.318 | 1.067 | 757 | 0 |
| Pouso | 32 | 4° | 30° | 11.060 | 1.553 | 259 | −201 |
| Estol | 27 | 18° | 0° | 9.913 | 1.143 | 563 | −1.562 |
| Vento cruzado | 34 | 6° | 20° | 12.484 | 1.720 | 527 | +1.252 |
| Asa perfurada | 42 | 6° | 0° | 13.287 | 1.220 | 907 | +1.999 |

No cruzeiro, a sustentação inclinada tem componente para a frente nos eixos da bancada. É por isso que a tração pode ser menor que o arrasto com o saldo longitudinal próximo de zero. O equilíbrio procurado é longitudinal. Ainda pode haver momentos de rolagem e guinada.

## Do voo ao túnel e de volta

Em **Pausa → Rever voo** ou **Voos salvos**, abra **Dados do voo** com o touchpad ou **T**. A caixa-preta mostra as componentes horizontal e vertical da velocidade no mundo, além da velocidade relativa ao ar, inclinação da trajetória, ângulo de ataque, carga, tração, rotação e estado do cofre. A curva usa os estados salvos a cada 0,25 s. Os pontos destacados e as leituras numéricas vêm do instante de reprodução a 120 Hz.

![Conferência de uma manobra na caixa-preta](imagens/telemetria.png)

Com os dados abertos, pressione **Create** ou **F2** para copiar o instante para o túnel. O suporte começa pausado. A referência retém o vento relativo no corpo, o ar dentro da faixa da bancada, a carga, os comandos, o furo e o [estado do conjunto propulsor](condicoes-tunel.md#levar-um-incêndio-ao-túnel). Isso inclui o combustível acumulado junto ao escape e a fase da falha parcial. Se o motor ou a hélice se soltou, o ensaio abre sem propulsão. A célula de referência fica nivelada e sem giro. Deformação, peças ausentes, alagamento e outras falhas da célula ficam de fora. Ao voltar, a gravação permanece pausada no mesmo ponto.

Ainda na bancada, pressione **F3 / L1 + Create** para [rever a sequência do voo](condicoes-tunel.md#rever-uma-sequência-de-voo). Use **I / L1** para ver a trajetória sobre o solo. **Esc / Círculo** congela a amostra na bancada. **F3 / Create** volta sem aplicá-la.

Para experimentar outra gravidade no jogo, ajuste a aba **Atmosfera** e escolha **Usar no voo livre**. A tela de voo livre identifica a referência ativa. A opção usa a pressão e a temperatura na altitude indicada para calcular as condições nas demais altitudes. Não transfere vento, carga, avarias ou motores. **Restaurar voo livre** remove a referência. O ajuste dura a sessão e integra a caixa-preta quando você salva o voo. Missões e cenários mantêm a atmosfera original.

## Medidas e limites

A balança soma cada força em seu ponto de aplicação, os binários e os momentos em torno do centro de massa. A sustentação é perpendicular ao vento, o arrasto acompanha o fluxo e a força lateral usa o eixo transversal do vento. O eixo longitudinal do corpo aponta para −Z, a direita para +X e o alto para +Y. Na tela, rolagem positiva abaixa a asa direita, arfagem positiva levanta o nariz e guinada positiva aponta para a direita. A reação que o suporte teria de aplicar tem sinal oposto ao saldo.

No modo **Por peça**, cada seta mostra a direção da reação daquela parte. As etiquetas mostram o módulo das forças combinadas. Na hélice, a etiqueta mostra a tração axial com sinal. **Resultante** soma aerodinâmica, propulsão e peso, com o módulo na etiqueta. **Carga nas asas** reparte a sustentação das semiasas pelos mesmos dez pontos usados pela viga em voo ou pelas 32 estações da asa finita do planador.

**Componentes** reúne as setas no centro de massa. Sustentação, arrasto, lateral, tração e peso usam os sinais da balança. O peso aponta para baixo e tem sinal negativo. A sustentação acompanha os eixos do vento e pode inverter de sentido. Com a propulsão inclinada, a etiqueta **Propulsão total** indica o módulo da soma das forças dos motores. A balança mostra **Tração em −Z**, a parcela dirigida ao nariz.

A escala linear mantém a razão dos módulos. A escala de raiz quadrada facilita ver forças pequenas. O peso é a referência de comprimento. Na câmera inicial de **Componentes** e **Resultante**, **Raiz auto** indica que o desenho foi reduzido pelo mesmo fator em todas as setas para caber na área livre. Mover a câmera ou escolher outra escala libera o enquadramento. **Centrar** recupera a câmera inicial.

A [análise](../game/sim/tunnel_scan.gd) congela a rajada no instante selecionado e estabiliza os eixos em cada amostra. No treinador e no planador com ficha de asa, mede 81 ângulos de −14° a +26° em passos de 0,5°. Na malha genérica, mede 61 de −90° a +90°. A curva usa o **fluxo vertical**, que pode divergir do ângulo de ataque com vento lateral. A tabela de comparação inclui o estado instantâneo. A melhor razão de sustentação e arrasto é a das amostras válidas medidas. Quando o intervalo angular da referência é igual, a curva tracejada mostra a base e a linha sólida mostra a configuração atual. Sem vento externo, os coeficientes adimensionais ficam indefinidos.

![Curvas para as configurações íntegra e perfurada](imagens/polar.png)

Para medir transientes, comece uma **série** antes de mover um comando ou romper uma linha. Ela inclui uma amostra inicial e uma por passo de 1/120 s. O cabeçalho identifica o instante na série, o trecho e as colunas da balança. O tempo da série continua crescente ao trocar de condição. O relógio da bancada reinicia nessa troca. A pausa suspende a gravação. Encerre com **L**, com o botão da série ou ao sair do túnel. O arquivo é fechado automaticamente após dois minutos simulados. Para guardar o intervalo seguinte, inicie outra série.

Os arquivos ficam em `%APPDATA%\Godot\app_userdata\Serra do Vento\ensaios`. O CSV usa vírgula entre colunas e ponto decimal. As linhas `base`, `atual`, `varredura` e `varredura_base` identificam os ensaios. Forças em N, momentos em N·m, ângulos em radianos, pressão em Pa e temperatura em K. Os canais de comando do manche e leme são frações do curso. Rotação em rpm e volumes de combustível em litros têm colunas identificadas. O arquivo da série distingue o tempo relativo `series_s` do tempo `elapsed_s` da condição. Os campos `mx_nm`, `my_nm` e `mz_nm` são componentes no corpo. Para reproduzir a ordem da tela, use −Mz, Mx e −My. A vazão assinada é positiva para cima. A área de referência do PT-SDV é 16,16513 m². A corda é a área dividida pela envergadura de 11 m.

O modelo compartilha o [cálculo de forças do voo](../game/sim/aero.gd) e a [estimativa de vazão e perda de pressão](perfuracao.md). Segue as definições de [sustentação e arrasto](https://www1.grc.nasa.gov/beginners-guide-to-aeronautics/lift-to-drag-ratio/) e da [equação de estado](https://www1.grc.nasa.gov/beginners-guide-to-aeronautics/equation-of-state/) apresentadas pela NASA. O campo de visualização combina vórtices de asa e empenagem, desvio no corpo, esteiras dos propulsores e um jato pela abertura. A integração acompanha a superfície triangulada. A geometria das linhas pode levar alguns quadros para acompanhar uma mudança brusca. A balança responde no passo atual.

A medição na sonda pode ser expandida para um [volume local com conservação de vazão](volume.md) e [exportada em VTI](volume-vtk.md). O campo é uma aproximação de baixa velocidade. Não resolve turbulência, camada limite, choques ou pressão ponto a ponto por CFD. A distribuição nos nós é uma hipótese estrutural e a sonda consulta a aproximação do campo. O laboratório serve para comparar hipóteses dentro do jogo. Não use para dimensionar, certificar ou operar aeronaves.

[Ensaios de aceitação](ensaios-03.md) · [Manobras](manobras.md) · [Desempenho](otimizacao-tunel.md) · [Contrato em GDScript](../game/sim/API.md)
