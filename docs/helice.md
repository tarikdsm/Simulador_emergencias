# Hélice, torque e rotação

O treinador fictício tem motor a pistão e hélice de passo fixo no mesmo eixo. O objetivo é fazer a rotação responder à carga do ar e à potência efetivamente disponível, mantendo o voo em 120 Hz, os comandos acessíveis e as rotas do jogo. As medições são do simulador. Os parâmetros não descrevem um conjunto certificado de motor e hélice.

## O que mudou

Na versão 88518c7, a tração dependia da potência filtrada e da velocidade, enquanto a rotação perseguia uma meta calculada separadamente. Com `Flight.dynamic_propulsion` verdadeiro, o estado integrado é a própria rotação. Ao cortar a alimentação, a combustão cessa, mas a energia cinética ainda pode sustentar tração por instantes. Depois, o ar pode manter o eixo girando e o avião sente arrasto. Se a hélice ou o motor se desprender, a próxima avaliação já zera tração, sopro, torque e precessão. A imersão da cabine também interrompe a propulsão aérea.

Em voo manual o jogador controla as superfícies diretamente. No assistido, a compensação dos ailerons usa o momento de rolagem da hélice. O assistente de arfagem estima o que acontecerá com a tração em 0,35 s para não pedir uma subida baseada apenas na rotação residual. Extrapola a tendência da admissão por 0,25 s, limitada a 0,4 por segundo, e interrompe a projeção se o torque líquido mudar de sinal. A projeção só muda a referência para o profundor. As forças, os momentos e os instrumentos sempre usam a rotação integrada.

## Modelo e hipóteses

As definições de [desempenho de hélices do MIT](https://web.mit.edu/16.unified/www/SPRING/propulsion/notes/node86.html) e o [modelo de hélice do JSBSim](https://github.com/JSBSim-Team/jsbsim/blob/3b25f25e49b42d0489c04ac805674fc1450ca579/src/models/propulsion/FGPropeller.cpp) orientaram a formulação. Os polinômios e parâmetros abaixo foram desenvolvidos para o jogo. Os sinais de reação, rolagem, guinada e precessão seguem a convenção de hélice descrita no capítulo 5 do [Pilot’s Handbook of Aeronautical Knowledge, FAA](https://www.faa.gov/sites/faa.gov/files/FAA-H-8083-25C.pdf#page=128).

* O diâmetro D é 1,9304 m. A potência nominal de 180 hp a 2.700 rpm implica 474,7 N·m. Os valores de diâmetro, potência, rotação, faixa estática e cruzeiro vêm do [manual Cessna 172S Nav III, seções 1, 2 e 5, figura 5-8](https://storage.googleapis.com/bravosite-assets/POH/Cessna-172S-G1000-POH.pdf). A inércia equivalente de 1,45 kg·m² é uma hipótese de resposta, sem identificação de uma peça real.
* Seja `V = −v_local.z`, `n = rpm/60`, `s = V/D` e `J = s/n`. Para a densidade do ar ρ, a tração é `T = ρ n² D⁴ Ct`, o torque resistente das pás é `Qp = ρ n² D⁵ Cp / (2π)` e a potência absorvida é `2πn Qp`. O avanço considera a velocidade do ar relativa ao avião. O avanço é assinado desde a alfa 0.3. Para V negativo, a hipótese de disco resistente usa `Ct = 0,09408 − 0,002 J + 0,0423 J²` e `Cp = 0,05921 + 0,020 J²`. Retiramos da esteira propulsiva a parcela de tração do disco parado. Variação de passo, compressibilidade nas pontas e distribuição radial nas pás ficam fora desse modelo.
* Para `0 ≤ J ≤ 0,8` usamos `Ct = 0,09408 − 0,002 J − 0,0888 J²` e `Cp = 0,05921 − 0,02565 J²`. A calibração usa 2.350 rpm e aproximadamente 2.455 N estáticos, a subida a 74 KIAS e o equilíbrio próximo de 126 KTAS. A tração estática é uma hipótese de ajuste da corrida do jogo. A faixa de 2.300 a 2.400 rpm é publicada no manual.
* Com avanço maior, a interpolação cúbica de Hermite em `λ = 1/J` usa os coeficientes `Kt = Ct/J²` e `Kp = Cp/J²`. Em λ igual a 0,95 o par é (−0,022, 0,026). Em 0,80 é (−0,0423, −0,0315). Acima de 1,25 a função e a inclinação coincidem com os polinômios de tração. Abaixo de 0,80 mantemos Kt constante e acrescentamos `−0,004 (0,80 − λ)²` a Kp. O valor de Kt recupera aproximadamente o arrasto de hélice em autorrotação usado no planeio anterior. Esta extensão permite torque aerodinâmico negativo e evita dividir pela rotação ao parar.
* A admissão efetiva `p` acompanha o pedido de potência com constante de tempo de 0,10 s quando o motor funciona. Combustível, mistura, bomba, ignição, incêndio, avarias e limite de potência continuam no circuito de alimentação. O torque líquido interpola a marcha lenta e o nominal por `p + k p(1−p)`, com k variando suavemente de −0,02 a 0,11 entre 10% e 34% de admissão. Escalamos o resultado por `(ρ/1,225)^1,1`. A marcha lenta tem 40 N·m e aproxima potência constante abaixo de 681 rpm, limitada a 80 N·m.
* Para a borboleta quase fechada, uma perda de bombeamento de até `5 max(0, n−11,35)` N·m se reduz suavemente a zero aos 12% de admissão. Com a combustão interrompida, compressão e atrito retiram `37+n` N·m, mais até 12 N·m nas proximidades da parada. O motor de partida fornece torque líquido até cerca de 260 rpm. Esses números são hipóteses de jogo. O consumo usa potência filtrada e densidade. Os [limites de alimentação, trabalho e rotação](motores.md) aplicados a partir da alfa 0.3 evitam extrapolar uma curva de voo normal para combinações arbitrárias de motor, diâmetro e atmosfera. O torque calculado acima de 45 voltas por segundo perde mais `0,25 (n−45)²` N·m na configuração de referência. A versão alternativa do motor multiplica a vazão e o torque pela mesma razão de potência nominal.
* O passo explícito é `n' = n + Δt (Qmotor − Qp) / (2π I)`, com Δt de 1/120 s. Limitamos numericamente a faixa a 0–4.200 rpm. O limite superior evita divergência fora do envelope e não representa uma faixa permitida de operação. Na inicialização, três iterações corrigem a força normal da hélice e a carga adicional da cauda pela deflexão dos flapes. A partida usa bisseção para encontrar o regime e a posição da manete. A integração normal dispensa essas buscas.
* No eixo unitário dianteiro `e`, o momento aplicado à célula é `−e [Qmotor − Qp + b Qp] − Ω × (e 2π I n)`. O primeiro termo inclui o transitório da rotação. O fator b aproxima a parcela da reação aerodinâmica que resta após compensação pela instalação e pela esteira. Começa em 0,30 em baixa velocidade e cai até 0,027 a 62 m/s. O rotor parado usa resistência axial, com transmissão da parcela de esteira crescendo suavemente até 360 rpm. A assimetria de guinada e o sopro sobre a cauda continuam proporcionais à tração positiva.
* Perto do repouso a resistência das rodas pode equilibrar a tração de marcha lenta, limitada pela aderência disponível. O termo desaparece a 0,18 m/s. Os ensaios de aderência e de posição de referência do trem começam com motor e hélice parados para separar esses efeitos. Os ensaios novos medem a transferência de carga com a hélice girando e após um corte em corrida.

## Ensaios reproduzíveis

Executar no PowerShell, a partir da raiz. Os dois testes de bancada independem da cena. As rotas povoadas requerem os recursos já importados. O perfil de distribuição exporta dois projetos mínimos no cache.

```powershell
$godot = ".\.engine\Godot_v4.8-stable_win64_console.exe"
& $godot --headless --path game --script res://tests/sim_shaft.gd
& $godot --headless --path game --script res://tests/sim_propulsion.gd
& $godot --headless --path game --script res://tests/sim_shaft.gd -- perf
& $godot --headless --path game --script res://tests/sim_validation.gd
& $godot --headless --path game --script res://tests/sim_routes.gd
& $godot --headless --path game --script res://tests/gameplay_routes.gd -- populated
& .\game\tests\sim_benchmark.ps1 -Baseline 88518c7 -Runs 3
```

O [diagnóstico em voo manual](resposta.md) aceita `-- csv legacy` para reproduzir as curvas anteriores. Para uma comparação por código, configure `f.dynamic_propulsion = false` antes de `f.reset(...)`. A opção anterior restaura as leis antigas de tração, comando, rotação e contato inicial. A caixa-preta captura automaticamente a opção, a rotação e a tendência da admissão.

### Forças, torque e solo

O mapa foi percorrido em 20.022 combinações de 0 a 4.200 rpm, 0 a 140 m/s e duas densidades. Verificamos que `2πn Qp − T V ≥ 0` com folga numérica de 0,001 W, inclusive quando o ar entrega potência ao eixo. A menor diferença foi 0 W e a maior eficiência propulsiva foi 0,743. A inversão da tração em seis velocidades e 21 posições da manete apresentou erro máximo de 0,00000027 em posição normalizada. O teste também verifica continuidade nas emendas, monotonicidade, impulso angular, sentido da precessão, rotação com bomba desligada, limite parcial, partida, corte, imersão e desprendimento em ensaio complementar.

No solo ao nível do mar, o degrau de marcha lenta até aceleração plena parte de 682 rpm e estabiliza em 2.350 rpm e 2.455 N. Atinge 50% da variação em 0,45 s e 90% em 1,11 s. Na partida com o eixo parado, o motor alcança 742 rpm após 2 s. A 750 m, a marcha lenta gera 191 N. O equilíbrio de forças e momentos com a geometria do trem prevê 3,456 mm adicionais na mola dianteira e a simulação mede 3,503 mm, dentro de 0,15 mm.

O controle simplificado de partida inclui uma pequena abertura da admissão. O [manual de referência, seção 4](https://storage.googleapis.com/bravosite-assets/POH/Cessna-172S-G1000-POH.pdf#page=113) descreve o uso da manete na partida. No jogo, o motor demorava a se estabilizar com a manete fechada e chegava a 575 rpm em dois segundos. Com o avião no solo abaixo de três nós, o botão de partida agora pede ao menos 12% de abertura por até 1,35 s após pegar, com redução gradual nos últimos 0,63 s. Esses números são ajustes da jogabilidade. A manete continua na posição escolhida pelo piloto. Cortes de alimentação, falhas e o limite de potência continuam valendo. Uma religação em voo não recebe essa abertura.

O corte em corrida a 25 m/s com os dois freios acionados muda o momento de rolagem efetivo de +132 para −375 N·m e inverte a diferença de compressão das pernas principais. O critério exige inversão de sinal, parada sem acidente e desvio lateral abaixo de 8 m. Na pista seca, a deriva máxima em relação à direção no corte foi 0,73 m e a distância até parar foi 107,61 m. Na chuva, foram 0,72 m e 130,03 m. O vento dessa bancada é nulo.

### Cruzeiro

A bancada ajusta a manete para nivelar a trajetória por 35 s, com massa constante. As metas são erros inferiores a 0,5 nó, 8 pés/min, 130 rpm, 7 pontos percentuais de potência e 1,5 galão americano por hora. A tabela usa **jogo / referência**. Os ensaios comparam o consumo simplificado do jogo na mistura padrão ao manual com mistura empobrecida, portanto servem só para indicar a ordem de grandeza.

| Altitude, pés | KTAS | rpm | Potência no eixo, % | US gal/h |
|---:|---:|---:|---:|---:|
| 2.000 | 90,16 / 90 | 2.091 / 2.100 | 45,94 / 44 | 7,47 / 6,6 |
| 2.000 | 104,13 / 104 | 2.310 / 2.300 | 60,40 / 57 | 8,99 / 8,1 |
| 2.000 | 115,09 / 115 | 2.503 / 2.500 | 75,91 / 73 | 10,56 / 9,9 |
| 4.000 | 109,13 / 109 | 2.411 / 2.400 | 64,57 / 61 | 9,39 / 8,5 |
| 6.000 | 101,17 / 101 | 2.301 / 2.300 | 53,67 / 51 | 8,25 / 7,4 |
| 6.000 | 119,11 / 119 | 2.602 / 2.600 | 75,81 / 73 | 10,49 / 9,9 |

O maior desvio de rotação foi 11,4 rpm. Em todos os pontos, a potência calculada ficou acima da referência, entre 1,94 e 3,57 pontos percentuais. O consumo ficou acima por 0,59 a 0,89 galão americano por hora. Essa coerência de regime não valida os transitórios nem o consumo de uma aeronave real.

### Comparação de voo

| Medida | Versão 88518c7 | Eixo dinâmico |
|---|---:|---:|
| Subida a 74 KIAS, pés/min | 736,1 | 748,0 |
| Máxima no ensaio de nível, KTAS | 126,33 | 126,33 |
| Planeio assistido a 68,29 KIAS, m/m | 9,375 | 9,382 |
| Planeio manual, m/m | 9,352 | 9,352 |
| Corrida de decolagem com flapes a 10°, m | 285,3 | 283,4 |
| Distância até 50 pés, m | 494,8 | 491,7 |
| Corrida de pouso com flapes a 30°, m | 179,37 | 179,19 |
| Fim da reserva de 0,03135 L, s | 5,000 | 5,017 |

Nas rotas de referência com o cenário povoado, os onze voos de `gameplay_routes` e suas seis alternativas passaram. A missão 5 tocou a 191 pés/min sem danos, a 238 m ao sul do centro da pista. A missão 8, com a asa esquerda avariada, tocou a 461 pés/min e teve desvio lateral máximo de 9,01 m após o toque, frente ao critério de 12 m. O ensaio separado de aproximação com vento em `sim_routes` tocou a 412 pés/min. As diferenças entre esses dois ensaios de vento decorrem dos comandos distintos. Também passaram as rotas do lago e do desvio, a interrupção da decolagem, o meteorito, o granizo e a microexplosão. A caixa-preta e os fragmentos foram testados com as mesmas entradas das respectivas suítes.

O caso de corte em voo de `sim_propulsion` chegou a 1.048 rpm em autorrotação e −275 N de tração após 3 s. Nos quatro casos de desprendimento de motor ou hélice, a tração já era zero na primeira avaliação após a separação. Danos parciais reduzem a potência pelo modelo de integridade existente. Não há flexão, perda de massa nem cálculo aerodinâmico individual de cada pá.

Comandos de voo idênticos podem levar a posições diferentes entre as duas versões, especialmente após reduzir potência e em rajadas. As medições cobrem os casos automatizados, sem garantir sucesso para qualquer comando do jogador.

### Custo de CPU

O perfil de distribuição para Windows x86-64 usou Godot 4.8, sem renderização, com três pares de execuções em ordem alternada. A tabela apresenta a mediana dos percentis das três execuções, em microssegundos por passo de 120 Hz, com 7.200 amostras por cenário e execução. A preparação do estado inicial, incluindo a busca de equilíbrio, fica fora da janela medida. A comparação usa o mesmo roteiro e a mesma qualidade. As trajetórias diferem quando a propulsão interfere no movimento.

| Cenário | p50 anterior | p50 dinâmico | p95 anterior | p95 dinâmico | Diferença p95 |
|---|---:|---:|---:|---:|---:|
| Curva em voo | 78 | 88 | 106 | 135 | +29 |
| Corrida na pista | 149 | 150 | 193 | 202 | +9 |
| Capotagem | 297 | 279 | 474 | 443 | −31 |
| Choque da asa, 48 passos | 201 | 195 | 309 | 289 | −20 |
| Primeiro impacto da asa | 319 | 311 | 436 | 433 | −3 |
| Primeiro impacto do nariz | 438 | 442 | 579 | 650 | +71 |
| Choque do nariz, 48 passos | 439 | 425 | 606 | 605 | −1 |

O maior acréscimo de p95 foi 71 µs, dentro do limite de 350 µs da bancada. No impacto do nariz o p95 dinâmico variou entre 556 e 692 µs, contra 531 a 593 µs anteriormente. A máquina era compartilhada durante a medição e pequenas diferenças, especialmente reduções, podem representar ruído. A bancada isolada não prevê FPS.

O segundo perfil, `sim_shaft.gd -- perf`, alterna a opção de hélice no mesmo processo do editor em um voo com variação de potência e corte. Após aquecimento, foram 23.040 passos por opção. A média passou de 98,0 para 112,8 µs e o p95 de 139 para 161 µs.
