# Caixa-preta a 120 Hz

A gravação de um estado completo durante a perfuração da asa caiu de **784 para 255 µs no p95**. O passo de impacto inteiro, incluindo a gravação, passou de **1,159 para 0,599 ms**. Os cinco pares medidos favoreceram a alteração. Ao fim de dois minutos de voo sem evento, a memória adicional medida no Godot passou de 12,61 para 11,50 MiB.

## Hipótese e mudança

O modelo guarda comandos a cada passo de 1/120 s, estados completos a cada 30 passos e marcas de gráfico a cada segundo. A hipótese foi reduzir o custo de copiar o estado sem mudar esses intervalos, os tipos, a ordem dos campos ou a precisão numérica.

Na revisão `ad9ac33`, a captura percorria 397 campos de 24 objetos e chamava uma rotina de cópia por campo. Só 29 eram coleções. A nova [implementação](../game/play/checkpoint.gd) guarda uma referência ao método `get` de cada objeto quando o gravador é conectado. Em cada captura, `Array.map` lê as linhas na ordem que o arquivo já usa. Uma chamada a `duplicate(true)` copia a árvore inteira. A restauração cria uma cópia editável e reconecta as cinco listas de posições anteriores usadas nas colisões de asas e rodas.

O ganho precisa se repetir em voos normais e danificados, preservando a independência das coleções e os bytes de cada estado. O alvo no impacto com gravação é um p95 inferior a 1 ms por passo na máquina de referência.

## Verificação de estado e de arquivo

O [teste pareado](../game/tests/perf_checkpoint.gd) contém os laços de referência de `ad9ac33`. Os dois gravadores recebem os mesmos comandos e o mesmo estado físico a cada passo. Foram comparados **3.017 estados**, incluindo os estados iniciais de quatro percursos. O primeiro cobre voo intacto, o segundo termina no impacto do meteorito, o terceiro acumula marcas de granizo e o quarto separa asa, motor e hélice. Os dois gravadores produziram os mesmos bytes em todos os estados e nos quatro conteúdos de arquivo antes da compressão.

O teste modifica intencionalmente as coleções do modelo depois da captura e depois da restauração, incluindo vetores aninhados nas deformações e nas sondas dos fragmentos. As oito cópias rasas usadas como controles perderam a igualdade. Todos os estados salvos pela implementação permaneceram idênticos. Em cópias descartáveis, retirar a cópia profunda só da captura ou só da restauração também fez o teste falhar.

A validação de [arquivos de voo](../game/play/archive.gd) precisa aceitar listas de granizo de comprimentos diferentes entre os instantes. A correção de `1be2a3d` admite até 14 marcas por asa, 5 no vidro e 6 impactos recentes apenas nos quatro campos correspondentes. Os dez vetores estruturais de tamanho fixo conservam a exigência de comprimento exato. O [ensaio com arquivos reais](../game/tests/archive_validation.gd) verifica cada comprimento permitido, o primeiro acima do limite, tipo incorreto, marca não finita e comprimentos estruturais menores ou maiores em uma posição. As 584 verificações passaram com ambos os gravadores. O exemplo distribuído e as 26 verificações da biblioteca também passaram.

## Perfil das operações isoladas

Windows x86-64, Core i7-11800H, 32 GB e Godot 4.8 estável oficial (`6b1d9928d`) em modo `--headless`. A base de medição é `ad9ac33` com o teste de meteorito de `9248cd8` e os arquivos de gravação e validação de `1be2a3d`. A compatibilidade também foi conferida na árvore completa de `1be2a3d`, que inclui um campo adicional do motor. Nenhum modelo foi reduzido para igualar as versões.

Depois de um par de aquecimento, cada operação teve 12 pares de 160 chamadas, alternando a ordem a cada 20 chamadas e entre pares. O cronômetro exclui a comparação de estados. As tabelas mostram a mediana dos percentis das execuções, em µs. O p95 usa a posição arredondada para cima, incluindo os passos mais lentos.

| Estado | Captura no editor | Restauração no editor | Captura em distribuição | Restauração em distribuição |
|---|---:|---:|---:|---:|
| Intacto | 561 → 96,5 | 506,5 → 111 | 453 → 87 | 390,5 → 90 |
| Meteorito | 591 → 101 | 523,5 → 115 | 424,5 → 83 | 386 → 94,5 |
| Granizo | 577 → 104,5 | 536,5 → 117 | 423 → 83,5 | 394,5 → 95,5 |
| Ruptura | 573 → 104,5 | 529,5 → 124 | 464 → 96,5 | 396,5 → 110 |

As quatro condições tiveram p95 menor em todos os pares. A execução de distribuição usou o modelo Windows e um pacote de bancada com o mesmo teste iniciado por um nó. A medição do editor usa o script diretamente. O carregamento de cenas, o áudio e a GPU estão fora dessa comparação.

Na triagem de oito pares de 128 capturas por condição, filtrar campos escalares antes de chamar a cópia reduziu o p95 em cerca de 52–59% no modelo Windows. Agrupar a cópia mantendo a leitura campo por campo reduziu perto de 68–74%. A leitura por linha com métodos preparados atingiu 78–81%. Também foram avaliadas linhas temporárias persistentes e leitura por método obtido a cada chamada. A solução escolhida dispensa manter referências ao conteúdo do último voo entre capturas.

## Perfil com simulação e gravação

No editor, foram executados cinco pares de voos por cenário, alternando a ordem das versões. O voo sem evento de 182 s gerou 728 capturas por execução. No teste do meteorito, cada execução mede 128 impactos por condição após duas repetições de aquecimento. O choque ocorre no passo 643. Iniciar a gravação 17 passos antes na segunda condição faz o estado completo coincidir com o mesmo impacto. Os bytes do estado de referência precisam ser iguais nas duas séries.

| Operação | p95 anterior (µs) | p95 atual (µs) | Pares com p95 menor |
|---|---:|---:|---:|
| Gravação de estado em voo sem evento | 874 | 235 | 5/5 |
| Busca no instante de uma captura | 601 | 157 | 5/5 |
| Gravação de estado no impacto | 784 | 255 | 5/5 |
| Impacto com captura, passo inteiro | 1.159 | 599 | 5/5 |
| Impacto sem captura, passo inteiro | 340 | 373 | 2/5 |
| Busca em instantes variados perto do choque | 4.454 | 4.313 | 3/5 |

O maior p95 do passo de impacto com captura foi **751 µs** na versão atual. Não houve direção consistente no impacto sem captura ou nas buscas que incluem nova simulação de até 29 passos. A carga concorrente variou ao longo do ensaio. As medianas não estabelecem limites para picos isolados.

O crescimento de memória estática informado pelo Godot aos 120 e 180 s foi de 12,614 MiB antes e 11,503 MiB depois, com 481 estados retidos em ambos os casos. As buscas repetidas no teste de meteorito tiveram variação de zero byte ao retornar ao mesmo instante. Essa medida cobre a memória contabilizada pelo motor durante o ensaio.

## Como reproduzir

Execute na raiz em PowerShell com o projeto importado. O primeiro comando de teste compara as duas implementações no mesmo processo. Sem `--profile`, ele executa apenas as provas de equivalência e isolamento.

```powershell
$godot = '.\.engine\Godot_v4.8-stable_win64_console.exe'
& $godot --headless --path game --script res://tests/perf_checkpoint.gd -- --test --profile
& $godot --headless --path game --script res://tests/archive_validation.gd -- --test
& $godot --headless --path game --script res://tests/recorder_test.gd -- --test
& $godot --headless --path game --script res://tests/perf_runtime.gd -- --test
& $godot --headless --path game --script res://tests/perf_meteor.gd -- --test --runs=128
```

Para repetir a comparação integrada, use duas cópias descartáveis da mesma revisão. Em uma delas extraia apenas `game/play/checkpoint.gd` de `1be2a3d`, que ainda usa o laço original. Alterne a ordem dos dois últimos comandos entre as cópias a cada par. Mantenha os mesmos arquivos de teste, terreno e dinâmica nas duas.
