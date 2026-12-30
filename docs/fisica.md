# Física do Serra do Vento

As medidas iniciais abaixo descrevem a versão anterior à hélice dinâmica. Consulte os [ensaios com torque e rotação do eixo](helice.md) e a [identificação da resposta manual](resposta.md) para a comparação entre modelos.

O avião é um treinador fictício de asa alta, com motor a pistão, injeção de combustível, hélice de passo fixo e trem triciclo. Os dados publicados do Cessna 172S servem para conferir o desempenho. As reações após estol, os danos e os tempos de recuperação de sistemas são estimativas para o jogo. O simulador serve para entretenimento. Para voo real, valem o manual aprovado de cada aeronave e a instrução de um profissional habilitado.

## Como reproduzir os resultados

Na raiz do projeto, com Godot 4.8 Standard no caminho abaixo, execute cada comando no PowerShell. O último comando, opcional, inclui as colisões da floresta e das construções e requer os recursos do jogo já importados.

```powershell
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/sim_validation.gd
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/sim_structure.gd
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/sim_wet.gd
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/sim_stress.gd
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/sim_routes.gd
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/sim_routes.gd -- populated
```

Os testes retornam 1 se uma verificação falhar. Para acompanhar uma trajetória, substitua `populated` por `takeoff`, `neutral`, `engine`, `fuel`, `pump` ou `wind`. Também é possível combinar as opções, como em `-- populated wind`. Os valores abaixo foram medidos no Windows, com passos de 1/120 s. Pequenas diferenças de arredondamento podem ocorrer em outras máquinas.

## O que foi medido

A [ficha do fabricante](https://cessna.txtav.com/en/piston/cessna-skyhawk) e o [manual de informações Cessna 172S Nav III](https://storage.googleapis.com/bravosite-assets/POH/Cessna-172S-G1000-POH.pdf) fornecem os alvos. A edição consultada incorpora a revisão 4 do manual de operação, de 12 de outubro de 2006. As referências de desempenho vêm da introdução e das figuras 3-1, 5-1, 5-3, 5-5, 5-7 e 5-11.

| Grandeza | Referência | Ensaio | Critério no teste |
|---|---:|---:|---|
| Estol sem potência, flaps recolhidos | 53 KCAS, 48 KIAS | 53,00 KCAS, 48,00 KIAS | ±0,3 KCAS |
| Estol sem potência, flaps 10° | 50 a 51 KCAS | 50,46 KCAS | 50,5 ±0,3 KCAS |
| Estol sem potência, flaps 30° | 48 KCAS, 40 KIAS | 48,00 KCAS, 40,00 KIAS | ±0,3 KCAS |
| Melhor planeio, hélice girando com o vento | 68 KIAS | 68,29 KIAS no assistido e 68,11 no manual | ±1 e ±3 KIAS |
| Razão de planeio, sem vento | Cerca de 9,1 m/m pelo gráfico | 9,375 m/m no assistido e 9,352 no manual | ±0,55 e ±0,70 m/m |
| Subida perto do nível do mar | 730 pés/min a 74 KIAS | 736 pés/min a 74,00 KIAS | ±60 pés/min |
| Velocidade máxima perto do nível do mar | 126 KTAS | 126,33 KTAS, descida residual de 12 pés/min | ±2 KTAS e menos de 50 pés/min em módulo |
| Corrida de decolagem com 10° de flaps | 293 m | 285 m | ±40 m |
| Decolagem até 50 pés sobre a pista | 497 m | 495 m a 56,25 KIAS | ±56 m |
| Corrida de pouso com flaps completos | 175 m | 179 m, toque a 324 pés/min | ±35 m |

A bancada usa pista plana, atmosfera padrão e tanque cheio. A verificação do estol calcula a velocidade de equilíbrio a 1 g no pico da curva de sustentação. É uma conferência dos coeficientes ajustados. Um teste dinâmico separado verifica aviso, estol e recuperação. O ensaio de pouso avalia a distância **desde o toque**, com frenagem máxima. A técnica de arredondamento muda essa distância. A razão de planeio veio da distância horizontal dividida pela altura perdida durante 30 s de voo estabilizado. Para comparar a velocidade máxima, o teste exige simultaneamente potência total, velocidade verdadeira próxima da referência e pequena razão vertical residual.

### Voos na região do jogo

A pista principal está a 750 m acima do nível do mar. Os extremos ficam em Z = +600 m e −600 m e o eixo fica em X = 0. O teste usa o mesmo [terreno e vento](../game/world/region.gd) do jogo. A opção `populated` carregou 110 mil árvores, as construções e os obstáculos. Os trajetos abaixo são entradas dos testes e podem ser repetidos pela [interface da simulação](../game/sim/API.md).

| Ensaio | Entrada do teste | Resultado medido |
|---|---|---|
| Decolagem livre | Z = 561 m, flaps 0°, potência crescente em 0,40/s, cabrar a partir de 55 KIAS até sair do chão | Decolou em 23,02 s a 60,08 KIAS, em Z = 183 m |
| Manche neutro | Mesma corrida, potência máxima e nenhum comando de arfagem | Ainda no solo ao fim da pista, a 97,65 KIAS em 41,28 s |
| Falha mecânica | Z = 4.400 m, 400 m de altura sobre o terreno, 70 KIAS, falha aos 5 s | Tocou em Z = 293 m, parou em Z = 139 m |
| Pane seca | Mesmo início com 0,03135 L utilizável e potência inicial calculada de cerca de 46,3% | Consumo até zerar em 5,000 s. Toque em Z = 335 m e parada em Z = 181 m |
| Bomba mecânica | Z = 3.600 m sobre o rio, 88 KIAS, falha aos 5 s e bomba auxiliar ligada aos 10 s | A hélice ainda girava. O motor voltou a funcionar e a velocidade chegou a 88,12 KIAS aos 32 s |
| Rajadas, corrente descendente e pista molhada | Clima 2, fase zero, Z = 2.400 m, 100 m sobre o solo, rumo 349,8°, 69 KIAS, descida inicial de 390 pés/min, flaps 20° | Toque em X = 0,22 m e Z = 258 m a 314 pés/min. Parada em X = −2,21 m e Z = 37 m |

Nos dois planeios, o ensaio mantém os flaps recolhidos e usa comando de cabrar de 0,70 abaixo de 8 m de altura do centro de gravidade. No cenário com rajadas, usa 0,80 e corrige o rumo com o leme nos últimos 3 m. O teste aciona os freios depois do toque. A reserva da pane seca representa o último volume utilizável. Variar a potência muda o instante da parada.

## Como o modelo funciona

### Referenciais e integração

[flight.gd](../game/sim/flight.gd) mantém posição e velocidade no mundo, velocidade angular no corpo e uma base de orientação. Eixos locais em metros, com +X à direita, +Y para cima e −Z no nariz. As taxas aeronáuticas de rolagem, arfagem e guinada são `(−ωz, ωx, −ωy)`. Rumo zero aponta para −Z e rumo 90° para +X. Os testes conferem os sinais dos três eixos nos dois sentidos. A [documentação dos referenciais do JSBSim](https://jsbsim-team.github.io/jsbsim-reference-manual/user/concepts/frames-of-reference/) explica a relação entre os eixos de corpo e do vento.

Para uma base de rotação `R`, a velocidade relativa ao ar no corpo é `Rᵀ (V − vento)`. A velocidade de um ponto local inclui o termo `ω × r`. A aceleração linear do centro de massa é `R F/m + g`. A aceleração angular é `I⁻¹[M − ω × (Iω)]`, com o momento e o tensor de inércia referidos ao centro de massa atual. A cada passo de 1/120 s, o integrador atualiza as velocidades, aplica impulsos de contato e atualiza a posição e a orientação. A rotação incremental usa quatérnio normalizado. O modelo assume campo gravitacional uniforme e região plana local.

A massa inicial de 1.156,66 kg corresponde a um avião carregado com 200,6 L utilizáveis. O combustível pesa cerca de 0,72 kg/L. A redução da massa altera a sustentação necessária e a inércia. A [transferência de massa](inercia.md) ao separar uma peça ou admitir água na asa atualiza o CG e o tensor completo de inércia. A malha mantém sua origem no CG inicial para evitar saltos das sondas, da cabine e da câmera.

### Aerodinâmica

[aero.gd](../game/sim/aero.gd) separa as semiasas e aplica forças de cauda e momentos de comando. Cada painel sente sua velocidade local e seu ângulo de ataque. A pressão dinâmica é `q = ρ V²/2`. As relações `L = q S CL` e `D = q S CD` seguem a [equação de sustentação da NASA](https://www1.grc.nasa.gov/beginners-guide-to-aeronautics/lift-equation/) e a [expressão de arrasto induzido](https://www1.grc.nasa.gov/beginners-guide-to-aeronautics/induced-drag-coefficient/). A área de referência é 16,165 m² e a envergadura é 11 m.

Antes do estol, a curva de cada semiasa tem inclinação inicial de 5,25 por radiano. O modelo reduz a inclinação ao se aproximar do máximo e faz transição contínua para um modelo de placa inclinada. O estol depende do ângulo local, da incidência dos flaps e das avarias. A rolagem modifica a incidência das duas asas em sentidos opostos. Como ordem de grandeza, o [relatório NASA CR-2605, apêndice A](https://ntrs.nasa.gov/api/citations/19760002914/downloads/19760002914.pdf#page=87) descreve derivadas de estabilidade de um 172 anterior. Usamos `Cmα = −0,83` e `Cmq = −11,4` como aproximações.

A polar limpa adotada é `CD = 0,031 + 0,05965 CL²` longe do solo. O arrasto induzido diminui perto do chão em função da altura da asa. A hélice girando sem potência acrescenta até 0,0195 ao coeficiente de arrasto longitudinal. Esses números foram ajustados ao planeio e à velocidade máxima. A hélice e o [motor IO-360-L2A de referência](https://www.lycoming.com/engines/10437) são aproximados por curvas de empuxo, potência e rotação. A simulação inclui o efeito do fluxo de ar da hélice na cauda e a tendência de guinada e rolagem para a esquerda sob potência.

Em baixa velocidade subsônica, a velocidade calibrada é aproximada pela equivalente, `CAS ≈ TAS √(ρ/ρ₀)`. Uma interpolação dependente dos flaps converte CAS em indicação de painel. Uma obstrução do pitot retém a pressão total, de modo que a leitura muda com a altitude. A física continua usando a velocidade relativa ao ar. O modelo de atmosfera usa a troposfera padrão até 11 km.

### Controles e sistemas

O assistente compensa a tendência de rolagem da hélice, estabiliza a inclinação lateral, coordena o leme e calcula a arfagem em função de velocidade, potência e arrasto. Essas funções usam as superfícies aerodinâmicas disponíveis. Uma falha de profundor ou asa continua afetando o avião. Em planeio sem potência e sem flaps, o alvo é 68 KIAS. No modo manual, o piloto comanda as superfícies com a compensação inicial e o ajuste de trim.

O modelo de injeção exige combustível, mistura, ignição e alimentação por bomba. Magnetos independentes mantêm o motor em funcionamento durante uma pane elétrica. Sem alternador, a energia da bateria cai mais rápido com bomba auxiliar, atuador dos flaps, partida e aquecimento do pitot. A descarga e o desenvolvimento do incêndio são acelerados por escolha de projeto. A [linha de combustível](motores.md) tem ruptura, vazamento, transporte de combustível, aquecimento do escape, ignição e extinção separados. O [ensaio de manobras](manobras.md) descreve a dinâmica em incidência extrema e a transição para a assistência. As panes reproduzem efeitos no jogo, sem pretensão de reproduzir os procedimentos de uma aeronave real. Para contexto, consulte os capítulos 5 a 8 do [manual de conhecimentos aeronáuticos da FAA](https://www.faa.gov/regulations_policies/handbooks_manuals/aviation/phak) e o capítulo 18 do [Airplane Flying Handbook](https://www.faa.gov/regulations_policies/handbooks_manuals/aviation/airplane_handbook).

### Contatos e avarias

[contact.gd](../game/sim/contact.gd) resolve três apoios independentes. A reação normal segue mola, amortecedor e batente progressivo e fica limitada a valores que empurram o avião para fora da pista. O arrasto de rolagem, a força lateral e a frenagem dependem da superfície. Os dois freios principais são independentes e o pedal esterça a roda dianteira. O braço entre cada contato e o CG produz o momento correspondente. A [descrição do modelo de trem de pouso do JSBSim](https://jsbsim-team.github.io/jsbsim/python/FGLGear.html) apresenta a formulação física de referência.

Em tempestade, o pavimento e a grama perdem aderência em função da velocidade de cada roda em relação ao chão. Frear e corrigir a deriva disputam o mesmo limite de atrito. Na bancada sem vento, com freio máximo a partir de 25 m/s, a distância de parada no pavimento passou de 101,9 m a seco para 122,5 m na chuva. A [bancada de aderência](aderencia.md) registra os ensaios, os parâmetros e as limitações.

Contra árvores e estruturas, 29 sondas varrem a trajetória durante o passo. Uma consulta espacial conservadora evita as varreduras detalhadas quando a região está vazia. A massa efetiva do ponto depende do braço `r` e da normal local `n`. Com `a = r × n`, temos `m_ef = 1 / (1/m + a · I⁻¹a)`. A energia normal disponível é `½ m_ef v_n²`. A resposta também considera o atrito tangencial e limita o impulso quando uma peça se solta. Em água, o modelo aplica empuxo de flutuação, arrasto horizontal e resistência vertical crescente com a velocidade de entrada.

O dano fica registrado por semiasa, empenagem, capô/motor, hélice, cabine e pelos três trens. Avarias reduzem sustentação ou autoridade de controle, alteram arrasto, modificam o apoio das rodas e podem interromper o motor. O ponto de maior amassado é fornecido ao modelo visual.

O corpo rígido de seis graus de liberdade carrega duas longarinas flexíveis e três pernas de trem com memória de deformação. A torção muda a incidência aerodinâmica, a flexão altera a normal e o braço da sustentação, e a forma deformada desloca as sondas de colisão. As mesmas estações movem a malha. A [documentação da estrutura](estrutura.md) descreve como os esforços provocam deformação permanente, perda de rigidez e ruptura. As outras peças usam zonas de dano. Os limiares são estimativas de jogo e não permitem prever a resistência de um avião real ou lesões.

Como verificação qualitativa, a bancada reproduz três combinações de atitude, velocidades e superfície inspiradas nos [ensaios de impacto da NASA Langley](https://ntrs.nasa.gov/citations/20160006503) e na [análise dos três experimentos](https://ntrs.nasa.gov/citations/20220019355). A massa, a geometria e o solo das aeronaves ensaiadas diferem dos do jogo.

| Superfície | Avanço | Descida | Atitude inicial | Resposta no jogo |
|---|---:|---:|---:|---|
| Concreto | 18,35 m/s | 7,01 m/s | +1,48° | Trem afetado, cabine intacta, avião em pé |
| Terra macia | 20,91 m/s | 8,75 m/s | −12,20° | Trem dianteiro cedeu, capotamento e danos na cauda |
| Terra macia | 17,34 m/s | 7,19 m/s | +8,00° | Capotamento após o contato do trem dianteiro |

O teste de estabilidade acrescenta 64 impactos determinísticos, incluindo atitudes invertidas, água e obstáculos finos. Verifica valores finitos, orientação ortonormal, velocidade angular, altura do CG e energia mecânica sem motor. Incluindo a energia cinética relativa e a energia elástica das peças ainda presas, a razão máxima entre energia instantânea e inicial foi 0,9998. A margem do teste é 1,15 para acomodar o contato discreto. Esses ensaios cobrem casos específicos e não certificam o simulador ou a resistência de uma aeronave real.
