# Campo de velocidades no ParaView

No [teste de vento](tunel.md), posicione a sonda e abra o **Mapa 2D** com **M** ou **R1 + Quadrado**. Use **Abertura** para o ar que atravessa a asa perfurada. Com um turbojato instalado, escolha **Admissão 1** para a entrada de ar ou **Jato 1** para a saída de gás.

1. No mapa, escolha **Volume 3D** com **B** ou **L3** e aguarde a projeção. A seção central é a camada 13 de 25.
2. Use **Q** e **E** ou **L2** e **R2** para escolher a camada do CSV. Se estiver vendo a cena espacial, volte ao mapa com **Z** ou **Create**.
3. Com a indicação **Volume 3D** no cabeçalho, selecione **Exportar CSV + VTI** com **Enter** ou **Cruz**. Aguarde a confirmação. Abra a pasta de ensaios e procure o par de arquivos da mesma medição.

O CSV contém a seção visível. O VTI contém as 25 camadas, mesmo quando o CSV é de uma camada na extremidade. Ambos correspondem à mesma medição congelada. Ao exibir **Campo inicial** ou um corte sem projeção, o botão grava somente o CSV. A geração do VTI ocorre em segundo plano apenas quando solicitada.

## Explorar o volume

Abra o arquivo `.vti` em **File → Open** e clique em **Apply**. O [guia de leitura do ParaView](https://docs.paraview.org/en/latest/UsersGuide/dataIngestion.html) explica a escolha do leitor. Se houver mais de uma opção, selecione o leitor de **VTK XML ImageData**.

| Para observar | Procedimento |
|---|---|
| A seção do mapa | Use **Slice**. Escolha como normal o eixo de profundidade da tabela abaixo. Ajuste essa coordenada de origem com o valor da seção no CSV. Pinte por `rapidez_ms` ou `q_local_pa`. |
| O ar externo | Aplique **Threshold** à máscara `ar`, com os limites inferior e superior iguais a 1 e **All Scalars** ligado. Assim são mantidos apenas os elementos cujos vértices estão no ar. |
| O gás de escape | Filtre por `ar` e pinte por `rho_local_kg_m3`. Compare o núcleo do jato com a densidade ambiente em `FieldData`. |
| O desvio do vento | Sobre o resultado filtrado, use **Stream Tracer** com `velocidade_ms`. Coloque uma linha de sementes dentro do volume na entrada do ar. Com vento frontal, comece perto do menor Z. |
| O efeito da projeção | Repita o procedimento a partir do VTI usando `ar_inicial` e `velocidade_inicial_ms`, com as mesmas sementes. Para comparar cores, mantenha a mesma escala. |

O [guia de filtros do ParaView](https://docs.paraview.org/en/latest/UsersGuide/filteringData.html) descreve como **Threshold** trata dados nos pontos e como **Stream Tracer** integra as linhas. Perto de uma parede, o filtro com todos os vértices válidos exclui também os elementos que tocam a região sem ar. Isso pode estreitar uma abertura pequena na imagem.

## Coordenadas e grandezas

As coordenadas estão em metros nos eixos da aeronave. X cresce para a direita do piloto, Y para cima e Z para a cauda. A orientação da câmera não afeta o arquivo. Se `h` é o passo do mapa, a distância `d` entre camadas normalmente vale `2h`. A [grade adaptada à abertura](volume.md) pode usar `h` na profundidade nas vistas de perfil e frontal. Junto às sondas de admissão e escape do turbojato, o passo vale `h` nos três eixos. Sempre consulte `Spacing` no VTI ou `dx_m`, `dy_m`, `dz_m` no CSV.

| Mapa | Dimensões em X × Y × Z | Passos em X, Y, Z | Profundidade | Sentido das linhas do mapa, de cima para baixo |
|---|---:|---|---|---|
| Perfil ZY | 25 × 49 × 97 | d, h, h | X | −Y |
| Frontal XY | 97 × 49 × 25 | h, h, d | Z | −Y |
| Planta XZ | 97 × 25 × 49 | h, d, h | Y | +Z |

O [formato XML do VTK](https://docs.vtk.org/en/latest/vtk_file_formats/vtkxml_file_format.html) descreve a grade por origem, espaçamento e extensão. O arquivo usa uma peça com **118.825 pontos**. Cada ponto fica no centro de uma célula física do cálculo. `Origin` é o centro da primeira célula, onde todos os índices valem zero. As coordenadas de um ponto são `Origin + (i·dx, j·dy, k·dz)`. Nos vetores lineares de dados, X varia primeiro, depois Y e Z. A camada externa auxiliar do resolvedor fica de fora.

| Campo | Conteúdo | Unidade |
|---|---|---|
| `velocidade_ms` | Vetor ativo de três componentes XYZ após a projeção | m/s |
| `velocidade_inicial_ms` | Vetor XYZ do campo anterior à projeção | m/s |
| `rapidez_ms` | Escalar ativo, módulo da velocidade projetada | m/s |
| `q_local_pa` | Pressão dinâmica local `ρ · ‖v‖² / 2` após a projeção | Pa |
| `ar` | 1 onde há amostra válida de ar externo após a projeção e 0 nos pontos sólidos ou isolados | binário |
| `ar_inicial` | Validade dos vetores iniciais, inclusive da seção original antes da exclusão de cavidades | binário |
| `rho_local_kg_m3` | Densidade local estimada do gás nos pontos válidos, presente com turbojato | kg/m³ |
| `rho_kg_m3` | Densidade ambiente de referência, um único valor em `FieldData` | kg/m³ |

Os seis campos originais e a densidade local opcional ficam em `PointData`. As velocidades e os escalares locais usam `Float32`. As máscaras usam `UInt8`. A densidade ambiente usa `Float64`. Nos pontos inválidos, os valores do campo correspondente são preenchidos com zero. Consulte a máscara para distinguir esses pontos de ar parado. Os blocos binários estão codificados em Base64 e precedidos pelo comprimento em bytes como `UInt32`, em ordem little-endian.

Nos CSV da sonda e do corte, `rho_local_kg_m3` aparece no fim da linha quando há turbojato instalado, mesmo com o motor desligado. Assim, as colunas anteriores mantêm suas posições. A referência ambiente fica em `rho` na sonda e em `rho_kg_m3` no corte. Use a referência no cálculo de `q_local_pa` apenas quando a coluna local estiver ausente. Quando `visivel=0`, a velocidade, a pressão dinâmica e a densidade local da amostra ficam em branco. As condições gerais da bancada continuam preenchidas.

### Interpretação

O volume representa um instante congelado. Sem turbojato, a densidade ambiente é uniforme. Com turbojato, o campo inicial estima a densidade do gás na mistura entre o escape e o ar externo. A projeção usa essa densidade prescrita. Ela não resolve a evolução da temperatura, combustão ou ondas de choque. Para avaliar a tração, consulte o [modelo do propulsor](motores.md).

As componentes de velocidade do CSV e do VTI continuam em **m/s**. O resolvedor converte o fluxo corrigido de cada face em velocidade pela densidade da face e calcula a média das componentes nas faces opostas. O VTI guarda os valores nos centros. O saldo e a vazão imposta à abertura são calculados antes dessa média. Reintegrar as velocidades nos centros pode dar valores diferentes das integrais nas faces.

Com turbojato, `saldo_m3s` expressa o desequilíbrio de massa do volume dividido pela densidade ambiente. Multiplique por `rho_kg_m3` para obter o resíduo em kg/s. Esse volume equivalente em m³/s difere da vazão volumétrica local do gás quente. A coluna `vazao_imposta_m3s` identifica a condição de contorno da abertura na asa e fica vazia na ausência dessa condição.

Um saldo pequeno pode coexistir com uma abertura mal representada pela grade. Em **Decolagem** com o turbojato único, o perfil ZY a 8 cm da saída e com régua de 4 m representou o bocal por uma única face. A vazão dessa face foi de 1,640 kg/s para 1,889 kg/s calculados no motor. Com a sonda **Jato 1** na posição e extensão originais, o disco ocupou 37 faces e recebeu os 1,889 kg/s. A sonda **Admissão 1** resolveu a entrada em 325 faces com 1,857 kg/s de ar. A diferença entre entrada e saída corresponde aos 0,03257 kg/s de combustível. Em caso de dúvida, volte à sonda da abertura e repita com passo menor.

Uma chapa fina pode bloquear uma face entre dois centros de ar válidos. A máscara de pontos tem resolução limitada e não descreve essa face. As linhas traçadas por um programa externo podem atravessar uma chapa dessas. A pressão dinâmica também não fornece a pressão estática sobre a pele nem a força na asa. Para estudar a sustentação, use a balança e [Carga nas asas](conforto.md#comparar-as-semiasas).

## Verificação

A hipótese do [exportador](../game/play/volume_export.gd) é que reordenar os pontos das seções para XYZ preserva posições, máscaras e vetores em todos os planos, sem recalcular o fluxo. O [teste determinístico](../game/tests/volume_export.gd) usa um campo conhecido que distingue os eixos, um obstáculo, uma cavidade e uma amostra de ar parado. Na raiz do projeto, execute em PowerShell.

```powershell
& .engine/Godot_v4.8-stable_win64_console.exe --headless --path game --script res://tests/volume_export.gd -- --test
& .engine/Godot_v4.8-stable_win64_console.exe --headless --path game --script res://tests/flow_csv.gd -- --test --volume
```

O primeiro teste percorre os 356.475 pontos das três orientações e mais 118.825 pontos com densidade variável. Exige igualdade dos vetores e das máscaras sintéticas, confere o módulo e a pressão dinâmica, verifica os tamanhos dos blocos e testa repetição de nome e entradas inválidas. O arquivo temporário recebe a extensão final depois do fechamento. Se um volume de mesmo nome já existir, o exportador procura um sufixo disponível. O [segundo teste](../game/tests/flow_csv.gd) confere as colunas ao trocar o turbojato por hélice. A opção `--volume` inclui o campo projetado.

### Verificação externa opcional

O [verificador em Python](../tools/check_volume_vtk.py) executa o [gerador dos ensaios](../tools/volume_vtk_cases.gd) sem renderização e reabre os arquivos com o leitor do VTK. Com o projeto já importado, o editor portátil em `.engine` e Python disponível, rode na raiz do repositório. O ambiente virtual é opcional e mantém as dependências fora da instalação do jogo.

```powershell
python -m venv .cache/vtk-env
& .cache/vtk-env/Scripts/python.exe -m pip install numpy vtk==9.7.3
& .cache/vtk-env/Scripts/python.exe tools/check_volume_vtk.py
```

Use `--godot` seguido do caminho de outro executável compatível para mudar o editor. Para repetir somente a leitura, use `--ler` seguido da pasta de resultados indicada pelo verificador. Cada execução nova recebe uma pasta em `.cache`. Os arquivos auxiliares `.raw` guardam quatro valores `Float32` por ponto em ordem XYZ, com as três componentes da velocidade da grade e a densidade, ou zeros nos pontos sem amostra.

No cenário **Decolagem**, o teste combina perfil, frente e planta com a sonda da hélice, a saída do turbojato único e a saída do segundo motor do conjunto duplo. Nos nove pares, as velocidades projetadas e as densidades de **1.069.425 pontos** coincidiram com a referência da grade em precisão simples. As 42.777 linhas das seções coincidiram com as máscaras do VTI e a diferença máxima de pressão dinâmica entre arquivos ficou abaixo de 0,004 Pa. No centro da sonda de saída, a densidade local era 0,4100 kg/m³ e a ambiente 1,1392 kg/m³. Usar a ambiente para o gás quente superestimaria a pressão dinâmica nesse ponto.

Os arquivos sintéticos sem turbojato permaneceram idênticos byte a byte. No ensaio frontal, a densidade local aumentou o tamanho de 5.387.959 para 6.021.804 bytes. Em 12 pares de gravações da grade frontal uniforme, com ordem alternada e dois pares de aquecimento fora da conta, a mediana de coleta e escrita passou de 114,81 para 110,78 ms. Os tempos variaram durante o ensaio e não demonstram ganho de desempenho.

### Ensaios com a asa perfurada

Em uma verificação externa, o [leitor vtkXMLImageDataReader](https://vtk.org/doc/nightly/html/classvtkXMLImageDataReader.html) do VTK 9.7.3 abriu os três volumes de um PT-SDV com asa perfurada. Foram comparadas 8.415 amostras em 15 camadas. O maior desvio de posição foi inferior a 0,00000041 m e o desvio de velocidade em relação aos valores de referência gravados em texto foi inferior a 0,000001 m/s. Todos os pontos foram conferidos quanto à consistência do módulo, da pressão dinâmica e das máscaras.

Para o menor furo, de 30 mm, foram conferidos mais três pares CSV e VTI. Nos 14.259 pontos das três seções centrais, as máscaras coincidiram. A diferença máxima de posição foi inferior a 0,00000044 m. As velocidades iniciais e projetadas se mantiveram a menos de 0,000001 m/s dos valores do CSV. Isso inclui o passo adaptado nas duas vistas verticais.

Também foram aplicados os filtros de limite e de linhas de corrente do VTK às três orientações, com os campos inicial e projetado. Nas seis combinações, uma linha de 25 sementes paralela a Y, perto do menor Z, gerou de 20 a 25 linhas válidas. A contagem depende dos pontos que ficam no domínio de ar depois do filtro. O ensaio verificou os dados e os filtros em Python. A janela gráfica do ParaView não fez parte do teste.

Cada arquivo desse ensaio ocupou 5.387.959 bytes. A gravação isolada de um VTI levou de 82 a 117 ms na máquina de teste, sem incluir o cálculo do volume nem a escrita do CSV. A leitura externa foi feita com o VTK em Python. O jogo gera o arquivo diretamente em GDScript e dispensa a instalação dessas ferramentas.
