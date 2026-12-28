# Serra do Vento

O código e a documentação são organizados para que alterações autônomas sejam revisáveis. Consulte [o registro de retomada](docs/retomada.md) para identificar o último pacote testado, as limitações conhecidas e o estado das tarefas. A interface e os textos do jogo estão em português brasileiro.

- Leia `docs/plano.md` e os contratos das pastas envolvidas. Registre a hipótese, o caso de teste e a medida de sucesso para cada mudança física ou de desempenho.
- A raiz Godot é `game/`. Ferramentas e geradores ficam em `tools/`. Mantenha o editor portátil em `.engine/`, protótipos em `.cache/` e pacotes em `build/`.
- Use metros, segundos e radianos internamente. O avião aponta para −Z, +Y é para cima e +X é a direita. Só converta para unidades aeronáuticas na interface do modelo. Preserve os 120 passos por segundo independentemente do FPS.
- Mantenha a simulação independente de câmera, áudio, renderização e controle físico. O modo assistido precisa continuar pilotável por quem segura o controle.
- Prefira GDScript tipado, arquivos de texto e geradores versionados. Não dependa da presença de um cache de classes criado pelo editor para executar os testes.
- Importe o projeto e execute testes determinísticos antes de empacotar. Para mudanças visuais examine capturas no solo, no ar e na cabine. Compare tempos de quadro com resolução, percurso e qualidade constantes.
- Preserve avisos de licença e registre a origem de cada asset. Evite incluir dados pessoais, caches, credenciais e instaladores em commits.
