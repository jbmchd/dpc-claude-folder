# Planejamento — Card #3486 (+ complemento Telegram)

> 📌 **Cópia versionada (17/12/2026)** do `planejamento.md` do card, que vive em `.work-items/cards/3486-…/` (pasta no `.gitignore`). Os links para `desenvolvimento.md` e `attachments/` não resolvem em um clone novo. Resumo e estado atual: [15_reforma-tributaria-card-3486.md](15_reforma-tributaria-card-3486.md).

> Gerado pelo `/planejar-tarefa` em 15/12/2026. **Nenhum código foi alterado e nenhuma branch foi criada.**
> Classificação: **complexa**, multi-projeto (ApiNFE, ApiDPC, DPC) + hub DFe (`.claude/docs/nfe_dfe`).
> Três frentes na mesma tarefa, por decisão do usuário: **(A)** eventos do destinatário (NT 2026.011), **(B)** DANFE com impostos da Reforma (NT 2026.010 v1.10), **(C)** relatório avançado por ITEM.

> **Revisão de 16/12/2026 (Opus), com decisões do Joabe.** Prevalece sobre qualquer trecho antigo deste arquivo que a contradiga.
> 1. **Uma branch só** para as três frentes, a consolidada `feature/dfe-documentos-fiscais` (ver Branch).
> 2. **Eventos RTC manuais, pela web, nesta execução.** Nada novo automatizado no motor (nenhum comando agendado, nenhum disparo após a entrada no ERP, diferente das manifestações atuais). A "fase 2 automática" citada pelo Sérgio (#7762) **não entra nesta execução**; **será pensada depois**, como regra **configurável pelo usuário** numa tela de parâmetros (por CGO, natureza, família etc.), **fora do código** (ver A.7).
> 3. **Campos que o usuário preenche vêm sempre em branco.** Nenhum pré-preenchimento a partir da nota, do item ou de evento anterior.
> 4. **Frente A:** a `sped-nfe` oficial passou a ter os eventos novos (commits de 14 e 15/12/2026). A abordagem passa a ser **atualizar a biblioteca**, não montar o XML no ApiNFE (ver A.3).
> 5. **Frente B:** a `sped-da` oficial já tem a classe `DanfeRtc` com a NT 2026.010. A abordagem passa a ser **portar essa classe** para o fork da ApiDPC, não reescrever o `Danfe` (ver B.3).
> 6. **Frente C:** a restrição `DPC_DFE_USUARIO_COLUNA_CK1` existe e só aceita as telas atuais. A DDL é certa, não "talvez" (ver C.3).
> 7. **Tudo na base de testes** (Joabe, 16/12): todo trabalho, DDL e teste acontece na base de teste (`oracle_tst`) e no ambiente de homologação da SEFAZ (`TIPO_AMBIENTE=2`). **Nada** em produção e **nada** na base oficial (beta) nesta tarefa. Isso substitui o "fluxo de ambientes" da seção Branch e o "levar a branch para produção" que aparece nela e em A.4: os scripts de DDL ficam versionados no hub, mas só são aplicados na base de teste.
> 9. **Aprovação (Joabe, 16/12/2026): executar pela frente B (DANFE).** As frentes C e A só começam depois, com nova ordem do Joabe; as decisões C1 (escopo de colunas) e A1 (verde = evento inteiro ou só os campos) continuam em aberto até lá. Notas para teste: o **monitor que copia notas da produção para a base de teste está funcionando**, então os testes usam notas já presentes em `oracle_tst`; **não é preciso acessar a produção** para obtê-las (a regra "tudo na base de testes", item 7, segue valendo).
> 8. **Decisões D1 a D6 respondidas** (ver "Dúvidas em aberto"): permissão `EVENTO_RTC` única, flag própria por empresa, orientação do DANFE pela regra atual, item como leitura, prazo ignorado, `sped-nfe` decidida no final.

## Branch

> **AVISO (obrigatório antes de codificar, em `/executar-tarefa`):** fazer checkout da `feature/dfe-documentos-fiscais`, trazer a `master` para ela e **só então** alterar código. Os três repositórios estavam com árvore limpa em 16/12/2026 (ApiNFE já em `feature/dfe-documentos-fiscais`; ApiDPC e DPC em `feature/3471-apicte`). Conferir de novo na execução.

- **Branch da tarefa:** `feature/dfe-documentos-fiscais`. **Uma só para as três frentes** e **mesmo nome nos três repositórios** (ApiNFE, ApiDPC, DPC), usada só onde houver alteração.
- **Origem da decisão:** o Joabe, em 16/12/2026. Segue a convenção do hub DFe (branch consolidada do módulo, desde 15/09/2026; memória `project_dfe_branch_unica_consolidada`).
- **Base:** `master` nos três (`origin/HEAD` aponta para `master`; não existe `main`).
- **Status em 16/12/2026 (após `git fetch`):** existe local e no remoto nos três, **sem nenhum commit próprio**. Está só **atrás** da `master` (ApiNFE 4, ApiDPC 121, DPC 129 commits) e **sem PR aberto**. Primeiro passo da execução, em cada repo: `git checkout feature/dfe-documentos-fiscais && git merge --ff-only origin/master`. Se o `--ff-only` falhar (alguém commitou na branch), parar e perguntar.
- **Consequência de uma branch só:** o DANFE (B), cuja produção a NT marca para "até 01/2027", só sobe quando a branch inteira subir. Para não segurar o B, a frente A deve ficar **completa atrás da trava desligada** (`dfe_evento_rtc_ativo = N`, ver A.4). Assim a branch pode ir para produção antes de a SEFAZ aceitar os eventos em homologação (11/01/2027), e o teste real da A é feito depois, só ligando a trava.
- **Fluxo de ambientes (SUPERADO nesta tarefa pela decisão 7 do topo: tudo na base de testes; nada em beta nem produção). Texto original da memória `feedback_fluxo_desenvolvimento_padrao_dpc`, mantido só como referência para quando a tarefa sair da base de testes:** local → **beta** (demanda fiscal/DFe, sem alpha) → PR para `master` → PR `master → production` depois de aprovado. Push, PR e produção são sempre a pedido do usuário; produção é só do Douglas, via PR. ApiNFE não tem workflow de CI nem beta (ver `reference_ambientes_alpha_beta_producao`).

## Consultas feitas para este planejamento

| Fonte | Para quê |
|---|---|
| `.claude/commands/planejar-tarefa.md`, `tarefas.md` §2.2 e §6, `git-workflow-branches.md` | Fluxo, estrutura e regras de branch |
| `.claude/docs/nfe_dfe/docs/readme.md` e `04_dados-tabelas.md` | Desenho do motor, tabelas `dpc_dfe_nota_item`, `dpc_dfe_evento`, `dpc_dfe_manifestacao` |
| NT 2026.011 v1.00 (anexo do card, extraída com `pdftotext`) | **Fonte normativa dos eventos.** Lida a lista, os leiautes dos eventos do destinatário e as regras de validação. Sem Context7 (exceção fiscal do CLAUDE.md) |
| NT 2026.010 v1.10 (anexo) | **Fonte normativa do DANFE** (itens 4.1 a 4.13 e cronograma) |
| DANFE de exemplo (anexo) | Referência visual do gerador externo (a NT prevalece; o próprio Sérgio avisou que o exemplo da NT é pobre) |
| Imagem do card | É a tela **Sefaz > Documentos > NF-e** (abas Recebidas/Emitidas/Transporte/Citadas/Indefinidas; botões Colunas, Relatórios, Baixar e compartilhar, **Manifestar**, Pedidos de manifestação). Mostra onde a "nova opção" entra (ao lado de Manifestar). Coluna Manifestação mostra `QIVE` nas notas |
| Código: `ApiNFE` (`DfeManifestacaoController`, `DfeManifestacaoRepository`, `DfeSefazRepository`, `DfeCteDesacordoRepository`, `routes/web.php`), `vendor/nfephp-org/sped-nfe` 5.2.6; `ApiDPC` (`SefazNfeRepository`, `SefazDocumentoRepository`, `Support/DanfeComEan`, `packages/sped-doc-aux`); `DPC` (`sefaz/documentos/**`, `relatorioAvancado.js`) | Padrões a reaproveitar e lacunas |
| Banco (MCP `dpc_mcp`) | **Indisponível no planejamento e na revisão (ECONNREFUSED em 15 e 16/12).** Nenhuma consulta feita. As estruturas citadas vêm dos docs do hub e do DDL versionado; o executor deve **conferir no banco** (itens marcados "conferir") |
| **Revisão 16/12:** GitHub `nfephp-org/sped-nfe` (tags, commits, `master`) | Tags até **v5.2.12 (12/12/2026)**, sem os eventos novos. O `master` de 15/12 tem os eventos novos em `TraitEventsRTC` e `Tools`. XSD em `schemes/PL_010i` |
| **Revisão 16/12:** GitHub `nfephp-org/sped-da` (`src/NFe/DanfeRtc.php`, `DanfeRtcPdf.php`) | Classe oficial do DANFE da NT 2026.010 (retrato e paisagem), commits de 16/10 a 24/11/2026 |
| **Revisão 16/12:** NT 2026.011 e NT 2026.010 (cronogramas, regra de lote) com `pdftotext -layout` | Confirmou as datas do plano e a orientação de **não** usar lote nos eventos RTC (NT 2026.011, p. 8) |
| **Revisão 16/12:** DDL versionado do hub (`02_estrutura_telas_dbeaver.sql`) | Confirmou `DPC_DFE_USUARIO_PERMISSAO_CK1` (só `MANIFESTAR`) e `DPC_DFE_USUARIO_COLUNA_CK1` (só `NFE, CTE, NFSE, NFE_REL, CTE_REL, NFSE_REL`) |

> Docs de `alterar-codigo/` (convenções e checklists de ApiNFE, ApiDPC e DPC): o `CLAUDE.md` de ApiDPC e DPC foi carregado e é a base das regras abaixo; o executor deve reler `apinfe-convencoes.md`, `apidpc-convencoes.md`, `dpc-convencoes.md` e os checklists `-nova-feature.md` de cada projeto antes de codificar. ApiNFE: resposta usa `mensagem`, token em query string, Lumen 10 / PHP 8.2. ApiDPC: Laravel 5.5 / **PHP 7.2** (sem `fn()`, `??=`, `match()`; o `php` do PATH é 8.2 e o `php -l` não pega isso).

## Visão geral e ordem sugerida

```mermaid
flowchart LR
    subgraph B["B. DANFE (ApiDPC)"]
        B1["Portar DanfeRtc (sped-da)<br/>para o fork, PHP 7.2"]
    end
    subgraph A["A. Eventos do destinatário (manuais)"]
        A0["Passo 0: atualizar sped-nfe<br/>+ regressão do motor"] --> A1["ApiNFE: envio manual RTC<br/>+ trilha + permissão + trava"]
        A1 --> A2["DPC: botão/modal na<br/>tela Documentos NF-e"]
    end
    subgraph C["C. Relatório por ITEM"]
        C1["ApiDPC: família NFE_ITEM"] --> C2["DPC: seletor ITEM/NOTA<br/>no Relatório Avançado"]
    end
    B --> HUB["Atualizar hub DFe<br/>(02, 04, 06, 07, 09, 13)"]
    A --> HUB
    C --> HUB
```

| Frente | Tamanho relativo | Prazo externo conhecido | Depende de | Observação |
|---|---|---|---|---|
| **B. DANFE** | Médio (portar `DanfeRtc`, ~1.000 linhas, para PHP 7.2 + itens da NT 1.10 que ela não tem + EAN) | NT: produção "01/12/2026" e "até 01/2027"; Sérgio informou **01/01/2027** | Decisão sobre valores comerciais (ver dúvida B1) | É o que tem data mais próxima. Não depende da A nem da C |
| **A. Eventos** | **Grande** (até ≈15 eventos de destinatário, cada um com formulário próprio; atualização da `sped-nfe`; DDL, permissão, tela) | SEFAZ: homologação a partir de **11/01/2027** e produção a partir de **18/01/2027** (1º grupo) e **08/03 / 05/04/2027** (2º grupo) — ver §A.2 | Tag nova da `sped-nfe`; definição, com o Sérgio, de **quais** eventos a DPC realmente usa | Construída inteira atrás da trava desligada; o teste ponta a ponta em homologação só vem depois de 11/01/2027 |
| **C. Relatório por item** | Médio | Nenhum | Lista de colunas (Qive) | Independe das outras duas; menor risco |

**Ordem recomendada (tudo na mesma branch, um commit lógico por frente):** B primeiro (data mais próxima) → C (independente, menor risco) → A (a maior; termina atrás da trava, e o envio real só depois da homologação). Como a branch é uma só, a entrega em produção é única: ver "Consequência de uma branch só" em Branch. **Prazos em dias/semanas não foram estimados aqui**: Sérgio pediu uma previsão (Telegram #7762) e ela deve ser dada pelo Joabe depois de resolver as dúvidas da seção final. Este documento só fixa o tamanho relativo e as datas impostas pelas NTs.

---

## Frente A — Eventos do DESTINATÁRIO da NF-e (NT 2026.011)

### A.1 Escopo (e o que fica de fora)

- **Dentro:** geração **manual**, **por permissão**, na tela **Sefaz > Documentos > NF-e** (botão novo ao lado de "Manifestar"), para NF-e modelo 55 **recebidas** (DPC como destinatário, `tpAutor = 2`). **É a única forma de gerar esses eventos.**
- **Fora desta execução, por decisão do Joabe (16/12/2026):** qualquer automação no motor. Nada de comando agendado, fila, cron ou disparo após a entrada da nota no ERP (CGO, natureza de despesa, produto...), ao contrário das manifestações atuais. A "fase 2" pedida pelo Sérgio (#7762) **fica para depois**: primeiro o envio manual, e a automação será pensada em seguida, **configurável pelo usuário** (CGO, natureza, família...) e não no código (ver **A.7**). Nesta execução, não criar estrutura "para o futuro" (núcleo separado para um comando, catálogo de regras de disparo etc.): o envio é chamado só pelo endpoint da tela.
- **Campos em branco (decisão do Joabe, 16/12/2026):** todo campo que o usuário preenche no formulário do evento (valores de IBS/CBS, quantidades, unidades, base, código `cCredPres`, motivo, indicadores de aceite etc.) **abre vazio**. Nada vem da nota, do item, de evento anterior nem de padrão. A tela pode **mostrar** os dados da nota e do item como referência **somente leitura**, fora dos campos de entrada; o usuário digita tudo.
- **Fora (Consinco):** eventos do **emitente** (nota própria; C5 Web > Fiscal > Painel de eventos fiscais > Envio de eventos — Telegram #7767/#7768) e eventos do **Fisco** (412xxx).
- **Fora:** NFC-e (modelo 65), CT-e, MDF-e, NFS-e.

### A.2 O que a NT 2026.011 v1.00 diz (conferido no PDF; corrige a tabela preliminar de `consideracoes.md`)

Fontes: NT 2026.011 itens 2.1 (lista), 2.3 a 2.32 (leiautes e regras). Marca: 🟢 = lido na NT.

| Evento | Código | Autor (regra da NT) | Estrutura (resumo) | Cancelável (110001)? | Observações 🟢 |
|---|---|---|---|---|---|
| Solicitação de apropriação de crédito presumido | **211110** | Destinatário se `tpNF=1` (nota de saída do fornecedor); Emitente se `tpNF=0` | `gCredPresOper` por item: `nItem`, `vBCCredPres`, `cCredPres` (Anexo IV), `gIBSCredPres`, `gCBSCredPres`; `xDecPag` condicional | Não (erro se corrige com 211118) | Exige a **tabela cCredPres / Anexo IV** (indicadores `indDecPag`, `ind_gIBSCredPres`, `ind_gCBSCredPres`); valor = base x percentual, tolerância 0,01. **O mais complexo** |
| Estorno de crédito presumido via nota | **211114** (novo) | idem | `vCredPresIBS`, `vCredPresCBS` por item | Não | |
| Estorno de crédito presumido via evento | **211118** (novo) | idem | Referencia o evento a estornar (ID = "ID"+tpEvento+chave+nSeq) | Não | A extração de texto do PDF embaralhou os nomes dos campos desta tabela: **conferir direto na NT p. 24-25** |
| Apropriação de crédito de CBS (bens recebidos em devolução de vendas anteriores a jan/2027) | **211122** (novo) | idem | `gCreditoCBS` por item: `vCredCBS` | **Sim**, e só pode haver 1 ativo | **Único autorizado no Ambiente Nacional**; todos os outros na **SVRS** |
| Perecimento/perda/roubo/furto no transporte contratado pelo adquirente | **211124** | Destinatário (nota de saída) | `dPerda`; `gPerecimento` por item: `vIBS`, `vCBS`, `qPerecimento`, `uPerecimento` | Sim | Campos atualizados nesta NT |
| Aceite de débito na apuração por emissão de nota de crédito | **211128** | Destinatário | `indAceitacao` | Não (substitutivo) | Só para NF-e de **nota de crédito** (tipos 01 e 04 pelas regras de validação) |
| Imobilização de item | **211130** | Destinatário | `gImobilizacao` por item: `vIBS`, `vCBS`, `qImobilizado`, `uImobilizado` | Sim | |
| Aceite de crédito na apuração por emissão de nota de débito | **211134** (novo) | Destinatário | `indAceitacao` | Não | Exigido para nota de débito tipo "09 - Retorno por recusa parcial na entrega" |
| Apropriação de crédito de combustível | **211140** | Destinatário | `gConsumoComb` por item: `vIBS`, `vCBS`, `qComb`, `uComb` | Não | Só cadeia de combustíveis (art. 172 da LC 214); IBS > 0 antes de 2029 é rejeitado |
| Estorno de crédito de combustível | **211144** (novo) | Destinatário | `idEvento` + `gConsumoComb` | Não | idem |
| Apropriação de crédito de bens e serviços que dependem de atividade do adquirente | **211150** | Destinatário | `gCredito` por item: `vCredIBS`, `vCredCBS` | Não | |
| Estorno (apropriado por solicitação) | **211154** (novo) | Destinatário | `idEvento` + `gCredito` | Não | |
| Estorno (apropriado automaticamente) | **211158** (novo) | Destinatário | `gCredito` por item | Sim | |
| Declaração de IBS sobre entrada de bem em área incentivada | **211170** (novo) | Destinatário | `indInternalizacao` + `gTribIBS` por item (CST, cClassTrib, alíquotas efetivas...) | Sim | **Só em produção a partir de 2029** |
| Percentuais de participação na aquisição de consórcio | **211180** (novo) | Destinatário (consórcio público) | `gPercParticipacao` (até 6.000 ocorrências) | Não | Improvável para a DPC |
| Estorno de crédito (genérico) | **211190** (novo) | Destinatário | `gCredito` por item: `vCredIBS`, `vCredCBS`, `cMotivo`, `xMotivo` (500) | Sim | |
| Manifestação sobre transferência de crédito (sucessão) IBS | **212110** | Lista diz "Destinatário"; o corpo diz `tpAutor=8` (Sucessora) | `indAceitacao` | Não | **Inconsistência interna da NT**; só vale em sucessão empresarial. Sugestão: fora desta entrega |
| Informação de efetivo pagamento integral (liberar crédito presumido do adquirente) | 112110 | Emitente (tpNF=1) / Destinatário (tpNF=0) | `indQuitacao=1` | Não | **Só em produção a partir de 2028**. É do **fornecedor**; fora desta entrega |
| Cancelamento de evento | **110001** | Mesmo autor do evento cancelado | `tpEventoAut`, `nProtEvento` | — | Só cancela: 112120, 112124, 112130, 112140, 112160, 211122, 211124, 211130, 211158, 211170, 211190, 412150, 412154. Autorização na SVRS (AN se o cancelado for 211122) |

**Regras transversais 🟢 (valem para todos):**
- **Um evento por requisição:** a NT orienta **não compor lote** para estes eventos (o lote de até 20 deve ser eliminado no futuro). Diferente da manifestação (lote de 20).
- **Autor:** CNPJ do certificado = CNPJ do destinatário da NF-e (rejeição 575 se divergir); `tpAutor=2`; incompatibilidade com `tpNF` dá rejeição 1347.
- Eventos incrementais x substitutivos x "só 1 ativo" mudam a regra de sequência (`nSeqEvento`) e de cancelamento: o motor precisa guardar isso por evento.
- Parte geral do evento: MOC 5.8; parte específica no `detEvento` (versão 1.00 de cada `eXXXXXX_v1.00.xsd`). `cOrgaoAutor` = UF do autor; `verAplic` 1 a 20 caracteres.
- **Cronograma da NT (tabela da p. 4, leitura do PDF; a diagramação da tabela é ambígua, conferir):** novos eventos 211122, 211134, 412150, 412154 → **teste 11/01/2027 / produção 18/01/2027**; os demais novos (112124, 112160, 211114, 211118, 211144, 211154, 211158, 211170, 211180, 211190) → **teste 08/03/2027 / produção 05/04/2027**. Os eventos já existentes (211110, 211124, 211128, 211130, 211140, 211150, 212110...) tiveram só ajuste de campos e regras; a data em que ficaram disponíveis veio da NT 2025.002 (**não lida**; conferir).
- **Importante:** as datas acima são de **disponibilização do serviço**, e a própria NT diz que não são, necessariamente, o início da obrigatoriedade do registro (item 1). A obrigatoriedade depende da legislação — pergunta para o fiscal (dúvida A2).

### A.3 Achados no código (o que já existe e o que falta)

**Reaproveitável (padrões já em produção):**
- `ApiNFE/routes/web.php`, grupo `dfe`: manifestação manual (`POST dfe/manifestar`), em massa, e o **desacordo do CT-e** (`POST dfe/cte/desacordo`) — este é o **molde mais próximo**: ato fiscal manual, um documento por vez, validação prévia sem tocar a SEFAZ, trilha de auditoria em tabela própria (`dpc_dfe_cte_desacordo`), permissão `MANIFESTAR`, empresa do usuário em `dpc_dfe_usuario_empresa`, `status_manifestar='S'`.
- `DfeManifestacaoRepository`: `usuarioPodeManifestar`, `empresasDoUsuario`, `porChaves`, retorno 135/136/573 tratados como sucesso, freio de 656 (`motivoBloqueio` em `DfeManifestacaoEnvioRepository`).
- Certificado e identidade fiscal: `CertificadoDigitalRepository` + `DfeEmpresaRepository::dadosCadastrais` (nada do Consinco). Certificado vem do banco.
- Front: `ModalManifestar.vue` chama a ApiNFE direto (`ENDERECO_APINFE + api.env.DFE + "/manifestar"`); `acoes.metadados.pode_manifestar` (vindo de `SefazDocumentoRepository::podeManifestar`) governa o botão.
- `dpc_dfe_nota_item` já guarda por item: `nro_item`, `cod_produto`, `cod_ean`, `dsc_produto`, `cod_ncm`, `cod_cfop`, `sig_unid_com`, `qtd_comercial`, `vlr_unit_com`, `vlr_produto`, **`cod_cst_ibscbs`, `cod_class_trib`, `vlr_bc_ibscbs`, `vlr_ibs`, `vlr_cbs`**. Esses dados servem para **validar** o que o usuário digitou (item existe, quantidade e valor não passam do item) e para **mostrar** o item como referência somente leitura. **Não** são usados para preencher campo nenhum (decisão do Joabe, ver A.1). Só existem para nota com XML completo (`procNFe`); nota só-resumo não tem item e **não deve** aceitar evento por item.

**Biblioteca — situação revista em 16/12/2026:**
- ApiNFE usa `nfephp-org/sped-nfe` **v5.2.6** (`composer.json`: `"nfephp-org/sped-nfe": "^5.0"`, PHP `^8.1`). Nessa versão os eventos novos **não existem**: `Tools::tpEv()` é privado e lança `RuntimeException` para código desconhecido, e não há os XSD. Era a "lacuna crítica" da primeira versão deste plano.
- **Mudou em 14 e 15/12/2026:** o `master` oficial recebeu os commits "eventos RTC ajustes e inclusão de novos" e "eventos RTC ajustes, remoção e testes estáticos" (`f8c9709`, `936ab62`, `69bf5f7`, `6996df8`). Agora o `Tools` conhece 112110, 211110, 211114, 211118, 211120, 211122, 211124, 211128, 211130, 211134, 211140, 211144, 211150, 211154, 211158, 211170, 211180, 211190 e 212110. O `TraitEventsRTC` tem um método por evento. Mapeamento **conferido no código do `master` em 16/12/2026** (eventos do destinatário + cancelamento; os nomes têm erros de grafia da própria biblioteca, "Estono"):

  | Código | Método | Código | Método |
  |---|---|---|---|
  | 110001 | `sefazCancelaEvento` | 211140 | `sefazApropriacaoCreditoComb` |
  | 211110 | `sefazSolApropCredPresumido` | 211144 | `sefazEstornoCreditoComb` |
  | 211114 | `sefazSolicitacaoEstornoCredPresNota` | 211150 | `sefazApropriacaoCreditoBens` |
  | 211118 | `sefazSolicitacaoEstornoCrePresEvento` | 211154 | `sefazEstornoCreditoBens` |
  | 211122 | `sefazSolicitacaoApropriacaoCredCBSDevolVenda2026` | 211158 | `sefazEstonoCreditoBensAutomatico` |
  | 211124 | `sefazRouboPerdaTransporteAdquirente` | 211170 | `sefazDeclaracaoIBSIncidenteALC` |
  | 211128 | `sefazAceiteDebito` | 211180 | `sefazPercParticipacaoConsorcio` |
  | 211130 | `sefazImobilizacaoItem` | 211190 | `sefazSolEstonoCreditoGenerico` |
  | 211134 | `sefazAceiteCreditoNotaDebito` | 212110 | `sefazManifestacaoTransfCredIBS` |

  Na tag que for usada, **conferir de novo** os nomes e as assinaturas (o `master` mudou duas vezes em dois dias).
- **Ainda não há tag** com esses commits: a última é a **v5.2.12, de 12/12/2026**. A biblioteca pede PHP `>= 7.4` (o ApiNFE roda 8.2: ok).
- **XSD:** `schemes/PL_010i` do `master` tem `e211122` e `e211134` (1º grupo, teste em 11/01/2027), mas **não** tem `e211114`, `e211118`, `e211144`, `e211154`, `e211158`, `e211170`, `e211180` nem `e211190` (2º grupo, teste em 08/03/2027). Sem XSD não há validação local desses eventos antes do envio.
- **Nova abordagem:** **atualizar a `sped-nfe`** para a primeira tag que contenha esses commits (esperada v5.2.13) e chamar os métodos dela. **Descartada** a montagem de XML próprio no ApiNFE.
- **Cuidado:** a mesma biblioteca roda o **motor DFe em produção** (distribuição e manifestação, via `App\Repositories\SpedNFeRepository`, o único ponto do `app/` que usa `NFePHP\NFe\Tools`). Sair da 5.2.6 para a 5.2.13+ pede **regressão do motor** (ver A.5, passo 0). Rodar `composer update nfephp-org/sped-nfe` com escopo restrito, sem atualizar o resto.

### A.4 Abordagem proposta

**Camada ApiNFE (envio e regras):**
1. **Catálogo de eventos** (config/array versionado): para cada código — método da `sped-nfe` que o envia (tabela em A.3), descrição para a tela, cancelável?, incremental/substitutivo/único ativo, `tpNF` aceito, regra de vigência (data mínima em homologação e produção) e a **lista de campos do formulário** (por evento e por item, com tipo, tamanho e obrigatoriedade). A tela monta o formulário **vazio** a partir dessa lista; a validação do servidor usa a mesma lista. Habilitar um evento = acrescentar uma entrada. O XML, a assinatura e o `cOrgao` (SVRS/AN) ficam por conta da biblioteca: **conferir** que a tag usada põe 211122 no Ambiente Nacional, como manda a NT.
2. **`DfeEventoRtcRepository`** (molde: `DfeCteDesacordoRepository`): `valida(chave, empresasDoUsuario, tpEvento, payload)` recusando **antes** de tocar a SEFAZ — nota existe, modelo 55, autorizada (`cod_situacao=1`), **empresa é destinatária** (`sig_papel_empresa='DEST'`), empresa do usuário, `status_manifestar`/flag da empresa, `tpNF` compatível, evento disponível na vigência, sequência (`nSeqEvento`) conforme o tipo, duplicidade/único ativo, itens existentes em `dpc_dfe_nota_item` e valores coerentes (ex.: `vCredCBS` não maior que o `vlr_cbs` do item; quantidade não maior que a da nota).
3. **Envio** pelo `SpedNFeRepository`/`DfeSefazRepository` (novo método unitário, **um evento por requisição, sem lote**, como orienta a NT 2026.011 p. 8), chamando o método da `sped-nfe` do catálogo, com o retorno interpretado como já é feito para `retEnvEvento`/`retEvento` (135/136/573 = aceito; demais = rejeição com `xMotivo` na tela). Chamado **só** pelo endpoint da tela (sem comando, sem fila).
4. **Cancelamento (110001):** endpoint próprio, só para os tipos canceláveis da NT, usando o protocolo guardado na trilha.
5. **Trilha de auditoria** em tabela nova (ver DDL abaixo): quem, quando, empresa, chave, tipo, sequência, payload dos itens, status (`P`/`E`/`F`/`C`), `cStat`, `xMotivo`, protocolo, XML enviado/retornado.
6. **Trava global desligada por padrão:** parâmetro novo em `DPC_PARAMETRO` (ex.: `dfe_evento_rtc_ativo`, nasce `N`, mesmo padrão de `dfe_replicacao_prd`). Envio real só com a chave ligada **e** `TIPO_AMBIENTE` coerente. É ela que permite levar a branch única para produção (por causa do DANFE) antes de a SEFAZ aceitar os eventos: com `N`, o botão não aparece e o endpoint recusa. Em desenvolvimento local o ApiNFE aponta para **homologação** (`oracle_tst`); jamais testar envio com ambiente 1.
7. **Rotas** (grupo `dfe`, JWT; resposta com `mensagem`): sugestão `GET dfe/evento-rtc/nota/{chave}` (itens da nota, eventos já enviados, eventos elegíveis), `POST dfe/evento-rtc/enviar`, `POST dfe/evento-rtc/cancelar`. Lumen não tem `->where()`: validar a chave de 44 dígitos no controller.

**Banco (DDL no hub, padrão convergente — NUNCA rodar em produção por conta própria; entregar o script):**
- Tabela nova `poseidon.dpc_dfe_evento_rtc` (+ filha de itens ou coluna CLOB `dsc_payload` com os itens em JSON; decidir no executor; a coluna JSON basta para o envio manual; se a fase 2 (A.7) vier, será pensada à parte) com UK `(chave_nf, cod_tipo_evento, nro_seq_evento)`.
- **Permissão:** `dpc_dfe_usuario_permissao` tem a constraint `DPC_DFE_USUARIO_PERMISSAO_CK1 check (permissao in ('MANIFESTAR'))`. Para criar a permissão nova (sugestão `EVENTO_RTC`) é preciso **recriar a CK1** (`drop` + `add` da constraint, DDL que só o Joabe roda em produção). Espelhar em `SefazParamUsuarioPermissaoRepository::PERMISSOES_VALIDAS` (ApiDPC) e na tela **Sefaz > Parâmetros** (DPC), onde a permissão é concedida.
- Parâmetro `dfe_evento_rtc_ativo` em `03_parametros`.
- Entregar: `01_estrutura_motor`/`02_estrutura_telas` (convergentes), `03_parametros`, `rollback/*_99`, `04_validacao`, CRLF (garantido pelo `.gitattributes`), sem bloco PL/SQL avulso no DBeaver (memória `reference_ddl_dbeaver_sem_bloco_plsql`), e carimbo de "DDL em produção só fora do horário de trabalho".

**Camada ApiDPC:** só o necessário para a tela — `pode_eventos_rtc` em `metadadosListagem()` (hoje só `pode_manifestar`), nova permissão em `SefazParamUsuarioPermissaoRepository`, e (opcional) listar eventos RTC enviados na `detalhe($codDfeNota)` da nota. O envio em si **não passa pela ApiDPC** (como a manifestação).

**Camada DPC (front):**
- Em `sefaz/documentos/nfe/components/Main.vue`: botão **"Eventos RTC"** (`btn btn-default btn-sm`, ícone `fas`, tooltip Bootstrap) visível só com `metadados.pode_eventos_rtc === true`, habilitado com **1 nota selecionada** (um evento por nota, por requisição). Nova `modal/ModalEventoRtc.vue`: escolher o evento (só os elegíveis para aquela nota; **nenhum evento pré-selecionado**), formulário montado pela lista de campos do catálogo com **todos os campos de entrada vazios** (sem valor inicial, sem opção pré-marcada em `indAceitacao` e afins, sem copiar nada da nota, do item ou de evento anterior). Nos eventos por item, o usuário escolhe o item; a tela mostra os dados dele (nº, código, descrição, quantidade, IBS/CBS da nota) **só como referência de leitura**, fora dos campos. Validação no cliente espelhando o servidor, **confirmação reforçada** com o `ModalConfirmar` já usado no conferencia-dda (nunca `confirm()`/`alert()` nativos), black-modal em toda chamada (`open-blackmodal`/`close-blackmodal`), notificação por `bus`, resultado com `cStat`/`xMotivo`/protocolo.
- Histórico dos eventos RTC da nota no `ModalDetalheNota.vue` (aba ou seção), incluindo o botão **Cancelar evento** para os canceláveis (o cancelamento também é manual).
- Seguir o `CLAUDE.md` do DPC: `id` único no `Main`, SCSS aninhado sem `scoped`, FA5 `fas`, modal com `padding-bottom: 15px` no body, `vue-good-table` em modal com `#good-table { max-height }`, tooltip Bootstrap, Vue 2.5 (sem sintaxe Vue 3), `node-sass` (sem `min()/max()` do CSS).
- **Não** criar menu novo: é uma ação dentro da tela existente. Se surgir necessidade de menu, **sempre** por `/criar-menu-dinamico` (nunca à mão).

### A.5 Passos de execução (ordem)

0. **Atualizar a `sped-nfe` e provar que o motor não quebrou (antes de qualquer código da frente A):** (a) conferir se já saiu a tag com os commits de 14-15/12 (`gh api repos/nfephp-org/sped-nfe/tags`; **não** via Context7). Se ainda não saiu quando a frente A começar, **parar e perguntar ao Joabe** se espera a tag ou fixa um commit do `master` (decisão D2 abaixo); (b) `composer update nfephp-org/sped-nfe --with-dependencies`, restrito a ela, **com Composer 2.x** (o global está em 1.10.28 por causa da ApiDPC; memória `reference_apidpc_vendor_exige_composer1`), e ler o diff do `composer.lock` (o `sped-common` pode subir junto); (c) **regressão do motor DFe em homologação/local**, que usa a mesma biblioteca: distribuição (`distDFeInt` por NSU), manifestação manual e em massa, consulta de status; comparar com a 5.2.6 (mesmas respostas, nenhum `RuntimeException`); (d) conferir os XSD que a tag traz e, para os eventos sem XSD, se o portal da NF-e já publicou o pacote de schemas (cookie: `curl -L -c/-b`); (e) conferir, com `pdftotext` e a página do PDF, os campos de 211118/211144/211154 que a extração embaralhou. Registrar o resultado no hub (`02_conhecimento-sefaz.md`) **com marca de confiança** (🟢 só com link do PDF e item; provedor não substitui a NT).
1. DDL + parâmetro + rollback + validação no hub (scripts `.sql`), aplicados primeiro na base de teste; **entregar o SQL de produção ao Joabe**.
2. ApiNFE: catálogo, repositório de validação/trilha, chamada ao método da biblioteca, controller e rotas. Teste **sem enviar**: gerar o XML pela biblioteca (sem transmitir) e validar contra o XSD quando houver; testar as regras de validação (elegibilidade, sequência, `tpNF`, campo vazio rejeitado).
3. ApiNFE: envio real **só em homologação** e **só depois de 11/01/2027** para os eventos novos (e antes, para os já existentes, se a SEFAZ de homologação já os aceitar). Pré-requisito de teste: uma NF-e **autorizada em homologação** com os grupos IBS/CBS, destinada a um CNPJ nosso com certificado de teste (empresas 29/30 têm certificado de teste, ver `10_cadastros-de-teste.md`). Conferir a validade dos **certificados** das empresas em uso (a memória registra vencimento em 20/10/2026; como o motor segue rodando, provavelmente foram renovados — confirmar).
4. ApiDPC: permissão e `pode_eventos_rtc`.
5. DPC: botão, modal, histórico, tela de permissão.
6. Atualizar o hub DFe (obrigatório, memória `project_hub_dfe_central_conhecimento`): `02` (NT 2026.011 com marcas de confiança), `04` (tabela nova), `06`/`05` (rotas), `07` e `09` (DDL e catálogo de scripts), `13` (tela).

### A.6 Riscos da frente A

| Risco | Mitigação |
|---|---|
| **Evento é ato fiscal sem volta** (a maioria não é cancelável) | Trava global `N`, confirmação reforçada, validação prévia, permissão própria, trilha, e envio real só com autorização explícita |
| ~~Duplicidade com a Qive~~ | **Descartado** (Joabe, 16/12): a Qive não existe mais para a DPC; a do Telegram é de outro assinante. A flag própria por empresa (D4) continua útil só para liberar o recurso aos poucos |
| Atualizar a `sped-nfe` quebra o motor DFe de produção (distribuição/manifestação) | Atualização restrita, diff do `composer.lock` lido, regressão do motor antes de qualquer código novo (A.5 passo 0) |
| Tag com os eventos ainda não publicada / XSD do 2º grupo ausente | Esperar a tag ou fixar commit (decisão D2); evento sem XSD fica fora do catálogo até haver schema |
| Usuário digita errado um valor que vai para a SEFAZ (campos sempre em branco, por decisão) | Validação no cliente e no servidor contra os dados do item (sem preencher), confirmação reforçada mostrando o que será enviado, trilha completa |
| Teste ponta a ponta impossível antes de **11/01/2027** para os eventos novos | Construir atrás da trava; testar o gerador sem rede; homologar depois |
| Elegibilidade depende de dados da NF-e que o DPC pode não ter (`finNFe`, `tpNFCredito`, `tpNFDebito`, `tpNF`, `cCredPres`) | Ler do XML em `dpc_dfe_documento` (ou criar coluna na normalização, sem custo de SEFAZ) — **conferir** o que `dpc_dfe_nota` já guarda |
| 211110 depende da tabela `cCredPres` (Anexo IV) | Obter a tabela oficial; se o Sérgio não usar crédito presumido, **adiar** este evento |
| `status_manifestar` chave-mestra por empresa | Reaproveitar a chave-mestra **ou** criar flag própria — decisão do Joabe (D4) |
| Escopo: 15 eventos | Entregar por fatias, começando pelos que o fiscal confirmar (ver dúvida A1) |

### A.7 Direção futura (fase 2): envio automático configurável pelo usuário — **fora desta execução**

> Ponto acrescentado pelo Joabe em 16/12/2026, a partir de conversa com o fiscal: **"começar o envio de forma manual e depois pensar na automação"**.

- **O que fica decidido:** esta execução continua **100% manual** (A.1). Nada de comando agendado, fila ou disparo automático, e **não se cria estrutura "para o futuro"** agora (nenhuma tabela de regras, nenhum núcleo separado para um comando). A fase 2 será **pensada depois**, não está descartada.
- **Direção desejada para a fase 2 (requisitos de desenho, não tarefas):**
  1. **Configurável pelo usuário numa tela de parâmetros**, e **não por dentro do código**: o usuário define qual evento é enviado, e a regra pode usar **CGO, natureza (de despesa), família do produto** e outros critérios parecidos.
  2. Nada de regra fixa em `if` no código (nem CGO, nem natureza, nem família "chumbados").
  3. A tela e as regras seguem as travas e a auditoria já previstas (permissão `EVENTO_RTC`, flag por empresa, trava global, trilha). A automação **não pode** contornar nenhuma delas.
- **Modelo da Consinco (lido no PDF `tela c5 reforma trib.pdf`, enviado pelo Joabe em 16/12/2026; o TDN `pageId=1157983400` devolve 403 a cliente automatizado).** Documento técnico **DSUPFISRT-3185**, "Inclusão das configurações de automações de eventos", do **Painel de Eventos NF-e (PEF)**, TOTVS Varejo Supermercados (linha Consinco), inovação **26.01 (dez/2026)**, exige Service Pack 26.01.XXX ou 26.07.XXX. Caminho: **Fiscal Web > Painel de Eventos > Configurações > aba Parâmetros**.
  - **Motivo:** no supermercado, mandar o evento nota a nota "tornou-se inviável"; automatizar **a partir das informações do XML do fornecedor**.
  - **Só um evento é automatizável: o 211130 (Imobilização de Item)**, para **CGOs de entrada de compra de ativo imobilizado**. Os demais continuam manuais no PEF.
  - **Pré-requisitos:** acesso ao PEF; CGO de entrada de compra de ativo imobilizado cadastrado no ERP; nota de entrada com o XML do fornecedor disponível no Recebimento.
  - **Tela de parâmetros (uma linha por tipo de evento + CGO):** botões **Adicionar** e **Pesquisar**; colunas **Tipo de evento** (ex.: 211130), **CGO** (pode cadastrar mais de um), **Descrição** do CGO, **Envia evento automático** (checkbox), **Situação** (ativo ou não), **Data de ativação** (gravada pelo sistema ao marcar; o usuário não digita) e **Ações**. Desativar = desmarcar o checkbox.
  - **Fluxo na tela (visto no GIF da imagem 1 do mesmo PDF; 140 quadros, 19,6 s, quadros extraídos com o ffmpeg em 16/12/2026):** (1) lista vazia, botão **Adicionar**; (2) modal **"Incluir CGO"** com dois selects, **Tipo de evento** e **CGO** (o CGO só habilita depois de escolher o tipo), botões Cancelar e Incluir; (3) o select de tipo oferece **uma única opção: "211130 - Imobilização de Item"**; (4) o select de CGO lista **todos** os CGOs do ERP (ex.: "1 - COMPRA P/COMERCIALIZACAO", "2 - COMPRA MATERIAL USO/CONSUMO", "3 - COMPRA ATIVO IMOBILIZADO", "4 - AMOSTRA GRATIS - ENTRADA", "5 - RECEB. SERVICO TRANSPORTE (FRETE)"), ou seja, **não filtra** só os de ativo imobilizado: quem escolhe é o usuário; (5) depois de **Incluir**, a linha nasce **Inativo**, checkbox desmarcado, data de ativação "–", e a única ação visível é **Remover**; (6) ao marcar o checkbox abre o modal de confirmação **"Ativar envio automático: Esta ação ativa o envio automático de eventos para este CGO. Deseja ativar?"** (Cancelar e Confirmar); (7) depois de **Confirmar**, a linha fica **Ativo** e a **Data de ativação** é preenchida com a data do dia (16/12/2026 na gravação). **Não aparece no GIF:** desativação, remoção, o envio em si, erros e reenvio.
  - **Regra de data:** ao marcar, o sistema grava a data de ativação e **passa a considerar só as notas de entrada a partir dela** (não é retroativo).
  - **O que o documento não diz:** quais campos saem do XML, em que momento roda o envio (agendado ou ao entrar a nota), como o usuário vê erros e reenvia, e o que acontece com a rejeição da SEFAZ.
- **Atenção, conflito de regra a decidir só na fase 2:** a decisão de **campos sempre em branco** (revisão 16/12, item 3) vale para o envio **manual**. Uma automação, por natureza, **preenche** os campos (valores de IBS/CBS, quantidades, `cCredPres`...) a partir da nota/item/regra. Na fase 2 será preciso decidir de onde vêm esses valores (da nota, de um valor fixo na regra, de uma tabela) e **quais eventos** são seguros para automatizar (evento sem volta, ver A.6). **O exemplo da Consinco aponta o caminho:** só o **211130**, cujos campos (`vIBS`, `vCBS`, `qImobilizado`, `uImobilizado`, NT 2026.011 §2.16) são, **por inferência minha** (o documento não lista os campos), derivados do item do XML do fornecedor; os eventos que exigem julgamento (crédito presumido, estorno, aceite de débito, solicitação de apropriação) ficam manuais.
- **Lições do modelo da Consinco para o desenho da fase 2 (se o Joabe adotar):** (a) tabela de parâmetros com **uma linha por (tipo de evento, critério)**, ativável por checkbox; (b) **data de ativação gravada pelo sistema**, valendo só para notas **a partir dela**, o que impede disparar evento em nota antiga; (c) critério inicial = **CGO** (a Consinco usa só ele); o Joabe quer ampliar para **natureza, família** e afins, o que é decisão da fase 2; (d) **Situação** e **Ações** na linha, e busca; (e) pré-requisito de dados: a regra só vale se o XML do fornecedor e o CGO estiverem disponíveis na nota; (f) permissão e auditoria iguais às do envio manual; (g) **dois passos de segurança**: a regra nasce **inativa** ao incluir e só liga depois de um **modal de confirmação** explícito (no DPC, com o `ModalConfirmar`, nunca `confirm()` nativo); (h) os CGOs vêm da lista do ERP e a tela **não restringe** quais CGOs servem para cada evento, então a validação de coerência (CGO de ativo imobilizado para o 211130) fica a cargo do usuário ou de uma regra extra a decidir.
- **Efeito nesta execução:** nenhum no escopo. Apenas **não fechar portas**: o catálogo de eventos (A.4, item 1) já é uma lista de dados (código → método, campos, regras), que é o que uma tela de parâmetros futura vai referenciar; o envio por endpoint único (A.4, item 3) continua sendo o ponto de entrada que uma automação reaproveitaria.

---

## Frente B — DANFE com impostos da Reforma (NT 2026.010 v1.10)

### B.1 Onde o DANFE do DPC aplicativos é gerado (achado)

- **Fonte do DANFE das telas Sefaz/Gestão de NFe/DDA = ApiDPC**: `SefazNfeRepository::danfe()` → `renderizaPdf()` → `App\Support\DanfeComEan` (subclasse de `NFePHP\DA\NFe\Danfe`). Usado também por `zip-pdf`, e-mail com anexo, `ConferenciaDdaRepository` e `Services/Dda/Cruzamento`.
- A biblioteca é o **fork próprio `m-galdino/sped-doc-aux` 0.1.0**, versionado em `ApiDPC/packages/sped-doc-aux` (repositório do tipo `path`); `src/NFe/Danfe.php` tem 3.379 linhas, TCPDF, paginação por altura de linha. **Zero referências a IBS/CBS/IS** (`grep` retornou 0). O `vendor` não é versionado e o deploy exige `composer install` no container (memórias `reference_danfe_apidpc_subclasse_vendor_nao_versionado` e `reference_apidpc_deploy_exige_composer_install`).
- **ApiNFE (dentro do escopo, decisão B2 do Joabe em 16/12):** o DANFE sai por três pontos, todos com `new Danfe($xml, 'P', 'A4', ...)`, ou seja, o código passa `'P'`, **mas o `Danfe` do pacote também escolhe a orientação pelo `tpImp` do XML** (correção de 16/12 após a execução da frente B: a afirmação anterior de "retrato forçado" estava imprecisa; a D6 vale para os dois projetos): `app/Repositories/DaRepository.php` (`emitirDanfe`, linha 29), `app/Http/Controllers/NotaFiscalController.php` (linha 90, `busca-pdf`) e `GestaoEntradaRepository::downloadDanfe` (que chama o `DaRepository`; o legado "Gestão de Entrada" está sem uso desde 2019, mas o código existe). **Achado importante:** a ApiNFE **não** usa o pacote versionado da ApiDPC. Ela puxa `m-galdino/sped-doc-aux` `dev-master` direto do GitHub de terceiros (`composer.json:17`; commit `033e50d` no `composer.lock`), no mesmo namespace `NFePHP\DA`. Por isso **não dá para instalar o `sped-da` oficial ao lado** (conflito de namespace). Decisão do executor: (a) levar para a ApiNFE o mesmo fork versionado já adaptado na ApiDPC (como repositório `path`), com o `DanfeRtc` portado; ou (b) sobrescrever por subclasse em `app/Support`. A ApiNFE roda PHP 8.2, então a restrição de PHP 7.2 do porte vale só para a ApiDPC. Testar também o fluxo `busca-pdf` (token em query string).
- **A biblioteca oficial já tem o DANFE da NT 2026.010 (achado da revisão de 16/12):** `nfephp-org/sped-da` tem `src/NFe/DanfeRtc.php` (927 linhas, `class DanfeRtc extends Danfe`) e `DanfeRtcPdf.php` (85 linhas, `extends NFePHP\DA\Legacy\Pdf`), com leiaute **retrato e paisagem**. Commits de 16/10 a 24/11/2026 ("campos e itens conforme o modelo da NT 2026.010", "leiaute paisagem", "alíquota efetiva com até 4 casas", "código do produto na descrição e itens em 6 pt"). Ela cobre IBS/CBS por item, monofasia (`gIBSCBSMono`, `vIBSMono`, `vCBSMonoReten`), IS, `pAliqEfet`, `cClassTrib` e `CRT`. **Não** tem `vNFTot` nem `cEAN`: os itens da **versão 1.10** da NT (preço final ao adquirente, dezembro/2026) e a nossa personalização do EAN ficam por nossa conta. Pede PHP `>= 7.4`; não achei sintaxe de PHP 8 nos dois arquivos, mas ela herda do `Danfe` do `master` oficial, que **não é** o nosso fork.
- O DANFE de exemplo do gerador externo é de uma nota **emitida pela própria DPC** (emitente DPC DISTRIBUIDOR ATACADISTA, emissão 14/12/2026). Serve como referência visual. O que o DPC aplicativos imprime são, na maioria, notas de **fornecedores** (XML que eles emitirem).

### B.2 O que a NT 2026.010 v1.10 exige (resumo 🟢; a NT define o leiaute, o exemplo do gerador só ilustra)

| Item NT | Exigência | Tag do XML |
|---|---|---|
| 4.1 | Novo bloco **"Total do IBS/CBS/IS"**, logo após "Total do ICMS/IPI", com: Valor da CBS, IBS UF, IBS Município, Imposto Seletivo, IBS Monofásico, CBS Monofásica, IBS Monofásico por Retenção, CBS Monofásica por Retenção | `vCBS` (W56), `vIBSUF` (W41), `vIBSMun` (W46), `vIS` (W33), `vIBSMono` (W58), `vCBSMono` (W59), `vIBSMonoReten` (W59a), `vCBSMonoReten` (W59b) |
| 4.2 | Quadro do emitente: **Código do Regime Tributário** (CRT) e campo reservado "Tipo de Regime de Apuração do IBS/CBS" **sem imprimir conteúdo** (sem tag definida) | `CRT` (C21) |
| 4.3 | Itens: **cClassTrib**, base IBS/CBS, alíquota e valor de IBS UF, IBS Município, CBS; base, alíquota e valor do IS | `cClassTrib` (UB14), `vBC` (UB16), `pIBSUF`/`vIBSUF`, `pIBSMun`/`vIBSMun`, `pCBS`/`vCBS`, `vBCIS`, `pIS`, `vIS` |
| 4.3 (regra) | Se houver redução de alíquota (`gRed`) ou compra governamental, mostrar a **alíquota efetiva** (`pAliqEfet`); senão a vigente | `pAliqEfet` (UB28/47/66) |
| 4.4 | Item com `gIBSCBSMono`: usar os campos da monofasia no lugar das alíquotas gerais; **Ad Rem** sem símbolo de `%` | grupo monofásico |
| 4.5 | **Imposto Seletivo**: Ad Valorem (base + %), Ad Rem (unidade tributável, quantidade, alíquota específica); as duas podem coexistir no mesmo item e devem aparecer distintas | `vBCIS`, `pIS`, `uTrib`, `qTrib`, alíquota específica |
| 4.6 | Campos/quadros **facultativos**: só aparecem se existirem no XML; **não inferir nem criar informação** | vários |
| 4.7 | QR Code no DANFE modelo 55: ainda **por vir** em NT futura | `qrCode` (ZX02) |
| 4.8 a 4.13 | **Valores comerciais**: "VLR UNIT"/"VLR TOTAL"/total da nota devem refletir o preço comercial **já incluindo IBS/CBS/IS**; regras **transitórias** admitem divergência de `vUnCom`/`vProd`/`vFrete`/`vSeg`/`vDesc`/`vOutro`; `VALOR TOTAL DA NOTA` = `vNFTot` quando informado | `vUnCom`, `vProd`, `vNFTot` (W60) |
| 4.13 | Emitente **pode** explicar no `infAdFisco` (Z02) que os valores comerciais contemplam os tributos | `infAdFisco` |
| Cronograma | NT 1.10: implantação em produção **01/12/2026** e **"até 01/2027"**; Sérgio informa adiamento para 01/01/2027 | — |

### B.3 Abordagem proposta

1. **Portar o `DanfeRtc` oficial** (revisão de 16/12; substitui a ideia de sobrescrever os métodos grandes do `Danfe` no `DanfeComEan`):
   - Trazer `DanfeRtc.php` e `DanfeRtcPdf.php` do `nfephp-org/sped-da` (registrar o commit de origem no cabeçalho e no `desenvolvimento.md`) para o fork versionado `ApiDPC/packages/sped-doc-aux/src/NFe/`.
   - **Conferir as dependências** antes de qualquer ajuste: todo método e propriedade do `Danfe` pai (e da `Legacy\Pdf`) que o `DanfeRtc` chama precisa existir no **nosso** `Danfe` de 3.379 linhas, com a mesma assinatura. O que faltar é portado junto, sem mudar o comportamento do DANFE clássico.
   - Adaptar ao **PHP 7.2** (sem `fn()`, `??=`, `match()`, propriedade tipada, `?->`), validando com o PHP 7.2 do `xampp-multi`, não com o do PATH.
   - Reaplicar as nossas personalizações: **EAN** sob a descrição (hoje no `DanfeComEan`) e `pAnfavea` tolerante a `<`/`>`. Caminho sugerido: `DanfeComEan` passa a ter uma irmã `DanfeRtcComEan extends DanfeRtc`, ou a lógica de EAN vira trait usado pelas duas.
   - Acrescentar o que a NT **1.10** trouxe e o `DanfeRtc` não tem (itens 4.8 a 4.13: `vNFTot` como total da nota quando informado, preço comercial), conforme a decisão B1.
   - **Qual classe usar:** `renderizaPdf()` escolhe `DanfeRtc` quando o XML tiver grupos IBS/CBS/IS e o `Danfe` clássico quando não tiver. A orientação segue a regra atual (decisão D6).
2. **Compatibilidade para trás:** XML **sem** grupos IBS/CBS (notas antigas/2026 de quem não preenche) deve sair **idêntico ao DANFE de hoje** (sem bloco novo vazio, sem coluna nova vazia) — regra 4.6 (não inventar dado). Definir como a coluna extra de item aparece (largura) sem aumentar demais as páginas (diretriz 3 da NT: A4 e notas com muitos itens; a maior nota do acervo tem 300 itens).
3. **Leitura dos dados direto do XML** (nunca de tabela), tolerante a tag ausente (padrão do projeto: guarda em toda leitura de tag opcional).
4. **Manter** as customizações já feitas (EAN sob a descrição; `pAnfavea` tolerante a `<`/`>`).
5. **Validação visual:** gerar PDFs a partir de XMLs reais de `dpc_dfe_documento` com e sem IBS/CBS (826 de 833 itens do acervo do hub já trazem CST IBS/CBS), com monofasia, com IS, com redução (`gRed`), e comparar com o exemplo do gerador externo e com a NT (**sem** copiar os valores fictícios). Testes de PHPUnit **só no PHP 7.2** (`xampp-multi/php`), não no PATH. Conferir página a página (paginação, Folha x/y).
6. **Rodapé de rastreio:** o DANFE continua sendo representação do XML autorizado; **não** alterar vNF/vProd do XML.

### B.4 Riscos e pontos delicados da frente B

- **Valores comerciais (itens 4.8 a 4.13)** são a parte mais perigosa: a NT pede preço **com** tributos mas o XML ainda **não tem campo** para isso, e proíbe inferir. **Sugestão conservadora:** imprimir os valores do XML (`vUnCom`, `vProd`, `vNF`) e usar `vNFTot` como total quando existir, **sem** recomputar. Confirmar essa leitura com o fiscal antes de implementar (dúvida B1). Comparar como o gerador do exemplo fez (a nota de exemplo mostra "V. TOTAL DA NOTA 1.106,08" com "V. TOTAL PRODUTOS 1.010,84" e desconto 4,40; ver se `vNFTot` veio no XML).
- Quebrar o DANFE que já funciona hoje em produção (zip, e-mail, DDA): exige teste de regressão com notas antigas.
- A biblioteca é antiga (PHP >= 7.0) e o ApiDPC roda **PHP 7.2 em produção**: nada de recurso do PHP 8.
- Datas: NT diz 01/12/2026 / até 01/2027; Sérgio disse "adiado para 01/01/2027". Confirmar a data legal e se a obrigação cai sobre o **DANFE de recebimento** (conveniência) ou só sobre o emitente.

---

## Frente C — Relatório avançado por ITEM

### C.1 Escopo
- No mesmo local dos **Relatórios Avançados** (menu Sefaz > Relatórios Avançados > NF-e, rota `/sefaz/relatorios-avancados/nfe`), o usuário escolhe **ITEM ou NOTA**; mesma dinâmica: filtros, colunas escolhidas pelo usuário, modelos salvos, exportação (Telegram #7783). Sem novo item de menu (a escolha é um seletor na própria tela).

### C.2 Achados
- O Relatório Avançado é a **mesma casca** (`TelaDocumentoFiscal.vue`, 2.342 linhas) com a variante `relatorioAvancado(true, config)` e catálogo de colunas por família; a escolha de colunas é guardada à parte (`NFE_REL`, `CTE_REL`, `NFSE_REL` em `dpc_dfe_usuario_coluna`).
- No ApiDPC, a base é `SefazDocumentoRepository` (abstrata, com `queryBase`, `colunasOrdenaveis`, `montaLinha`, `colunaChave`, filtros por coluna, chaves coladas, totais, exportar, zip XML/PDF, e-mail) e `SefazNfeRepository` é a família NF-e. **O modelo da casca é uma linha por documento** (chave de acesso). Um relatório por item é **uma linha por (nota, item)**.
- `dpc_dfe_nota_item` já traz os dados de produto e os impostos principais (inclusive `cod_class_trib`, `vlr_bc_ibscbs`, `vlr_ibs`, `vlr_cbs`). **Faltam** para um relatório RTC completo: alíquotas e valores separados de IBS UF e Município, IS, CBS por alíquota, monofasia. Se a lista de colunas do Qive exigir isso, será preciso **acrescentar colunas** na tabela e na extração (`DfeNotaItemRepository`) e reprocessar com `dfe:normalizar` (sem custo de SEFAZ e sem a janela de 90 dias, conforme o hub).
- **Modelo do Qive (visto em 16/12/2026 na conta de exemplo, só leitura; nada gerado nem exportado):** o "Relatórios Avançados > NF-e" tem **Detalhamento: Notas / Duplicatas / Itens**, filtros, colunas escolhidas pelo usuário (com ordem), modelos de filtro e de coluna salvos, "Visualizar" e "Exportar". No modo Itens, o seletor de colunas é **uma lista única de 257 opções**: 131 da nota (destinatário, emitente, chave, valores, impostos totais, pagamento, transporte, IBS/CBS/IS totais, eventos vinculados) + **126 com prefixo `[Item]`**. Ou seja, a linha do relatório repete as colunas da nota escolhidas ao lado das do item. É o mesmo desenho da C.3.
- **Cobertura das colunas `[Item]` do Qive pela `dpc_dfe_nota_item` (51 colunas, conferida em tst em 16/12):**
  - **Já existem (42 das 126):** código, descrição, EAN, NCM, CEST, CFOP, unidade, quantidade, valor unitário, valor bruto, desconto, frete, seguro, outras despesas, nº do item, informações adicionais, origem, CST ICMS, base/alíquota/valor ICMS, base/valor ICMS ST, CST/base/alíquota/valor de IPI, PIS e COFINS, código de benefício, quantidade e unidade tributáveis, **CST IBS/CBS, classificação tributária, base IBS/CBS, valor IBS, valor CBS**.
  - **Faltam, e são da Reforma (21):** alíquota e valor do **IBS da UF**, alíquota e valor do **IBS do Município**, alíquota da **CBS**, **Imposto Seletivo** (alíquota, valor, base), crédito presumido IBS/CBS, devolução IBS UF/Município e CBS, diferimento IBS UF/Município e CBS, DFe referenciado e nº do item referenciado, ICMS monofásico (quantidade da base, valor, alíquota ad rem). Exigem **DDL (colunas novas) + ajuste da extração (`DfeNotaItemRepository`) + reprocessar com `dfe:normalizar`**.
  - **Faltam, e não são da Reforma (63):** alíquota do ICMS ST, GTIN tributável, partilha/DIFAL, FCP, FCP ST, ICMS ST retido, ICMS desonerado, ICMS efetivo, MVA, Simples Nacional (grupo e crédito), redução de base, modalidade da BC ST, II, pedido de compra do item, IPI devolvido, preço máximo ao consumidor, lote/validade/fabricação, ISSQN do item, processo judicial, incentivo fiscal. Hoje **não são lidos** do XML para o banco.
- Volume: a doc cita média de ~44 itens por nota e máximo de 300; a tabela de itens é a que mais cresce. **Conferir no banco** (tabela, índices, plano de execução) antes de decidir paginação/limite: há registro de plano mudando com filtro de empresa (memória `reference_dfe_kpi_documento_plano_com_filtro_empresa`: testar **sempre com `nro_empresa`**).

### C.3 Abordagem proposta
1. **ApiDPC:** nova família `SefazNfeItemRepository extends SefazDocumentoRepository` (ou modo ITEM dentro de `SefazNfeRepository`, a decidir no executor pelo custo de mexer na abstração) com `queryBase` sobre `dpc_dfe_nota_item` ⨝ `dpc_dfe_nota` ⨝ `dpc_dfe_empresa` ⨝ `dpc_dfe_emitente`; catálogo de colunas = colunas da nota (nº NF, série, emissão, chave, emitente, CNPJ, empresa, situação) + colunas do item (nº item, código, EAN, descrição, NCM, CFOP, unidade, quantidade, valor unitário, valor do item, descontos/frete, CST/ICMS/IPI/PIS/COFINS, IBS/CBS). **Respeitar** as travas de acesso existentes (empresas e abas do usuário, `empresasPermitidas()`), ordenação por **allowlist**, bindings (nada de concatenar), `trunc(coluna)=to_date(?, 'YYYY-MM-DD')`, resposta `{error, data, count, message?}`. **Período e/ou empresa obrigatórios** e teto de exportação para não varrer milhões de linhas.
2. Rotas em `routes/api.php` dentro de `sefaz/documentos/nfe-item` (ou parâmetro `modo=item` nas rotas atuais), mesmo middleware `['cors','jwt']`.
3. **DPC:** seletor **"Visão: Nota | Item"** no cabeçalho do Relatório Avançado NF-e (só nesta variante). Mudar o modo troca `config.catalogo`, `chaveColunas` (`NFE_ITEM_REL`) e o endpoint, **sem** misturar colunas/modelos salvos de nota com os de item. Modelos salvos de filtro/coluna separados por modo. Ações por documento (baixar XML/PDF, e-mail, manifestar) no modo ITEM: **omitir ou aplicar por chave distinta** (decisão de desenho; ver dúvida C3).
4. **Exportação** (xlsx): número puro nas colunas monetárias (sem `R$`), regra do DPC. Documentar o limite de linhas.
5. **DDL (certa, conferida na revisão de 16/12):** `02_estrutura_telas_dbeaver.sql` cria `DPC_DFE_USUARIO_COLUNA_CK1 check (dsc_tela in ('NFE', 'CTE', 'NFSE', 'NFE_REL', 'CTE_REL', 'NFSE_REL'))`. A chave nova (`NFE_ITEM_REL`) exige recriar essa constraint (drop + add), no mesmo padrão convergente do script, com rollback. **Conferir** também se `dpc_dfe_usuario_modelo` (modelos salvos) tem CK parecida. Entregar o SQL; em produção só o Joabe roda, fora do horário de trabalho.

### C.4 Riscos
- Desempenho e volume (ver C.2).
- A abstração da casca assume "uma linha = um documento": risco de efeitos colaterais nas telas atuais. Teste de regressão nas telas NF-e/CT-e/NFS-e e Relatórios Avançados existentes.
- Escopo de colunas: modelo do Qive já visto (C.2); falta o Joabe decidir se a v1 inclui as colunas novas da Reforma (C1).

---

## Testes e validação (resumo)

- **ApiNFE (A):** **regressão do motor DFe** depois de atualizar a `sped-nfe` (distribuição, manifestação manual e em massa, status), antes de qualquer código novo; XML gerado pela biblioteca sem transmitir, validado por XSD quando houver; regras de validação (elegibilidade, sequência, `tpNF`, campo vazio rejeitado); envio real **só em homologação**, com `TIPO_AMBIENTE=2`, depois de 11/01/2027 para os eventos novos. Conferir `cstat.json` para mensagens.
- **Tela da A:** abrir o formulário de cada evento e conferir que **nenhum campo de entrada vem preenchido** e nenhuma opção vem marcada.
- **ApiDPC (B e C):** PHPUnit no PHP 7.2; `php -l` com o 7.2; DANFE comparado visualmente; endpoint de item testado com Postman/token JWT de tst (`token-apidpc.json`; token ruim dá 500, não 401). Lembrar que a ApiDPC local lê **e escreve** a C5 de produção: o item é só leitura, mas conferir o `.env`/conexão antes (`oracle_tst`).
- **DPC:** conferir o front de ponta a ponta com a API redirecionada, loading em toda requisição, tooltips, modais, breakpoints; subir o dev server com Node 14 no PATH sem `nvm use` global (restaurar o Node depois).
- **Regressão:** DANFE de nota antiga e de nota com IBS/CBS; telas de documentos e relatórios atuais; manifestação atual (não pode ser afetada pela nova permissão/CK).
- **Hub DFe:** atualizar sempre (ver A.5 item 6).

## Entrega, commits e limites

- **Uma branch só** (`feature/dfe-documentos-fiscais`) para as três frentes, um commit lógico por frente.
- **Não** commitar, fazer push ou abrir PR automaticamente (card único: fluxo padrão de `tarefas.md` §2.3). O push e o PR são a pedido do usuário; produção é só do Douglas.
- Itens de trabalho (scripts SQL, testes, planos) ficam em `.claude/.work-items/cards/3486-.../`, nunca dentro de ApiDPC/ApiNFE/DPC.
- DDL em produção: **nunca** executar; entregar o SQL, fora do horário de trabalho e com `rollback`.
- Credenciais do Qive enviadas no Telegram **não** devem ser gravadas em nenhum arquivo; sugerir ao Joabe que considere trocar a senha, já que circulou em chat.

---

## Dúvidas em aberto e o que depende de validação com o Sérgio

### Já decidido pelo Joabe (16/12/2026)
- ✅ **Branch:** uma só, `feature/dfe-documentos-fiscais`, nos três repos.
- ✅ **Automação:** nenhuma **nesta execução**. Eventos RTC manuais pela web; a "fase 2" do Sérgio fica para depois e será pensada como regra **configurável pelo usuário** (CGO, natureza, família...), fora do código (ver A.7).
- ✅ **Pré-preenchimento:** nenhum. Campos de entrada sempre em branco.

### Decisões do Joabe ainda em aberto
- ✅ **D1 — Prazo:** ignorar (Joabe, 16/12). O plano não trata de previsão de entrega ao Sérgio.
- ✅ **D2 — `sped-nfe` sem tag:** o Joabe decide **no final** (a frente A é a última). Até lá, a ordem B → C → A não depende disso. Recomendação mantida: esperar a tag (esperada v5.2.13); a A não pode ser testada na SEFAZ antes de 11/01/2027 mesmo.
- ✅ **D3 — Permissão:** nova **`EVENTO_RTC`**, **uma só** para todos os eventos (exige recriar a `DPC_DFE_USUARIO_PERMISSAO_CK1`, DDL só na base de teste por ora).
- ✅ **D4 — Chave-mestra por empresa:** **flag própria**, separada do `status_manifestar` (coluna nova, DDL só na base de teste por ora). A trava global `dfe_evento_rtc_ativo` fica de qualquer jeito.
- ✅ **D5 — Referência do item na tela:** sem discordância: os dados do item aparecem **como leitura**, fora dos campos de entrada.
- ✅ **D6 — Orientação do DANFE RTC:** **manter a regra atual**. O `Danfe` do fork escolhe a orientação pelo `tpImp` do XML (`Danfe.php:474-480`: `tpImp = 1` → retrato, senão paisagem). Confirmar no executor que o `DanfeRtc` herda essa mesma regra.
- ✅ **Qive da DRL (exemplo):** consultado em 16/12 pelo Chrome do Joabe (login feito por ele), só leitura, para as colunas (C1). Só as conclusões foram registradas (em C.2), sem credenciais nem dados da DRL.
- **Escopo de colunas do modo item (decidir):** só as 42 que já existem, ou também as 21 da Reforma (exige DDL + extração + reprocesso)? Ver C1.
- **Banco:** `dpc_mcp` estava fora do ar em 15 e 16/12; o executor precisa conferir a estrutura real (`dpc_dfe_nota_item`, CKs de permissão e de colunas, índices).

### A validar com o Sérgio (fiscal)
- ✅ **A1 — Quais eventos (resposta do Joabe, 16/12):** a prioridade são **os campos/eventos destacados em verde no PDF da NT 2026.011**. O verde da NT marca o que é **novo ou alterado** nesta versão. Leitura feita por extração do PDF (4.575 retângulos verdes, resumidos por seção; **conferir visualmente na execução**):
  - **Eventos novos (seção inteira em verde), do destinatário:** 211114, 211118, 211122 (único no Ambiente Nacional), 211134, 211144, 211154, 211158, 211170, 211180, 211190.
  - **Eventos existentes com campos/regras alterados (verde parcial), do destinatário:** 211110, 211124, 211128, 211130, 211140, 211150, 110001 (cancelamento), 112110 (só quando o destinatário é o autor, `tpNF=0`), 212110/212120 (sucessão; fora, ver A.2).
  - **Em verde, mas do emitente ou do Fisco, portanto fora:** 112124, 112160, 412150, 412154 (e os alterados 112120, 112130, 112140, 112150).
  - **Efeito prático:** quase todo o rol do destinatário está em verde, então o critério **não reduz muito** o escopo; ele ordena a prioridade (novos e alterados primeiro). Perguntar ao Joabe se "campos em verde" significa o evento inteiro ou só os **campos** novos/alterados dentro de cada evento existente.
- **A2 — Obrigatoriedade e prazos:** quando cada evento passa a ser obrigatório para a DPC e qual o prazo de registro depois da entrada da nota (a NT só trata de disponibilização). Isso define a urgência real.
- ✅ **A3 — Quem emite hoje (resposta do Joabe, 16/12):** **a DPC (nós)**. A Qive **não existe mais** para a DPC; a "Qive" citada no Telegram é a conta de **outro assinante** (DRL), usada só como exemplo. **Some o risco de duplicidade com a Qive**: não há emissão paralela a evitar nem necessidade de decidir por empresa quem emite.
- **A4 — Regras de elegibilidade** (qual nota recebe qual evento) e quem na equipe vai usar e com quais empresas.
- **A5 — Tabela `cCredPres` (Anexo IV)** e se existe uso de crédito presumido (211110/114/118).
- **A6 — Fase 2 (automático): adiada, não descartada** (Joabe, 16/12): primeiro o envio manual; depois se pensa a automação, **configurável pelo usuário** por CGO, natureza, família etc., sem regra no código (ver **A.7**, com a referência da Consinco). Avisar o Sérgio, que pediu o disparo automático (#7762), de que esta entrega é manual e a automação vem depois. Perguntas para a fase 2 (não bloqueiam a execução): quais critérios de regra, quem administra a tela, de onde vêm os valores dos campos (a regra "em branco" só vale para o manual) e quais eventos são seguros para automatizar.
- **A7 — Inconsistência da NT** no 212110 (autor "Destinatário" na lista x `tpAutor=8` no corpo) e a datas da tabela de cronograma (conferir no portal).
- **A8 — Sobreposição com o Painel de Eventos NF-e (PEF) da Consinco (novo, 16/12):** o PDF mostra que o PEF da Consinco 26.01/26.07 já **envia eventos de destinatário** (o 211130 de forma manual nota a nota e, com parâmetro, automática). Confirmar com o Sérgio/Douglas **qual versão do C5 a DPC roda** e se o PEF está habilitado para a DPC. Se estiver, há risco de **duplicidade** no mesmo evento (211130 e eventuais outros): definir **um dono por evento** (DPC ou Consinco) antes de liberar a trava `dfe_evento_rtc_ativo`. Isso **não bloqueia** a execução (a trava nasce `N`), mas muda a decisão A3 se a Consinco já cobrir parte do rol. Em A.1 o "Fora (Consinco)" fala só do emitente; revisar depois da resposta.
- ✅ **B1 — Valores comerciais (resposta do Joabe, 16/12):** **só o que está no XML**. Imprimir `vUnCom`, `vProd`, `vNF` do XML e usar `vNFTot` como total quando existir; **nenhuma composição ou recálculo**.
- ✅ **B2 — Qual DANFE (resposta do Joabe, 16/12):** **também o da ApiNFE**. A frente B passa a ter **dois alvos**: ApiDPC (telas Sefaz/DDA, e-mail, zip) e ApiNFE (ver B.1, "ApiNFE"). A data oficial (01/12/2026, "até 01/2027" ou 01/01/2027) segue sem confirmação formal; o Sérgio falou em 01/01/2027.
- ✅ **C1 — Colunas do relatório por item (visto no Qive de exemplo, 16/12):** o resumo está em **C.2** (257 opções, 126 `[Item]`). Conclusão: a tabela atual cobre 42 colunas de item; para um relatório **RTC completo** faltam 21 (IBS UF/Município, CBS por alíquota, IS, crédito presumido, devolução, diferimento, monofasia, DFe referenciado) e, fora da Reforma, 63 de ICMS/ISSQN/etc. que o banco nunca guardou. **Recomendação (a confirmar pelo Joabe):** versão 1 = colunas da nota (as que o Relatório Avançado já tem) + as 42 de item que já existem; **depois**, ainda dentro do card, as 21 da Reforma (DDL em tst + extração + `dfe:normalizar`); as 63 restantes só se o Sérgio pedir. Nenhuma credencial do Qive foi gravada.
- **C2 — Filtros do modo item** e se precisa de colunas vindas do ERP (CGO, natureza de despesa, produto do cadastro) — isso exigiria cruzar com a Consinco.
- **C3 — Ações por documento no modo ITEM** (XML, PDF, e-mail, manifestar): manter por chave distinta ou omitir.
- **C4 — Limite de linhas/período obrigatório** na exportação por item.

## Próximo passo

`/executar-tarefa`, em `feature/dfe-documentos-fiscais` atualizada com a `master` (ver Branch). Ordem: **B → C → A**, cada frente em commit lógico próprio dentro da mesma branch.

O que cada frente precisa para começar:
- **B (DANFE): EXECUTADA em 16/12/2026 (sem commit; ver `desenvolvimento.md`), aguardando revisão do Joabe e os pontos abertos listados lá.** B1 (valores comerciais) só trava o item da NT 1.10; D6 tem padrão (seguir o `tpImp` do XML, como hoje).
- **C (relatório por item):** C1 resolvido (colunas vistas no Qive de exemplo, ver C.2). Só falta decidir se a v1 inclui as colunas novas da Reforma (ver C1); sem essa decisão dá para começar pelas 42 colunas que já existem.
- **A (eventos):** precisa de A1 (quais eventos) e de D2 (tag da `sped-nfe`, decidida no final). D3 e D4 já estão respondidas. Começa pelo passo 0 (atualizar a biblioteca e a regressão do motor). **Nenhum evento real** é enviado sem autorização explícita.
