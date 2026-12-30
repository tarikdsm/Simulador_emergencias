# Interface em voo

Na cabine, o painel do avião é a referência. Na vista externa, uma faixa no canto inferior esquerdo reúne os instrumentos essenciais. **H** ou **L3** alterna essa faixa. O mapa e a ajuda ficam disponíveis mesmo com o HUD oculto.

| Instrumento | Leitura |
|---|---|
| IAS | Velocidade indicada em nós. Uma obstrução do pitot também afeta este valor. |
| AGL | Altura da origem do avião sobre o solo em pés. Ela coincide com o CG inicial. Em repouso no plano, indica aproximadamente 4 pés. |
| Potência | O número mostra a potência do motor no modelo. A barra âmbar mostra a posição da manete. Em uma pane, os dois podem divergir. |
| Bússola | Proa em graus, com norte em 000°. |
| Perfil da asa | Posição efetiva dos flaps em graus, inclusive durante o movimento ou uma falha. |

## Câmera perto de obstáculos

Na vista externa, a câmera procura um caminho livre entre o avião e a posição pedida pelo analógico direito. A varredura considera muros, hangares, veículos, postes e troncos. Junto a uma parede, a câmera desliza sobre a face livre. Em uma quina ou poste, ela pode recuar e subir antes de completar a volta. A vista se afasta progressivamente em um acidente. Na cabine, a câmera permanece presa ao assento.

O [ensaio de obstrução](../game/tests/view_obstructions.gd) combina uma queda no pátio a 120 passos físicos por segundo com órbitas ao redor de uma parede de 5 cm, uma quina, um poste e um tronco. A 60 quadros por segundo, cada sequência tem 480 poses. O teste exige visão desobstruída, altura da câmera acima do terreno, distância mínima de 5,95 m ao alvo externo e deslocamento de até 1,60 m entre quadros nessas trajetórias. Antes da correção, na parede fina a câmera ocupava o obstáculo em 19 poses e havia 148 linhas de visada bloqueadas.

## Consultas e comandos

| Ação | DualSense | Teclado |
|---|---|---|
| Abrir ou fechar o mapa | Create | Tab |
| Abrir ou fechar a ajuda | Touchpad | F1 |
| Mostrar ou percorrer os sistemas | Direcional esquerdo ou direito | K ou L |
| Acionar o sistema selecionado | Direcional para cima | I |
| Abrir ou fechar a seleção de panes no voo livre | Direcional para baixo | B |
| Pausar e consultar o menu | Options | Esc |

O primeiro toque mostra o sistema atual. Os seguintes mudam a seleção. Para usar o motor de partida, mantenha o comando de acionamento pressionado. No seletor de panes, os mesmos comandos escolhem e aplicam a falha. O seletor fica à esquerda na cabine para deixar a leitura dos instrumentos livre.

O mapa e a ajuda incluem uma dica referente à situação atual. O avião continua voando durante a consulta. A pausa também oferece acesso às duas telas, útil quando o sistema não reconhece o touchpad do controle.

### Pausa e revisão

**Rever voo** abre a linha do tempo do voo atual. **Salvar voo** permite guardar até dois minutos em um dos seis espaços locais. Para retomar de uma gravação, abra **Voos salvos** no início. Na linha **EX**, troque o exemplo com ← / →. Há quatro opções, de **Pedra no céu** até **Impactos sucessivos**. Durante a revisão, L3 ou I focaliza o impacto, e cada nova pressão troca o lado da asa. Quadrado ou F5 assume os comandos como treino. No voo normal, L3 continua controlando a faixa de instrumentos.

![Voos salvos com o seletor de exemplos e seis espaços locais](imagens/voos-salvos.png)

Em **Dados do voo**, **Enter / L2 + Cruz** marca a referência da [comparação de velocidades](manobras.md). Segure **Shift / L2** com ← / → para examinar um passo por vez. Com dois instantes distintos, **X / L2 + Quadrado** mostra a contribuição das forças para a variação horizontal. Repita para salvar o CSV e de novo para abrir a pasta. Volte com **Enter / L2 + Cruz**. Mover o cursor conserva a referência e fecha o cálculo anterior. Para ver o caminho do avião durante a pilotagem, ative **Configurações → HUD externo → Trajetória**.

![Indicação de trajetória na câmera externa](imagens/trajetoria.png)

Consulte os [comandos da revisão e o formato dos arquivos](cenarios.md) para conferir a compatibilidade de versões.

## Como ler a carta

O norte fica no topo. O símbolo âmbar gira com a proa do avião. A direção do vento indica de onde ele vem. A grade e a barra de escala usam milhas náuticas, com 1 NM igual a 1.852 m. A escala é estável no circuito e diminui ao se afastar do vale para conservar as três pistas no recorte.

As linhas tracejadas prolongam o eixo das pistas. A tabela mostra a extensão de cada pista, a cabeceira mais próxima, o rumo direto e a distância horizontal até ela. A cabeceira 36 fica na extremidade sul e a 18 na norte. Abaixo de meia milha náutica, a distância aparece em metros. A carta não considera obstáculos, deriva ou alcance de planeio ao calcular esses valores.

A carta usa a mesma textura de altura que o terreno, gerada por [tools/terrain.py](../tools/terrain.py). A água segue o nível definido em [region.gd](../game/world/region.gd), e as curvas de nível têm intervalo de 100 m. A largura dos símbolos de pista é ampliada para facilitar a leitura. As fontes Barlow e Barlow Condensed estão sob [OFL 1.1](../game/art/fonts/OFL.txt). Os símbolos e o relevo da carta são desenhados pelo jogo.

## Verificação

Depois da importação do projeto, execute na raiz do repositório em PowerShell.

```powershell
& .engine/Godot_v4.8-stable_win64_console.exe --headless --path game --script res://tests/hud_validation.gd
& .engine/Godot_v4.8-stable_win64_console.exe --path game --resolution 1920x1080 --script res://tests/hud_preview.gd
```

A hipótese é que alternar as consultas durante a pilotagem preserve a simulação. O teste executa a missão de pitot obstruído em dois voos de 960 passos a 120 Hz. Só um recebe atualizações da interface. O critério é igualdade das posições, orientações, velocidades, eventos e relógios, além da preservação dos comandos. A carta deve manter o avião e as cabeceiras visíveis em uma grade de 289 posições. A prova de pane mecânica com a manete avançada deve indicar 0% de potência e 100% de manete.

Uma sequência de eventos simulados de teclado e controle percorre a ajuda, a carta, a bomba auxiliar e o seletor de pane de potência parcial. O teste verifica se o painel de panes permanece indisponível em missão. O reconhecimento do dispositivo físico é verificado à parte.

O segundo comando grava imagens em `.cache/hud/`. Confira a faixa na pista, no ar e sob chuva, a cabine sem sobreposição, a seleção de sistemas longe dos instrumentos, a carta próxima da borda da região e as ajudas no teclado e no controle. Para verificar a composição completa com vegetação e efeitos, use também [screens.gd](../game/tests/screens.gd) com `-- --test` e um diretório de saída.
