# Plano de desenvolvimento

## Primeira versão

Construir um voo completo e repetível no Windows, em português, com o DualSense ou o teclado. A aeronave é um treinador de asa alta com trem fixo inspirado no Cessna 172S. A região é fictícia e inspirada nas serras do Sudeste brasileiro. O objetivo de cada emergência é preservar a aeronave e parar em segurança, com liberdade para escolher o local de pouso.

### Marcos e critérios de aceitação

1. **Base reproduzível.** Fixar a versão do motor, isolar ferramentas e cache, conferir somas de verificação e importar a partir de um clone limpo. Confirmar a licença dos recursos antes de publicar.
2. **Modelo de voo.** Passo fixo, unidades SI e referencial único para avião e terreno. Medir corrida de decolagem, subida, estol, planeio, parada e danos em ensaios sem renderização. Documentar divergências dos dados publicados.
3. **Ambiente.** Construir altura e cobertura a partir da mesma semente. Unir pista, vegetação, fazendas, montanhas e água. Conferir visualmente solo, final e altitude de cruzeiro. Checar o contato por varredura com obstáculos finos.
4. **Aeronave.** Conferir dimensões e CG, validar a leitura do painel contra a telemetria. Exercitar câmeras, comandos animados, deformações e desprendimento de partes.
5. **Jogabilidade.** Selecionar missões ou voo livre pelo controle. Ter decolagem, cenários em voo, falha acionável ou sorteada, assistência opcional e retorno rápido ao mesmo cenário. Não interromper o voo com tutoriais, objetivos ou avisos modais.
6. **Entrega.** Importar, testar e exportar a versão Windows. Comparar desempenho em trajetórias repetidas e registrar a máquina, resolução e percentis. Verificar o executável, o repositório remoto e os comandos de início.

### Revisão do plano

- A escolha inicial de licença perdeu peso após a entrevista. A repetibilidade de ensaios, a facilidade de editar o projeto por código e a exportação autônoma determinaram a [decisão técnica](engine.md).
- Separar dinâmica, comandos, renderização e avaliação permite trocar o veículo sem reescrever o mundo. A interface pública da aeronave fica junto do [modelo](../game/sim/API.md).
- O trem fixo libera comandos para freio e sistemas de emergência. A assistência auxilia a pilotagem manual. A câmera livre opera de forma independente.
- Destruição por componente e resposta ao impacto são etapas testáveis. Uma malha estrutural de nós e vigas exige validação própria contra ensaios de esmagamento e flexão. Não declarar equivalência com um simulador de deformação integral.
- Dados publicados ajudam a formular cenários plausíveis. Só tratar um cenário como reconstrução histórica depois de documentar relatório, vento, relevo, massa e sequência temporal.

## Revisão da primeira entrega

| Critério | Verificação | Ponto ainda em aberto |
| --- | --- | --- |
| Instalação independente | Clone limpo, importação, exportação Windows, SHA-256 e abertura de um voo com a cópia extraída | Outros sistemas operacionais |
| Pilotagem | [15 missões, três casos e suas variantes](jogabilidade.md) e [táxi com atraso no leme](taxi.md) | Conforto do controle físico em sessões longas |
| Acidentes | [Flexão e torção](estrutura.md), [água](amerissagem.md), [transferência de massa](inercia.md), [impactos e repouso](destrocos.md) | Calibração contra ensaios de esmagamento |
| Continuidade | [Gravador e retomada](cenarios.md) a 120 Hz, seis espaços locais, exemplo de voo e inspeção dos dois lados da asa | Os modelos pt-sdv/1 e pt-sdv/2 têm estados diferentes |
| Imagem | [Clima, luz e chuva](clima.md), [assento do piloto](aeronave.md) e [região](regiao.md) | Ampliar as medições para outras placas |
| Tempo de quadro | [Perfis de CPU e GPU](desempenho.md) em trajetórias repetidas | Distribuição de carga em computadores de entrada |

A [retomada de 0.2.0](retomada-02.md) conserva o histórico daquela versão.

## Revisão da alfa 0.3.0

A avaliação do jogador confirmou a resposta do controle PS5. Preservar o mapeamento, o curso das superfícies e a curva dos analógicos. A prioridade atual é explicar as forças durante a manobra, a queda da velocidade horizontal em alto ângulo de ataque e as causas do fogo.

| Objetivo | Experimento e critério |
| --- | --- |
| Manobras e assistência | [Impulso, estol e transferência entre modos](manobras.md). Sem correção direta de velocidade, sem reentrada em estol na bateria de transferência |
| Vento e carga | [Balança](tunel.md) com seis componentes, dez pontos nas asas e [comparações reproduzíveis](ensaios-03.md). O voo e a bancada usam a mesma aerodinâmica do PT-SDV |
| Causa do fogo | [Cofre e propulsão](motores.md). Comprovar alimentação, filme, aquecimento, ignição e extinção. Confirmar consumo e continuidade ao rever o voo |
| Outros veículos | [Montagem de GLB, OBJ e STL](modelos-tunel.md) separada da dinâmica do treinador. Validar escala, orientação, área exposta e sinal do momento |
| Acidentes | [Repouso e esmagamento](destrocos.md). Distinguir rolamento, oscilação e descida na encosta. Confirmar [ordem e estabilidade dos impactos](contato.md) |
| Piloto | [Seis sensores e cabine](piloto.md). Separar queda livre, forças inerciais, fumaça, doses, desmaio e recuperação. Preservar o estado e os eventos em cada posição do gravador |
| Visualização do vento | [Corte e volume](volume.md). Testar fechamento de vazão, paredes e abertura nos dois sentidos. [Reabrir o VTI](volume-vtk.md) e comparar com o corte escolhido |
| Outros modelos de asa | [Planador com dobradiças e linha sustentadora](asa-finita.md). Conservar a geometria na posição neutra e fechar a integral da carga nas duas asas |
| Conforto | [HUD e painéis](conforto.md). Reduzir as leituras simultâneas, testar teclado e controle, reter alertas e permitir inspeção detalhada sob demanda |
| Desempenho | Comparar [túnel, gravador e voo](otimizacao-tunel.md) com percurso, janela e qualidade constantes. Verificar visualmente os cenários, a cabine e o painel de ensaios |

O [registro de retomada](retomada.md) reúne a versão local, os resultados e as limitações.

## Próximos ciclos

Calibrar o [modelo de massa e centragem](inercia.md), as polares e a dinâmica lateral com dados de ensaio. Ampliar a deformação local com curvas de esmagamento medidas. Medir movimento relativo entre piloto, cintos, assento e interior. Comparar a balança e as linhas de corrente com dados experimentais. Para levar outros veículos ao voo, definir juntas, massas, inércias, aerodinâmica e limites específicos. Um helicóptero exige um modelo próprio de rotor e autorrotação. Um paraquedista exige velame flexível, tirantes, corpo e carga acoplados. A extensão do terreno depende das medições de tempo de quadro.
