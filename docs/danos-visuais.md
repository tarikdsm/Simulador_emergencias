# PT-SDV · Deformação da célula

## O que se move

A hipótese visual é que o revestimento pode seguir a mesma deformação usada para calcular contatos sem precisar trocar a malha ou o material no impacto. A [estrutura da simulação](../game/sim/airframe.gd) é a única fonte de deslocamento global. O [controlador visual](../game/aircraft/frame.gd) lê `Flight.frame_flex` e atualiza os parâmetros das peças quando a curva muda. A origem, a orientação e a trajetória de cada destroço continuam sob o controle da física.

O [programa de vértices](../game/aircraft/frame.gdshaderinc) trabalha em metros no referencial do CG original. O [centro de massa atual](inercia.md) pode se afastar dessa origem. Em cada seção, interpola esquerda e direita pelo X de repouso e acrescenta à altura o produto do gradiente por Y − 0,10 m. Em seguida interpola entre as seções anterior e seguinte pelo Z. As normais seguem a inversa transposta da transformação local, calculada pelas derivadas desse mesmo campo.

| Conjunto | Seções em Z, m | Acabamentos solidários |
| --- | --- | --- |
| Motor | −2,228 e −1,112 | Capô, entradas de ar, escapamento e translação do cubo da hélice |
| Fuselagem | −1,112, −0,10, 1,35 e 2,94 | Portas, vidros, bancos, laterais do painel e estrutura exposta nas rupturas |
| Cauda | 2,94, 4,45 e 5,98 | Estabilizadores, leme, profundor e posição das luzes |

Os três deslocamentos adicionais da empenagem descrevem a ponta de cada estabilizador horizontal e o alto da deriva. A participação desses modos cresce de zero em Z = 2,94 m até o valor integral em Z = 4,45 m. Na junção com a fuselagem o contorno mede 0,295 m de meia largura, mais que os 0,18 m da raiz do estabilizador. Sem essa transição uma dobra na ponta abriria uma fresta na junção.

O leme e o profundor giram primeiro em suas dobradiças. O programa leva o vértice ao referencial do CG, calcula ali o deslocamento e o devolve à base móvel. A hélice acompanha a translação do cubo e mantém a fase angular da simulação. Na soltura, os destroços conservam os últimos deslocamentos e os comandos retidos pela física. O reinício restaura as formas e oculta as cavernas expostas. A integração não muda a massa, o passo de 120 Hz, o piloto, a câmera ou a curva da longarina da asa.

## Limites visuais

As duas faces das junções rompidas, os vincos de metal e as marcas de solo estão em [Rupturas e marcas de contato](avarias.md).

A [dobra local de chapa](../game/aircraft/impact.gdshaderinc) soma uma pequena reentrância e marcas de primer e metal exposto em torno do maior choque. A dobra se anula junto às cavernas compartilhadas. A pintura pode conservar riscos na junção. O centro do assento dianteiro, os mostradores e os controles continuam alinhados com as mãos e a câmera. O acabamento lateral do painel recua até 18 mm sob a porta curva para eliminar uma pequena quina que atravessava a faixa laranja no GLB original. O arquivo de origem permanece intacto.

A representação aproxima o revestimento por seções e uma marca de impacto predominante por conjunto. Não resolve ruptura arbitrária de chapa, colisões entre bancos e portas ou contato do ocupante. Uma compressão extrema pode sobrepor partes internas.

## Validação

* [Ensaio sem janela](../game/tests/plane_frame.gd) com 1.086 verificações após a inclusão das faces de ruptura. Confere 128 pontos de emenda, comandos nos batentes, luzes, movimento do cubo, continuidade na soltura e recuperação no reinício. O choque contra uma árvore a 80 nós acompanha o motor por 49 passos de 1/120 s e compara o formato retido e a pose de cada fragmento com o estado físico. A primeira seção à direita recuou 150 mm no ensaio.
* [Ensaio com GPU](../game/tests/plane_frame_view.gd) com 31 sondas. Compara o mesmo programa de vértices usado no avião com `Flight.frame_offset`. A tolerância para posição é 0,05 mm e para a diferença de normais unitárias é 0,003. Nas juntas, aplica também a dobra local de chapa e testa apenas a posição. As vistas `body`, `front`, `engine`, `windows`, `tail`, `joint`, `cockpit`, `air` e `away` usam curvas assimétricas amplificadas para inspeção. A vista `tree` usa colisão simulada. Os PNG ficam em `tools/aircraft/preview/frame_*.png`, fora do Git.
* A comparação diurna de controle usou oito vistas a 1440 × 810. Antes de recolher a quina do painel os oito PNG eram idênticos aos da base. Depois, a vista de flexão da asa permaneceu idêntica. Na vista frontal mudaram 37 pixels e no detalhe da porta mudaram 2.813 dos 1.166.400 pixels.

## Custo e reprodução

A meta é acrescentar menos de 0,2 ms à mediana de GPU ao ativar a deformação em uma cena fixa, sem trocar materiais durante o choque. A comparação ABBA alterna o campo zerado e o campo deformado com o mesmo dano de pintura, câmera, céu, qualidade e enquadramento frontal. Cada execução aquece os dois estados e mede 144 quadros por estado em Godot 4.8 Forward+ a 1920 × 1080, sem sincronização vertical, em uma GeForce RTX 3070 Laptop. O resultado mede o custo de apresentação nessa vista de bancada. O tempo de física e o custo da região completa ficam fora dessa comparação.

| Execução | GPU sem curva p50 / p95, ms | GPU com curva p50 / p95, ms | CPU de render sem / com curva p50, ms |
| --- | --- | --- | --- |
| 1 | 1,288 / 1,540 | 1,281 / 1,541 | 0,471 / 0,440 |
| 2 | 1,289 / 1,347 | 1,296 / 1,341 | 0,379 / 0,401 |
| 3 | 1,291 / 2,458 | 1,176 / 1,325 | 0,513 / 0,399 |

As três execuções registraram 333 chamadas e 334.624 primitivas nos dois estados. A maior diferença positiva no p50 de GPU foi 0,007 ms. A dispersão do terceiro ensaio supera essa diferença. Os resultados cumprem a meta de custo e não permitem afirmar ganho de velocidade.

```powershell
$engine = '.\.engine\Godot_v4.8-stable_win64_console.exe'
& $engine --path game --headless --script res://tests/plane_frame.gd
& $engine --path game --position 4500,3000 --audio-driver Dummy --resolution 1440x810 --script res://tests/plane_frame_view.gd -- --test --probe engine tail joint windows cockpit air tree
& $engine --path game --position 4500,3000 --audio-driver Dummy --resolution 1920x1080 --script res://tests/plane_frame_view.gd -- --test --perf
```

Os testes, o código de deformação e os materiais são originais do projeto, sob GPL-3.0-only. A origem do modelo e das texturas está em [Aeronave](aeronave.md).

## Terra e vegetação

A hipótese de [contaminação por contato](../game/sim/soil.gd) é que uma peça raspada deva carregar o vestígio após sair da faixa, mudar de câmera, separar-se do avião ou reaparecer ao retroceder a gravação. O ponto usado no desenho é uma média local ponderada pelos incrementos de cobertura. Cada peça tem uma mancha, mesmo que bata no solo em mais de um lugar.

A cobertura restante decai exponencialmente com uma dose visual. Para a célula, a dose soma a energia normal disponível dividida por 6.200 J e o trabalho de raspagem dividido por 14.500 J. No trem, a marca só aparece se houver um impacto que cause dano ou uma roda danificada arrastando no solo. No fragmento, usamos a velocidade normal na sonda e o deslocamento tangencial depois da separação. A região molhada volta a ficar limpa em até 0,32 s de imersão. Os ganhos são ajustes artísticos. Não há acréscimo de arrasto ou peso por conta dessa camada.

O [ensaio de solo](../game/tests/soil_validation.gd) exige táxi sem manchas nas três superfícies e nenhuma marca de terra no asfalto, inclusive em capotamento. Também compara a trajetória de cada um dos oito conjuntos com e sem a coleta dos sinais de contato. Uma queda sobre a pista de grama é gravada e revisitada em ordem inversa, com conferência de todas as marcas.
