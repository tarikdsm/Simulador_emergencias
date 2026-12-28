# Clima e iluminação

O menu oferece dia, vento cruzado, tempestade, fim de tarde e manhã com neblina. O dia mantém a luz e o céu originais. O vento cruzado mantém a mesma iluminação. O fim de tarde e a manhã mudam a visibilidade e as sombras sem criar vento adicional.

## Referências visuais

| Perfil | Referência | Composição no vale |
| --- | --- | --- |
| Dia | [Kloofendal 48d Partly Cloudy](https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky) | Luz alta, cores neutras e bruma de distância. |
| Fim de tarde | [Qwantani Sunset](https://polyhaven.com/a/qwantani_sunset_puresky) | Sol à esquerda da final da pista 36, sombras longas e reflexo no lago. |
| Manhã | [Kloppenheim 06](https://polyhaven.com/a/kloppenheim_06_puresky) | Sol filtrado pelas nuvens a nordeste. A névoa fria se acumula nas áreas baixas. |
| Tempestade | [Kloofendal Overcast](https://polyhaven.com/a/kloofendal_overcast_puresky) | Céu encoberto, nuvens baixas em movimento e áreas com cortinas de chuva. |

Os panoramas vêm da Poly Haven sob [CC0 1.0](https://polyhaven.com/license). Os dois novos arquivos HDR 4K foram obtidos sem edição das distribuições [Qwantani Sunset](https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/4k/qwantani_sunset_puresky_4k.hdr) e [Kloppenheim 06](https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/4k/kloppenheim_06_puresky_4k.hdr). As somas MD5 foram conferidas nos manifestos oficiais de [Qwantani](https://api.polyhaven.com/files/qwantani_sunset_puresky) e [Kloppenheim](https://api.polyhaven.com/files/kloppenheim_06_puresky). As origens também constam em `game/art/NOTICE.txt`.

O centro luminoso medido em Qwantani está no azimute 216° e na elevação 6,02°. Em Kloppenheim está a 220,3° e 4,61°. O material do céu reposiciona essas regiões para 331° e 10° ao entardecer, e 35° e 12° pela manhã. A luz direcional segue os mesmos ângulos. A exposição do céu visível é ajustada separadamente da luz refletida, para preservar o detalhe ao redor do sol.

## Integração com o voo

`Landscape.set_weather(mode, daylight)` aceita dia (0), fim de tarde (1) e manhã (2) em `daylight`. A tempestade em `mode == 2` prevalece em qualquer horário. A seleção é idempotente. Os quatro arquivos HDR são carregados antes do voo, e a atualização do mapa de reflexos é incremental.

`Weather.sync` usa o relógio da região, inclusive com a câmera parada. A camada de ar é limitada pela profundidade da primeira superfície opaca. A névoa fica abaixo de 288 m na coordenada vertical do cenário. Na tempestade, o teto varia espacialmente, com nuvens até 1.520 m. Clarões difusos iluminam as nuvens e o avião. Cada pulso dura menos de meio segundo e retorna ao mesmo ponto ao recuar no replay.

A chuva usa uma única chamada de desenho com 23.552 partículas em um cubo periódico de 32 m. A velocidade relativa ao vento define a orientação e o comprimento das estrias. A água aderida segue a geometria do para-brisa e das janelas, com material próprio e teste de profundidade. O vidro original preserva o acabamento e sua visibilidade. O sol e o fim de tarde dispensam o desenho do volume, da chuva e das gotas.

O sistema visual lê a região e o avião. Os valores de rajada, descendente e vento continuam a cargo de `Region.wind`. As nuvens e a água no vidro são aproximações visuais. O teto variável não altera a sustentação nem cria novas falhas.
