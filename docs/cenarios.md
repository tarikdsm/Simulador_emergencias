# Cenários e caixa-preta

Cada voo começa com o seu próprio relógio, combustível, estado estrutural e vento. A aeronave está sob seu controle desde o primeiro instante. Os textos de preparação e a ajuda são recursos do jogo. Não use este material para pilotar uma aeronave real ou para tirar conclusões sobre um acidente.

## Três ocorrências adaptadas

No menu **Cenários**, leia o resumo e a adaptação antes de confirmar. A sequência inicial vem de um relato público. O local, os intervalos, a massa, a resposta mecânica e as oportunidades de pouso são escolhas de projeto. A posição final depende do jogador.

### Campo à vista

Em 2 de agosto de 2012, um Cessna 172S perdeu quase toda a potência em um voo fotográfico. A hélice continuou girando e a indicação caiu para 5%. A tripulação pousou em um campo, onde as rodas afundaram e o avião se apoiou momentaneamente no nariz. O [relato da AAIB sobre o D-EFUC](https://www.gov.uk/aaib-reports/cessna-172s-skyhawk-d-efuc-2-august-2012) descreve a indicação observada e os limites da investigação.

O PT-SDV começa sobre o vale a 450 m do solo, a 92 nós e na proa 004°. Após 9 s a entrega do motor fica limitada a 5% do comando máximo. A hélice pode continuar girando. A simulação abstrai o controle eletrônico do avião britânico. Não impõe uma falha específica de FADEC nem obriga o avião a virar de nariz no campo.

### O motor voltou

Em 14 de abril de 2026, um Cessna 172P sofreu duas perdas de motor na Austrália. A tripulação recuperou potência entre elas, chegou a ganhar altura e acabou pousando num pasto. O [relatório AO-2026-072 do ATSB](https://www.atsb.gov.au/investigations/ao-2026-072) identificou esgotamento de combustível e uma vareta de medição com calibração incorreta para aquele avião.

Na adaptação, o PT-SDV começa a 485 m do solo, a 89 nós e na proa 354°. O motor passa a oscilar aos 6 s. O jogo interrompe o fluxo aos 14 s, restabelece a alimentação aos 36 s e esgota o tanque aos 58 s. A recuperação depende da rotação e dos sistemas que o jogador deixou ligados. A sequência comprime o tempo e cria uma interrupção temporária de fluxo. O código não simula a medição antes do voo.

### Após o toque

No treino de toque e arremetida do PT-IZO em 24 de junho de 2020, a tripulação relatou pouca aceleração. A tentativa de parar terminou além da pista de grama da Fazenda Irohy, em Biritiba Mirim (SP). O [CENIPA, relatório A-077/CENIPA/2020, p. 9](https://sistema.cenipa.fab.mil.br/cenipa/paginas/relatorios/rf/pt/RFS-PT-IZO_24_06_2020-AC..pdf#page=9) não determinou a causa da perda de potência relatada.

O PT-SDV começa na final da pista de grama, a 64 nós e com 30° de flaps. O jogo só limita a potência quando você avança a manete após o toque no solo. Você pode interromper a arremetida ou pousar direto. Nos dois casos, reduza a manete e pare dentro da pista. O [roteiro do caso brasileiro](caso-brasileiro.md) mostra como usar a caixa-preta para comparar as decisões.

## Criar e repetir

Em **Cenários → Meus cenários**, selecione um dos quatro espaços, escolha uma das sete posições aéreas e ajuste altura, velocidade, proa, litros, tempo e vento lateral. Selecione até três eventos. A lista inclui as panes e condições do voo livre e mais quatro alterações temporárias de alimentação ou potência. Escolher **Nenhum** desativa a linha. Os instantes contam a partir do início da simulação. Eventos simultâneos seguem a ordem da tela.

A posição **Final na grama** usa a mesma localização horizontal do caso brasileiro. No editor, você define a altura e os eventos. O início com flaps estendidos e a resposta reduzida à manete após o toque pertencem exclusivamente ao estudo **Após o toque**.

**Salvar e voar**, Options ou F5 substitui o conteúdo daquele espaço e começa o voo. Voltar antes de salvar preserva a configuração anterior. As escolhas ficam em arquivos locais, sem servidor. Para compartilhar um cenário, copie o JSON correspondente com o jogo fechado. O Windows normalmente guarda os arquivos em `%APPDATA%\Godot\app_userdata\Serra do Vento\cenarios\voo_1.json` até `voo_4.json`. Faça uma cópia antes de substituir um arquivo pessoal.

O formato de exemplo permite reproduzir a perda parcial seguida de parada total. O campo `height` mede a altura sobre o terreno em metros. A velocidade é indicada em nós, a proa em graus e o vento em m/s para leste quando positivo. A posição e o tempo usam índices começando em zero. Os nomes e limites aparecem no [carregador de dados](../game/play/cases.gd).

```json
{
  "version": 1,
  "origin": 0,
  "height": 400,
  "speed": 76,
  "heading": 0,
  "fuel": 125,
  "weather": 0,
  "wind": 0,
  "events": [[8, "partial"], [30, "engine"], [90, ""]]
}
```

O voo livre também permite injetar uma pane pelo direcional para baixo ou pela tecla B. Uma pane programada nesse modo usa segundos **em voo**. Panes aleatórias podem ocorrer depois, conforme a semente da sessão. Reiniciar no menu da pausa reutiliza a semente. Voltar ao menu inicial e sair de novo gera outra.

## Meteorito ajustável

No editor, coloque **Meteorito** em uma das três linhas de evento. No plano de voo livre, selecione a mesma opção em **Pane programada**. Use **Quadrado** no controle ou **M** no teclado para abrir o ensaio. Ajuste a massa entre 0,2 e 8 kg, o ponto na direção da ponta ou da cabine e o deslocamento para a frente ou para trás. O desenho mostra o diâmetro da pedra em verde e a abertura estimada em âmbar na mesma escala.

**Aplicar e voltar** confirma as escolhas do ensaio. No editor, escolha **Salvar e voar** para gravá-las com o cenário. **Voltar** sai do ensaio sem aplicar. A missão **Pedra no céu** sempre começa com 5 kg e mira o centro do vão.

O ensaio cria uma simulação independente com o relevo e as condições iniciais escolhidas. Antecipa o evento para o instante zero, sem as outras falhas e sem movimentos do manche. O voo vale pelo que acontecer de fato. A pedra segue uma trajetória livre depois do lançamento e pode passar ao lado da asa. O jogo aceita uma passagem de meteorito por voo. Para repetir, reinicie ou assuma o controle em um instante anterior ao lançamento.

No arquivo JSON, o objeto opcional `"meteor": {"mass": 3.0, "span_cm": 10, "chord_cm": -2}` seleciona 3 kg, 10 cm para a ponta e 2 cm para a frente do centro do vão. Os deslocamentos são inteiros, com limites de ±25 cm e ±5 cm. Arquivos anteriores sem esse objeto usam a referência de 5 kg. A geometria e os limites físicos estão em [Perfuração](perfuracao.md).

## Rever voo

Abra **Pausa → Rever voo**. A curva clara mostra a altura sobre o solo. Os marcadores dourados indicam os eventos registrados. Para repetir uma decisão, posicione o cursor pouco antes da pane e escolha **Assumir daqui**. A tentativa passa a valer como treino. Se a aeronave já tiver sofrido um acidente, volte a um instante anterior.

| Ação | DualSense | Teclado ou mouse |
| --- | --- | --- |
| Reproduzir ou pausar | Cruz | Espaço |
| Mover um segundo | Direcional esquerdo e direito | Setas horizontais |
| Mover cinco segundos | L1 e R1 | Q e E |
| Percorrer o tempo | Analógico esquerdo | Arrastar a linha do tempo |
| Velocidade de 0,25× a 2× | Direcional para baixo e para cima | Setas verticais ou roda |
| Cabine ou externa | Triângulo | C |
| Inspecionar o impacto e alternar os lados da asa | L3, repetível | I ou clique no botão de inspeção |
| Olhar ao redor e centralizar | Analógico direito e R3 | Arrastar com botão direito e V |
| Assumir daqui | Quadrado | F5 |
| Voltar à pausa sem alterar o voo | Círculo | Esc |

Quando a gravação contém a colisão, **Rever impacto** retorna cerca de 0,62 s e acompanha a asa esquerda. Na menor velocidade, a inspeção desacelera de 0,25× até 0,025× na passagem e acelera de volta em seguida. Pressione novamente L3 ou I para repetir a passagem vista de baixo. Os próximos toques alternam entre cima e baixo. O analógico direito permite ajustar a vista. Triângulo ou C devolve a câmera externa normal. A energia é a do movimento relativo no choque. A perda de sustentação e a vazão de ar mudam durante o voo.

O [gravador](../game/play/recorder.gd) mantém cerca de dois minutos de comandos a 120 Hz em um buffer circular. Ele salva o estado do voo a cada quarto de segundo e marca a altura e a velocidade no gráfico uma vez por segundo. Em caso de acidente, grava o minuto seguinte. Ao fim desse minuto, se houver inconsciência, fluxo de calor ou crescimento de dose do piloto, estende a janela até três minutos após o acidente. Mantém o minuto anterior ao choque, se disponível. O gravador distingue o instante da queda da evolução do ocupante. A gravação automática fica na memória e iniciar outro voo substitui esse trecho. Só a opção **Salvar voo** cria um arquivo com a simulação e os comandos no disco.

Ao buscar um instante, o jogo recupera o estado salvo mais próximo no passado e simula até 29 passos. A comparação automatizada verifica estado de voo, sorteio, sistema elétrico e mecânico, danos, flexão das asas, contato com a água e trajetórias dos [destroços](destrocos.md). Partículas, câmera e áudio são reconstruídos para a apresentação e podem diferir entre visualizações. Veja o [teste da gravação](../game/tests/recorder_test.gd) e os [ensaios de pilotagem](jogabilidade.md).

### Guardar uma tentativa e treinar em outro dia

Em **Pausa → Salvar voo**, escolha um dos seis espaços do computador. Um espaço ocupado pede confirmação, com a opção de manter a gravação anterior pré-selecionada. Depois da gravação, Círculo ou Esc volta à pausa. A prévia mostra o nome do voo, duração, ocorrência, resultado e, nos espaços locais, a data e a hora. Depois de uma queda, aguarde a imobilização se quiser incluir a trajetória dos destroços.

No menu inicial, entre em **Voos salvos**. Na linha **EX**, use o direcional para a esquerda ou direita ou clique nas setas. Os exemplos ficam separados das seis gravações pessoais. O painel informa a condição do piloto no fim do trecho.

![Seleção de um dos quatro exemplos](imagens/exemplos.png)

| Exemplo | Ponto de abertura e o que observar |
| --- | --- |
| Pedra no céu | Três segundos antes de o meteorito perfurar a asa. **L3 / I** aproxima a câmera. Repita o comando para ver a face inferior. O voo termina na pista. |
| Mergulho quase vertical | Compara 7,000 s com 11,242 s, o instante de menor velocidade horizontal. Observe a [inclinação da trajetória](manobras.md) durante a recuperação. |
| Fumaça na cabine | Um segundo antes da perda de consciência. Avance e abra o [relatório do piloto](piloto.md) para ver a sequência de queimaduras, desmaio e exposição fatal. |
| Impactos sucessivos | Um segundo antes da perda da asa esquerda numa árvore. Pressione → duas vezes para comparar a ruptura e o trauma posterior. |

Use **Cruz / Espaço** para reproduzir. Assuma os comandos com **Quadrado / F5** antes de uma queda. Uma tentativa iniciada pela caixa-preta vale como treino e não altera recordes. **Círculo / Esc** fecha a revisão e volta à lista. A retomada preserva o arquivo no disco. Para guardar o novo desfecho, salve outro voo.

Na faixa de tempo, as marcas verdes indicam contatos importantes. Quando dois impactos ficam muito próximos, eles podem compartilhar um traço. Avance **um passo por vez** para ler a peça e o que ela atingiu. Em **Impactos sucessivos**, o motor atinge uma árvore aos 98,042 s e a fuselagem atinge uma árvore aos 98,083 s. O [registro do piloto](piloto.md) indica a primeira lesão no choque do motor, o desmaio no da fuselagem e a volta da consciência aos 113,100 s. A legenda apresenta o contato predominante dos últimos 1,5 s. Mensagens como o fim de uma chama podem ocupá-la temporariamente.

O [formato local](../game/play/archive.gd) usa `user://voos/caixa_01.sdv` a `caixa_06.sdv`. No Windows, a pasta fica em `%APPDATA%\Godot\app_userdata\Serra do Vento\voos`. As amostras de comando, os eventos e os estados do modelo são compactados com Zstandard. Não há gravação de microfone, vídeo ou identificação do controle. O jogo verifica limites de tamanho, estrutura e somas de verificação e lê o arquivo temporário antes da substituição. A verificação detecta danos acidentais. Use apenas gravações locais de confiança e da mesma versão do jogo.

A alfa 0.3.0 atual usa o modelo `pt-sdv/5`. A revisão da [empenagem](empenagem.md) altera os estados desde o primeiro ponto de verificação. As gravações da primeira prévia local (`pt-sdv/4`), da 0.2.0 (`pt-sdv/2`) e da 0.1.0 (`pt-sdv/1`) precisam das versões correspondentes. Os arquivos incompatíveis continuam no computador até que o jogador confirme a substituição.

Em **Dados do voo**, o touchpad ou T alterna o gráfico de velocidades. Create ou F2 envia a condição selecionada para o [teste de vento](tunel.md) e pausa o gravador. Voltar do túnel preserva o ponto escolhido. Para investigar uma exposição ou choque, P ou R2 mostra a curva do [piloto](piloto.md) a 120 Hz. Shift ou L2 com o direcional escolhe a amostra e a região. Enter ou L2 com Cruz abre os detalhes do instante.

O [painel de ensaios](painel-ensaios.md) permite examinar os quatro exemplos e abrir as próprias séries exportadas, inclusive as de versões anteriores em CSV compatível.

O [teste de arquivos](../game/tests/archive_validation.gd) compara estados em vários instantes e rejeita gravações truncadas. O [teste do menu](../game/tests/archive_play.gd) verifica substituição, cancelamento, inspeção, treino, volta à lista e restauração do plano de voo. A exportação é testada até o ponto em que o avião do exemplo já parou na pista.

Para recriar os exemplos quando a física mudar, importe o projeto e execute os comandos abaixo na raiz. O primeiro gera a missão com pouso. O segundo gera os demais estudos com entradas sintéticas.

```powershell
& .\.engine\Godot_v4.8-stable_win64_console.exe --path game --headless --script res://tests/archive_demo.gd -- --test --generate
& .\.engine\Godot_v4.8-stable_win64_console.exe --path game --headless --script res://tests/archive_studies.gd -- --test --generate
```

Sem `--generate`, os ensaios leem os exemplos existentes, reproduzem cada voo inteiro e comparam os estados salvos a cada 30 passos. Acionar `archive_studies.gd` com `-- --test --out=res://../.cache/estudos` exporta os três registros de sensores sem substituir os exemplos.

Para cruzar as cargas do piloto com as [forças no avião](manobras.md), use `force_interval.gd` com `-- --test --paired --out=res://../.cache/pares`. São dois CSV por demonstração, incluindo o pouso de **Pedra no céu**. A coluna `tick` identifica a mesma amostra nos dois arquivos. Na revisão do jogo, escolha os instantes em **Dados do voo** e use **X / L2 + Quadrado** para calcular o intervalo.
