# O que se ouve no PT-SDV

A simulação roda no mesmo passo de 120 Hz com ou sem áudio. As fontes recebem a rotação, a energia de atrito, as avarias e a posição da câmera. O jogo usa efeitos originais feitos com Sound e editados para a simulação. Não há música. As amplitudes representam escolhas de mixagem, sem calibração em dB de pressão sonora de uma aeronave real.

## Abertura na asa

O disparo da pedra inicia a trajetória e o silvo antecede a possível passagem pela asa. Existe um segundo som de chapa rasgada, localizado no ponto de impacto, e um pulso mais grave conduzido pela estrutura. Se a pedra errar, nenhum dos dois dispara. A energia gasta na ruptura determina a intensidade.

Na cabine o para-brisa e a fuselagem abafam o som do lado de fora. A posição estéreo da asa acompanha a direção do olhar. O pulso estrutural continua no centro. Depois do impacto, a vazão pela abertura alimenta a vibração de baixa frequência e a razão entre vazão e área altera o assobio da borda. O som cessa quando a asa se separa ou o avião entra na água. O [misturador da asa](../game/audio/wing_sound.gd) recebe a velocidade efetiva da revisão, inclusive na desaceleração a 1/40. A segunda pressão de L3 ou I inicia outra tomada pelo lado oposto. A revisão rearma a passagem e o impacto em cada tomada, com o som posicionado em relação à nova câmera. A [inspeção das chapas](asa-perfurada.md) detalha o que é interpolado.

## Motor e hélice

O [estudo da NASA sobre ruído em aviões leves](https://ntrs.nasa.gov/citations/19760014902) orientou a separação das fontes e o peso das baixas frequências na cabine. O ensaio publicado usou outro avião, em solo. Aqui o motor tem quatro cilindros e quatro tempos e a hélice tem duas pás. Com giro direto há duas combustões e duas passagens de pá por volta. A 2.400 rpm, a frequência de referência é 80 Hz.

O [controle de áudio do motor](../game/audio/piston_sound.gd) combina três gravações editadas. O escape e a hélice têm uma referência de 60 Hz a 1.800 rpm. A rotação governa a velocidade das duas faixas e a potência altera a mistura. O ruído de marcha lenta perde nível progressivamente entre 770 e 1.480 rpm. Depois do corte do motor, a hélice ainda pode girar com o vento. A perda da hélice remove sua fonte. Um canal separado posiciona o conjunto no nariz, com menos agudos na cabine e variação lateral fora dela.

## Choques e derrapagem

- A severidade do toque aciona os pneus. A água tem resposta própria.
- Uma ruptura dispara uma fonte diferente do primeiro amassamento. Quebras separadas por menos de 170 ms formam um mesmo grupo. Trem, motor, cauda, hélice e asas têm alturas sonoras distintas.
- Para cada contato da chapa, a massa efetiva na direção do deslizamento é `m`, a velocidade tangencial é `v` e o impulso contrário ao movimento é `J`. A energia removida é `J × (v − J / (2m))`. O contato já calculava esse impulso. O novo contador apenas mede o trabalho, sem aplicar outra força.
- A energia entre dois instantes, dividida pelo tempo simulado, modula o ruído de arrasto. O filtro de soltura suaviza contatos intermitentes. O máximo acústico é uma hipótese de jogo de 85 kW.
- No canal de saída, o [limitador de picos do Godot](https://docs.godotengine.org/en/stable/classes/class_audioeffecthardlimiter.html) usa teto de −1,25 dB, sem amplificação de entrada. O limite controla os picos digitais da soma de fontes.

## Ensaio reproduzível

O gravador preserva os eventos de todos os passos entre dois quadros. Percorrer a linha do tempo com a reprodução pausada restaura o estado em silêncio. [impact_sound.gd](../game/tests/impact_sound.gd) força um contato inclinado na pista e compara os eventos serializados, a energia acumulada e a sequência de fontes em 0,25×, 0,5×, 1× e 2×. O intervalo entre quadros varia entre 1/144 e 1/27 de segundo. O teste também exige silêncio de atrito numa decolagem pelas rodas, fase de hélice sem combustão, desligamento após separação e liberação dos canais.

[meteor_sound.gd](../game/tests/meteor_sound.gd) compara passagem, choque e vazão, incluindo pausa e inspeção. [audio_validation.gd](../game/tests/audio_validation.gd) verifica partida, vento, pista, água, fogo, filtros e controle de nível. Para medir o custo de cada fonte e conferir formatos e regiões de repetição, use o [ensaio de transições](desempenho.md). Os dois roteiros de gravação aceitam `--mix-max` após `-- --test` para análise a volume máximo, sem mudar as configurações do jogador.
