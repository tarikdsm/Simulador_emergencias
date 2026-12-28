# Granizo e microexplosão

O [modelo dos fenômenos](../game/sim/hazards.gd) mantém duas células independentes no mundo. A aeronave pode atravessá-las, desviar ou encontrar as duas simultaneamente. O granizo deixa danos assimétricos e permanentes. A microexplosão acrescenta vento local ao [campo da região](../game/world/region.gd), com mudança de direção entre a entrada e a saída. O motor, as superfícies aerodinâmicas, as rodas e a água continuam respondendo às forças calculadas a 120 Hz.

Os dois encontros foram dimensionados para um treinador fictício e para os percursos de **Serra do Vento**. Os valores das missões e as respostas dos controles de teste não constituem procedimentos para voo real.

## Microexplosão

A [FAA, AIM, capítulo 7](https://www.faa.gov/air_traffic/publications/aim_html/chap7_section_1.html) descreve a sequência de vento de proa, corrente descendente e vento de cauda. A [NOAA](https://noaa.gov/jetstream/wind_damage) caracteriza a microexplosão pelo diâmetro horizontal inferior a 4 km e curta duração. O cenário adota uma célula moderada. A região descendente tem cerca de 1,36 km de diâmetro, com vento radial forte mais perto do chão.

O [modelo de Oseguera e Bowles, NASA](https://ntrs.nasa.gov/citations/19880018674) fundamenta o uso de uma corrente axissimétrica com continuidade em coordenadas cilíndricas. A função de corrente abaixo é própria do jogo. Ela permite calcular as três componentes de velocidade sem singularidade no centro e evita impor ao avião uma aceleração vertical fixa.

Sejam h a altura sobre o terreno ou sobre o lago, r a distância horizontal ao eixo da célula e A o fator de intensidade no tempo. A escala radial R vale 480 m e a escala de velocidade V vale 9,6 m/s. As exponenciais usam e como base.

~~~text
t = h / 62
q = r² / (2 R²)
F(h) = 1 − (1 + 0,82 t) exp(−t) − (0,18 × 0,80 / 62) [1 − exp(−h / 0,80)]
B(h) = F(h) exp[−(h / 1750)²]
ψ(r,h) = −0,5 V A r² exp(−q) B(h)
~~~

Derivando a função ψ em altura e raio, as componentes horizontal e vertical são

~~~text
v_horizontal = 0,5 V A exp(−q) B'(h) (Δx, Δz)
v_vertical   = −V A exp(−q) (1 − q) B(h)
~~~

Em terreno plano, a divergência do campo é nula. A componente vertical muda de sinal em r = √2 R. A camada de 0,80 m faz o vento adicional tender a zero na superfície. A parcela com escala de 62 m desloca o máximo do jato radial para cerca de 48 m de altura. O fator de 1.750 m produz entrada de ar em altura. A contribuição é zero para h ≤ 0 ou q > 18, onde a parcela radial já é inferior a duas centésimas de milionésimo da escala inicial. Em relevo inclinado, o uso da altura local é uma aproximação. Não há solução tridimensional do escoamento nas encostas ou esteira individual atrás de árvores e construções.

O eixo surge à frente da aeronave, a uma distância correspondente a 24 s da velocidade horizontal relativa à deriva, limitada a 480–1.220 m. Depois deriva com o vento horizontal de fundo medido no disparo. A intensidade sobe em 12 s, permanece no máximo até 52 s e decai até 125 s. As transições usam a interpolação cúbica `smoothstep`. A velocidade relativa calculada pelo avião usa o vento na posição do CG. A mudança de velocidade indicada e a perda de altura decorrem das forças aerodinâmicas.

## Granizo

A [NOAA/NSSL](https://www.nssl.noaa.gov/education/svrwx101/hail/) informa uma faixa de queda de aproximadamente 11 a 18 m/s para pedras entre 25 e 44 mm. O [estudo de velocidade terminal, fluxo de massa e energia do granizo](https://journals.ametsoc.org/view/journals/atsc/75/11/jas-d-18-0035.1.xml) mostra a importância da distribuição de tamanhos e formas. O jogo usa esferas equivalentes de 20 a 42 mm, densidade de 850 kg/m³ e uma distribuição que privilegia pedras menores. A densidade é uma estimativa dentro do intervalo encontrado em [modelos experimentais de gelo poroso](https://www.cambridge.org/core/journals/journal-of-glaciology/article/thermal-conductivity-of-porous-ice-in-hailstone-shells/688C15742731ABA2B92B9D78CA2ED71D).

Para uma amostra uniforme U entre zero e um,

~~~text
s = U^1,30
diâmetro = 0,020 + 0,022 s
m = 850 π diâmetro³ / 6
queda = (11 + 7,5 s) √(1,225 / ρ_ar)
~~~

A velocidade horizontal acompanha o vento local. O modelo acrescenta metade da componente vertical do vento à queda livre já desacelerada pelo arrasto. Esse fator representa uma resposta incompleta das pedras às rajadas. A distribuição tem concentração máxima estimada de 0,055 pedra por m³.

### Faixa e amostragem

A cortina tem extensão de 800 m por 160 m. O eixo longo acompanha a direção horizontal do movimento inicial em relação à massa de ar. O centro começa até 320 m adiante, limitado a sete segundos de deslocamento relativo, e 6,8 m à esquerda. A região mais densa perto do eixo responde pela diferença entre os dois lados. A célula deriva independentemente do avião. A intensidade cresce em 1,25 s, permanece até 22 s e termina aos 34 s. Ao entrar pela outra margem, a asa direita pode ser mais atingida.

Em cada direção, o envelope espacial é `max(0, 1 − u²)²`, com u normalizado pela meia extensão correspondente. Na direção transversal, o envelope recebe o fator adicional `1 − 0,84 smoothstep(1, 14, |x_transversal|)`, com a distância em metros. Cada semiasa é amostrada a 3,10 m do centro. O para-brisa usa a intensidade no centro.

O número médio de contatos é proporcional à concentração local e ao volume varrido. Para cada semiasa, as áreas projetadas equivalentes são 1,05 m² de frente e 6,8 m² nas faces. Para o vidro são 0,42 m² de frente e 0,47 m² de cima. A soma das áreas multiplicadas pelas respectivas velocidades normais de aproximação dá m³/s. A contagem segue um processo de Poisson com intervalos exponenciais na exposição acumulada. O estado inteiro dos sorteios e o intervalo restante pertencem à gravação. A frequência dos quadros não altera os contatos.

Os pontos do bordo de ataque e do vidro seguem a geometria de repouso da malha. A velocidade de cada ponto inclui a rotação do corpo e o braço inclui a deformação da célula. Peças soltas, pontos abaixo da superfície do lago ou do terreno e pedras que cabem dentro do [furo da asa](perfuracao.md) não recebem o respectivo impacto.

### Impulso, dano e comando

Com n apontando para dentro da superfície, c é a velocidade normal de aproximação. O braço r e a velocidade angular são avaliados no corpo. A massa combinada usa a massa de gelo m, a massa do avião M e a inércia diagonal I.

~~~text
a = 1/m + 1/M + (r × n) · I⁻¹ (r × n)
J = 1,08 c / a
E = J (c − a J/2)
~~~

O impulso normal J e o momento `r × J n` chegam ao corpo. Os [nós da asa](estrutura.md) ou da [cabine](deformacao.md) recebem uma parcela limitada pelo impulso e pelo trabalho do choque. A restituição de 0,08 é uma estimativa para gelo que se rompe. O modelo não simula cada lasca.

Os [ensaios de rugosidade de perfis da NACA](https://ntrs.nasa.gov/citations/19930081309) indicam sensibilidade aerodinâmica a irregularidades no bordo de ataque. Os fatores de dano a seguir são hipóteses de jogo. O acréscimo por choque usa `(0,14 − dano_anterior) [1 − exp(−dose / 0,14)]` em cada semiasa.

| Local | Dose para energia E em joules |
|---|---|
| Bordo de ataque | 0,00020 × max(0, E − 2,2) |
| Face da asa | 0,00005 × max(0, E − 0,50) |

O dano alimenta uma vez a integridade de cada semiasa. As mudanças de sustentação, arrasto, ângulo crítico e autoridade de aileron vêm do [modelo de painel existente](../game/sim/aero.gd). O indicador do para-brisa satura em 0,82 com dose `max(0, E − 0,45) / 120`. Apenas 1,2% da variação desse indicador passa à integridade geral da cabine. Os limites evitam que o gelo sozinho destrua uma asa intacta ou bloqueie os comandos. Choques e sobrecargas posteriores continuam podendo romper componentes.

Em modo assistido, a diferença absoluta de dano por granizo entre as asas reduz a ajuda de nivelamento e de compensação automática gradualmente, de 0,4 a 2,3 pontos percentuais de diferença. A redução máxima segue a [mesma lei da perfuração](perfuracao.md). Se ambos ocorrerem, vale a maior redução, sem acumular. A rolagem continua amortecida e o ganho de nivelamento normal retorna entre 10° e 26° de banco. O modo manual mantém os comandos originais.

## Integração e reprodução

A [região](../game/world/region.gd) possui `hazards`. Na abertura de cada voo a sessão chama `reset()`. O método `launch(f, fault)` aceita `hail` ou `microburst` e devolve se a célula foi iniciada. `can_trigger(fault)` impede repetir uma célula durante sua vida. `step(f, dt)` ocorre antes do passo da aeronave. Uma segunda tempestade de granizo preserva as mossas anteriores. O relógio, o vento de fundo e a seleção de clima permanecem independentes.

| Campo | Unidade ou significado |
|---|---|
| `hail`, `microburst` | Intensidade local de 0 a 1 |
| `hail_strength`, `microburst_strength` | Intensidade temporal de 0 a 1, independente da posição |
| `hail_started_s`, `microburst_started_s` | Instante de disparo em segundos, −1 antes de iniciar |
| `hail_age_s`, `microburst_age_s` | Tempo decorrido até o fim da vida da célula |
| `hail_center`, `microburst_center`, `hail_axis` | Centros na superfície em metros no mundo e direção horizontal da faixa de gelo |
| `hail_velocity`, `microburst_wind` | Velocidade média do gelo e vento adicional amostrado no CG antes da integração, em m/s no mundo |
| `hail_hit`, `hail_hits`, `hail_last_s`, `hail_part`, `hail_point` | Pico sonoro com decaimento, contagem, instante, peça e ponto do último contato na geometria local de repouso |
| `hail_energy_j`, `hail_impulse_ns` | Trabalho acumulado e soma dos módulos dos impulsos |
| `hail_panel`, `hail_left`, `hail_right` | Degradação do vidro e danos acumulados pelo granizo em cada semiasa |
| `hail_dents_l`, `hail_dents_r`, `hail_glass` | Até 14 marcas em cada bordo de ataque e cinco no vidro. XYZ local de repouso e W de 0 a 1 |
| `hail_recent` | Seis contatos mais recentes em ordem cronológica, com o instante em W |

Para uma posição p no mundo, `region.wind(p)` dá o vento total, `region.ambient_wind(p)` dá a parcela de fundo e `hazards.wind_at(p, region.ground(p.x, p.z))` dá o acréscimo da microexplosão.

## Hipóteses, testes e resultados

~~~powershell
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/sim_hazards.gd -- perf
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/hazard_routes.gd -- populated
~~~

A [bancada](../game/tests/sim_hazards.gd) completou 224 verificações com a opção de desempenho. As [duas rotas com obstáculos](../game/tests/hazard_routes.gd) completaram 59, incluindo avanço e retrocesso na gravação. Nenhuma falhou. Os voos começam alinhados à pista 36, com flaps recolhidos, céu aberto e disparo aos 5 s.

| Hipótese | Caso e meta | Medição |
|---|---|---|
| O campo respeita a continuidade sobre plano | Diferenças centrais em 42 posições, divergência em módulo abaixo de 0,000025 s⁻¹ | Máximo de 0,00000191 s⁻¹ |
| O jato se intensifica acima da superfície e perde força longe do centro | Medir a 480 m do eixo em três alturas e a 1.440 m do eixo | 0 na superfície, 3,49 m/s a 1,25 m e 8,45 m/s a 48 m de altura. Menos de 1 m/s a 1.440 m do eixo e 48 m de altura |
| A corrente piora a aproximação sem intervenção | Z = 3.250 m, 205 m sobre o terreno, 78 nós indicados e 450 pés/min de descida. Medir inversão de vento e altura aos 55 s | Vento de proa de 4,78 m/s, descida do ar de 4,62 m/s e vento de cauda de 7,87 m/s. Afundamento máximo de 1.590 pés/min e 14,2 m de altura mínima |
| A potência muda o resultado | Mesma trajetória, potência crescente de 12 a 41 s, diferença de altura acima de 70 m | À altura do mesmo trecho no fim do ensaio, 124,1 m sobre o terreno |
| O granizo produz assimetria sem perda de controle | Z = 3.650 m, 330 m sobre o terreno, 84 nós indicados e 400 pés/min de descida. Banco máximo de 2° a 4° sem reação | 101 impactos, 497,4 J e soma de impulsos de 34,41 N·s. Dano de 3,68% à esquerda e 1,20% à direita. Banco máximo de 3,32° |
| A diferença de forças permanece depois da chuva de gelo | Reavaliar o mesmo estado aos 55 s com e sem dano de asa | Arrasto longitudinal adicional de 47,5 N à esquerda e 15,6 N à direita. Perda de força vertical de 180,6 N e 55,4 N, respectivamente. Momento de rolagem de 299,4 N·m para a esquerda |
| Comando pequeno permite corrigir | Aumentar o comando lógico de rolagem de zero a +0,018 entre 11 e 16 s e mantê-lo. Desvio lateral inferior a 5 m aos 55 s | X = +1,83 m, contra −396 m sem correção. Banco máximo de 0,28° |
| Os dois fenômenos funcionam com o avião parado | 35 s com freios no solo ou flutuando no lago, sem acidente ou deslocamento acima de 5 m | 175 contatos e 0,6 cm de movimento na pista. 161 contatos no lago, pico de vento de 1,17 m/s e flutuação estável |
| A soma de granizo, microexplosão, tempestade e meteorito é reproduzível | Comparar estado serializado após duas passagens de 19 s com os mesmos comandos | Posição, velocidades, danos, marcas, vento e estado dos sorteios idênticos |
| A sobreposição cabe no passo de 8,33 ms | Editor Godot 4.8 sem renderização, 7.200 passos por configuração, alternando blocos de 10 s | Em três rodadas, a mediana dos percentis 95 foi de 121 µs sem os eventos e 145 µs com ambos. O custo inclui a dinâmica e varia com a carga da máquina |

No teste de rota, o controlador virtual completou o desafio do granizo com 99 impactos e parou em X = 3,30 m e Z = −169,15 m. Na microexplosão, a correção de potência entre 25 e 39 s permitiu parar em X próximo de zero e Z = −46,35 m. As duas passagens sem intervenção terminaram em acidente no cenário povoado. As diferenças de comando modificam o trecho de cada célula realmente atravessado.
