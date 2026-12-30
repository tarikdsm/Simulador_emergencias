# Modelos 3D no teste de vento

O túnel aceita o PT-SDV, um paraquedas de carga, um planador de ensaio e arquivos locais GLB, OBJ e STL. A montagem mantém o corpo fixo. A balança mede o esforço que o suporte precisa equilibrar. O PT-SDV tem o [modelo usado em voo](../game/sim/aero.gd). O paraquedas e as malhas sem dados aerodinâmicos usam uma [estimativa de pressão sobre a superfície exposta](../game/sim/mesh_aero.gd). O planador mostra como fornecer articulações e dados de asa no próprio GLB.

## Um ensaio de dois minutos

1. Em **Modelo**, escolha **Paraquedas**. Confira a massa de 90 kg e deixe o motor desligado, em **Sem motor**.
2. Em **Atmosfera**, escolha **Padrão ISA** a 0 m com gravidade de 9,80665 m/s². A densidade será de 1,225 kg/m³.
3. Em **Vento**, zere a rajada. Use **Fluxo vertical** de +90° e velocidade de 7 m/s. O ar sobe em direção à boca da calota. Gire a câmera para observar o topo, a saia e a carga.
4. Reduza a velocidade para 6,5 m/s e depois 6 m/s. Observe a mudança de sinal da resultante vertical. Inverta o fluxo para −90° e compare o esforço sobre o exterior da calota.

| Ar subindo | Arrasto para cima | Força vertical com o peso |
| ---: | ---: | ---: |
| 6,0 m/s | 853,52 N | −29,08 N |
| 6,5 m/s | 1.001,70 N | +119,10 N |
| 7,0 m/s | 1.161,73 N | +279,13 N |

Com fluxo vertical, a força que sustenta a carga é principalmente **arrasto**. A sustentação aerodinâmica é perpendicular ao vento. A 7 m/s, a malha tem uma componente transversal residual de 0,63 N. A interpolação pela pressão dinâmica coloca o equilíbrio aproximado em 6,10 m/s. É um resultado da montagem rígida e um teste de coerência das unidades. Não é uma previsão de descida segura.

A [canópia procedural](../game/aircraft/lab_model_canopy.gd) tem 16 gomos, abertura central de 0,48 m, 16 tirantes e quatro pontos de suspensão da carga. A boca nominal tem diâmetro de 6,80 m. O disco de referência mede 36,317 m² e a projeção do conjunto, 36,219 m². Com o recorte dos gomos, a caixa externa mede aproximadamente 6,816 × 7,806 × 6,816 m em X, Y, Z. A hipótese de massa usa 83 kg a Y = −3,47 m e 7 kg a Y = +2,60 m. O centro de massa fica a Y = −2,998 m.

O tecido começa aberto e conserva a forma. A distribuição de pressão interna é uma aproximação. Inflação, porosidade variável, deformação do velame, tensão individual dos cabos, movimento da carga e um paraquedista articulado exigem outro modelo.

## Mover os comandos do planador

1. Em **Modelo**, escolha **Montar planador de ensaio**. O painel abre em **Comandos**. Selecione **Neutralizar superfícies** para iniciar uma comparação.
2. Olhe para a asa por trás. Com **Ailerons** em +100%, o bordo de fuga direito sobe 23° e o esquerdo desce 16°. Inverter o sinal troca os lados. A deflexão diferencial é intencional.
3. Volte ao neutro. Compare **Flaps** a 0°, 15° e 35° mantendo o mesmo vento. Observe a posição das duas peças internas e a variação das forças. Só depois altere o ângulo do vento.
4. Na cauda em T, o **Profundor** positivo sobe até 25° e o negativo desce até 19°. O **Leme de direção** vai até 28° para cada lado. Os percentuais representam a fração do curso disponível em cada sentido.

O [planador](../game/art/plane/planador.glb) tem 12 m de envergadura, seis articulações e 2.824 triângulos. No pacote Windows, procure `modelos/planador.glb` dentro da pasta do executável. Para experimentar mudanças, salve uma cópia com outro nome e abra-a pelo seletor. O [gerador](../tools/aircraft/planador.py) reproduz o original com `python tools/aircraft/planador.py` na raiz do projeto.

O exemplo usa 245 kg e um CG nominal a 28% da corda aerodinâmica média. O trapézio equivalente preserva a área bruta de asa de 15,596 m² e tem corda aerodinâmica média de 1,334 m. Massa, centro de massa e coeficientes são hipóteses de ensaio. A geometria tem perfis simétricos e incidência geométrica nula.

## Trazer uma malha

1. Exporte a geometria na pose desejada. Em **Modelo → Abrir GLB, OBJ ou STL…**, escolha um arquivo local ou arraste um único arquivo até a janela do túnel. A versão Windows lê a malha diretamente do disco.
2. Em OBJ e STL, ajuste **Unidade**, **Para cima** e **Frente** conforme os eixos do arquivo e escolha **Montar modelo**. Há cinco unidades disponíveis, em metros, centímetros, milímetros, polegadas e pés. O painel sugere metros, +Y e −Z para OBJ e milímetros, +Z e +Y para STL. Confira a escala na origem do desenho, pois o STL não declara a unidade.
3. O GLB abre diretamente em metros, com +Y para cima e −Z para a frente. Em qualquer formato, use **Modelo → Escala e orientação…** para corrigir a montagem. No túnel, o nariz deve apontar para −Z, o topo para +Y e a direita para +X. Um vento vindo do nariz se desloca em +Z.
4. Confira as dimensões e informe massa e centro de massa depois de cada montagem. Se a leitura ou o cálculo falhar, a última montagem válida permanece disponível.

Para conferir as unidades, use uma chapa de 2.000 × 1.000 mm no plano XZ do arquivo. Com +Z para cima e +Y para a frente, a chapa ocupa 2 × 1 m no plano XY do túnel. Sob vento frontal de 10 m/s e densidade de 1,225 kg/m³, a balança deve marcar 2 m² de projeção e 156,8 N de arrasto pela aproximação de placa.

Os leitores aceitam caminhos locais absolutos. O código também aceita `res://` e `user://` sem segmentos `..`. Caminhos relativos, URLs externas e compartilhamentos UNC são recusados. O limite geral é de 350 mil triângulos. Após a conversão, a maior dimensão do conjunto deve ficar entre 1 cm e 1 km. Peças individuais podem ser menores.

### GLB

O [leitor](../game/aircraft/lab_model_glb.gd) recebe um arquivo binário [glTF 2.0](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html) e reconstrói o contêiner em memória. Só dados validados de geometria, hierarquia, transformação e aparência básica chegam ao [importador do Godot](https://docs.godotengine.org/en/stable/classes/class_gltfdocument.html). Uma falha preserva a última montagem válida.

| Item | Suporte e limite |
| --- | --- |
| Contêiner | GLB 2.0 de até 64 MiB, cabeçalho JSON de até 4 MiB e um único buffer binário incorporado. Exporte sem Draco, Meshopt ou acessores esparsos. |
| Geometria | Exporte uma cena com triângulos independentes e posições de ponto flutuante de 32 bits. Índices opcionais sem sinal de 8, 16 ou 32 bits. Até 1,05 milhão de vértices de entrada. |
| Organização | Até 2.048 nós, 96 níveis de hierarquia, 256 superfícies por malha e 4.096 no conjunto. Repetições de uma malha também contam no orçamento de triângulos e superfícies. |
| Aparência | Normais, cor por vértice, cor de base, metalicidade e rugosidade. As faces são visíveis dos dois lados. Texturas, imagens, câmeras, animações, esqueleto, extensões e scripts ficam de fora. |

### Preparar um GLB com articulações

Cada peça móvel deve ser uma malha rígida sem filhos nem esqueleto, em pose neutra, com a origem local sobre a dobradiça. Declare o comando no campo `extras.sdv_control` do **nó** na cena ativa. O exemplo representa o aileron direito de uma asa reta. O índice de malha e a translação são ilustrativos.

```json
{
  "mesh": 2,
  "translation": [3, 0, 0.2],
  "extras": {
    "sdv_control": {
      "channel": "aileron",
      "axis": [-1, 0, 0],
      "travel_deg": [-16, 23]
    }
  }
}
```

- `channel` aceita `aileron`, `elevator`, `rudder` ou `flaps`. Vários nós podem compartilhar um canal. Os nomes, as cores e a forma das peças não ativam comandos.
- `axis` dá a direção local do eixo, com três números finitos. Use um vetor unitário. A montagem transforma e normaliza o vetor. A rotação positiva segue a regra da mão direita. Inverta o vetor para inverter o movimento. A distância do centro do conjunto à linha de rotação não pode exceder a diagonal da caixa neutra.
- `travel_deg` contém os limites negativo e positivo em graus. Use de 0,01° a 90° de curso por sentido. Para flaps, o primeiro limite é sempre zero. Cada flap respeita seu próprio batente, mesmo quando o outro lado ainda tem curso.
- O objeto `sdv_control` admite somente esses três campos. A cena articulada aceita até 16 dobradiças e **5.200 triângulos no total**, incluindo a parte fixa. Esse limite permite conservar os painéis individuais e reconstruir a pose ao mover os comandos. Em arquivos maiores, simplifique a malha externa ou retire as articulações para ensaiar uma pose estática.

A [montagem das articulações](../game/aircraft/lab_model_rig.gd) usa sempre a pose neutra como ponto de partida. A malha exibida, a balança por painéis e o guia das linhas de corrente recebem os mesmos vértices transformados. A origem, a área de referência, a massa e o CG permanecem fixos. Uma pose que ultrapasse os limites de tamanho é recusada antes de trocar a medição. Não há detecção de colisão entre comandos, elasticidade, folga mecânica ou cálculo da força no atuador.

O campo de nó `sdv_control` descreve apenas a articulação. Sem parâmetros adicionais, a balança estima a pressão nas faces expostas. Uma superfície pequena pode ficar à sombra de outra peça ou entre os raios da grade, com pouca resposta ou mudanças em degraus. A [ficha opcional de asa finita](asa-finita.md) em `asset.extras.sdv_aero` fornece os dados numéricos das superfícies sustentadoras no planador de exemplo. Os outros metadados do arquivo não são repassados ao importador.

### OBJ e STL

O [leitor de geometria](../game/aircraft/lab_model_cad.gd) aceita até 32 MiB por arquivo e linhas de texto de até 16 KiB. Exporte coordenadas finitas de valor absoluto até 10⁸ nas unidades do desenho. O leitor recalcula as normais por face e usa um único material cinza-azulado fosco de dois lados. Ele dispensa arquivos auxiliares e ignora cores e texturas.

- **[OBJ](https://www.loc.gov/preservation/digital/formats/fdd/fdd000507.shtml)** aceita até 1,05 milhão de posições `v`. Use faces `f` com 3 a 256 vértices. As referências podem ser positivas ou negativas e devem apontar para entradas já declaradas. São aceitas as formas `v`, `v/vt`, `v//vn` e `v/vt/vn`. Polígonos planos simples, inclusive côncavos, passam por [triangulação no plano de maior projeção](https://docs.godotengine.org/en/stable/classes/class_geometry2d.html#class-geometry2d-method-triangulate-polygon). Triangule previamente faces torcidas ou com contornos internos. Grupos, linhas, pontos e instruções de material não criam superfícies. O leitor não abre arquivos MTL.
- **STL** aceita texto ASCII com uma instrução por linha, inclusive vários blocos `solid`, ou [binário](https://www.loc.gov/preservation/digital/formats/fdd/fdd000505.shtml) em ordem de bytes little-endian. O binário deve ter exatamente `84 + 50 × número de triângulos` bytes, mesmo se o cabeçalho começar por `solid`. Os atributos de cor ficam de fora.

### Aberturas

Faça os furos na própria geometria. Recortar apenas a pintura ou usar transparência mantém a superfície sólida para a balança. Compare cópias intacta e perfurada com as mesmas condições. A perfuração interativa com diferença de pressão entre as chapas é [específica da asa do PT-SDV](asa-perfurada.md). Uma malha importada permite ver a diferença de área exposta e a passagem em linha reta pelas aberturas resolvidas. A vazão real através delas exige outro cálculo.

### Comparar dois painéis do pacote

1. Em **Modelo → Abrir modelo**, use `modelos/painel-integro.obj`. Escolha **Metros**, topo **+Y** e frente **−Z** e confirme **Montar modelo**.
2. Em Vento, ajuste **Fluxo vertical** a **45°**. Em **Sonda 3D**, ponha X, Y e Z em zero. Use uma extensão de 0,96 m. Marque a base com **B / L1 + Cruz** na bancada.
3. Abra `modelos/painel-perfurado.obj` na mesma orientação e unidade. A bancada pausa no instante marcado. Abra o mapa com **M / R1 + Quadrado** e use **P / touchpad** para comparar. As células verdes no centro mostram a passagem. Desloque a mira para cima para comparar a velocidade onde havia ar nas duas medições. Calcule o volume para inspecionar a passagem por diferentes camadas.
4. Para comparar a carga, feche o mapa e use **P / R1 + Cruz**. A linha sob a tabela identifica a malha de base, a velocidade e a inclinação vertical do fluxo. Em uma malha externa, o furo faz parte da geometria. Confira massa, CG, área e comprimento de referência de cada montagem antes de interpretar os coeficientes.

Na aba **Vento**, a origem horizontal informa de onde o ar vem. A seta do mostrador indica para onde ele segue, visto de cima. No fluxo vertical, valores positivos apontam para cima. O ângulo de ataque considera a projeção lateral do vento no plano do nariz à cauda. Com origem a 60° e fluxo vertical a +6°, por exemplo, o ataque chega a 11,9°. A sustentação é perpendicular ao vento e o arrasto atua ao longo dele.

O [gerador dos painéis](../tools/aircraft/paineis.py) produz duas malhas de 768 triângulos. O sólido de 2,40 × 1,20 × 0,12 m tem 0,345600 m³. O furo central de 40 cm, aproximado com 96 lados, deixa 0,330537 m³. Cada aresta deve pertencer a duas faces em sentidos opostos. O erro relativo em volume deve ser inferior a 0,0001.

A comparação usa a **caixa externa da geometria neutra**, medida em metros antes da articulação. Quando as três dimensões coincidem dentro da tolerância de `Vector3.is_equal_approx`, a bancada conserva a base espacial, o ponto da sonda e a condição marcada. Reaplica ar, gravidade, fase da rajada, comandos compatíveis e os estados dos turbojatos, mesmo após a varredura da polar. A nova geometria fornece sua própria massa, CG e referências. Mudar de formato é possível. Cabe ao autor conferir que os eixos e a origem representam a mesma posição física. A mesma caixa externa não garante isso. Com uma caixa diferente, no PT-SDV ou no paraquedas de carga, a troca de modelo dispensa a comparação espacial. A referência de forças continua disponível para a análise.

O [ensaio com dois OBJ](../game/tests/flow_compare.gd) usa 31 m/s, rajada de 4 m/s, inclinações de 46° e −6°, pressão de 91 kPa, 290,7 K, gravidade de 7,8 m/s² e corte do jato direito sete passos antes da marcação. Mesmo depois de alterar o ar e retirar os motores, a segunda montagem reproduziu vento, vazão de combustível, rotação e empuxo no instante marcado. Na seção central, 4.458 pontos permaneceram com ar, 95 passaram a ter ar e nenhum se fechou. No centro do furo, a velocidade vertical chegou a +27,62 m/s no volume projetado, sem impor a vazão do treinador. A área projetada estimada caiu de 2,284 para 2,225 m². Trocar para centímetros desfez a base espacial. O [painel offline](painel-ensaios.md) abre `tunel/diferenca-paineis.csv` para conferir o resultado.

### Pontos na superfície de uma malha externa

Com a régua de 0,96 m, os centros das amostras ficam separados por 2 cm. Duas fileiras coincidem exatamente com as faces do painel em Y = ±6 cm. A máscara oculta os centros estritamente internos. Um erro de arredondamento de até 0,42 micrômetro na interseção central fazia aparecer saliências nas duas faces planas. A verificação exige que as cinco fileiras internas permaneçam ocultas no material e que a passagem central de 19 colunas por cinco fileiras fique livre.

A [máscara da sonda e dos cortes](../game/sim/lab_model_surface.gd) admite uma folga nas extremidades de cada intervalo sólido. Vale o menor dos três limites de 0,25% do passo, 0,0025% da diagonal da malha e 1% da espessura local. Neste ensaio, a folga ficou em 0,05 mm. Um ponto 0,1 mm para dentro continua oculto. A folga só vale para a classificação dos pontos. As paredes entre células e os triângulos da balança conservam as dimensões originais.

Quando os raios opostos encontram a mesma face, a consulta verifica os dois lados da emenda, com deslocamento de até 0,1% do passo. Só o intervalo sólido comum às duas leituras pode ser ocultado. Assim uma chapa sem espessura continua sem interior. Os testes conferem as bordas nas 25 camadas e o [espaço entre peças](../game/tests/flow_slice.gd). Detalhes menores que o passo e raios tangentes ao polígono do furo continuam sensíveis à discretização. A pele do PT-SDV e as cápsulas dos turbojatos têm verificações próprias.

### Miniaturas

Ao reduzir a maior dimensão do painel de 2,40 m para 24 mm, a tolerância absoluta da interseção de segmentos com triângulos fazia o mapa tratar o interior como ar. Na versão íntegra, os 1.475 raios que deveriam atingir material atravessavam a chapa. Na perfurada, eram 1.316, excluídos os pontos tangentes à borda.

Para malhas externas com dimensão máxima inferior a 2 m, a consulta geométrica amplia as coordenadas dos triângulos e dos raios pela mesma potência de dois, até 256 vezes. A árvore é preparada uma vez por montagem. Os pontos de contato voltam a metros antes da classificação. As dimensões do modelo, a massa, os braços, as áreas e as velocidades permanecem nas unidades do ensaio.

O [teste de escala](../game/tests/flow_compare.gd) compara faces, distâncias e máscaras nos dois painéis com larguras de 12, 24 e 240 mm e de 1,9999, 2,0000, 2,0001 e 2,40 m. A 10 m/s e 1,225 kg/m³, a área projetada e a força devem acompanhar o quadrado da escala com erro relativo inferior a 0,001%. O maior erro medido ficou abaixo de 0,00023%. A verificação nas 25 camadas dos painéis de 24 mm recuperou todos os raios esperados sem bloquear o furo. Triângulos muito estreitos em relação ao tamanho do conjunto, trajetos quase paralelos às faces e detalhes menores que o espaçamento da grade ainda podem escapar à consulta.

## Escala, massa e calibração

- Confira a **escala** comparando uma dimensão conhecida com a caixa externa. Dobrar todas as dimensões quadruplica a área e, sob o mesmo vento, multiplica por oito o momento de uma força deslocada. Em uma cena fornecida por código, o terceiro argumento de `load_model` informa metros por unidade.
- A **origem** fica no centro da caixa da geometria visível após aplicar as transformações de todos os nós. Subtraia o centro da caixa original das coordenadas do centro de massa já convertidas para metros. O adaptador desconta a translação comum dos nós antes de transformar os vértices. Em modelos georreferenciados, exporte os próprios vértices perto da origem. Uma espessura já perdida no arredondamento de coordenadas grandes não pode ser recuperada. Na canópia, as coordenadas são as do gerador.
- A geometria externa não informa a **distribuição de massa**. Sem dados específicos, os 100 kg iniciais e o centro da caixa são provisórios. Informe a massa total em **Modelo → Massa** e ajuste X, Y e Z em **Modelo → Centro de massa e referências**. Para várias peças, use `CG = Σ(mᵢ rᵢ) / Σmᵢ`. Na bancada, a massa muda o peso e o centro muda os momentos. A pressão aerodinâmica a vento fixo independe desses valores.
- A montagem fixa mede momentos em N·m, sem calcular aceleração angular. O adaptador não deduz um **tensor de inércia** pela superfície externa. Para liberar o corpo em voo, serão necessárias as massas e inércias próprias das peças em kg·m², rotacionadas para os eixos locais e transferidas ao CG pelo teorema dos eixos paralelos. Veja o [procedimento do simulador](inercia.md).
- Em uma malha comum, a **área de referência** inicial é a maior face retangular da caixa local e o comprimento é a maior dimensão. Em **Modelo → Centro de massa e referências**, informe **Área de referência** e **Comprimento** de acordo com o ensaio original. Para uma asa, normalmente se usam a área alar e a corda aerodinâmica média. **Restaurar referências** recupera os valores iniciais da montagem. O [coeficiente de arrasto](https://www1.grc.nasa.gov/beginners-guide-to-aeronautics/drag-equation/) é `D / (q S)`. Medir a mesma força com áreas de referência diferentes produz coeficientes diferentes. O comprimento também entra no número de Reynolds e no coeficiente de momento.
- Compare forças e momentos a várias incidências, densidades e velocidades com **dados do corpo específico**. Mantenha as mesmas condições de Reynolds, Mach e referência de momentos. Um GLB comum não traz polares aerodinâmicas, motores ou seus pontos de aplicação. Abrir o próprio `pt_sdv.glb` como arquivo genérico também deixa de fora os sistemas e a física do PT-SDV.

## Como a balança de malha funciona

A direção unitária `u` aponta para onde o ar se move. A malha é projetada numa grade de 48 × 48 células perpendicular a `u`. Cada raio conta uma vez a primeira face atingida. A posição do impacto dá o braço `r` e a própria face dá a normal `n`, orientada para que `c = n · u ≥ 0`. A ordem dos vértices pode ser invertida. Uma placa plana funciona mesmo com uma dimensão nula.

Para uma célula de área projetada `dA`, a estimativa geral usa

```text
q   = ρ |V|² / 2
dF  = q dA [1,28 c n + 0,008 (u − c n)]
dM  = r × dF
MCG = ΣdM − CG × ΣdF
```

O coeficiente normal foi ajustado ao valor típico de placa perpendicular publicado pela [NASA Glenn](https://www1.grc.nasa.gov/beginners-guide-to-aeronautics/shape-effects-on-drag/). O termo tangencial é uma aproximação pequena e fixa. A força da malha nunca inclui o peso ou os motores. A [bancada](../game/sim/tunnel.gd) soma a propulsão e transfere o momento ao CG. Os vetores visíveis agrupam as células em até 16 setores. Cada setor guarda o binário residual para que `Σ(braço × força + binário)` reproduza o momento completo.

Na canópia sob fluxo ascendente, a pressão na parte interna se aproxima de uma distribuição uniforme sobre a boca. A contribuição interna tem peso `u.y²` e substitui gradualmente `1,28 c` por `1,10 / max(0,20, c)`. O limite evita uma singularidade em tecido quase paralelo ao ar. A escala de 1,10 vem de um ensaio de paraquedas hemisférico poroso descrito na [NACA TN 2098, p. 8](https://ntrs.nasa.gov/api/citations/19930082805/downloads/19930082805.pdf?attachment=true#page=10). A geometria e o tecido do ensaio diferem do exemplo do jogo. O conjunto simulado produz `CD ≈ 1,066` com ar subindo e `CD ≈ 0,801` com ar descendo.

O método ignora a pressão na face de sotavento, a circulação dos perfis, a camada limite, a transição, a compressibilidade e a dependência da rugosidade. Em uma esfera de 1 m ele estima `CD ≈ 0,642` pela área do disco. O [intervalo típico publicado pela NASA](https://www1.grc.nasa.gov/beginners-guide-to-aeronautics/shape-effects-on-drag/) é de 0,07 a 0,50, conforme o regime. Mesmo com erro de área abaixo de 1%, esse exemplo mostra o erro possível na força. Não use a balança genérica para dimensionar equipamentos ou prever segurança de voo.

O agrupamento espacial limita a geometria de cálculo a 5.200 painéis e preserva a malha visual original. Se todas as faces desaparecerem na primeira redução, o agrupamento é repetido com resolução maior. Modelos ainda muito densos ou sem faces úteis precisam ser simplificados antes de abrir.

Uma barra fina pode passar entre dois centros da grade sem tocar nenhum raio. Em estruturas de pequena área, em malhas simples de projeção esparsa ou quando restam menos de três amostras, a balança integra a área projetada dos triângulos. A primeira interseção ao longo do vento em cada centroide determina se o triângulo está exposto. A pressão e o cálculo de momento permanecem os mesmos. O método não recorta frações de triângulos parcialmente ocultos. Divida as faces próximas a junções largas para refinar a medida. Detalhes menores do que o espaçamento de redução ainda podem desaparecer e uma borda inclinada pode mudar de célula durante a rotação do vento.

Por exemplo, dois braços de quadricóptero em cruz com 1,20 m de comprimento e seção de 2 × 2 cm apresentam 0,0476 m² ao vento frontal. A integração estima 0,0480 m² e 3,76 N de arrasto a 10 m/s no ar de 1,225 kg/m³. A diferença de 0,0004 m² corresponde ao quadrado em comum. Esse exemplo mede a estrutura parada, sem rotores.

## Linhas de corrente e obstáculos

O [campo visual](../game/sim/flow_field.gd) aproxima o desvio e o déficit de velocidade a partir da profundidade da primeira face. Com ar ascendente na canópia, o desvio radial começa antes da boca para a corrente contornar a saia. O campo visual não resolve as equações de Navier–Stokes nem realimenta as forças.

O [guia de superfície](../game/sim/lab_model_surface.gd) confere cada segmento contra os **triângulos originais** da malha importada ou da canópia. Ele usa uma [árvore de volumes envolventes](https://docs.godotengine.org/en/stable/classes/class_trianglemesh.html) preparada na montagem. Se houver contato, tenta seguir a tangente local com uma pequena folga. Em uma quina sem saída, pode encerrar a linha. O traço tem largura na tela e pode tocar visualmente uma borda mesmo quando seu eixo passa livre. Curvas fechadas junto às bordas podem ser artefatos da integração.

No PT-SDV, o [adaptador da pele](../game/aircraft/lab_skin.gd) conserva uma árvore para o conjunto fixo e outra para cada peça móvel. A cada pose, `snapshot()` e `attach(peça, transformação)` atualizam a posição dos controles sem reconstruir a geometria. A abertura circular em XZ vale nas duas chapas da asa, até 0,24 m acima e abaixo do centro. As dobras decorativas do rasgo e outras deformações finais aplicadas pelo shader não entram no teste.

## Integração e verificações

No [adaptador](../game/aircraft/lab_model.gd), `load_geometry(path, meters_per_unit, rotation)` seleciona o leitor pela extensão GLB, OBJ ou STL. A escala deve ser positiva, finita e de até 10⁶ metros por unidade. Use uma `Basis` de rotação ortonormal, sem reflexão. A chamada por código assume escala 1 e rotação identidade nos três formatos. As sugestões de unidade e eixos do STL pertencem ao [painel de montagem](../game/ui/tunnel_mount.gd). A mesma transformação vale para visualização e medição antes da centralização. A função devolve `false` e descreve a falha em `error` quando a montagem não é possível. A função `load_glb(path)` aceita apenas GLB na convenção padrão.

O adaptador também aceita um `Node3D` já disponível no projeto. Ele copia as instâncias visíveis de malha e conserva intacta a árvore de origem. Se a geometria se mover, monte de novo para atualizar o cálculo. A classe de física aceita diretamente um `PackedVector3Array` de triângulos, em metros, por `configure`.

```gdscript
const LabModel := preload("res://aircraft/lab_model.gd")

func montar(origem: Node3D) -> void:
    var modelo := LabModel.new()
    if not modelo.load_model(origem, "Protótipo em milímetros", 0.001):
        push_warning(modelo.error)
        modelo.free()
        return
    add_child(modelo)
    modelo.solver.evaluate(Vector3.BACK * 10.0, 1.225)
    print(modelo.solver.force, modelo.solver.moment)
```

Nos GLBs articulados, consulte `controls` e `flaps_max`. Passe a `set_controls(aileron, elevator, rudder, flap_angle)` três comandos de −1 a +1 e o ângulo de flap em radianos. Se a chamada tiver sucesso, use o valor atual de `solver`. A repetição do mesmo comando mantém o objeto anterior. A função `hinges()` da montagem devolve cópias dos canais, eixos unitários, pivôs em metros e cursos em radianos.

Quando existe uma parte fixa, a grade de projeção cobre o espaço percorrido pelos vértices durante o giro, inclusive extremos entre os batentes. Isso impede que uma mudança de profundor desloque a amostragem da fuselagem inteira. A superfície consultada pelas sondas continua na pose medida.

`probe_copy()` devolve uma balança independente em repouso, pronta para uma série de ângulos com a geometria já reduzida. `flow_copy()` congela somente os dados necessários a `flow_offset(ponto)`, que retorna um incremento de velocidade em m/s. As duas cópias permitem executar o trabalho em outra tarefa sem modificar a medição ao vivo.

Na raiz do projeto, execute os testes da [balança e do fluxo](../game/tests/lab_model_test.gd), da [montagem OBJ e STL](../game/tests/lab_model_cad.gd) e das [articulações](../game/tests/lab_controls.gd) com o editor portátil.

```powershell
& .\.engine\Godot_v4.8-stable_win64_console.exe --headless --path game --script res://tests/lab_model_test.gd -- --test
& .\.engine\Godot_v4.8-stable_win64_console.exe --headless --path game --script res://tests/lab_model_cad.gd -- --test
& .\.engine\Godot_v4.8-stable_win64_console.exe --headless --path game --script res://tests/lab_controls.gd -- --test
```

| Hipótese | Caso repetível | Medida de sucesso |
| --- | --- | --- |
| A projeção obedece à pressão dinâmica e conserva o momento | Placa de 2 × 1 m, 10 m/s e 1,225 kg/m³. Duplicar a velocidade, reduzir a densidade à metade e deslocar 0,75 m em X | 156,8 N no primeiro caso, fatores 4 e 0,5 nas variações individuais, −117,6 N·m no eixo Y após deslocamento |
| Oclusão e aberturas alteram a área efetiva | 64 placas sobrepostas nos dois sentidos, placa de 2 × 2 m com abertura de 0,5 × 0,5 m | Só a primeira placa recebe carga. Restam 3,75 m² na placa vazada e a linha central passa livre |
| A redução mantém dimensões úteis | Esfera com 16.384 faces e quatro GLBs do projeto | Até 5.200 painéis por corpo. Área da esfera dentro de 0,04 m² de π/4. Soma das forças e momentos reproduz o total |
| Uma estrutura fina deve produzir reação mesmo entre centros da grade | Moldura de 1 m com barras de 10 mm, 8 e 6.400 triângulos. Duas derivas. Braços de quadricóptero de 0° a 90° em passos de 1° | Erro de área inferior a 2% nesses casos, força positiva ao longo do vento e variação de força na cruz inferior a 6% por passo |
| Mudar a posição do nó preserva a escala local | Placa GLB de 2 m por 15 mm transladada 500 km | Área de 0,03 m² com erro abaixo de 0,000001 m² |
| Formato, orientação e unidade preservam a resposta da chapa | OBJ, STL ASCII e binário em metros e milímetros, dois eixos de incidência, polígono côncavo e arquivos inválidos | Chapa de 2 m² com 156,8 N ± 0,002 N. Recorte em U com 7 m² e vão livre. Falhas preservam a montagem anterior |
| Uma rotação altera a geometria medida, sem mudar a origem | Chapa de 2 m² a 30° em torno de X, com nova escala e orientação. Planador em doze combinações de comandos | Área frontal de 1 m² na escala original. Força e momento com erro menor que 0,001 N e 0,001 N·m. Vértices iguais no desenho e no cálculo. Contato na mesma face com tolerância de 0,1 mm |
| Fixar a grade evita inversões provocadas pela mudança da caixa | Profundor de +40% a +100% em passos de 10% sob vento frontal a 30 m/s. Duas chapas com giro de −85° a +85° | Momento de arfagem crescente nessa sequência. A caixa de projeção inclui o extremo intermediário a 45°. Os eixos e o desvio são preservados nas cópias depois da troca de modelo |
| A calibração da calota distingue os sentidos do vento | Fluxo ascendente e descendente a 7 m/s | Coeficiente ascendente dentro de 0,07 de 1,10, força transversal abaixo de 1% e arrasto descendente menor |
| Falhas de leitura e tarefas independentes preservam a última montagem | Índices inválidos, atributos não finitos, arquivos truncados, ciclos, referências externas e séries de ângulos em cópias | Falha controlada, medição original intacta e reprodução das forças na cópia |
| Descartar intervalos encobertos evita trabalho em malhas sobrepostas | Pilhas de 16, 64 e 256 placas, 8 ângulos em cada um de três eixos | Menor tempo mediano para mudar o vento, sem alterar área, força ou momento. Veja os [ensaios de desempenho](otimizacao-tunel.md) |
| A trajetória pode contornar uma geometria mais detalhada do que a da balança | Quatro GLBs, canópia, placa plana, chapa de 2 cm e caixa. Fluxo frontal, lateral, ascendente, descendente e oblíquo. Duas densidades e 120 trajetórias extras na altura do tecido | Nenhum segmento atravessa um triângulo da malha original |
| O desvio acompanha o movimento dos comandos e preserva a passagem pelo furo | Seis condições do PT-SDV e sete variações com deflexões extremas e diâmetros de 3 a 50 cm | Nenhuma passagem fora do recorte. Cada trajetória do jato deve atravessar as duas chapas |

Os testes constroem GLBs planos temporários com cor intercalada e índices de 8, 16 e 32 bits em `.cache/ciclo03/modelos`, além de arquivos OBJ e STL em `.cache/ciclo03/modelos-qa`. A execução padrão no Godot 4.8 passou em 929 verificações da balança e do fluxo e em 139 da montagem OBJ e STL. O [teste das linhas](../game/tests/lab_model_flow.gd) encontrou zero interseções em 291.221 segmentos de 4.840 trajetórias. As imagens de conferência do tecido e das ferragens foram examinadas de cima, de baixo, de lado e em detalhe.

Acrescente `--flow-sweep` depois de `--test` no primeiro comando para incluir 57 orientações extras da canópia e a pele do treinador importado. A rodada ampliada passou em 1.191 verificações. As 11.566 linhas de modelos genéricos e as 1.826 do PT-SDV somaram 804.164 segmentos sem contato indevido. As 84 trajetórias iniciadas na abertura atravessaram ambas as chapas. O teste verifica geometria e consistência numérica. A velocidade e a distribuição física das linhas continuam aproximadas.

Uma verificação separada executou o leitor e a balança em um PCK mínimo com o template Windows release do Godot 4.8, em modo sem janela. A bancada abriu 73 GLBs sintéticos locais, incluindo um nome com acentos e extensão em maiúsculas, escalas em centímetros e milímetros convertidas nos nós, cópias e estruturas finas. O maior erro relativo de área frontal com projeção conhecida e não nula foi de 1,70% nessa seleção. Oito casos fora dos limites foram recusados. A verificação cobre a leitura do disco e o cálculo. O seletor de arquivos nativo e a renderização não fizeram parte dessa rodada.

Outra execução no PCK mínimo verificou a montagem de arquivos em cinco unidades e três orientações, incluindo recorte côncavo, leitura de GLB pelo mesmo adaptador e grades de 20 mil e 80 mil triângulos em OBJ, STL ASCII e STL binário. Das 84 tentativas, 72 montagens foram aceitas e 12 recusadas conforme esperado, sem divergências.

As 190 verificações das articulações passaram no projeto e em um PCK mínimo Windows com o planador carregado de `modelos/planador.glb`. A bancada conferiu poses, sinais dos momentos, rejeição de dados inválidos e repetição das medições depois de voltar ao neutro. Uma comparação de grades mede sensibilidade numérica. A validação física de cada aeronave exige medições independentes.

O código, a canópia, as cores, a carga, o [planador](../tools/aircraft/planador.py) e as malhas sintéticas de ensaio foram criados para Serra do Vento sob [GPL-3.0-only](../LICENSE). Os demais GLBs usados são o [visitante](../tools/aircraft/static_light.py), o [piloto e o PT-SDV](aeronave.md) e as [peças de ruptura](avarias.md). Nenhum modelo externo é necessário para reproduzir o ensaio.
