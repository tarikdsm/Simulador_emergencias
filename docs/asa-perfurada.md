# PT-SDV · Perfuração da asa esquerda

## Escopo

A [física do impacto](../game/sim/perforation.gd) decide se a pedra atravessou o revestimento, onde ocorreu o choque e qual foi o raio da abertura. O [controlador de apresentação](../game/aircraft/perforation.gd) recebe `Flight.perforation` em metros no referencial do CG inicial. XYZ representam o centro na asa de repouso e W representa o raio. Um raio zero mantém a asa íntegra. Em voo, o relógio usa `Flight.time_s − Flight.perforation_s`. Na inspeção, a [reconstrução do encontro](../game/aircraft/penetration.gd) também resolve a fração de passo e o intervalo entre as duas chapas.

A região modelada fica no vão da asa esquerda entre os apoios a 25% e 70% da corda. O centro nominal fica em (−4,12, 0,910195, 0,11) m. A física admite até 0,30 m de variação em X e 0,08 m em Z, respeitando a folga de 0,02 m das longarinas. A espessura do perfil na posição nominal é de aproximadamente 151 mm. A abertura chega a 500 mm de diâmetro.

## Geometria

O [gerador da malha](../game/aircraft/wing_cut.gd) lê a superfície `Airfoil` do GLB durante a carga. No painel entre as estações de 3,30 e 4,81 m ele retira 256 triângulos. As duas faces do contorno reutilizam diretamente as posições, normais e coordenadas de textura de 80 vértices do arquivo original. Uma faixa de transição mais densa preserva a orientação dos triângulos quando o choque acontece perto do aileron.

A nova superfície contém 2.802 vértices e 3.772 triângulos. Cada face tem um bordo próprio de 96 segmentos, dobras estreitas, avesso e línguas de alumínio ainda presas à chapa. A saída inferior apresenta abas mais profundas. Dentro da abertura aparecem duas longarinas, nervuras, fixadores e pontas de reforços interrompidos. O espaço entre as bordas fica aberto, inclusive para a projeção de sombras. As demais superfícies do modelo e seus materiais permanecem iguais. Uma [correção localizada de UV](../game/aircraft/wing_markings.gdshaderinc) preserva a leitura de “NÃO PISE” e “AVGAS” nas faces espelhadas do atlas.

O [programa de vértices](../game/aircraft/torn_skin.gdshader) posiciona o recorte no ponto de contato real. As direções dos raios da abertura são recalculadas mantendo a fronteira exterior fixa. A altura de cada face segue o perfil de [foils.py](../tools/aircraft/foils.py). A animação abre as bordas em cerca de 15 a 21 ms e amortece a vibração local até 380 ms. A pintura e a superfície recortada usam a mesma curva de cinco estações e a mesma torção da [asa original](../game/aircraft/structure.gdshaderinc).

O contato que já abriu a passagem não cria uma segunda depressão larga sobre o mesmo local. Se outro choque atingir uma região diferente, a deformação local dessa região continua disponível. A ruptura mantém a abertura na própria malha da asa, na pose do fragmento comandada pela simulação. Reiniciar restaura a referência ao GLB intacto.

Esta é uma aproximação visual de uma perfuração única dentro do vão autorizado. As aparas que ficam presas usam uma geometria determinística. A espessura da dobra foi ampliada para leitura em câmera externa. O modelo não resolve fratura progressiva das longarinas, colisão individual das aparas ou perfurações arbitrárias fora desse painel.

## Inspeção do impacto

Em **Voos salvos → Pedra no céu**, pressione L3 ou I. O primeiro toque focaliza a entrada. Cada novo toque repete a passagem alternando entre a parte inferior e a superior. A câmera limita a velocidade do trecho central a 1/40. As pás da hélice são desenhadas conforme a rotação e o intervalo visual dessa tomada. O modelo de voo mantém os passos originais de 1/120 s e um único impulso por encontro.

O gravador pode acessar o passo que já contém a colisão. A inspeção recupera o instante em que o centro da pedra cruzou o plano médio a partir da posição de contato, da velocidade de saída e da distância percorrida no restante do passo. Em seguida, calcula a altura de cada chapa no ponto atingido. A primeira borda começa a ceder quando o raio da pedra alcança essa superfície. Para estimar a segunda passagem, usa as componentes normais da velocidade relativa antes e depois da perda de energia. Primeiro aparece a seção da pedra, depois a borda de ruptura se expande com pequenas diferenças entre as dobras. O cálculo visual não participa das forças nem antecipa danos durante a pilotagem.

No exemplo da versão 0.2.0, a primeira chapa é alcançada aos 5,348355 s e a outra aos 5,350067 s. O intervalo estimado de 1,712 ms ocupa cerca de 68,5 ms na parte mais lenta da revisão. A duração da rasgadura é uma escolha artística. Os [ensaios com alumínio de 1 mm e geometrias distintas](https://www.sciencedirect.com/science/article/pii/S0734743X05000953) ajudam a distinguir os modos de ruptura. Os resultados dessas chapas não validam a abertura deste avião.

![Parte inferior da asa durante a inspeção da passagem do meteorito](imagens/saida.png)

O [teste integrado](../game/tests/meteor_sound.gd) verifica a ordem das duas superfícies, o avanço entre passos, o segundo enquadramento, a sincronização do som e a volta ao voo original. O [ensaio gráfico](../game/tests/meteor_view.gd) salva as vistas superior, inferior, externa e de cabine para inspeção.

## Ensaios de geometria

O [teste sem janela](../game/tests/plane_perforation.gd) passou em 466 verificações. Entre elas estão os raios lançados pelas duas chapas, o contorno original da malha, a continuidade dos materiais, as estações de flexão, a abertura em câmera lenta, a volta no relógio, a separação após um segundo choque, o reinício e a rejeição de uma perfuração sem energia suficiente.

O [teste de GPU](../game/tests/plane_perforation_view.gd) usa um fundo verde e duas vistas ortográficas, uma de cada lado. Conta a área de fundo visível e calcula o diâmetro do círculo de área equivalente. A calibração considera as duas chapas juntas. As dobras reduziam em cerca de 2,6% o diâmetro livre e levaram a uma compensação radial de 2,65% nos vértices de borda. A grandeza física armazenada em `Flight` permanece inalterada.

| Prova a 640 × 480 | Resultado observado |
| --- | --- |
| Abertura de 200 mm no centro | 200,0 a 200,1 mm |
| Abertura de 500 mm no centro | 500,1 mm em ambas as faces |
| Centro e quatro extremos, dois raios e duas faces | 20 provas, maior erro de diâmetro de 0,33% e desvio de centro de até 1,9 mm |
| Flexão ampliada, ponta deslocada 1,14 m para cima | 186,0 e 477,2 mm de diâmetro projetado |
| Mesma asa depois da separação | 186,0 e 477,2 mm nas duas faces |

As 28 medições passaram. Em repouso o limite de erro de diâmetro é 3%. A flexão extrema encurta a projeção ao longo do eixo material da passagem. Nesse ensaio a tolerância é 8,5% e a diferença admitida entre a asa dobrada e o destroço é de 1 mm. Esses testes medem a representação gráfica. A resposta aerodinâmica é validada em [sim_meteor.gd](../game/tests/sim_meteor.gd).

## Custo

A hipótese era que preparar um único painel paramétrico ao carregar o treinador evitaria alocação de outra malha e compilação de novos materiais no quadro da colisão. O critério foi manter o aumento da mediana de GPU abaixo de 0,2 ms, a primeira atualização de apresentação abaixo de 1 ms e os contadores de compilação sem aumento no choque. A malha de voo normal continua sendo a original. O material do rasgo é preparado com uma instância temporária de vértices colapsados apenas no primeiro quadro da carga.

Na primeira versão, gerar a peça durante o choque chegou a levar 16 ms em depuração. O primeiro desenho ainda provocava cinco compilações de superfície e três de especialização. Na versão final não houve compilação de desenho, superfície ou especialização durante os 36 quadros acompanhados depois do impacto.

| Execução | Primeira atualização, ms | GPU íntegra p50 / p95, ms | GPU perfurada p50 / p95, ms | Maior quadro após o impacto, ms |
| --- | --- | --- | --- | --- |
| 1 | 0,352 | 1,306 / 1,574 | 1,243 / 1,491 | 21,661 |
| 2 | 0,426 | 1,344 / 1,414 | 1,354 / 1,417 | 19,206 |
| 3 | 0,296 | 1,319 / 1,401 | 1,342 / 1,430 | 22,786 |

A medição usou uma GeForce RTX 3070 Laptop, Godot 4.8 Forward+, 1920 × 1080, sem sincronização vertical e com câmera externa fixa. Cada execução alternou os estados em ordem ABBA, com 144 quadros por estado após aquecimento. O quadro passou de 307 para 309 chamadas de desenho e de 319.362 para 326.394 primitivas. O maior acréscimo observado na mediana de GPU foi 0,023 ms. A bancada isola o avião e a iluminação. O custo dos demais efeitos da pedra e da região completa depende da cena.

## Reprodução

Após importar o projeto a partir da raiz do repositório, execute em PowerShell.

```powershell
$engine = '.\.engine\Godot_v4.8-stable_win64_console.exe'
& $engine --path game --headless --script res://tests/plane_perforation.gd
& $engine --path game --position 4500,3000 --audio-driver Dummy --resolution 640x480 --script res://tests/plane_perforation_view.gd -- --test --probe
& $engine --path game --position 4500,3000 --audio-driver Dummy --resolution 1920x1080 --script res://tests/plane_perforation_view.gd -- --test --perf
& $engine --path game --position 4500,3000 --audio-driver Dummy --resolution 1440x810 --script res://tests/plane_perforation_view.gd -- --test
```

As capturas ficam em `tools/aircraft/preview/hole_*.png`, fora do Git. O último comando aceita nomes de enquadramento após `--test`. Use `top`, `bottom`, `straight`, `inner`, `edge` e `small` para o detalhe, `inboard` e `outboard` para as extremidades da faixa, `seat` para a vista do assento olhando pela janela esquerda, `outside` para o avião completo, `early` para a abertura ou `flex` e `free` para a comparação após romper.

Código e geometria originais do projeto sob GPL-3.0-only. O modelo, a pintura e o grão têm a origem indicada em [Aeronave](aeronave.md).
