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

`reset(spawn, speed_kt := 0.0, course_deg := 0.0, descent_fpm := 0.0, flap_deg := 0, initial_fuel_l := 200.6)` reinicia a aeronave completa. Em voo, informe posição do CG em metros no mundo, velocidade indicada em nós, rumo em graus a partir de −Z no sentido horário e descida **positiva** em pés/min. Com velocidade zero, o trem se apoia no chão em X/Z e ignora o Y fornecido. O valor de `f.throttle` após o reset é a potência inicial sugerida. O motor parte ligado se houver combustível utilizável. O freio inicia solto. Execute um `step(dt, controls)` por tick, a 120 Hz.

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

Use `f.fail(id)` uma vez para iniciar uma pane. Consulte `f.failures.has(id)`. As falhas coexistem.

| id | Efeito no jogo |
|---|---|
| engine | Falha mecânica total até o próximo reset, hélice gira com o vento |
| partial | Perda parcial de potência com funcionamento irregular |
| pump | Bomba mecânica inoperante. A bomba elétrica auxiliar permite recuperar a alimentação |
| fuel_leak | Vazamento contínuo no tanque |
| fire | Fogo no motor. Fechar o combustível ou cortar a mistura reduz a alimentação das chamas |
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
* `cg_local` é o vetor de O ao centro de massa C, em metros no corpo. `cg_position()` e `cg_velocity()` fornecem posição e velocidade de C no mundo. `mass` em kg, `tensor` em kg·m², `inv_tensor` e a diagonal `inertia` descrevem somente o avião remanescente, em eixos do corpo passando por C. O e C coincidem enquanto todas as peças permanecem presas e a asa está sem água.
* Cada entrada de `fragments` contém `mass`, `fuel_l`, `water_l`, `tensor`, `position` e `velocity` do próprio centro, além de `spin` em eixos mundiais. Use `Fragment.pose(piece)` para o pivô da malha. Consulte o [balanço de massa e inércia](../../docs/inercia.md).
* `ias_kt` é a leitura do velocímetro, `cas_kt` é a velocidade calibrada, `tas_kt` a verdadeira e `gs_kt` a horizontal em relação ao solo. `agl_m` é a altura de O sobre o terreno, `alt_ft` a altitude com elevação base de 750 m, `vsi_fpm` é positiva subindo. `pitch_deg`, `bank_deg`, `heading_deg`, `aoa_deg`, `slip_deg`, `load_g` e `surface` vêm da dinâmica real.
* `throttle`, `rpm`, `fuel_l`, `fuel_flow_lph`, `mixture`, `engine_running`, `battery` (0 a 1), `volts`, `fire` (0 a 1), `flaps` e `flap_target` em graus. `elevator`, `aileron` e `rudder` são as deflexões efetivas normalizadas, com os mesmos sinais dos comandos.
* `power` mede a demanda filtrada do motor, de 0 a 1. A potência no eixo em W é `f._aero.shaft_torque * f.rpm * TAU / 60.0`. `_aero` também expõe `blade_torque` e `roll_torque` em N·m, `thrust` em N e `advance_ratio` adimensional, convencionado zero com eixo parado.
* `dynamic_propulsion` inicia verdadeiro. Para comparar com a hélice anterior, altere-o **antes de chamar reset**. O campo persiste entre reinícios. Não troque durante a integração ou a reprodução. Veja [dinâmica da hélice](../../docs/helice.md).
* `stall_warning`, `stalled`, `overspeed`, `on_ground`, `crashed` e `in_water` são booleanos. `crashed` indica acidente grave e permanece verdadeiro. A física continua até a parada. `touchdowns` conta toques, `touchdown_fpm` é a última razão de descida no toque, `worst_fpm` o máximo, ambos em módulo. `touchdown_kt` é a velocidade horizontal no toque.
* Os dicionários `damage` (0 a 1), `detached` (bool) e `dents` (Vector3 do centro do maior amassado em coordenadas locais do avião) têm as chaves `wing_l`, `wing_r`, `tail`, `engine`, `prop`, `fuselage`, `gear_l`, `gear_r`, `gear_n`. A fuselagem é a raiz. O dano acumulado muda aerodinâmica, comando e contato.
* `soil` tem as mesmas chaves. Cada valor é um `Vector4(x, y, z, intensidade)`. As três primeiras coordenadas indicam a marca de contato no mesmo referencial de `dents`. O sinal da intensidade identifica terra (+) ou grama (−). O módulo está em [0, 1], com 0 para peça limpa. Após o desprendimento, os contatos da peça continuam atualizando a marca em seu próprio referencial de repouso. O modelo é passivo e não muda massa ou forças.
* `compression` traz quanto cada roda sobe em metros em relação ao repouso, por chave `gear_l`, `gear_r`, `gear_n`. `impact` (0 a 1) decai após contato. `events` contém só os eventos do último passo, cada um com `type` (`touchdown`, `damage`, `detach`, `crash`, `failure`), `at_s` em segundos da simulação, `part`, `position` no mundo, `severity` (0 a 1) e `kind` (origem ou superfície). Leia antes do passo seguinte. Ao rever o voo, `Recorder.advanced_events` reúne os eventos de todos os passos da última chamada a `advance`. Uma busca direta deixa essa lista vazia.
* `_contacts.scrape_j` acumula o trabalho dissipado pelo atrito das sondas da célula com o cenário em joules. A contagem recomeça em `reset` e acompanha o estado no gravador. A diferença entre amostras consecutivas fornece a energia transferida naquele intervalo. Pneus, arrasto na água e peças já desprendidas têm tratamento próprio.
* `flex[part]` é um `PackedVector4Array` de deslocamentos em relação à geometria intacta. Cada `Vector4` traz XYZ em metros no corpo e W em radianos ao redor de +X, inclusive no lado esquerdo. Para `wing_l` e `wing_r`, os índices 0 a 4 correspondem a |X| = 0,50, 1,75, 3,00, 4,25 e 5,50 m. Interpole pelo |X| de repouso. O eixo de torção passa por Z = 0,08 m, com a borda de ataque subindo para W positivo. A estação 0 está presa à cabine. Para cada trem, há somente o índice 0 no centro da roda. Seu Y já inclui `compression[part]`, portanto aplique uma única vez. Uma peça destacada conserva o último estado no instante da separação.
* `frame_flex[part]` expõe 4, 8 ou 9 vetores para `engine`, `fuselage` e `tail`, respectivamente. Aqui W é o gradiente adimensional de deslocamento em Y. `frame_offset(part, point, old := false)` retorna o deslocamento em metros no ponto de repouso em relação ao CG, atual ou do passo anterior. Para `prop` retorna a translação do cubo. A [descrição da célula](../../docs/deformacao.md) detalha os pares de nós e os modos extras da cauda. Consulte o dicionário em cada atualização, pois os vetores publicados são substituídos pelo simulador.
* `perforation` é um `Vector4` com centro XYZ na geometria intacta da asa esquerda e raio W em metros. O raio zero indica chapa sem abertura. `perforation_s` começa em −1 e guarda o instante do primeiro choque aceito. `hole_flow_m3s` é o módulo da vazão de ar, `hole_lift_n` a sustentação retirada com sinal, `hole_drag_n` o arrasto extra e `hole_water_l` o volume estimado de água dentro do vão. Os três sinais aerodinâmicos são recalculados no passo seguinte. `METEOR_CENTER`, `METEOR_TOLERANCE` e `METEOR_RADIUS` definem o alvo, os limites por eixo e o maior raio de abertura.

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
