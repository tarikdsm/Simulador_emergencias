# Impacto da célula no terreno

A hipótese de trabalho era que uma mudança de poucos milímetros na altura inicial poderia dividir o mesmo choque entre dois passos de maneiras diferentes. A primeira parcela já deformava a estrutura e alterava a velocidade local na amostra seguinte. A ordem das sondas também determinava qual parte recebia o primeiro impulso. A instrumentação da cabine tornava ambos os efeitos visíveis.

## Instante do contato

A integração geral continua a 120 Hz. A suspensão das rodas e as forças hidrodinâmicas conservam seus modelos. Para o contato rígido da célula, [contact.gd](../game/sim/contact.gd) reúne as sondas que alcançariam o terreno na previsão do passo. A altura livre inicial, em metros, é projetada na normal do plano tangente. A velocidade de aproximação inclui a translação, a rotação no braço local e o movimento da estrutura deformada.

A primeira sonda a chegar recebe o impulso. A folga determina o instante do choque e deixa de reduzir a velocidade empregada no cálculo do impulso. A cada reação, o simulador recalcula o tempo das sondas restantes e descarta as que passaram a se afastar. Para empates, considera primeiro a maior penetração e depois a posição. Em duas asas espelhadas, com contato simultâneo, velocidade local, orientação, distribuição de massa e dano compatíveis, a reação atua no ponto médio. Cada asa recebe metade do trabalho e do impulso disponíveis.

Para um choque no instante `t` dentro do passo, a translação inclui a correção `(v_antes − v_depois) × t` sobre o avanço com velocidade final. A rotação usa a correção análoga de primeira ordem. Se a massa estiver deslocada, o avanço também compensa a mudança do braço até o centro de massa. As sondas temporárias são locais ao passo e dispensam campos persistentes na caixa-preta.

## Sensibilidade à altura inicial

A bancada começa em pista plana, com atitude nivelada, avanço de 29 m/s, manete em zero, combustível cortado, comando manual e 44 passos por caso. A comparação completa variou a altura de 1,340 a 1,380 m a cada milímetro, com descidas de 3, 8, 12, 14, 16, 17, 18, 21, 25, 28, 35, 40, 45 e 50 m/s. Foram 574 simulações por versão.

| Medida | Anterior | Atual |
| --- | ---: | ---: |
| Mudanças do estado do ocupante entre alturas vizinhas | 15 | 0 |
| Coeficiente de variação médio do índice de trauma, de 14 a 50 m/s | 24,9% | 0,8% |
| Média do maior salto de pico na cabeça entre alturas vizinhas, por velocidade de 14 a 50 m/s | 14,0 g | 2,0 g |
| Menor altura da origem do avião no conjunto completo | −0,033 m | 0,552 m |

A 17 m/s de descida, trocar 1,348 por 1,350 m fazia o pico da cabeça subir de 53,52 para 77,65 g. O índice do jogo mudava de 0,509 para 1,079 e o estado passava de ferido a inconsciente. Agora os picos são 67,01 e 67,02 g, os índices são 0,872 e 0,873, e ambas as execuções indicam ferido. Os filtros do assento e os limiares do ocupante permaneceram iguais durante a comparação.

## Verificação determinística

[sim_contact.gd](../game/tests/sim_contact.gd) executa 99 verificações. O ensaio desloca o primeiro toque para 5%, 50% e 95% do passo em três planos, compara as ordens de entrada de três sondas, inverte as asas e mede 50 quedas. Em cada velocidade, exige o mesmo estado nas dez alturas, dispersão relativa do índice inferior a 8%, velocidade vertical de retorno inferior a 20% da descida e energia mecânica até 1,001 vez a inicial. Os limites de retorno se aplicam às quedas niveladas desse ensaio.

| Descida | Índice de trauma do jogo | Pico de retorno da origem | Maior razão de energia |
| ---: | ---: | ---: | ---: |
| 17 m/s | 0,871 a 0,875 | 1,956 m/s | 0,99766 |
| 21 m/s | 1,325 a 1,366 | 2,457 m/s | 0,99646 |
| 28 m/s | 2,554 a 2,555 | 3,467 m/s | 0,99476 |
| 35 m/s | 4,459 a 4,461 | 4,751 m/s | 0,99299 |
| 45 m/s | 7,073 a 7,437 | 6,171 m/s | 0,99038 |

O balanço usa a energia cinética de translação e rotação, incluindo hélice e destroços, e a variação de energia potencial gravitacional de cada massa. A razão máxima considera todas as amostras desde o primeiro passo. O teste separado [sim_stress.gd](../game/tests/sim_stress.gd) acompanha também os modos internos de deformação em 64 acidentes. Esse ensaio registrou razão máxima de 0,9999.

Em uma comparação adicional de 324 séries, inverter a lista de sondas mudava 242 trajetórias, 57 estados do ocupante e 86 contagens de peças soltas. As três contagens passaram a zero. Em 112 impactos invertidos sem inclinação lateral, a resultante simétrica eliminou a rolagem artificial de até 4,77 rad/s encontrada no protótipo sequencial. Pequenas inclinações opostas ainda permitem respostas opostas.

Uma segunda matriz começou com as sondas e rodas livres do solo. Em 135 atitudes, com arfagem de −30° a +20° e inclinação de −180° a +180°, a menor altura da origem passou de 0,019 para 0,350 m. Em 81 partidas sobre planos de grama com declives de até 0,42 m/m em X e 0,35 m/m em Z, passou de −0,011 para 0,252 m. Os danos e a quantidade de peças soltas mudaram em parte dos choques. Nove pousos normais, 15 entradas na água e 25 colisões isoladas com obstáculos mantiveram as séries anteriores. As 13 rotas com floresta e obstáculos conservaram os registros de missão e do ocupante. O exemplo **Pedra no céu** reproduziu os 111,64 s e conferiu todos os quadros de referência.

## Custo e limites

No Godot 4.8 para Windows em modo sem janela, foram intercalados 16 lotes por versão, em sequências A/B/B/A. Cada lote de contato mediu 22 mil chamadas longe do solo ou 6 mil perto dele. Para o passo completo, cada lote reuniu dez partidas de 120 passos com avanço de 29 m/s em pista plana. A tabela mostra medianas em microssegundos por chamada ou passo, com outras tarefas de CPU em andamento.

| Percurso | Anterior | Atual |
| --- | ---: | ---: |
| Rejeição longe do solo | 2,27 | 2,33 |
| Sondas a 1,25 m de altura | 44,76 | 41,76 |
| Sonda da fuselagem já apoiada | 64,00 | 80,32 |
| Passo completo com descida de 1,1 m/s | 182,74 | 178,42 |
| Passo completo com descida de 25 m/s | 390,65 | 364,17 |

O caso de fuselagem apoiada custou cerca de 16 µs adicionais por chamada. As faixas dos lotes se sobrepõem e a sequência de danos nos casos graves mudou. As medianas servem para identificar a ordem de grandeza do custo.

O contato continua discreto e usa planos tangentes locais. Cada sonda candidata é processada uma vez no passo. Uma superfície alcançada exclusivamente por rotação induzida durante o choque pode surgir só na amostra seguinte. Para obstáculos, considera-se a primeira interseção da varredura. O tratamento de duas asas espelhadas é específico do caso simétrico. Pequenas diferenças reais de incidência podem produzir choques sucessivos.

Choques oblíquos podem converter rotação em subida após o primeiro toque. Na descida nivelada de 45 m/s a partir de 1,380 m, a fuselagem toca e o motor volta a encontrar o chão nos passos 5 e 10. No pico de 6,17 m/s restam 2,6% da energia mecânica inicial. Em uma queda invertida a 45 m/s, com avanço de 29 m/s, arfagem de +20° e inclinação de −150°, o centro de massa voltou a subir a 13,48 m/s e a origem alcançou 10,17 m de altura. Restavam 17,55% da energia no passo do último impulso forte. Esse retorno elevado exige validação com dados de deformação e contato prolongado. A consistência numérica e os índices do jogo, por si sós, não validam a biomecânica do ocupante nem a resistência de uma aeronave real.

## Investigação do rebote

A restituição normal de 0,027 descreve a reação de um ponto da célula. Uma sequência de contatos em braços diferentes também transforma velocidade angular em vertical. Nos dois exemplos anteriores, zerar a restituição reduziu os picos de subida da origem de 6,17 e 15,99 m/s para 5,43 e 15,06 m/s. Multiplicar por quatro os termos de amortecimento de massa e rigidez da [estrutura](deformacao.md) produziu 6,31 e 15,99 m/s. Desativar a deformação da célula elevou os picos para 7,05 e 20,01 m/s.

Uma comparação isolada reuniu 102 quedas a 29 m/s de avanço, com 112 passos cada. Foram 51 atitudes por velocidade de descida, cruzando três arfagens (−30°, 0° e +20°) com 17 inclinações entre −180° e +180°. A partida deixou pelo menos 7 cm livres sob as sondas da célula. Em cada trajetória, mediram-se o maior retorno vertical do centro de massa e a maior penetração de uma sonda da célula deformada no terreno. Essa profundidade mede a sobreposição do modelo de contato, sem incluir rodas, asas ou hélice.

A alternativa avaliou quanto do fechamento poderia ser absorvido pelos modos locais de uma peça já danificada. A estimativa usou a fatoração LDLᵀ da estrutura, a folga restante e o orçamento de trabalho do impacto. Uma projeção de posição e atitude ao fim do passo procurou remover a penetração residual, limitada ao trabalho dissipado disponível. Nenhum ensaio impôs um teto à velocidade de subida.

| Modelo | Descida | P95 da subida do centro de massa | Penetração mediana | Maior penetração |
| --- | ---: | ---: | ---: | ---: |
| Atual | 25 m/s | 11,10 m/s | 6,7 cm | 17,3 cm |
| Restituição zero | 25 m/s | 10,82 m/s | 7,3 cm | 16,7 cm |
| Acoplamento e projeção | 25 m/s | 6,84 m/s | 6,3 cm | 14,2 cm |
| Atual | 45 m/s | 13,22 m/s | 4,1 cm | 14,5 cm |
| Restituição zero | 45 m/s | 12,74 m/s | 4,9 cm | 14,3 cm |
| Acoplamento e projeção | 45 m/s | 7,98 m/s | 8,1 cm | 13,4 cm |

Nas três configurações a maior razão de energia mecânica foi 0,99571. A alternativa reduziu os retornos extremos e as maiores penetrações, mas dobrou a penetração mediana a 45 m/s. O jogo mantém o modelo de impulsos sequenciais. Para decidir sobre uma troca, ainda faltam dados de força, duração do contato e esmagamento permanente que permitam calibrar as duas respostas em conjunto.
