# Por que Serra do Vento usa Godot

Decisão de 28 de dezembro de 2026 · Windows x86-64

Escolhemos [Godot 4.8 estável, edição padrão](https://godotengine.org/download/archive/4.8-stable/). O [projeto](../game/project.godot) usa Forward+, Jolt e 120 passos de física por segundo. A decisão se mantém mesmo com liberdade para trocar a licença do jogo. O principal critério foi conseguir alterar o modelo de voo, repetir uma aproximação e verificar o resultado no notebook de desenvolvimento sem depender de uma conta ou de uma compilação do editor.

## Comparação

| Motor | Valor para este jogo | Desenvolvimento, publicação e custo |
| --- | --- | --- |
| **Godot 4.8** | Cenas e scripts em texto, testes sem janela, exportação por linha de comando e suporte a controles pelo SDL 3. O terreno, a água e os danos estruturais exigem trabalho próprio. | [Download portátil](https://godotengine.org/download/windows/), sem ativação. A [licença MIT](https://godotengine.org/license/) permite vender o jogo e escolher a licença do código próprio, sem royalties. |
| **Unreal Engine 5.9** | Melhor conjunto pronto para uma serra extensa, com [World Partition](https://dev.epicgames.com/documentation/en-us/unreal-engine/world-partition-in-unreal-engine), iluminação dinâmica e [fratura de objetos pelo Chaos](https://dev.epicgames.com/documentation/en-us/unreal-engine/chaos-destruction-in-unreal-engine). | O [Launcher exige login](https://dev.epicgames.com/documentation/en-us/unreal-engine/install-unreal-engine), mas a [versão 5.9 tem fontes públicas](https://www.unrealengine.com/ue-on-github). A [EULA vigente](https://www.unrealengine.com/eula/unrealengine) permite licenciar separadamente o código original. Para jogos comerciais, a taxa padrão é 5% sobre receita sujeita a royalties, com exclusão do primeiro US$ 1 milhão por produto e outras exceções. |
| **O3DE 26.10** | [Terreno e vegetação](https://docs.o3de.org/docs/user-guide/visualization/environments/terrain/) integrados, PhysX e extensão em C++. | [Apache 2.0 ou MIT](https://github.com/o3de/o3de/blob/development/LICENSE.txt), sem royalties. Há [instalador público](https://docs.o3de.org/download/), mas o [ambiente de desenvolvimento](https://docs.o3de.org/docs/welcome-guide/requirements/) envolve Visual Studio, SDK e configuração do projeto nativo. |
| **Unity** | C#, ferramentas de terreno e renderização para PCs. A ativação da licença pelo Hub cria uma etapa adicional para novos colaboradores. | [Unity Personal](https://unity.com/legal/editor-terms-of-service/software) é gratuito para jogos elegíveis até US$ 200 mil de finanças totais nos últimos 12 meses. O editor e o runtime seguem termos próprios. |
| **CRYENGINE** | Ferramentas para ambientes naturais, com maior dependência do fornecedor. | [Launcher com conta](https://www.cryengine.com/download). A Crytek [exige registro até para jogos gratuitos](https://www.cryengine.com/support/view/licensing) e prevê 5% sobre a receita bruta após a isenção anual de US$ 5 mil por jogo. |

## Por que o Unreal continuou em consideração

No i7-11800H com 32 GB de RAM e RTX 3070 Laptop, a compilação é plausível. A inspeção dos discos locais C e D encontrou Build Tools 2022 17.14, compilador MSVC 14.44.35229 e Windows SDK 26100, compatíveis em versão com os [requisitos publicados](https://dev.epicgames.com/documentation/en-us/unreal-engine/setting-up-visual-studio-development-environment-for-cplusplus-projects-in-unreal-engine). O editor e o Launcher não foram encontrados. O repositório oficial respondeu sem login e listou a versão 5.9.0. Não compilamos o Unreal nem comparamos taxas de quadros entre motores.

O [processo de compilação](https://github.com/UnrealEngine/UnrealEngine/tree/5.9.0-release) inclui dependências adicionais e a preparação do editor. O Godot já permite [importar, executar testes e exportar por linha de comando](https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html). Vale revisar a escolha se medições demonstrarem que a distância de visão e o carregamento da serra limitam o jogo mesmo após otimização.

## Como validar a escolha

- **Voo e danos.** Repetir os mesmos comandos em voo livre e em missão, variando a taxa de renderização. Conferir trajetória, atitude, perda de sustentação, falha de motor e assimetria após dano a uma asa. O modelo de seis graus de liberdade precisa calcular forças e momentos. O [Jolt](https://docs.godotengine.org/en/stable/tutorials/physics/using_jolt_physics.html) fornece física de corpos e contatos. Fratura por partes e deformação contínua por uma rede de nós e vigas são técnicas distintas.
- **Serra e cabine.** Medir tempo de quadro e uso de memória na aproximação sobre fazendas, no reflexo do lago e em voo rente às encostas. Testar vegetação por setores e níveis de detalhe. Observar a estabilidade dos instrumentos e das rodas longe da [origem do mapa](https://docs.godotengine.org/en/stable/tutorials/physics/large_world_coordinates.html).
- **DualSense.** O [Godot usa SDL 3 no Windows](https://docs.godotengine.org/en/stable/tutorials/inputs/controllers_gamepads_joysticks.html) e a [Sony documenta o pareamento Bluetooth](https://www.playstation.com/pt-br/support/hardware/pair-dualsense-controller-bluetooth/). Confirmar no controle físico os dois analógicos, os gatilhos independentes, as zonas mortas e a reconexão. Testes simulados não comprovam o funcionamento do dispositivo.

## Distribuição

O código do jogo segue a [GPLv3](../LICENSE). Cada lançamento deve oferecer o código-fonte correspondente e conservar os [avisos do Godot e de suas dependências](https://docs.godotengine.org/en/stable/about/complying_with_licenses.html). Para publicar modelos, texturas, sons e fontes no GitHub, registrar autoria, origem e licença de cada recurso externo. Verificar especificamente a permissão de redistribuir os arquivos originais, inclusive para uso comercial.
