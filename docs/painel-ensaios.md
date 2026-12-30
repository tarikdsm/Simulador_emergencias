# Investigar um ensaio no navegador

Abra o arquivo **SerraDoVento-Ensaios.html** ou extraia **SerraDoVento-Ensaios.zip** e abra **Ensaios.html**. Os exemplos já estão na página. O painel funciona offline. Nenhum arquivo pessoal é enviado ou gravado pelo leitor. Ao fechar a página, os dados abertos em memória são descartados.

## Em que ponto o piloto desmaiou?

Em **Voos → Fumaça na cabine → Cabine**, escolha **Doses acumuladas** e clique em **Desmaio**. O sensor indica pressão parcial de O₂ de cerca de 17,6 kPa. No modelo do jogo a exposição à fumaça atingiu o limiar antes da privação de oxigênio. Volte uma amostra com ← para conferir o estado anterior. Em **Motor**, compare o vazamento com o início da chama. Em **Piloto → Dose térmica**, mude a região para o pé esquerdo e vá a **Queimaduras**.

![Fumaça, oxigênio e frio na cabine](imagens/ensaios-piloto.png)

Em **Impactos sucessivos**, selecione **Trauma por impacto** e a janela de 0,5 s. Em **Primeira lesão**, o pescoço apresenta o maior índice do passo. Clique em **Pico e desmaio** e avance uma amostra com →. O tórax passa a dominar por uma janela de 25 ms. Em **Recuperou os sentidos**, o pulso já caiu e o máximo anterior continua marcado. A perda de consciência durou 15,017 s. Veja [como o jogo calcula o pulso](pulso.md).

![Pulso de trauma e região dominante no acidente](imagens/ensaios-pulso.png)

**Tórax em 25 ms** compara a carga instantânea filtrada com o maior valor médio de três passos consecutivos até a mira. **Força no pescoço** e **Momento no pescoço** mostram o esforço associado à cabeça. Os índices de trauma e de exposição são regras do [personagem simulado](piloto.md). Não têm finalidade clínica.

## Para onde foi a velocidade horizontal?

Escolha **Mergulho quase vertical**. A marca A está aos sete segundos e o cursor na menor velocidade horizontal. Compare a rapidez e a inclinação da trajetória, depois abra **Forças**. As parcelas representam mudanças da velocidade horizontal em m/s. Elas resultam das forças e dos impulsos somados no intervalo. **Detalhar outros efeitos** inclui choques, mudanças do ponto de medida e separações. **Marcar aqui** muda o começo da comparação. A conta sempre segue do instante mais antigo ao mais recente. Veja [o cálculo e seus limites](manobras.md).

- Clique ou arraste no gráfico. ← e → percorrem um passo de 1/120 s. Com Shift, percorrem um segundo. Home e End levam ao primeiro e ao último instante.
- Na lista de ocorrências, escolha um evento para centralizar o gráfico. Ao lado, as setas mudam de ocorrência. As marcas no alto do gráfico correspondem aos registros do trecho.
- Escolha a duração da janela no controle inferior. Os dados conservam a frequência de 120 Hz mesmo com a visão completa.

## Onde o vento mudou?

Em **Túnel de vento**, escolha **Hélice em molinete → Vertical → Atual − base**. A base é a hélice com potência. Use o mesmo ponto do disco para alternar o campo **Inicial** e o **Projetado**. Para mudar o sentido da comparação nos exemplos, selecione **Hélice com potência**. Em **Asa · Furo de 50 cm**, a base é a asa íntegra.

![Comparação do fluxo na hélice](imagens/ensaios-helice.png)

A mira aceita clique, arraste e setas. Q e E trocam a camada do volume. Shift avança cinco posições. A troca de plano conserva a posição física. O painel pode girar uma seção alta para aproveitar a largura disponível. Os eixos mostram o sentido depois da rotação. **Mínimo no corte** e **Máximo no corte** ignoram pontos obstruídos.

- Na leitura absoluta, as setas mostram a direção no plano. A rapidez e a pressão dinâmica incluem a componente perpendicular. A escala de cores considera todo o volume.
- Na comparação, as setas indicam a mudança do vetor no plano. **Velocidade** calcula a diferença entre os módulos. **Vertical** calcula a diferença de Y e **Pressão dinâmica** leva em conta a densidade de cada condição. A escala usa as duas soluções da camada visível.
- Verde significa ar apenas no ensaio atual. Roxo significa ar apenas na base. A página deixa a variação em branco quando não há duas medidas de ar. Os detalhes do método estão no [guia do volume](volume.md).

## O que muda na balança?

Em **Balança**, escolha o ensaio e a grandeza no canto superior direito do gráfico. **Mínimo** e **Máximo** levam aos extremos das curvas visíveis no ensaio inteiro. A mira percorre um passo de simulação, um ângulo ou uma posição da sonda, conforme o arquivo.

- **Asa íntegra e perfurada** abre a 6° e 42 m/s. Use **Atual − base**. Na montagem atual, o furo de 50 cm reduz a sustentação em 204,6 N. Em **Momentos**, a variação de rolagem é −810,7 N·m. Compare estações da raiz à ponta em **Asas**.
- **Flaps na decolagem** e **Flaps no pouso** comparam a configuração selecionada com a de flaps recolhidos, mantendo o vento em cada par. A diferença de sustentação no ponto inicial é +1.755,2 N na decolagem e +4.802,7 N no pouso. **Antes da varredura** guarda o ponto original do ensaio. **Ir à melhor razão L/D** procura o maior quociente de sustentação por arrasto da curva atual.
- **Corte do jato direito** abre no maior momento de guinada em módulo. Clique em **Ver momento de guinada** para conservar o instante enquanto muda a grandeza. A 3,317 s, o empuxo esquerdo é 916,47 N e o direito, −6,14 N. O jato direito em desaceleração produz arrasto. O momento é +1.799,1 N·m, com o nariz para a direita.
- **Vazamento no cofre** começa com o motor quente. Após a ruptura a 1,000 s a chama aparece a 1,317 s. A última queima termina a 3,617 s e o indicador zera a 5,250 s. **Corte após 10 s de voo** copia [o motor de Fumaça na cabine](condicoes-tunel.md) com a chama já presente. O relógio da bancada começa em zero. Use **Fim da queima** (0,283 s, primeiro passo sem queima) e **Fim da dissipação** (1,908 s) para conferir por que o dano ao motor para de crescer antes de o indicador zerar. **Chama ativa** mostra a intensidade nominal limitada pelo ar e pela ignição. A massa efetivamente queimada pode ser menor no último passo.
- **Perfil pelo furo** mostra as medidas da sonda ao longo de uma reta. No ponto central a rapidez é 20,66 m/s. O gráfico interrompe a curva nas 30 posições encobertas pela superfície da asa. As 19 posições restantes medem o ar.

![Assimetria de empuxo e momento no corte de um turbojato](imagens/ensaios-jatos.png)

## Abrir os próprios dados

As exportações do jogo ficam em `%APPDATA%\Godot\app_userdata\Serra do Vento\ensaios`. Use **Abrir arquivo**. O limite é de dois arquivos por leitura, até 80 MiB por arquivo. Outro arquivo do mesmo modo substitui a cópia anterior em memória.

| Origem no jogo | O que o painel aceita |
| --- | --- |
| Rever voo → Dados do voo → Forças | CSV de 74 colunas. Selecione um intervalo e use X no teclado ou L2 + Quadrado para calcular. Repita o comando para salvar |
| Pausa → Piloto | CSV de 61 colunas, com o passo, tempo, 54 canais, estado, causa e três campos do pulso. O CSV anterior de 58 colunas permite consultar o máximo de trauma. Use X ou Quadrado para salvar |
| Os dois CSV do mesmo voo | Seleção simultânea dos arquivos. A página alinha o trecho comum pelo passo. O número do passo por si só não identifica a partida |
| Análise da bancada | CSV da polar com 145 colunas. Os pontos da configuração inicial ficam separados da varredura em equilíbrio. Se houver duas curvas no mesmo eixo, é possível ver a diferença |
| Série da bancada | CSV com 147 colunas e até 14.401 instantes. Inclui as ordens de corte, o estado de cada motor e o tempo relativo de 1/120 s por passo |
| Sonda 3D | CSV do perfil em 49 posições, com 154 colunas. As leituras de ar ficam vazias na parede |
| Mapa 2D | CSV de corte de 97 × 49 pontos. O exportador do mapa usa Enter ou Cruz |
| Volume 3D selecionado no mapa | VTI da grade de 118.825 pontos e CSV da camada ativa. O VTI oferece três orientações e contém o campo antes e depois da projeção |
| Atual − base | Um CSV de diferenças com 35 colunas, dois cortes CSV ou dois VTI na mesma posição, extensão e etapa de cálculo. Os dois arquivos aparecem no topo na ordem da subtração. Use **Inverter comparação** para trocá-los |

O leitor usa os formatos da alfa 0.3. Abra uma polar, série ou perfil por vez. Versões anteriores dos três formatos permitem ler os canais comuns. Para inspecionar o volume completo, veja [leitura no ParaView](volume-vtk.md). Os gráficos do navegador usam valores de precisão simples. Refaça contas de maior precisão nos CSV originais. Os números usam ponto decimal e vírgula entre campos.

## Reproduzir e conferir

Depois de importar o projeto, execute `python tools/ensaios.py` na raiz. O [gerador](../tools/ensaios.py) usa a biblioteca padrão do Python e o editor portátil para reproduzir quatro voos, calcular sete volumes, exportar cinco comparações e produzir sete ensaios de bancada. A opção `--conferir` executa a validação sem atualizar o pacote. Para reconstruir apenas a apresentação, use `--ler` com a pasta de resultados impressa no início. A pasta precisa conter os quatro registros de execução e todos os arquivos de dados.

A hipótese é que a interface permita investigar o mesmo evento visto no jogo, sem deslocar amostras, preencher sólidos ou inventar forças antes da primeira amostra. A validação cruza os tempos dos dois arquivos, recompõe a variação horizontal e o balanço de cada eixo, verifica os campos binários e compara as 4.753 posições centrais de cada VTI com o corte CSV. O maior pulso até cada instante precisa reproduzir o máximo de trauma nos quatro voos completos. O balanço deve fechar em cada eixo com erro inferior a 0,00002 m/s por passo. Em uma comparação, só há diferença onde há ar nas duas medidas. O ZIP inclui os originais, os dois modelos OBJ, licença e somas SHA-256. O gerador relê cada entrada após compactar.

As leituras da balança são conferidas pela pressão dinâmica, pelos coeficientes de sustentação, pelo balanço vertical e pela decomposição do empuxo. A varredura usa os ângulos e a sequência de linhas gravados na aplicação. Os testes no navegador percorreram 1.132 seleções dos extremos dos canais de bancada em duas larguras. As 35 aberturas de arquivos locais incluíram quatro gravações de piloto de 58 colunas e cinco combinações incompatíveis, todas recusadas com mensagem. Os testes também cobrem seleção de eventos, leitura local, inversão dos arquivos, arquivos incompatíveis e telas de 320 a 1.520 pixels. As quatro demonstrações usam comandos sintéticos. Os dados mostram o comportamento do simulador, sem medições reais de ocupantes ou aeronaves.
