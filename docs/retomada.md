# Serra do Vento · Retomada de 30 de dezembro de 2026

**Alfa 0.3.0 para Windows x64** · [Código usado no executável](https://github.com/tarikdsm/Simulador_emergencias/tree/ae0bb97d5eef57a50f468435a4e4fc9005692e3e) · [Versão v0.3.0](https://github.com/tarikdsm/Simulador_emergencias/tree/v0.3.0) · Godot 4.8 Standard · GPL-3.0-only

Abra `build/windows/SerraDoVento.exe` na máquina de desenvolvimento. Para levar o jogo a outro computador, extraia **todo** o arquivo `build/SerraDoVento-Windows-x64.zip`. Mantenha o PCK e a pasta `modelos` junto ao EXE. A primeira abertura pode levar mais tempo enquanto a placa gráfica prepara o jogo.

A próxima sessão começa por **Voos salvos → EX → Mergulho quase vertical**. Compare o exemplo com uma manobra sua usando o DualSense. Se o avião parecer perder a velocidade horizontal de repente, salve o trecho em **Pausa → Salvar voo**. A trajetória e o balanço de forças permitem investigar o instante exato. O jogador aprovou a resposta do controle no teste anterior. O mapeamento de voo e a curva dos analógicos foram preservados.

## O que experimentar

| Objetivo | Caminho no jogo |
| --- | --- |
| Ver por que o avião parece cair | Em **EX**, use ← / → para escolher **Mergulho quase vertical**. A comparação já abre marcada. **X no teclado / L2 + Quadrado** mostra as [forças no intervalo](manobras.md). Use **Configurações → HUD externo → Trajetória** para ver o movimento em voo. |
| Examinar o vento durante a manobra | Em **Rever voo**, abra **Dados do voo** com **T / Touchpad**, se estiver fechado. **F2 / Create** leva a condição para a bancada. Ali, **F3 / L1 + Create** abre [Rever sequência](condicoes-tunel.md#rever-uma-sequência-de-voo). **I / L1** alterna vento e trajetória. **Esc / Círculo** congela o ponto na bancada. **F3 / Create** volta sem aplicar. |
| Comparar asas | Em **Teste de vento → Asa perfurada → Avaria → Comparar com asa íntegra**, observe as curvas e feche a análise. Use **M → P → B → Z** para ver a diferença no [volume de ar](volume.md). No controle use **R1 + Quadrado → Touchpad → L3 → Create**. |
| Repetir um ensaio | **Vento → Salvar ou abrir condição…** guarda três condições. Em **Atmosfera**, escolha o par de grandezas do gás, ajuste a gravidade e use **Usar no voo livre**. A mudança vale para a sessão e preserva as missões. |
| Explicar um incêndio | No exemplo **Fumaça na cabine**, copie o instante ao túnel. Em **Motor → Ensaio de vazamento**, feche o combustível antes e depois da ignição. A [linha de alimentação](motores.md), a temperatura do metal, a película e o tempo de exposição determinam o resultado. |
| Consultar o piloto | Na pausa, **P / Touchpad** abre [Sensores, Cabine e Ocorrências](piloto.md). Na revisão, **P / R2** mostra o gráfico. Em **Impactos sucessivos**, compare a [primeira lesão e o pico de trauma](pulso.md). |
| Reduzir as informações na tela | O HUD começa em **Essencial**. **H / L3** oculta a faixa externa. Na bancada, **Z / R1 + Triângulo** abre a vista ampla e **I / L1 + Triângulo** alterna os detalhes. Os [atalhos](conforto.md) mudam conforme o modo. |

![Mergulho na caixa-preta com a bancada fixa e o cabeçalho de trajetória](imagens/sequencia.png)

## Resultados que vale preservar

- A [empenagem](empenagem.md) passou a considerar a direção local do escoamento nas superfícies defletidas. A [auditoria de manobras](manobras.md) verificou 211.200 passos em 128 voos. O maior resíduo no balanço de velocidade foi 0,00000515 m/s. No exemplo, a componente horizontal chega a 0,028 m/s aos 11,242 s. A velocidade vertical é −62,66 m/s e a trajetória está a −89,974°. O avião continua acelerando em direção ao solo. Esse caso explica a gravação distribuída. Para diagnosticar outra manobra é preciso o trecho correspondente.
- Em **Fumaça na cabine** a linha rompe aos 5,000 s e a chama aparece aos 5,317 s. Na bancada, o corte antes da ignição evita o fogo. Com o corte aos 10 s, o último passo de queima termina 0,275 s depois. O dano deixa de crescer e o indicador de dissipação zera aos 1,908 s.
- Sem intervenção nesse exemplo, o piloto sofre queimaduras aos 33,975 s, perde a consciência pela fumaça aos 41,217 s e morre pelo calor aos 52,008 s. Já em **Impactos sucessivos** ele desmaia aos 98,083 s e recupera a consciência aos 113,100 s. Termina ferido. São desfechos simulados. O piloto registra a exposição sem bloquear os comandos nem mudar a pontuação.
- A [bancada](tunel.md) usa o modelo do PT-SDV em suporte fixo. A reprodução isolada percorreu 51.049 passos nos quatro exemplos, com 1.164 comparações contra montagens independentes. As 27 condições salvas em pares recuperaram as leituras a cada passo. O [painel offline](painel-ensaios.md) compara quatro voos, sete volumes, cinco pares de campos e sete ensaios de bancada.
- Os ensaios de [controle e câmera](controle-rajadas.md), [contato](contato.md), [destroços](destrocos.md) e [jogabilidade](jogabilidade.md) incluem manobras invertidas, rajadas, impactos sucessivos, encostas e pousos. No teste de **Asa avariada**, as 30 variações de comando e tempo com obstáculos terminaram na pista.

## Pacotes locais

| Arquivo em `build/` | Conteúdo verificado |
| --- | --- |
| `SerraDoVento-Windows-x64.zip` | 156.735.311 bytes. Onze arquivos com executável, recursos, guia, licenças, planador e dois painéis OBJ |
| `SerraDoVento-Ensaios.html` | Painel interativo local com exemplos incorporados. Abra diretamente no navegador |
| `SerraDoVento-Ensaios.zip` | 64.527.651 bytes. Quarenta arquivos, incluindo o painel, os dados originais, exemplos de geometria, instruções e somas |
| `SerraDoVento-Tunel.mp4` | 167,5 s, 5.025 quadros e 49 capítulos. O mergulho começa aos 134 s |
| `SerraDoVento-Piloto.mp4` | 69 s, 2.070 quadros e 17 capítulos. O trauma e a recuperação estão no trecho final |

Os dois vídeos foram capturados no jogo a 1.600 × 900, 30 quadros/s, H.264, sem áudio. Confira os pacotes pelas somas SHA-256 abaixo.

```text
5bbd15b28337b52c8a425e48435e740ada336f861cbdbd6713490c234657a352  SerraDoVento-Windows-x64.zip
386f079c6ebf5946480c663f66f226d0ea0b091ea88a57753b2e55ee67711c6b  SerraDoVento-Ensaios.zip
```

A cópia de entrega fica em `build/versoes/0.3.0-ae0bb97/`. Os binários, os vídeos, a engine e as gravações pessoais ficam fora do repositório público. O GitHub contém o código, os geradores, os testes, os recursos do jogo e os quatro exemplos sintéticos.

O perfil fica em `%APPDATA%\Godot\app_userdata\Serra do Vento`. Preserve `settings.cfg`, `voos/`, `cenarios/` e `ensaios/`. A caixa-preta atual usa **pt-sdv/5**. Gravações da prévia **pt-sdv/4** precisam do pacote `build/versoes/0.3.0-local-185da535/`. Para **pt-sdv/2**, use [a versão anterior](retomada-02.md) em `build/versoes/0.2.0-2fed0c6/`. A 0.1.0 também foi preservada. O jogo pede confirmação antes de substituir um arquivo incompatível.

## Verificação e retomada técnica

- A primeira rodada de `-BothTerrains` passou nas 97 baterias, incluindo 11 rotas com e sem obstáculos, emergências em altitude e no solo, táxi com atraso no leme e contatos em encostas. A revisão final também verifica a distinção entre chama e fumaça residual, a seleção de marcos e os dois modos de saída da sequência.
- O [verificador do pacote](../tools/check-package.ps1) conferiu o SHA-256 e cada arquivo extraído. A versão 0.3.0.0 passou pelos 15 pontos de verificação com Vulkan e sem renderização, incluindo voo, piloto, caixa-preta, corte térmico, condições, sequência, modelos, volume e jatos. O áudio foi desativado nesses ensaios.
- Em uma cópia limpa do índice, 16 testes de simulação passaram sem a pasta `.godot`. A leitura de sequência também monta as árvores e o cenário. Para esses testes, importe as texturas primeiro. Sem o cache de classes, a sequência passou em 10.821 verificações, a interface em 46 e a reprodução do incêndio em 72.
- Em Vulkan foram examinadas capturas no solo, em voo e na cabine. Os testes gráficos passaram em 102 verificações do piloto, 307 do volume, 266 das comparações, 53 da sequência e 77 da transferência térmica. O painel offline foi conferido em larguras de 320 a 1.520 px. O controle foi exercitado por eventos virtuais nesta rodada.

Abra `Jogar.cmd` para rodar pelo código ou `Editor.cmd` para editar. A raiz do projeto Godot é `game/`. Leia o [plano](plano.md), o [contrato da simulação](../game/sim/API.md) e os [critérios de aceitação](ensaios-03.md). A física avança 120 vezes por segundo. Uma alteração de trajetória ou do formato de estado exige avaliar a compatibilidade dos exemplos antes de [regenerá-los](cenarios.md).

```powershell
git status --short --branch
git log -2 --oneline
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\test.ps1 -BothTerrains
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\build.ps1 -Zip
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\check-package.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\check-package.ps1 -Headless
```

Para uma verificação curta use `-Quick` no lugar de `-BothTerrains`. Depois da importação, `python tools/ensaios.py` recria o pacote de ensaios. Os vídeos usam FFmpeg e [film-tunnel.ps1](../tools/film-tunnel.ps1), com `-Pilot` no segundo vídeo.

## Próximos pontos de trabalho

1. **Manobra real do jogador.** Recolher o voo com o DualSense e comparar trajetória, atitude, vento e impulso nos dois segundos antes e depois da queda aparente. Conferir latência, precisão e conforto no controle físico. Preservar os ajustes aprovados.
2. **Física.** Calibrar [resposta lateral](resposta.md), espiral a 105 nós, estol invertido e recuperação com pouca energia. Confrontar os parâmetros com medições independentes. A assistência não garante recuperação dentro dos limites de velocidade ou resistência.
3. **Túnel e propulsão.** Validar distribuição de pressão e escoamento com dados experimentais. O campo de baixa velocidade e os [modelos importados](modelos-tunel.md) são aproximações. O planador, o paraquedas de carga e os turbojatos são de bancada. Só o PT-SDV é pilotável. Novos veículos precisam de massa, inércia, juntas e parâmetros próprios. Faltam mapas reais das turbinas, falhas térmicas próprias de cada instalação e acoplamento de paraquedista e velame.
4. **Piloto.** Separar os movimentos do corpo, cintos, assento e interior. As seis regiões usam filtros e hipóteses de exposição. Os resultados não têm validade médica.
5. **Desempenho.** Na [medição local](otimizacao-tunel.md), o p95 foi 9,05 ms em reprodução normal e 15,12 ms no arraste. Priorizar a primeira entrada no túnel, que levou 165,72 ms, e verificar a pequena variação do contador de memória nas trocas de materiais de duas faces. Manter os ensaios comparativos na mesma resolução, qualidade e percurso.

O projeto é uma alfa de entretenimento. Os modelos não são certificados para instrução de voo, investigação de acidentes ou avaliação de risco.
