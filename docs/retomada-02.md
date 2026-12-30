# Serra do Vento · Retomada de 28 de dezembro de 2026

**Alfa 0.2.0 para Windows x64** · [Código do executável](https://github.com/tarikdsm/Simulador_emergencias/tree/2fed0c6b281c5c74757b0793c8ad5922b81b271d) · Godot 4.8 Standard · GPL-3.0-only

Nesta versão você pode ligar o PT-SDV no pátio, decolar, lidar com avarias, pousar e rever o voo. Comece a próxima sessão pela pilotagem manual com o DualSense via Bluetooth. A versão publicada em `main` está marcada como `v0.2.0`.

## Para voltar a voar

Na máquina de desenvolvimento, execute `build/windows/SerraDoVento.exe`. Para copiar o jogo, extraia `build/SerraDoVento-Windows-x64.zip` inteiro. Mantenha o EXE e o PCK lado a lado. A primeira abertura pode demorar dezenas de segundos durante a preparação gráfica. As seguintes costumam ser mais rápidas na máquina testada. Veja o [ensaio de inicialização](inicializacao.md).

1. Em **Voos salvos → Pedra no céu**, a caixa-preta abre três segundos antes da colisão. Cruz ou Espaço reproduz. L3 ou I acompanha o impacto. Um segundo toque mostra a saída pela parte inferior da asa.
2. Use Quadrado ou F5 para assumir o avião no ponto escolhido. A tentativa é treino. Para começar do início com pontuação, escolha **Missões → 13 · Pedra no céu**.
3. Em voo, o analógico esquerdo pilota e o direito move a câmera. R2 e L2 ajustam a manete. L1 e R1 comandam o leme. Triângulo muda de câmera, R3 recentraliza, L3 esconde o HUD externo, Cruz freia. Quadrado e Círculo alteram os flaps. O trem é fixo.
4. Options ou Esc abre a pausa. **Rever voo** consulta o trecho atual. **Salvar voo** guarda até dois minutos em um dos seis espaços. O relatório também fica na pausa. Mapa e ajuda são opcionais.

[Controles e carta](interface.md) · [Táxi](taxi.md) · [Guia das missões](jogabilidade.md) · [Editor de cenários e retomada](cenarios.md)

## Entrega local e dados pessoais

| Arquivo em `build/` | Conteúdo |
| --- | --- |
| `windows/SerraDoVento.exe` e `windows/SerraDoVento.pck` | Jogo e recursos para abrir diretamente |
| `SerraDoVento-Windows-x64.zip` | Oito arquivos com o jogo, instruções e licenças. 151.783.569 bytes |
| `SerraDoVento-Windows-x64.zip.sha256` | Soma do ZIP desta exportação |
| `SerraDoVento-Meteorito.mp4` | 40,07 s. Captura do jogo com cortes, inspeção das duas faces, cabine, pouso e relatório |
| `SerraDoVento-Voo.mp4` | 56,57 s. Treze tomadas da serra, pilotagem, emergências, destroços e pousos |

SHA-256 do ZIP entregue em 28/12/2026

```text
519cf78e75193d71be1c309d02198faf4d7b0787ae3a4d9b0132e6c604c23d64
```

Os dois vídeos foram renderizados pelo Godot a 1.600 × 900, 30 quadros por segundo, com H.264 e AAC estéreo a 48 kHz. Os roteiros são [meteor_show.gd](../game/tests/meteor_show.gd) e [showcase.gd](../game/tests/showcase.gd). O áudio inclui o motor, a passagem do meteorito, o corte da chapa, choque transmitido à cabine e fluxo de ar. A [documentação de áudio](som.md) descreve como potência, avarias, distância e câmera alteram a mixagem.

Uma cópia do ZIP, dos vídeos, das somas e do registro dos testes está em `build/versoes/0.2.0-2fed0c6/` na máquina de desenvolvimento. Os binários, vídeos e a engine portátil permanecem locais. O repositório público contém o código, os recursos, os geradores, os testes, a gravação de exemplo e a documentação. A ausência de `build/` em um clone novo é esperada.

O perfil do jogo fica em `%APPDATA%\Godot\app_userdata\Serra do Vento`. Guarde `settings.cfg`, `cenarios/` e `voos/` antes de migrar de máquina. A versão 0.2.0 grava dados no modelo `pt-sdv/2`. Os estados de massa e das avarias mudaram. Para um voo salvo em `pt-sdv/1`, use a cópia de 0.1.0 preservada localmente em `build/versoes/0.1.0-1be2a3d/`. Uma gravação incompatível não é substituída sem confirmação.

## O que está implementado

| Área | Estado no fechamento |
| --- | --- |
| [Projeto](plano.md) e [engine](engine.md) | Godot portátil em `.engine/`, sem custo de engine para o desenvolvimento. A decisão priorizou controle por código, reprodução e exportação local. |
| [Região](regiao.md), [vegetação](paisagem.md) e [fazendas](fazendas.md) | Região rural fictícia do Sudeste de 32,768 km de lado. Três aeródromos, serras, rios, lagos, 187 propriedades e 110.711 árvores. A região se repete nas bordas. |
| [Modelo](aeronave.md), [clima](clima.md) e [câmeras](interface.md) | Monomotor de instrução de asa alta inspirado no 172S. Cabine instrumentada e câmera externa com prevenção de obstruções. Seis condições de céu. |
| [Dinâmica](fisica.md), [hélice](helice.md) e [resposta](resposta.md) | Seis graus de liberdade a 120 Hz, assistência ajustável, partida a frio, consumo, torque e hélice de passo fixo. Sem piloto automático por padrão. |
| [Acidentes](estrutura.md) e [rupturas](avarias.md) | Flexão, torção, amassados, oito conjuntos destacáveis, faces de ruptura, contato e sujeira por peça. O [balanço](inercia.md) acompanha massa, combustível, água, inércia e centro de gravidade. |
| [Missões](jogabilidade.md) e [casos históricos](cenarios.md) | Quinze missões, sete saídas, 18 eventos no voo livre, falhas manuais, programadas e aleatórias. Três casos adaptados e quatro espaços para cenários personalizados. |
| [Meteorito](perfuracao.md), [granizo e microexplosão](fenomenos.md) | Massa e ponto do impacto ajustáveis no voo livre e no editor. Recorte nas duas chapas, alterações de sustentação e arrasto, circulação de ar e [água por imersão](amerissagem.md). |
| [Otimização](desempenho.md) | Bancadas reproduzíveis de [estrutura](otimizacao-estrutura.md), [caixa-preta](otimizacao-caixa-preta.md), terreno, câmera e primeira abertura. As tabelas históricas indicam as condições de medição. |

## Evidências da sessão

- **Regressão.** As 61 baterias de `tools/test.ps1 -BothTerrains` passaram em 388,8 s no clone do GitHub em `2fed0c6`. O conjunto inclui as rotas com e sem os obstáculos do cenário, o táxi com atraso no leme, a validação da caixa-preta e os testes de avarias. O fechamento após esse commit alterou apenas a documentação e suas imagens.
- **Pacote.** O [verificador](../tools/check-package.ps1) conferiu SHA-256, os oito arquivos extraídos e a versão Windows 0.2.0.0. Na cópia descompactada, o jogo registrou `EXAMPLE_READY` após ler a gravação, observar a perfuração e conferir a parada na pista. Depois registrou `FLIGHT_READY`. O teste automatizado usa saída de áudio desativada. O áudio foi conferido nos dois vídeos gravados pelo Godot.
- **Controle.** O executável reconheceu o DualSense Wireless Controller. Os percursos foram pilotados por entradas virtuais. O ensaio de táxi repetiu a saída do pátio com e sem 300 ms de atraso no leme. Nenhuma roda saiu do pavimento. Essa bancada não mede a latência do Bluetooth.
- **Meteorito.** Na missão de referência, a pedra de 5 kg cruzou a asa aos 5,35 s. Velocidade de queda de 92,02 m/s, energia relativa de 24,96 kJ e 7,47 kJ transferidos no modelo. A perfuração nominal de 50 cm ficou entre as longarinas. As 28 sondas de área na GPU passaram. A separação temporal estimada entre as duas superfícies foi de 1,71 ms. A [apresentação da ruptura](asa-perfurada.md) interpola essa passagem para a inspeção.
- **Recuperação.** Com a primeira correção 0,75 s após o contato, o piloto de teste pousou a 358,6 pés/min e parou a 2,45 m do eixo. Sem intervenção, houve acidente. Doze atrasos testados de 0 a 10 s deram pousos bem-sucedidos com a mesma lógica de controle. Esses resultados demonstram uma rota possível no jogo. Não medem probabilidade de sucesso humano ou resistência de uma asa real.
- **Rupturas e líquidos.** O teste de inércia passou em 7.076 verificações. Com os tanques cheios, a perda da asa esquerda desloca o centro de massa 23,13 cm para a direita. Na bancada de imersão, 48 L no vão da asa deslocam o centro 16,80 cm em direção à abertura.
- **Gravação.** A validação de arquivos passou em 584 verificações, inclusive marcas variáveis de granizo e arquivos truncados. A comparação do gravador cobriu 3.017 estados e quatro arquivos. O p95 mediano do passo com perfuração e gravação simultânea passou de 1,159 para 0,599 ms na bancada descrita no [relatório](otimizacao-caixa-preta.md).
- **Imagem.** Foram conferidas capturas das telas, da cabine, da região e da inspeção no código desta versão. A bancada de avarias verificou 697 condições e o ensaio de solo, 267. A medição da malha separada aparece em [avarias](avarias.md).

## Como continuar no projeto

Abra `Editor.cmd` para editar ou `Jogar.cmd` para iniciar pelo código. O projeto Godot começa em `game/project.godot`. Os cenários ficam em `game/play/`, o modelo em `game/sim/`, a apresentação em `game/aircraft/`, `game/world/`, `game/audio/` e `game/ui/`. Leia o [contrato de física](../game/sim/API.md) antes de alterar a dinâmica. A raiz do Git e a pasta do Godot são diferentes.

Para conferir o estado e repetir a validação na raiz, use o PowerShell.

```powershell
git status --short --branch
git log -1 --oneline
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\test.ps1 -Quick
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\test.ps1 -BothTerrains
```

Ao mudar o modelo ou o conjunto de campos da caixa-preta, verifique a compatibilidade das gravações. O [procedimento de regeneração do exemplo](cenarios.md) valida a reprodução até a parada na pista. Não regenere o arquivo só para ocultar uma diferença de trajetória.

Para atualizar o pacote local, feche a cópia em execução, preserve a versão anterior desejada e use os comandos abaixo. O arquivo de soma é recalculado a cada exportação.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\build.ps1 -Zip
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\check-package.ps1
```

## Próxima sessão

1. **Pilotagem manual.** Verificar zona morta, precisão de L1/R1 no táxi, gatilhos, vibração e conforto do analógico em **Pedra no céu**. Comparar a primeira tentativa com a gravação do exemplo antes de mudar a curva de assistência.
2. **Limites dos acidentes.** Repetir o ensaio de [destroços](destrocos.md) em encostas. Na série registrada, 41 de 256 peças ainda estavam ativas aos 40 s. Separar deslizamento físico de instabilidade de contato. Verificar recortes internos nos esmagamentos extremos.
3. **Validação de voo.** Revisar as diferenças de leme e espiral em [resposta a comandos](resposta.md) e ampliar a comparação de massa e centragem. Manter o teste de pouso e a comparação com e sem obstáculos.
4. **Decisão de expansão.** A versão tem um único monomotor. A inclusão de um helicóptero exige um modelo de rotor, comandos próprios e ensaios de autorrotação. Não há outra aeronave jogável nesta entrega.

O projeto é uma alfa de entretenimento. Abertura, fragmentação, atrito e resistência são estimativas de jogo. As adaptações históricas mudam aeronave, terreno ou sequência temporal. Não use para treinar uma emergência real, investigar acidentes ou orientar decisões de voo.
