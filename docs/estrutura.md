# Estrutura deformável do PT-SDV

O impacto de uma asa pode deixar uma dobra que continua mudando o voo. A ponta recua, a seção afetada perde rigidez e uma segunda pancada de mesma energia pode provocar mais dano. O trem de pouso também pode entortar, encurtar e perder apoio. A [implementação](../game/sim/structure.gd) calcula esses movimentos a 120 Hz, mesmo em testes sem câmera ou malha.

O PT-SDV é fictício. A geometria e os limites de manobra de um treinador real dão referências de escala. As rigidezes, os limiares de escoamento e a resposta a impactos são escolhas para o jogo. Os resultados não permitem avaliar a aeronavegabilidade de um avião.

O [modelo da fuselagem, berço do motor e empenagem](deformacao.md) complementa os 41 graus de liberdade das asas e do trem descritos aqui. As duas redes recebem os impulsos das mesmas sondas de contato e usam a mesma convenção de eixos.

## O que muda em relação à versão 0.1

O estado do avião continua com seis graus de liberdade. A versão anterior aplicava dano por região, energia de contato e excesso de carga. Agora a carga aerodinâmica e o impulso alimentam também **41 graus de liberdade relativos**. Cada semiasa tem quatro estações móveis, com três translações e uma torção por estação. As três pernas têm três translações cada. As duas raízes ficam presas à cabine.

| Efeito | Caminho físico | Consequência observável |
|---|---|---|
| Flexão elástica | As forças deslocam os nós contra a rigidez da longarina e do montante | A ponta sobe em manobra e volta ao aliviar a carga |
| Torção | Um impacto excêntrico produz momento em torno de +X | Incidência, sustentação e momento de rolagem mudam mesmo com o mesmo valor de dano |
| Deformação plástica | O excesso de deformação altera a referência de repouso e reduz a rigidez local | A dobra permanece e golpes sucessivos podem separar a peça |
| Perna torta | Reações no pneu e impulsos deslocam o eixo e alteram a posição de contato | O braço da reação, a altura e a assimetria de frenagem mudam |
| Ruptura | O dano acumulado da peça chega a 1 | A forma congela e a peça deixa de fornecer sustentação ou apoio |

Os efeitos usam os mesmos deslocamentos em [aero.gd](../game/sim/aero.gd), [contact.gd](../game/sim/contact.gd) e na [interface da malha](../game/sim/API.md). O deslocamento em Y do trem já inclui a compressão da suspensão. A física independe da renderização.

## Hipóteses e critérios

| Hipótese | Ensaio | Medida de sucesso |
|---|---|---|
| Os nós transmitem forças até a raiz | Força de 500 N na ponta de uma viga sem montante | Erro de equilíbrio abaixo de 1 N e energia não crescente ao descarregar |
| A asa suporta a faixa normal de manobra | Carga distribuída, tanque cheio, rampa de 3 s e patamar de 4 s | Sem dano permanente a +3,8 g e −1,52 g na configuração limpa e +3 g com flaps |
| O escoamento precede a ruptura | Repetir com carga maior ou com quatro golpes iguais | Deformação residual e perda de rigidez antes da separação |
| A torção realimenta o voo | Recalcular o painel com e sem a torção, conservando o dano | Diferença superior a 100 N e a 200 N·m com o sinal esperado |
| Um obstáculo fino pode ser atingido só pelo movimento dos nós | Deslocar a ponta 1,24 m entre duas posições livres em torno de um tronco de 12 cm | Impulso que freia a ponta sem acelerar o CG imóvel |
| A atualização mantém os voos anteriores | [Ensaios de voo, rotas e acidentes](fisica.md) | Mesmas tolerâncias, seis rotas completas e energia relativa abaixo de 1,15 em 64 impactos |
| O custo cabe no passo fixo | Comparação de exportações Windows em cinco cenários | Acréscimo da mediana do percentil 95 de até 350 µs por cenário |

### Longarina equivalente

O [manual de manutenção de células da FAA, capítulo 1, figuras 1-23 a 1-31](https://www.faa.gov/regulations_policies/handbooks_manuals/aviation/FAA-H-8083-31B_Aviation_Maintenance_Technician_Handbook.pdf#page=40) apresenta longarinas, nervuras e a transmissão de carga por elementos longitudinais e diagonais. O jogo reúne o efeito desses elementos numa viga por semiasa e num apoio vertical no ponto do montante. A aproximação de [Euler–Bernoulli](https://teachbooks.tudelft.nl/computational-modelling/structural_linear/euler_bernouilli.html) relaciona curvatura e momento fletor para vigas esbeltas. Usamos diferenças finitas e pequenas rotações. Uma peça muito dobrada extrapola essa aproximação.

O espaçamento `h` é 1,25 m. Do centro para fora, as estações ficam em `|X| = 0,50, 1,75, 3,00, 4,25 e 5,50 m`. A massa relativa dos quatro nós móveis é 17, 16, 14 e 10 kg, totalizando os 57 kg já atribuídos à semiasa em [flight.gd](../game/sim/flight.gd). A inércia de torção é a massa nodal multiplicada por 0,17 m². Esses valores distribuem a massa existente, sem acrescentar 114 kg ao avião.

Uma força de painel é repartida entre a raiz e os quatro nós nas proporções 23,1%, 32%, 23%, 14,4% e 7,5%. O braço médio é 2,39 m, igual ao do modelo aerodinâmico. O nó fixo transfere sua parcela diretamente à cabine. A carga vertical de cada nó móvel desconta a inércia `mᵢ n g`, com `n` limitado entre −20 e +20 para evitar excitação ilimitada por um pico de contato discreto. A torção aerodinâmica usa um braço efetivo estimado de −0,017 m e uma parcela de até 0,019 m comandada pelo aileron.

Para cada coordenada, `u` é um vetor de quatro deslocamentos, `v` a velocidade relativa e `p` a deformação permanente. Em extensão e torção, o operador `D₁` calcula as primeiras diferenças, tomando a raiz como zero. Em flexão, `D₂ = D₁D₁` dá as segundas diferenças com uma extremidade engastada. A curvatura discreta é `D₂u/h²`. A rigidez de flexão por trecho tem a forma `EI/h³`, a axial `EA/h` e a de torção `GJ/h`.

| Coordenada | Operador | Rigidez inicial na raiz | Início de escoamento por trecho | Escala de dano |
|---|---|---:|---|---:|
| X, axial | D₁ | 2.800.000 N/m | 8 mm em todos | 80 mm |
| Y, flexão vertical | D₂ | 145.000 N/m | 21, 16, 49 e 24 mm | 210 mm |
| Z, flexão longitudinal | D₂ | 1.250.000 N/m | 12, 11, 10 e 9 mm | 130 mm |
| θ, torção | D₁ | 140.000 N·m/rad | 23, 22, 21 e 19 mrad | 420 mrad |

Os valores de escoamento limitam as diferenças locais `Du − p`. O deslocamento da ponta é o resultado das deformações de todos os trechos. As rigidezes recebem fatores 1,00, 0,95, 0,82 e 0,60 em direção à ponta. O montante acrescenta 500.000 N/m na vertical em |X| = 3 m. Em Y, o limite positivo recebe o fator 0,79 com flaps acima de 0,5°. O limite negativo recebe 0,40.

### Passo implícito e deformação permanente

Uma mola explícita muito rígida pode ganhar energia quando o passo é grande em relação ao período de vibração. A integração segue o princípio do passo implícito descrito por [Baraff e Witkin, Large Steps in Cloth Simulation](https://www.cs.cmu.edu/~baraff/papers/sig98.pdf). Aqui cada sistema linear tem quatro incógnitas e solução direta. A matriz inversa é reutilizada até que a rigidez ou o passo mude.

~~~text
K = Dᵀ diag(k) D + K_montante
C = 3 M + 0,002 K
F_el = Dᵀ diag(k) (Du − p) + K_montante u
(M + Δt C + Δt² K) v_novo = M v + J + Δt (F − F_el)
u_novo = u + Δt v_novo
~~~

O impulso nodal é `J`, a força do passo é `F` e `M` é diagonal. O amortecimento de Rayleigh usa 3 s⁻¹ e 0,002 s. O integrador também dissipa movimento de alta frequência. O dano evolui depois da solução elástica. O método reduzido usa o princípio da [projeção de retorno com encruamento](https://comet-fenics.readthedocs.io/en/latest/demo/2D_plasticity/vonMises_plasticity.py.html) em cada coordenada separadamente.

1. Calcula-se o excesso de `Du − p` fora da faixa elástica. Se o valor permanecer na faixa, a referência de repouso fica intacta.
2. Em Y, o excesso é dividido por `1 + 10,3 ℓ b`. O limite básico é `ℓ` em metros e `b` é o fator do sentido de carga. A referência permanente recebe esse incremento e o limite básico cresce `10,3 ℓ |Δp|` antes de aplicar o fator de sentido. Nas demais coordenadas, o excesso inteiro vira deformação permanente.
3. Por trecho, soma-se `|Δp|` de cada coordenada dividida pela escala da tabela. O desgaste `d` fica entre 0 e 1. A rigidez passa a `k₀ (1 − 0,72 d)`. Para reduzir inversões, o cálculo é atualizado quando a norma da variação relativa do vetor de rigidez supera 0,01.
4. O acréscimo no maior desgaste entre os quatro trechos alimenta o dano da peça. A ruptura também considera amassamentos e dano por sobrevelocidade já acumulados. O trecho crítico define a posição do evento de sobrecarga.

O movimento deformado volta ao cálculo aerodinâmico no passo seguinte. A média ponderada dos deslocamentos move o centro de aplicação, a média das torções altera o ângulo de ataque e a inclinação média da semiasa gira a sustentação em torno da velocidade local. Uma torção positiva levanta a borda de ataque em ambos os lados. O eixo passa por Z = 0,08 m.

### Contato, transferência de energia e trem

As 29 sondas da célula usam a forma anterior e a atual. Nas asas, as posições interpolam os nós mais próximos, incluindo a parcela vertical `−θ (z − 0,08)`. A varredura soma o movimento relativo ao deslocamento do corpo no passo. O raio da consulta espacial inclui a maior deformação das duas amostras e o arco de rotação. Se apenas a flexão alcançar um obstáculo, a resposta amortece o movimento local sem acelerar o CG.

Para uma normal de aproximação com velocidade de fechamento do corpo `c`, impulso `j` e massa efetiva `mₑ`, o trabalho retirado é `E = j (c − j/(2mₑ))`. A avaliação inicial do revestimento das peças flexíveis usa 65% do trabalho previsto. Uma separação imediata limita o impulso aplicado ao avião. O cálculo dos nós usa o trabalho do impulso efetivo depois dessa limitação.

Os pesos lineares `wᵢ` repartem o impulso pelos nós vizinhos. Se `b` é o braço da reação em torno de X, a massa inversa local é `a = Σ(wᵢ²/mᵢ) (1 + b²/0,17)`. A velocidade normal relativa `v` inclui os impulsos anteriores do mesmo passo. O impulso local `J` fica limitado por `Jv + aJ²/2 ≤ 0,35 E` e pelo impulso disponível. O teto de energia é 18 kJ nas asas e 5 kJ no trem. É uma partição aproximada que evita adicionar toda a energia da colisão novamente nos nós.

Cada perna resolve a equação implícita de uma massa com três molas diagonais e amortecimento de 1.480 N·s/m. No trem principal, 23% da carga vertical também atua para fora, representando a abertura da lâmina inclinada. A compressão elástica vertical continua a cargo da suspensão original. Só a parte permanente do encurtamento da perna altera sua referência. A soma dos comprimentos dos incrementos plásticos, dividida por 0,38 m, governa a perda de até 63% da rigidez e contribui para a ruptura.

| Perna | Massa | Rigidezes X, Y, Z em kN/m | Limites elásticos X, Y, Z em mm |
|---|---:|---|---|
| Principal, cada lado | 10 kg | 240, 620, 290 | 42, 75, 48 |
| Dianteira | 7 kg | 180, 440, 190 | 31, 70, 38 |

## Resultados reproduzíveis

Na raiz do repositório, execute a bancada e o teste de estabilidade. Os demais voos estão em [Física e validação](fisica.md).

~~~powershell
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/sim_structure.gd
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/sim_stress.gd
~~~

O [manual de informações do Cessna 172S, seção 2, página 2-11](https://storage.googleapis.com/bravosite-assets/POH/Cessna-172S-G1000-POH.pdf#page=47) informa os limites de carga em categoria normal e a referência de projeto de 150% desses valores. Usamos essas referências como pontos de controle da curva de carga. As flechas e os pontos de ruptura abaixo são resultados da simulação. Na bancada, a força vertical em cada semiasa é `n mg/2` e o carregamento é retirado gradualmente em mais 3 s.

| Carga | Flaps | Ponta sob carga | Ponta após aliviar | Resultado |
|---|---:|---:|---:|---|
| +1,00 g | 0° | +4,04 cm | 0 | Elástico |
| +3,80 g | 0° | +15,35 cm | 0 | Elástico |
| −1,52 g | 0° | −6,14 cm | 0 | Elástico |
| +3,00 g | 20° | +12,12 cm | 0 | Elástico |
| +4,50 g | 0° | +19,11 cm | +0,84 cm | Dobra permanente |
| +5,70 g | 0° | +39,64 cm | +13,05 cm | Dobra permanente |
| −2,28 g | 0° | −23,13 cm | −12,59 cm | Dobra permanente |
| +4,50 g | 20° | +33,60 cm | +12,74 cm | Dobra permanente |
| +6,20 g | 0° | +82,60 cm | Peça solta | Ruptura |
| −2,50 g | 0° | −59,30 cm | Peça solta | Ruptura |
| +5,00 g | 20° | +74,66 cm | Peça solta | Ruptura |

A [bancada estrutural](../game/tests/sim_structure.gd) também mede a resposta nos seguintes casos.

* Com 500 N na ponta, o erro de equilíbrio foi de 0,00055 N. Em voo a 85 KIAS, a ponta esquerda subiu 4,18 cm. A diferença em relação ao ensaio estático inclui a contribuição aerodinâmica da cauda.
* Quatro golpes de 5 kJ de energia disponível, separados por 2 s, atuaram diretamente no modelo de longarina em X = −5,10 m. Cada golpe transferiu até 1,75 kJ aos nós. A ponta recuou 10,71, 23,37, 39,44 e 67,53 cm. A rigidez da raiz passou por 88,9%, 75,2%, 55,1% e 28,0% do valor inicial. A peça se separou no quarto golpe. Esse ensaio isola o dano estrutural do amassamento do revestimento.
* No contato completo a 10 m/s, o corpo perdeu 5.139 J e os nós receberam 1.795 J. O dano imediato de 0,200 subiu a 0,361 durante a deformação. A 105 KIAS contra uma árvore, a asa esquerda se soltou com recuo de 29,45 cm na ponta.
* Um golpe para cima à frente do eixo de torção deixou 0,059 rad na ponta. Manter a mesma avaria e retirar só a torção do cálculo aerodinâmico mostrou a contribuição da torção de +589 N de sustentação e −1.413 N·m de rolagem.
* O trem principal cedeu 2,76 cm sob 8 kN para trás por oito passos e voltou ao repouso. Com 21 kN pelo mesmo tempo, cedeu 17,71 cm e conservou 12,91 cm.
* Em 64 impactos com o motor desligado, a energia relativa máxima foi 0,9998, incluindo os modos flexíveis das peças ligadas. A energia interna máxima foi 3.952 J e o maior deslocamento nodal observado foi 0,651 m. O teste é uma verificação numérica de estabilidade.

### Custo em Windows

O [comparador](../game/tests/sim_benchmark.ps1) requer o editor portátil, os modelos de exportação Windows e a revisão Git de referência. Ele monta duas cenas mínimas em `.cache/sim_benchmark/`, exporta em modo de distribuição e verifica se cada trajetória atingiu o resultado esperado. A versão 0.1 usa os arquivos de simulação de `c264387`. Ambiente, obstáculos e script de medição são idênticos nas duas versões.

~~~powershell
& ".\game\tests\sim_benchmark.ps1" -Runs 5
~~~

Godot 4.8 Standard, Windows x86-64, Intel Core i7-11800H. A ordem das versões alternou a cada rodada. O [script](../game/tests/sim_benchmark.gd) cronometrou 7.200 chamadas de `step` por cenário após aquecimento, sem renderização. Cada coluna de tempo mostra a mediana de cinco rodadas para o percentil indicado, em microssegundos.

| Cenário | p50 anterior | p50 atual | p95 anterior | p95 atual | Diferença p95 |
|---|---:|---:|---:|---:|---:|
| Cruzeiro em curva | 34 | 57 | 63 | 81 | +18 |
| Corrida na pista | 56 | 83 | 101 | 164 | +63 |
| Capotamento | 51 | 78 | 97 | 145 | +48 |
| Sequência com colisão de asa | 86 | 108 | 168 | 200 | +32 |
| Passo da batida, matrizes ainda frias | 129 | 153 | 213 | 227 | +14 |

O maior acréscimo entre as medianas foi 63 µs. Na comparação das rodadas individuais pareadas, o maior acréscimo de p95 foi 85 µs. A carga da máquina varia e afeta especialmente as caudas da distribuição. O ensaio isola o custo da simulação e não mede os quadros por segundo da cena completa.

## Limites do modelo

Asas e trem são os subconjuntos flexíveis. Cabine, motor, hélice e empenagem conservam o modelo por zonas. O montante é um apoio equivalente. O jogo não resolve cada barra, rebite, painel de revestimento, flambagem local, propagação de trincas ou contato entre destroços. O grau de dano controla a separação da peça inteira. Uma forma congelada depois da ruptura encerra o cálculo daquela peça. A aerodinâmica usa um painel por lado, com realimentação defasada de um passo. A energia das pernas é aproximada e a troca de impulso não resolve simultaneamente todos os vínculos entre corpo e estrutura. Como consequência, os testes de energia e de flexão qualificam o comportamento numérico para o jogo, sem representar ensaios industriais de resistência ou de segurança.
