# Ruptura, contato e reprodução de peças soltas

Uma asa arrancada pode acertar outro obstáculo enquanto a fuselagem ainda se move. O [simulador de fragmentos](../game/sim/fragment.gd) avança no mesmo passo de 1/120 s do [avião](../game/sim/flight.gd). Ele funciona inclusive sem a cena 3D. A posição de uma peça solta depende dos passos simulados. Virar a câmera, mudar a qualidade gráfica ou voltar pela caixa-preta não altera a trajetória.

## Da estrutura à peça livre

O dano acumulado de cada semiasa, da empenagem, do motor, da hélice e das três pernas do trem pode provocar ruptura. Antes de criar o fragmento, o passo resolve o contato que causou a separação e a [deformação da estrutura](estrutura.md). O avião perde a contribuição aerodinâmica ou de apoio da peça. O cálculo de massa distingue asas, bloco do motor e empenagem. As pernas e a hélice não têm desconto individual de massa.

Cada parte tem um pivô conferido contra o GLB. A velocidade inicial soma a velocidade de translação da cabine e a parcela de rotação no braço relativo ao centro de gravidade. Pernas e asas admitem uma parcela de velocidade relativa de flexão limitada a 8 m/s. A hélice conserva a fase e recebe rotação limitada a 62 rad/s após a ruptura. As posições das superfícies de comando e das sondas que representam a asa dobrada ficam congeladas na separação.

## Contatos

A integração usa gravidade, vento e resistência quadrática aproximada em relação ao ar. As sondas varrem o caminho entre duas orientações contra a grade de obstáculos da região. A primeira colisão de aproximação resolve um impulso normal no ponto, com atrito tangencial limitado. O cálculo combina a velocidade do centro e a de rotação do braço. O princípio está nas [notas de David Baraff sobre colisões entre corpos rígidos](https://www.cs.cmu.edu/~baraff/pbm/rigid2.pdf).

O modelo usa um momento de inércia escalar por unidade de massa. Para direção normal unitária `n`, velocidade normal de aproximação `vn < 0`, braço de contato `r`, restituição `e` e inércia específica `i`, o impulso por unidade de massa é

~~~text
j = −(1 + e) vn / (1 + |r × n|² / i)
~~~

No solo, a sonda mais penetrada identifica o ponto de apoio e o terreno fornece a normal local. A água amortece mais o movimento. As peças podem entrar em repouso depois de 0,37 s com baixas velocidades de translação e rotação. A posição e a orientação permanecem registradas.

## Testes

~~~powershell
$g = ".\.engine\Godot_v4.8-stable_win64_console.exe"
& $g --headless --path game --script res://tests/fragment_test.gd -- --test
& $g --headless --path game --script res://tests/plane_validation.gd
~~~

O [ensaio de impactos e saltos no tempo](../game/tests/fragment_test.gd) separa o motor a 86 m/s contra uma parede de 5 cm e um tronco estreito. Confere a reversão da velocidade normal e a dissipação de energia em impulsos isolados. No pátio, uma asa atinge o poste a 3,38 s. Os oito conjuntos se separam ao longo da queda. A hélice colide com o poste e o motor com o carrinho. O ensaio compara os estados de cada peça passo a passo e salta para nove instantes em ordem irregular. Também verifica o retorno ao voo original.

As 1.474 verificações dessa trajetória passaram na versão de desenvolvimento do Windows. O [teste do modelo](../game/tests/plane_validation.gd) verifica ainda os pivôs, o repouso no solo plano e a remontagem após reiniciar.

## Limitações

Os contatos são aproximados. O simulador usa um número pequeno de sondas por conjunto e resolve uma colisão de obstáculo por peça a cada passo. Ele não calcula força de retorno dos fragmentos sobre o avião, colisão entre destroços, deformação posterior à ruptura ou danos aos edifícios. O contato de um fragmento com a água é mais simples que a amerissagem do avião. A decomposição do conjunto não impõe conservação global de momento em todas as rupturas. Os parâmetros não equivalem a ensaios de materiais.
