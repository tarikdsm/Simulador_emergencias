# Serra do Vento

**Simulador aberto de emergências aéreas em português brasileiro** · Alfa jogável 0.3.0 · Windows x64 · Godot 4.8

[Teste de vento](docs/tunel.md) · [Piloto e caixa-preta](docs/piloto.md) · [Manobras](docs/manobras.md) · [Retomada do desenvolvimento](docs/retomada.md)

![PT-SDV sobre a serra ao entardecer](docs/imagens/serra.png)

O motor parou na aproximação. Você ainda alcança a pista ou precisa escolher um pasto? Pilote o **PT-SDV**, um monomotor de instrução de asa alta inspirado no Cessna 172S, entre as serras de uma região fictícia do Sudeste brasileiro. A cabine tem instrumentos funcionais. Na câmera externa, uma faixa discreta reúne os dados essenciais e pode ser ocultada.

## Como jogar

- **No Windows**, extraia o pacote do jogo e execute `SerraDoVento.exe` ao lado de `SerraDoVento.pck`. Uma vez extraído, o jogo funciona offline.
- **A partir do código**, clone o projeto e abra **Jogar.cmd**. Na primeira execução, o script baixa o Godot portátil do repositório oficial, verifica o SHA-256 e importa os recursos. O editor fica em `.engine/`. Abra **Editor.cmd** para trabalhar nas cenas. Uma instalação existente do Godot 4.8 Standard também pode abrir [game/project.godot](game/project.godot).
- O projeto usa Forward+ com Vulkan. Comece em qualidade **Equilibrada**. Se necessário, selecione **Desempenho** nas configurações. F11 alterna a tela cheia. Na primeira abertura, a [preparação gráfica](docs/inicializacao.md) pode levar dezenas de segundos.

```powershell
git clone https://github.com/tarikdsm/Simulador_emergencias.git
Set-Location Simulador_emergencias
.\Jogar.cmd
```

### Seu primeiro voo

Selecione **Voo livre → Iniciar voo**. Segure R2 ou W até a potência máxima. No jogo, ao passar de 55 nós, puxe o analógico esquerdo para trás ou pressione a seta para baixo e alivie o comando ao sair do chão. A assistência de manche e leme vem ligada. Nas configurações você pode manter apenas a coordenação do leme ou pilotar manualmente. Não há piloto automático.

Para começar já no ar, escolha **Missões → Silêncio no vale**. O avião estará alinhado com a pista 36 e o motor vai parar cinco segundos depois. Se quiser ajuda, use o touchpad ou F1. Para começar no pátio com o motor desligado, mantenha o direcional para cima ou J pressionado até o motor pegar.

| Ação | DualSense | Teclado e mouse |
| --- | --- | --- |
| Aumentar ou reduzir a manete | R2 / L2 | W / S |
| Arfagem e rolagem | Analógico esquerdo | Setas verticais e A / D |
| Leme para a esquerda ou direita | L1 / R1 | Q / E |
| Olhar ao redor | Analógico direito | Arrastar com o botão direito |
| Centralizar câmera | R3 | V |
| Alternar cabine e externa | Triângulo | C |
| Mostrar ou ocultar HUD externo | L3 | H |
| Frear | Cruz | Espaço |
| Estender ou recolher flaps em 10° | Quadrado / Círculo | F / G |
| Percorrer sistemas ou panes | Direcional esquerdo / direito | K / L |
| Acionar a seleção | Direcional para cima | I |
| Escolher uma pane no voo livre | Direcional para baixo | B |
| Mapa e ajuda | Create / Touchpad | Tab / F1 |
| Pausa, relatório, caixa-preta e reinício | Options | Esc |

Ao soltar os gatilhos, a manete mantém a posição. O trem de pouso é fixo. Para operar a bomba auxiliar, o combustível, o aquecimento de pitot, a ignição, a partida, a mistura ou o compensador, abra a seleção de sistemas. O primeiro toque revela o sistema atual. Mapa e ajuda mantêm o voo em andamento. Se o driver não reconhecer o touchpad, abra **Ajuda em voo** pela pausa. A tela **Configurações → Ajustar controle** mostra eixos, gatilhos e zona morta.

![Instrumentos do PT-SDV vistos do assento do piloto](docs/imagens/cabine.png)

## Teste de vento

Entre em **Teste de vento** pelo menu inicial. A aeronave fica parada sobre uma balança virtual. Gire a câmera e experimente o leme, o profundor, os ailerons e os flaps. Ajuste a direção e a velocidade do vento, a gravidade, a pressão, a temperatura, a densidade, o combustível, a carga e os motores.

Para repetir um ensaio, use **Vento → Salvar ou abrir condição…**. Os [três espaços](docs/condicoes-tunel.md) guardam até a fase da rajada, a posição das válvulas e o estado térmico do motor. Segure **L1** ou **R1** para ver os atalhos disponíveis.

![Treinador na bancada de vento](docs/imagens/tunel.png)

Comece por **Asa perfurada**. Aproxime a câmera, observe o jato pelas duas faces e abra **Sonda 3D**. Depois, em **Avaria**, selecione **Comparar com asa íntegra**. A análise sobrepõe as curvas das duas montagens e exporta os dados em CSV. **Gravar série** acompanha os transientes a 120 Hz.

Para atravessar a asa com um [corte de velocidades](docs/volume.md), pressione **M → B → Z**. No controle, use **R1 + Quadrado → L3 → Create**. O volume tem 25 camadas e pode ser [aberto no ParaView](docs/volume-vtk.md). As forças do PT-SDV vêm do modelo de voo. O campo visual é uma aproximação local de baixa velocidade.

Depois de **Comparar com asa íntegra**, feche a análise e abra o mapa. Pressione **P / touchpad** para ver **Atual − base**. Verde identifica o ar onde antes havia uma parede. **Z / Create** mostra a diferença no avião depois de calcular o volume.

![Ar atravessando o furo da asa](docs/imagens/volume.png)

Em **Motor → Instalação → Um turbojato**, compare a admissão com o escape na **Sonda 3D**. O [mapa do motor](docs/volume.md) mostra densidade local e vazão. Instale dois turbojatos e reduza uma das manetes para ver como o braço de cada motor muda a guinada.

Em **Modelo**, monte o [planador articulado](docs/asa-finita.md), o paraquedas de carga ou um arquivo local. Para comparar as semiasas, selecione **Vetores → Carga nas asas**. Experimente a vista ampla com **Z / R1 + Triângulo**. **I / L1 + Triângulo** exibe as leituras avançadas. A aba **Atmosfera** permite levar o ar e a gravidade para o voo livre.

Em **Pausa → Rever voo**, use **Touchpad ou T** para conferir as velocidades horizontal e vertical e o estado do motor. **Create ou F2** leva a condição selecionada à bancada estática. Quando voltar, a gravação estará no mesmo ponto.

Na bancada aberta pela caixa-preta, use **F3 / L1 + Create** para [rever a sequência](docs/condicoes-tunel.md#rever-uma-sequência-de-voo). Pressione **I / L1** para comparar a velocidade horizontal com a vertical no mergulho. **Esc / Círculo** congela a amostra para novos ensaios. **F3 / Create** volta sem aplicar.

[Guia do túnel](docs/tunel.md) · [Por que o motor pegou fogo?](docs/motores.md) · [Modelos GLB, OBJ e STL](docs/modelos-tunel.md) · [Verificação das manobras](docs/manobras.md)

## Piloto e trajetória

Em **Voos salvos**, selecione **EX** e use ← / →. **Mergulho quase vertical** já abre com dois instantes marcados. O avião passa de 27,6 para 62,7 m/s enquanto a velocidade horizontal cai para 0,028 m/s. Use **X no teclado ou L2 + Quadrado** para ver [quanto cada força contribuiu](docs/manobras.md). Pressione novamente para salvar em CSV. Use **Cruz / Espaço** para ver a saída do mergulho. Confira também **Fumaça na cabine** e **Impactos sucessivos** para investigar o que aconteceu com o piloto.

![Velocidade e inclinação durante o mergulho](docs/imagens/mergulho.png)

Para distinguir a direção do nariz do caminho real do avião, ative **Configurações → HUD externo → Trajetória**. O padrão **Essencial** mantém a tela livre. **L3 / H** oculta ou restaura o HUD. A [organização dos painéis](docs/conforto.md) também vale para a revisão e o túnel.

Na pausa, **P / touchpad** abre o [relatório do piloto](docs/piloto.md). Escolha a cabeça, o pescoço, o tórax, a pelve ou um dos pés. Confira a carga em cada eixo, a temperatura, a pressão da cabine, o oxigênio e a fumaça. Em **Ocorrências**, volte ao instante do impacto, desmaio, recuperação, queimadura ou morte. Na caixa-preta, **P / R2** mostra o gráfico a 120 Hz. O modelo de jogo registra os desfechos sem tirar o comando do jogador.

![Piloto em um ensaio de exposição à fumaça](docs/imagens/piloto.png)

### Explorar os dados sem abrir o jogo

Abra `build/SerraDoVento-Ensaios.html` no navegador ou extraia o pacote separado de ensaios. O [painel offline](docs/painel-ensaios.md) permite percorrer os quatro voos, sete volumes de vento e sete ensaios de bancada. Compare a asa e a hélice, confira o corte do jato direito ou abra CSV e VTI do jogo. Para gerá-lo a partir desta pasta de trabalho, use `python tools/ensaios.py` após importar o projeto.

## Escolha a emergência

| Modo | O que experimentar |
| --- | --- |
| Voo livre | Sete pontos de partida, seis condições de céu e 18 eventos. Combine combustível, vento, altura, velocidade e falhas manuais, programadas ou aleatórias. |
| Missões | Quinze desafios. Faça um circuito, enfrente panes, granizo, vento ou colisões, pouse no lago, vença a serra com flaps travados ou interrompa a decolagem na grama. |
| Cenários | Três adaptações de ocorrências publicadas pela AAIB, pelo ATSB e pelo CENIPA. Crie e salve outros quatro cenários, com até três eventos por voo. |
| Voos salvos | Escolha um dos quatro exemplos ou uma das seis gravações locais. Para guardar o trecho mais recente, use **Pausa → Salvar voo**. |
| Rever voo | Reveja até dois minutos a 0,25×, 0,5×, 1× ou 2×. Acidentes com risco persistente podem estender a gravação a três minutos após o choque. Retome um instante anterior como treino, sem alterar o recorde de missão. |

A conclusão não abre um painel em pleno voo. Quando quiser, abra a pausa e consulte o relatório com a distância, o toque, os eventos e as avarias.

As gravações desta versão usam `pt-sdv/5`. Conserve a versão anterior para reproduzir arquivos de física mais antiga. Os vídeos de demonstração e os pacotes locais ficam fora do repositório.

![Linha do tempo do voo com as falhas e o comando para retomar](docs/imagens/gravador.png)

## Pedra no céu

Na missão 13, um meteorito cruza a trajetória da asa esquerda. O som da chapa se rompendo dá lugar à vibração e ao assobio do ar na abertura. Observe a inclinação e corrija o desvio até a pista. Não há corte de câmera durante o voo.

Para experimentar agora, abra **Voos salvos → Pedra no céu**. O exemplo começa pausado três segundos antes do impacto. Pressione **Cruz ou Espaço** para assistir, **L3 ou I** para inspecionar a asa e **Quadrado ou F5** para assumir o avião. Outro toque em **L3 ou I** repete a passagem pelo lado de baixo da asa. O piloto de teste chega à pista com o dano. Você pode tentar outra manobra.

Para ver o instante do choque no seu próprio voo, escolha **Pausa → Rever voo → L3 ou I**. A câmera acompanha a asa, desacelera até 1/40 da velocidade e mostra a energia, a perda de sustentação e o fluxo de ar. Em **Cenários** ou **Voo livre**, selecione **Meteorito** como evento programado e pressione **Quadrado ou M** para experimentar outras massas e pontos de impacto.

![Abertura passante com detritos e revestimento rasgado](docs/imagens/meteorito.png)

## O que está simulado

O modelo de seis graus de liberdade avança a 120 Hz. Considera velocidade relativa ao ar, densidade, sustentação, arrasto, potência, massa de combustível, estol, rajadas, comandos e contato de cada roda. A estrutura deforma nas asas, no trem e na célula. Oito conjuntos podem se desprender. Há escoamento pela perfuração da asa, entrada de água por imersão e movimentos independentes de destroços.

A região tem 32,768 km de lado, com pista principal de 1.200 m, duas pistas auxiliares, lagos, rios, campos, serra, 187 propriedades e mais de 110 mil árvores. A malha física e o relevo próximo usam as mesmas amostras de altitude. A região se repete nas bordas.

**Limites da alfa.** Há um avião pilotável. Os turbojatos, a canópia de carga e as malhas GLB, OBJ e STL são experimentos da bancada. O escoamento é aproximado e as malhas externas são estáticas. A simulação de deformação é parcial, os fragmentos soltos têm contato simplificado e os parâmetros de resistência são estimativas. Os casos históricos usam geografia e cronologia adaptadas. Este jogo é para entretenimento. Não use para treinamento real, investigação ou avaliação de segurança.

## Desenvolvimento e testes

O [registro da alfa 0.3.0](docs/retomada.md) reúne o estado da versão, a validação do pacote, as limitações conhecidas e o próximo ponto de trabalho.

O projeto inclui os modelos e dados de terreno gerados. Python e Blender são opcionais para quem vai recriar os recursos. Os testes locais e a exportação usam o editor portátil.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\test.ps1 -Quick
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\test.ps1 -BothTerrains
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\bench-tunnel.ps1 -Repeat 3
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\build.ps1 -Zip
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\check-package.ps1
```

O teste completo pilota as missões com comandos virtuais e compara os estados a cada passo. O empacotador baixa os modelos oficiais de exportação, cria `build/SerraDoVento-Windows-x64.zip` e calcula a soma SHA-256. O último comando confere cada arquivo e inicia uma cópia extraída em modo de teste.

| Para entender | Consulte |
| --- | --- |
| Pilotagem e interface | [Instrumentos e carta](docs/interface.md) · [Táxi desde o pátio](docs/taxi.md) · [Pousos de referência](docs/jogabilidade.md) |
| Casos reais, editor, arquivos e retomada | [Cenários e caixa-preta](docs/cenarios.md) · [Desempenho do gravador](docs/otimizacao-caixa-preta.md) |
| Meteorito e fenômenos locais | [Dinâmica da perfuração](docs/perfuracao.md) · [Abertura na malha](docs/asa-perfurada.md) · [Granizo e microexplosão](docs/fenomenos.md) |
| Som e imagem em voo | [Motor, choques e asa perfurada](docs/som.md) · [Efeitos no vidro e na asa](docs/fenomenos-visuais.md) |
| Planejamento, arquitetura e decisões | [Plano](docs/plano.md) · [Engine](docs/engine.md) · [Orientações de desenvolvimento](AGENTS.md) |
| Aerodinâmica e impactos | [Física](docs/fisica.md) · [Hélice](docs/helice.md) · [Resposta a comandos](docs/resposta.md) · [Empenagem](docs/empenagem.md) · [Estrutura](docs/estrutura.md) · [Massa e inércia](docs/inercia.md) · [API da simulação](game/sim/API.md) |
| Pousos e avarias | [Aderência](docs/aderencia.md) · [Amerissagem](docs/amerissagem.md) · [Destroços](docs/destrocos.md) |
| Construção da aeronave | [Modelo e cabine](docs/aeronave.md) · [Deformação da célula](docs/deformacao.md) · [Efeitos no revestimento](docs/danos-visuais.md) · [Junções e avarias](docs/avarias.md) |
| Região e desempenho | [Terreno e aeródromo](docs/regiao.md) · [Fazendas](docs/fazendas.md) · [Matas e lavouras](docs/paisagem.md) · [Clima e iluminação](docs/clima.md) · [Desempenho](docs/desempenho.md) · [Ensaios de CPU](docs/otimizacao-estrutura.md) |

O código e os recursos originais estão sob [GNU GPL versão 3](LICENSE). O Godot, as fontes Barlow e os materiais de terceiros mantêm suas próprias licenças. Consulte os [créditos dos recursos](game/art/NOTICE.txt).
