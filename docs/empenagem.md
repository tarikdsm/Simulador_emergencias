# Forças na empenagem do PT-SDV

A [balança](../game/sim/aero.gd) calcula no voo e no [túnel](tunel.md) as mesmas cargas da empenagem. A versão `pt-sdv/5` corrige o sentido da reação ao defletir profundor e leme. No modelo anterior uma pressão aplicada só na vertical podia fornecer potência ao avião sem uma fonte de energia local. Com vento de cauda, o leme ainda respondia como se o vento viesse do nariz.

A hipótese do ensaio é que uma superfície passiva, sem sopro de hélice, não deve fornecer potência mecânica ao avião em relação ao ar local. A estática em voo normal também deve preservar a calibração do avião completo. Estes são critérios de consistência interna do modelo fictício. Não há dados de túnel real para validar a extrapolação em voo invertido.

## Potência no ponto de aplicação

Sejam **v** a velocidade da origem do corpo em relação ao ar, **ω** a rotação e **r** o braço no mesmo referencial. Em cada estação, a potência vale **F · (v + ω × r)**. Além dessas parcelas há binários livres, que contribuem com **M · ω**. A soma deve coincidir com a potência da força e do momento resultantes na origem. Ao trocar a origem pelo CG deslocado é preciso transformar também a velocidade e o momento.

- **Profundor em escoamento aderido.** O modelo de momento de arfagem determina a carga normal. A componente axial mantém a reação perpendicular à velocidade local. O sopro da hélice é calculado à parte.
- **Profundor em separação.** A normal inclinada mede a incidência e orienta a reação. Para uma deflexão efetiva δ, a componente que cruza a placa é `vn = u_normal cos δ + u_axial sen δ`. Sem sopro, a potência de pressão é proporcional a `−vn² √(vn² + u_axial²) / cos δ`. A deflexão máxima adotada é 0,14 rad.
- **Deriva e leme.** A pressão depende do fluxo que cruza a seção. A inclinação equivalente da normal preserva a autoridade de comando em voo aderido. Fora desse regime, o termo de comando é proporcional à velocidade axial com sinal. O fluxo estritamente paralelo à envergadura da deriva não produz carga lateral na placa.
- **Hélice.** A contribuição alimentada pelo rotor pode realizar trabalho. Um vento de cauda progressivamente reduz o efeito do sopro entre 25% e 100% da velocidade induzida. É uma aproximação de cobertura parcial sem recirculação resolvida.

A incidência absoluta entre 12° e 21° inicia e completa a transição do profundor para pressão de placa. A esteira da hélice retarda essa troca se o vento externo é fraco. Uma transição adicional entre 30° e 60° da seção local cobre a rotação do corpo, mesmo com o nariz alinhado. A deriva também leva em conta discrepâncias entre velocidade local e de referência. O intervalo de 21° a 36° retira a calibração de arrasto aderido. São escolhas de interpolação suave, sem impor atitude, velocidade ou momento angular ao avião. Abaixo de 0,4 m/s as direções usadas para calcular esforços são atenuadas continuamente. Os ângulos indicados mantêm a zona morta.

## Como o arrasto é repartido

A polar do PT-SDV já representa o arrasto do avião completo. Somar mais uma vez toda a parcela axial da empenagem alterava alcance e planeio. As duas semiasas passam a dividir a correção de carga axial quando há escoamento para a frente, empenagem sem deformação ativa e ambas as asas presentes.

A velocidade de referência para a troca é a menor componente de avanço entre a origem e as duas seções das asas. A repartição cresce de zero a plena entre 1 e 5 m/s. Se a troca reduzir o arrasto de uma semiasa, calcula-se quanto é possível retirar sem produzir potência positiva nela. Para cada lado, o limite em newtons é a potência dissipada dividida pela velocidade axial local. Usa-se o menor limite. A transferência diminui suavemente quando a parcela solicitada supera 65% do limite e zera ao atingi-lo. A abertura na asa tem reação e braço próprios, excluídos dessa conta.

O binário de arfagem preserva o momento calibrado durante a redistribuição. Ele consta do balanço, inclusive no cálculo de potência total. As cinco estações de cada asa dividem a reação já corrigida. No [campo de escoamento](../game/sim/flow_field.gd), a circulação aproximada usa a projeção da força total sobre o produto vetorial da direção do vento pelo eixo da superfície. Uma força de arrasto puro deixa de produzir sustentação fictícia no mapa. A regularização da velocidade e do núcleo dos vórtices permanece, com precisão limitada em incidência extrema e fluxo oblíquo.

## Medidas

Na bancada sem rotor, com densidade de 1,225 kg/m³ e comandos positivos máximos, foram medidos os seguintes casos. Os vetores são velocidades do corpo em relação ao ar. O nariz aponta para −Z.

| Condição | Antes | Versão 5 |
| --- | ---: | ---: |
| Potência do profundor a (0, 3, 45) m/s | +1.507 W | −1.679 W |
| Força lateral da deriva a (0, 0, 45) m/s | −401 N | +401 N |
| Força lateral da deriva a (0, 0, −45) m/s | −401 N | −401 N |
| Força lateral da deriva a (3, −45, 0) m/s | −327 N | −21,7 N |

Na primeira linha, a carga vertical permaneceu em +502,40 N. A componente axial passou de zero para −70,80 N. Em 16.245 avaliações de −180° a +180°, o profundor e a deriva passaram, respectivamente, de 780 e 818 casos com potência acima de +0,1 W para zero. O conjunto do avião já dissipava energia nessa varredura. O erro ficava visível ao separar suas superfícies.

Um ensaio adicional usou 90 mil estados com rotação, rajadas, vento reverso, deformação e abertura na asa. Nenhuma amostra sem rotor teve potência aerodinâmica total positiva em relação ao ar. A maior razão positiva entre potência local e produto dos módulos de força e velocidade ficou abaixo de 10⁻⁷, compatível com o arredondamento dos vetores. As rotações até 68 rad/s servem apenas para estresse numérico. Em 260 dos 10 mil estados com rajadas e rotações até 12 rad/s a potência foi positiva em relação ao solo. A diferença corresponde ao trabalho do vento. Um binário também pode transferir potência entre rotação e translação.

Em 966 configurações da bancada o maior resíduo da balança foi 0,001 N e 0,005 N·m. O erro das cinco estações por asa ficou abaixo de 0,0011 N. A carga recuperada da circulação diferiu da projeção em menos de 0,0009 N. Nos seis cenários predefinidos as forças resultantes coincidiram com a base e a diferença máxima de momento foi inferior a 0,0003 N·m. No cruzeiro, a maior mudança de velocidade em cinco pontos de amostragem foi 0,0002 m/s. Com vento cruzado foi 0,2281 m/s. Na incidência de 90°, sem motor e com comandos neutros, o mapa deixou de interpretar 6.814 N de pressão no profundor como carga de circulação.

O [mergulho gravado](manobras.md) ainda chega ao mínimo horizontal no passo 1.349. O valor com o mesmo roteiro passa de 0,0147 para 0,0284 m/s. A simulação antiga e a nova divergem nos quatro exemplos desde o primeiro marco de 30 passos. Na queda, o primeiro acidente se antecipa em um passo. No trecho comparado até 99,1 s o piloto ainda está inconsciente. A [gravação estendida](piloto.md) mostra o retorno da consciência aos 113,100 s. Por isso as gravações devem ser reproduzidas com o modelo correspondente.

## Repetir os ensaios

A partir da raiz do projeto no PowerShell, com o editor portátil, use os seguintes comandos. Todos funcionam sem cena gráfica e sem depender da lista de classes do editor.

```powershell
$godot = '.\.engine\Godot_v4.8-stable_win64_console.exe'
& $godot --headless --fixed-fps 120 --path game --script res://tests/sim_empennage.gd
& $godot --headless --fixed-fps 120 --path game --script res://tests/sim_empennage.gd -- completo
& $godot --headless --fixed-fps 120 --path game --script res://tests/sim_validation.gd
& $godot --headless --fixed-fps 120 --path game --script res://tests/maneuver_audit.gd -- completo
& $godot --headless --fixed-fps 120 --path game --script res://tests/sim_envelope.gd -- completo
& $godot --headless --fixed-fps 120 --path game --script res://tests/sim_tunnel.gd -- --jet-skin
```

A [versão rápida](../game/tests/sim_empennage.gd) verifica sinal, potência, vento variável, sopro, continuidade e estações. O ensaio também atravessa a fronteira de 1 m/s da repartição, o limiar de 0,4 m/s e a troca de sinal no vento lateral de 12 m/s. Variações axiais de ±0,0001 m/s nesses casos não devem gerar diferenças maiores que 0,12 N ou 0,4 N·m. Foram 13.455 verificações e 1.809 estados sem falhas.

Com `completo`, a mesma bateria inclui a varredura angular, os seis presets e 960 combinações de incidência, azimute, comandos, motorização e furo. O log identifica `ANGLES states=16245` e `FIELDS cases=966`. O resultado foi `EMPENNAGE checks=165435 states=18054` com `failures=0`. Verifica-se a razão de potência local positiva abaixo de 10⁻⁶ e o erro relativo no fechamento da potência abaixo de 5 × 10⁻⁶, usando piso de 1 W nos denominadores. O ensaio adicional de 90 mil estados e as comparações da versão anterior foram auditorias de desenvolvimento.

A calibração em voo preservou o estol limpo a 53 KCAS, a razão de planeio assistido de 9,382 e a decolagem em 283,4 m de pista. O retorno da subida invertida a 105 KIAS com quatro segundos de comando atingiu 7,94 KIAS no ápice e 60,76° de incidência máxima. A bateria de manobras completou 583 verificações e a de envelope completou 337 sem falha.

## Custo no passo fixo

A hipótese de desempenho era que compartilhar os braços e as velocidades locais entre os painéis e a repartição reduziria o custo do protótipo sem aproximar ou eliminar etapas da física. A medição isolada intercalou a versão anterior, o protótipo e a correção final. Foram nove blocos de 3.600 chamadas de `Aero.evaluate` por versão e ângulo, sem balança de diagnóstico. Manteve-se velocidade de 45 m/s no plano longitudinal, mais 2 m/s laterais, e rotação local (0,15, 0,02, 0,11) rad/s.

| Incidência | Mediana do acréscimo no protótipo | Mediana do acréscimo na versão 5 |
| --- | ---: | ---: |
| 4° | 3,97 µs | 2,34 µs |
| 17° | 5,31 µs | 1,67 µs |
| 23° | 7,61 µs | 3,15 µs |
| 90° | 5,07 µs | 1,63 µs |
| 177° | 3,47 µs | 0,61 µs |

As diferenças foram calculadas entre blocos pareados antes de tirar a mediana. Um segundo ensaio de 40.800 pares de passos de `Flight` em cruzeiro e estol apontou aumento de cerca de 1 a 2 µs por passo, sem alterar os instantes de entrada e saída do estol nos roteiros comparados. Os tempos dependem da máquina e da carga concorrente. A simulação continua a 120 Hz.
