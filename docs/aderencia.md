# Frenagem e controle lateral na chuva

A tempestade altera a força que os pneus conseguem transmitir ao pavimento e à grama. O efeito aumenta com a velocidade. O piloto precisa de mais espaço para parar e, ao frear forte, tem menos força lateral disponível para alinhar o avião. Em um ensaio sem vento a partir de 25 m/s, a chuva acrescentou **20,6 m no pavimento e 29,5 m na grama**.

## Hipóteses e referências

Os ensaios de [frenagem da NASA Langley](https://ntrs.nasa.gov/citations/19720016364) identificaram dependência da velocidade, do tipo de pneu e da condição da pista. Os testes de [forças laterais com e sem frenagem](https://ntrs.nasa.gov/citations/19730012331) também variaram velocidade, ângulo de deriva e umidade. Em [outro conjunto de pneus](https://ntrs.nasa.gov/citations/19750004867), o desenho da banda de rodagem influenciou a resposta. O modelo do jogo simplifica essas tendências numa curva suave.

A [CAA britânica, Safety Sense 09, página 15](https://www.caa.co.uk/media/wcebqozv/ssl09-caa-safety-sense-weight-balance-and-performance.pdf#page=15), distingue pavimento molhado, grama seca e grama molhada na estimativa de distância de pouso. A [Safety Sense 12, página 15](https://www.caa.co.uk/media/zrwcxzv0/caa8230_safetysense_12-strip-flying_v12.pdf#page=15), destaca a possibilidade de grama curta e úmida muito escorregadia. Esses documentos orientaram a escolha das condições de jogo. Seus fatores operacionais incluem margens e não equivalem a coeficientes de pneus nem a uma previsão da corrida isolada após o toque.

O treinador fictício usa **estimativas de jogo**. O modelo não resolve profundidade de água, sulcos, pressão e rotação do pneu, travamento de rodas, drenagem nem hidroplanagem. Não oferece desempenho certificado ou dados para planejar um voo real.

## Modelo de contato

Em [contact.gd](../game/sim/contact.gd), a função de apoio consulta `env.get(&"weather")` uma vez por passo quando o CG está a até 3,2 m do terreno. O valor 2 indica tempestade. Com clima 0, 1 ou propriedade ausente, preserva-se a curva seca. A consulta permite mudança de clima durante a corrida. A transição entre seco e molhado é imediata. Terra exposta e água conservam os modelos anteriores, sem simulação de lama.

Cada roda usa a velocidade local do ponto de contato, incluindo a rotação do avião. As projeções no plano do piso são a velocidade longitudinal `u` e a lateral `v` em m/s. A roda de nariz considera também o esterçamento. A velocidade do vento atua pela aerodinâmica e não entra na velocidade dos pneus.

~~~text
s² = u² + v²
L = s² / (s² + 15²)
μ = μ_seco × fator
~~~

| Superfície | μ seco | Fator sob chuva | Resistência de rolagem |
|---|---:|---|---:|
| Pavimento | 0,74 | 1 − 0,45 L | 0,022 |
| Grama | 0,44 | 0,92 − 0,37 L | 0,046 |
| Terra | 0,57 | 1 | 0,073 |

A velocidade de 15 m/s marca metade da variação do fator. O pavimento recupera quase toda a aderência em táxi lento. A grama conserva uma redução de 8% mesmo a baixa velocidade. As duas curvas tendem a 55% da aderência seca de cada superfície em alta velocidade. A primeira calibração de grama deixava o avião derivar 12,43 m sem correção no teste lateral. O ajuste final reduziu a perda em baixa e média velocidade para conservar uma margem de direção.

A demanda longitudinal é `(rolagem + 0,73 μ freio + 0,24 dano) tanh(u/0,42)`. A lateral é `μ tanh(v/max(0,51, 0,15 |u|))`. A soma vetorial das duas demandas é limitada em módulo a `μ`, multiplicada pela reação normal e aplicada no sentido oposto ao movimento. A força normal de mola e amortecedor, a resistência de rolagem livre e a regra de afundamento do garfo em solo fofo permanecem como antes. Frear não soma uma segunda reserva de força lateral.

## Ensaios reproduzíveis

Execute na raiz do projeto. A opção `perf` acrescenta uma medição de custo. Os dois últimos testes usam o cenário já importado no Godot.

~~~powershell
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/sim_wet.gd -- perf
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/sim_routes.gd -- populated
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/gameplay_routes.gd -- populated 5
~~~

Em [sim_wet.gd](../game/tests/sim_wet.gd), a bancada parte de uma atitude nivelada no solo, com tanque cheio, vento nulo, flaps recolhidos, motor inoperante e freios principais a 100%. Cada par de ensaios começa com a mesma velocidade horizontal. O teste mede a distância longitudinal até a velocidade de solo ficar abaixo de 0,25 nó. Cada passo dura 1/120 s. Mais dois segundos com os freios aplicados verificam se o avião permanece parado.

| Piso | Velocidade inicial | Distância seca | Distância molhada | Acréscimo | Passos seco / molhado |
|---|---:|---:|---:|---:|---:|
| Pavimento | 2 m/s | 0,667 m | 0,668 m | 0,2% | 84 / 84 |
| Pavimento | 15 m/s | 37,798 m | 41,745 m | 10,4% | 614 / 657 |
| Pavimento | 25 m/s | 101,915 m | 122,485 m | 20,2% | 1.000 / 1.141 |
| Pavimento | 30 m/s | 144,293 m | 179,305 m | 24,3% | 1.185 / 1.389 |
| Grama | 2 m/s | 0,892 m | 0,946 m | 6,1% | 110 / 117 |
| Grama | 15 m/s | 49,260 m | 56,444 m | 14,6% | 799 / 892 |
| Grama | 25 m/s | 133,273 m | 162,798 m | 22,2% | 1.304 / 1.530 |
| Grama | 30 m/s | 189,210 m | 236,364 m | 24,9% | 1.549 / 1.851 |

O critério pede aumento de 10% a 65% a 25 m/s e menos de 2% a 2 m/s no pavimento. Quando a tempestade começa depois de 120 passos, a parada precisa ficar entre os extremos seco e molhado. A verificação de danos aceita apenas valores numericamente nulos segundo `is_zero_approx` do Godot. Na grama seca a 2 m/s, a reação anterior do garfo já produzia uma fração residual de dano de 7,6 × 10⁻¹¹.

### Deriva

A bancada acrescentou 2 m/s para o lado aos 25 m/s longitudinais. O teste se repete em espelho e com correção de leme a cada 0,1 s. O controle limita o pedal a metade do curso. O desvio sem correção deve ficar abaixo de 12 m e o rumo deve variar menos de 15°. Com correção, o desvio deve cair pelo menos pela metade e ficar abaixo de 4 m.

| Piso | Desvio seco sem correção | Desvio molhado sem correção | Desvio molhado com correção |
|---|---:|---:|---:|
| Pavimento | 7,20 m | 8,59 m | 1,91 m |
| Grama | 9,43 m | 11,88 m | 2,76 m |

No primeiro instante sobre pavimento, a força longitudinal caiu de 4.966 para 3.403 N e a lateral em módulo de 4.096 para 2.738 N. A reação vertical permaneceu em 11.343 N. O ensaio também verifica o limite vetorial do atrito combinado e a simetria ao inverter a velocidade.

### Tempestade e desempenho

Na missão 5, o [piloto virtual](../game/tests/gameplay_routes.gd) usa os comandos do jogo e corrige o rumo conforme o estado do avião. A comparação manteve a mesma tempestade, o mesmo piloto e o mesmo toque em X = 3,8 m, Z = 168,3 m, com descida de 255 pés/min. Ao ativar a perda de aderência, a corrida aumentou de 133,7 para 165,8 m. O desvio máximo passou de 4,44 para 4,86 m e a missão completa de 9.156 para 9.347 passos. O piloto parou na pista sem avarias. As onze rotas com vegetação, as alternativas e os seis voos da [bancada regional](../game/tests/sim_routes.gd) passaram sem mudar os critérios de aceitação.

O microteste de custo alterna clima seco e molhado a 25 m/s longitudinais e 1 m/s lateral. Após aquecimento, mede 2.000 lotes de oito chamadas à rotina de apoio por condição, sem avançar o avião. Em uma execução do editor Godot 4.8 no Windows sem renderização, o custo mediano por chamada foi 13,00 µs a seco e 13,25 µs molhado. O percentil 95 dos lotes por chamada foi 25,88 e 26,50 µs, respectivamente. Esses valores variam com a carga do sistema. O teste de contagem confirmou uma consulta ao clima por passo em solo e nenhuma pela rotina dos pneus durante os 120 passos de voo a 100 m.
