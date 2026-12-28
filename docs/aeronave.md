# PT-SDV · Arte e validação da aeronave

O PT-SDV é um treinador fictício de quatro lugares com asa alta e trem triciclo fixo. A pintura combina marfim, azul-petróleo e cobre. O desenho da serra se repete na deriva e nos dois manches. O painel mistura instrumentos analógicos com uma carta da região do jogo. As leituras e os danos são aproximações para entretenimento.

## Como editar

A fonte da aeronave fica em [tools/aircraft](../tools/aircraft). O [gerador](../tools/aircraft/build.py) grava um GLB com 62 nós e 152.196 triângulos, seis texturas externas referenciadas pelo GLB e `grain.png`, usada nos materiais do Godot. Mantenha os PNG junto de [pt_sdv.glb](../game/art/plane/pt_sdv.glb). Esses arquivos já estão prontos para jogar.

| Para alterar | Arquivos em `tools/aircraft` |
| --- | --- |
| Seções da fuselagem, capô, portas e vidros | `fuselage.py` |
| Perfis, espessura, diedro, pontas de asa e dobradiças | `foils.py` |
| Hélice, pneus, carenagens e pernas do trem | `hardware.py` |
| Poltronas, comandos, painel e impressão de escalas | `cabin.py`, `panel.py` e `dials.py` |
| Pintura, rebites, faixas e textura dos materiais | `finish.py` |
| Longarinas expostas, nervuras e berço do motor | `structure.py` |
| Piloto, uniforme, cinto, rosto, headset, mãos e braços | `pilot.py`, `pilot_head.py`, `pilot_arms.py` e `pilot_geometry.py` |
| Construção de superfícies, normais, UV e exportação | `mesh.py` |

Para reconstruir, rode na raiz do projeto com Python 3.10 ou superior e Pillow. O ambiente de verificação usou Python 3.11.9 e Pillow 12.2.0. Duas gerações nesse ambiente produziram os mesmos hashes SHA-256 para os oito arquivos.

```powershell
python -m pip install Pillow==12.2.0
python tools/aircraft/build.py
python tools/aircraft/pilot.py
$godot = '.\.engine\Godot_v4.8-stable_win64_console.exe'
& $godot --headless --path game --import
& $godot --headless --path game --script res://tests/plane_validation.gd
& $godot --headless --path game --script res://tests/plane_crew.gd
```

O [teste opcional no Blender](../tools/aircraft/blender_check.py) compara a hierarquia, as contagens de triângulos e as texturas com o índice do GLB. Verifica se o Blender precisou corrigir alguma malha. Acrescente `-- --editor-copy` para gerar uma cópia com imagens incorporadas em `tools/aircraft/preview/pt_sdv.blend`. O script preserva cópias existentes. Alterações feitas nessa cópia ficam separadas do gerador. Os efeitos de material e as animações dinâmicas rodam no Godot.

```powershell
$blender = 'C:\Program Files\Blender Foundation\Blender 5.2\blender.exe'
& $blender --background --factory-startup --python-exit-code 1 --python tools/aircraft/blender_check.py
& $blender --background --factory-startup --python-exit-code 1 --python tools/aircraft/blender_check.py -- --pilot
```

## Integração

O nó [Trainer](../game/aircraft/trainer.gd) recebe a transformação global do centro de gravidade e lê o [estado do voo](../game/sim/API.md) em `sync(f, dt, cockpit)`. Chame `reset()` ao trocar de missão. A simulação permanece independente da frequência de atualização da imagem.

* O avião aponta para −Z. As pontas estão a 5,50 m do centro, com pequenas saliências nas luzes. Os pneus em repouso tocam a altura local −1,25 m. O plano da hélice fica em Z = −2,30 m, com raio de 0,965 m. A ponta do cone avança outros 0,187 m.
* A câmera usa `eye()` no espaço local. O ponto de vista do piloto no assento esquerdo fica em (−0,254, 0,572, −0,122) m, com olhar de −19,5°, campo vertical de 61,5° e plano próximo de 0,035 m. A composição foi ajustada para 16∶9. Olhe para baixo para inspecionar manetes e interruptores.
* Os ponteiros seguem a velocidade indicada, altitude, razão vertical, rumo, curva, rotação, quantidade de combustível, tensão e vazão. O horizonte responde à inclinação e à arfagem. A tela central usa o mapa e as pistas do cenário, com norte para cima. A atualização nominal da tela é de 10 Hz na cabine e 2 Hz por fora. Sem alimentação, os visores apagam e os instrumentos elétricos voltam ao mínimo. A janela de pressão é uma inscrição fixa e os interruptores sem comando na simulação mantêm a posição.
* [A deformação da asa](../game/aircraft/structure.gdshaderinc) interpola cinco estações de `f.flex` por semiasa. A torção em torno de +X passa por Z = 0,08 m. As dobradiças móveis acompanham os desvios da longarina. No trem, o deslocamento do eixo já inclui a compressão vertical.
* [O amassado local](../game/aircraft/impact.gdshaderinc) se soma ao movimento estrutural e usa o centro de maior dano de cada conjunto. Oito conjuntos podem se desprender, conservando o último estado. Os [fragmentos](../game/aircraft/fragment.gd) recebem velocidade do corpo, gravidade, arrasto e contato aproximado com o relevo. Esses destroços visuais não devolvem forças ao avião. A física do jogo determina a perda de massa e comando.

## Piloto do aeroclube

O [modelo do piloto](../game/art/plane/pilot.glb) tem 11 nós e 42.796 triângulos em 1,14 MiB. Pode ser reconstruído separadamente, só com a biblioteca padrão do Python. O gerador descreve os moldes em milímetros e grava o GLB em metros. Para abrir uma cópia editável no Blender, acrescente `--editor-copy` depois de `--pilot`. As duas gerações do piloto produziram arquivos idênticos e o Blender 5.2.3 importou a malha sem reparos.

O [controlador da pose](../game/aircraft/crew.gd) recebe o estado do voo depois da atualização dos comandos. O piloto fica no assento esquerdo e aparece nas vistas externas e no menu. A troca para a câmera interna oculta o conjunto e interrompe os cálculos da pose. O modelo só tem geometria visual, sem corpo físico nem massa adicional.

* A mão esquerda acompanha a empunhadura do manche e gira o punho quando o volante desce. A mão direita acompanha o botão preto da potência. A cinemática inversa determina a posição dos cotovelos entre os ombros e os punhos. Um pequeno alongamento evita o travamento brusco dos braços no fim do curso.
* Tronco e cabeça reagem à inclinação e à carga normal. O piloto respira e alterna o olhar entre o horizonte e o painel. São gestos ilustrativos. A direção do olhar do jogador continua independente.
* No [material do piloto](../game/aircraft/crew.gdshader), as coordenadas UV da calça e dos sapatos guardam os pesos de deslocamento dos joelhos e dos pés. O joelho cede ao manche e cada pé segue a posição longitudinal do respectivo pedal. A aplicação individual dos freios não articula os tornozelos. A trama usa o grão já existente.

O [ensaio de pose](../game/tests/plane_crew.gd) passou em 4.849 verificações, com 369 combinações de manche e potência. Checa o encaixe das mãos e articulações com tolerância de 0,1 mm, a altura do headset, a troca de câmera e a conservação do estado físico. O alongamento máximo dos braços foi de 5,4%. A menor folga estimada entre o antebraço esquerdo e a calça foi de 2,9 mm usando uma cápsula de raio variável e os vértices da calça. Essa estimativa cobre as poses amostradas e não constitui um teste de colisão de toda a malha.

## Ensaios

O [teste automático](../game/tests/plane_validation.gd) passou em 134 verificações. O raio do olho à cabeceira fica livre do capô, do painel e da fuselagem a 70 nós, a 400 m de altura e 3,8 km da cabeceira. Os dez centros dos mostradores ficam dentro do enquadramento. O teste também confronta ponteiros e comandos com valores conhecidos, provoca uma colisão de asa esquerda com uma árvore a 105 nós, verifica a curva nas três superfícies após a ruptura e acompanha oito fragmentos até o repouso e o reinício.

A hipótese de desempenho era que trocar materiais no primeiro choque exigia compilar novas superfícies durante o voo. No [percurso de impacto](desempenho.md) com `-Mode Trace`, usar o mesmo shader antes e depois do dano reduziu as compilações de superfície de 15 para 0 e as de desenho de 7 para 1. A restante coincidiu com o primeiro efeito de poeira. Os tempos de quadro constam do relatório de desempenho.

As capturas abaixo usam Vulkan e salvam PNG em `tools/aircraft/preview/`. A primeira série usa o cenário do jogo. A segunda e a terceira isolam a aeronave e o ocupante. A vista `flex` exagera os deslocamentos para tornar as conexões visíveis. As vistas `push` e `pull` ocultam a fuselagem para inspecionar os limites do manche. A última série abre o jogo com gravação de preferências desativada.

```powershell
& $godot --path game --position 4500,3000 --audio-driver Dummy --resolution 1440x810 --script res://tests/plane_field.gd -- --test runway final glide air ground
& $godot --path game --position 4500,3000 --audio-driver Dummy --resolution 1440x810 --script res://tests/plane_preview.gd -- --test profile lower bank dent break debris flex
& $godot --path game --position 4500,3000 --audio-driver Dummy --resolution 1440x810 --script res://tests/plane_preview.gd -- --test aviator shirt window visor hands wrist power push pull
& $godot --path game --position 4500,3000 --audio-driver Dummy --resolution 1920x1080 --script res://tests/plane_crew_view.gd -- --test --quality=2 --perf
```

No [ensaio do jogo](../game/tests/plane_crew_view.gd), a hipótese era que a visibilidade limitada ao exterior, os níveis de detalhe e o uso de materiais compartilhados manteriam o acréscimo mediano abaixo de 1 ms por quadro. O teste fixa a tomada e alterna o piloto oculto, visível, visível e oculto, com aquecimento e 72 quadros medidos por etapa. A tabela registra a diferença entre as medianas de GPU com o piloto visível e oculto em duas execuções na RTX 3070 Laptop, a 1920 × 1080 com qualidade 2.

| Vista | Execução 1 | Execução 2 | Primitivas adicionais |
| --- | ---: | ---: | ---: |
| Perseguição | +0,073 ms | +0,027 ms | 10.906 |
| Três quartos dianteira | +0,007 ms | +0,025 ms | 21.584 |
| Janela lateral | −0,007 ms | +0,037 ms | 42.588 |

As três vistas acrescentaram 13 chamadas de desenho. Variações próximas de zero, inclusive a negativa, estão sujeitas ao ruído da medição. Em 10 mil chamadas consecutivas, o custo médio da atualização de pose foi de 6,82 a 10,28 µs por chamada na vista externa e de 0,25 a 0,56 µs na cabine.

## Origem e licença

Geometria, pintura, escalas, emblema, personagem e código foram criados para Serra do Vento e seguem a licença GPL-3.0-only. O piloto é um personagem adulto fictício, com rosto, vestuário e acessórios originais. A tipografia é [Barlow e Barlow Condensed](../game/art/fonts/OFL.txt), sob SIL Open Font License. A carta dinâmica reaproveita a textura do terreno do jogo. Nenhuma fotografia, logomarca de fabricante, prancha técnica ou malha de terceiros foi incorporada à aeronave.

Para proporções e organização geral, foram consultadas as figuras 1-1 e 7-2 do [manual de informações do Cessna 172S](https://longislandaviators.com/wp-content/uploads/2017/10/Cessna-Information-Manual-C172S-Skyhawk-172SIM05.pdf) e o capítulo de instrumentos do [Instrument Flying Handbook da FAA](https://www.faa.gov/sites/faa.gov/files/pilots/FAA-H-8083-15B.pdf). A geometria segue as coordenadas do simulador. O exportador usa a [especificação glTF 2.0](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html) e os materiais usam [shaders espaciais do Godot](https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/spatial_shader.html).
