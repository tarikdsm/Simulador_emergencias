# PT-SDV · Rupturas e marcas de contato

## Onde a peça se divide

O [modelo suplementar](../game/art/plane/wreck.glb) contém os dois lados das oito junções destacáveis. O [gerador](../tools/aircraft/wreck.py) utiliza as mesmas seções do capô, da caixa da asa e da cauda do [modelo original](aeronave.md). Cada chapa retorcida tem uma face interna, uma face externa e borda com espessura. A base entra alguns milímetros no contorno da peça. A seção original continua fechada, com o fundo do rebaixo deslocado da face de fechamento para evitar sobreposição de superfícies coplanares.

| Ruptura | Lado do apoio | Lado do destroço |
| --- | --- | --- |
| Motor | Parede corta-fogo, berço tubular, filtro, caixa elétrica e chicote | Bancadas de cilindros opostos, aletas, acessórios, escapamentos e mangueiras |
| Cauda | Caverna, reforços e cabos de comando | Segunda caverna, longarinas interrompidas, polias e fiação do farol anticolisão |
| Asas | Nervura do teto e conector da escora | Nervura de raiz, terminações das longarinas, dutos e fiação |
| Hélice | Flange do eixo no motor | Placa de fixação no cubo |
| Trens | Encaixe no ventre ou sob o motor | Topo do montante com conexões e mangueira partida |

O [controlador](../game/aircraft/damage.gd) instala os dois lados junto com o treinador e exibe ambos apenas quando a simulação entrega a peça em `Flight.fragments`. O lado do apoio acompanha a estrutura que o sustenta. Se o próprio motor se soltar, sua flange segue com ele. O lado do destroço herda a pose do fragmento e a deformação da última seção da peça. A posição de impacto da hélice usa o ângulo do eixo registrado pela simulação. Reiniciar ou saltar na revisão recompõe a visibilidade a partir do estado físico.

## Metal, terra e capim

O [material de impacto](../game/aircraft/impact.gdshaderinc) combina a [deformação da célula](danos-visuais.md) com vincos curtos orientados pelo choque. A luz acompanha o relevo do vinco. Nas áreas de maior abrasão aparecem primer, alumínio exposto e riscos direcionais. Os desenhos usam as coordenadas de repouso e as cores de vértice. O painel e os assentos conservam o tratamento interno. A [asa perfurada](asa-perfurada.md) mantém o recorte geométrico e a flexão da seção.

Cada marca de solo vem de `Flight.soil[id]`. Os três primeiros componentes dão o centro do contato em metros, no referencial de repouso do CG. O último componente positivo indica terra e o negativo indica grama. O módulo de zero a um controla a cobertura. A camada visual converte o centro para o pivô de cada superfície, atualizando o parâmetro de instância apenas quando a marca muda. O relógio de apresentação, a câmera e o número de quadros não determinam a intensidade da mancha. A lavagem usa o mesmo histórico da simulação.

A representação concentra os contatos em uma marca por conjunto. As oito linhas de ruptura e os componentes expostos são interpretações visuais do treinador fictício. As extremidades dos tubos e as carenagens podem se cruzar em um esmagamento extremo. Os detalhes de ferragens e cabos não criam pontos de colisão nem alteram as forças sobre o avião.

## Reprodução

A hipótese é que um único modelo adicional, oculto durante o voo normal, e os materiais existentes permitam detalhar as avarias sem mudar nenhum pixel do avião íntegro. O critério visual exige igualdade das referências do avião intacto e da perfuração isolada, manutenção das curvas nas juntas e coincidência das marcas e poses em revisão. O critério de desempenho é preservar as chamadas de desenho do voo íntegro e acrescentar menos de 0,25 ms à mediana da GPU nesta cena de inspeção.

```powershell
python tools/aircraft/wreck.py
$engine = '.\.engine\Godot_v4.8-stable_win64_console.exe'
& $engine --headless --path game --import
& $engine --headless --path game --script res://tests/plane_wreck.gd -- --test
& $engine --path game --position 5000,4000 --audio-driver Dummy --resolution 1440x810 --script res://tests/plane_wreck_view.gd -- --test
& $engine --path game --position 5000,4000 --audio-driver Dummy --resolution 1920x1080 --script res://tests/plane_wreck_view.gd -- --test --perf
```

O [teste visual](../game/tests/plane_wreck_view.gd) salva PNGs em `tools/aircraft/preview/wreck_*.png`, fora do Git. As vistas `wall`, `motor`, `rib`, `roof`, `tail`, `boom`, `gear`, `hub` e `shaft` afastam as peças para examinar as duas faces de cada junta. As vistas `contact`, `roll`, `rest` e `rest_back` usam o capotamento simulado na pista auxiliar leste com piso de inspeção plano.

O gerador, as malhas, as cores e os testes são originais do projeto sob GPL-3.0-only. O gerador usa o módulo de malhas do treinador com Python 3.10 ou superior e Pillow. Atribuições dos materiais compartilhados em [Aeronave](aeronave.md).
