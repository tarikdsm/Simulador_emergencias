# O centro de massa depois de uma ruptura

Quando uma semiasa cheia se solta, o PT-SDV perde a sustentação daquele lado e também a massa da estrutura e do combustível que saíram com ela. Na bancada com os dois tanques cheios, a perda da asa esquerda afasta o centro de massa do avião **23,13 cm para a direita**. Antes da ruptura, 48 L de água presos no vão perfurado dessa asa deslocam o centro de massa 16,80 cm na direção do furo.

O [balanço de massa](../game/sim/mass_balance.gd) representa um treinador fictício. A bancada verifica conservação, estabilidade e continuidade. A distribuição interna de massa e a resistência estrutural são hipóteses de jogo. As medidas abaixo pertencem ao simulador.

## Dois pontos de referência

[A dinâmica](../game/sim/flight.gd) mantém a origem O do desenho do avião no ponto do centro de gravidade inicial. As câmeras, instrumentos, estações flexíveis, mossas e sondas continuam usando O. As forças de contato e a aceleração do corpo usam o centro de massa instantâneo C. A orientação B leva vetores do avião para o mundo. O vetor c de O a C e a velocidade angular ω estão nos eixos do avião.

~~~text
x_C = x_O + B c
v_C = v_O + B (ω × c)
v(r) = v_O + B (ω × r)
M_C = M_O − c × F
~~~

É possível transferir massa e atualizar c sem transladar a malha. Em um passo com c constante, a translação de O é `v_C Δt + (B_antiga − B_nova)c`. Ao final, o cálculo recupera `v_O` da velocidade de C e da nova rotação. Uma força gravitacional uniforme age em C. O efeito do peso adicional na rolagem aparece quando o novo C muda os braços das reações da água, do solo e do ar. Somar um segundo torque de peso do lastro produziria uma rolagem artificial em queda livre.

## Hipóteses sobre as massas

O avião sem combustível começa com 1.012,23 kg e tensor diagonal `(2180, 2656, 1136)` kg·m². A ordem dos componentes é X, Y, Z. O eixo X positivo aponta à direita, Y para cima e −Z para frente. Os valores preservam a resposta de voo de referência. A tabela explicita as parcelas removíveis antes de qualquer deformação. A última coluna limita o deslocamento do centro mecânico por flexão no instante de ruptura. As sondas continuam acompanhando toda a deformação.

| Conjunto | kg por peça | Centro local em m | Momentos próprios em kg·m² | Deslocamento máximo em m |
|---|---:|---|---|---:|
| Semiasa | 57 | (±2,05 / 0,82 / 0,08) | (13 / 96 / 86) | 0,08 |
| Perna principal | 10 | (±1,07013 / −0,8722 / 0,34297) | 1,01 em cada eixo | 0,16 |
| Perna de nariz | 7 | (0 / −0,90146 / −1,30335) | 0,707 em cada eixo | 0,16 |
| Motor | 132 | (0 / −0,024 / −1,66) | 17,16 em cada eixo | 0,20 |
| Hélice | 10 | (0 / 0 / −2,30) | 1,45 em cada eixo | 0,75 |
| Empenagem | 24 | (0 / 0,28 / 5,04) | 17,52 em cada eixo | 0,30 |

A parcela fixa restante pesa 705,23 kg. Os 142 kg antes debitados em conjunto passam a ser motor e hélice. A concentração de massa das asas perto da raiz deixa uma distribuição fisicamente possível para a fuselagem. Usar o pivô visual das asas como centro de massa, com a inércia escalar antiga das peças, consumiria mais que todo o momento de rolagem do avião vazio. As massas dos modos flexíveis são parâmetros de vibração relativos. Somá-las à tabela contaria a estrutura duas vezes.

Os 200,6 L utilizáveis têm massa específica de 0,72 kg/L. Dois pontos equivalentes em X = ±√2,8 m, Y = Z = 0 preservam a contribuição de combustível do modelo íntegro. São posições equivalentes de balanço, abaixo dos tanques físicos da malha. Enquanto ambas as asas estão presas, consumo e vazamento são simétricos. A primeira ruptura transfere metade do combustível ainda disponível. A segunda leva o restante. O teste cobre também consumo entre rupturas. A asa solta guarda o que recebeu durante sua trajetória. O modelo despreza derramamento posterior e movimentação livre do líquido.

## Balanço de massa, momento e energia

A transferência de eixos segue a [aula 26 de Peraire e Widnall, MIT](https://ocw.mit.edu/courses/16-07-dynamics-fall-2009/dd277ec654440f4c2b5b07d6c286c3fd_MIT16_07F09_Lec26.pdf). O uso de primeiros momentos, produtos de inércia e posições locais também pode ser comparado ao [FGMassBalance do JSBSim](https://github.com/JSBSim-Team/jsbsim/blob/master/src/models/FGMassBalance.cpp). Os parâmetros acima são próprios do PT-SDV.

~~~text
D(r) = (r · r) 1 − r rᵀ
m = Σ m_i
S = Σ m_i r_i
c = S / m
I_O = Σ [I_i + m_i D(r_i)]
I_C = I_O − m D(c)
~~~

O simulador acumula a parcela seca a partir da massa inicial. Em cada ruptura subtrai a massa, o primeiro momento e o tensor transferido da peça seca. A parte remanescente recebe o combustível atual e a água que continua presa. A asa solta recompõe seu próprio C e seu tensor com os mesmos pontos de combustível e água. Cada peça conserva o pivô visual pela compensação de `offset` e das sondas. A pequena mudança do centro seco na ruptura é repartida entre a peça e o restante por esse balanço. O integrador não estima o deslocamento contínuo do CG devido à flexão em voo íntegro.

No instante da separação rígida, a velocidade do centro de cada parte é a velocidade do ponto correspondente no avião. A rotação é a mesma, acrescida na hélice da velocidade do eixo, em rad/s, no sentido −Z. A parcela angular relativa do rotor antes da ruptura vale `H_r = 1,45 Ω`, com Ω vetorial. A energia cinética inclui `H_r · (ω + Ω/2)` além da rotação comum. O desenho usa um rotor equivalente isotrópico para acompanhar o balanço do eixo. O efeito de dobrar individualmente cada pá e a separação de componentes internos do motor ficam fora deste modelo.

Os modos que deixam de pertencer ao avião podem transmitir movimento relativo. O cálculo usa apenas a energia cinética desses modos, limitada ainda pela derivada local do deslocamento até 8 m/s. A reação é um par de impulsos opostos no centro da peça. Para um impulso j na direção local unitária n, braço r de O ao centro solto, massa da peça mₚ e parâmetros do remanescente m, c, I, o teto de trabalho vem de

~~~text
a = (r − c) × n
q = 1/mₚ + 1/m + a · I⁻¹ a
b = −H_r · I⁻¹ a
ΔK = q j² / 2 + b j
j ≤ (√(b² + 2 q E_modos) − b) / q
~~~

A parcela cinética não transferida é dissipada. A hélice isolada não extrai energia dos modos do motor que permanece no avião. Uma ruptura sem mudança de forma herda apenas o campo rígido de velocidades. O [modelo de fragmentos](destrocos.md) passa então a aplicar gravidade, arrasto e contatos externos a cada peça separadamente.

## Entrada de água

O modelo de [perfuração](perfuracao.md) calcula o fluxo através da abertura deformada. A primeira parcela fixa o braço de um compartimento equivalente enquanto houver água. A vazão continua usando a posição da abertura flexível. Para admissão de massa δm em repouso no lago, o simulador calcula primeiro a nova massa, C e I. Em seguida aplica ao novo corpo o impulso `−δm v(r)`, usando a velocidade anterior do compartimento. A ação corresponde a uma captura perfeitamente inelástica. A dissipação esperada é `δm v_antes(r) · v_depois(r) / 2`. Ao drenar, a água leva seu próprio momento e sua energia cinética sem impulso adicional. O balanço parte da [dinâmica de massa variável do MIT](https://ocw.mit.edu/courses/16-07-dynamics-fall-2009/98d19cb2b9983c14c6907052499e7a98_MIT16_07F09_Lec14.pdf).

As 16 regiões de [amerissagem](amerissagem.md) permanecem ativas. A limitação de trabalho hidrodinâmico passa a considerar `F²/m + M_C · I_C⁻¹ M_C`. A captura já incorporou a resistência por acelerar a água admitida. A força de arrasto exterior continua independente dela.

## Integração e contatos

O avião íntegro e seco conserva a ordem de operações da versão de referência. Depois de ruptura ou enchimento, o passo aplica primeiro o impulso externo, usando o tensor completo. Um impulso local J aplicado em r causa

~~~text
Δω = I_C⁻¹ [(r − c) × J]
Δv_O = B J/m − B (Δω × c)
~~~

A equação serve para choques de solo, de pedras e de granizo. A velocidade de contato e o limite de atrito consideram a rotação local. A formulação de não penetração pode ser consultada nas [notas de David Baraff](https://www.cs.cmu.edu/~baraff/pbm/rigid2.pdf).

Na rotação livre do remanescente e das asas, o momento angular local no meio do intervalo satisfaz `h_m = h₀ − Δt (I⁻¹ h_m) × h_m / 2`. Até quatro iterações de Newton resolvem essa equação. A orientação avança com o quatérnio normalizado `(Δt I⁻¹ h_m / 2, 1)`, a transformação de Cayley. A identidade entre as duas atualizações preserva momento angular no mundo e energia de rotação na solução exata. A [discussão da regra do ponto médio em dinâmica de corpos rígidos](https://www.unige.ch/~vilmart/rigidbodySpringer.pdf#page=13) apresenta os invariantes desse problema. Aritmética finita, forças externas e aproximações de contato mudam esse resultado em voo.

No primeiro passo de ruptura, a previsão de contato já usou a precessão explícita do avião inteiro. Antes de dividir a massa, o cálculo retira essa parcela para que a atualização de rotação livre não conte o efeito duas vezes. A 120 Hz, subpassos internos contêm o giro de cada corpo. Os alvos angulares são 0,20 rad no avião, 0,12 nas asas soltas e 0,60 nas peças isotrópicas, com até 16 subpassos. A varredura dos pontos da hélice acompanha a rotação de saída, antes limitada a 62 rad/s.

## Como reproduzir

~~~powershell
$g = ".\.engine\Godot_v4.8-stable_win64_console.exe"
& $g --headless --path game --script res://tests/sim_balance_audit.gd
& $g --headless --path game --script res://tests/sim_inertia.gd
& $g --headless --path game --script res://tests/sim_response.gd -- csv
& $g --headless --path game --script res://tests/sim_stress.gd
& $g --headless --path game --script res://tests/sim_water.gd -- matrix stress
& $g --headless --path game --script res://tests/fragment_test.gd -- --test
& $g --headless --path game --script res://tests/perf_fragments.gd -- --test --paired --endurance
& .\game\tests\sim_benchmark.ps1 -Baseline ad9ac33 -Runs 3
~~~

A [auditoria de separação](../game/tests/sim_balance_audit.gd) funciona também se copiada isoladamente para a revisão `ad9ac33`. Ela usa tanques cheios, velocidade (6 / −4 / −41) m/s, ω = (0,38 / −0,42 / 0,54) rad/s, 2.400 rpm e orientação identidade. A versão antiga atribui ao fragmento somente uma inércia específica. Para medir o sistema em conjunto, a auditoria atribui a cada fragmento antigo a mesma massa seca da tabela acima. Esses desbalanços antigos são estimativas sob essa hipótese. O instante de medição exclui gravidade, arrasto e impactos posteriores.

| Separação | Erro em massa antes → agora (kg) | Norma do erro em P (N·s) | Norma do erro em H sobre O (N·m·s) | Variação de energia (J) |
|---|---|---|---|---|
| Asa esquerda | 0 → 0 | 108,49 → 0,0040 | 7.128,99 → 0,0010 | +2.350,57 → +0,087 |
| Asa direita | 0 → 0 | 127,55 → 0,0041 | 6.970,93 → 0,0003 | −4.039,10 → +0,070 |
| Perna esquerda | 10 → 0 | 425,19 → 0,0005 | 581,13 → 0,0001 | +9.039,51 → +0,057 |
| Perna direita | 10 → 0 | 415,21 → 0,0040 | 589,10 → 0,0001 | +8.620,24 → +0,125 |
| Perna dianteira | 7 → 0 | 294,58 → 0,0000 | 242,24 → 0,0003 | +6.198,61 → +0,039 |
| Motor e hélice | 0 → 0 | 138,41 → 0,0005 | 1.737,70 → 0,0001 | −41.086,52 → +0,067 |
| Hélice | 10 → 0 | 417,05 → 0,0005 | 288,57 → 0,0001 | −32.727,38 → +0,055 |
| Empenagem | 0 → 0 | 71,29 → 0,0000 | 664,06 → 0,0002 | −187,52 → +0,075 |

A [bancada de inércia](../game/tests/sim_inertia.gd) passou em 7.076 verificações com Godot 4.8 no Windows, em 28/12/2026. A semente é 219331. A massa escalar usa precisão dupla. Os vetores e as bases da compilação usada têm precisão simples. As diferenças da ordem de décimos de joule nas energias próximas de 1 MJ são compatíveis com esse arredondamento.

| Hipótese | Ensaio e medida de sucesso | Resultado |
|---|---|---|
| Todas as combinações mantêm distribuição fisicamente admissível | Verificar positividade de `K = tr(I) 1/2 − I`, simetria, inversa e massa seca nas combinações em que a hélice não fica sozinha após perda do motor | 192 de 192. Núcleo final de 705,23 kg |
| Ruptura sem trabalho conserva o campo de velocidades e as grandezas do conjunto | 96 sequências com orientação, ω, líquidos e deformações variados. Erros de massa abaixo de 10⁻⁸ kg, de S abaixo de 0,0005 kg·m, de P abaixo de 0,025 N·s, de H abaixo de 0,06 N·m·s e de energia abaixo de 1,5 J | 716 eventos. Máximos de 0,000093 kg·m, 0,01172 N·s, 0,00933 N·m·s e 0,407 J |
| As flexões não criam energia ao separar | Forçar movimento relativo em asa, perna, empenagem e motor. Limitar o trabalho ao orçamento modal | Transferências de 53,125, 18,050, 12,960 e 58,320 J, respectivamente |
| Admitir água parada conserva P e H e dissipa energia | Abertura de 50 cm no ponto nominal a 26° de banco e 0,40 m de altura inicial de O, velocidade (1 / −0,8 / −24) m/s e ω = (0,57 / −0,22 / 0,48) rad/s. Erro de energia acumulado abaixo de 0,5 J | 48 L em 14 passos, dissipação de 10.946,72 J, erro em P de 0,00006 N·s e em H de 0,00049 N·m·s. Drenagem sem recuo |
| Rotação livre preserva o movimento do centro | 30 s sem forças, 4, 24 e 68 rad/s, sem asa direita nem motor, com água à esquerda. Deriva de C abaixo de 0,4 mm, erros relativos em H e K abaixo de 0,0003 e 0,0001 | Máximos de 0,0041 mm, 0,000073 e 0,0000066 |
| A resposta de impacto depende de C e do tensor | 128 impulsos no avião assimétrico e 256 impulsos em uma asa solta com água. Conferir variação de P e H, massa efetiva e trabalho | A asa de 177,216 kg não ganhou energia nos contatos. Erro relativo de 0,0000062 no H esperado após 5 s de amortecimento livre |

O ensaio de voo íntegro `sim_response.gd -- csv` gerou a mesma saída na referência e na revisão de inércia. O SHA-256 do registro redirecionado na mesma bancada foi `DA25C2CAE2400CAB310FA7096347406FBEB7A3FF545CC6FE0E2ABBA78691C4DC`. A trajetória de um acidente pode mudar quando a peça ou seu combustível passam a sair efetivamente do corpo.

## Limites de interpretação

A conservação medida na separação refere-se ao conjunto de corpos no mesmo instante, sobre a mesma origem, antes das forças externas. O modelo absorve energia em deformação plástica, atrito, arrasto, captura de água e repouso. Consumo e vazamento retiram massa na velocidade da estação equivalente. O torque do motor, a frenagem aerodinâmica e a aproximação de eixo girante continuam os da [dinâmica de propulsão](fisica.md). A auditoria usa o eixo de rotação da malha. Não há cálculo de destruição das pás, do combustível espalhado, de oscilação do lastro nem de novas colisões entre as próprias peças.

Em solo, cada varredura ainda aproxima um arco por um segmento. Em 0,60 rad, uma sonda a 0,921 m do eixo desvia até 41,2 mm da corda, abaixo do raio de 61 mm. Colisões tangenciais continuam sujeitas a erro. No teste por 32 encostas da região, 41 de 256 fragmentos ainda se moviam após 40 s. Esse resultado limita a extrapolação dos casos de repouso sobre piso e cobertura plana.

## Custo do passo de 120 Hz

Três rodadas alternadas de duas pequenas exportações Windows de distribuição, com Godot 4.8 sem renderização. A [bancada](../game/tests/sim_benchmark.gd) executa 7.200 passos cronometrados por cenário e rodada. A reinicialização fica fora da janela. Cada coluna traz a mediana dos percentis por rodada, em µs. A referência é `ad9ac33`. A meta inicial era não ultrapassar acréscimo de 350 µs no p95 em nenhuma condição.

| Cenário | p50 antes | p50 atual | p95 antes | p95 atual | Δ p95 |
|---|---:|---:|---:|---:|---:|
| `cruise` | 53 | 52 | 57 | 73 | +16 |
| `runway` | 84 | 84 | 91 | 92 | +1 |
| `rollover` | 152 | 157 | 214 | 211 | -3 |
| `wing` | 119 | 119 | 174 | 140 | -34 |
| `impact` | 188 | 198 | 245 | 216 | -29 |
| `nose` | 240 | 311 | 258 | 341 | +83 |
| `nose_after` | 206 | 210 | 261 | 287 | +26 |

Em cruzeiro e na corrida de pista, os identificadores da série de estados coincidiram entre as duas exportações (241918585 e 210038069). A sobrecarga principal fica no instante de ruptura, quando há novas peças, transferência de líquidos e varreduras da hélice em rotação. A primeira rodada com alvo de 0,40 rad na hélice excedeu o teto no choque de nariz por 14 µs. A tabela usa a malha temporal final de 0,60 rad, mantendo os limites de aceitação originais. A dispersão entre processos no Windows impede interpretar diferenças de poucos microssegundos como ganhos garantidos.
