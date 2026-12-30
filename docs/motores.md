# Propulsão e fogo no cofre

O motor a pistão do PT-SDV usa o mesmo cálculo em voo e no [teste de vento](tunel.md). Na bancada é possível trocar o conjunto por um ou dois turbojatos experimentais, inclusive sobre outra malha. Cada eixo tem seu próprio estado. A missão em voo continua com o monomotor.

## Por que o motor pegou fogo?

Consulte **Pausa → Relatório**. A sequência distingue a origem da ruptura, o contato do combustível com o escape quente e a extinção. Para acompanhar o processo, abra **Rever voo → Dados do voo**. O painel mostra a temperatura do metal do escape, a vazão da linha e o estado do cofre.

Uma linha do cofre pode romper por uma pane acionada pelo jogador, um evento da missão, um cenário, uma falha programada, uma falha sorteada se essa opção estiver ligada ou um impacto. O relatório identifica a origem. No impacto a avaria acumulada precisa cruzar 48% no conjunto do motor sem arrancá-lo. O vazamento do tanque é outra falha e, sozinho, não põe combustível sobre o escape.

Na missão 6 do jogo, o ensaio de referência de `sim_envelope.gd` registra a ruptura a **5,00 s**, a ignição a **5,32 s** com o metal a **410 °C**, o comando de fechamento do combustível a **8,66 s** e o fim da indicação residual a **10,67 s**. Os tempos são do modelo de jogo e dependem dos comandos e da condição inicial.

Para testar outra decisão no mesmo instante, copie o ponto para a bancada com **F2 / Create** em **Dados do voo**. A [transferência do cofre](condicoes-tunel.md#levar-um-incêndio-ao-túnel) conserva até o tempo acumulado de ignição e a película junto ao metal. No exemplo de fumaça, fechar a válvula aos 5,300 s do voo evita a primeira chama na bancada. Aos 10 s a chama já está presente. Após o corte, a película se esgota no passo 33 (0,275 s) e o primeiro passo sem queima é o 34 (0,283 s). O indicador residual zera no passo 229 (1,908 s). A avaria permanece em 8,887% do passo 33 em diante.

### Três formas de testar

1. No menu inicial, abra **Teste de vento → Cruzeiro → Motor → Ensaio de vazamento**. Rompa a linha e veja a vazão, a massa de combustível no cofre e o instante da ignição. Feche a válvula. Há uma breve queima do combustível residual.
2. Escolha **Reiniciar com escape frio** e rompa a linha outra vez. Com o motor funcionando, o escape leva tempo para aquecer. Nos quatro primeiros segundos do ensaio a frio há vazamento sem chama. O motor pode atingir o limiar mais tarde.
3. Reinstale o motor e feche a válvula antes de romper a linha. Não há alimentação contínua da película. Compare com o tanque vazio ou a mistura cortada.

A rotação governa a pressão disponível na bomba mecânica. A auxiliar depende de tensão elétrica. A linha modelada fica depois do controle de mistura. A válvula e o tanque governam o suprimento. Desligar apenas a ignição não impede que uma hélice em autorrotação acione a bomba.

### Hipóteses térmicas

O [cofre](../game/sim/engine_bay.gd) integra uma temperatura concentrada do metal em kelvin e a massa de uma película em kg. O balanço aproxima a fração de calor do combustível transferida ao metal, a troca com os gases, o resfriamento pela corrente de ar, o sopro da hélice e o calor das chamas. A temperatura mostrada é a do metal na região do vazamento. Não é uma leitura da temperatura dos gases nem da cabeça do cilindro.

A linha rompida libera até 0,0065 L/s. Parte do líquido acumulado sai com a ventilação. Para iniciar as chamas, o modelo exige alimentação ativa, pelo menos 0,85 g na película, metal a 623,15 K ou mais e exposição efetiva de 0,12 s em densidade suficiente. A densidade do ar modula a disponibilidade de oxigênio. Quando o suprimento termina, o combustível restante se dispersa ou queima. A imersão e a separação do motor removem a fonte de fogo da célula.

A taxa máxima de queima no cofre é 4 g/s, limitada pela massa disponível, pela intensidade da chama e pelo oxigênio. Abaixo de 2,5% da intensidade nominal, o suprimento já não sustenta a chama inicial. A 43 MJ/kg, a queima de 4 g/s libera 172 kW. Adotamos transferência de 18 kW nesse regime, cerca de 10,47% da energia química. Para cada grama efetivamente queimada, o metal recebe 4,5 kJ e a avaria aumenta 0,575 ponto percentual.

O indicador `fire` pode levar até 1,64 s para zerar depois de a película secar. A chama, a luz e o som de fogo seguem a ignição ativa. A fumaça residual acompanha a dissipação. O ajuste estacionário deixa de descontar potência por causa da fumaça. Sem queima, o fogo deixa de aquecer o metal e de danificar o conjunto, mesmo durante esse intervalo. Se a válvula for reaberta durante o decaimento, a película precisa voltar a atingir a massa mínima e cumprir o tempo de exposição ao metal quente. O indicador residual não é fonte de ignição.

Em voo, as perdas pela linha e pelo tanque reduzem o volume disponível para os cilindros. No último passo, o motor fornece torque só durante a fração de tempo abastecida. A hélice continua sob ação do ar e do atrito no restante do passo. O indicador de vazão do motor usa o consumo médio desse intervalo. O cálculo do aquecimento pelo escape usa a mesma quantidade de combustível.

As taxas, os limiares e a capacidade térmica são hipóteses da alfa. Não foram identificados em ensaios de ignição. A composição do combustível, a forma do jato, a química de combustão e a ventilação interna não são resolvidas. O suporte de ensaio repõe a massa consumida e corta a alimentação aos 64% de avaria para impedir que o motor se desprenda. A lógica de avaria em voo permite perda do conjunto.

### Verificação de combustível e calor

Rode a [bateria térmica](../game/tests/sim_thermal.gd) a partir da raiz do projeto.

```powershell
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/sim_thermal.gd
```

A hipótese é que diminuir a alimentação reduz o calor e o dano, até a extinção. O teste mantém as condições de ar e velocidade de uma partida a 88 KIAS e 1.000 m acima do terreno. Após quatro segundos com a linha rompida e o escape quente, corta os magnetos e varia a mistura. A hélice continua girando ao vento. O teste calcula a massa que saiu da película por queima, descontando a ventilação. Também reconstrói o calor recebido pelo metal a partir da temperatura e das perdas por resfriamento, a cada 1/120 s.

| Mistura após o corte | Massa queimada nos 6 s seguintes (g) | Calor da chama recebido pelo metal (kJ) | Intensidade final |
| ---: | ---: | ---: | ---: |
| 0 | 1,213 | 5,457 | 0 |
| 0,08 | 1,213 | 5,458 | 0 |
| 0,15 | 2,221 | 9,993 | 0,042 |
| 0,30 | 8,770 | 39,466 | 0,317 |
| 1 | 24,000 | 108,000 | 1 |

Antes do ajuste, uma vazão positiva arbitrariamente pequena podia manter o fogo máximo. A 0,08 de mistura, entre o 11º e o 16º segundo do ensaio, a película liberava apenas 174 J de energia química enquanto o modelo enviava 90 kJ ao metal. Na repetição corrigida, a chama desapareceu a 5,94 s e não transferiu calor nesse intervalo tardio. Nos seis ajustes de mistura, incluindo 0,075001, o erro do balanço de calor por passo ficou abaixo de 0,000001 J.

O ensaio também combina oito volumes finais do tanque com e sem vazamentos pela linha e pelo tanque. O erro de volume foi inferior a 10⁻¹² L em cada passo testado. A bancada verifica o trabalho no eixo, a bomba auxiliar com o eixo parado, a perda de alimentação elétrica, a reabertura da válvula com o metal quente ou frio e a ausência de dano por chama sem combustível. O [ensaio de inércia](../game/tests/sim_inertia.gd) cobre o caso complementar de desprendimento do conjunto durante a queima.

## Motor a pistão e hélice

Em **Motor → Parâmetros do motor**, edite potência nominal, diâmetro da hélice e inércia. Para isolar a contribuição da inércia, estabilize a rotação, faça o mesmo corte em dois ensaios e observe a diferença na desaceleração. Para avaliar a tração estática, zere o vento. O sopro continua presente. Para ver a hélice em autorrotação, corte o motor com vento vindo do nariz.

O [modelo de passo fixo](helice.md) usa o balanço entre torque do eixo e torque das pás. O conjunto inicial tem 134,226 kW nominais a 2.700 rpm, diâmetro de 1,9304 m e inércia equivalente de 1,45 kg·m². No suporte, as faixas de ajuste são 60 a 180 kW, 1,68 a 2,12 m e 0,6 a 3 kg·m². As forças e os torques nas pás escalam com a quarta e a quinta potência do diâmetro quando a razão de avanço é constante.

A potência instantânea é o produto entre torque e velocidade angular. O modelo limita o trabalho positivo a 36% da potência química fornecida, com poder calorífico de 43 MJ/kg e 0,72 kg/L. O fluxo máximo de referência tem 20% de margem sobre 49 L/h e acompanha a potência instalada. Uma perda quadrática atua acima da rotação nominal. Esses parâmetros limitam a extrapolação. O aviso de Mach na ponta a partir de 0,85 identifica uma faixa em que a aproximação incompressível perde qualidade. O modelo não prevê ondas de choque ou falha de pá por excesso de rotação.

O teste de 30.996 pontos compara 12 condições de ar, três potências, três diâmetros, 41 velocidades axiais entre −100 e +100 m/s e sete manetes. Antes desta correção, 67 pontos saturavam a 4.200 rpm e o rendimento calculado chegava a 60,56%. Depois, o máximo ficou em 3.823,5 rpm com rendimento até 36%. O maior resíduo de torque em rotação foi 0,000125 N·m. A hipótese foi limitar a energia disponível e contabilizar as perdas fora da faixa nominal. A verificação mede coerência interna, sem equivalência com uma curva de banco real.

## Instalação de turbojatos

Em **Motor → Instalação**, escolha **Dois turbojatos**. Use **Decolagem** com ambos ligados e espere estabilizar. Com a instalação inicial, cada jato fornece aproximadamente 1.067,5 N axiais e 9,0 N para cima. O braço em cada lado vale 1,95 m. Após o corte do direito e a estabilização, a guinada para a direita aumenta em aproximadamente 2.081,6 N·m.

- **Posição dos motores** permite escolher o lado, editar X, Y, Z e direção do vetor de tração e medir a contribuição individual para os momentos. O ajuste simétrico reposiciona os dois em X.
- **Parâmetros do motor** ajusta a área do bocal, razão de pressão do compressor, temperatura de referência na entrada da turbina, inclinação e tempo de resposta de cada eixo. A componente longitudinal entra em **Tração**. A força completa entra na resultante e no produto vetorial com o braço a partir do centro de massa.
- O painel discrimina empuxo bruto, parcela de admissão e pressão residual. A esteira laranja acompanha a posição, a direção e o jato de saída de cada unidade.

O [turbojato](../game/sim/turbojet.gd) usa gás ideal, compressão, adição de calor, trabalho da turbina para mover o compressor, perdas e expansão em bocal convergente. O cálculo distingue bocal estrangulado e adaptado. Para cada motor, a força axial é a vazão total de saída vezes a velocidade de escape, menos a vazão de ar vezes a velocidade axial de entrada, mais a diferença de pressão de saída multiplicada pela área do bocal. São usadas a [equação de empuxo da NASA](https://www1.grc.nasa.gov/beginners-guide-to-aeronautics/thrust-force/) e a [aproximação de disco para a hélice](https://www1.grc.nasa.gov/beginners-guide-to-aeronautics/propeller-thrust/).

A admissão conserva a energia do ar captado em todas as direções. Só o avanço contribui para a recuperação de pressão dinâmica. A componente lateral ou reversa reduz a pressão total disponível em até 15%, hipótese simplificada para a tomada de ar. Quando a pressão antes do bocal não supera a externa, o ciclo prevê vazão, queima e força nulas. Nesse caso, a temperatura de saída calculada no CSV não representa um jato de gás em movimento.

O vento também produz força **perpendicular ao eixo**. No CSV, use o vetor unitário do motor obtido de `heading_rad` e `tilt_rad`, e o vento no corpo dado por `wind_x_ms`, `wind_y_ms` e `wind_z_ms`. Para cada prefixo `jet1_` ou `jet2_`, a força é `eixo × (gross_n + pressure_n) + vento × air_kgs`, com multiplicação por escalares. A coluna `ram_n` é assinada e `jet1_n` e `jet2_n` são projeções no eixo de cada unidade. A tração da balança é a projeção da soma na direção do nariz. A coluna `side_n` mede a força aerodinâmica lateral. As colunas `fx_n`, `fy_n` e `fz_n` incluem a reação completa dos motores.

### Ensaios de admissão e corte

Use o motor de série da bancada a 100%, sem inclinação nem desvio, a 101.325 Pa e 288,15 K. Os valores são referências do simulador.

| Condição | Resultado esperado |
|---|---|
| Vento de 60 m/s vindo da direita | O motor capta 1,670 kg/s e recebe 100,2 N para a esquerda. A força axial é 873,4 N. |
| Vento de cauda de 60 m/s | A admissão acrescenta 100,2 N no eixo. A força axial chega a 973,6 N. |
| Corte em ar parado a 120 Hz | A força inicial é 1.189,65 N. A maior variação por passo cai de 1.189,65 para 154,74 N. A vazão zera em 0,108 s, após consumo de 2,20 g durante o fechamento. |
| Ar parado a 180 K, de 12.000 a 180.000 Pa | O bocal atinge Mach 1. A vazão e a força mudam pelo mesmo fator 15 da pressão. |

A válvula leva 0,18 s para percorrer o curso completo. A abertura modula o aquecimento e o combustível efetivamente queimado. O fluxo pode cessar antes do fim do curso. O [ensaio automático](../game/tests/sim_tunnel.gd) exige variação inferior a 20% da força estática por passo no corte com respostas de eixo de 0,35, 1,3 e 5 s. Também confere a quantidade de movimento em três eixos e o balanço de entalpia do fluxo, incluindo a energia cinética, a combustão e a perda mecânica.

Os jatos são experimentais. O tempo da válvula é uma hipótese de projeto. A rotação relativa segue uma resposta de primeira ordem com partida assistida implícita. Os momentos medidos vêm das forças nas fixações. A energia armazenada no rotor, o torque de aceleração do eixo e a partida detalhada ficam fora do modelo. A montagem mantém a massa selecionada para o corpo de prova. O desenho dos suportes é ilustrativo. Não se verifica colisão entre carenagem e asa, nem se recalibram a resistência dos suportes, o arrasto da nacele, a deformação ou a massa instalada. Não há mapas de compressor, surge, pós-combustão ou incêndio específico de turbinas. O calor do cofre e o teste de ruptura pertencem ao conjunto a pistão.

## Medir as esteiras no túnel

Em **Motor → Instalação**, escolha um ou dois turbojatos. Para repetir as referências abaixo, deixe a manete em 100%, estabilize os eixos, selecione ar a 101.325 Pa e 288,15 K e comece com vento zero. Abra **Sonda 3D → Posição** e alterne entre **Admissão 1** e **Jato 1**. Com dois motores, o número 1 corresponde ao esquerdo. Em **Mapa 2D**, a seção **Frontal XY** mostra a distribuição transversal quando o eixo do motor está alinhado ao avião.

| Estação no jato de série | Velocidade | Densidade | Pressão dinâmica | Vazão de massa |
|---|---:|---:|---:|---:|
| Admissão | 11,75 m/s | 1,225 kg/m³ | 84,6 Pa | 1,99438 kg/s |
| Saída | 575,07 m/s | 0,44103 kg/m³ | 72.925,9 Pa | 2,02899 kg/s |

A diferença de vazão corresponde ao combustível. A leitura de pressão dinâmica usa a densidade local e o módulo da velocidade, `q = ρ ‖v‖² / 2`. Na saída, o fluxo de quantidade de movimento vale 1.166,81 N. A diferença de pressão do bocal acrescenta 22,84 N aos 1.166,81 N, totalizando 1.189,65 N em repouso. A pressão dinâmica por si só não mede esse empuxo.

Com vento de 60 m/s vindo da direita, os gases deixam o bocal no eixo a 514,14 m/s. A mistura com o ar desvia a esteira para a esquerda mais adiante. O vento de cauda de mesmo módulo muda a parcela de admissão e reduz o alcance do jato. A integração das linhas se encerra ao detectar oscilação em torno de um ponto de estagnação. Ao cortar o combustível, as linhas laranjas somem quando termina a queima. A cápsula continua bloqueando a sonda em seu interior. Com o eixo parado e vento alinhado de frente a 100 m/s, a tomada ideal ainda repassa 0,98 kg/s de ar frio e a velocidade de saída acompanha o vento. O modelo desconsidera a resistência residual das pás internas nesse regime.

### Montagem e posições de medição

No PT-SDV, o jato único fica sob a fuselagem, com centro de fixação em (0, −0,90, 0,85) m. O conjunto duplo fica em (±1,95, −0,12, −0,18) m. Os braços são medidos até o centro de massa ao calcular os momentos. Com o centro de massa na origem, o motor único da referência estática gera +1.070,69 N·m em arfagem. A massa e a posição do centro de massa permanecem as selecionadas na bancada.

O arranjo anterior do motor único colocava o escape dentro da carenagem de nariz. A sonda ficava oculta e, em ar parado, nenhuma das oito linhas do jato aparecia. No arranjo atual, o ensaio com a malha do PT-SDV confere 120 seções com 24 raios por cápsula e nove trajetórias paralelas ao eixo por 7 m. As três posições padrão passaram sem interseção com a célula. O fundo da cápsula ventral fica 9,5 cm acima do plano das rodas. A sonda fica livre e há oito linhas por motor em operação. A montagem editada pelo jogador pode interceptar a estrutura. A simulação não recalcula as cargas estruturais da instalação.

Em malhas importadas, a fixação inicial usa Z igual a metade da maior dimensão de referência, com os motores voltados para a frente. Ajuste a instalação à geometria real do modelo. As cápsulas conservam suas dimensões físicas inclusive em modelos de pequena escala.

A [cápsula](../game/sim/jet_pod.gd) usa o mesmo referencial da balança. O eixo de fuga aponta no sentido oposto ao vetor de tração. Ao longo dele, as faces de admissão e de saída ficam a −0,5475 m e +0,7795 m da fixação. O raio de entrada é 0,21 m. O raio de saída é `√(área/π)`, cerca de 5,05 cm no motor de série. A sonda de admissão fica 15 mm à frente da entrada e a de saída, 25 mm após a boca. Para facilitar a integração, cada estação ajusta a extensão inicial a 48 vezes o passo da grade.

| Estação | Passo inicial | Extensão do perfil de série |
|---|---|---:|
| Admissão | `√(área da entrada/325)` | 0,99105 m |
| Jato | `√(área da saída/37)` | 0,7058 m |

Com eixo alinhado, a grade frontal cobre 325 centros na admissão e 37 na saída. Inclinar o motor, mover o centro ou mudar a extensão altera a discretização. A projeção do [volume local](volume.md) também pode alterar a leitura em relação ao campo inicial.

### Hipóteses e verificação das esteiras

O [campo de velocidades](../game/sim/flow_field.gd) serve às linhas, à sonda e ao corte inicial. A balança recebe os esforços diretamente dos motores. O ensaio exige que a vazão recuperada no corte fique a menos de 0,001% da prevista pelo motor. A medição combina dois motores, bocais de 30, 80 e 180 cm², ar parado e ventos frontal, lateral e de cauda a 60 m/s. Nas 48 seções de entrada e saída, o maior erro relativo foi de 0,000037%.

Para representar a mistura, o modelo define um núcleo e uma transição radial cúbica. A partir de um raio após a boca, o núcleo diminui 0,10 m por metro de percurso até desaparecer e a espessura da transição cresce 0,27 m por metro. O perfil `f` é normalizado pela integral radial do seu quadrado. A fração `a` de gás quente combina os volumes específicos do ambiente e do escape. A solução positiva de `ρ(a) a² = ρ_saída f²` ajusta a amplitude da velocidade na mistura sem mudar o estado nas duas bocas. Essa aproximação ignora evolução de entalpia, ondas de choque, química e turbulência resolvida.

Para um jato isolado em ar parado, a meta é recuperar o empuxo bruto pela integral de `ρlocal v_axial²` com erro abaixo de 0,1%. O perfil anterior perdia 56,57% do fluxo de quantidade de movimento na verificação com densidade de saída fixa. Com a mistura corrigida, a integração de 800 anéis de igual área por seção, na boca e a 0,3, 0,5, 1, 2 e 5 m, apresentou erro máximo de 0,00079% usando a densidade local. A mesma identidade não é imposta na interação entre jatos, no vento oblíquo ou após a projeção do volume.

### Tração, molinete e giro da esteira

Em **Cruzeiro → Motor**, pressione **F2** para ir à sonda da hélice. Se a régua já estiver em outro ponto escolhido por você, use **Sonda 3D → Posição → Hélice**. A estação acompanha o diâmetro e situa a mira a 70% do raio na metade esquerda do avião, 0,15 raio depois do disco. **Mapa 2D** abre em **Frontal XY → Vertical**. A mira está a 14 células à esquerda do eixo. Avance 28 células para medir o ponto simétrico. A diferença entre as duas leituras de Y permite ver o giro mesmo quando o capô desvia o vento para cima em ambos os pontos.

Para testar o corte, use 54 m/s de frente, vento vertical e rajada em zero, atmosfera padrão a 0 m e manete a 68%. Estabilize a rotação e marque a base. Desligue a ignição e estabilize outra vez ou deixe o eixo desacelerar. No mapa, **Comparar** apresenta a diferença em cada posição. No [volume 3D](volume.md), as doze linhas douradas partem do disco e seguem o campo já corrigido junto às paredes. O sentido vem da velocidade local, inclusive quando o vento passa pela hélice em direção ao nariz.

A [esteira da hélice](../game/sim/prop_wake.gd) usa o empuxo assinado e o torque aerodinâmico das pás. O modelo de eixo mantém separadas a carga das pás, a ação do motor, a inércia e as perdas. A condição de molinete exige rotação e torque resistente negativo. Com avanço suficiente, a tração pode ficar negativa antes que o ar passe a fornecer torque ao eixo.

* No disco isolado com vento frontal de velocidade U, o incremento axial distante Δu satisfaz `T = ρ A (U + Δu/2) Δu`. A raiz de indução fraca vale também para o disco que extrai potência do escoamento. O tubo de corrente se contrai sob tração e se expande em frenagem.
* Nas seções a jusante, uma transição cúbica na borda distribui o incremento axial e a rotação entre o núcleo e o ar exterior. As amplitudes usam as integrais de quantidade de movimento axial e de momento angular do perfil misturado. No ar, o sinal do torque em torno de +Z é oposto a `blades_nm`. A hipótese do teste é recuperar tração e torque a partir dessas duas integrais com erro abaixo de 0,02% da referência, usando escala mínima de 1 N e 1 N·m.
* No CSV da bancada, `wake_ms` é o incremento assinado na direção da cauda. O valor negativo indica frenagem do escoamento que vem do nariz. Em vento de cauda, sobrepõem-se uma resistência passiva ao escoamento reverso e o sopro das pás em rotação. O mapa não resolve recirculação, vórtices de ponta individuais ou esteiras pulsantes das pás.
* A referência para o balanço anular é o [apêndice A do relatório SAND2017-11288](https://www.sandia.gov/app/uploads/sites/273/2025/02/LEE_Wilcox_SAND2017-11288.pdf#page=83). O capítulo [Aircraft Propellers da Embry-Riddle](https://eaglepubs.erau.edu/introductiontoaerospaceflightvehicles/chapter/propellers/) discute o disco atuador e a potência que acompanha a rotação da esteira. O ajuste de mistura nesta versão é próprio do jogo.

A [regressão](../game/tests/prop_wake.gd) integra 1.400 anéis por seção em cinco planos e três diâmetros. Isola o efeito das pás pela diferença com o mesmo campo sem a esteira. A tabela mostra a integral a dois raios do disco com diâmetro de 1,9304 m e densidade de 1,225 kg/m³. Sinais de torque referem-se ao ar.

| Vento, ignição e manete | rpm | Tração da balança (N) | Antes (N) | Agora (N) | Torque esperado e obtido (N·m) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Ar parado, ligada, 100% | 2.350 | 2.455,16 | 2.455,16 | 2.455,16 | −474,73 |
| 54 m/s, ligada, 68% | 2.290 | 1.113,66 | 1.279,99 | 1.113,66 | −346,02 |
| 54 m/s, cortada | 1.438 | −529,60 | 0,00 | −529,60 | +60,97 |

O torque estático recuperado antes era −105,93 N·m. A maior diferença relativa de tração na nova série frontal foi de cerca de 0,0009%. Nos casos a partir de dois raios, o ganho de potência cinética não ultrapassou a potência entregue pelas pás dentro da tolerância de 0,1%. Ao cortar a ignição a 54 m/s, a tração inverteu no passo 34 e o torque no passo 63. Ao religar, o torque inverteu no passo 6 e a tração no 31.

O teste integral vale para o disco isolado. A sonda mede o conjunto, que inclui o desvio pela fuselagem, a circulação das superfícies e, no volume, a condição impermeável das paredes. Com a hélice sob potência, a diferença de velocidade vertical entre os dois lados foi +4,96 m/s no campo inicial e +5,08 m/s no volume. Em molinete passou para −0,93 e −0,95 m/s. As 3.356 ligações das linhas douradas nos quatro ensaios de [volume](../game/tests/volume_play.gd) ficaram livres de interseção com a superfície.

### Custo da consulta antes do ajuste da hélice

No Godot 4.8 sem janela, a comparação alternou as duas versões na condição de decolagem, com os mesmos pontos de fixação e a mesma pele. A hipótese foi manter a mediana da travessia de 49 amostras abaixo de 1 ms mesmo com a máscara de cada cápsula e a mistura local. Depois de duas passagens de aquecimento, cada versão realizou dez passagens com 25 leituras e uma geração de linhas por passagem. Os tempos abaixo são as medianas locais em milissegundos.

| Instalação | Sonda anterior | Sonda atual | Linhas anteriores | Linhas atuais |
|---|---:|---:|---:|---:|
| Hélice | 0,206 | 0,209 | 8,66 | 13,12 |
| Jato único | 0,217 | 0,389 | 11,27 | 13,75 |
| Dois jatos | 0,229 | 0,403 | 16,70 | 17,21 |

A geração das linhas ficou mais cara, em particular na hélice. A medição usa um trabalhador e inclui a integração das trajetórias. No jogo essa tarefa é dividida em três partes e reaproveitada enquanto as condições permanecem estáveis. Os valores não medem o tempo de quadro nem o custo do volume 3D.

## Reprodução

Na raiz do projeto, use o editor portátil com o projeto importado.

```powershell
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/sim_shaft.gd
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/prop_wake.gd
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/sim_envelope.gd
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/sim_tunnel.gd
& ".\.engine\Godot_v4.8-stable_win64_console.exe" --headless --path game --script res://tests/sim_tunnel.gd -- --jet-skin
```

Os ensaios conferem o eixo, o consumo, a partida, o corte, as condições de ignição, a reprodução da falha, o isolamento, a rotação dos dois motores e o momento de forças. A opção `--jet-skin` inclui a pele importada do PT-SDV na verificação das folgas e das linhas. Os valores acima são parâmetros de entretenimento. Não são limites operacionais ou procedimentos de emergência.
