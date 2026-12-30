# Interface da simulação

```gdscript
const Flight = preload("res://sim/flight.gd")
var f = Flight.new(env)
f.reset(Vector3(0, 400, 2900), 80.0, 0.0, 0.0, 0)
f.fail(&"engine")
f.step(1.0 / 120.0, {"pitch": 0.0, "roll": 0.0, "yaw": 0.0,
    "throttle": 0.0, "brake": 0.0, "flaps": 0, "assisted": true})
aircraft.global_transform = Transform3D(f.basis, f.position)
```

`reset(spawn, speed_kt := 0.0, course_deg := 0.0, descent_fpm := 0.0, flap_deg := 0, initial_fuel_l := 200.6)` reinicia a aeronave completa. Em voo, informe a posição da origem O da célula em metros no mundo, velocidade indicada em nós, rumo em graus a partir de −Z no sentido horário e descida **positiva** em pés/min. Com velocidade zero, o trem se apoia no chão em X/Z e ignora o Y fornecido. O valor de `f.throttle` após o reset é a potência inicial sugerida. O motor parte ligado se houver combustível utilizável. O freio inicia solto. Execute um `step(dt, controls)` por tick, a 120 Hz.

Para a pane seca, use `f.reset(Vector3(0, env.ground(0, 4400) + 400, 4400), 70.0, 0.0, 0.0, 0, 0.03135)`. Com a potência inicial, a reserva utilizável acaba em cerca de 5 s pelo consumo natural. Detecte `not f.engine_running and f.fuel_l <= 0.0`. Alterar a potência muda esse tempo. Para a pane mecânica, omita o último parâmetro e chame `f.fail(&"engine")` aos 5 s.

## Comandos

| Chave em controls | Valor | Efeito |
|---|---|---|
| pitch | −1 a +1 | Positivo puxa o manche e cabra |
| roll | −1 a +1 | Positivo abaixa a asa direita |
| yaw | −1 a +1 | Positivo aplica o pedal direito e esterça para a direita |
| throttle | 0 a 1 | De marcha lenta a plena potência |
| brake | 0 a 1 | Freio dos dois trens principais |
| brake_l, brake_r | 0 a 1 | Freio diferencial opcional |
| flaps | 0, 10, 20 ou 30 | Comando em graus, leva tempo para atingir a posição |
| assisted | bool | Padrão true. Estabiliza a inclinação, coordena a curva e compensa a arfagem |
| auto_rudder | bool | Com assisted desligado, true mantém a assistência só no leme. Os dois em false deixam os três eixos sob controle manual |
| supply | bool | Alimentação disponibilizada pelo cenário, independente da válvula do piloto. Padrão true |
| power_limit | 0 a 1 | Limite de potência imposto pelo cenário, preservando a manete comandada. Padrão 1 |
| trim | −1 a +1 | Compensação adicional, positivo cabra |
| mixture | 0 a 1 | Zero corta a mistura, 1 é rica |
| fuel, ignition | bool | Válvula de combustível e magnetos. Iniciam ligados |
| pump, pitot_heat | bool | Bomba auxiliar e aquecimento do pitot. Iniciam desligados |
| starter | bool | Partida enquanto pressionado |

Manche, pedais, compensador, freios e partida voltam a zero ao omitir a chave. Potência, seleção de flaps, mistura e interruptores mantêm o último comando. O assistente usa as superfícies disponíveis e pode perder autoridade com baixa velocidade ou danos.

## Panes

Use `f.fail(id, source := &"manual")` uma vez para iniciar uma pane. Consulte `f.failures.has(id)`. As falhas coexistem. Para a linha do motor, a chave de disparo histórica `fire` inicia uma ruptura. O estado `fuel_line` indica a linha rompida e `fire` só existe enquanto há chama.

| id | Efeito no jogo |
|---|---|
| engine | Falha mecânica total até o próximo reset, hélice gira com o vento |
| partial | Perda parcial de potência com funcionamento irregular |
| pump | Bomba mecânica inoperante. A bomba elétrica auxiliar permite recuperar a alimentação |
| fuel_leak | Vazamento contínuo no tanque |
| fire | Rompe a linha de alimentação do cofre. A ignição exige vazão, película, escape quente e oxigênio. O corte interrompe o suprimento e a película pode continuar queimando |
| alternator | Perda de carga com descarga gradual da bateria |
| pitot | Obstrução do tubo, afeta a velocidade indicada. Aquecimento pode desobstruir |
| flaps | Flaps presos na posição atual |
| elevator | Profundor travado, compensador com autoridade reduzida |
| aileron | Perda parcial do controle lateral |
| brake_l, brake_r | Falha do freio desse lado |

O cenário pode usar `impact_external(part, point, severity, kind)` entre passos para aplicar uma avaria externa, como a colisão com uma ave. Os parâmetros são a chave da peça, o ponto no mundo em metros, o acréscimo de dano entre 0 e 1 e a origem do evento. O dano é imediato. Somente o próximo `step` publica os eventos correspondentes, inclusive separações e danos em cascata. Esse método não acrescenta impulso ao avião.

Para o [fragmento de meteorito](../../docs/perfuracao.md), `meteor_hit(centre, relative_local, rock_mass, rock_radius)` recebe a posição local da chapa em repouso, a velocidade da pedra em relação ao ponto atingido em eixos do corpo (m/s), a massa em kg e o raio em metros. A função acrescenta o impulso ao avião e à asa esquerda e registra o evento. A chamada ocorre entre passos. O retorno contém `energy_j`, `spent_j`, `impulse_ns`, `residual_local` no mesmo referencial anterior ao choque e `radius` da abertura em metros. Um raio nulo indica choque sem perfuração. Um dicionário vazio indica entrada inválida, impacto fora do vão modelado, asa separada ou impacto já registrado.

## Dados para painel, câmera, áudio e avaliação

* `position` e `velocity` acompanham a origem fixa da malha O no mundo. `basis` vai do corpo para o mundo, `omega` é local em rad/s. `wind` está no mundo e `time_s` conta os segundos desde o reset.
* `cg_local` é o vetor de O ao centro de massa C, em metros no corpo. `cg_position()` e `cg_velocity()` fornecem posição e velocidade de C no mundo. `mass` em kg, `tensor` em kg·m², `inv_tensor` e a diagonal `inertia` descrevem somente o avião remanescente, em eixos do corpo passando por C. O e C coincidem com a composição de referência, sem carga extra, com todas as peças presas e a asa sem água.
* Cada entrada de `fragments` contém `mass`, `fuel_l`, `water_l`, `tensor`, `position` e `velocity` do próprio centro, além de `spin` em eixos mundiais. Use `Fragment.pose(piece)` para o pivô da malha. Consulte o [balanço de massa e inércia](../../docs/inercia.md).
* `ias_kt` é a leitura do velocímetro, `cas_kt` é a velocidade calibrada, `tas_kt` a verdadeira e `gs_kt` a horizontal em relação ao solo. `agl_m` é a altura de O sobre o terreno, `alt_ft` a altitude com elevação base de 750 m, `vsi_fpm` é positiva subindo. `pitch_deg`, `bank_deg`, `heading_deg`, `aoa_deg`, `slip_deg`, `load_g` e `surface` vêm da dinâmica real.
* `throttle`, `rpm`, `fuel_l`, `fuel_flow_lph`, `mixture`, `engine_running`, `battery` (0 a 1), `volts`, `fire` (0 a 1), `flaps` e `flap_target` em graus. `elevator`, `aileron` e `rudder` são as deflexões efetivas normalizadas, com os mesmos sinais dos comandos.
* `air_profile` guarda a referência do ar e `gravity` a aceleração gravitacional. `density_at(h)`, `air_temperature()` e `_pressure()` dão densidade em kg/m³, temperatura local em K e pressão local em Pa. A leitura de `load_g` usa a gravidade padrão também para o modelo estrutural.
* `line_source` identifica a origem da ruptura. `line_flow_lps`, `film_kg`, `exhaust_k` e `ignition_s` medem o vazamento em L/s, a película, a temperatura do metal e o tempo efetivo de exposição. A ruptura é um evento `failure` da peça `fuel_line`. A ignição é `ignition` na peça `engine` com origem `hot_exhaust`. O evento `extinction` na mesma peça indica o fim da dissipação de `fire`. `EngineBay.active_fraction(f)` limita a indicação ao intervalo de ignição ativa e ao oxigênio disponível. Em movimento, a potência, o calor e a avaria usam a massa efetivamente queimada no passo. O identificador da origem em `Flight.fail` pode ser `manual`, `mission`, `random`, `scheduled` ou `scenario`. A simulação também produz as origens `impact` e `bench`.
* `power` mede a demanda filtrada do motor, de 0 a 1. A potência no eixo em W é `f._aero.shaft_torque * f.rpm * TAU / 60.0`. `_aero` também expõe `blade_torque` e `roll_torque` em N·m, `thrust` em N e `advance_ratio` adimensional, convencionado zero com eixo parado.
* `dynamic_propulsion` inicia verdadeiro. Para comparar com a hélice anterior, altere-o **antes de chamar reset**. O campo persiste entre reinícios. Não troque durante a integração ou a reprodução. Veja [dinâmica da hélice](../../docs/helice.md).
* `stall_warning`, `stalled`, `overspeed`, `on_ground`, `crashed` e `in_water` são booleanos. `crashed` indica acidente grave e permanece verdadeiro. A física continua até a parada. `touchdowns` conta toques, `touchdown_fpm` é a última razão de descida no toque, `worst_fpm` o máximo, ambos em módulo. `touchdown_kt` é a velocidade horizontal no toque.
* Os dicionários `damage` (0 a 1), `detached` (bool) e `dents` (Vector3 do centro do maior amassado em coordenadas locais do avião) têm as chaves `wing_l`, `wing_r`, `tail`, `engine`, `prop`, `fuselage`, `gear_l`, `gear_r`, `gear_n`. A fuselagem é a raiz. O dano acumulado muda aerodinâmica, comando e contato.
* `soil` tem as mesmas chaves. Cada valor é um `Vector4(x, y, z, intensidade)`. As três primeiras coordenadas indicam a marca de contato no mesmo referencial de `dents`. O sinal da intensidade identifica terra (+) ou grama (−). O módulo está em [0, 1], com 0 para peça limpa. Após o desprendimento, os contatos da peça continuam atualizando a marca em seu próprio referencial de repouso. O modelo é passivo e não muda massa ou forças.
* `compression` traz quanto cada roda sobe em metros em relação ao repouso, por chave `gear_l`, `gear_r`, `gear_n`. `impact` (0 a 1) decai após contato. `events` contém só os eventos do último passo, cada um com `type` (`touchdown`, `damage`, `detach`, `crash`, `failure`, `ignition`, `extinction`), `at_s` em segundos da simulação, `part`, `position` no mundo, `severity` (0 a 1) e `kind` (origem ou superfície). Leia antes do passo seguinte. Ao rever o voo, `Recorder.advanced_events` reúne os eventos de todos os passos da última chamada a `advance`. Uma busca direta deixa essa lista vazia.
* `_contacts.scrape_j` acumula o trabalho dissipado pelo atrito das sondas da célula com o cenário em joules. A contagem recomeça em `reset` e acompanha o estado no gravador. A diferença entre amostras consecutivas fornece a energia transferida naquele intervalo. Pneus, arrasto na água e peças já desprendidas têm tratamento próprio.
* `flex[part]` é um `PackedVector4Array` de deslocamentos em relação à geometria intacta. Cada `Vector4` traz XYZ em metros no corpo e W em radianos ao redor de +X, inclusive no lado esquerdo. Para `wing_l` e `wing_r`, os índices 0 a 4 correspondem a |X| = 0,50, 1,75, 3,00, 4,25 e 5,50 m. Interpole pelo |X| de repouso. O eixo de torção passa por Z = 0,08 m, com a borda de ataque subindo para W positivo. A estação 0 está presa à cabine. Para cada trem, há somente o índice 0 no centro da roda. Seu Y já inclui `compression[part]`, portanto aplique uma única vez. Uma peça destacada conserva o último estado no instante da separação.
* `frame_flex[part]` expõe 4, 8 ou 9 vetores para `engine`, `fuselage` e `tail`, respectivamente. Aqui W é o gradiente adimensional de deslocamento em Y. `frame_offset(part, point, old := false)` retorna o deslocamento em metros no ponto de repouso em relação ao CG, atual ou do passo anterior. Para `prop` retorna a translação do cubo. A [descrição da célula](../../docs/deformacao.md) detalha os pares de nós e os modos extras da cauda. Consulte o dicionário em cada atualização, pois os vetores publicados são substituídos pelo simulador.
* `hole_delta_pa` é a diferença de pressão assinada no vão aberto em pascals. `perforation` é um `Vector4` com centro XYZ na geometria intacta da asa esquerda e raio W em metros. O raio zero indica chapa sem abertura. `perforation_s` começa em −1 e guarda o instante do primeiro choque aceito. `hole_flow_m3s` é o módulo da vazão de ar, `hole_lift_n` a sustentação retirada com sinal, `hole_drag_n` o arrasto extra e `hole_water_l` o volume estimado de água dentro do vão. Os três sinais aerodinâmicos são recalculados no passo seguinte. `METEOR_CENTER`, `METEOR_TOLERANCE` e `METEOR_RADIUS` definem o alvo, os limites por eixo e o maior raio de abertura.

## Geometria no espaço local

Centro de gravidade inicial na origem, nariz para −Z, direita +X, cima +Y. Valores em metros. Em repouso no plano o CG fica a 1,25 m do chão. Os sufixos `_l` e `_r` referem-se à esquerda e à direita do piloto. As coordenadas das peças, sondas, mossas e deformações permanecem relativas à origem inicial mesmo depois de uma ruptura.

| Região | X | Y | Z |
|---|---:|---:|---:|
| Contato dos trens principais | ±1,27 | −1,25 | +0,38 |
| Contato do trem de nariz | 0 | −1,25 | −1,27 |
| Centro da hélice de raio 0,965 | 0 | 0 | −2,30 |
| Capô | 0 | 0 | −1,65 |
| Extremos da asa, corda média 1,47 | ±5,50 | +0,92 | +0,08 |
| Barriga sob a cabine | 0 | −0,58 | +0,10 |
| Centro dos estabilizadores horizontais | ±0,88 | +0,23 | +5,18 |
| Extremidade do cone de cauda | 0 | +0,23 | +5,98 |
| Topo da deriva | 0 | +1,47 | +5,34 |

## Ambiente injetado

O objeto fornecido em `Flight.new(env)` implementa `ground(x,z) -> float`, `surface(x,z) -> StringName` (paved, grass, dirt, water), `wind(p: Vector3) -> Vector3` em m/s e `sweep(a: Vector3, b: Vector3, radius: float) -> Dictionary`. A varredura retorna o primeiro obstáculo com `position`, `normal` externa no mundo e `kind`, ou dicionário vazio. O solo é tratado separadamente. As alturas de terreno são locais. O vento aponta **para onde** o ar se desloca.

Se houver `may_hit(a, b, radius) -> bool`, retornar falso descarta só os obstáculos dentro desse volume. A rejeição deve ser conservadora. O campo opcional `t` do resultado de `sweep` é a fração percorrida de 0 a 1 e permite resolver primeiro o impacto mais próximo.

Os cenários de referência e os limites da simulação constam em [Física e validação](../../docs/fisica.md). As equações e os ensaios das asas e do trem estão em [Estrutura deformável](../../docs/estrutura.md). Os testes de integração estão em [sim_routes.gd](../tests/sim_routes.gd).


## Perfis de ar, massa e teste de vento

Chame `configure_air(profile)` e `set_payload(kg, arm)` antes de `reset`. Um dicionário vazio restaura a atmosfera padrão. O formato alternativo usa quatro números reais `{"p": 84556.0, "t": 278.4, "h": 1500.0, "g": 9.80665}`. A referência local usa pressão em Pa, temperatura em K, altitude em metros e módulo da gravidade em m/s². A partir dela o cálculo hidrostático acompanha a altitude. Os limites do perfil estão em [atmosphere.gd](atmosphere.gd). Uma chamada inválida devolve `false` sem trocar a referência. O braço da carga pontual é relativo à origem da malha, em metros. Os limites são 150 kg, ±0,60 m em X e Y e ±1,70 m em Z. A tela do túnel usa Y zero.

```gdscript
const Tunnel := preload("res://sim/tunnel.gd")
const Scan := preload("res://sim/tunnel_scan.gd")

var b := Tunnel.new()
b.preset(5)
b.equilibrate()
var with_hole := b.snapshot()
b.set_hole(0.0)
var intact := b.snapshot()
var change_n: float = with_hole.lift_n - intact.lift_n
var scan := Scan.new()
scan.begin(b)
while not scan.advance(16):
    pass
```

* A bancada é um `RefCounted`. Não há recuo do suporte, aceleração do avião ou contato com terreno. `step(1.0/120.0)` atualiza rajada e sistemas. `evaluate()` mede a condição atual, `equilibrate()` estabiliza os eixos e `sample_flight(f)` copia um ponto para ensaio estático. Este último preserva o vento no corpo, as deflexões, o furo e o estado mecânico, elétrico e térmico do propulsor. Uma hélice ou motor solto seleciona `BARE`. A célula de referência está nivelada, sem giro ou outras avarias. Retorna `false` se a referência de ar precisou ser limitada.
* Para [rever a sequência](../play/lab_sequence.gd), inicie `open(rec, marca, passo)` com a gravação pausada. O leitor tem sessão e cursor próprios. Os comandos e marcos compartilhados são apenas para leitura. `advance()` acompanha o relógio de física da raiz e `seek(passo)` pausa e reconstrói o ponto. O leitor chama `follow_flight(f)` em cada amostra sem aceitar ajustes simultâneos. `velocity` é a velocidade do centro de massa sobre o solo na gravação. A posição da bancada é fixa. `close()` libera o leitor sem alterar o gravador de origem.
* O suporte usa `elapsed` em segundos a partir de zero. `motor_origin_s` é a origem de fase da potência intermitente, ou −1 em uma montagem nova. `carried_line` diferencia uma ruptura já presente da ruptura na bancada. A [tabela de campos](../../docs/condicoes-tunel.md#colunas-adicionais-da-balança) define os tempos em relação ao suporte. Nas cópias, não use datas do voo como se fossem datas da bancada.
* [Condições locais](../play/lab_conditions.gd) usa `capture(b, kind, setup_id, name)`, `save(folder, index, data)`, `load_slot(folder, index)` e `restore(b, data, kind, setup_id)`. Monte a geometria neutra antes de restaurar. As deflexões das malhas são reaplicadas pela interface. O índice vai de 0 a 2. A escrita e a restauração devolvem mensagem vazia no sucesso. A leitura inválida devolve dicionário vazio.
* Use `speed`, `incidence`, `azimuth`, `flap_angle`, `gravity`, `height`, `altitude` e `gas_mode` em SI. `set_load(litros, kg, arm)` muda combustível e carga. `set_hole(d)` recebe diâmetro em metros no vão modelado. `set_drive(kind)` recebe `PISTON`, `SINGLE_JET`, `TWIN_JET` ou `BARE`. Cada entrada em `jets` aceita `offset` em metros e `aim(elevation,azimuth)` em radianos. A origem nominal está em `nominal_arm(index)`.
* `points` descreve as forças no corpo, `ledger.couple` contém binários sem braço, `force` soma aerodinâmica e propulsão, `weight` é o peso e `moment` usa o centro de massa. `wing_stations()` devolve dez reações em N no treinador. Não volte a somá-las a `force`. `lift`, `drag` e `side` são as projeções de `aero_force` nos eixos do vento. `thrust` projeta a propulsão em −Z. `balance` é a componente Y de `force + weight`.
* `snapshot()` fornece a linha numérica em SI com colunas nomeadas para rpm, combustível em L, consumo em L/h e outros canais específicos. Quando não há pressão dinâmica, os valores internos convencionais de CL, CD e Cm são zero. Os gráficos e o CSV deixam os coeficientes indefinidos. O [gravador da bancada](../play/tunnel_log.gd) só recebe o estado já calculado.
* Para outras malhas, consulte o [contrato de modelos](../../docs/modelos-tunel.md). A [sonda](flow_probe.gd) e o [campo visual](flow_field.gd) apenas leem a condição de ensaio. Os ensaios de coerência estão em [sim_tunnel.gd](../tests/sim_tunnel.gd).


## Corte, volume e carga distribuída

- `b.lifting` é opcional. Com [ficha de asa finita](../../docs/asa-finita.md), `b.lifting.wing_stations()` devolve os braços, forças e momentos de 32 seções. As 16 primeiras pertencem à esquerda. Cada lado vai da raiz à ponta. Sem essa ficha, uma malha importada usa a [estimativa da superfície exposta](mesh_aero.gd).
- `FlowProbe.place(b, index)` escolhe um ponto. `sample(b, skin)` lê 49 posições no eixo atual. O PT-SDV recebe uma cópia da superfície no estado articulado. O importado fornece a própria superfície. Sem pele, o PT-SDV dispõe do campo analítico, sem oclusão.
- Em [flow_slice.gd](flow_slice.gd), `begin(b, point, extent, plane, skin)` prepara a seção. `advance(columns)` retorna verdadeiro ao concluir a última coluna. Os planos 0, 1 e 2 são ZY, XY e X com −Z. Leia `mask[k]` antes de consultar `flow[k]` ou `quantity(k, metric)`.
- `preload("res://sim/flow_volume.gd").new(cut)` aceita o mapa completo. Execute `run()` uma vez por instância sobre o mapa congelado. Até o fim da tarefa, consulte apenas `progress()` e solicite cancelamento com `stop()`. Aguarde a tarefa antes de liberar seu estado. Em caso de sucesso, `result` é a seção 12 em base zero, `sections` e `bases` guardam as 25 posições projetadas e iniciais. `grid.dx` fornece o espaçamento em metros no corpo, inclusive na adaptação para aberturas pequenas. `bore_measured_m3s` é uma vazão prescrita apenas quando `aperture_faces` contém faces. [Método e ensaios](../../docs/volume.md).
- Fora do passo de voo, [cut_export.gd](../play/cut_export.gd) grava a camada em CSV. Se `volume` estiver definido, seu [exportador VTK](../play/volume_export.gd) grava também os dois campos no mesmo domínio. Preserve o mapa e o volume sem mutações até terminar a escrita.
- Na presença de jatos, `FlowSlice.density_at(i)` fornece a densidade local em kg/m³. Multiplique a velocidade ao quadrado por metade dessa densidade para obter a pressão dinâmica. Nas faces da grade, o campo armazenado é `ρ v / ρ∞`. Use `grid.velocity(k)` para ler a velocidade no centro. Os [contornos das bocas](jet_port.gd) em `volume.ports` informam entrada ou saída em `outlet`, massa por segundo em `expected_kg_s` e `measured_kg_s`, cobertura em `resolved` e situações de recorte ou obstrução em `clipped` e `blocked`. A ausência de uma boca no volume não significa motor desligado.

### Comparação de dois escoamentos

Congele um `FlowField` próprio no ato da marcação, com as poses daquele instante e a superfície correspondente. A amostra da polar muda de incidência ao avançar e não a substitui. O [comparador](flow_compare.gd) recebe a seção pronta do caso atual, o campo congelado e opcionalmente o volume concluído. Chame `run()` em uma única tarefa. Durante o processamento use `progress()` ou `stop()`. Aguarde a conclusão antes de ler o resultado ou liberar as referências. As duas grades devem coincidir em dimensões, origem e espaçamento.

- Se `ready` for verdadeiro, `layer(level, projected)` devolve os vetores de diferença, as grandezas escalares e os limites simétricos para uma camada. Os modos inicial e projetado dessa camada usam o mesmo limite por canal.
- A máscara usa um bit por medição. Zero representa ausência nas duas, 1 ar só na base, 2 ar só agora, 3 ar em ambas. Interprete `flow` apenas no estado 3. Nos demais `quantity()` devolve `NAN`. Os canais são diferença de módulos, diferença de Y e diferença de pressão dinâmica local. A exportação de diferença gera o CSV de 35 colunas, sem VTI.
- Para comparar duas malhas importadas, `TunnelScan.repeat_condition(target)` repõe as condições da marcação e os estados dos turbojatos após montar o segundo corpo. O chamador verifica os limites da caixa neutra e aplica as articulações permitidas. A [comparação de painéis](../../docs/modelos-tunel.md) testa a troca de corpo e de unidade.

## Velocidade e forças de um intervalo

`f.cg_velocity()` e `f.cg_position()` consideram o deslocamento do centro de massa em relação à origem da célula. O [gravador](../play/recorder.gd) oferece `velocity_history()` com tempo relativo ao início do trecho, velocidade horizontal e velocidade vertical nos marcos de 4 Hz. Para uma comparação entre amostras a 120 Hz, use o [cálculo cinemático](../play/trajectory_delta.gd) com os valores dos dois instantes. A fórmula, os sinais e os campos do CSV estão em [manobras](../../docs/manobras.md).

O [índice de contatos](../play/contact_trace.gd) associa ao passo o par peça e origem do evento de maior prioridade. Considera separação, acidente, dano a partir de 0,12 e toque. No [gravador](../play/recorder.gd), `context_tick(at)` e `context_at(at)` buscam o último registro até 180 passos antes de `at`, inclusive. Sem registro, retornam −1 e texto vazio. `contact_ticks()` entrega uma cópia da lista. A rolagem do anel e a retomada eliminam as marcas descartadas. O campo `contacts` é opcional no formato `pt-sdv/5`. A ausência do índice mantém o voo legível. O índice não altera eventos, forças ou os dados dos sensores.

Para medir a dinâmica sem interferir no voo, a [reprodução isolada](../play/force_interval.gd) parte do último marco anterior ao trecho. `launch(gravador, tick_marcado, velocidade_marcada)` usa o cursor como outra ponta. O campo `view.phase` indica o andamento. Use `poll()` no processo de apresentação até terminar. `cancel()` solicita interrupção e `poll(true)` aguarda a conclusão ao sair do programa. Com o estado `ready`, `save(pasta)` inicia a gravação. A tabela temporária permanece disponível se a gravação falhar.

O [medidor](step_forces.gd) opcional é uma referência em `f.meter`, fora do estado persistente. Somente a cópia da análise o instala. Chame `meter.begin_step()` antes de aplicar qualquer evento do intervalo, inclusive os comandos manuais do gravador. Ele lê a massa e as forças utilizadas pelo integrador, a velocidade antes e depois de cada etapa e as mudanças de referência nas separações internas e externas. O vetor `air` representa a velocidade da aeronave relativa ao ar que entrou na avaliação aerodinâmica. Essa leitura pode preceder um impulso externo do mesmo passo.

## Leituras do piloto

Cada `Flight` possui um [occupant](occupant.gd) reiniciado por `reset` e atualizado uma vez no fim de cada passo, inclusive após o acidente. A entrada térmica é a massa efetivamente queimada no cofre naquele intervalo. A leitura do piloto não altera forças, comandos, pontuação ou relógio.

```gdscript
var o := f.occupant
var xyz_g := o.acceleration(o.HEAD)
var peak_g: float = o.peaks[o.CHEST].x
var peak_s: float = o.peaks[o.CHEST].y
var head_k: float = o.sensors[o.HEAD].w
var pressure_pa: float = o.cabin_pa
var o2_pa: float = o.oxygen_pa
var status: String = o.STATUS[o.state]
var reason: String = o.CAUSES[o.cause]
```

A ordem é `HEAD, NECK, CHEST, HIP, LEFT, RIGHT`. Os dois últimos pontos são os pés. As componentes dos acelerômetros são expressas em unidades de 9,80665 m/s², no referencial do avião. `history` contém o segundo, o índice do evento, o índice da causa e a região, com −1 para o conjunto. A posição dos sensores é fixa na célula. A pose animada do ocupante não entra no cálculo.

O [gravador](../play/recorder.gd) armazena 54 canais a cada 1/120 s em `trace`. O intervalo válido é `[start, end]`, inclusive. `trace.values(tick)` obtém uma amostra sem repetir a simulação. A consulta `trace.load_g(tick, region)` calcula o módulo. O arquivo `pt-sdv/5` guarda os sensores e os estados dos filtros e das doses. A validação inclui estrutura, domínios, finitude e coerência temporal antes da restauração. A exportação em CSV acrescenta `pulso_impacto`, `pulso_regiao` e `pulso_janela_ms` calculados sobre os canais existentes. A leitura sob demanda está descrita em [Pulso de impacto](../../docs/pulso.md). Consulte [Piloto](../../docs/piloto.md) para as hipóteses de resposta e a interpretação dos eventos.
