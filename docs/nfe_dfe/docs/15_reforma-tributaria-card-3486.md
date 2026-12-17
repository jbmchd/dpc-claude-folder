# Reforma Tributária (card #3486) — eventos do destinatário, DANFE RTC e relatório por item

> **Criado em 16/12/2026.** É a central, dentro do hub, do que o card #3486 entregou: três frentes na mesma tarefa e na mesma branch, `feature/dfe-documentos-fiscais`, nos três repositórios (ApiNFE, ApiDPC, DPC).
>
> **Estado em 17/12/2026:** tudo **commitado** na branch (hashes abaixo); **DDL (`ddl-a/` e `ddl-c/`) aplicada e validada no `oracle_tst` e na PRODUÇÃO (`dpcdb1`) em 17/12/2026** (produção às 14:26; beta: não conferida); **nada transmitido à SEFAZ**; PRs abertos **e já mergeados** em 17/12/2026, 18:09 UTC (links em §7); regressão das telas antigas: §9. Todo teste foi na base de teste (`oracle_tst`) e, onde houve rede, sem enviar evento. O que o teste de navegador com a DDL confirmou e o que segue sem teste: §3.8.
>
> **Como ler as marcas.** São as de sempre do hub (ver [02_conhecimento-sefaz.md](02_conhecimento-sefaz.md)): 🟢 normativo (**só com a NT e o item**; base de provedor não substitui a NT) · 🔵 medido (com data) · 🟡 hipótese · 🔴 derrubado. Nome de arquivo, classe, rota, coluna e parâmetro foram **conferidos no código e na DDL em 16/12/2026** e não levam marca. Domínio fiscal **não** usa Context7.
>
> **Fontes no card** (`.claude/.work-items/cards/3486-dpc-novos-eventos-nf-e-reforma-tributaria/`): [desenvolvimento.md](../../../.work-items/cards/3486-dpc-novos-eventos-nf-e-reforma-tributaria/desenvolvimento.md) (o que foi feito, frente a frente, com os testes), [planejamento](16_planejamento-card-3486.md) (decisões, NTs, riscos, A.7; **versionado**, cópia de 17/12/2026), [`scripts/ddl/card-3486/`](../scripts/ddl/card-3486/) (`ddl-a/` e `ddl-c/`, versionados) e `attachments/` (as NTs em PDF, não versionadas). Este documento resume e aponta; o detalhe fica lá.

---

## 1. Visão geral

```mermaid
flowchart LR
    subgraph NT["Notas Técnicas (dez/2026)"]
        N11["NT 2026.011 v1.00<br/>eventos RTC"]
        N10["NT 2026.010 v1.10<br/>DANFE RTC"]
    end
    subgraph A["Frente A — eventos do destinatário (manuais)"]
        A1["ApiNFE<br/>catálogo · validação · trilha · envio"]
        A2["ApiDPC<br/>permissão + metadados"]
        A3["DPC<br/>botão, modal, histórico"]
    end
    subgraph B["Frente B — DANFE RTC"]
        B1["ApiDPC + ApiNFE<br/>espelho do sped-da oficial<br/>em app/Support/SpedDa"]
    end
    subgraph C["Frente C — relatório por item"]
        C1["ApiDPC<br/>nfe-item"]
        C2["DPC<br/>seletor Nota | Item"]
    end
    N11 --> A1
    N10 --> B1
    A1 --- A2 --- A3
    C1 --- C2
```

| Frente | O que é | NT e datas | Repositórios e commits | Depende de DDL? |
|---|---|---|---|---|
| **A** | Eventos RTC **do destinatário** da NF-e, mandados **a mão**, pela tela Sefaz > Documentos > NF-e | NT 2026.011 v1.00. 🟢 Homologação **11/01/2027** e produção **18/01/2027** (211122, 211134); homologação **08/03/2027** e produção **05/04/2027** (os demais novos) — "Histórico de Alterações / Cronograma", p. 4 (a tabela sai embaralhada na extração do PDF: conferir a coluna de cada data na página) | ApiNFE `a5701c3` · ApiDPC `1cad747d` · DPC `04c591083` | **Sim** — 3 scripts em `ddl-a/` |
| **B** | DANFE com os impostos da Reforma (IBS, CBS, IS) | NT 2026.010 v1.10. 🟢 Implantação em produção **01/12/2026** e **"até 01/2027"** — "Histórico de Alterações / Cronograma", p. 3. 🟡 O Sérgio falou em 01/01/2027 (Telegram, não normativo) | ApiDPC `90bb3d7e` · ApiNFE `5bd106f` e `65d90b5` | Não |
| **C** | Visão **Item** no Relatório Avançado de NF-e (uma linha por item) | Sem NT | ApiDPC `8dbcecdd` · DPC `fcda60244` | **Sim** — 2 CHECK, em `ddl-c/` (só para salvar colunas e modelos) |

**Ordem de execução:** B → C → A (a B tem a data mais próxima; a A é a maior e o envio real só vem depois da homologação da SEFAZ). Em uma branch só, a entrega em produção é única: por isso a frente A foi construída **inteira atrás de uma trava desligada** (`dfe_evento_rtc_ativo = N`), para o DANFE poder subir antes de a SEFAZ aceitar os eventos.

**Eventos do emitente e do Fisco não são do DPC** (continuam na Consinco, Painel de Eventos): a NT 2026.011 os lista (112xxx, 412xxx), mas esta entrega só cobre o destinatário.

---

## 2. Decisões do Joabe (16/12/2026)

| Id | Decisão | Efeito |
|---|---|---|
| — | Três assuntos, **uma branch** `feature/dfe-documentos-fiscais` com o mesmo nome nos três repositórios | convenção do hub ([readme.md](readme.md#onde-o-código-vive)) |
| — | **Código e testes na base de teste** e, na SEFAZ, em homologação; **a DDL já está também em produção** (envio desligado: `dfe_evento_rtc_ativo = N`) | scripts de DDL **aplicados e validados no `oracle_tst` e na produção** em 17/12/2026 e versionados em `scripts/ddl/card-3486/` (§6) |
| — | **Eventos manuais**, sem automação: nenhum comando agendado, nenhum disparo depois da entrada no ERP | ver [06_operacao-comandos.md](06_operacao-comandos.md); a fase 2 está em §3.9 |
| — | **Campos em branco**: todo campo que o usuário preenche nasce vazio; nada vem da nota, do item ou de evento anterior | o catálogo não tem valor padrão (um teste garante); o item aparece só como **leitura** |
| D1 | Prazo de entrega: ignorado | — |
| D2 | `sped-nfe` sem tag com os eventos: decidir no final. Fixada em **commit do `master`** | ver §3.7 — **trocar pela tag antes do PR** |
| D3 | Permissão **única** `EVENTO_RTC` para todos os eventos | exige recriar a CHECK da permissão (DDL) |
| D4 | **Flag própria por empresa** (`status_evento_rtc`), separada do `status_manifestar` | coluna nova (DDL) |
| D5 | Dados do item como **leitura**, fora dos campos | — |
| D6 | DANFE RTC: **manter a regra de orientação atual** | `tpImp = 1` retrato, qualquer outro valor paisagem (o oficial usa o inverso) |
| B1 | Imprimir **só o que está no XML**; `vNFTot` como total da nota quando existe; nenhuma composição ou recálculo | NT 2026.010, item 4.6 |
| B2 | DANFE RTC **nos dois alvos**: ApiDPC e ApiNFE | — |
| C1–C4 | Padrões da visão Item, **"a confirmar"** com o fiscal (§5) | — |
| A1 | Regra adotada na execução (a confirmar): **só se habilita evento com XSD na biblioteca e XML coerente com a NT** | 7 eventos + o cancelamento (§3.3) |

---

## 3. Frente A — eventos RTC do destinatário (NT 2026.011)

O que a NT afirma, evento a evento, com item e página: [02_conhecimento-sefaz.md §8](02_conhecimento-sefaz.md). Aqui, o que **nós** fizemos.

### 3.1 O fluxo de um envio

```mermaid
flowchart TD
    T["DPC — botão 'Eventos RTC'<br/>1 nota selecionada · só com a permissão"] --> M["Modal: Enviar evento | Histórico<br/>campos vazios · confirmação reforçada<br/>(digitar o código do evento)"]
    M -->|"POST dfe/evento-rtc/enviar<br/>direto na ApiNFE"| C["DfeEventoRtcController::processa"]
    C --> G1{"trava global<br/>dfe_evento_rtc_ativo = S ?"}
    G1 -- "não" --> R["recusa com mensagem<br/>NADA vai à SEFAZ"]
    G1 -- "sim" --> G2{"ambiente coerente?<br/>oracle_tst ↔ TIPO_AMBIENTE=2<br/>oracle ↔ 1"}
    G2 -- "não" --> R
    G2 -- "sim" --> G3{"permissão EVENTO_RTC<br/>do usuário?"}
    G3 -- "não" --> R
    G3 -- "sim" --> V["validação: nota existe, modelo 55, autorizada,<br/>empresa é a DESTINATÁRIA e status_evento_rtc = S,<br/>tpNF/finalidade, vigência, itens, valores,<br/>sequência, duplicidade, único ativo"]
    V -- "recusa" --> R
    V --> K["monta o cliente com o certificado ativo da empresa<br/>(sem certificado: nada é reservado)"]
    K --> P["trilha: grava a linha P<br/>(a UK reserva a sequência)"]
    P --> S["DfeEventoRtcSefazRepository<br/>método da sped-nfe do catálogo · tpAutor=2<br/>um evento por requisição, sem lote"]
    S --> X["SoapCurlEventoRtc: valida o detEvento no XSD<br/>do evento (e211130_v1.00.xsd etc.) — inválido não sai"]
    X --> SEF[("SEFAZ<br/>SVRS (cOrgao 92) · AN (91) só p/ 211122")]
    SEF --> F["finaliza a trilha: E (135/136)<br/>F (recusa ou sem retorno)<br/>cancelamento aceito: o original vira C"]
```

A ordem é a do `DfeEventoRtcController`. O `GET dfe/evento-rtc/nota/{chave}` (dados da tela) **não exige** a trava global: só leitura, mas respeita a permissão e as empresas do usuário; devolve `envio_liberado`/`envio_bloqueio` para o modal avisar por que o Enviar está desabilitado.

**Estados da trilha** (`status_envio`):

```mermaid
stateDiagram-v2
    [*] --> P: reserva (antes de falar com a SEFAZ)
    P --> E: aceito (cStat 135 ou 136, com protocolo)
    P --> F: recusado ou sem retorno
    F --> P: reenvio reaproveita a MESMA linha
    E --> C: 110001 aceito para este evento
```

`P` que sobrar (queda no meio) **bloqueia novo envio** daquele tipo até alguém conferir no histórico: a SEFAZ pode ter registrado mesmo sem retorno. A UK `(chave_nf, cod_tipo_evento, nro_seq_evento)` barra o clique duplo e as duas abas.

### 3.2 Onde está no código

| Camada | Arquivo | O que faz |
|---|---|---|
| ApiNFE | `app/Support/EventoRtc/CatalogoEventosRtc.php` | catálogo **em dados** dos 16 eventos: campos, tipos, limites, modo, cancelável, órgão, `tpNF`/finalidade aceitas, vigência por ambiente, XSD, motivo da indisponibilidade. Habilitar um evento = ajustar uma entrada |
| ApiNFE | `app/Support/EventoRtc/ValidaDetEventoRtc.php` e `SoapCurlEventoRtc.php` | a `sped-nfe` só valida o envelope (`detEvento` é `xs:any`, `processContents="skip"`); estas classes validam a **parte específica** no `e<tpEvento>_v1.00.xsd` (pasta `PL_010i` da biblioteca) **antes** do transporte |
| ApiNFE | `app/Repositories/DfeEventoRtcSefazRepository.php` | monta, assina e envia pelo `Tools`; `tpAutor=2` explícito; 110001 sem `tpAutor` (o XSD não tem) e com órgão AN quando o cancelado é o 211122. **Não toca** no `DfeSefazRepository` (motor) |
| ApiNFE | `app/Repositories/DfeEventoRtcRepository.php` | travas, validação (`valida`, `validaCancelamento`), sequência, trilha (`reserva`/`finaliza`), histórico, dados da tela. Tolerante à DDL pendente: tabela ou coluna ausente vira **recusa clara**, nunca erro 500 |
| ApiNFE | `app/Http/Controllers/DfeEventoRtcController.php` e `routes/web.php` | `GET dfe/evento-rtc/nota/{chave}`, `POST dfe/evento-rtc/enviar`, `POST dfe/evento-rtc/cancelar` (grupo `dfe`; chave de 44 dígitos validada no controller, Lumen não tem `->where()`; resposta com `mensagem`) |
| ApiNFE | `tests/Unit/EventoRtc{Catalogo,Validacao,SefazOffline,Controller}Test.php`, `tests/Support/EventoRtcFalsos.php`, `cert-teste.cnf` | testes (certificado descartável com CNPJ de mentira, gerado em memória; SOAP falso) |
| ApiDPC | `SefazParamUsuarioPermissaoRepository::PERMISSOES_VALIDAS` | += `EVENTO_RTC` (aparece sozinha em Sefaz > Parâmetros) |
| ApiDPC | `SefazDocumentoRepository` (`podeEventosRtc()`, `eventosRtcAtivo()`) e `SefazNfeRepository::metadadosListagem()` | metadados `pode_eventos_rtc` e `eventos_rtc_ativo` na listagem de NF-e (além do `pode_manifestar`, inalterado). Só dizem se o botão aparece e se avisa "desligado"; **quem recusa de verdade é a ApiNFE** |
| DPC | `sefaz/documentos/nfe/components/Main.vue` | botão **Eventos RTC** (só com `pode_eventos_rtc === true`; habilitado com exatamente **uma** nota selecionada) |
| DPC | `.../modal/ModalEventoRtc.vue`, `ModalConfirmarEventoRtc.vue`, `HistoricoEventosRtc.vue` | modal (abas Enviar evento e Histórico), confirmação reforçada, histórico e cancelamento. Chamam a ApiNFE direto (`ENDERECO_APINFE + api.env.DFE + "/evento-rtc/..."`) |
| DPC | `.../modal/ModalDetalheNota.vue` e `painel-usuario/PainelUsuario.vue` | bloco "Eventos RTC enviados pela DPC" (aba de eventos, só com a permissão); rótulo da permissão `EVENTO_RTC` |

Divergência deliberada do planejamento: o botão **aparece com a permissão** e o modal avisa "envio desligado" quando a trava está em `N` (o plano dizia que o botão sumia). Permite ver o motivo e testar a tela; para esconder, é trocar uma condição em `Main.vue`.

### 3.3 Catálogo: 16 eventos, 7 habilitados mais o cancelamento

Fonte normativa de cada linha: [02_conhecimento-sefaz.md §8](02_conhecimento-sefaz.md). A coluna "situação" é **nossa regra** (A1): só se habilita evento que tenha XSD da parte específica na biblioteca **e** cujo XML ela monte conforme a NT.

| Código | Evento | Modo | Cancelável | Órgão | Situação |
|---|---|---|---|---|---|
| 211122 | Crédito de CBS — bens recebidos em devolução de vendas anteriores a jan/2027 | **único ativo** | sim | **AN** | **habilitado** · só `tpNF=1` · vigência 11/01/2027 (homologação) e 18/01/2027 (produção) |
| 211124 | Perecimento, perda, roubo ou furto — transporte do adquirente | incremental | sim | SVRS | **habilitado** · só `tpNF=1` |
| 211128 | Aceite de débito (nota de crédito) | substitutivo | não | SVRS | **habilitado** · só finalidade 5; o tipo 01/04 a SEFAZ confere |
| 211130 | Imobilização de item | incremental | sim | SVRS | **habilitado** · ver pendência A8 (Consinco) |
| 211134 | Aceite de crédito (nota de débito) | substitutivo | não | SVRS | **habilitado** · só finalidade 6 · vigência 11/01/2027 / 18/01/2027 |
| 211140 | Apropriação de crédito de combustível | incremental | não | SVRS | **habilitado** · IBS > 0 antes de 2029 recusado (rejeição 1357) |
| 211150 | Crédito de bens e serviços que dependem de atividade do adquirente | incremental | não | SVRS | **habilitado** |
| 110001 | Cancelamento de evento | — | — | SVRS (AN se o cancelado é o 211122) | **habilitado** para 211122, 211124 e 211130 (os cancelamentos que a NT admite **e** que estão habilitados) |
| 211110 | Apropriação de crédito presumido | incremental | não | SVRS | **indisponível** — depende da tabela `cCredPres` (Anexo IV) e da declaração `xDecPag`, que a biblioteca **não envia** (trecho comentado). Pendente da resposta do fiscal (A5) |
| 211114 | Estorno de crédito presumido (via nota) | incremental | não | SVRS | **indisponível** — a biblioteca não traz o XSD |
| 211118 | Estorno de crédito presumido (via evento) | incremental | não | SVRS | **indisponível** — sem XSD **e** a biblioteca não monta o `idEvento` (referência ao 211110 a estornar) |
| 211144 | Estorno de crédito de combustível | incremental | não | SVRS | **indisponível** — sem XSD e sem `idEvento` (referência ao 211140) |
| 211154 | Estorno de crédito (apropriado por solicitação) | incremental | não | SVRS | **indisponível** — sem XSD e sem `idEvento` (referência ao 211150) |
| 211158 | Estorno de crédito (apropriado automaticamente) | incremental | sim | SVRS | **indisponível** — sem XSD |
| 211170 | IBS sobre entrada de bem em área incentivada | incremental | sim | SVRS | **indisponível** — sem XSD (a NT só libera em produção a partir de 2029) |
| 211180 | Percentuais de participação em consórcio | substitutivo | não | SVRS | **indisponível** — sem XSD, e a biblioteca não traz o `cUFEnteGov` da NT. Improvável para a DPC |
| 211190 | Estorno de crédito (genérico) | incremental | sim | SVRS | **indisponível** — sem XSD, e a biblioteca não monta o `gCredito` (valores, `cMotivo`, `xMotivo`) |

Contagem: **16 no catálogo, 7 habilitados** (211122, 211124, 211128, 211130, 211134, 211140, 211150) **+ o 110001**; **9 indisponíveis**. Evento indisponível **fica no catálogo com o motivo**, aparece desabilitado na tela e é recusado também no servidor. Habilitar depois = ajustar uma entrada e atualizar a biblioteca. Quem ficou de fora de propósito: 212110 (sucessão empresarial) e 112110 (do fornecedor, só em produção a partir de 2028) — fora do escopo do destinatário.

O "(indisponível)" do select do modal significa **não elegível para aquela nota** (inclui `tpNF`, finalidade e vigência além do catálogo), por isso a tela pode mostrar mais indisponíveis do que os 9 acima.

### 3.4 Travas (todas recusam **sem tocar na SEFAZ**)

| # | Trava | Onde |
|---|---|---|
| 1 | **Global** `dfe_evento_rtc_ativo` em `DPC_PARAMETRO`: só o valor `S` liga; ausente, vazio ou qualquer outro = desligada. **Nasce `N`**. Vale para envio **e** cancelamento | `DfeEventoRtcRepository::travaAtiva()` |
| 2 | **Ambiente coerente com a base:** `oracle_tst` exige `TIPO_AMBIENTE=2` (homologação); `oracle` (produção) exige `1`. ⚠️ O `.env` local da ApiNFE tem `TIPO_AMBIENTE=1` apontando para a base de teste: esse par é **recusado mesmo com a trava ligada**. Para testar de verdade em homologação é preciso `TIPO_AMBIENTE=2` na ApiNFE de teste | `ambienteCoerente()` |
| 3 | **Permissão** `EVENTO_RTC` do usuário (separada da `MANIFESTAR`) e **flag da empresa** `status_evento_rtc = 'S'` (separada do `status_manifestar`) | `usuarioPodeEventoRtc()`, `validaNotaEEmpresa()` |
| 4 | **Validação do evento** (nota existe, modelo 55, autorizada, empresa do usuário é a **destinatária**, `tpNF`/finalidade, vigência por ambiente, item existente e sem repetição, valor ≤ item com tolerância de 0,01 só para dinheiro, campo vazio rejeitado, sequência, duplicidade, único ativo, limite de 99 sequências) | `valida()`, `validaCancelamento()` |
| 5 | **Reserva** da linha `P` na trilha antes de falar com a SEFAZ | `reserva()` |
| 6 | **XSD** da parte específica antes do transporte: valor fora do XSD **não chega** ao transporte | `SoapCurlEventoRtc` |

**Vigência por ambiente.** O catálogo só tem data para os dois eventos do primeiro grupo da NT (211122 e 211134: 11/01/2027 e 18/01/2027); os do segundo grupo (08/03/2027 e 05/04/2027) estão todos indisponíveis. Os eventos **já existentes** (211124, 211128, 211130, 211140, 211150) ficaram **sem data**: a data em que passaram a existir veio da NT 2025.002, **não lida**. 🟡

### 3.5 Banco (DDL aplicada e validada no `oracle_tst` e na produção em 17/12/2026)

Scripts em `ddl-a/` do card (CRLF, statements avulsos para o DBeaver, cabeçalho com estado antes/depois). **Em produção só fora do horário de trabalho.**

| Script | O que faz |
|---|---|
| `01_tabela_evento_rtc_dbeaver.sql` | cria `poseidon.dpc_dfe_evento_rtc` — a **trilha** (uma linha por tentativa): PK identity `cod_dfe_evento_rtc`, UK `(chave_nf, cod_tipo_evento, nro_seq_evento)`, FKs para `dpc_dfe_nota` e `dpc_dfe_empresa` e auto-referência `cod_dfe_evento_rtc_ref` (no 110001, aponta o evento cancelado), CHECK `status_envio in ('P','E','F','C')`, 3 índices, comentários. Guarda quem mandou, o conteúdo digitado (`dsc_payload`, JSON), o XML enviado e o retorno, `cod_status_retorno`/`dsc_status_retorno`, `nro_protocolo`, `qtd_tentativa`, `dta_envio` e `dta_registro_evento` |
| `02_permissao_e_flag_evento_rtc_dbeaver.sql` | recria `DPC_DFE_USUARIO_PERMISSAO_CK1` aceitando `EVENTO_RTC` (cria `_N`, derruba a antiga e renomeia: a tabela nunca fica sem CHECK) e acrescenta `dpc_dfe_empresa.status_evento_rtc` (`VARCHAR2(1)`, `'N'`/`'S'`, default `'N'`, NOT NULL) com `DPC_DFE_EMPRESA_CK5` |
| `03_parametros_evento_rtc_dbeaver.sql` | `dfe_evento_rtc_ativo` = `N` em `dpc_parametro` (idempotente). **Não liga nada**: os `UPDATE` para ligar ficam **comentados** |
| `04_validacao_evento_rtc_dbeaver.sql` | só `SELECT`; o esperado antes e depois está no cabeçalho |
| `rollback/01_99 … 03_99` | desfazem; o `DROP` da tabela e o `DROP COLUMN` ficam comentados de propósito (perdem auditoria e configuração) |

**O que depende da DDL:** gravar na trilha, histórico, flag por empresa, permissão `EVENTO_RTC` (conceder dá `ORA-02290` até a CHECK ser trocada) e o parâmetro da trava. **Sem a DDL o sistema recusa com mensagem clara ("DDL pendente") e nada quebra.** 🔵 **Aplicada em 17/12/2026 no `oracle_tst`** (instância `homolog`, estado inicial conferido contra o "antes" dos cabeçalhos, 01 a 03 e `ddl-c/01` sem erro; `ddl-a/04` e `ddl-c/01_01` rodados depois): tabela com PK, UK, 3 FKs, CK e 5 índices `VALID`; `DPC_DFE_USUARIO_PERMISSAO_CK1` com `MANIFESTAR` e `EVENTO_RTC`; `status_evento_rtc` (default `N`, NOT NULL) com `DPC_DFE_EMPRESA_CK5`, as 20 empresas em `N`; `dfe_evento_rtc_ativo = N`; as CK de `dpc_dfe_usuario_coluna` e `dpc_dfe_usuario_modelo` com `NFE_ITEM_REL` e `NFE_ITEM`. 🔵 **Produção (`dpcdb1`, schema `POSEIDON`): aplicada em 17/12/2026 às 14:26**, por pedido explícito do Joabe e em horário de trabalho (a regra do horário foi avisada antes e assumida por ele). Antes: conferência só de leitura (trilha, coluna e parâmetro ausentes, nomes sem colisão, CKs antigas `MANIFESTAR` / seis telas / `NFE,CTE,NFSE`). Aplicados `ddl-a/01` a `03` e `ddl-c/01` sem erro; `ddl-a/04` e `ddl-c/01_01` depois: mesmo resultado do teste (trilha com PK, UK, 3 FKs, CK e 5 índices `VALID`; 20 empresas em `N`; `dfe_evento_rtc_ativo = N`; CKs com `EVENTO_RTC`, `NFE_ITEM_REL` e `NFE_ITEM`; dados antigos intactos). Objetos inválidos: 10 em `POSEIDON` e 208 no total, **iguais à linha de base**; as views `DPCV_KPI_NFE_REGREDIU_CONF_DET` e `DPCV_KPI_NFE_REGREDIU_CONF` (dependem de `dpc_dfe_empresa`) foram recompiladas pelo Oracle sozinhas às 14:26:57 e o DBA confirmou que nada ficou inválido. **Beta: não conferida** (não se verificou se usa outra base). Detalhe da pendência de incorporação aos instaladores convergentes: §6.

### 3.6 Eventos RTC e o motor DFe

- **Manuais.** Nenhum comando agendado, nenhuma fila, nenhum disparo. Ao contrário da manifestação (`dfe:manifestar --auto`), nada é enviado sozinho; o ponto de entrada é só o endpoint da tela. Ver [06_operacao-comandos.md](06_operacao-comandos.md).
- **Um evento por requisição.** 🟢 NT 2026.011, item 2.2 (p. 8): a NT orienta **não compor lote** para estes eventos (e prevê eliminar o lote no futuro). A manifestação, ao contrário, envia em lote de até 20.
- **Flag e permissão próprias**, separadas das da manifestação: ligar `status_manifestar` ou dar `MANIFESTAR` **não** liga o evento RTC.
- **O evento volta pela distribuição.** O evento em si entra depois em `dpc_dfe_evento`; `dpc_dfe_evento_rtc` é a trilha da **nossa tentativa**. A sequência (`nSeqEvento`) considera as duas fontes, então um evento mandado por **outro sistema** (a Consinco) e já distribuído não é duplicado. 🟡 Quando o evento volta ao destinatário pela distribuição, e quanto tempo leva, **não foi medido** (nenhum evento real foi enviado).

### 3.7 Dependência da `sped-nfe`: `dev-master` fixado em commit ⚠️

> **ANTES DO PR: trocar o commit fixado pela tag.** `ApiNFE/composer.json` exige `"nfephp-org/sped-nfe": "dev-master#6996df84865210049e6d36a23861d71c1d329b33 as 5.2.12"` (commit de 15/12/2026 do `master`, que traz os métodos dos eventos RTC). A última tag (v5.2.12, de 12/12/2026) **ainda não serve**: o mapa de eventos do `Tools` dela cobre só **5 dos 7** eventos habilitados, e o `TraitEventsRTC` é a versão anterior à reescrita (conferido em 17/12/2026 no GitHub; o `composer.lock` estava em v5.2.6). Isso é a decisão **D2** do Joabe, **só para desenvolvimento e teste na base de teste**. Quando existir tag com os eventos: trocar para `^5.x` e rodar `composer update nfephp-org/sped-nfe` (**Composer 2.x**, PHP 8.2). Se a tag ainda não existir, o PR **não deve subir com `dev-master` para a produção** — decidir com o Joabe.
>
> 🔵 **Checagem de 17/12/2026 (GitHub `nfephp-org/sped-nfe`).** Entre a tag `v5.2.12` e o commit `6996df84` há **5 commits**, todos de 14 e 15/12/2026 do próprio autor ("eventos RTC ajustes e inclusão de novos", "ajustes, remoção e testes estáticos", correção de Deprecated do PHP 8.4, "ajustes referentes aos eventos" e o merge do PR #1419); o `TraitEventsRTC` foi reescrito (+927/−328) e o `Tools` passou a mapear os 7 eventos. O `6996df84` era o **HEAD do `master`** e não havia tag posterior à `v5.2.12`. **Decisão: o commit `6996df84` segue fixado até sair uma tag nova** com os eventos RTC; **repetir esta checagem antes do PR** (`git ls-remote --tags https://github.com/nfephp-org/sped-nfe`). Se ainda não houver tag, o PR sobe com o commit fixado e a descrição avisa.

**Por que isto é risco do motor, e não só da frente A:** é a **mesma biblioteca** que roda o **motor DFe de produção** (distribuição e manifestação, via `SpedNFeRepository`, o único ponto do `app/` que usa `NFePHP\NFe\Tools`).

**Regressão feita: só ESTÁTICA, offline, SOAP falso, nada enviado** (16/12/2026, 🔵 conforme o card):
- assinaturas dos métodos públicos de `Tools` **idênticas**; 2 métodos removidos pela biblioteca (`sefazDestinoConsumoPessoal` e `sefazFornecimentoNaoRealizado`) **não são usados** em `app/`, `routes/` nem `tests/`; 14 acrescentados;
- XML gerado por `sefazDistDFe` (`ultNSU` e `consChNFe`), `sefazConsultaChave`, `sefazStatus` e `sefazManifestaLote` (2 eventos) **idêntico** ao da v5.2.6; `sefazManifesta` difere **só** no `idLote` (timestamp);
- `DfeSefazRepository` e `SpedNFeRepository` **não foram tocados**; o motor usa os schemas `PL_009_V4`, inalterados;
- diff do `composer.lock`: só `sped-nfe` mudou (v5.2.6 → `dev-master` `6996df8`); PHP exigido segue `>=7.4`.

🟡 **Não verificável offline** (proibição expressa): o comportamento real da SEFAZ com a biblioteca nova — `cStat 656`, cota, respostas de distribuição e de manifestação. A regressão **por rede** do motor com a biblioteca nova **nunca foi feita**. Antes de levar a branch inteira para produção, vale conferir o motor numa execução acompanhada.

Outros pontos da biblioteca que o código contorna (reavaliar a **cada** atualização): vários métodos assumem `tpAutor=1`; `sefazCancelaEvento` usa `SVRS` fixo (o 211122 cancela no AN); os nomes dos métodos têm erros de grafia da própria biblioteca ("Estono").

### 3.8 Testes (e o que **não** foi testado)

🔵 **Feito em 16/12/2026** (base de teste; **nada** enviado à SEFAZ):
- `php -l` (PHP 8.2 na ApiNFE; PHP 7.2.33 do xampp-multi na ApiDPC) em tudo o que mudou;
- ApiNFE `phpunit tests/Unit` (PHPUnit 10.5): **85 testes, 751 asserções, OK** (os 24 antigos seguem verdes; `tests/ExampleTest.php` falha por 405 em `GET /`, **preexistente**). *Não rerodado ao documentar.*
- Catálogo: 16 eventos, 7 habilitados, nenhum campo com valor padrão. XML offline com a biblioteca real e SOAP falso: os 7 eventos e 2 cancelamentos **gerados, assinados e válidos no XSD**; `tpAutor=2`; 211122 → AN (`cOrgao` 91), demais → SVRS (92).
- Controller: trava `N` recusa envio e cancelamento sem montar cliente nem tocar a trilha; ambiente incoerente recusa mesmo com a trava ligada; sem permissão recusa; reserva duplicada recusa sem enviar; envio aceito e recusado fecham a trilha; cancelamento marca o original.
- HTTP real (Apache local da ApiNFE, `oracle_tst`): `enviar` e `cancelar` → "Envio de eventos RTC desligado… Nada é enviado à SEFAZ"; `nota/{chave}` → "Sem permissão para eventos RTC"; chave inválida recusada.
- Leitura real em `oracle_tst` (`dadosDaNota`): nota destinada à DPC, autorizada, com itens → itens, catálogo, elegibilidade; `trilha_ok=false` e `valida()` recusa por "DDL pendente" (esperado).
- ApiDPC: a listagem de NF-e devolve `pode_manifestar: true` (inalterado), `pode_eventos_rtc: false` e `eventos_rtc_ativo: false` (usuário de teste sem a permissão, trava desligada). PHPUnit do ApiDPC: 334 testes, 1 falha em `DdaConfigCertificadoBbTest::testSicoobNaoMudouEIgnoraOA1` (DDA, **fora do escopo**; depende de variável de certificado do ambiente).
- DPC (Node 14 só no PATH do processo, sem `nvm use`): "Compiled successfully". Navegador: botão desabilitado com 0 e com 2+ notas e habilitado com 1; modal com o select **sem evento escolhido** e campos vazios; validação no cliente (campo vazio, item inexistente, valor acima do item); confirmação reforçada (botão desabilitado até digitar o código); envio real contra a ApiNFE recusado pela trava. **Simulados** no teste de navegador: `pode_eventos_rtc=true` (a permissão não pôde ser gravada sem a DDL) e a resposta do `GET nota`.

🔵 **Teste de navegador com a DDL aplicada (17/12/2026, `oracle_tst`; nada enviado à SEFAZ):** front local (porta 8086) com a ApiDPC local forçada para `oracle_tst` (porta 8190) e a ApiNFE local na 8011. **Confirmado:** (1) o painel de permissões (Sefaz > Parâmetros) lista "Enviar eventos RTC do destinatário…"; conceder ao JOABE pela tela gravou `EVENTO_RTC` (prova a CHECK nova do `ddl-a/02`); (2) com a permissão real e `status_evento_rtc = 'S'` na empresa 8, o botão **Eventos RTC** aparece na listagem de NF-e e o modal abre com "Envio desligado… Nada é enviado à SEFAZ", os 7 eventos habilitados selecionáveis e os 9 indisponíveis desabilitados; (3) uma linha **fictícia** de trilha (inserida à mão: passou por identity, FKs e CK) aparece na aba **Histórico** como ACEITO, e o botão **Cancelar** vem **desabilitado** com o tooltip "Envio desligado" enquanto a trava é `N`; (4) na visão **Item** do Relatório Avançado, salvar um modelo de colunas gravou `dsc_tela = NFE_ITEM` e salvar a seleção de colunas gravou `NFE_ITEM_REL` (antes: `ORA-02290`). Tudo o que foi criado para o teste foi **removido** em seguida; a base ficou como pós-DDL (trava `N`, nenhuma empresa em `S`, trilha vazia, sem a permissão do JOABE). O modal mostrou "ambiente SEFAZ: PRODUÇÃO" (o `.env` local da ApiNFE tem `TIPO_AMBIENTE=1`, pendência 12): por isso a trava **não** foi ligada. Dois cuidados práticos: a listagem de 90 dias com todas as empresas estoura o tempo no `oracle_tst` (usar janela curta ou uma empresa), e o cache do `hard-source` do DPC estava corrompido (subiu-se o front com um config de webpack fora do repositório, sem mexer em `node_modules`).

🔴 **Não testado:**
- **Nenhum envio real à SEFAZ** (proibido). **Não se sabe** como ela responde: `cStat` reais, ordem das validações. Os eventos novos só existem na homologação a partir de **11/01/2027**.
- O fluxo de **envio e cancelamento reais com a DDL**: gravação da trilha **pelo fluxo** (a reserva `P`, o fechamento `E`/`F`), UK em disputa real, reaproveitamento de linha `F`, marcação do original como `C` e o parâmetro em `S`. Exigem a trava ligada e o ambiente coerente (`TIPO_AMBIENTE=2`); só foram exercitados com **dobles de banco** (a linha de trilha do teste de navegador foi inserida à mão). Flag por empresa e permissão reais: **confirmados** em 17/12/2026 (acima).
- Tela: o **clique em Cancelar até a confirmação** (o botão fica desabilitado com a trava `N` e a trava não foi ligada) e o bloco no `ModalDetalheNota`. Confirmados em 17/12/2026: a aba **Histórico**, o painel de permissões, o aviso "envio desligado" vindo do `GET nota` e a tela com a permissão real e com a DDL.
- O botão sumindo sem a permissão (só lido no código).

### 3.9 Fase 2 — automação configurável pelo usuário (**direção futura, NÃO implementada**)

> Ponto do Joabe em 16/12/2026, a partir de conversa com o fiscal: **"começar o envio de forma manual e depois pensar na automação"**. A fase 2 está **adiada, não descartada**. O Sérgio pediu o disparo automático (Telegram #7762) e deve ser avisado de que esta entrega é manual.

**O que fica decidido agora:** esta execução é **100% manual** e **não cria estrutura "para o futuro"** (nenhuma tabela de regras, nenhum núcleo separado para um comando). Requisitos de desenho para quando a fase 2 vier:

1. **Configurável pelo usuário** numa tela de parâmetros, **nunca por `if` no código**: qual evento, e a regra pode usar **CGO, natureza (de despesa), família do produto** e critérios parecidos.
2. A automação **não pode contornar** nenhuma trava: permissão `EVENTO_RTC`, flag por empresa, trava global, trilha.
3. **Conflito de regra a decidir só então:** "campos sempre em branco" vale para o envio **manual**. Uma automação, por natureza, **preenche** os campos (valores, quantidades) — será preciso decidir de onde vêm, e **quais eventos são seguros** para automatizar (evento sem volta).

**O modelo da Consinco** (🟡 fonte: documento do fornecedor do ERP, enviado pelo Joabe em 16/12/2026 — **não normativo**; ver [planejamento §A.7](16_planejamento-card-3486.md)). Documento técnico **DSUPFISRT-3185**, "Inclusão das configurações de automações de eventos", do **Painel de Eventos NF-e (PEF)**, inovação **26.01 (dez/2026)**; caminho **Fiscal Web > Painel de Eventos > Configurações > aba Parâmetros**.

```mermaid
flowchart LR
    I["Incluir: Tipo de evento + CGO<br/>(único tipo oferecido: 211130)"] --> N["linha nasce INATIVA<br/>(checkbox desmarcado; só 'Remover')"]
    N --> C{"marcar o checkbox<br/>modal 'Ativar envio automático'"}
    C -- "Cancelar" --> N
    C -- "Confirmar" --> A["ATIVA · data de ativação<br/>gravada pelo SISTEMA"]
    A --> R["considera só as notas de entrada<br/>a partir da data de ativação<br/>(não é retroativo)"]
```

| O que o modelo da Consinco faz | Lição para o DPC (se o Joabe adotar) |
|---|---|
| **Só um evento é automatizável: o 211130** (imobilização de item), para CGOs de entrada de compra de ativo imobilizado. Os demais seguem manuais | só automatizar o que não exige julgamento; crédito presumido, estorno e aceites ficam manuais |
| Tabela com **uma linha por (tipo de evento, CGO)**, com Situação, **Envia evento automático** (checkbox) e Ações | parâmetros por **(evento, critério)**, ativáveis por checkbox |
| **Data de ativação gravada pelo sistema**, valendo só para notas a partir dela | impede disparar evento em nota antiga |
| A linha **nasce inativa** e só liga depois de um **modal de confirmação** | dois passos de segurança; no DPC, com o `ModalConfirmar`, nunca `confirm()` nativo |
| O critério é só o **CGO**, e o select lista **todos** os CGOs do ERP (não filtra os de ativo imobilizado) | o Joabe quer ampliar para natureza e família; a coerência (CGO de ativo para o 211130) fica a cargo do usuário ou de regra extra |
| O documento **não diz** quais campos saem do XML, quando o envio roda, como o usuário vê erros e reenvia, nem o que acontece com a rejeição | 🟡 por **inferência**, os campos do 211130 (`vIBS`, `vCBS`, `qImobilizado`, `uImobilizado`; NT 2026.011, item 2.16) viriam do item do XML do fornecedor — **o documento não lista os campos** |

**O que esta entrega já deixa pronto para a fase 2, sem fechar portas:** o catálogo de eventos é uma **lista de dados** (é o que uma tela de parâmetros vai referenciar) e o envio passa por um **endpoint único** (o ponto de entrada que uma automação reaproveitaria).

---

## 4. Frente B — DANFE com os impostos da Reforma (NT 2026.010 v1.10)

### 4.1 O que a NT pede (🟢 NT 2026.010 v1.10)

| Item | Exigência |
|---|---|
| 4.1 (p. 5) | novo bloco **"Total do IBS/CBS/IS"** logo após "Total do ICMS/IPI" (`vCBS`, `vIBSUF`, `vIBSMun`, `vIS`, `vIBSMono`, `vCBSMono`, `vIBSMonoReten`, `vCBSMonoReten`) |
| 4.3 | itens com `cClassTrib`, base, alíquota e valor de IBS UF, IBS Município, CBS, e base/alíquota/valor do IS; com `gRed` ou compra governamental, a alíquota **efetiva** (`pAliqEfet`) |
| 4.4, 4.5 | monofasia (`gIBSCBSMono`) e Imposto Seletivo (Ad Valorem e Ad Rem podem coexistir no item) |
| 4.6 (p. 6) | campos facultativos **só aparecem se existirem no XML**; a faculdade **não autoriza criar, inferir nem imprimir** informação inexistente |
| 4.11 (p. 8) | "Valor total da nota": com `vNFTot` (W60) informado, o valor impresso **deve coincidir** com ele; a regra **não** autoriza alterar `vNF`, `vProd`, `vFrete`, `vSeg`, `vDesc` ou `vOutro` do XML |
| Item 3 (p. 4) | leiaute de referência em **retrato** e alternativo em **paisagem** |
| Cronograma (p. 3) | v1.10: produção 01/12/2026 e "até 01/2027" |

### 4.2 Como funciona

- **Decide pelo XML.** `DanfeLeiaute::temGruposDaReforma($xml)`: se há `IBSCBS`, `IBSCBSTot`, `IS` ou `ISTot`, usa o leiaute novo; **sem esses grupos, a saída é idêntica à de antes** (nem bloco nem coluna vazios; NT 4.6). Provado por comparação de texto e de bytes (sem `CreationDate`/ID) com o código antigo.
- **ApiDPC:** `SefazNfeRepository::renderizaPdf()` — o ponto único de todas as telas (Sefaz, Gestão de NFe, DDA, ZIP, e-mail). **ApiNFE:** `DaRepository::emitirDanfe()` (cobre também `GestaoEntradaRepository::downloadDanfe` e o command `GetNfeXml`) e `NotaFiscalController::buscaPdf()` (com o logo de `public/img/logo_dpc.jpg`; mesmas chaves de resposta).
- **Fallback silencioso ao clássico.** Se o leiaute novo lançar exceção, grava `Log::error` ("DANFE RTC: falha ao renderizar; usando o DANFE classico") e devolve o DANFE clássico, sem os impostos da Reforma. **Só o log avisa**: acompanhar o log depois do deploy.
- **Espelho isolado do `sped-da` oficial**, em `app/Support/SpedDa/**` — e **não** "portar para o pacote": o `Danfe` do fork da DPC (`packages/sped-doc-aux`, 3.379 linhas) é de outra geração que o oficial atual (4.312 linhas) e o `DanfeRtc` herda do oficial; o pacote é um *path repository* (editar `packages/` não atualizaria um `vendor/` antigo; código em `app/` vai com o deploy); o mesmo espelho serve à ApiNFE, que usa **outro** pacote (`m-galdino/sped-doc-aux` `dev-master`), sem tocar `composer.json`/`composer.lock`. O DANFE clássico (`DanfeComEan` na ApiDPC, `Danfe` do pacote na ApiNFE) **não foi tocado**.
- **Origem rastreada:** `nfephp-org/sped-da` `master` em `092ad9b92b0e1349c8e5e14a0d5dbc3ae7fc39db` (05/12/2026); o hash está no cabeçalho de cada arquivo espelhado e em [desenvolvimento.md](../../../.work-items/cards/3486-dpc-novos-eventos-nf-e-reforma-tributaria/desenvolvimento.md) (com os blobs).
- **Cópias idênticas nos dois repositórios:** `diff -r` de `app/Support/SpedDa/` não acusa diferença; `DanfeRtcComEan.php` e `DanfeLeiaute.php` diferem **só em comentário**.

| Arquivo (em `app/Support/`, nos dois) | Papel |
|---|---|
| `SpedDa/Common/{DaCommon,Keys}.php`, `SpedDa/Legacy/{Common,Dom,Pdf}.php`, `SpedDa/NFe/{Danfe,DanfeRtc,DanfeRtcPdf}.php` | espelho do oficial (só troca de namespace `NFePHP\DA\…` → `App\Support\SpedDa\…` e `Keys` local, de `sped-common` v5.1.17). Reaproveita do vendor só o `Legacy\FPDF\Fpdf` |
| `DanfeRtcComEan.php` | `extends DanfeRtc`: EAN sob a descrição, `anfaveaDANFE` tolerante (guarda contra `<`/`>`), **orientação D6**, remontagem do "Folha x/y", `chaveDeAcesso()` |
| `DanfeLeiaute.php` | `temGruposDaReforma()` e `renderizaRtc()` |

**Alterações locais sobre o oficial** (todas marcadas `ALTERACAO LOCAL (DPC)`): propriedade sem tipo `bool` (o oficial usa tipada, PHP 7.4+, e a ApiDPC roda PHP 7.2); **TOTAL DA NOTA com `vNFTot` quando existe** (NT 4.6 e 4.11; senão `vNF`); gancho `textoNomeItem()`; correção do "Folha x/y" (abaixo).

**Decisões aplicadas:** B1 (só o que está no XML; `vNFTot` como total; nada recalculado) e D6 (`tpImp == 1` retrato, qualquer outro valor paisagem; a regra atual **é** essa nos dois projetos — o planejamento dizia que o ApiNFE era "forçado a retrato", impreciso).

**EAN.** A ApiDPC imprime o EAN sob a descrição desde 13/10/2026 (ver [05](05_dados-consumo-frontend.md)). Na **ApiNFE**, o `5bd106f` saiu **sem** EAN (o clássico de lá nunca imprimiu), e o `65d90b5` (16/12/2026, depois) o **ligou** também no DANFE RTC da ApiNFE; o clássico da ApiNFE segue sem.

### 4.3 O defeito do "Folha x/y" do `DanfeRtc` oficial (corrigido localmente)

🔵 Medido em 16/12/2026 sobre **396 notas com IBS/CBS** da base de teste: em **109** o total impresso no cabeçalho ficava uma folha abaixo do real (ex.: "Folha 1/16" num PDF de 17 páginas; nota de 449 itens: "Folha 1/45" num PDF de 50). Causa: o oficial estima o número de folhas **antes** de desenhar os itens, e a grade em faixa ocupa mais do que a estimativa. Correção: se o total impresso difere do montado, **remonta uma vez** com o total certo (ganchos `totPagMinimo/Imp/Montado` no `Danfe` espelhado + `monta()` sobrescrito); o leiaute não muda, só o total. Depois: **396 de 396 coerentes**. Custo: a nota maior (449 itens) leva ~4,4 s no PHP 7.2 (vs ~1,2 s no clássico). Se o oficial corrigir isso, os ganchos podem sair na ressincronização.

### 4.4 Testes e limites

🔵 **Feito** (base de teste; 400 `procNFe` reais lidos de `dpc_dfe_documento` e guardados só no scratchpad — dados de fornecedores, nunca copiados para o repositório): 396 notas com IBS/CBS renderizadas na ApiDPC (PHP 7.2) e na ApiNFE (PHP 8.2 + Lumen real): **0 exceções**; na ApiNFE, 0 deprecations do PHP 8.2; "Folha n/N" coerente em 396/396; `renderizaPdf()`/`emitirDanfe()`/`buscaPdf()` ponta a ponta; nota sem reforma idêntica à de antes; falha forçada cai no clássico com log; verificação visual (retrato, paisagem, monofasia e IS **sintéticos**, `gRed`, `vNFTot` real e sintético, `<`/`>` no texto livre).

🔴 **Não testado:**
- **Não há suíte PHPUnit de DANFE** na ApiDPC nem na ApiNFE; nenhum teste automatizado foi criado.
- Nenhum teste pela **interface** (telas, e-mail, ZIP, DDA): só pelos três pontos por onde todos passam. O front não foi tocado.
- **IS e monofasia com valores** só em XML **sintético** (derivado de uma nota real): a base de teste não tem nota real com Imposto Seletivo nem monofasia com valores.
- Não foi comparado linha a linha com o DANFE de exemplo do anexo do card (gerador externo) nem com o da Qive; a conferência visual foi contra a NT.
- ApiNFE em PHP 7.2 e ApiDPC em PHP 8.2 não foram exercitados (cada app roda na sua versão); nada em produção, beta ou Apache.

### 4.5 Pontos abertos (dependem do Joabe ou do fiscal)

1. **Canhoto e fatura** seguem com `vNF`/`vDup`: a NT diz que o canhoto "não tem tag própria" e o oficial não usa `vNFTot` ali; numa nota com `vNFTot` ≠ `vNF` o "VALOR TOTAL" do canhoto difere do "TOTAL DA NOTA". Pendente de decisão fiscal.
2. **Imposto Seletivo Ad Rem:** o oficial imprime só base/alíquota/valor do IS; unidade, quantidade e alíquota específica (NT 4.5) **não saem**. Idem.
3. **Rótulos dos totais** seguem o oficial ("PRODUTOS", "TOTAL DA NOTA") e não os do modelo da NT ("VALOR TOTAL DOS PRODUTOS"/"VALOR TOTAL DA NOTA").
4. **Nota grande sai em mais páginas** que no clássico (449 itens: 49 a 50 páginas vs 33) — aceitável?
5. Conferir com uma nota **real** com IS e com monofasia com valores quando houver.
6. **Deriva do oficial:** o espelho é de `092ad9b`; NT nova no `sped-da` exige ressincronização **manual**. Receita no `desenvolvimento.md` (baixar os mesmos arquivos, trocar namespaces, reaplicar as marcas `ALTERACAO LOCAL (DPC)`, atualizar hashes; **os dois repositórios têm cópias idênticas: alterar nos dois**).
7. Rodapé "Powered by NFePHP®" vem do oficial.
8. Anotado, fora do escopo: texto com acento corrompido no `infCpl` do `busca-pdf` da ApiNFE (vem de `ExtranetNfRepository::getXml`, sem a normalização UTF-8 de `getXmlPorChave`; já ocorria no clássico).

---

## 5. Frente C — Relatório Avançado de NF-e por ITEM

### 5.1 O que é

No Relatório Avançado de NF-e (Sefaz > Relatórios Avançados > NF-e) o usuário escolhe **Visão: Nota | Item**. Na visão **Item**, uma linha = um item de nota: as colunas de nota que o relatório já tem **mais** as colunas de item de `dpc_dfe_nota_item`, com filtros, escolha de colunas, modelos e exportação. **Nenhum item de menu novo** (é um seletor dentro da tela). Nenhuma coluna nova foi criada na tabela e `DfeNotaItemRepository` e a normalização não foram alterados.

### 5.2 Padrões adotados — "a confirmar" com o fiscal

| # | Padrão | Como ficou |
|---|---|---|
| C1 | Colunas da v1 = colunas de nota que o relatório já tem + colunas de item que `dpc_dfe_nota_item` já tem | ~46 colunas de item (prefixo `item_`, contagem do card) + as de nota, menos as que a linha de item não carrega (seleção, Ver Nota, CFOP agregado, manifestação, prazo e mês da manifestação, CC-e, cancelamento, eventos vinculados, informações complementares). **Fora da v1:** as 21 colunas novas da Reforma e ~63 de outros tributos (§5.5) |
| C2 | Mesmos filtros da visão Nota que se aplicam ao item + filtro por coluna do item | CFOP é o **do item**; funil por coluna nas colunas de código e texto curto; buscas novas `Produto` (descrição, código ou EAN) e `NCM` (início); nenhuma coluna vinda do ERP |
| C3 | **Sem ações por documento** no modo item (XML, PDF, ZIP, e-mail, manifestar) | só listar, filtrar, escolher colunas, salvar modelos e exportar. A casca esconde "Selecionar todas" e "Baixar e compartilhar" (`config.semAcoesPorDocumento`); a API **nem registra** as rotas (404 confirmado) |
| C4 | **Recorte obrigatório e teto na exportação** | janela de **31 dias** (ou lista de chaves de acesso, sem período) e teto de **5.000 linhas** na exportação; parametrizáveis por ambiente (`SEFAZ_ITEM_MAX_DIAS_PERIODO`, `SEFAZ_ITEM_MAX_LINHAS_EXPORTACAO`; constantes `MAX_DIAS_PERIODO_PADRAO` e `MAX_LINHAS_EXPORTACAO_PADRAO` em `SefazNfeItemRepository`, espelhadas em `modoItem.js`) |

### 5.3 Por que 31 dias e 5.000 linhas

🔵 Medido em 16/12/2026 na base de teste (`oracle_tst`), empresa 8 (a maior: ~140 itens por nota, ~1 milhão de itens/mês). Fonte: [desenvolvimento.md](../../../.work-items/cards/3486-dpc-novos-eventos-nf-e-reforma-tributaria/desenvolvimento.md), Frente C.

| Recorte | Itens | Totais | Listagem (25 linhas) |
|---|---|---|---|
| 7 dias | 103.905 | 0,9 s | 4,2 s |
| 30 dias | 633.067 | 3,5–4,7 s | 5–11 s |
| 93 dias | 2.460.108 | 13,4 s | **94,8 s (inviável)** |
| 27 empresas, 7 dias | 174.900 | — | 7,3 s |
| 27 empresas, 31 dias | 1.173.662 | 6,7 s | 26,9 s |

Exportação: 14.992 linhas = 10,9 s, JSON de 63,3 MB (4,3 KB por linha) e pico de ~712 MB no PHP. A planilha é montada no navegador, então o teto de 5.000 coincide com o aviso de exportação da casca. A API confere o teto **antes** de montar a linha larga (contagem estreita) e recusa em ~0,1 s com mensagem.

### 5.4 Onde está no código

| Camada | Arquivo | O que faz |
|---|---|---|
| ApiDPC | `SefazNfeRepository.php` (**refatoração pura**) | o miolo de filtros de `queryBase()` virou `clausulasDeFiltro()`, `condicaoCfops()` e `clausulaBuscaTextual()` (`protected`) para a visão por item reaproveitar. SQL e bindings **idênticos** ao anterior, provado por 37 casos (md5) em `tests/Unit/SefazNfeFiltrosExtraidosTest.php` |
| ApiDPC | `SefazNfeItemRepository.php` (novo, `extends SefazNfeRepository`) | `JOIN poseidon.dpc_dfe_nota_item`; recorte obrigatório; `index()` em **dois estágios** (1º só as chaves do item, ordenadas e paginadas; 2º o SELECT largo por ids — ordenar o SELECT largo levou 31 s para 633 mil itens); `exportar()` com teto; allowlist de ordenação e de filtro; "Valor total" soma `vlr_produto`; tela de colunas `NFE_ITEM_REL`, modelos `NFE_ITEM` |
| ApiDPC | `SefazNfeItemController.php`, `SefazItemConsultaException.php`, `SefazColunaUsuarioRepository`/`SefazModeloUsuarioRepository` (`TELAS_VALIDAS`) | a exceção de recorte vira `{error: 1, message, recorte: true}` (HTTP 200), mesmo envelope das outras famílias |
| ApiDPC | `routes/api.php`, grupo `sefaz/documentos/nfe-item` | só as rotas permitidas: `/`, `/empresas`, `/fornecedores`, `/colunas`, `/ultima-consulta`, `/exportar`, `/valores-coluna`, `/modelos`, `/modelos/{id}`, `/modelos/excluir`, `/cfops` |
| DPC | `nfe/components/modoItem.js` (novo) e `Main.vue` | catálogo de colunas do item, escopos de busca, limites (espelho dos da API); seletor **Visão: Nota ou Item** só no Relatório Avançado (`:key="visao"` remonta a casca). Colunas guardadas no navegador em chave própria (`sefaz-nfe-item-colunas-relatorio`) |
| DPC | `CamposFiltros.vue`, `comum/TelaDocumentoFiscal.vue`, `comum/PainelBuscaAvancada.vue` | mudanças mínimas e **opt-in** por `config` (`cabecalho-extra`, `semAcoesPorDocumento`, `periodoInicial`, `opcoesPeriodo`, preset `30dias`, aviso da janela); NF-e visão Nota, CT-e e NFS-e seguem iguais |

### 5.5 DDL (aplicada e validada no `oracle_tst` e na produção em 17/12/2026) e dependência

`ddl-c/` do card: `01_ck_item_dbeaver.sql` amplia as duas CHECK — `DPC_DFE_USUARIO_COLUNA_CK1` (+ `'NFE_ITEM_REL'`) e `DPC_DFE_USUARIO_MODELO_CK1` (+ `'NFE_ITEM'`) — pelo mesmo padrão de criar `_N`, derrubar e renomear; `01_01_validacao_ck_item_dbeaver.sql` (3 `SELECT`; antes da aplicação mostrava as CKs com a lista antiga; depois, `DPC_DFE_USUARIO_COLUNA_CK1` com `NFE_ITEM_REL` e `DPC_DFE_USUARIO_MODELO_CK1` com `NFE_ITEM`) e `01_99_rollback_ck_item_dbeaver.sql`. **Só fora do horário de trabalho em produção.**

**Dependência:** sem o DDL, listar, filtrar e exportar funcionam, mas **salvar colunas e salvar modelos da visão Item falham com `ORA-02290`** (nada é gravado). 🔵 **Com a DDL no `oracle_tst` (17/12/2026), os dois salvamentos funcionaram pela tela** (linhas `NFE_ITEM_REL` e `NFE_ITEM` gravadas e depois removidas). A tela não quebra: as colunas ficam no `localStorage` e o erro do servidor só vai ao console.

**Fora da v1** (exigem coluna nova em `dpc_dfe_nota_item` + normalização em `DfeNotaItemRepository` + `dfe:normalizar`): IBS UF e Município, alíquota da CBS, IS, crédito presumido, devolução de tributos, diferimento, monofasia e DFe referenciado (as **21** da Reforma) e ~**63** de outros tributos que o banco nunca guardou. Referência: o relatório por item do Qive de exemplo (257 opções, 126 de item) visto em 16/12/2026 (só conclusões no planejamento, sem credenciais nem dados).

### 5.6 Testes, limites e riscos

🔵 **Feito** (`oracle_tst`; nada em produção): PHPUnit `--filter Sefaz` no PHP 7.2: **171 testes, 860 asserções, OK** (inclui as suítes antigas de NF-e); `tests/Unit` inteiro: 332 testes, 1 falha em `DdaConfigCertificadoBbTest` (**sem relação**; não foi provado que já falhava antes porque `git stash` é proibido). Contra a base: recorte (sem período, 32 e 94 dias, data inválida), paginação (3 páginas de 100 = 300 itens únicos), `totais` igual à contagem à mão (14.992), filtros por item, índice em 2 estágios idêntico ao SELECT largo, acesso restrito por empresa, rotas proibidas com 404 e **regressão** em `/nfe`, `/nfe/colunas`, `/cte`, `/nfse`. No navegador (API redirecionada para a base de teste): visão Nota **igual** ao voltar da Item, aviso da API sem período, recusa de 40 dias, ordenação, funil NCM, busca por produto, exportação (acima do teto a casca pergunta e a API recusa; abaixo, baixa o `.xlsx` com valor e quantidade como **número**).

🔴 **Não testado:** **carregar/aplicar** um modelo salvo na visão Item (o **salvar** colunas e modelos foi confirmado em 17/12/2026 com a DDL no `oracle_tst`); aplicar modelo com período de 90 dias na visão Item; layout visual e responsividade (conferido por DOM); a visão Item com as 27 empresas por 31 dias **no navegador** (só na API: 26,9 s a primeira página); CT-e e NFS-e no navegador; produção e beta.

**Riscos:** o filtro de manifestação na visão Item usa `OUTER APPLY` por linha de item (só entra quando o filtro é usado) e pode ser lento com empresa grande e 31 dias; "Valor total" soma `vlr_produto` e `vlr_item` (`vItem`) vem nulo em ~2% dos itens, então a soma não fecha com ele (as duas colunas existem); as contagens do funil são de **itens**, não de notas; a casca já tinha `window.confirm` nativo acima de 5.000 linhas (comportamento antigo, fora do escopo; a regra do projeto pede `ModalConfirmar`) e na visão Item ele aparece e logo a API recusa.

---

## 6. Scripts entregues e a pendência de incorporação

**Aplicados e validados no `oracle_tst` e na produção** em 17/12/2026 (beta: **não conferida**). **Nenhum foi incorporado** ao layout numerado de `scripts/ddl/` deste hub; as cópias versionadas estão em `scripts/ddl/card-3486/`. Origem, na pasta do card:

| Pasta do card | Conteúdo | Frente |
|---|---|---|
| `ddl-a/` | `01_tabela_evento_rtc`, `02_permissao_e_flag_evento_rtc`, `03_parametros_evento_rtc`, `04_validacao_evento_rtc`, `rollback/01_99…03_99` (todos `_dbeaver.sql`) | A |
| `ddl-c/` | `01_ck_item`, `01_01_validacao_ck_item`, `01_99_rollback_ck_item` (todos `_dbeaver.sql`) | C |

> ✅ **Plano e DDL versionados (17/12/2026).** `.work-items/` está no `.gitignore` do `dpc-claude-folder` (linha 58), então o `planejamento.md` foi copiado para [16_planejamento-card-3486.md](16_planejamento-card-3486.md) e os `.sql` de `ddl-a/` e `ddl-c/` para [`scripts/ddl/card-3486/`](../scripts/ddl/card-3486/). São **cópias**: depois de uma mudança, atualizar as duas pontas. Continuam **só no disco do Joabe** o `desenvolvimento.md` e os PDFs das NTs em `attachments/` (os links para eles não funcionam em um clone novo). Incorporar os scripts ao layout numerado de `scripts/ddl/` segue como pendência.

> ⚠️ **Pendência explícita.** A regra do hub é "não existe script de alteração": coluna, tabela e constraint nova entram **no instalador convergente** (`scripts/ddl/02_estrutura_telas`, `03_parametros`, `04_validacao` e `rollback/`). A incorporação dos scripts do card a esses arquivos **fica para quando forem aplicados** (decisão posterior do Joabe) e deve cobrir: `dpc_dfe_evento_rtc`, `status_evento_rtc` e `DPC_DFE_EMPRESA_CK5`, a CHECK de `DPC_DFE_USUARIO_PERMISSAO_CK1` com `EVENTO_RTC`, as CHECK `DPC_DFE_USUARIO_COLUNA_CK1`/`DPC_DFE_USUARIO_MODELO_CK1` com `NFE_ITEM_REL`/`NFE_ITEM`, o parâmetro `dfe_evento_rtc_ativo` e as consultas de validação — e a contagem por tabela do `04_validacao` muda na mesma edição. Até lá, o catálogo está em [09_catalogo-scripts.md](09_catalogo-scripts.md) e a instalação em [07_ddl-instalacao.md](07_ddl-instalacao.md), ambos marcando estes scripts como **fora do layout** e **aplicados só no `oracle_tst`**.

---

## 7. Riscos e pendências

**PRs abertos e mergeados em 17/12/2026** (18:09 UTC; base `master`, branch `feature/dfe-documentos-fiscais`, todos `MERGEABLE`/`CLEAN`): [ApiDPC #1242](https://github.com/dpcdistribuidor/ApiDPC/pull/1242), [ApiNFE #24](https://github.com/dpcdistribuidor/ApiNFE/pull/24) e [DPC #1457](https://github.com/dpcdistribuidor/DPC/pull/1457). Publicar nesta ordem: APIs, depois o front; o deploy do ApiNFE exige `composer install` (o `sped-nfe` segue fixado em `6996df84` por não haver tag nova).

**PRs `master → production`, mergeados em 17/12/2026** (19:09 UTC): [ApiDPC #1243](https://github.com/dpcdistribuidor/ApiDPC/pull/1243) (15 commits, 53 arquivos; leva junto a **Verba Acordo**, PRs #1212 e #1239 de outras pessoas, que exigem `RUN_SCHEDULE=1` e a variável nova `RUN_SCHEDULE_VA=1` em produção) e [DPC #1458](https://github.com/dpcdistribuidor/DPC/pull/1458) (3 commits, 10 arquivos, só este card). A ApiNFE não tem branch `production`: o deploy é manual no servidor. Teste de leitura depois do deploy: §10.

| # | Pendência | Estado |
|---|---|---|
| 1 | **DDL aplicada e validada no `oracle_tst` e na produção** (17/12/2026; `ddl-a/04` e `ddl-c/01_01` conferidos nas duas). **Falta** conferir a beta (se usa outra base) e a incorporação aos convergentes (§6) | ✅ teste · ✅ produção · ⏳ beta e incorporação |
| 2 | **`sped-nfe` em `dev-master`** fixado em commit (§3.7): a `v5.2.12` ainda não serve (5 de 7 eventos); manter o `6996df84` até sair tag nova e conferir de novo antes do PR; regressão do motor **só estática** | ⏳ D2 |
| 3 | **A8 — sobreposição com o Painel de Eventos NF-e da Consinco:** o PEF 26.01/26.07 também envia eventos de destinatário (o 211130, manual e com parâmetro automático). Risco de **duplicidade**; definir **um dono por evento** (DPC ou Consinco) antes de ligar a trava. Confirmar a versão do C5 e se o PEF está habilitado | ⏳ aberta; **não bloqueia** (a trava nasce `N`) |
| 4 | **Resposta do fiscal** sobre `tpNFCredito`/`tpNFDebito` (a DPC guarda a finalidade, `dpc_dfe_nota.cod_finalidade`, mas **não** há coluna para `tpNFCredito`/`tpNFDebito`, conforme o DDL do motor) e sobre `cCredPres` (A5). Por ora a **SEFAZ confere** o tipo (rejeição 1353) | ⏳ |
| 5 | **NT 2025.002 não lida** (disponibilidade dos eventos que já existiam); sem ela, 211124, 211128, 211130, 211140 e 211150 estão **sem data de vigência** | ⏳ 🟡 |
| 6 | **A2 — obrigatoriedade e prazo de registro:** 🟢 a NT diz que as datas são de **disponibilização** e **não** necessariamente de obrigatoriedade (item 1, p. 5); a obrigatoriedade segue a legislação. Quem define a urgência é o fiscal | ⏳ |
| 7 | 🟢 **`nSeqEvento` do cancelamento (110001):** a NT (item 2.32.1, P15, p. 52; regras 1P06-10 e 2P06-10, p. 53) define `nSeqEvento` como o "número de sequência do **evento a ser cancelado**". O código enviava a sequência do **próprio** 110001 (`proximaSequencia`), o que divergia ao cancelar evento de sequência maior que 1. **Corrigido (17/12/2026):** `validaCancelamento` devolve `nSeqEnvio` (sequência do cancelado), que vai no `nSeqEvento` e no `Id`; `nro_seq_evento` do 110001 na trilha segue como contador interno (UK `chave+tipo+seq`, sem DDL). Testes offline cobrem. 🟡 Resta confirmar na homologação (a partir de 11/01/2027) que o `Id` repetido entre tipos diferentes com a mesma sequência é aceito |  ✅ corrigido; homologação pendente |
| 8 | **9 eventos indisponíveis** (§3.3) até a biblioteca trazer XSD (e o `idEvento`, no 211118, 211144 e 211154) ou o fiscal definir a regra | ⏳ |
| 9 | **Colunas da Reforma fora da v1** do relatório por item (21 + ~63, §5.5) | ⏳ só se o fiscal pedir |
| 10 | **C1–C4 "a confirmar"** com o Sérgio/fiscal (colunas, janela de 31 dias, teto de 5.000) | ⏳ |
| 11 | **Pontos abertos do DANFE** (§4.5): canhoto com `vNFTot`, IS Ad Rem, rótulos, nota grande com mais páginas, nota real com IS/monofasia, deriva do oficial, fallback silencioso | ⏳ |
| 12 | **`TIPO_AMBIENTE=1` no `.env` local da ApiNFE** apontando para a base de teste: o par é recusado; para testar, `TIPO_AMBIENTE=2`. E o `.env` local da **ApiDPC** aponta para a **produção** (`oracle`): os testes forçaram `oracle_tst` por variável de processo | ⚠️ cuidado ao testar |
| 13 | **Teste real só depois de 11/01/2027** (homologação aceita os eventos novos); nunca com `TIPO_AMBIENTE=1` | ⏳ |
| 14 | **Branch única:** o DANFE (B) só sobe com a branch inteira; por isso a A está atrás da trava `N`. A ApiDPC está **11 commits atrás** de `origin/master` (verba acordo 3444, mexe em `routes/api.php`): merge a resolver ao montar o PR | ⏳ |
| 15 | **DDL só na pasta do card, que não é versionada** (§6): perder o disco é perder os scripts; incorporar aos convergentes resolve | ⏳ junto com a pendência 1 |

---

## 8. Próximos passos

1. ✅ Feito em 17/12/2026: DDL aplicada e validada no `oracle_tst` e na produção (§3.5). Pendente: conferir a beta (se usa outra base).
2. ✅ Em 17/12/2026, com a DDL em teste, o navegador confirmou permissão real, flag por empresa, modal, histórico e salvar colunas/modelos da visão Item (§3.8). **Falta:** envio e cancelamento reais e a trilha gravada pelo fluxo, que exigem `dfe_evento_rtc_ativo = 'S'` **e** `TIPO_AMBIENTE=2` na ApiNFE — e só a partir de **11/01/2027**.
3. Antes do PR: trocar o commit fixado da `sped-nfe` pela **tag**; decidir A8 (dono por evento) antes de ligar a trava; obter a NT 2025.002 e a resposta do fiscal; conferir na homologação a pendência 7 (cancelamento, já corrigida no código).
4. Validar com o Sérgio/fiscal os padrões C1–C4 e os pontos abertos do DANFE.
5. Quando as DDL forem aplicadas: incorporar aos convergentes (§6) e atualizar [04](04_dados-tabelas.md), [07](07_ddl-instalacao.md) e [09](09_catalogo-scripts.md).
6. Fase 2 (automação configurável, §3.9): só depois do envio manual estabilizado e de decidir A8.


## 9. Regressão das telas que já existiam (antes × depois, 17/12/2026, só `oracle_tst`)

🔵 **Objetivo:** conferir que o card não mudou o que já funcionava. **Nada foi enviado à SEFAZ**: a ApiNFE (porta 8011) ficou bloqueada com 503 nos dois lados, e as duas ApiDPC rodaram forçadas para `oracle_tst`.

**Como:** o "antes" é a base da branch (ApiDPC `40c16007`, DPC `ad9b7b6d`; cópias em `git worktree` fora dos repositórios, já removidas). O "depois" é a branch do card (ApiDPC `1cad747d`, DPC `04c591083`). As mesmas requisições e o mesmo roteiro de navegador rodaram nos dois lados, e as respostas e o que a tela mostrou foram comparados.

### 9.1 APIs: 34 requisições, 33 idênticas

| Grupo | O que foi comparado | Resultado |
|---|---|---|
| Listagem de NF-e | base, `offset`, empresa, situação, faixa de valor, busca textual, CFOPs (array e lista), manifestação, papel, status de recebimento, 7 dias | idênticas (a única diferença são as 2 chaves novas `pode_eventos_rtc` e `eventos_rtc_ativo`, ignoradas na comparação por serem esperadas) |
| NF-e, demais rotas | exportar CSV, chaves, valores por coluna, detalhe (2 notas), XML, CC-e, colunas, empresas, modelos, CFOPs, última consulta | idênticas |
| CT-e e NFS-e | listagem, exportar CSV, colunas, modelos | idênticas |
| DANFE (PDF) | 2 notas | nota **sem** IBS/CBS/IS: idêntica. Nota **com** IBS/CBS: **diferente, como previsto** (sai no leiaute novo da NT 2026.010) |

### 9.2 Navegador: 4 telas

| Tela | Resultado |
|---|---|
| Documentos NF-e (`/sefaz/documentos/nfe`) | **Sem diferenças**: período padrão "Últimos 90 dias" e as mesmas 5 opções, 25 linhas, 125 colunas, 7 botões, modal de filtros com os mesmos 13 campos e rótulos ("Valor a partir de", "Valor até", "CFOPs"), mesmas requisições, **nenhuma chamada a `evento-rtc`** |
| CT-e (`/sefaz/documentos/cte`) | **Sem diferenças** (25 linhas, 28 colunas, 6 botões) |
| NFS-e (`/sefaz/documentos/nfse`) | **Sem diferenças** (25 linhas, 13 colunas, 5 botões); só o texto do caminho nos erros de console, provocados pelo bloqueio da ApiNFE |
| Relatório Avançado NF-e (`/sefaz/relatorios-avancados/nfe`) | **Uma diferença, a esperada**: o seletor novo "Nota \| Item"; o resto igual |

### 9.3 Conclusão

Só mudaram duas coisas no que já existia, ambas previstas: (1) o **DANFE de nota com tributos novos** (IBS, CBS ou IS), que sai no leiaute da NT 2026.010; (2) o **seletor "Nota | Item"** no Relatório Avançado. As telas e rotas antigas ficaram iguais nos pontos comparados.

### 9.4 O que **não** foi coberto

- 🔴 **Detalhe da nota com documento completo:** as 2 notas abertas mostraram "XML completo indisponível", e o quadro do PDF teve de ser removido no teste (o visualizador de PDF faz o Chrome soltar o depurador). As abas e seções do `ModalDetalheNota` com documento completo **não foram comparadas**. A parte nova do modal só aparece com a permissão `EVENTO_RTC` (usuário do teste não a tinha), e sem ela não houve requisição extra.
- 🔴 **Ações que gravam ou geram arquivo:** salvar colunas ou modelos, abrir um modelo salvo, manifestar, ZIP e envio de e-mail. A leitura de colunas e modelos pela API deu igual.
- 🔴 **Relatório Avançado:** "Pré-visualizar busca" não foi clicado (a listagem equivalente por API é igual).
- 🔴 **Janelas e telas:** NF-e com janela de 3 dias (15 a 17/12) e CT-e e NFS-e com 30 dias, em vez dos 90 dias padrão (lentos na base de teste); o painel "Documentos Fiscais" (`/sefaz/documentos-fiscais`) não foi testado, porque o card não o tocou.
- 🔴 **ApiNFE:** o salto do `sped-nfe` da v5.2.6 para o commit `6996df84` (123 commits) não foi exercitado contra a SEFAZ. O que o código antigo usa é a classe `Tools` (`sefazDistDFe`, `sefazDownload`, `sefazManifesta`, `sefazManifestaLote`, `sefazCadastro`) com os leiautes `PL_009_V4`; na comparação de código entre as duas versões, `schemes/PL_009_V4` não mudou e `Tools` só ganhou eventos novos no mapa. Os testes do ApiNFE (85) são offline. Acompanhar o primeiro ciclo do motor DFe após o deploy.

### 9.5 Observação do método

O primeiro "antes" estava errado: o `vendor` ligado por junction fazia o autoload do Composer carregar o `app/` do repositório atual, e a API devolvia os campos novos. Foi percebido por `pode_eventos_rtc` aparecer no "antes"; o `vendor` da cópia foi refeito com autoloader próprio (só os pacotes por junction) e **toda** a comparação das APIs foi repetida.

## 10. Teste de leitura em **produção** (17/12/2026, depois do deploy)

🔵 **Objetivo:** conferir, com os três projetos já publicados, que o que existia continua funcionando e que o novo funciona. **Só leitura e nada foi enviado à SEFAZ:** foram GETs com a sessão do Joabe no navegador (e uma sondagem sem token na ApiNFE). Não foram chamados manifestar, envio ou cancelamento de evento, nem qualquer rota que grave. As capturas de tela e os logs temporários foram apagados (continham dados reais).

### 10.1 Publicação confirmada

| Projeto | Como foi confirmado |
|---|---|
| **ApiNFE** (`apinfe.dpcnet.com.br`) | `GET /api/status` = 200. Sem token válido, a rota nova `GET /dfe/evento-rtc/nota/{chave}` responde 400 "An error while decoding token" (é a rota existindo, parada no JWT), igual a uma rota antiga; uma rota inexistente dá 405. Com a sessão real, a rota nova respondeu 200 com `error=1` "Sem permissao para eventos RTC. Solicite em Sefaz > Parametros." (leu a tabela de permissões com a DDL nova) e a rota antiga `GET /dfe/manifestar/pedidos` respondeu 200 |
| **ApiDPC** | a listagem de NF-e já devolve `pode_eventos_rtc` e `eventos_rtc_ativo`, **ambos `false`**; existem as rotas `documentos/nfe-item/...` |
| **DPC** | o Relatório Avançado de NF-e mostra o seletor **Nota \| Item** |

> Isto **não** confirma que o `composer install` rodou com o `sped-nfe` fixado em `6996df84` (só se vê no servidor, em `composer.lock` ou `vendor`).

### 10.2 O que já existia: funciona

| Tela | Resultado em produção |
|---|---|
| Documentos NF-e | Recebidas (90 dias) 59.487 notas e Transporte 48.467, com 25 linhas por página; Emitidas, Citadas e Indefinidas vazias (a API confirma os mesmos totais). Botões, filtros e modais de Filtros e Colunas abrem e fecham normalmente |
| CT-e | 135.600 documentos, 25 linhas, sem erro |
| NFS-e | 8.645 documentos, 25 linhas, sem erro |
| Gestão de NF-e (`/sefaz/documentos-fiscais`) | busca e indicadores 200 (10 linhas, 14 colunas) |
| Detalhe de uma nota (resumo) | abre; detalhe 200; a DANFE responde a mensagem de sempre ("A SEFAZ ainda não disponibilizou o XML completo"); **sem** seção RTC e **sem** chamada RTC (esperado: usuário sem a permissão) |
| Sefaz > Parâmetros | abre; lista de usuários normal |

### 10.3 O que é novo: funciona

| Item | Resultado |
|---|---|
| Relatório Avançado, visão **Nota** | igual à tela antiga: 59.487 notas |
| Relatório Avançado, visão **Item** | `nfe-item/colunas`, `modelos`, `ultima-consulta` e `empresas` = 200; "Pré-visualizar busca" (30 dias, recebidas) = 200 em 13 s, 25 linhas e 19 colunas |
| **DANFE** (via API, só gera o PDF) | nota clássica e nota **com IBS/CBS** (87 das 100 notas completas mais recentes já trazem o grupo): PDF válido de 1 página nas duas (FPDF 1.6; 16.883 e 16.431 bytes) |
| **Permissão `EVENTO_RTC`** | aparece em Sefaz > Parâmetros ("Enviar eventos RTC do destinatário da NF-e (Reforma Tributária)"); para o usuário JOABE está "Não". Nenhuma chave foi alterada |

**Estado da trava, conferido no banco de produção (só leitura, `dpcdb1`):** em `dpc_dfe_usuario_permissao` só existe `MANIFESTAR` (24 linhas) e **nenhuma** `EVENTO_RTC` (ninguém habilitado); `dpc_dfe_evento_rtc` tem **0 linhas**; `dfe_evento_rtc_ativo` = `N`; as 20 empresas estão com `status_evento_rtc` = `N`.

### 10.4 O que **não** foi coberto

- 🔴 **Layout da DANFE com IBS/CBS:** a leitura do texto do PDF não funcionou (conteúdo comprimido, 4 tentativas). A DANFE de uma nota com IBS/CBS ficou aberta no Chrome do Joabe para conferência visual; o resultado dessa conferência **não** foi registrado.
- 🔴 **Seção RTC do detalhe da nota:** só aparece com a permissão `EVENTO_RTC`, que ninguém tem. Também não foram vistas as abas do detalhe com documento completo (a nota aberta era resumo).
- 🔴 **Ações que gravam ou enviam:** salvar colunas ou modelos, manifestar, envio e cancelamento de evento RTC, ZIP, e-mail e exportações. **Envio real de evento só a partir de 11/01/2027, em homologação** (§8).
- 🔴 **Antes × depois:** em produção não há "antes" para comparar; o critério foi o comportamento esperado (e a regressão da §9, feita em `oracle_tst`).
- 🔴 **Contagem de colunas** (126 em NF-e, 29 em CT-e, 14 em NFS-e): uma a mais que as da §9.2 (125, 28 e 13). O script de hoje pode ter contado a coluna de seleção; **não foi investigado** e não vale como comparação.
- 🔴 **ApiNFE:** versão do `sped-nfe` no servidor e o **primeiro ciclo do motor DFe** depois do deploy não foram acompanhados.
- 🟡 **Desempenho:** a aba Recebidas (90 dias) levou cerca de 16 s para listar e a visão Item cerca de 13 s; sem base de comparação anterior ao deploy.

---

Voltar ao [índice](readme.md) · NT dos eventos: [02_conhecimento-sefaz.md §8](02_conhecimento-sefaz.md) · tabelas: [04_dados-tabelas.md](04_dados-tabelas.md) · telas: [05_dados-consumo-frontend.md](05_dados-consumo-frontend.md) · operação: [06_operacao-comandos.md](06_operacao-comandos.md) · motor: [03_conhecimento-motor.md](03_conhecimento-motor.md) · NTs em PDF (no card): [NT 2026.011](../../../.work-items/cards/3486-dpc-novos-eventos-nf-e-reforma-tributaria/attachments/NT_2026.011.v_1_0%20_Eventos_RTC_6b2188c6abacf0f0ec2acb0b.pdf) · [NT 2026.010](../../../.work-items/cards/3486-dpc-novos-eventos-nf-e-reforma-tributaria/attachments/NT2026.010_v1_10_DANFE%20MOD%2055_RTC.pdf)
