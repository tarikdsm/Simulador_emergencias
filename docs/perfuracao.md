# Perfuração da asa esquerda por um fragmento de meteorito

Em **Pedra no céu**, um fragmento rochoso de 5 kg atinge a asa esquerda na aproximação. A pedra tem cerca de 14 cm de diâmetro. A abertura circular de **50 cm** representa a área de revestimento rasgado nas duas faces. O jogo distingue a pancada inicial da perda contínua de sustentação e do arrasto extra. Se a asa mergulhar, o mesmo recorte também admite água.

Essa é uma hipótese de cenário para o PT-SDV fictício. O diâmetro foi escolhido para o desafio e orientou a calibração da energia de ruptura. Nenhum dos estudos abaixo estabelece que um meteorito de 5 kg abriria precisamente esse círculo num avião real. O modelo não estima a probabilidade do encontro ou a sobrevivência de ocupantes.

## Onde o furo pode aparecer

O centro nominal de repouso é `(−4,12, 0,910195, 0,11)` m em relação ao centro de gravidade. Nesse ponto a corda é de aproximadamente 1,379 m e a espessura vertical é de 0,15086 m. O [cálculo local](../game/sim/perforation.gd) admite desvios de até 0,30 m em X, 0,11 m em Y e 0,08 m em Z. As medidas de planta acompanham a malha da asa.

~~~text
t = (|x| − 2,37) / 2,94
bordo de ataque em Z = −0,633 + 0,158 t
corda = 1,604 − 0,378 t
~~~

Os dois apoios longitudinais ficam a 25% e 70% da corda. A projeção horizontal do recorte fica afastada ao menos 20 mm de ambos, com limite absoluto de 250 mm de raio. O aileron começa atrás do apoio traseiro. O eixo de torção da viga equivalente continua em Z = 0,08 m. Não existe uma terceira chapa de longarina nesse eixo. O furo é circular nas coordenadas de repouso e acompanha a flexão e a torção da asa. A abertura equivalente abstrai o caminho oblíquo e as duas bordas irregulares que um impacto real poderia produzir.

## Velocidade e impulso

O trecho final da [trajetória](../game/sim/meteor.gd) usa gravidade e arrasto quadrático em relação ao ar. A [NASA Glenn](https://www1.grc.nasa.gov/beginners-guide-to-aeronautics/falling-object-with-air-resistance/) descreve a relação entre peso e arrasto. A [International Meteor Organization](https://www.imo.net/observations/fireballs/meteorites/) discute a queda de fragmentos que perderam a maior parte da velocidade de entrada. O cenário começa nessa fase de queda escura. Usa densidade rochosa de 3.450 kg/m³, próxima dos 3.400 kg/m³ adotados no [estudo da queda de Jesenice](https://onlinelibrary.wiley.com/doi/full/10.1111/j.1945-5100.2010.01121.x), e coeficiente de arrasto estimado em 0,68 para um fragmento irregular.

~~~text
raio da pedra = [3 m / (4 π ρ_rocha)]^(1/3)
velocidade terminal = √[2 m g / (ρ_ar Cd π raio²)]
~~~

O caso de 5 kg a 1.140 m de altitude dá raio de 70,2 mm e velocidade terminal de 92,17 m/s. A velocidade relativa inclui o avanço, a rotação e a flexão do avião. A normal n da asa considera a inclinação e a torção locais e aponta no sentido da pancada. O braço r vai do centro de massa atual ao ponto de contato. Com aproximação normal c, massa do avião M e tensor de inércia I em torno desse centro, a massa inversa conjunta a e a energia disponível são

~~~text
a = 1/m + 1/M + (r × n) · I⁻¹ (r × n)
E_n = c² / (2 a)
J = (1 − e) c / a
E_transferida = J (c − a J/2)
~~~

O avião recebe `J n` e o momento impulsivo `r × J n`. A pedra perde o mesmo impulso. O vetor de saída no referencial anterior ao choque é `v_rel − J n / m`. O coeficiente e representa velocidade normal de saída dividida pela de entrada. Em penetração vale `√0,60`, o que transfere 40% de E_n. Em choque sem abertura vale −0,12, com rebote fraco. Por isso a transição entre rebote e travessia pode reduzir o impulso mesmo com aumento de massa. O componente tangencial se conserva. O modelo não inclui fragmentação da pedra nem separa a trajetória de cada lasca.

### Trabalho de abertura

Os [ensaios de perfuração de chapas aeronáuticas](https://www.sciencedirect.com/science/article/pii/S0734743X14001778) tratam de materiais, espessuras e formas de impacto diferentes das do jogo. Servem para distinguir início de ruptura, deformação e perfuração. Aqui cada chapa tem espessura equivalente de 0,60 mm, tensão média estimada de 290 MPa e deformação plástica média de 8,5%. Isso dá 29.580 J/m² para as duas chapas. Esses parâmetros e os fatores de transferência são hipóteses ajustáveis de jogo.

~~~text
w = 2 × 0,00060 × 290 000 000 × 0,085
E_início = 180 J + w π raio_pedra²
área potencial = max(0, 0,36 E_n − E_início) / w
raio efetivo = min(√(área potencial / π), limite geométrico)
~~~

Uma abertura menor que a pedra, ou de raio inferior a 15 mm, é tratada como impacto sem travessia. Depois da ruptura, somente a energia restante após o trabalho de chapa alimenta a [resposta nodal da asa](estrutura.md), limitada a 35% dessa sobra e ao próprio impulso J. A remoção de material fica representada como perda de rigidez e integridade. A massa do revestimento rasgado é mantida no avião, como abas presas à borda.

## Efeitos persistentes

### Cargas e rigidez

A [rede da asa](../game/sim/structure.gd) reparte a carga entre os dois nós vizinhos. A fração `s = π raio_efetivo / (2 corda)` é a área circular dividida pela área da faixa de corda com largura igual ao diâmetro. Em cada nó de peso b, a rigidez passa a `k (1 − λ b s)`. O fator λ vale 0,40 em extensão, 0,36 em flexão vertical, 0,48 na direção da corda e 1,55 em torção. O limite elástico recebe a raiz quadrada do mesmo fator de rigidez. A perda de fechamento da seção afeta mais a torção, preservando as longarinas no vão escolhido.

O indicador de integridade inclui a chapa perdida. Na [avaliação aerodinâmica](../game/sim/aero.gd), essa parcela sai do dano genérico do painel para que a perda de sustentação da abertura seja aplicada uma única vez. O restante do dano, incluindo desgaste por deformação plástica e choques posteriores, continua ativo.

### Fluxo e aerodinâmica

Os [ensaios de Pickhaver e Render](https://www.cambridge.org/core/journals/aeronautical-journal/article/abs/technique-to-predict-the-aerodynamic-effects-of-battle-damage-on-an-aircrafts-wing/03AEBE24D2D51BFFA72E66D5E74973BD) relacionam a mudança de forças à diferença de pressão entre as faces da asa. Na [campanha tridimensional](https://www.icas.org/icas_archive/ICAS2012/PAPERS/273.PDF#page=4) aparecem aberturas de 20% da corda em várias posições da envergadura. O recorte nominal do PT-SDV representa cerca de 36% da corda local, uma extrapolação. Os coeficientes de esteira e de arrasto abaixo foram escolhidos para a simulação.

O coeficiente de pressão diferencial local `Cp` vem do coeficiente de sustentação do painel multiplicado pela área de carga atribuída à estação e dividido pela área de sua faixa de corda. A pressão dinâmica q usa a velocidade relativa no centro deformado do recorte. Com abertura A, densidade do ar ρ e fração livre F, a vazão em módulo Q, a parcela de sustentação retirada e o arrasto extra são

~~~text
Δp = q Cp
Q = 0,62 F A √(2 |Δp| / ρ)
ΔL = F A Δp [1 + 1,55 smoothstep(0,25, 1,05, |Cp|)]
ΔD = 0,16 F A q + 0,21 ρ |v| Q
~~~

O sentido da perda de sustentação acompanha o sinal da pressão. O arrasto se opõe ao fluxo relativo. A correção é aplicada no ponto deformado da asa esquerda, com o braço correspondente no momento do avião e nos nós da estrutura. A pressão adicional da esteira é uma aproximação contínua. Não há solução de escoamento por volumes finitos.

### Água no vão

A [amerissagem](amerissagem.md) conserva suas 16 regiões de contato. Na estação perfurada, o amortecimento vertical e a carga de entrada caem na proporção da área aberta. Um compartimento ventilado de capacidade estimada em 48 L acompanha o ponto da perfuração. O cálculo usa a altura vertical projetada da espessura da asa e do diâmetro da abertura. A fração molhada vem da profundidade da borda inferior dividida por essa altura, limitada entre zero e um.

O [manual de medição de água do Bureau of Reclamation](https://www.usbr.gov/tsc/techreferences/mands/wmm/chap02_08.html) apresenta a relação de descarga por orifício. A [simulação](../game/sim/hydrodynamics.gd) usa `Q = 0,61 A √(2 g |Δh|)`, com a diferença entre a coluna externa e o nível interno equivalente. Na entrada, a área recebe o fator raiz quadrada da fração molhada. O volume varia até o equilíbrio, sem ultrapassá-lo no passo. Ao emergir, o vão escoa pela mesma abertura. A fração livre do jato de ar é `F = 1 − litros / 48`.

Cada litro acrescenta 1 kg à massa do avião. O [balanço de inércia e momento](inercia.md) recalcula o CG e os braços das forças da água, do solo e do ar. Uma captura inelástica acelera a água admitida inicialmente em repouso. A flutuação bruta do volume externo é preservada, pois a massa do líquido já reduz a força vertical resultante. A aproximação despreza a oscilação interna da água e mantém o referencial da malha no CG original. Se a asa soltar, o líquido deixa o corpo principal com ela.

### Assistência ao jogador

O modo manual conserva as mesmas relações de comando. No modo assistido, a correção de nível perde até 78% de ganho e o integrador de compensação lateral perde até 98% de ganho e amplitude. As duas reduções variam com a área aberta. A correção de nível é parcial até 10° de inclinação e volta gradualmente ao ganho normal entre 10° e 26°. Isso preserva a capacidade de comandar curvas sem exigir que o jogador limite o curso máximo. O amortecimento da rolagem, a coordenação e a ajuda de arfagem permanecem iguais.

Na bancada a 82 nós indicados e 400 pés por minuto de descida, com o furo nominal, soltar o manche produziu 6,92° à esquerda após 10 s em assistido e 39,97° à esquerda em manual. Um comando lateral de +0,038 a partir de 0,75 s deixou o banco em +0,020° aos 10 s. Na [curva de controle padrão](../game/play/pilot.gd), isso corresponde a cerca de 17,4% de curso físico do analógico para a direita sem entrada simultânea de arfagem. A velocidade, o vento, a posição da pancada e o uso dos dois eixos mudam o valor necessário. São resultados do jogo.

## Verificações reproduzíveis

~~~powershell
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/sim_meteor.gd -- perf
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/meteor_route.gd -- matrix masses
~~~

Na [bancada física](../game/tests/sim_meteor.gd), a execução com desempenho completou 281 verificações. No [ensaio de rota](../game/tests/meteor_route.gd) com o cenário povoado, a matriz e as variações de massa completaram 87 verificações. Nenhuma delas falhou.

| Hipótese | Critério | Resultado |
|---|---|---|
| O círculo preserva as duas longarinas | Verificar 96 pontos da borda para cada um de 35 centros. Margem mínima de 20 mm | Menor distância medida de 20,05 mm |
| A pancada respeita os balanços | Erro de impulso linear e angular inferior a 0,01 nas unidades correspondentes e de energia inferior a 0,5 J | Aprovado no caso nominal |
| A carga é local | Remover o efeito da mudança de velocidade e comparar as forças e os momentos antes e depois. A asa direita precisa manter sua reação | Diferença de força igual à correção local com erro abaixo de 0,002 N |
| O fluxo acompanha a velocidade | Reduzir à metade as velocidades de translação e rotação, mantendo a incidência | Metade da vazão e um quarto das forças, erro de razão abaixo de 0,001 |
| O jogador pode compensar | Atingir entre 6° e 10° à esquerda em assistido neutro e ficar a menos de 2° de banco com comando leve | −6,92° em neutro e +0,020° com +0,038 |
| A água entra e sai gradualmente | Asa inclinada 26° à esquerda, CG a 0,4 m sobre a água e depois avião nivelado | 15 passos para encher e 53 para drenar, com retorno da massa e inércia iniciais |
| A carga adicional cabe no passo fixo | 7.200 passos por configuração no editor portátil sem renderização, em blocos alternados com trajetórias quase niveladas | Percentil 95 de 185 µs íntegro e 210 µs perfurado nesta máquina |
| A gravação preserva o evento | Buscar passos antes, durante e depois do choque e comparar as trajetórias até o fim | Posição do avião e da pedra idênticas em cada passo. Forma final e sinais iguais |

Na rota, o encontro ocorreu aos 5,35 s com velocidade de queda de 92,02 m/s. A pedra tinha 24,96 kJ de energia cinética relativa. O impulso foi de 94,59 N·s e o trabalho transferido foi de 7,47 kJ. No primeiro passo, a perda de sustentação foi de 169,3 N, o arrasto extra de 72,2 N e a vazão de ar de 3,93 m³/s. A evolução com a massa abaixo corresponde a lançamentos separados na mesma rota. A escala de abertura satura em 50 cm. A sobrecarga de choques maiores pode continuar elevando o dano.

| Massa da pedra (kg) | Velocidade (m/s) | Diâmetro da abertura (cm) |
|---:|---:|---:|
| 0,2 | 53,80 | 0 |
| 0,5 | 62,68 | 0 |
| 1 | 70,36 | 14,2 |
| 2 | 78,98 | 26,2 |
| 3 | 84,50 | 35,7 |
| 4 | 88,66 | 43,8 |
| 5 | 92,02 | 50,0 |
| 6 | 94,86 | 50,0 |
| 8 | 99,52 | 50,0 |

O piloto de teste usa decisões a 10 Hz e 127 posições do analógico por lado. As 12 tentativas com atrasos de resposta entre zero e 10 s completaram o pouso na pista. Com atraso de 0,75 s, a descida no toque foi de 358,6 pés/min e a missão terminou aos 111,66 s com o avião 2,45 m à esquerda do eixo. Este voo pode ser repetido em **Voos salvos → Pedra no céu**. Sem reação, houve acidente. A série mede a margem de recuperação de uma lei de controle fixa e não permite inferir taxas de êxito de jogadores.
