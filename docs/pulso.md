# Pulso de impacto do piloto

Na **caixa-preta**, abra os dados do piloto com **P** ou **R2**. A linha **Pulso** mostra qual região mais contribui para a regra de impacto **na amostra atual**, o valor do índice e a duração da janela usada. O sensor escolhido no gráfico pode ser outro.

Em **Voos salvos → Impactos sucessivos**, avance ou recue uma amostra por vez com **Shift + ← / →** ou **L2 + ← / →**. Veja como o pulso muda logo após o choque. A última ocorrência, mostrada abaixo das leituras, mantém a causa do evento registrado.

| Passo | Instante | Região dominante | Índice atual | Janela | O que observar |
| ---: | ---: | --- | ---: | ---: | --- |
| 11.765 | 98,042 s | Pescoço | 0,4467 | 8,33 ms | Primeira lesão |
| 11.768 | 98,067 s | Cabeça | 0,1607 | 33,33 ms | O índice já voltou a ficar abaixo de 0,18 |
| 11.770 | 98,083 s | Pescoço | 1,6754 | 8,33 ms | Perda de consciência |
| 11.771 | 98,092 s | Tórax | 1,2013 | 25,00 ms | A média do tórax passa a dominar |
| 11.772 | 98,100 s | Tórax | 1,5078 | 25,00 ms | Última amostra com índice de pelo menos 1 |
| 13.572 | 113,100 s | Tórax | 0,0003 | 25,00 ms | Recuperação da consciência, ainda ferido |

O maior valor histórico permanece em 1,6754. A espera de 15 s depois do último pulso de pelo menos 1 explica a duração do desmaio de 15,02 s. Em **Fumaça na cabine**, por sua vez, o piloto perde a consciência pela fumaça e o índice de impacto fica sempre abaixo de 0,001. Um pulso pequeno pode acompanhar uma situação grave por outra causa.

## Qual leitura determina o resultado

A [simulação do ocupante](../game/sim/occupant.gd) mede aceleração específica em seis pontos. Os valores em g já passaram pelo filtro de resposta de cada região. A [descrição do piloto](piloto.md) detalha a posição dos sensores, a duração e as outras exposições. A 120 Hz, uma amostra representa 8,333… ms.

| Região | Critério do jogo na amostra atual |
| --- | --- |
| Cabeça | Maior valor de `duração em segundos × média dos módulos em g elevada a 2,5 / 1000` entre as janelas de um a quatro passos que terminam agora |
| Pescoço | Quadrado do módulo em g dividido por 85² |
| Tórax | Quadrado da média dos três módulos mais recentes em g dividido por 60² |
| Pelve | Quadrado do módulo em g dividido por 120² |

O maior índice vence. Em caso de igualdade vale a primeira região na ordem da tabela e a janela mais curta no caso da cabeça. Os pés entram no gráfico e na avaliação térmica. A regra de impacto não usa um limiar próprio para eles.

No passo 11.770, a pelve marcou 144,66 g e o pescoço 110,02 g. Os índices foram 1,4531 e 1,6754, respectivamente. A escala de cada região explica por que o maior pico em g nem sempre determina o pulso. A linha **Pescoço · força**, em newtons, estima o esforço para sustentar a cabeça de referência. O cálculo da regra de impacto usa a aceleração do sensor do pescoço.

O índice é adimensional. A partir de 0,18 há lesão, de 1 há perda de consciência e de 3,4 há desfecho fatal no jogo. O painel destaca o primeiro limiar em dourado e o segundo em vermelho. A comparação usa os valores antes do arredondamento. As leituras mecânicas podem continuar depois de um desfecho fatal sem alterar a causa registrada. As regras são fictícias e não permitem estimar prognóstico médico nem certificar sistemas de retenção.

## Exportar e conferir

Na revisão, pressione **Enter** ou **L2 + Cruz** para abrir o relatório do piloto. Use **X** ou **Quadrado** para gerar o CSV. O [exportador](../game/play/occupant_trace.gd) preserva as primeiras 58 colunas nas posições originais. Em particular, `trauma` continua sendo o máximo histórico registrado. O arquivo de 61 colunas acrescenta ao fim as seguintes leituras.

| Coluna | Conteúdo |
| --- | --- |
| `pulso_impacto` | Índice da janela que termina no passo `tick` |
| `pulso_regiao` | Cabeça, Pescoço, Tórax ou Pelve |
| `pulso_janela_ms` | Duração em milissegundos |

Antes do primeiro passo, ou quando as quatro parcelas são nulas, o índice e a duração são zero e a região fica vazia. Os CSV antigos de 58 colunas não têm essas leituras. Um leitor pode detectar a versão pelos nomes das colunas. Use `tick` para cruzar o pulso com as [forças e os contatos da aeronave](manobras.md).

O [gravador](../game/play/recorder.gd) preserva o formato `pt-sdv/5`, os mesmos 54 canais binários e os mesmos marcos. A revisão consulta as janelas existentes no ocupante. A exportação trabalha com uma cópia das amostras e recupera até três passos anteriores ao início do trecho pedido. Se o início já avançou no anel, o primeiro marco fornece o histórico de cabeça e tórax. As linhas anteriores ao trecho não aparecem no CSV. Em uma série avulsa sem marco nem histórico suficiente, os três campos ficam vazios até a primeira janela completa.

## Verificações

A hipótese é que a leitura sob demanda reproduza a regra da amostra atual e não altere a dinâmica. Nos quatro exemplos de `pt-sdv/5`, os 1.218 marcos continuaram idênticos byte a byte. O maior pulso acumulado durante os 36.573 passos coincidiu com o máximo de trauma de cada voo. As 36.577 linhas exportadas, incluindo os quatro instantes iniciais, preservaram as regiões e janelas. A diferença máxima dos índices contra uma referência independente gravada com 11 casas decimais foi de 5,1 × 10⁻¹².

O cálculo no passo continua usando a mesma janela da cabeça. Compartilhar essa função entre a simulação e a consulta acrescentou cerca de 0,3 µs por passo em duas medições intercaladas. A consulta das quatro parcelas e a montagem do CSV ocorrem somente quando solicitadas. O tempo depende do equipamento e da carga de processamento.

Para repetir os testes determinísticos na raiz do projeto, use o PowerShell.

```powershell
$godot = '.\.engine\Godot_v4.8-stable_win64_console.exe'
& $godot --headless --path game --script res://tests/sim_occupant.gd
& $godot --headless --path game --script res://tests/occupant_trace.gd -- --test
& $godot --headless --path game --script res://tests/archive_studies.gd -- --test
```

O [teste da série](../game/tests/occupant_trace.gd) verifica os quatro critérios, o desempate, a amostra zero, dois choques, o descarte de um segundo do anel, a reabertura do histórico e recortes iniciados com a janela já em andamento.

## Estudo separado do cinto

A estimativa a seguir ficou restrita à bancada de desenvolvimento. **O jogo não exibe essa tensão nem a usa para decidir lesões.** O estudo estima a carga que seria necessária para manter preso um boneco idealizado de 75 kg. Nenhuma massa foi adicionada à aeronave.

Distribuímos, por hipótese, 4,5, 1,5, 32, 27, 5 e 5 kg nos seis sensores, na ordem de cabeça a pés. O tórax inclui os braços, a pelve inclui as coxas e os pés representam também as pernas. A soma de massa vezes aceleração específica fornece a reação requerida. Para a geometria estática, usamos as quatro tangentes nas extremidades das faixas diagonal e abdominal do [modelo visual](../tools/aircraft/pilot.py). A soma desses vetores unitários é aproximadamente (0,159, −2,017, 3,380).

Assumimos a mesma tensão em toda a fita. A base do assento só pode empurrar para cima e o encosto para a frente. Com reação requerida **F** e soma das tangentes **d**, a menor tensão que permite essas duas condições vale `máx(0, Fy/dy, Fz/dz)`. A reação conjunta dos outros apoios é `F − tensão × d`. O modelo não determina de forma única como pedais, encosto, assento e apoios laterais repartiriam a carga ou o momento.

No repouso sob gravidade padrão, o resultado foi 735,5 N de apoio e tensão nula. No passo 11.770, a reação total requerida chegou a 96,90 kN. O modelo ideal deu 26,85 kN de tensão na fita e 69,49 kN de reação conjunta dos outros apoios. São grandezas vetoriais e a tensão atua em quatro trechos. Ao variar a razão entre as tensões diagonal e abdominal de 0,5 a 2, a estimativa individual mudou até 36%. Folga, atrito, alongamento, ruptura, movimento relativo do corpo e colisão contra o interior não foram resolvidos. A força real no cinto permanece indeterminada.
