# /importar-tarefa

**Objetivo:** criar a pasta local da tarefa e consolidar fontes de entrada (Trello, PDF, imagens, outros documentos, texto no prompt).

**Entradas aceitas:** link do Trello, card number (`#NNNN`), PDF, imagens, **vídeos (arquivo ou link)**, outros documentos, texto solto no prompt — isoladamente ou combinados.

**Saídas:**
- Pasta em `D:/joabe/Documents/dev/.claude-projects/.claude-dpc/.work-items/cards/{codigo}-{slug}/` (com Trello) ou `D:/joabe/Documents/dev/.claude-projects/.claude-dpc/.work-items/{slug}/` (sem Trello). É o local físico; o `.claude/.work-items/` do workspace é um junction para ele.
- Arquivos mínimos: `metadata.json`, `conteudo-do-card.md` ou `conteudo-da-tarefa.md`, `consideracoes.md`, `planejamento.md` (inicial), `desenvolvimento.md` (inicial), anexos copiados (`images/` + outros).
- Com vídeo: `videos/<nome>.md` (relatório do `/watch`) + `videoAssets` no `metadata.json`.

**Não faz:** alterar código, criar branch, gerar planejamento técnico.

**Vídeos ([tarefas.md §4.8](../docs/regras/gerenciar-regras/tarefas.md)):** todo vídeo envolvido (anexo ou link do card, arquivo avulso) é assistido com o `/watch` — skill `watch:watch`, motor **local**, `--detail efficient`, `WATCH_WHISPERX_LANGUAGE=pt`. O relatório vai para `videos/<nome>.md` e entra no conteúdo consolidado como `## Fonte: Vídeo — <nome>`. **Vídeo com mais de 5 min não é processado sozinho:** alertar (nome + duração) e perguntar — processar inteiro, trecho (`--start/--end`) ou pular. Chamado como subagente (`Agente Importar Tarefa`), não pergunta: devolve `videosPendentes` no JSON e o orquestrador decide.

**Múltiplos cards ([tarefas.md §9](../docs/regras/gerenciar-regras/tarefas.md)):**
- **Modo A (separados):** invocado uma vez por card pelo orquestrador → cada chamada cria uma pasta single-card normal. Sem lógica especial aqui.
- **Modo B (mesclados):** invocado uma vez com todos os cards → cria **uma** pasta `cards/{codigo-primeiro}-{slug}/`, com `conteudo-do-card.md` consolidando cada card em uma seção `## Fonte: Trello #NNNN` (reuso da consolidação de §4.7) e `metadata.json` com o array `cards: [...]` (§5).

**Fluxo detalhado:** [tarefas.md §2.1 e §4](../docs/regras/gerenciar-regras/tarefas.md).

**Exceções:**
- Sem informação para nomear a pasta ou identificar o projeto → interromper e perguntar antes de criar qualquer arquivo.
- PDF sem `ocr.md` gerado → bloquear a conclusão ou documentar justificativa explícita de falha.
- Vídeo ≤ 5 min sem `videos/<nome>.md` gerado → bloquear a conclusão ou documentar justificativa explícita de falha em `consideracoes.md`. Vídeo > 5 min fica `pendente` em `videoAssets` até o usuário decidir (não conta como falha).
- `/watch` falhou com o motor local → informar o motivo e perguntar; **nunca** trocar para `--engine gemini` por conta própria.
- Tarefa de migração de tela do Maracanã → seguir também [migracao-legado.md](../docs/regras/gerenciar-regras/migracao-legado.md).

**Modificador `--explicar`:** se a invocação trouxer `--explicar`, após concluir a importação, rodar [`/explicar`](explicar.md) sobre a pasta criada e gerar `explicacao.md`. Não altera os limites desta fase.

**Encerramento:** informar o caminho da pasta criada e que o próximo passo é `/planejar-tarefa`.
