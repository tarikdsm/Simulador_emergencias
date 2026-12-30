# Manobras do PT-SDV

Uma queda da velocidade de solo pode ocorrer quando a trajetória passa pela vertical ou quando o vento cancela o movimento horizontal relativo ao ar. Para distinguir esses casos de uma perda de velocidade introduzida pelo integrador, medimos o vetor de velocidade antes e depois de cada passo. Os ensaios se referem ao PT-SDV fictício. Servem para testar o jogo e não constituem instruções de pilotagem nem uma validação em voo real.

## Conferir o mergulho na caixa-preta

Em **Voos salvos**, escolha a linha **EX**, pressione → uma vez e abra **Mergulho quase vertical**. O gravador abre no instante de menor componente horizontal, com a amostra de 7 segundos já marcada. Use **Cruz / Espaço** para assistir à saída do mergulho. Com **T / touchpad** é possível abrir ou fechar os dados. Pressione **Enter / L2 + Cruz** para encerrar a comparação ou escolher um novo instante de referência. **Shift / L2** com ← / → percorre os passos individuais de 1/120 s. **F2 / Create** leva o instante ao [túnel](tunel.md) sem perder a seleção.

![Comparação entre duas amostras do mergulho do PT-SDV](imagens/mergulho.png)

O [roteiro](../game/tests/archive_studies.gd) começa a 85 KIAS, a 1.400 m do terreno, em manual. Até a amostra 782 aplica comandos cruzados e aumenta a potência. Depois solta os comandos e reduz a manete. Entre 11,5 e 14,5 s volta a acionar o profundor. O avião não sofreu avaria nesta gravação.

| Instante | Rapidez no solo em 3D | Horizontal | Inclinação da trajetória |
| --- | ---: | ---: | ---: |
| 7,000 s | 27,63 m/s | 22,899 m/s | −34,02° |
| 11,242 s | 62,66 m/s | 0,028 m/s | −89,974° |
| 18,000 s | 78,12 m/s | 78,020 m/s | +2,91° |

No ponto mais íngreme a componente vertical mede −62,66 m/s. A horizontal passa 20 amostras (0,167 s) abaixo de 1 m/s. A queda horizontal de **22,87 m/s** entre os dois primeiros instantes se divide em um acréscimo de **14,52 m/s** pela rapidez e uma redução de **37,39 m/s** pela inclinação. O avião acelera durante essa parte da descida. A gravação é uma reprodução controlada dessa sensação. Para conferir outra passagem, use **Pausa → Rever voo** logo após a manobra.

A [comparação](../game/play/trajectory_delta.gd) usa a velocidade do centro de massa em eixos do mundo. Em rotação com carga fora do centro, a velocidade da origem da malha pode diferir da velocidade do centro de massa. Uma carga de 135 kg produziu diferença de 0,449 m/s no ensaio. Para uma rapidez V e uma inclinação γ, H = V cos γ. A identidade entre as duas amostras é

```text
ΔH = média(cos γ) × ΔV + média(V) × Δ(cos γ)
```

As médias são dos dois extremos em ordem cronológica. Para um extremo em repouso o ângulo é indefinido e toda a variação é atribuída à rapidez. A decomposição é cinemática. Ela não identifica as forças que produziram a mudança. O ensaio de impulso abaixo verifica o incremento pela dinâmica a cada passo. Em 121 comparações do [gravador](../game/tests/recorder_test.gd), as parcelas fecharam o total com erro de até 1,5 × 10⁻¹⁴ m/s.

## Quanto cada força contribuiu

Com dois instantes distintos selecionados, use **X no teclado ou L2 + Quadrado**. **Forças** pausa a revisão e reconstitui o trecho com os comandos e eventos gravados. Volte com **Enter / L2 + Cruz**. Um novo toque em **X / L2 + Quadrado** na tela das forças salva o CSV. Depois da confirmação, repita para abrir a pasta. Mover o cursor durante o cálculo cancela a análise e preserva o primeiro instante. Uma escrita já solicitada pode terminar em segundo plano.

![Contribuição das forças para a componente horizontal do mergulho](imagens/forcas.png)

As leituras em m/s respondem a uma pergunta específica. Quanto do ganho ou da perda de velocidade horizontal veio da força aplicada durante o intervalo? O painel mostra quatro parcelas. Na comparação de 7,000 a 11,242 s, as contribuições com cinco casas decimais são as seguintes.

| Parcela | Variação horizontal | Interpretação |
| --- | ---: | --- |
| Ar transversal | −22,92361 m/s | Componente perpendicular à velocidade relativa ao ar. Inclui sustentação e força lateral |
| Ar paralelo | −0,90690 m/s | Componente paralela à mesma velocidade. Inclui arrasto |
| Hélice | +0,95999 m/s | Tração ou resistência no eixo físico da hélice |
| Apoios e outros | −0,00001 m/s | Sem contato, separação ou choque nesse trecho. Restou o arredondamento da integração |

O total dá **−22,87053 m/s**. A gravidade é vertical no mundo e muda a descida e o vento relativo. Sua projeção horizontal direta é nula. O sinal de uma parcela depende da orientação em relação ao movimento sobre o solo. Uma força que reduz a velocidade no ar pode aumentar a componente horizontal sobre o solo em certas condições de vento.

O [medidor do passo](../game/sim/step_forces.gd) separa a tração da força aerodinâmica antes do impulso. A [análise](../game/play/force_interval.gd) soma a contribuição de cada passo de 1/120 s. Para os vetores horizontais a e b da velocidade do centro de massa no início e no fim de um passo, a identidade é

```text
ΔH = |b| − |a| = (a + b) · (b − a) / (|a| + |b|)
ΔHᵢ = (a + b) · Δvᵢ / (|a| + |b|)
Δvᵢ = Fᵢ Δt / m      para as forças contínuas
```

Usar ambos os extremos evita normalizar a direção de um único instante quando o movimento passa pela vertical. Se os dois módulos horizontais forem nulos, o programa usa contribuição escalar nula. O CSV preserva os vetores. Mudar de rumo mantendo o módulo horizontal produz variação escalar zero.

### Ler o CSV

São **74 colunas**. Cada linha representa a amostra indicada em `tick` e `instante_s`. Posição e velocidade são do centro de massa ao fim do passo. `carga_continua_y_g` é a soma das forças contínuas no eixo +Y da célula dividida pelo peso padrão. Os seis acelerômetros do [piloto](piloto.md) também respondem à rotação e aos choques. Use o mesmo `tick` para cruzar os arquivos.

- A primeira linha contém o estado inicial. As colunas do impulso ficam vazias. A inclinação em radianos fica vazia quando a velocidade é zero.
- A massa usada no impulso, a gravidade, a densidade, o ataque e as componentes do ar relativo correspondem ao cálculo das forças do passo. Os vetores de força, de velocidade e de incremento `dv` usam eixos do mundo. +Y aponta para cima. `dh` representa o incremento do módulo horizontal.
- `dh_apoio_ms` inclui a sustentação nos trens e a reação contínua da água. `dh_outros_ms` reúne os termos listados abaixo. Para refazer a soma, inclua o agregado uma única vez ou substitua-o pelas seis parcelas.

| Sufixo de dv e dh | O que inclui |
| --- | --- |
| `externo` | Eventos entre passos, como um meteorito, descontada a parcela de ruptura |
| `massa` | Variação antes do impulso contínuo, inclusive consumo e troca de água pelo furo |
| `choque` | Alteração de velocidade no solucionador de colisão |
| `troca_cg` | Mudança de ponto de observação ao soltar uma peça, com a rotação anterior à soltura |
| `separacao` | Reação do corpo restante durante a separação, descontada a troca de ponto |
| `residuo` | Diferença restante na integração, incluindo arredondamento |

No passo com ruptura, `mascara_separacoes` soma os bits 0 a 8 na ordem de `Flight.PARTS`. As posições representam asa esquerda, asa direita, cauda, motor, hélice, fuselagem, trem esquerdo, trem direito e trem de nariz. A fuselagem é o corpo de referência e permanece no conjunto. Para cada peça, a troca de ponto é `R [ω × (r_novo − r_anterior)]` com os valores imediatamente anteriores à separação. Um salto no valor do CG pode ocorrer sem salto na velocidade do assento.

Em **Impactos sucessivos**, os choques com o cenário contribuíram **−39,90036 m/s** ao longo do voo. A troca do ponto de medida contribuiu **+1,03222 m/s** e a reação das rupturas **+1,65335 m/s**. No passo 11.770 o maior choque mudou a velocidade do CG em 20,59 m/s em três dimensões. O tórax registrou 119,15 g após a filtragem do sensor. A maior média de 25 ms, 73,68 g, ocorreu dois passos depois. A [linha do tempo do piloto](piloto.md) separa a primeira lesão, o desmaio e a recuperação.

### Repetir e validar

Execute o [teste dos intervalos](../game/tests/force_interval.gd) com `--test --all` para conferir cada passo, inclusive a seleção de trás para frente, o cancelamento e a recusa de uma referência divergente. O modo `--paired` exporta os quatro voos completos com os dados do piloto. Os 36.577 instantes coincidiram em velocidade com a reprodução direta. O maior resíduo após separar os impulsos foi inferior a 0,0000065 m/s por passo. A bateria inclui ainda testes de vento relativo oblíquo, motor inclinado, inversão de rumo, queda livre e duas separações em um passo.

```powershell
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/force_interval.gd -- --test --all
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/force_interval.gd -- --test --paired --out=res://../.cache/pares
```

## Reprodução

Na raiz do projeto, rode a bateria curta ou acrescente `-- completo` para avaliar a matriz inteira.

```powershell
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/maneuver_audit.gd
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/maneuver_audit.gd -- completo
```

A bancada dispensa cena e controle físico. Usa 120 Hz, tanque cheio, ar padrão, flapes recolhidos e rumo inicial −Z. O terreno é plano, com elevação de 750 m. A partida em voo nivelado ocorre 1.400 m acima dele. A potência e a rotação partem do estado calculado para aquela velocidade. A manete avança ao máximo ou a pane mecânica é acionada ao iniciar o ensaio. O motor em pane ainda permite que o vento gire a hélice.

## Matriz de comandos

Combinamos quatro velocidades indicadas iniciais (65, 85, 105 e 120 KIAS), os dois estados do motor e os modos manual e assistido. O modo manual desliga também a coordenação automática de leme. A matriz usa ar calmo. Cada linha aplica os três comandos simultaneamente pelo intervalo indicado, depois os solta por oito segundos sem mudar a manete ou o modo. Os sinais positivos de arfagem, rolagem e guinada correspondem a cabrar, baixar a asa direita e aplicar pedal direito.

| Caso | Arfagem | Rolagem | Guinada | Duração (s) |
| --- | ---: | ---: | ---: | ---: |
| Curva leve | 0,16 | 0,33 | 0,04 | 1,5 |
| Inclinação | 0,05 | 0,58 | 0 | 2,5 |
| Cabrar | 1 | 0 | 0 | 10 |
| Picar | −1 | 0 | 0 | 6 |
| Espiral | 0,83 | 0,5 | 0 | 7 |
| Comandos cruzados | 0,77 | 0,68 | −0,7 | 7 |
| Extremos positivos | 1 | 1 | 1 | 7 |
| Extremos negativos | −1 | −1 | −0,75 | 5 |

A versão curta mantém os dois modos e quatro combinações. Ela testa cabrar a 65 KIAS e os extremos negativos a 120 KIAS com potência máxima. A 105 KIAS com pane, testa picar e os extremos positivos. Também inclui os pulsos, a polar estática, os ensaios de simetria e vento e quatro ativações da assistência, uma em mergulho e três em subida.

## Hipóteses e critérios

* **Impulso.** A variação de velocidade deve igualar a força aplicada em eixos do mundo, dividida pela massa e integrada pelo passo, incluindo a gravidade. Aceitamos erro vetorial de até 0,00001 m/s. A componente horizontal do incremento por passo deve ficar abaixo de 0,4 m/s nos casos ensaiados. Esse valor é uma tolerância da bancada. O jogo não impõe um piso de velocidade horizontal.
* **Rotação.** Conferimos a equação de Euler com os momentos aplicados e a inércia do passo, com resíduo abaixo de 0,000002 rad/s. Usamos as taxas corporais p = −ωz, q = ωx e r = −ωy. Na passagem pela vertical, o ângulo de banco pode saltar entre representações equivalentes da atitude. Esse salto sozinho não demonstra uma rotação física brusca.
* **Recuperação.** A indicação de estol deve cessar nos primeiros dois segundos após aliviar. No último segundo, a norma da velocidade angular deve ficar abaixo de 30°/s em manual e 5°/s em assistido. O assistido precisa ainda preservar mais de 22 m/s de velocidade horizontal sem estol nem excesso de velocidade.
* **Energia sem motor.** Em ar calmo, sem contato e com pane, verificamos a energia mecânica por unidade de massa após soltar o manche. A tolerância para ganho em um passo é de 0,01 J/kg nesses voos. A troca entre energia potencial, translação e rotação pode acelerar o avião em uma descida.
* **Resposta dos comandos.** A 65, 85 e 120 KIAS, aplicamos pulsos isolados de ±0,4 por 0,5 s com a potência inicial do modelo nos dois modos. No fim de cada pulso a taxa do eixo correspondente precisa ter o sinal pedido e módulo acima de 0,5°/s.
* **Simetria.** Espelhamos a espiral a 85 KIAS com o arrasto da hélice antiga em molinete e potência nula. Isso isola a simetria da célula ao retirar o torque e a precessão da hélice. O reflexo de um vetor linear troca o sinal de x. O de um vetor angular troca os de y e z. Aceitamos diferenças abaixo de 0,005 m/s e 0,0005 rad/s.
* **Vento lateral.** Repetimos os comandos cruzados a 85 KIAS com potência máxima em ar calmo e sob vento uniforme de ±12 m/s no eixo X. Após subtrair a velocidade do vento e o deslocamento que ele produz, as diferenças devem ficar abaixo de 0,01 m/s e 0,03 m.
* **Escoamento separado.** Em bancada estática, usamos velocidade de 45 m/s sem hélice e incidências de −90° a +90° com o profundor em −1, 0 e +1. O trabalho da força na translação deve ser negativo e, a partir de 28° em módulo nas amostras, o momento de arfagem deve tender a reduzir a incidência. O teste confere ainda os dois sinais do limite de sustentação a partir de 18°.

Contato, acidente ou separação invalidam a comparação de impulso com este integrador de corpo único. A deformação das asas durante uma sobrecarga pode modificar forças e momentos sem invalidar a comparação. Os casos com ruptura têm [ensaios de inércia](inercia.md) próprios.

## Resultados da matriz

Com Godot 4.8 Standard e a [empenagem revisada](empenagem.md) de `pt-sdv/5`, foram 211.200 passos nos 128 voos. A tabela registra os extremos de cada grupo. O erro de impulso está dividido pela massa da aeronave.

| Medida | Manual | Assistido |
| --- | ---: | ---: |
| Voos | 64 | 64 |
| Voos com indicação de estol | 48 | 0 |
| Voos acima de 163 KIAS | 28 | 0 |
| Voos com dano em pelo menos uma asa | 31 | 0 |
| Última indicação de estol após aliviar (s) | 1,508 | Nenhuma |
| Velocidade horizontal mínima (m/s) | 0,00982 | 27,59607 |
| Maior variação horizontal vetorial por passo (m/s) | 0,27418 | 0,14036 |
| Maior erro de impulso por massa (m/s) | 0,00000515 | 0,00000423 |
| Maior erro de velocidade angular por passo (rad/s) | 0,000000066 | 0,000000041 |
| Incidência mínima e máxima (°) | −121,83 a 27,08 | −6,89 a 14,22 |

Reproduzimos uma passagem praticamente vertical ao empurrar o manche ao limite durante seis segundos em manual, a partir de 105 KIAS com pane. Aos 10,917 s a componente vertical era −89,50 m/s e a trajetória fazia −89,994° com a horizontal. O avião estava em mergulho, já com dano de sobrecarga. A velocidade horizontal passou perto de zero sem descontinuidade do vetor de velocidade. Mesmo depois de cessar a indicação de estol, o avião ainda pode perder altitude rapidamente.

A incidência mínima ocorreu em outra manobra. Ao cabrar por dez segundos em manual a partir de 105 KIAS com pane, o treinador perdeu velocidade na subida. Perto do topo, houve escoamento local de trás para frente e forte derrapagem. O ângulo medido no plano longitudinal pode passar de 90° em módulo nesse regime. A extrapolação dos coeficientes para essa condição é aproximada.

Todos os 36 pulsos isolados produziram o sinal esperado. Os dois voos espelhados sem torque de hélice coincidiram na precisão registrada. Com a hélice dinâmica, a rotação do eixo tem um sentido preferencial. Em ensaios adicionais, os dois lados de uma manobra manual divergiram após o estol, mesmo com o motor em pane e a hélice girando ao vento. Os ensaios com vento constante registraram no máximo 0,000477 m/s de diferença na velocidade relativa ao ar e 0,001307 m na posição compensada.

## Mergulho de dorso, câmera e energia sem motor

O caso de comandos cruzados a 85 KIAS em manual com potência máxima reproduz uma perda quase total da velocidade horizontal **sem avaria nas asas**. Aos 7 s, o piloto solta o manche com banco de −146,5° e velocidade horizontal de 20,80 m/s. O estol cessa aos 7,650 s. Aos 11,55 s a velocidade horizontal chega a 0,870 m/s, a vertical a −62,74 m/s e a incidência a 1,44°. O avião ainda indica 113,15 KIAS. A componente horizontal fica abaixo de 1 m/s por 0,083 s e volta a 22,04 m/s aos 13,008 s. O ensaio de vento exige que o caso em ar calmo passe por essa região com velocidade horizontal inferior a 2 m/s, vertical inferior a −55 m/s e sem indicação de estol.

A medição de câmera e as comparações de desenvolvimento abaixo registram as versões anteriores do modelo. Para reproduzir os extremos atuais, use a matriz acima, o ensaio de [empenagem](empenagem.md) e os quatro [exemplos gravados](cenarios.md) com `pt-sdv/5`.

Conferimos a câmera em uma bancada adicional sem renderização. Repetimos cinco manobras manuais sem câmera, na externa a 30, 60 e 120 Hz e na cabine a 60 Hz. As assinaturas por passo de posição, orientação, velocidades e danos foram idênticas entre as cinco apresentações de cada manobra. A câmera pode acentuar a impressão de queda vertical. No mergulho com pane a 105 KIAS, aos 12,858 s o avião ainda avançava 21,23 m/s na horizontal enquanto o ponto de vista externo a 60 Hz avançava 2,60 m/s na horizontal. A descida do avião era de 90,44 m/s.

Nos voos da matriz com pane, a maior variação de energia por passo nos oito segundos após o alívio foi de −0,139 J/kg em manual e −0,160 J/kg em assistido. Usamos `|v|²/2 + g y + [ω·Iω + Iₕ n (n − 2ωz)]/(2m)`, com `n` em rad/s no eixo −Z. O tensor da aeronave inclui a hélice parada em relação à fuselagem. O termo adicional representa o giro relativo e seu acoplamento à rotação da célula.

Uma extensão com 71 voos sem motor variou a duração dos comandos, a assistência e o instante de alívio, inclusive 0,10, 0,65 e 1,50 s depois do início do estol. A energia diminuiu em todos os passos dos dez segundos seguintes. Também confrontamos a variação da energia de translação mais a potencial com o trabalho da força não gravitacional dividida pela massa. Para o passo que atualiza a posição com a velocidade final, o trabalho por massa usa a velocidade média do passo e a correção `g Δvy Δt/2`. A maior diferença acumulada foi de 0,041 J/kg, arredondada para cima. Essa comparação verifica a integração nas condições do ensaio. Não avalia a precisão dos coeficientes em voo real.

## Ativação da assistência em mergulho

O caso curto parte de 85 KIAS com potência máxima em manual. Aplicamos simultaneamente 0,60 de arfagem, 0,67 de rolagem e 1 de guinada por sete segundos. Soltamos os comandos, ligamos a assistência e observamos os doze segundos seguintes. No instante da troca, a atitude de arfagem era −81,3°, a incidência 14,1°, a velocidade vertical −48,8 m/s e a indicada 90,1 KIAS. Não havia indicação de estol.

Antes do ajuste, a diferença entre a atitude de mergulho e a solicitada pelo assistente levava o profundor ao fim do curso. O limite da atitude pedida anulava parte da proteção de incidência. Em uma comparação com a mesma curva de potência, o modelo anterior voltou a indicar estol três vezes nesse caso e a carga chegou a 4,49 g.

Agora a assistência reduz gradualmente a taxa de arfagem pedida durante a descida relativa ao ar. A transição começa quando a razão entre velocidade de descida e velocidade no ar chega a 0,08 e se completa em 0,24. A influência cresce entre 8 e 24 m acima do terreno. O cálculo estima a força normal disponível pela pressão dinâmica e pela sustentação a 11°, usa como referência até 3,55 g padrão e desconta a gravidade projetada no eixo vertical do corpo. O amortecimento da empenagem entra no cálculo da deflexão. Essa estimativa orienta o comando do profundor e não impõe um limite físico à carga real. O modo manual permanece livre.

No caso curto, o treinador voltou a subir após 3,792 s, sem novo estol nem dano de asa. A carga chegou a 3,758 g, a velocidade a 119,40 KIAS e a taxa de arfagem a 30,26°/s. A soma das variações absolutas do profundor nos doze segundos após a troca foi 1,007 em unidades de comando. O curso de −1 a +1 vale duas unidades.

A bateria completa repete a transferência após cabrar a 65 KIAS e após picar, entrar em espiral, usar os comandos cruzados ou os extremos positivos a 85 KIAS. Usa os mesmos tempos da matriz e inclui o caso de pedal, todos com e sem potência. Nos doze casos, o modelo anterior registrou 26 novas entradas em estol após a troca. O atual registrou zero. Os estóis que já existiam na troca cessaram em até 1,317 s. A taxa do atuador permaneceu em até 2,7 unidades por segundo.

O teste exige ausência de nova entrada em estol, fim da indicação anterior em menos de 1,75 s, carga abaixo de 3,9 g, velocidade inferior a 163 KIAS e banco final abaixo de 3° em módulo. No caso de pedal exige ainda que o avião volte a subir em menos de sete segundos, com asas íntegras e curso acumulado do profundor abaixo de duas unidades. A saída do mergulho invertido a 85 KIAS com potência máxima ficou próxima ao limite de velocidade, com pico de 162,12 KIAS. O avião já tinha danos de asa antes da troca e só voltou a subir 6,967 s depois dela. As margens dependem do estado de entrada e da altura disponível.

## Ativação da assistência em subida íngreme

Quando o piloto aciona a assistência com o nariz muito acima da atitude desejada, o erro de atitude pode pedir uma picada que provoca novo estol, desta vez negativo. Reproduzimos a sequência a 105 KIAS em manual, com potência máxima e manche todo atrás durante 2 s. Ao soltar o manche e ligar a assistência, o treinador tinha 55,2° de arfagem, velocidade vertical de +31,01 m/s e 88,96 KIAS. O estol positivo cessava aos 2,350 s. O modelo anterior entrava em estol negativo aos 3,050 s e só saía aos 3,717 s.

O ajuste limita gradualmente o pedido de picada no profundor. Sua influência cresce entre 8 e 24 m sobre o terreno, entre 4 e 12 m/s de escoamento axial para a frente e entre 0,12 e 0,35 de razão de subida relativa ao ar. A razão usa a velocidade no ar com denominador mínimo de 12 m/s. A pressão dinâmica, a polar, a massa e a gravidade projetada estimam a taxa de arfagem disponível, com referência de carga de até 1,25 g negativos. A margem até a incidência de referência permite baixar o nariz mais depressa no início da recuperação. O ajuste não altera força, velocidade, orientação, manete nem comandos manuais.

A referência depende do manche e da componente horizontal estimada da velocidade calibrada em relação ao ar. Com pelo menos 1,10 vez a velocidade de estol de referência, vai de −14° a −5°, com −11° no centro. Abaixo de 0,60 vez essa velocidade, vai de −14° a −12°, com −13° no centro. Entre esses valores a transição é progressiva. Assim o piloto mantém alguma autoridade perto da vertical sem comprometer tanto a velocidade ao passar pelo topo. Os ângulos guiam a assistência e a incidência real pode ultrapassá-los.

| Após a troca a 105 KIAS | Antes | Agora |
| --- | ---: | ---: |
| Novas entradas em estol | 1 | 0 |
| Incidência mínima | −22,85° | −11,88° |
| Taxa de arfagem mínima | −71,47°/s | −43,57°/s |
| Carga mínima | −1,26 g | −0,81 g |
| Curso acumulado do profundor | 3,355 | 3,001 |

A bateria completa acrescenta às doze transferências anteriores sete em subida. Repete os 2 s a 105 e 120 KIAS, com e sem potência, testa dois pulsos opostos de 1 s a 120 KIAS com pane e prolonga a cabrada a 120 KIAS com potência por 3 s antes e 3 s depois da troca. Além dos critérios gerais de transferência, exige incidência acima de −16°, carga acima de −1,5 g e diferença de atitude superior a 3° ao fim dos pulsos opostos. As 19 transferências passaram sem nova entrada em estol. Os resultados das doze anteriores e os extremos da matriz original de 128 voos permaneceram iguais.

Em uma comparação adicional, observamos 12 s após cada ativação. As contagens abaixo são de entradas em estol depois da troca. Um mesmo voo pode registrar mais de uma entrada.

| Variação da transferência | Voos | Entradas negativas antes → agora | Entradas positivas antes → agora |
| --- | ---: | ---: | ---: |
| Manche solto depois de cabrar ou combinar os três eixos | 136 | 59 → 10 | 12 → 12 |
| Pulsos opostos de arfagem ou rolagem por 1 s | 64 | 27 → 0 | 4 → 4 |
| Arfagem de ±0,5 ou ±1 mantida por 3 s | 96 | 70 → 0 | 5 → 5 |

Os 136 voos combinaram os quatro valores iniciais de velocidade e os dois estados do motor com onze durações de cabrada de 1 a 10 s ou três comandos mistos de 2 e 3,5 s. As dez reentradas negativas restantes ocorreram com banco superior a 90° em módulo no instante da troca. Nas 115 transferências sem inversão, as entradas negativas caíram de 43 para zero. Ao fim dos pulsos de 1 s, a menor diferença de atitude entre cabrar e picar passou de 0,050° para 4,71°. A 120 KIAS com pane e 2 s de cabrada inicial passou de 2,58° para 4,96°. Nos comandos prolongados, a menor velocidade caiu de 19,82 para 19,35 KIAS. Em todas as comparações o atuador permaneceu dentro de 2,7 unidades por segundo. A assistência não garante a saída de um estol com pouca energia ou de uma manobra invertida.

Repetimos as transferências após 2 s de cabrada a partir de 105 e 120 KIAS nos dois estados do motor, sob vento horizontal uniforme de 12 m/s de frente, de cauda ou de cada lado. Não houve nova entrada em estol. Comparando cada voo com seu correspondente em ar calmo, a diferença na velocidade relativa ao ar ficou abaixo de 0,000086 m/s e a diferença na posição compensada pelo vento abaixo de 0,001 m.

## Limites observados

Uma extensão local à bateria variou o sinal dos comandos laterais, o instante da troca e a velocidade inicial em mais 38 voos. Incluiu os dois estados do motor e as seguintes variações.

* A 85 KIAS, inverter simultaneamente rolagem e guinada nos casos de espiral, comandos cruzados, extremos positivos e pedal.
* Repetir o pedal nos dois sentidos a 65, 105 e 120 KIAS. A 85 KIAS, mudar a duração de sete segundos para quatro, seis ou oito.
* Picar por seis segundos a partir de 65, 105 e 120 KIAS antes de ativar a assistência.

Não houve indicação de estol depois de dois segundos de assistência nesses voos. Os dois mergulhos que começaram a 105 e 120 KIAS com potência máxima excederam 163 KIAS. Na ativação, o treinador já estava invertido, com 147,7 e 152,1 KIAS e dano de asa de 0,58 e 0,62 na escala do jogo. Os picos chegaram a 164,3 e 165,8 KIAS, respectivamente. A assistência usa os comandos aerodinâmicos disponíveis e mantém a manete escolhida. Ela não garante que seja possível recuperar uma aeronave avariada a tempo ou dentro dos limites estruturais.

## Apêndice — assumir o comando perto da inversão

Ao passar pelo topo de uma cabrada, a atitude do avião e a direção da velocidade podem estar em lados diferentes da vertical. De dorso, puxar o manche pode baixar o nariz. A hipótese era que a assistência, ao tentar nivelar a atitude, em alguns casos pedia ao profundor uma picada contrária à curvatura da trajetória. O critério de sucesso foi reduzir novas entradas em estol com o manche solto, conservar a resposta aos dois sentidos do manche e verificar separadamente os casos em que o aviso volta ao sair de velocidade muito baixa.

A correção usa a projeção vertical da normal ao vento relativo no plano longitudinal. Com `U = −v.z`, `W = −v.y` e `S = v.x` no referencial do avião, a incidência é `atan2(W, U)`. A estimativa da taxa com que a velocidade gira nesse plano usa a força local do passo anterior, a gravidade projetada e os termos de rotação que dependem da derrapagem.

```text
ay = Fy / massa − gravidade × base.y.y − ωz × S
az = Fz / massa − gravidade × base.z.y + ωy × S
taxa = (U × ay − W × az) / max(25 m²/s², U² + W²)
```

A influência aumenta quando a projeção da normal cai de 0,10 para 0,04. A estimativa perde peso perto do solo, com pouco escoamento axial, ao voltar à posição normal ou quando a velocidade lateral passa de 25% a 50% da velocidade no ar. A aproximação despreza a variação do vento no passo. O valor usado da taxa fica entre −0,70 e 0,65 rad/s. Esses limites se aplicam apenas à estimativa para o profundor. A rotação, a atitude e a velocidade continuam a resultar dos momentos e das forças.

Com o manche solto, o limite inferior de incidência pedido ao profundor usa o menor valor entre 6° e a referência calculada para 70% do peso. Picar leva a referência até −11° e cabrar a eleva em até 3°. O atuador conserva o limite de 2,7 unidades por segundo. O piloto em modo manual não passa por esse cálculo.

### Comparação com a assistência anterior

Repetimos os 136 voos com o manche solto descritos acima. A contagem distingue o sinal da incidência no instante em que o aviso de estol é ativado. A primeira linha detalha um subconjunto da segunda. As demais baterias variam os comandos e podem repetir condições anteriores.

| Bateria | Voos | Entradas negativas antes → depois | Entradas positivas antes → depois |
| --- | ---: | ---: | ---: |
| Já invertido ao transferir, banco em módulo acima de 90° | 21 | 10 → 6 | 5 → 2 |
| Todas as transferências com manche solto | 136 | 10 → 6 | 12 → 9 |
| Cabrar por 3 a 5 s ou cruzar comandos nos dois sentidos, a 105 ou 120 KIAS | 44 | 20 → 5 | 14 → 8 |
| Pulsos opostos de 1 s após 4 s de cabrada ou 3,5 s de comandos cruzados | 32 | 20 → 5 | 16 → 9 |

Nas 21 inversões, o maior período contínuo de aviso caiu de 2,492 para 1,925 s. A menor velocidade indicada passou de 5,29 para 6,33 KIAS, a menor carga de −1,30 para −0,37 g e a maior permaneceu em 3,94 g. As oito entradas restantes apareceram entre 18,007 e 18,101 KCAS, ao acelerar com incidência em módulo acima de 37°. O aviso só fica ativo acima de 18 KCAS. Assim, ele pode reaparecer sem que a asa tenha recuperado o escoamento durante a interrupção. O limiar, a polar e a histerese do aviso permaneceram iguais.

Na cabrada de 4 s a partir de 120 KIAS com potência máxima, as duas novas entradas desapareceram e a velocidade mínima cresceu de 10,41 para 24,94 KIAS. A carga máxima aumentou de 2,41 para 2,98 g. A partir de 105 KIAS, com o mesmo comando, a velocidade mínima caiu de 9,28 para 6,33 KIAS e uma das duas entradas permaneceu. O curso acumulado médio nas inversões caiu de 4,39 para 3,37, mas o máximo subiu de 6,64 para 7,53. A assistência não garante reserva de energia no topo.

### Regressão

`maneuver_audit.gd` inclui no ensaio curto a transferência após 4 s de cabrada a 120 KIAS. O completo agora verifica 25 transferências. Acrescenta a cabrada de 5 s, dois pulsos opostos após a de 4 s e comandos cruzados de 3,5 s a 105 KIAS com pane ou 120 KIAS com potência. Exige que o avião já esteja invertido e em estol na troca, que o aviso cesse em menos de 1,75 s e que não volte nos 12 s observados. Nos pulsos de dorso, cabrar precisa deixar o nariz pelo menos 8° abaixo do resultado de picar após 1 s.

As 25 transferências passaram. Os extremos da matriz original de 128 voos permaneceram iguais. Na espiral a 85 KIAS com potência, o aviso inicial terminou nos mesmos 0,592 s e o pico passou de 100,95 para 100,87 KIAS. Em uma verificação adicional, 24 mergulhos e manobras de pedal mantiveram a mesma sequência de estados de movimento e comandos. Os quatro voos distribuídos reproduziram os 1.146 pontos de controle e os quatro estados finais sem diferenças.

## Apêndice — perda da asa antes da integração do passo

Uma avaria manual ou a passagem de um meteorito pode soltar a asa antes de começar a integração das forças contínuas. Nesses casos a velocidade medida no novo centro de massa inclui o efeito da rotação. A hipótese era que, ao iniciar a medição tarde demais, a caixa-preta contava a troca do ponto observado como impulso externo e deixava de identificar a peça.

O teste `force_interval.gd` grava dois voos livres na partida aérea 1, a 1.400 m sobre o terreno e 85 KIAS, em modo manual. Reproduz o estado anterior, a perda da asa esquerda e o passo seguinte. Os valores da tabela são módulos de vetores de variação de velocidade em m/s.

| Caso | Passo da perda | Impulso externo por unidade de massa | Troca do centro observado | Reação da separação |
| --- | ---: | ---: | ---: | ---: |
| Quarta colisão com ave | 121 | 0,000000 | 0,409936 | 0,0000011 |
| Meteorito de 8 kg | 163 | 0,247657 | 0,181850 | 0,0000013 |

* Com ar padrão e rolagem de 0,18, o teste aciona a colisão com ave antes dos passos 22, 54, 87 e 121. Esse evento aplica dano sem impulso direto. A velocidade adicional esperada vem da rotação anterior ao desprendimento aplicada à diferença entre os dois centros.
* Com o manche solto, o teste lança o meteorito antes do passo 121, sem deslocar a mira. A atmosfera usa 30.000 Pa e 290 K a 1.550 m de referência, com gravidade de 9,80665 m/s². O impulso externo esperado é a perda de quantidade de movimento da pedra dividida pela massa do avião antes do choque.

Em ambos os casos a asa levou cerca de 129,21 kg com o combustível. A máscara de separações valeu 1 no passo da ruptura e voltou a zero no seguinte. O erro aceito nas verificações vetoriais é 0,00002 m/s. Na colisão com o meteorito, somar os vetores antes de distinguir suas causas produzia uma única parcela externa de 0,07515 m/s, pois as componentes se opõem parcialmente.

## Apêndice — subida quase vertical a 105 KIAS

A tabela de inversões acima descreve a assistência antes deste ajuste. Para investigar a mínima de **6,33 KIAS**, repetimos a cabrada de 4 s a 105 KIAS, com potência máxima, sem vento, a 1.400 m do solo. Aos 4 s soltamos o manche e ativamos a assistência por 12 s. A hipótese era que insistir em incidência positiva ao sair do dorso atrasava a recuperação da velocidade horizontal perto do topo.

Na transferência, o avião ainda subia a 30,81 m/s com 7,94 m/s na horizontal. No segundo seguinte, a força transversal do ar contribuiu com +6,47 m/s no eixo Z, opondo-se ao movimento inicial para −Z. Aos 5,067 s, com apenas 1,39 m/s na horizontal, a subida ainda era de 22,34 m/s. A rapidez total só chegou ao mínimo 2,48 s depois, quando o avião já tinha ganho 57,36 m desde a troca.

| Medida após a troca | Antes | Depois |
| --- | ---: | ---: |
| Mínima horizontal aos 5,067 s | 1,433 m/s | 1,392 m/s |
| Velocidade indicada mínima | 6,33 KIAS | 7,93 KIAS |
| Rapidez mínima no ar | 4,10 m/s | 5,14 m/s |
| Instante da mínima indicada | 7,617 s | 7,550 s |
| Horizontal nesse instante | 4,06 m/s | 5,08 m/s |
| Faixa de incidência | −15,79° a 75,27° | −15,27° a 60,93° |
| Carga máxima | 2,77 g | 2,65 g |
| Maior descida em relação à altitude da troca | 114,58 m | 107,06 m |
| Curso acumulado do profundor | 7,29 | 6,57 |

Com o ajuste, o critério aerodinâmico local voltou a indicar estol aos 7,442 s, ainda a 9,09 KCAS. Na aceleração o aviso retornou aos 8,583 s, a 18,10 KCAS e 60,45° de ataque. Cessou aos 10,100 s. A indicação só funciona acima de 18 KCAS. O retorno do aviso nesse instante é esperado, pois a asa já tinha ultrapassado seu limite durante a passagem pelo topo.

### Resposta do profundor

Ao sair do dorso em subida quase vertical com pouca velocidade horizontal no ar, a referência inferior de incidência do assistente pode recuar até −13° com o manche solto. O comando desloca esse limite em até 1° para cada lado. Cabrar também devolve gradualmente a autoridade da referência anterior à medida que a incidência atravessa a faixa de −0,04 a +0,04 rad. A taxa calculada pelas forças continua a moderar o pedido ao profundor com incidência negativa. O piloto em manual não passa por esse cálculo.

O peso do ajuste cresce quando a velocidade vertical de subida no ar passa de 80% a 97% da rapidez no ar. A estimativa adota um denominador de pelo menos 12 m/s. A parte horizontal estimada da velocidade calibrada usa o cosseno da inclinação assim obtida. A correção diminui quando essa parte passa de 8% a 13% da velocidade de estol de referência. Exige também que as projeções verticais das normais da aeronave e do escoamento longitudinal voltem a ser positivas. Os pesos crescem de 0 a 0,04 e de 0,04 a 0,05, respectivamente.

### Verificação da energia

Entre 4,000 e 7,550 s a energia cinética de translação caiu 493,03 J/kg e a potencial aumentou 562,49 J/kg. O saldo de +69,46 J/kg acompanha o trabalho específico da tração (+94,13), das componentes paralela (−23,65) e transversal (+0,22) do ar e a diferença da integração da altura (−1,23). Resta cerca de −0,01 J/kg de arredondamento acumulado. Para calcular o trabalho de cada força, multiplicamos escalarmente seu incremento de velocidade pela velocidade média do passo. A força transversal é perpendicular à velocidade inicial, por isso aparece uma pequena parcela ao usar a média. A altura usa a velocidade final do passo.

Ao incluir a rotação da célula e da hélice, a variação de energia mecânica foi de +66,17 J/kg. O trabalho disponível no eixo no mesmo trecho foi de 281,93 J/kg. Com pane do motor aplicada aos 4 s, a energia mecânica diminuiu em todos os passos dos 12 s seguintes. A menor perda foi de 0,00578 J/kg em um passo. O erro máximo do balanço vetorial de velocidade ficou abaixo de 0,000003 m/s por passo nas duas condições. Os resultados testam a coerência da integração e a tendência de dissipação. A eficiência e a polar em escoamento reverso ainda dependem de calibração experimental.

### Casos vizinhos e limites

A bateria de 136 transferências com manche solto mudou apenas no caso de 105 KIAS e 4 s. Nos 44 ensaios de inversão, o outro caso alterado foi o de 120 KIAS, com pane desde o início e 3,5 s de cabrada. A mínima passou de 8,30 para 8,23 KIAS. Em 24 mergulhos e 16 espirais as sequências de movimento e comandos permaneceram idênticas.

Em bancada, testamos ainda as velocidades iniciais de 104,5, 105 e 105,5 KIAS com o manche puxado durante 464 a 503 passos, variando um passo por vez. Nas 120 trocas com manche solto, a média das velocidades mínimas passou de 6,31 para 6,81 KIAS. A contagem de reativações passou de 168 para 122, sem aumentar em nenhum voo. A menor velocidade observada ainda foi de 0,74 KIAS. Em um caso a mínima caiu 0,42 KIAS e em outro o aviso contínuo durou 1,23 s a mais. A recuperação em baixa energia continua sensível ao instante em que se solta o manche.

Para testar a sensibilidade numérica da cabrada de 4 s a 105 KIAS, dividimos o passo em dois e em quatro numa cópia de bancada. A mínima anterior deu 6,33, 7,67 e 8,09 KIAS, respectivamente para 120, 240 e 480 Hz. A atual deu 7,93, 8,43 e 8,62 KIAS. O jogo permanece em 120 Hz. A diferença entre os passos recomenda cautela na interpretação de décimos de nó junto ao topo.

Com pulsos opostos de 1 s depois da cabrada de 4 s a 105 KIAS, a separação entre as atitudes de arfagem ao fim do pulso aumentou de 1,34° para 1,46°. As mínimas passaram de 5,79 para 6,99 KIAS ao cabrar e de 7,90 para 8,36 KIAS ao picar. Com os comandos mantidos por 3 s, a separação ao fim caiu de 18,44° para 10,00°. A assistência modera a manobra sustentada nessa faixa. Em quatro trajetórias de recuperação, 14.070 avaliações do pedido ao profundor com o manche em 21 posições preservaram a ordem dos comandos.

O ensaio completo de [manobras](../game/tests/maneuver_audit.gd) mantém as 25 trocas anteriores e acrescenta a recuperação de 105 KIAS com o retorno do aviso e o par de pulsos de 1 s. As 583 verificações passaram. Os quatro exemplos mantiveram os 1.146 pontos de controle e os estados finais.
