# Sítios e fazendas da Serra do Vento

As 187 propriedades são fictícias. As sedes em L, os porões de pedra e a implantação em meia encosta têm como referência visual o inventário [Fazendas do Sul de Minas, publicado pelo IPHAN](https://bibliotecadigital.iphan.gov.br/items/71935eb3-592b-4905-a98a-8ef064e528e0). As construções misturam essa arquitetura com casas de duas águas, alpendres, currais, reservatórios e pequenas lavouras. As formas, cores e texturas foram criadas para o jogo sob GPL-3.0-only.

## Implantação no terreno

[Homesteads](../game/world/homesteads.gd) conserva o arquivo `farms.bin` e lê quatro números de 32 bits por propriedade, em metros para X e Z, radianos para a orientação e uma fração que varia o porte. O número do lote determina a semente dos detalhes. [FarmPlot](../game/world/farm_plot.gd) calcula o nível do piso nos cantos e nas interseções do perímetro com as linhas X, Z e X + Z da malha. Também verifica os vértices dentro da planta. Essas amostras incluem os extremos de altura de cada triângulo coberto. Piso e alicerce ficam em lados opostos desse intervalo.

Na região atual, 182 casas ficaram nas coordenadas originais. Outras cinco foram reposicionadas em até 25 m no mesmo lote. Os lotes 20 e 75 tinham troncos dentro da construção, e os lotes 113, 115 e 118 exigiam um patamar menos inclinado. Para os quatro lotes próximos aos eixos de pouso foram preservadas as caixas de colisão originais, inclusive a da casa em X = −1,375 m e Z = 1.185,482 m na aproximação da pista 36.

O [planejador de quintais](../game/world/farm_yard.gd) reserva espaço para o acesso, verifica limites de inclinação e distribui as benfeitorias. Há 173 acessos à rede de estradas. A busca local não encontrou via utilizável perto de 14 lotes, principalmente no trecho oeste sem estrada. Esses lotes mantêm o terreiro interno. Os caminhos acompanham o relevo e não alteram a altura nem o atrito do modelo de voo.

| Elemento | Quantidade |
| --- | ---: |
| Casas com anexo em L | 44 |
| Galpões | 111 |
| Silos | 57 |
| Caixas d’água | 155 |
| Currais | 89 |
| Trechos de cerca | 2.180 |
| Postes de energia | 262 |
| Roçados | 183 |
| Terreiros de secagem | 13 |
| Varais | 83 |
| Árvores adicionais | 711 |

Casas, anexos, alpendres, galpões, silos, caixas, cercas e postes são obstáculos simplificados por caixas orientadas. As árvores entram na mesma grade de troncos da floresta. Cabos finos, animais, roupas, vasos e móveis são detalhes visuais. O coordenador passa a floresta a `Scenery.build` antes de `Forest.build` para que os pomares usem os mesmos níveis de detalhe e colisões das outras árvores.

## Geração e materiais

A [biblioteca de peças](../game/world/farm_kit.gd) agrupa 89.417 instâncias em células por distância e geometria com [MultiMesh](https://docs.godotengine.org/en/stable/classes/class_multimesh.html). As fachadas e os telhados permanecem visíveis além dos detalhes pequenos. A [máscara de capim](../game/world/farm_ground.gd) reserva uma quadrícula somente nos blocos de 64 m ocupados. Uma imagem R8 de 1.024 × 2.496 usa 2,44 MiB com a tabela de consulta incluída. A grama também é recortada nas estradas, na via do terminal e no estacionamento.

O [gerador de materiais](../tools/farm/surfaces.py) produz oito amostras de reboco, telha, pedra, madeira, chapa, concreto, tijolo e painel solar. O canal vermelho contém a intensidade e os outros dois guardam a inclinação da superfície. O mapa já acompanha o projeto. Para refazê-lo, execute `python tools/farm/surfaces.py` com NumPy, SciPy e Pillow instalados. O arquivo regenerado teve o mesmo SHA-256 no ambiente de teste. Os pisos reaproveitam a textura de terreno já distribuída no jogo.

## Validação

O [teste de implantação](../game/tests/farm_validation.gd) passou nas 5.830 verificações. As duas montagens, física e visual, produziram os mesmos 3.107 volumes e 711 posições de árvores. A varredura dos 110 mil troncos originais não encontrou interseções com casas, galpões, caixas ou silos. Nos centroides dos 19.914 triângulos de piso, antes do pequeno deslocamento visual contra cintilação, o maior erro em relação a `Region.bed` foi 0,354 mm. O ensaio das seis rotas também passou com a grade povoada de 110.711 árvores.

```powershell
$godot = '.\.engine\Godot_v4.8-stable_win64_console.exe'
& $godot --path game --headless --import
& $godot --path game --headless --script res://tests/farm_validation.gd
& $godot --path game --headless --script res://tests/sim_routes.gd -- populated
& $godot --path game --position 4500,3000 --audio-driver Dummy --resolution 1440x810 --script res://tests/farm_preview.gd -- --test --real farm path plot27 roof27 door28 roof20 roof75 high113
& $godot --path game --position 4500,3000 --audio-driver Dummy --resolution 1920x1080 --script res://tests/farm_preview.gd -- --test --bench
```

## Custo das novas propriedades

A hipótese era que a separação por distância e o agrupamento por células permitiriam acrescentar menos de 1 ms à mediana do quadro. O [percurso de teste](../game/tests/farm_preview.gd) usa o relevo, a floresta e o capim em qualidade 1, com 60 quadros de aquecimento e 220 amostras por vista. O modo `--real` inclui os outros objetos do cenário para inspeção visual. As capturas e o relatório ficam em `tools/farm/preview/`.

Medições em Godot 4.8, Forward+, Vulkan, RTX 3070 Laptop, 1.920 × 1.080, MSAA 2× e sincronização vertical desligada. A comparação usou a versão de `homesteads.gd` da revisão `6e0bd42` e a nova implantação sobre o mesmo cenário. Depois do ensaio houve o ajuste de duas casas para desviar de árvores. Os tempos abaixo são da apresentação do cenário, sem avião ou interface.

| Vista | Antes, ms | Depois, ms | Diferença, ms |
| --- | ---: | ---: | ---: |
| Estrada da serra | 3,105 | 3,216 | +0,111 |
| Final da pista 36 | 2,895 | 2,983 | +0,088 |
| Vale | 2,992 | 3,031 | +0,039 |
| Lote 27 | 2,916 | 3,310 | +0,394 |
| Fachada do lote 28 | 3,411 | 3,905 | +0,494 |

A geração inicial nessa medição subiu de 53 para 508 ms e o pico de memória de vídeo passou de 558,2 para 571,0 MiB. A construção acontece uma vez na abertura do cenário. Em voo, as mesmas instâncias permanecem disponíveis e o motor controla o descarte por distância.
