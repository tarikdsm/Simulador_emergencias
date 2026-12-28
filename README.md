# Serra do Vento

**Simulador aberto de emergências aéreas em português brasileiro** · Alfa jogável 0.2.0 · Windows x64 · Godot 4.8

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

## Escolha a emergência

| Modo | O que experimentar |
| --- | --- |
| Voo livre | Sete pontos de partida, seis condições de céu e 18 eventos. Combine combustível, vento, altura, velocidade e falhas manuais, programadas ou aleatórias. |
| Missões | Quinze desafios. Faça um circuito, enfrente panes, granizo, vento ou colisões, pouse no lago, vença a serra com flaps travados ou interrompa a decolagem na grama. |
| Cenários | Três adaptações de ocorrências publicadas pela AAIB, pelo ATSB e pelo CENIPA. Crie e salve outros quatro cenários, com até três eventos por voo. |
| Voos salvos | Reabra o exemplo com o meteorito ou uma das seis gravações locais. Para guardar o trecho mais recente, use **Pausa → Salvar voo**. |
| Rever voo | Reveja os últimos dois minutos de comandos a 0,25×, 0,5×, 1× ou 2×. Retome um instante anterior como treino, sem alterar o recorde de missão. |

A conclusão não abre um painel em pleno voo. Quando quiser, abra a pausa e consulte o relatório com a distância, o toque, os eventos e as avarias.

![Linha do tempo do voo com as falhas e o comando para retomar](docs/imagens/gravador.png)

## Pedra no céu

Na missão 13, um meteorito cruza a trajetória da asa esquerda. O som da chapa se rompendo dá lugar à vibração e ao assobio do ar na abertura. Observe a inclinação e corrija o desvio até a pista. Não há corte de câmera durante o voo.

Para experimentar agora, abra **Voos salvos → Pedra no céu**. O exemplo começa pausado três segundos antes do impacto. Pressione **Cruz ou Espaço** para assistir, **L3 ou I** para inspecionar a asa e **Quadrado ou F5** para assumir o avião. Outro toque em **L3 ou I** repete a passagem pelo lado de baixo da asa. O piloto de teste chega à pista com o dano. Você pode tentar outra manobra.

Para ver o instante do choque no seu próprio voo, escolha **Pausa → Rever voo → L3 ou I**. A câmera acompanha a asa, desacelera até 1/40 da velocidade e mostra a energia, a perda de sustentação e o fluxo de ar. Em **Cenários** ou **Voo livre**, selecione **Meteorito** como evento programado e pressione **Quadrado ou M** para experimentar outras massas e pontos de impacto.

![Abertura passante com detritos e revestimento rasgado](docs/imagens/meteorito.png)

## O que está simulado

O modelo de seis graus de liberdade avança a 120 Hz. Considera velocidade relativa ao ar, densidade, sustentação, arrasto, potência, massa de combustível, estol, rajadas, comandos e contato de cada roda. A estrutura deforma nas asas, no trem e na célula. Oito conjuntos podem se desprender. Há escoamento pela perfuração da asa, entrada de água por imersão e movimentos independentes de destroços.

A região tem 32,768 km de lado, com pista principal de 1.200 m, duas pistas auxiliares, lagos, rios, campos, serra, 187 propriedades e mais de 110 mil árvores. A malha física e o relevo próximo usam as mesmas amostras de altitude. A região se repete nas bordas.

**Limites da alfa.** Há um avião pilotável. A simulação de deformação é parcial, os fragmentos soltos têm contato simplificado e os parâmetros de resistência são estimativas. Os casos históricos usam geografia e cronologia adaptadas. Este jogo é para entretenimento. Não use para treinamento real, investigação ou avaliação de segurança.

## Desenvolvimento e testes

O [registro da alfa 0.2.0](docs/retomada.md) reúne o estado da versão, a validação do pacote, as limitações conhecidas e o próximo ponto de trabalho.

O projeto inclui os modelos e dados de terreno gerados. Python e Blender são opcionais para quem vai recriar os recursos. Os testes locais e a exportação usam o editor portátil.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\test.ps1 -Quick
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\test.ps1 -BothTerrains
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
| Aerodinâmica e impactos | [Física](docs/fisica.md) · [Hélice](docs/helice.md) · [Resposta a comandos](docs/resposta.md) · [Estrutura](docs/estrutura.md) · [Massa e inércia](docs/inercia.md) · [API da simulação](game/sim/API.md) |
| Pousos e avarias | [Aderência](docs/aderencia.md) · [Amerissagem](docs/amerissagem.md) · [Destroços](docs/destrocos.md) |
| Construção da aeronave | [Modelo e cabine](docs/aeronave.md) · [Deformação da célula](docs/deformacao.md) · [Efeitos no revestimento](docs/danos-visuais.md) · [Junções e avarias](docs/avarias.md) |
| Região e desempenho | [Terreno e aeródromo](docs/regiao.md) · [Fazendas](docs/fazendas.md) · [Matas e lavouras](docs/paisagem.md) · [Clima e iluminação](docs/clima.md) · [Desempenho](docs/desempenho.md) · [Ensaios de CPU](docs/otimizacao-estrutura.md) |

O código e os recursos originais estão sob [GNU GPL versão 3](LICENSE). O Godot, as fontes Barlow e os materiais de terceiros mantêm suas próprias licenças. Consulte os [créditos dos recursos](game/art/NOTICE.txt).
