# PT-SDV · Rupturas e marcas de contato

## Onde a peça se divide

O [modelo suplementar](../game/art/plane/wreck.glb) contém os dois lados das oito junções destacáveis. O [gerador](../tools/aircraft/wreck.py) utiliza as mesmas seções do capô, da caixa da asa e da cauda do [modelo original](aeronave.md). Cada chapa retorcida tem uma face interna, uma face externa e borda com espessura. A base entra alguns milímetros no contorno da peça. A seção original continua fechada, com o fundo do rebaixo deslocado da face de fechamento para evitar sobreposição de superfícies coplanares.

| Ruptura | Lado do apoio | Lado do destroço |
| --- | --- | --- |
| Motor | Parede corta-fogo, berço tubular, filtro, caixa elétrica e chicote | Bancadas de cilindros opostos, aletas, acessórios, escapamentos e mangueiras |
| Cauda | Caverna, reforços e cabos de comando | Segunda caverna, longarinas interrompidas, polias e fiação do farol anticolisão |
| Asas | Nervura do teto e conector da escora | Nervura de raiz, terminações das longarinas, dutos e fiação |
| Hélice | Flange do eixo no motor | Placa de fixação no cubo |
| Trens | Encaixe no ventre ou sob o motor | Topo do montante com conexões e mangueira partida |

O [controlador](../game/aircraft/damage.gd) instala os dois lados junto com o treinador e exibe ambos apenas quando a simulação entrega a peça em `Flight.fragments`. O lado do apoio acompanha a estrutura que o sustenta. Se o próprio motor se soltar, sua flange segue com ele. O lado do destroço herda a pose do fragmento e a deformação da última seção da peça. A posição de impacto da hélice usa o ângulo do eixo registrado pela simulação. Reiniciar ou saltar na revisão recompõe a visibilidade a partir do estado físico.

## Metal, terra e capim

O [material de impacto](../game/aircraft/impact.gdshaderinc) combina a [deformação da célula](danos-visuais.md) com vincos curtos orientados pelo choque. A luz acompanha o relevo do vinco. Nas áreas de maior abrasão aparecem primer, alumínio exposto e riscos direcionais. Os desenhos usam as coordenadas de repouso e as cores de vértice. O painel e os assentos conservam o tratamento interno. A [asa perfurada](asa-perfurada.md) mantém o recorte geométrico e a flexão da seção.

Cada marca de solo vem de `Flight.soil[id]`. Os três primeiros componentes dão o centro do contato em metros, no referencial de repouso do CG. O último componente positivo indica terra e o negativo indica grama. O módulo de zero a um controla a cobertura. A camada visual converte o centro para o pivô de cada superfície, atualizando o parâmetro de instância apenas quando a marca muda. O relógio de apresentação, a câmera e o número de quadros não determinam a intensidade da mancha. A lavagem usa o mesmo histórico da simulação.

A representação concentra os contatos em uma marca por conjunto. As oito linhas de ruptura e os componentes expostos são interpretações visuais do treinador fictício. As extremidades dos tubos e as carenagens podem se cruzar em um esmagamento extremo. Os detalhes de ferragens e cabos não criam pontos de colisão nem alteram as forças sobre o avião.

## Reprodução

A hipótese é que um único modelo adicional, oculto durante o voo normal, e os materiais existentes permitam detalhar as avarias sem mudar nenhum pixel do avião íntegro. O critério visual exige igualdade das referências do avião intacto e da perfuração isolada, manutenção das curvas nas juntas e coincidência das marcas e poses em revisão. O critério de desempenho é preservar as chamadas de desenho do voo íntegro e acrescentar menos de 0,25 ms à mediana da GPU nesta cena de inspeção.

```powershell
python tools/aircraft/wreck.py
$engine = '.\.engine\Godot_v4.8-stable_win64_console.exe'
& $engine --headless --path game --import
& $engine --headless --path game --script res://tests/plane_wreck.gd -- --test
& $engine --path game --position 5000,4000 --audio-driver Dummy --resolution 1440x810 --script res://tests/plane_wreck_view.gd -- --test
& $engine --path game --position 5000,4000 --audio-driver Dummy --resolution 1920x1080 --script res://tests/plane_wreck_view.gd -- --test --perf
```

O [teste visual](../game/tests/plane_wreck_view.gd) salva PNGs em `tools/aircraft/preview/wreck_*.png`, fora do Git. As vistas `wall`, `motor`, `rib`, `roof`, `tail`, `boom`, `gear`, `hub` e `shaft` afastam as peças para examinar as duas faces de cada junta. As vistas `contact`, `roll`, `rest` e `rest_back` usam o capotamento simulado na pista auxiliar leste com piso de inspeção plano.

O gerador, as malhas, as cores e os testes são originais do projeto sob GPL-3.0-only. O gerador usa o módulo de malhas do treinador com Python 3.10 ou superior e Pillow. Atribuições dos materiais compartilhados em [Aeronave](aeronave.md).


## Resultados

A comparação partiu de `ad9ac33`. A validação de integração usou uma cópia de `d90bdd1` com o histórico de contato do solo e os arquivos visuais desta alteração.

* O [teste de avarias](../game/tests/plane_wreck.gd) passou em 697 verificações. No capotamento, o avião parte 4,95 m acima da pista de grama, a 91 nós, inclinado 109° e com velocidade vertical de −18 m/s. A gravação de 580 passos a 120 Hz foi consultada em 82 posições regressivas e na restauração final. Visibilidade, transformação das faces de fratura, centros de contato e intensidades coincidiram com a primeira passagem.
* O contato inicial da hélice apareceu em X = −0,924 m e Y = 0,049 m. O disco contínuo pode tocar o terreno fora das duas pás desenhadas. Quando o centro está mais de 13 cm para o lado, o controle visual conserva o raio e o projeta na pá mais próxima, usando o ângulo da simulação. As sondas da hélice livre já são locais e ficam abaixo desse limite.
* Os seis ensaios de aeronave passaram em 7.427 verificações no conjunto integrado. O teste de solo acrescentou 267. A GPU passou nas 31 sondas da célula e nas 28 da abertura passante com diferença máxima de área de 0,33% em repouso.
* Onze PNGs a 1440 × 810 coincidiram byte a byte com a referência. São `fore`, `profile`, `chase`, `seat`, `doors`, `flex`, `lcd`, `wreck_whole`, `hole_top`, `hole_bottom` e `hole_flex`. A vista da asa já solta inclui as novas faces da junção e muda de aparência.
* O GLB adicional mede 2,64 MiB. Os 16 subconjuntos somam 51.328 triângulos quando todas as peças se soltam. A instalação preserva o GLB do avião, sem gerar malha no instante do impacto.

## Custo de apresentação

A medição em Godot 4.8 Forward+ usou uma GeForce RTX 3070 Laptop, 1920 × 1080 e sincronização vertical desligada. Cada execução aqueceu as quatro vistas e percorreu a sequência direta e inversa com 128 quadros úteis por vista. Os valores a seguir são as médias das medianas de duas execuções por versão. A vista de marcas usa a mesma configuração de amassados nas duas versões e injeta terra e capim apenas onde existe suporte no material. A vista de seis peças soltas usa uma câmera mais afastada e deve ser comparada consigo mesma.

| Vista | GPU antes / depois, ms | CPU de render antes / depois, ms | Chamadas antes / depois |
| --- | --- | --- | --- |
| Íntegro | 1,182 / 1,300 | 0,519 / 0,470 | 367 / 367 |
| Amassado | 1,180 / 1,332 | 0,515 / 0,454 | 367 / 367 |
| Marcas | 1,189 / 1,357 | 0,492 / 0,472 | 367 / 367 |
| Seis destroços | 1,123 / 1,206 | 0,486 / 0,562 | 474 / 518 |

A cena íntegra preservou 402.633 primitivas. Com seis destroços, elas passaram de 455.767 para 557.784, incluindo passagens de sombra. O maior aumento médio de GPU foi de 0,168 ms. O ensaio mede a apresentação do avião em um piso de referência. A física, o cenário completo e o custo de carregar recursos ficam fora da medida.
