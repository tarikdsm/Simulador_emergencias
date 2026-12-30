# Asa finita no túnel de vento

Em **Modelo → Montar planador de ensaio**, escolha **Neutralizar superfícies** e observe a asa e a cauda separadamente. O [planador](../game/art/plane/planador.glb) contém uma ficha numérica para calcular a sustentação de asas de envergadura finita. A [balança](../game/sim/tunnel.gd) usa uma única estimativa de força aerodinâmica por vez. Com a ficha, ela soma as reações das superfícies declaradas e o arrasto do corpo. A malha continua delimitando a passagem das linhas de corrente e a área projetada.

Sem a ficha, valem as [estimativas por pressão na malha](modelos-tunel.md). Uma dobradiça pode funcionar nos dois casos. O PT-SDV tem o seu próprio modelo de voo. A ficha de asa finita aplica-se à bancada.

## O que medir

No planador sem motor, a 32 m/s, atmosfera padrão a 1.500 m, ataque de 6°, azimute zero e comandos neutros, o ensaio calculou 4.933 N de sustentação, 255 N de arrasto e −2.068 N·m de momento de arfagem no CG. O suporte equilibra a força e o momento restantes. Para comparar configurações, mantenha o mesmo vento e mova um comando de cada vez.

- **Ailerons** alteram a carga em sentidos opostos e produzem rolagem. O curso do lado que sobe pode ser maior.
- **Flaps** mudam a incidência efetiva da faixa interna e o arrasto. Em ângulos elevados a separação pode limitar o ganho de sustentação.
- **Profundor** altera a carga do estabilizador horizontal. O braço até o CG entra no momento de arfagem.
- **Leme** desvia a reação da deriva. Com vento vindo da direita, a força sobre a deriva aponta para a esquerda e tende a girar o nariz para a direita.

Em **Modelo → Centro de massa e referências**, mudar o CG transfere os momentos e mudar as referências altera a normalização dos coeficientes. O comprimento também entra no número de Reynolds exibido. Esses ajustes preservam a geometria declarada.

## Ficha `asset.extras.sdv_aero`

O [gerador do planador](../tools/aircraft/planador.py) mostra uma ficha completa. O exemplo mínimo abaixo fica no objeto `asset` de um GLB 2.0 com geometria correspondente, já orientada com +X à direita, +Y para cima e −Z para o nariz. As grandezas lineares usam as unidades do arquivo e as áreas usam essas unidades ao quadrado. O adaptador converte para metros e metros quadrados. Os pontos são relativos ao **centro da caixa externa em pose neutra**, depois das transformações dos nós da cena. Ao reorientar o modelo, a ficha recebe a mesma transformação e recentralização dos vértices.

```json
{
  "version": "2.0",
  "extras": {
    "sdv_aero": {
      "version": 1,
      "mass_kg": 245,
      "cg": [0, -0.6045, -1.228359],
      "body_cd_area": [0.95, 0.8, 0.045],
      "surfaces": [
        {
          "kind": "wing",
          "root": [0, -0.6025, -1.45627],
          "span": 12,
          "chords": [1.664, 0.93528],
          "sweep_deg": 3.95229,
          "dihedral_deg": 2.91956,
          "alpha0_deg": [0, 0],
          "lift_slope": 6.05,
          "cl_max": 1.38,
          "cd0": 0.01,
          "cm0": 0
        }
      ]
    }
  }
}
```

O exemplo mínimo descreve apenas uma asa fixa e o arrasto do corpo. Para adaptar um avião completo, declare primeiro `wing` e acrescente até uma `tail` horizontal e uma `fin` vertical. A [leitura da ficha](../game/sim/lifting_line.gd) rejeita valores inválidos antes de trocar a montagem. Na tabela, D é a maior dimensão da caixa neutra antes da rotação de montagem.

| Campo | Significado e limites |
| --- | --- |
| `mass_kg`, `cg` | Massa de 0,01 a 1.000.000 kg e três coordenadas de CG entre −D/2 e +D/2. A conversão de escala preserva os kg declarados. |
| `body_cd_area` | Produtos de coeficiente de arrasto e área por eixo X, Y, Z, de 0 a D². A reação é aplicada no CG original da ficha. |
| `root` | Ponto a 25% da corda de raiz, três coordenadas entre −D e +D. |
| `span`, `chords` | Envergadura projetada total ou altura da deriva, de 0,005D a 2D. Cordas de raiz e ponta de 0,001D a D. Alongamento de cálculo entre 0,4 e 65. |
| `sweep_deg`, `dihedral_deg` | Enflechamento na linha de quarto de corda e diedro, de −30° a +30°. Positivos recuam e elevam as pontas. Diedro da deriva igual a zero. |
| `alpha0_deg` | Ângulos de sustentação nula na raiz e ponta, de −30° a +30°. Interpolação linear ao longo do vão. |
| `lift_slope`, `cl_max` | Inclinação do coeficiente de sustentação do perfil entre 2 e 8 por radiano e limite positivo de seção entre 0,3 e 2,5. |
| `cd0`, `cm0` | Arrasto básico do perfil de 0 a 0,3 e momento de perfil de −0,4 a +0,4. |

### Comandos opcionais

Inclua em cada superfície móvel um vetor `controls` de até quatro faixas. No planador, a asa declara as duas faixas abaixo. Os intervalos vão de 0 na raiz a 1 na ponta de cada semiasa, ou da base ao topo da deriva. A eficácia entre 0 e 1 transforma o ângulo da peça em variação de incidência efetiva.

```json
[
  {"channel":"aileron","span":[0.4958333,0.9616667],"effectiveness":0.51},
  {"channel":"flaps","span":[0.0616667,0.4866667],"effectiveness":0.5}
]
```

Os canais `aileron`, `elevator`, `rudder` e `flaps` podem aparecer uma vez cada na ficha. Cada canal precisa corresponder às [dobradiças do GLB](modelos-tunel.md#preparar-um-glb-com-articulações). Uma dobradiça central atua nas duas metades. Uma lateral atua somente no lado do pivô. Para declarar um par, posicione um pivô de cada lado da raiz. Dois pivôs coincidentes no centro deixam o lado ambíguo e são recusados. A deriva aceita uma dobradiça. O módulo da componente do eixo unitário em X, ou Y na deriva, deve ser pelo menos 0,7. O sinal e o curso vêm de cada nó.

## Hipóteses do cálculo

A [linha sustentadora](../game/sim/span_loading.gd) usa uma série de senos de 32 termos e 32 estações internas. O ponto de partida é a [formulação clássica apresentada pelo MIT](https://ocw.mit.edu/courses/16-100-aerodynamics-fall-2005/resources/16100lectre17_cg/). A série permite cargas simétricas ou diferentes entre os lados de uma asa trapezoidal, como nas [soluções estudadas por Taylor e Hunsaker](https://digitalcommons.usu.edu/mae_stures/21/).

1. A área de planta é `S = b (c₀ + c₁) / 2`. A corda aerodinâmica média é `2 (c₀² + c₀c₁ + c₁²) / [3 (c₀ + c₁)]`. A deriva usa uma imagem refletida na raiz para a circulação. Só a metade física produz força.
2. A montagem resolve uma vez a relação linear entre incidência e coeficientes locais. Com `θᵢ = iπ/33`, as estações ficam em `−cos θᵢ` ao longo da semienvergadura. O elemento de matriz para o termo n é `[4b/(cᵢ a₀) + n/sen θᵢ] sen(nθᵢ)`, com inclinação de perfil a₀.
3. A fração de área entre a raiz e a posição r é `[2c₀r + (c₁−c₀)r²] / (c₀+c₁)`. Cada estação recebe um intervalo de área proporcional ao seu peso de integração. A interseção com a faixa de comando define o peso da deflexão. Esses pesos são calculados uma vez. Uma faixa estreita entre duas estações continua atuando.
4. O vento local determina as incidências. A força usa a pressão dinâmica da componente perpendicular ao eixo da superfície. O modelo calcula o arrasto induzido pela diferença entre a incidência efetiva e a incidência de perfil. A cauda horizontal recebe uma estimativa de esteira da asa. As cargas locais entram no momento com seu braço e um momento de seção.
5. A balança reúne cada semissuperfície em uma reação e conserva o binário residual. A mudança de origem obedece a `M' = M − Δr × F`. O traçado de vórtices usa as cargas integradas. A visualização não realimenta a balança.

Em [Carga nas asas](conforto.md#comparar-as-semiasas), o planador expõe as mesmas parcelas que entram na soma da asa. Cada uma inclui o peso de integração proporcional a `cᵢ sen θᵢ`. O gráfico indica a projeção da força de cada parcela sobre o eixo de sustentação da balança, em N. As colunas são igualmente espaçadas por índice, de 0 a 15 em cada lado. As seções reais se concentram perto das pontas. Uma barra pequena na ponta pode refletir a menor área representada. Para obter carga por metro seria necessário dividir pelo comprimento de integração.

O gráfico exclui a fuselagem e a cauda dos totais de sustentação de cada semiasa. O momento de rolagem indicado continua sendo o do conjunto em torno do CG. No PT-SDV, cada semiasa usa os cinco pontos da viga do modelo de voo. O aileron modifica a reação da semiasa e a perda do furo é repartida localmente entre os pontos vizinhos.

O planador tem perfis simétricos, torção nula e um trapézio equivalente que preserva a área da asa com ponta arredondada. A deriva prolonga o bordo de fuga do leme até a raiz e o topo. Massa, CG, eficácias e parâmetros de perfil são hipóteses para demonstração. A distribuição linear é mais útil com fluxo aderido e pequeno ângulo de ataque. O enflechamento afeta os braços geométricos. A interferência entre superfícies, a separação, as grandes derrapagens e o fluxo reverso recebem aproximações. Em incidências extremas, a resposta converge para uma aproximação de placa. O número de Reynolds e o Mach exibidos permitem conferir as condições de ensaio, sem recalibrar automaticamente os perfis. A ficha não resolve compressibilidade, estol dinâmico, deformação, reação do atuador nem o efeito de uma perfuração na circulação. Para ensaiar a asa perfurada, use o [modelo específico do treinador](asa-perfurada.md).

## Verificações

Execute na raiz do projeto o [ensaio determinístico](../game/tests/sim_lifting.gd).

```powershell
& .\.engine\Godot_v4.8-stable_win64_console.exe --headless --path game --script res://tests/sim_lifting.gd
```

| Hipótese | Ensaio e critério |
| --- | --- |
| A linha reproduz uma carga elíptica conhecida | 15 combinações de alongamento e afilamento. Impor apenas o primeiro termo da série. Verificar sustentação com erro relativo menor que 10⁻⁹ e [arrasto induzido elíptico](https://www1.grc.nasa.gov/beginners-guide-to-aeronautics/induced-drag-coefficient/) `CDi = CL²/(π AR)` com erro menor que 10⁻⁵. |
| O comando acompanha a área real da faixa | Conferir a fração do trapézio com erro inferior a 10⁻⁷. Testar três faixas estreitas e um aileron isolado de cada lado. Ao deslocar a borda 1,2 mm com 5% de comando, a diferença de momento deve ficar abaixo de 0,5 N·m. |
| A pose da malha acompanha a origem da ficha | Girar nas 24 permutações de eixos e em três orientações oblíquas. O CG deve seguir a mesma translação da dobradiça dentro de 0,01 mm. Limites de 0,02 N e 0,03 N·m nos vetores transportados. |
| O leme e a deriva respeitam os eixos do corpo | Espelhar azimutes entre 0,1° e 179,999°, verificar o sinal e o braço das forças. Percorrer uma volta completa e verificar dissipação e valores finitos. |
| A pressão dinâmica governa as cargas | Testar densidades de 0 a 3,484 kg/m³ e dobrar a velocidade. Rejeitar entradas não finitas, limitar os comandos e recuperar a medição válida. |

O ensaio no Godot 4.8 passou em 1.064 verificações. No caso elíptico, o maior erro relativo de arrasto induzido foi 1,41 × 10⁻⁷ ou menos. A diferença de rolagem ao deslocar a borda do aileron caiu de 94,7 para 0,23 N·m com a ponderação por área. Esses números verificam a implementação e sua consistência numérica. A fidelidade de uma ficha real depende de medições da aeronave correspondente.

O [teste de navegação](../game/tests/tunnel_play.gd) verifica as integrais de força e momento por semiasa com ailerons a 75%, com tolerâncias de 0,01 N e 0,01 N·m. As contribuições de momento incluem a parcela de perfil de cada seção. O mesmo teste desloca o CG em (0,17, −0,02, 0,40) m, verifica o transporte do momento total e exige que a distribuição das forças permaneça idêntica.

Uma verificação complementar combinou 27 orientações, quatro vetores de vento e quatro densidades válidas. Em 864 somas por semiasa, a maior diferença foi de 0,00078 N nas forças e de 0,00277 N·m nos momentos sobre a origem e sobre o CG deslocado. Uma densidade inválida entre duas leituras válidas também foi testada para detectar reaproveitamento de dados indevidos.

Para conferir se o registro de parcelas preservava o custo da polar, foram alternadas 14 rodadas por versão, com 324 avaliações por rodada, usando o planador e 81 incidências. As cópias para a polar compartilham a matriz e dispensam o registro das estações. A mediana local antes e depois foi de 324 e 320 µs por incidência na cópia da polar e de 323 e 328 µs na balança ativa. A variação ficou abaixo de 2% em ambas. Em 648 condições os vetores de força, momento e as reações agregadas coincidiram exatamente com os da versão anterior.
