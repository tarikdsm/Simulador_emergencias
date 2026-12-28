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

O [fechamento da alfa 0.2.0](retomada.md) identifica a versão empacotada e registra o que falta testar com o controle físico.

## Próximos ciclos

Comparar o [modelo de massa assimétrica](inercia.md) com mais regimes de carga e centragem. Verificar o repouso de destroços em encostas. Comparar deformação local contra ensaios de impacto. Criar um modelo de rotores específico antes de introduzir helicópteros. Avaliar transmissão progressiva de terreno maior a partir dos tempos de quadro medidos.
