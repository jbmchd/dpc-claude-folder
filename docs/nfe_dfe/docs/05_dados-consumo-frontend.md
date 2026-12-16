# Modelo de dados — documento fiscal de entrada (módulo DFe) · referência para frontend

> **Atualizado em 24/11/2026** com os filtros e estados novos das telas de Documentos e da Gestão de NFe (18–19/11/2026), todos **pendentes de implantação em produção**: ver [Filtros e estados novos nas telas de Documentos](#filtros-e-estados-novos-nas-telas-de-documentos-18192026). O restante do documento é de 20/08/2026 em diante, com as datas nas próprias seções.
>
> **Atualizado em 20/08/2026.** Cobre as **três famílias** hoje normalizadas — NF-e, CT-e e NFS-e — cada uma na sua tabela. Ver [plano-estrutural-dfe-v2.md](03_conhecimento-motor.md).

Base **Oracle**, schema **`poseidon`**, prefixo `DPC_DFE_`. Alimentado pelos commands `dfe:ingerir` (captura), `dfe:normalizar` (interpreta) e `dfe:conciliar` (compara com o ERP).

> **Uma tabela por família, de propósito.** Os campos não se sobrepõem: NF-e tem emitente/destinatário e valor de mercadoria; CT-e tem tomador entre cinco papéis, origem/destino e as chaves das notas transportadas; NFS-e tem prestador/tomador, ISSQN com alíquota e um município de incidência. Tabela única ficaria quase toda nula e nenhum índice seria seletivo.
>
> Em compensação, as três usam os **mesmos nomes para o que é comum** — `nro_nsu`, `cod_situacao`/`dsc_situacao`, `sig_papel_empresa`, auditoria — o que permite uma listagem unificada por `union all` quando a tela precisar de caixa de entrada única.

> **Não existe nenhuma rota HTTP para esses dados.** `ApiNFE/routes/` não tem nada de DFe — o frontend vai precisar que os endpoints sejam criados na ApiNFE.

> As tabelas existem **somente em homologação (`tst`)**. Ainda não foram instaladas em produção.

## Relacionamento

```mermaid
erDiagram
    DPC_DFE_EMPRESA   ||--o{ DPC_DFE_CURSOR    : "1 por tipo de documento"
    DPC_DFE_CURSOR    ||--o{ DPC_DFE_DOCUMENTO : "bruto capturado"
    DPC_DFE_CURSOR    ||--o{ DPC_DFE_EXECUCAO  : "trilha de ciclos"
    DPC_DFE_EMPRESA   ||--o{ DPC_DFE_NOTA      : "destinataria (NF-e)"
    DPC_DFE_EMPRESA   ||--o{ DPC_DFE_CTE       : "tomadora (CT-e)"
    DPC_DFE_EMPRESA   ||--o{ DPC_DFE_NFSE      : "tomadora (NFS-e)"
    DPC_DFE_EMITENTE  ||--o{ DPC_DFE_NOTA      : "fornecedor"
    DPC_DFE_NOTA      ||--o{ DPC_DFE_EVENTO    : "0..N (FK nullable)"
    DPC_DFE_NOTA      ||--o{ DPC_DFE_MANIFESTACAO : ""
    DPC_DFE_CTE       ||--o{ DPC_DFE_CTE_NFE   : "notas transportadas"
```

**A separação que mais importa para você:** `DPC_DFE_EMPRESA` é **identidade fiscal** (uma linha por CNPJ) e `DPC_DFE_CURSOR` é **estado de leitura** (uma linha por CNPJ **e tipo**). Os três serviços da SEFAZ têm sequências de NSU independentes:

| `cod_tipo_dfe` | Fonte | Serviço | Cobre | Tabela normalizada |
|---|---|---|---|---|
| `NFE` | SEFAZ (SOAP) | `NFeDistribuicaoDFe` | NF-e (55) **e** NFC-e (65) — mesmo fluxo | `DPC_DFE_NOTA` |
| `CTE` | SEFAZ (SOAP) | `CTeDistribuicaoDFe` | CT-e | `DPC_DFE_CTE` |
| `MDFE` | SEFAZ (SOAP) | `MDFeDistribuicaoDFe` | MDF-e | — (fluxo captura; normalização pendente) |
| `NFSE` | **ADN Nacional** (REST/mTLS) | `GET /DFe/{NSU}` | NFS-e do padrão nacional | `DPC_DFE_NFSE` |

**Duas fontes, um motor.** O fluxo `NFSE` não vem da SEFAZ: vem do **ADN — Ambiente de Dados Nacional da NFS-e**, que é REST/JSON com autenticação mútua por certificado. Para o frontend isso é transparente — cursor, backlog, fila do bruto e trilha de execução são as mesmas tabelas. Só duas coisas mudam de comportamento, e estão na armadilha 7.

CF-e SAT não tem distribuição nacional por NSU e segue fora do motor.

## As tabelas que o frontend consome

### `DPC_DFE_NOTA` — a listagem e o detalhe

Uma linha por **empresa + chave**. É **somente NF-e** (e NFC-e, que compartilha o fluxo). CT-e e NFS-e têm tabela própria, mais abaixo.

| Coluna | Tipo | Observação |
|---|---|---|
| `cod_dfe_nota` | NUMBER | PK |
| `cod_dfe_empresa` | NUMBER | FK empresa (destinatária) |
| `cod_dfe_emitente` | NUMBER | FK fornecedor — **nullable** |
| `chave_nf` | VARCHAR2(44) | chave de acesso |
| `nro_nsu` | NUMBER | NSU que gerou/atualizou |
| `dsc_tipo_doc` | VARCHAR2(10) | **`resNFe`** = só resumo · **`procNF`** = XML completo |
| `nro_modelo` | NUMBER | 55 = NF-e |
| `nro_serie` / `nro_nf` | NUMBER | série e número |
| `tipo_nf` | NUMBER | 0 = entrada · 1 = saída (do emitente) |
| `vlr_nota` | NUMBER | valor total |
| `dta_emissao` / `dta_recibo` | DATE | sem hora |
| `nro_protocolo` | VARCHAR2(20) | protocolo de autorização |
| `cod_situacao` | NUMBER | 1 autorizada · 2 denegada · 3 cancelada. **Lê direto, sem olhar evento** — e está certo assim desde 30/09/2026: o cancelamento passou a ser gravado aqui pelo motor, então a tela não precisa derivar nada (ao contrário da manifestação, logo abaixo) |
| `dsc_situacao` | VARCHAR2(20) | texto pronto para exibir |
| `status_manifestacao` | VARCHAR2(1) | ⚠️ **congelada desde 23/09/2026** — `dfe:manifestar` parou de ler e escrever esta coluna (domínio `N/C/X` não comporta os 4 eventos nem sequência). O sinal real de manifestação agora é derivado na leitura, combinando `DPC_DFE_MANIFESTACAO` (o que nós enviamos) + `DPC_DFE_EVENTO` por `chave_nf` (transferência entre filiais) + chegada do `procNF` (a SEFAZ não devolve ao destinatário o evento da própria manifestação — NT 2014.002). Ver `SefazNfeRepository::subqueryManifestacao()`/`subqueryDocCompleto()` na ApiDPC |
| **`status_recebimento`** | VARCHAR2(1) | **`N`** não entrou no ERP · **`S`** já entrou |
| **`seq_nf_erp`** | NUMBER | `mlf_notafiscal.SEQNF` — referência para localizar no ERP |
| **`dta_entrada_erp`** | DATE | quando entrou no ERP; `dta_entrada_erp - dta_emissao` = **atraso de lançamento** |
| **`dta_conciliacao`** | TIMESTAMP | quando foi conferido; **nulo = nunca conferido** |

UK `(cod_dfe_empresa, chave_nf)`.

### `DPC_DFE_EMPRESA` — identidade fiscal

| Coluna | Observação |
|---|---|
| `cod_dfe_empresa` | PK |
| `nro_empresa` | identificador do cofre de certificados. **Não** é chave para o Consinco |
| `num_cnpj` | 14 dígitos, sem máscara, UK |
| `dsc_razao_social` / `sig_uf` / `num_inscr_estadual` | os campos do configJson do sped |
| `status_manifestar` | `N`/`S` — chave-mestra: sem `S` a empresa não manifesta de jeito nenhum, nem pela tela manual. Manifestação só existe para NF-e |
| `status_manif_auto_ciencia` / `status_manif_auto_confirmacao` | `N`/`S`, novas em 23/09/2026 — habilitam SÓ a automação de cada evento (agendador `--auto`); exigem `status_manifestar='S'` junto |
| `dta_inicio_manif_auto_conf` | DATE, nova em 24/09/2026 — segunda trava da Confirmação automática: com a flag em `S` mas esta data nula, a automação não roda. Preenchida, só pega nota com `dta_entrada_erp` posterior à data (decisão de não drenar o backlog anterior por automação); sem `dta_entrada_erp` (despesa do Orçamento, escrituração direta), vale `dta_lancamento_erp` (09/11/2026) |

### `DPC_DFE_CURSOR` — estado de leitura (tela de monitoramento)

`cod_dfe_cursor` (PK) · `cod_dfe_empresa` (FK) · `cod_tipo_dfe` · `status_sincronismo` (`A` ativo · `P` pausado · `B` bloqueado por consumo indevido · `C` certificado inválido) · `nro_ultimo_nsu` · `nro_maximo_nsu` · `dta_ultima_consulta` · `dta_liberado_em` · `cod_ultimo_status` · `dsc_ultimo_motivo`.

UK `(cod_dfe_empresa, cod_tipo_dfe)`. Backlog = `nro_maximo_nsu - nro_ultimo_nsu`.

> **Não ofereça edição de `nro_ultimo_nsu` na tela.** É um token devolvido pela SEFAZ e só pode ser continuado; valor arbitrário retorna `cStat 656` e bloqueia o certificado por 1 hora, atingindo todas as filiais que o compartilham. Reposicionar é operação de linha de comando, com guarda que recusa valor não recebido.

### `DPC_DFE_EMITENTE` — o fornecedor

`cod_dfe_emitente` (PK) · `num_cnpj_cpf` (14, sem máscara, UK) · `dsc_razao_social` · `num_inscr_estadual` · e, desde 13/10/2026, o **grupo no cadastro de pessoas do ERP**: `dsc_grupo_erp` (`ge_pessoa.grupo`), `seq_pessoa_erp` e `dta_conferencia_erp`, gravados pelo `dfe:conciliar`. É deles que sai a **categoria da nota** (ver [Categoria](#categoria-o-grupo-do-emitente-no-cadastro-de-pessoas-do-c5-13102026)).

### `DPC_DFE_EVENTO` — eventos

`cod_dfe_evento` (PK) · `cod_dfe_empresa` · **`cod_dfe_nota` nullable** · `chave_nf` · `cod_tipo_evento` · `dsc_evento` · `nro_seq_evento` · `nro_protocolo` · `cod_status` / `dsc_motivo` (**nulos em evento de MDF-e**) · `dta_evento`.

UK `(chave_nf, cod_tipo_evento, nro_seq_evento)`.

Tipos observados em dado real: `210210` Ciência (26) · `610610` MDF-e autorizado (23) · `210200` Confirmação (1) · `210220` e `210240` previstos.

### `DPC_DFE_CTE` — o frete

Uma linha por **empresa + chave**. UK `(cod_dfe_empresa, chave_cte)`.

O CT-e não tem "emitente e destinatário" como a NF-e: tem **cinco papéis** possíveis, e quem paga é o **tomador**. Por isso os CNPJs das partes ficam na própria linha, sem tabela de emitente — a transportadora aparece como emitente aqui e nunca como fornecedora de mercadoria.

| Coluna | Tipo | Observação |
|---|---|---|
| `cod_dfe_cte` | NUMBER | PK |
| `cod_dfe_empresa` | NUMBER | FK empresa |
| `chave_cte` | VARCHAR2(44) | chave de acesso |
| `nro_nsu` | NUMBER | NSU que gerou/atualizou |
| `dsc_tipo_doc` | VARCHAR2(10) | **`resCTe`** = só resumo · **`procCTe`** = XML completo |
| `nro_modelo` | NUMBER | 57 = CT-e · 67 = CT-e OS |
| `nro_serie` / `nro_cte` | NUMBER | série e número |
| `dta_emissao` | DATE | sem hora |
| `cod_cfop` / `dsc_natureza_oper` | VARCHAR2 | CFOP e natureza da operação |
| `cod_modal` | VARCHAR2(2) | `01` rodoviário · `02` aéreo · `03` aquaviário · `04` ferroviário · `05` dutoviário · `06` multimodal |
| `cod_tipo_servico` | VARCHAR2(1) | `0` normal · `1` subcontratação · `2` redespacho · `3` redespacho intermediário · `4` vinculado a multimodal |
| `cod_tipo_cte` | VARCHAR2(1) | `0` normal · `1` complemento de valor · `2` anulação · `3` substituto |
| `dsc_municipio_ini` / `sig_uf_ini` | VARCHAR2 | origem do trecho |
| `dsc_municipio_fim` / `sig_uf_fim` | VARCHAR2 | destino do trecho |
| `num_cnpj_emitente` / `dsc_razao_emitente` | VARCHAR2 | a transportadora |
| `num_cnpj_remetente` · `_expedidor` · `_recebedor` · `_destinat` | VARCHAR2(14) | os outros quatro papéis — **nulos no resumo** |
| `cod_tomador` | VARCHAR2(1) | quem contratou: `0` remetente · `1` expedidor · `2` recebedor · `3` destinatário · `4` outro |
| **`sig_papel_empresa`** | VARCHAR2(6) | papel da **nossa** empresa: `TOMA` · `REM` · `EXPED` · `RECEB` · `DEST` · `OUTRO`. `TOMA` também quando o tomador é "Outros" (`cod_tomador = 4`) e o CNPJ de `num_cnpj_tomador4` é o **inteiro** da empresa (corrigido em 05/11/2026; antes caía em `OUTRO` e o CT-e ia para "Não tomados") |
| `vlr_prestacao` / `vlr_receber` | NUMBER | valor do serviço e valor a receber |
| `nro_protocolo` | VARCHAR2(20) | protocolo de autorização |
| `cod_situacao` / `dsc_situacao` | NUMBER / VARCHAR2(20) | 1 autorizado · 3 cancelado |

> **`sig_papel_empresa` é o filtro mais útil da tela.** `cod_tomador` diz qual *papel* paga, mas não diz se somos nós — cruzar os cinco CNPJs no frontend seria refazer trabalho já feito na gravação. `TOMA` = frete que a DPC contratou.
>
> Não há colunas de conciliação com o ERP: CT-e não entra em `mlf_notafiscal`.

### `DPC_DFE_CTE_NFE` — quais notas o frete carrega

`cod_dfe_cte_nfe` (PK) · `cod_dfe_cte` (FK) · `chave_nf` (44) · auditoria. UK `(cod_dfe_cte, chave_nf)`.

O elo entre frete e mercadoria, e a razão de existir da captura de CT-e: com ele dá para responder "o que estava neste caminhão" e "quanto custou trazer esta nota". Só o **`procCTe`** traz as chaves — o `resCTe` não tem a lista.

A junção com a NF-e é por chave, e ela pode não estar na base (nota de terceiro, ou emitida fora da janela de retenção) — por isso `left join`:

```sql
select c.chave_cte, c.nro_cte, c.dsc_razao_emitente, c.vlr_prestacao,
       x.chave_nf, n.nro_nf, n.vlr_nota, n.dsc_situacao
  from poseidon.dpc_dfe_cte     c
  join poseidon.dpc_dfe_cte_nfe x on x.cod_dfe_cte = c.cod_dfe_cte
  left join poseidon.dpc_dfe_nota n
         on n.chave_nf        = x.chave_nf
        and n.cod_dfe_empresa = c.cod_dfe_empresa
 where c.cod_dfe_cte = :cod_dfe_cte;
```

### `DPC_DFE_NFSE` — serviço tomado

Uma linha por **empresa + chave**. UK `(cod_dfe_empresa, chave_nfse)`.

| Coluna | Tipo | Observação |
|---|---|---|
| `cod_dfe_nfse` | NUMBER | PK |
| `cod_dfe_empresa` | NUMBER | FK empresa |
| **`chave_nfse`** | **VARCHAR2(50)** | **50 dígitos, não 44** — ver armadilha 7 |
| `nro_nsu` | NUMBER | NSU do ADN |
| `dsc_tipo_doc` | VARCHAR2(10) | `adnNFSe` · `adnDPS` |
| `nro_nfse` | VARCHAR2(15) | número da NFS-e |
| `dta_processamento` | DATE | quando o ADN processou |
| **`dta_competencia`** | DATE | **mês de competência — é o filtro da contabilidade**, não a data de processamento |
| `cod_situacao` / `dsc_situacao` | NUMBER / VARCHAR2(20) | 1 autorizada · 3 cancelada |
| **`sig_papel_empresa`** | VARCHAR2(6) | `TOMA` contratamos · `PREST` prestamos · `INTERM` · `OUTRO` |
| `num_cnpj_cpf_prest` | VARCHAR2(14) | prestador — **pode ser CPF** (autônomo) |
| `dsc_razao_prest` | VARCHAR2(120) | razão social do prestador |
| `num_insc_munic_prest` | VARCHAR2(20) | inscrição municipal |
| `cod_municipio_prest` / `sig_uf_prest` | VARCHAR2 | onde o prestador está |
| `num_cnpj_cpf_toma` / `dsc_razao_toma` | VARCHAR2 | tomador |
| **`cod_municipio_incid`** | VARCHAR2(7) | município onde o ISSQN incide — **nem sempre o do prestador** |
| `dsc_municipio_incid` | VARCHAR2(60) | nome pronto para exibir |
| `cod_trib_nacional` | VARCHAR2(10) | `cTribNac` — código nacional do serviço |
| `cod_trib_municipal` | VARCHAR2(20) | `cTribMun` — código do município |
| `dsc_servico` | VARCHAR2(2000) | descrição livre do serviço |
| `vlr_servico` | NUMBER | valor bruto da prestação (`vServ`) |
| `vlr_base_calculo` | NUMBER | base de cálculo do ISSQN |
| `pct_aliquota` | NUMBER | alíquota aplicada |
| `vlr_issqn` | NUMBER | ISSQN apurado |
| `vlr_retido` | NUMBER | total retido |
| `vlr_liquido` | NUMBER | líquido a pagar |

> **`vlr_servico` e `vlr_liquido` não são o mesmo número, e os dois importam.** O documento traz dois blocos de valor: o bruto do serviço e o apurado do ISSQN (base, alíquota, retenção, líquido). A tela precisa mostrar bruto → retenções → líquido, senão o valor exibido não fecha com o que foi pago.
>
> **Não há colunas de conciliação com o ERP, e isso é intencional.** Verificado no banco: a DPC **não registra NFS-e recebida** como documento fiscal no Consinco — nem em `mlf_notafiscal`, nem no módulo MRL. Confirmado pela área: *"só olhamos na Qive"*. Não há com o que conciliar, e **esta tabela passa a ser o registro**, não uma cópia dele. É a diferença de peso entre esta tela e a de NF-e: aqui ela é a única fonte.

### `DPC_DFE_DOCUMENTO` — o XML para download

`cod_dfe_documento` (PK) · **`cod_dfe_cursor`** (FK, fluxo de origem) · `cod_dfe_empresa` · `nro_nsu` · `dsc_schema` · `dsc_tipo_doc` · **`chave_nf` VARCHAR2(50)** (alargada de 44 para caber a chave de NFS-e) · **`bin_documento` BLOB em gzip** · `status_process` (`P` pendente · `A` andamento · `C` concluído · `E` erro · `I` ignorado) · `qtd_tentativa` · `det_erro` · `dta_recebimento` · `dta_processado`.

UK **`(cod_dfe_cursor, nro_nsu)`** — o NSU é sequencial **por fluxo**, não por empresa.

## A casca comum das telas de documento (ApiDPC)

Desde 02/10/2026 as três telas de documento fiscal — NF-e, CT-e e NFS-e — usam a mesma base na ApiDPC. A família só declara o que é dela:

```mermaid
flowchart LR
    R["routes/api.php<br/>$documentoFiscalRotas(controller, padrao da chave)"] --> C["SefazDocumentoController<br/>index · empresas · colunas · ultima-consulta<br/>chaves · exportar · zip-xml · zip-pdf<br/>enviar-email · detalhe · xml"]
    C --> B["SefazDocumentoRepository<br/>permissao · paginacao · totais · exportacao<br/>XML · ZIP · e-mail · ultima consulta"]
    B --> N["SefazNfeRepository<br/>queryBase · colunas · abas<br/>manifestacao · detalhe · DANFE"]
    B --> T["SefazCteRepository<br/>queryBase · colunas · abas<br/>CCe · desacordo · entrega · DACTE"]
    B --> S["SefazNfseRepository<br/>queryBase · colunas · abas<br/>substituicao · sem PDF"]
```

| Gancho | NF-e | CT-e | NFS-e |
|---|---|---|---|
| `tipoDfe()` | `NFE` — também é a tela em `dpc_dfe_usuario_coluna` (o parâmetro `tela` do cliente é ignorado; o cliente só escolhe a **variante** — `variante=relatorio` grava em `NFE_REL`) | `CTE` / `CTE_REL` | `NFSE` / `NFSE_REL` |
| `mapaDeAbas()` | recebidas/emitidas/transporte/citadas/indefinidas; a primeira é a padrão | tomados (`TOMA`) / não tomados (`REM`,`DEST`,`RECEB`,`EXPED`,`OUTRO`) | tomadas (`TOMA`) / outras (`PREST`,`INTERM`,`OUTRO`) |
| `colunaValor()` / `colunaChave()` | `vlr_nota` / `chave_nf` | `vlr_prestacao` / `chave_cte` | `vlr_servico` / `chave_nfse` |
| `campoOrdemPadrao()` / `colunaDesempate()` | `dta_emissao` / `n.cod_dfe_nota` | `dta_emissao` / `c.cod_dfe_cte` | **`dta_competencia`** / `s.cod_dfe_nfse` |
| período (`de`/`ate`) | emissão | emissão | **competência** — é a data do fechamento contábil e a única indexada (`DPCI_DFE_NFSE_COMPET`) |
| `tiposDocumentoXml()` | `procNF`, `resNFe` (preferido primeiro) | `procCTe` | `adnNFSe` |
| `fonteDoXml()` | padrão: liga `dpc_dfe_documento` por `chave_nf` | **override**: `(cod_dfe_empresa, nro_nsu)` | **override**: `(cod_dfe_empresa, nro_nsu)` |
| `rotuloPdf()` / `renderizaPdf()` | `DANFE`; família sem PDF devolve `null` e as rotas de PDF recusam | `DACTE` (`sped-doc-aux`, só `mod = 57`) | **nenhum na ApiDPC** — o `sped-doc-aux` não desenha DANFSe e a biblioteca que desenha exige PHP 8.1+. O PDF **unitário** existe (aba "Ver DANFSe"), gerado pela **ApiNFE** e chamado direto pelo front — ver "DANFSe" abaixo. ZIP e e-mail ficam sem PDF de NFS-e |
| `metadadosListagem()` | `pode_manifestar`, **`pode_eventos_rtc`** e **`eventos_rtc_ativo`** (card #3486; ver abaixo) | — (CT-e não se manifesta) | — |
| padrão da chave na rota | `[0-9]{44}` | `[0-9]{44}` | **`[0-9]{50}`** |

### 🟡 A chave de `dpc_dfe_documento` só serve para a NF-e

Duas famílias não casam por ela, por motivos diferentes — e **nenhum dos dois dá erro**: o `WHERE` por chave devolve zero, então o download de XML, o ZIP, o e-mail e o PDF sairiam **vazios em silêncio**.

| Família | O que há em `dpc_dfe_documento.chave_nf` | Medido |
|---|---|---|
| NF-e | a chave, com 44 | 100% preenchida — é a única que casa |
| CT-e | **nula** | 100% dos 54.213 `procCTe` (02/10/2026) |
| NFS-e | ~~os 44 primeiros caracteres da chave de 50~~ → **a chave inteira, desde 03/10/2026** | era 100% truncada; corrigido no código e no acervo (10.428) |

Por isso o gancho `fonteDoXml()`, que CT-e e NFS-e sobrescrevem para ligar por **`(cod_dfe_empresa, nro_nsu)`** — par único por documento e preenchido em 100% das linhas nas três famílias.

> ✅ **O truncamento da NFS-e foi corrigido em 03/10/2026** — no código (`DfeDocumentoRepository.php`, `corta` de 44 para 50) e no acervo, pelo ajuste único `2026-10-03_nfse_chave_documento`, que copiou a chave inteira de `dpc_dfe_nfse` sem reprocessar XML. As telas **continuam** ligando por `(cod_dfe_empresa, nro_nsu)` — funciona e não há motivo para mexer —, mas agora a chave também casa.
> [`DfeDocumentoRepository.php:82`](../../../../ApiNFE/app/Repositories/DfeDocumentoRepository.php) —
> `'chave_nf' => $this->corta($doc['chave'] ?? null, 44)`. Conferido numa nota de 02/10/2026: o valor
> gravado é exatamente `substr(chave_nfse, 1, 44)`. **Aberto**, sem urgência: o link por NSU resolve as
> três famílias, e trocar o 44 por 50 faria as notas novas casarem pela chave e as velhas não — o que é
> pior do que o estado atual, a menos que venha com recarga do acervo.

> **Não há índice em `(cod_dfe_empresa, nro_nsu)`** em `dpc_dfe_documento` (o UK é `(cod_dfe_cursor, nro_nsu)`; há um índice só de `cod_dfe_empresa`). Na prática não pesa, porque a consulta entra pela chave da tabela normalizada: medido em 03/10/2026, **1 XML custa 3,7 s na NFS-e, 3,9 s no CT-e e 3,8 s na NF-e** — ou seja, o tempo é da pilha (boot + conexão pelo túnel), não do join. O ZIP de 50 leva 10,5 s (~134 ms/doc). Só uma varredura analítica da tabela inteira sente a falta do índice.

No **front (DPC)** é o mesmo desenho: `src/app/sefaz/documentos/comum/TelaDocumentoFiscal.vue` tem a casca inteira (empresa, abas, busca, período + total, seleção, colunas com visões, exportação, baixar/compartilhar, chips, grade) e a família entrega um `config` mais três slots — `acoes-extras` (o Manifestar da NF-e), `celula` (só os campos listados em `camposComCelula`; o Vue 2.5 não deixa usar slot por coluna) e `modais` (recebem o estado da casca por escopo). `ModalColunas`, `ModalEnviarEmail` e `formatadores.js` também moram em `comum/`. As duas telas seguintes confirmaram que o desenho fecha: **CT-e** (`documentos/cte/`, rota `SefazDocumentosCte`, `cod_menu` 948) e **NFS-e** (`documentos/nfse/`, rota `SefazDocumentosNfse`, `cod_menu` 949), as duas em tst sob Sefaz > Documentos. Cada uma tem só o catálogo de colunas, o decorador e dois modais — nenhuma linha de paginação, busca, exportação ou seleção própria. A NFS-e chegou a zero célula com badge próprio: o único estado que vale cor é a situação, e a casca já a desenha. O CSS da casca fica sob `#tela-documento-fiscal`: precisa ser **id**, porque é a especificidade que faz a cor da linha selecionada vencer a da `vue-good-table`. A NF-e foi comparada pela interface antes e depois (abas, ordenação, busca, filtro com chip, seleção, cor da linha, visões, exportação de 2.190 linhas célula a célula, detalhe) e saiu igual.

**DANFSe da NFS-e (05/10/2026).** A API de geração do DANFSe do ADN foi **suspensa em 03/08/2026** (NT 008 v1.02, de 14/07/2026: a regra passou aos ERPs e sistemas fiscais). Hoje quem quer o PDF desenha. `GET dfe/danfse/{chave}` na **ApiNFE** (`DfeDanfseRepository`, biblioteca `andrevabo/danfse-nacional` v2.0.3) devolve `{error, mensagem, data:{pdf}}` em base64, e a aba **"Ver DANFSe"** do detalhe da NFS-e a chama **direto** (`ENDERECO_APINFE`), como a manifestação — a ApiDPC é PHP 7.2 e a biblioteca pede 8.1+. `rotuloPdf` continua `null` na NFS-e porque ZIP e e-mail passam pela ApiDPC; **lote fica para quando alguém pedir**.

Três decisões medidas, em 5 NFS-e reais contra 4 bibliotecas:

- **A marca d'água vem do banco, nunca do XML.** O XML de nota cancelada traz `cStat=100` — cancelamento é evento. Duas das quatro bibliotecas deduziam do `cStat` e imprimiam nota cancelada como válida. A ApiNFE lê `cod_situacao` e `chave_nfse_substituta` de `dpc_dfe_nfse` e passa a flag: situação 3 + substituta → **SUBSTITUÍDA** (27 notas); situação 3 sem substituta → **CANCELADA** (75). As duas marcas são obrigatórias (NT 008 §2.5.1 e §2.5.2). Conferido no PDF: válida sem marca, cancelada com CANCELADA, substituída com SUBSTITUÍDA, e a nota nova traz a Nota 7 ("NFS-e Subst.").
- **Permissão pela mesma `dpc_dfe_usuario_empresa` da tela, e chave alheia responde igual a inexistente** — quem tenta não descobre se a nota existe.
- **~740 ms por PDF no contêiner** (3× o de uma máquina de desenvolvimento). Por isso o lote não foi junto: o teto de ZIP da ApiDPC (200, calibrado para o DANFE a 262 ms) não serve a esse custo.

⚠️ **Lumen não tem `->where()` na rota.** A 1ª versão da rota usava e **derrubou a ApiNFE inteira** (500 até em `/api/status`), manifestação inclusa; pego no teste local, antes de qualquer deploy. A chave de 50 dígitos é validada no repositório.

**Relatórios Avançados — busca avançada (05/10/2026).** Menu próprio em tst — **Sefaz > Relatórios Avançados** (`cod_menu` 950, agrupador) com **NF-e** (951), **CT-e** (952) e **NFS-e** (953). Rotas `/sefaz/relatorios-avancados/{nfe,cte,nfse}`, names `SefazRelatorioAvancado{Nfe,Cte,Nfse}`.

> ⚠️ Em 03/10/2026 isto nasceu como *a mesma listagem com todas as colunas ligadas*. **O usuário derrubou no dia seguinte**: "os relatórios avançados estão idênticos aos relatórios e bem diferentes dos relatórios avançados da Qive". Ele tinha razão — na Qive o relatório avançado é um **formulário de busca** com modelos salvos, não uma listagem larga. Reescrito em 05/10/2026.

Hoje a mesma casca atende aos dois desenhos, pela chave `modoAvancado` do `config` (ligada em `comum/relatorioAvancado.js`):

| | Tela normal | Relatório Avançado |
|---|---|---|
| Filtros | escondidos num modal | **todos à vista**, no formulário |
| Quando a grade carrega | ao abrir | só no **"Pré-visualizar busca"** |
| Colunas ao abrir | visão Padrão | visão Completo (catálogo inteiro) |
| Preferência de coluna | `NFE`/`CTE`/`NFSE` | `NFE_REL`/`CTE_REL`/`NFSE_REL` (bloco `10_01`) |
| Modelos salvos | — | **filtro e colunas**, nomeados (bloco `11_01`) |
| Lista de chaves colada | — | sim, com contador |

Três decisões que custaram medição:

- **O modelo de filtro guarda o *preset* do período, não as datas.** Um modelo "Conferência Mensal" com *Mês anterior* tem de continuar significando o mês anterior no mês que vem. Só o período personalizado leva datas.
- **Colar chaves abre período e papel sozinho**, e a tela diz que fez isso. Os dois **continuam valendo no servidor** — medido na API: as mesmas 3 chaves de CT-e com papel `DEST`, na aba "tomados", devolvem **zero**. Sem abrir, colar chave daria resultado vazio sem explicação.
- **`tamanhoChave` é do `config`, por família (44/44/50).** A primeira versão assumia 44 para todas e a NFS-e recusava toda chave colada, em silêncio — o contador dizia "0 chaves válidas" e a pessoa concluiria que as notas não existem.

**Filtragem avançada dentro de Documentos (06/10/2026).** O modal de Filtros de NF-e, CT-e e NFS-e tem duas abas — **Filtros** (o de sempre) e **Avançado**, que é o **mesmo painel** do Relatório Avançado (`comum/PainelBuscaAvancada.vue`, extraído da casca). Ao confirmar, a grade busca na hora, como Documentos sempre fez; no Relatório Avançado continua sendo o "Pré-visualizar". Decisões que importam:

- **O painel recebe a casca inteira (`tela`) e nunca busca sozinho.** Ele é uma *vista* do estado da casca; só o botão busca.
- **Os campos da família nas duas abas usam o mesmo rascunho (`form`)**, e o **modelo de filtro lê e grava esse rascunho** — se lesse o filtro já aplicado na tela, salvaria valor velho. Por isso `aplicarModeloFiltro(conteudo, familia)` muta o alvo **no lugar**.
- **Fechar no X sem aplicar restaura** período, papel, busca e chaves (`snapshotModal`): esses controles são os da própria tela e mudam ao vivo, e sem isso a barra mostraria um período que a grade não usa.
- **Chaves valem fora do Relatório Avançado**, com chip "Chaves: N" e `removerFiltro('chaves')`. Colar a 1ª chave abre período ("Todo o período") e papel ("Todos") — remover as chaves **não** os fecha de volta.
- **Lista de chaves vai por POST** (`chamaListagem`): 200 chaves de 44 dígitos são ~9 KB de URL por GET. A API aceita os dois nas três rotas; sem chave, segue GET. *Isso já era um defeito latente no Relatório Avançado desde 05/10.*
- Só **uma aba existe por vez** (`v-if`): `v-show` montaria dois `treeselect` com o mesmo `instanceId`.

Os campos de filtro saíram do `ModalFiltros` para um **`CamposFiltros.vue` por família**, usado nos dois lugares (o modal virou moldura + botões). O painel os desenha pelo slot `campos-filtros`. O `SeletorModelo.vue` (em `comum/`) serve aos dois tipos de modelo e trata o conteúdo como **opaco** — quem monta e aplica é a tela, igual ao servidor.

> ⚠️ Cada rota de relatório usa um componente **próprio** (`{ extends: SefazDocumentosNfe }`), e não o mesmo objeto da tela normal. O `<router-view>` do `App.vue` não tem `:key`: duas rotas com o mesmo componente **reaproveitam a instância**, e ir da tela normal para o relatório pelo menu manteria a `config` da normal. Provado no navegador nos dois sentidos (título, chave e variante trocam; nada vaza entre as duas preferências).

A extração foi validada por um golden test: 37 requisições (listagem, abas, ordenação, busca, filtros, empresas, chaves, exportação, detalhe, XML, DANFE, ZIP, e-mail) capturadas com o código antigo e o novo, iguais campo a campo. Só o PDF varia, e varia também entre duas execuções do código antigo.

## Filtros e estados novos nas telas de Documentos (18–19/11/2026)

> Pedidos do time fiscal (Telegram, grupo "DPC — Sefaz QIVE", 17 e 18/11/2026) mais o desacordo de CT-e. Contratos e regras abaixo **conferidos no código em 24/11/2026**. 🔵 = medido em produção pelo desenvolvimento em 18–19/11 e **não remedido ao documentar**; 🟡 = vem do registro do desenvolvimento e não foi reverificado. A parte da **Gestão de NFe** (Filial múltipla, Manifestação, Top 5) está na [seção própria, mais abaixo](#gestão-de-nfe--filial-múltipla-filtro-de-manifestação-e-comprador-nos-indicadores-18192026).

### ⏳ Estado de implantação em 24/11/2026

Tudo desta seção está só na branch `feature/dfe-documentos-fiscais` (já empurrada ao remoto, convenção do [hub](readme.md#onde-o-código-vive)). **Nenhum PR aberto, nada em `master`, beta ou `production`.**

| Camada | Onde está | Situação |
|---|---|---|
| ApiDPC | commit `2056d6eb` (+ merge `7c472a7c`); o ajuste do Top 5 da Gestão está **só no working tree** | ⏳ **PENDENTE DE IMPLANTAÇÃO EM PRODUÇÃO** |
| DPC | commit `27b81e9ca`; ajustes posteriores (chip de fornecedor com cidade, funil sem seta, legenda em tooltip, "Não conciliada", `comprador` nos indicadores, fonte do KPI) **só no working tree** | ⏳ **PENDENTE** |
| ApiNFE | commits `cab85dd` (desacordo do CT-e) e `f85b21f` (reconferência de regressão) | ⏳ **PENDENTE**. A ApiNFE não tem beta nem CI: o primeiro efeito real é em produção |
| Banco (prd) | 2 views + cadastro do card + acesso dos grupos; parâmetro `dfe_conciliar_dias_regressao`; backfill de 5 notas | ⏳ **PENDENTE** (ver "Reconferência"). 🟡 não consultado no banco em 24/11 (MCP DPC fora do ar); vale o registro de 19/11 ("nada aplicado") e o fato de o código que os usa não estar em produção |

**Ordem de deploy:** ApiDPC antes do DPC. A ApiDPC antiga não conhece os parâmetros novos (`fornecedores`, `filtros_coluna`, `desacordo=A`, `manifestacao`, `nroempresa` em CSV) e responde sem erro, como se não existissem; medido só no `desacordo=A`, que com a API antiga devolve quase tudo. ApiNFE é independente. Produção só pelo PR Master → production do Douglas.

### Filtro de Fornecedor (NF-e, CT-e, NFS-e e Relatórios Avançados)

| | |
|---|---|
| **Onde** | ApiDPC: `GET documentos/{nfe,cte,nfse}/fornecedores` (closure `$documentoFiscalRotas` em `routes/api.php`, `SefazDocumentoController@fornecedores`) e a seção "Filtro de Fornecedor" de `SefazDocumentoRepository`. DPC: `documentos/comum/FiltroFornecedor.vue` + `fornecedores.js`, usados pelo `CamposFiltros.vue` de cada família (modal Filtros, aba Avançado e Relatórios Avançados) |
| **Parâmetro** | `fornecedores`: CSV (ou array) de **`seqpessoa` do C5**, mais o token `SEM_C5`. **POST** quando o texto passa de 1.500 caracteres (`index`, `chaves` e `exportar` aceitam GET e POST). Teto de 3.000 códigos |
| **"Fornecedor" por família** | NF-e = **emitente** (`dpc_dfe_emitente.num_cnpj_cpf`) · NFS-e = **prestador** (`num_cnpj_cpf_prest`) · CT-e = **emitente = transportadora** (`num_cnpj_emitente`). CT-e e NFS-e não têm linha de emitente, então o casamento é **por CNPJ contra `consinco.ge_pessoa`** nas três (raiz `nrocgccpf` como texto, sem zeros à esquerda, + `digcgccpf`; mantém o índice `XIE3IV_CLIENTE`; CPF também casa na forma de 11 dígitos) |
| **Lista** | só pessoas dos grupos **`FORNECEDOR`, `FORNECEDOR CONSUMO` e `PRESTADOR DE SERVIÇOS`** com documento da família nas **empresas liberadas do usuário**. **Filiais da DPC ficam fora** (mesma raiz de CNPJ de `dpc_dfe_empresa`). Mesmo CNPJ em mais de uma pessoa: a ativa e, no empate, a de maior `seqpessoa`. Item: `{id, label, razao, cidade}` (`label` = fantasia, senão razão), ordenado por nome e código |
| **`SEM_C5`** | "Sem cadastro no C5": CNPJ do documento preenchido e **sem nenhuma linha em `ge_pessoa`** (qualquer grupo). A opção só aparece, no topo da lista, se houver documento assim |
| **Semântica** | parâmetro ausente ou vazio = SQL idêntico ao de antes. Presente mas sem nada válido (só lixo, código inexistente) = `AND 1 = 0`, **nunca "tudo"**. Soma por AND com os outros filtros; `SEM_C5` entra em OR com os fornecedores marcados. Nunca amplia permissão (a `queryBase` limita a empresa antes) |
| **Front** | treeselect igual ao da tela Crédito e Débito por Fornecedor: **agrupamento por nome** feito no front (nome com 2+ códigos vira grupo, filhos `código - razão (cidade)`), `valueConsistsOf=LEAF_PRIORITY` (o valor leva só os **códigos**, nunca o nó do grupo). A regra de agrupamento está **copiada** de `compras/relatorios/credito-debito-fornecedor` (não importada): se uma mudar, a outra acompanha. Lista carregada na 1ª abertura do campo, cache de 5 min por tela. Chip: "Fornecedor" (NF-e), "Transportadora" (CT-e), "Prestador" (NFS-e); até 2 nomes, acima "N selecionados" |

🔵 **Medido em prd (19/11/2026):** lista com 637 (NF-e) / 88 (CT-e) / 1.129 (NFS-e) opções, 0,44 a 0,80 s. Filtro de 1 fornecedor 0,05 a 0,16 s; **todos** os fornecedores: NF-e Recebidas 2,55 s (16.677 docs), CT-e Tomados 0,19 s (197.538), NFS-e Tomadas 0,57 s (22.911). `SEM_C5`: NF-e 81, CT-e 9, NFS-e 2.647 documentos, 0,43 a 0,97 s. Página de 25 linhas com 200 fornecedores: 0,47 a 0,94 s. Nunca mais lento que a listagem sem filtro (NF-e Recebidas sem filtro: totais 13,8 s). Sem índice e sem DDL. Conferência cruzada contra SQL independente: contagens iguais nas três famílias. ⚠️ "Selecionar todas" (`/chaves`) com todos os CT-e filtrados levou 92 s: é volume de linhas pelo túnel e vale igual sem o filtro.

### Filtro e ordenação por coluna (menu do funil)

| | |
|---|---|
| **Onde** | ApiDPC: parâmetro `filtros_coluna`, rota `GET\|POST documentos/{nfe,cte,nfse}/valores-coluna`, bloco "Filtro por coluna" de `SefazDocumentoRepository` (`consulta()` = `queryBase` + filtros, usada por `index`, `totais`, `exportar` e `chaves`). DPC: `comum/FiltroColunaPopover.vue` + slot `table-column` de `TelaDocumentoFiscal.vue` |
| **`filtros_coluna`** | JSON (string no GET, objeto no POST; o front usa POST quando há filtro): `{"cod_situacao": {"op": "in", "valores": ["1","3"], "vazias": false}}`. Chave = **campo da allowlist** `colunasFiltraveis()` de cada família (**28 colunas na NF-e, 20 no CT-e, 14 na NFS-e**), nunca SQL. Só `op = "in"` existe; o campo `op` fica para faixa/texto futuros. Teto de 1.000 valores por coluna; coluna numérica só aceita inteiro. **Não filtram:** datas, números, chave, NSU, CLOB |
| **Ignorados** | campo fora da allowlist, `op` diferente de `in` ou filtro sem valor são **ignorados sem erro** e voltam em `filtros_ignorados` no envelope do `index`; a tela avisa |
| **`valores-coluna`** | entrada: parâmetros da listagem + `coluna`, `busca` (contém, sem diferenciar maiúscula) e `limite` (padrão 200, teto 1.000). Saída: `data = {valores: [{valor, qtd}], truncado}`, ordenada pelo valor, `null` primeiro (= "(Vazias)"). **Cascata:** a lista de uma coluna considera todos os filtros do recorte **menos o da própria coluna** (semântica do Excel). Coluna fora da allowlist: `error 1` |
| **NF-e: Manifestação** | a coluna usa os **tokens do modal** (os mesmos da Gestão, ver abaixo) e não tem "vazias" (é o token `SEM_MANIFESTACAO`); token desconhecido = vazio, nunca "tudo" |
| **NF-e: plano B** | `consultaDeValores()` monta um `SELECT` enxuto (sem XML e sem os dois `OUTER APPLY`, que só entram para Manifestação ou quando um filtro ativo os lê); CT-e e NFS-e agrupam a consulta inteira |
| **Ordenação** | **sem mudança na API** (`orderBy` + allowlist `colunasOrdenaveis()`, `NULLS LAST`). No front, **coluna com funil não tem seta nem ordena pelo clique no título**: a ordenação fica no menu (A→Z / Z→A, só se a coluna era `sortable`) e a coluna ordenada ganha um ✓ no cabeçalho. Coluna sem funil segue ordenando pelo cabeçalho |
| **Front** | pesquisa local quando a lista veio inteira; servidor, com debounce de 400 ms, quando veio truncada (aí "Selecionar" vale só para os exibidos). Chips `col:<campo>`; coluna desligada em "Colunas" **mantém o filtro** (aparece no chip). O funil só aparece nas colunas ligadas. Carregamento da lista **dentro do menu**, sem blackmodal (exceção à regra, aprovada) |

🔵 **Medido em prd (19/11/2026), aba padrão, todas as empresas:** NF-e 0,03 a 0,7 s por coluna (razão, CNPJ, natureza e município, truncadas em 200, ~0,3 s); CT-e 0,1 a 2,3 s (2,3 s é a 1ª consulta a frio); NFS-e 0,04 a 0,16 s. **Custo conhecido: a coluna Manifestação da NF-e** — 8,9 s a frio e 3,6 s quente (90 dias); 8,3 s e 1,7 s no período "tudo" (a 1ª rodada chegou a 14,5 s e 26,5 s). O custo é o `OUTER APPLY` do último evento e do documento completo; a lista custa ~1,2× o `totais()` equivalente. **Decisão do Joabe (19/11): aceitar, sem otimizar** e sem item à parte. ⚠️ Mesma causa torna o `totais()` da NF-e lento a frio (período "tudo" + todas as empresas: ~14,5 s), problema anterior e à parte.

### Busca por várias notas separadas por vírgula (só NF-e)

| | |
|---|---|
| **Onde** | ApiDPC: `SefazDocumentoRepository` (`pedacosDaBusca`, `classificarPedacosDaBusca`, `expressaoInEmBlocos`) e `SefazNfeRepository::condicaoBuscaPorLista`. DPC: `nfe/components/Main.vue` liga `config.buscaMultipla`; linha de ajuda e POST na casca. **CT-e e NFS-e não mudam** (a flag não está ligada) |
| **Contrato** | os mesmos parâmetros da busca de sempre (`searchTerm` + escopo), sem parâmetro novo. Separadores: **vírgula, ponto e vírgula e quebra de linha** (espaço **não** separa: a chave do DANFE vem em grupos de 4). Só entra no modo lista com **2 ou mais pedaços**; valor único segue o código antigo, intocado. **POST** quando o termo passa de 1.500 caracteres |
| **Nas 4 opções** | **Número da NF-e**: 1 a 9 dígitos, igualdade (`IN`), zeros à esquerda saem. **Chave de Acesso**: 44 dígitos exatos. **Nome/CNPJ da Empresa** (emitente): CNPJ de 11/14 dígitos por igualdade, 3 a 13 dígitos por trecho, nome com **mínimo de 3 caracteres** por `LIKE` em subselect de `dpc_dfe_emitente`; resultado = união (OU). **Todos os campos**: cada pedaço é classificado (44 = chave, 1–9 = número, 11/14 = CNPJ, com letra = nome; sem trecho de CNPJ, para o número 21296 não casar com CNPJ) e os grupos se unem por OR |
| **Limites** | **teto de 500 valores válidos**, sem repetidos, `IN` em blocos de 1.000 (ORA-01795). Pedaço inválido é **ignorado** e a tela diz quantos; nenhum válido = vazio (`1 = 0`), nunca "tudo". Permissão, empresa, aba, período e demais filtros continuam valendo. O **período não muda sozinho**: só se oferece o link "Ver em todo o período" quando o resultado vem vazio |

🔵 **Medido em prd (18/11/2026):** 500 números, todas as empresas e todo o período, ~1,0 s (o `LIKE` de um valor único: 1,07 s); 500 nomes 0,7 s com subselect (4,2 s na forma direta, por isso o subselect); pior caso (misto, sem período) 1,75 s. Sem DDL. ⚠️ Número de NF se repete entre emitentes (2.902 em prd): a busca por número traz todos, a coluna Emitente diferencia. Razão social com vírgula (12 no cadastro) vira união de pedaços: não perde nota, traz ruído.

### CFOP: lista completa e múltipla escolha (NF-e)

- **Rota:** `GET documentos/nfe/cfops` (`SefazNfeController@cfops`, `SefazNfeRepository::cfops()`); não depende de usuário nem de empresa. Resposta: `data = [{cfop, descricao}]`, ordenada por código.
- **Origem:** `consinco.ge_cfop`, **faixa 1000–7999** (tira os 234 códigos de 3 dígitos de 2002) e **sem filtro de vigência** (38 dos 87 CFOPs usados em notas já estão vencidos; decisão: "todos"), **mais** os CFOPs de `dpc_dfe_nota_item` que a `ge_cfop` não tem, com `descricao` nula (hoje o `5667`).
- **Filtro:** o parâmetro `cfops` da listagem **não mudou** (CSV; a nota entra se tiver ao menos um item com o CFOP). O que mudou foi a **lista do campo**: antes saía só das notas da página carregada. Agora o DPC carrega o catálogo no `created()` do `Main.vue` e o mescla com os CFOPs das linhas e os já selecionados; se a carga falhar, cai na lista das linhas. Vale também nos Relatórios Avançados da NF-e. O chip do filtro aplicado mostra só os códigos.
- 🔵 **Medido (18/11/2026):** 561 opções em prd, ~0,7 s (1,96 s na 1ª chamada, com boot).

### Seletor de empresas, legenda e "Estado no ERP"

Só front (DPC), contrato da API inalterado.

- **Seletor de empresas** (`opcoesEmpresas` em `comum/TelaDocumentoFiscal.vue`): o rótulo passou a **`código - descrição`**, com o código da empresa no C5 (`nro_empresa`), ex.: `1 - MG [66.471.517/0001-77] DPC DISTRIBUIDOR ATACADISTA S/A`. O `id` não mudou. Vale para NF-e, CT-e, NFS-e e Relatórios Avançados.
- **Legenda do Estado no ERP** (`nfe/components/CamposFiltros.vue`, modal Filtros e aba Avançado): cada opção do filtro tem a explicação em tooltip e o **label do campo ganha um ícone ⓘ** com a legenda dos cinco estados (um por linha). Na 1ª versão a legenda era um bloco fixo sob o campo; foi trocada pelo tooltip no working tree (⏳ não commitado). Os textos de Aguardando entrada, Em digitação e Escriturada são os do Sérgio (#7116).
- **Rótulo "Não conciliada":** a opção que era "Ainda não conciliada" passou a **"Não conciliada"** (token `SEM_CONCILIACAO` inalterado = `sig_estado_erp` nulo; 🔵 0 notas em prd em 18/11, filtrar por ele devolve vazio). A **coluna Estado no ERP** da grade e da planilha mostra o **rótulo legível** (Aguardando entrada, Em digitação, Recebida, Escriturada) e, sem estado, "Não conciliada" (antes "-"); o funil da coluna lista os mesmos rótulos e o "(Vazias)" aparece como "Não conciliada" (`filtro.rotuloVazio`). **O filtro continua enviando o código**: só o texto mudou.

### NF-e: nota que regrediu no ERP e reconferência diária (18–19/11/2026)

Origem: NF 1/61617 (empresa 18) aparecia com "Lançamento no ERP" preenchido depois de **desintegrada** do ERP. Causa, no código antes da correção: `pendentes()` nunca reconsultava nota ESCRITURADA e `gravaEstado()` não limpava as datas quando a nota regredia. 🔵 No acervo inteiro eram **5 notas** (98485, 79675, 8856, 96256, 156932); o "381" citado em 17/11 era artefato de uma consulta sem a empresa efetiva das notas `TRANSP`.

**Listagem de NF-e (ApiDPC → DPC).** O `SELECT` traz `num_estado_erp` e `montaLinha()` o devolve (junto do `num_estado_erp_max`, que já existia): **só ganhou chave**, o contrato não quebra. No DPC, regrediu = `num_estado_erp < num_estado_erp_max`: ícone **ⓘ por nota** ao lado da Entrada, com "Esta nota já esteve «X» no ERP e voltou para «Y»", e, quando ela vinha de Escriturada, "A data de lançamento foi apagada; a entrada foi mantida". Cabeçalhos de **Entrada no ERP** e **Lançamento no ERP** ganham ⓘ (propriedade `info` da coluna, opt-in). Sem ícone quando `num_estado_erp` falta.

**Motor (ApiNFE).** [`dfe:conciliar --regressao`](06_operacao-comandos.md) reconsulta as escrituradas recentes e grava as que o ERP desfez:

| | |
|---|---|
| **Comando** | `dfe:conciliar --regressao` (só esta fase: sem emitentes e sem a fila normal); `--dias=N` (0–365; sobrescreve o parâmetro e vale mesmo com ele em 0), `--nota=cod,cod` (notas exatas: backfill e teste), `--forcar` (ignora o disjuntor), mais `--dry-run --debug` e `--empresa=` herdados |
| **Parâmetros** (`DPC_PARAMETRO`) | `dfe_conciliar_dias_regressao` (janela em dias sobre `dta_lancamento_erp`; **default 0 = desligada**, e sem a linha também), `dfe_conciliar_regressao_limite` (teto de notas lidas, 40.000; máx. 200.000), `dfe_conciliar_regressao_disjuntor` (**20** = máximo tolerado por execução). **Não estão em `ddl/03_parametros`**: a ativação é um `INSERT` à parte |
| **Agenda** | **05:48 diário**, `withoutOverlapping(120)`, dentro do `if (DFE_SCHEDULE)` do `Kernel.php`: antes da 1ª Confirmação automática do dia (06:22) |
| **O que grava** | nota com etapa < 3: **apaga `dta_lancamento_erp` e `seq_notamestre_erp`**; a **`dta_entrada_erp` fica congelada** (nem apaga, nem troca: a etapa EM_DIGITACAO traria outra data) e `seq_nf_erp` fica. Assinatura `updated_by = 'DFE RECONFERENCIA'` |
| **Defesas** | **releitura** dos que regrediram antes de gravar (a leitura do lote não é atômica); `UPDATE` **condicional** (`num_estado_erp = 3` e o mesmo `seq_notamestre_erp` lido); **disjuntor**: acima do limiar nada é gravado, `Log::error 'DFe reconferencia: DISJUNTOR'` e saída 1 (causa típica: `dfe_conexao_erp` apontando para um clone). Vale também no `--todas`. `--forcar` depois de olhar a lista |
| **Confirmação automática** | o bloco `auto` de `DfeManifestacaoRepository` passou a exigir **`num_estado_erp = 3`** (escriturada **agora**), além do gatilho comum `num_estado_erp_max >= 3`. O `--chave` manual segue só pelo gatilho comum. 🔵 Efeito medido em prd (19/11): 357 candidatas antes e depois, nenhuma sai |

🔵 **Medido em 19/11/2026:** dry-run em prd, janela de 365 dias (teto 40.000): exatamente as 5 notas, disjuntor sem disparar; **24 s para 20.080 notas e 43 s para 40.000**. Janela de 30 dias: 4 regressões (as 3 do plano com lançamento + uma em trânsito que já não regredia no dry-run seguinte). **`RELANCADA` é frequente**: 29 notas em 30 dias e 64 em 365 (`seqnota` do `rf_notamestre` diferente do gravado; o `UPDATE` só troca a referência, inofensivo). ⚠️ **Incidente de teste (homolog):** num probe de rollback o driver confirmou um `UPDATE` (o `SELECT` dentro da transação comita) e a nota 8856 ficou com `updated_by = 'PROBE ROLLBACK'` por minutos; restaurada e conferida. Teste de escrita só com guarda que bloqueia a escrita.

⏳ **PENDENTE DE IMPLANTAÇÃO EM PRODUÇÃO**, nesta ordem (scripts em `.claude/.work-items/nfe-desintegrada-erp-lancamento-preenchido/{sql,prd}`, **ainda não em `scripts/` do hub nem no [catálogo](09_catalogo-scripts.md)**):

1. Deploy da ApiNFE com o código novo (sem ele a linha de parâmetro não faz nada).
2. Dry-run em prd: `dfe:conciliar --regressao --dias=365 --dry-run --debug` (esperado: as 5 notas, disjuntor quieto).
3. **Foto + backfill** das 5 notas (`prd/gerar_foto_backfill.php` gera a foto JSON e o `desfazer_backfill_*.sql`; **regerar imediatamente antes**: a de 19/11 10:44 envelhece). Decisão de 19/11: **a NF 55/3041957 (empresa 1) fica fora**.
4. **Ativar:** `sql/02_ativar_reconferencia_dbeaver.sql` (insere `dfe_conciliar_dias_regressao = 30`; só INSERE, nunca atualiza); desfazer em `02_desativar_...`. Registrar no `HANDOFF.md` do motor.
5. **Card "NF-e regrediu confirmada"** na tela inicial: duas views `poseidon.dpcv_kpi_nfe_regrediu_conf_det` e `..._conf` (`01_card_regressao_views_dbeaver.sql`, detalhe antes do total) e o cadastro **pela tela** (Administração > Sistemas > DPC Aplicativos > Cards Dashboard; o DML do plano B não foi testado). Universo: NF-e modelo 55 autorizada com `num_estado_erp_max = 3`, `num_estado_erp < 3` e **última** manifestação = 210200 (mesma regra da coluna da tela; não usa `status_manifestacao`). Acesso: habilitações 42 (T.I), 141 (CONTABIL) e 361 (FISCAL), liberando primeiro só a 42; quem ganha acesso precisa sair e entrar. 🔵 0 linhas hoje em prd; depois do backfill, 3 (79675, 8856, 96256).

### CT-e: estado intermediário do desacordo e erro após a SEFAZ aceitar (17–19/11/2026)

Origem: em 17/11 a SEFAZ **aceitou** o evento 610110 (protocolo 332260267906059) e a tela mostrou "Erro ao enviar" (HTTP 500).

- **Causa (ApiNFE).** 🔵 Em produção (container `apinfe-app`, `dkstable00`), o log do dia nasce `root:root 644` (criado pelo `schedule` como root) e o PHP-FPM (`www-data`) não grava: o Monolog lança, e o `Log::info`/`Log::error` do controller derrubava a resposta **depois** do aceite. **A permissão do log não foi corrigida** (pedido ao Douglas, aberto): o mesmo risco vale para `DfeManifestacaoController` (manifestação manual ao tomar 656, cancelamento de pedido em massa), fora desta correção.
- **Correção (ApiNFE, `DfeCteDesacordoController` + `DfeCteDesacordoRepository`).** `logSeguro()` (log em try/catch, nunca derruba); `respondeEnvio()` concentra **tudo o que vem depois da SEFAZ** e **nunca lança**: aceite com falha ao gravar a trilha responde sucesso (`error 0`) com o protocolo e o aviso "anote o protocolo e não reenvie"; mensagem de sucesso neutra (a confirmação final vem pela distribuição). **cStat 631** (duplicidade de evento) vira "A SEFAZ informa que este desacordo já existe… Não reenvie". `detalheDesacordo($chave)` devolve `origem` (evento|trilha), protocolo, data, usuário, e a validação dá a mensagem "Desacordo já enviado em … por USUÁRIO (protocolo N)". Contrato da resposta inalterado (`error`, `sucesso`, `mensagem`, `cStat`, `xMotivo`, `nProt`), sem DDL. 🟡 A regra do 631 foi registrada pelo desenvolvimento como **MOC CT-e 4.00 (fev/2023), regra N16, p. 55, portal `cte.fazenda.gov.br`**; não reverificada ao documentar (a tabela da NF-e, `573`, não vale para CT-e).
- **Estado derivado na listagem (ApiDPC, `SefazCteRepository`).** `LEFT JOIN` agregado sobre `poseidon.dpc_dfe_cte_desacordo` (`status_envio = 'E'`, por `chave_cte`). Campos novos: **`situacao_desacordo`** (`S` o evento 610110 já voltou pela distribuição · `A` enviado por nós e o evento **ainda não voltou** = AGUARDANDO SEFAZ · `N` nada), `dta_envio_desacordo`, `nro_protocolo_desacordo`, `usuario_desacordo`. `tem_desacordo` **não mudou** (só o evento). Os três estados particionam o conjunto. Os campos novos não são ordenáveis.
- **Filtro `desacordo`:** `S` (evento), `A` (trilha `E` sem evento), `N` (nem um, nem outro); outro valor é ignorado. No DPC: opção "Aguardando SEFAZ" no filtro, chip, rótulo na exportação e **badge âmbar AGUARDANDO SEFAZ** com tooltip (data/hora, "há N h", usuário, protocolo, aviso de que pode levar horas ou mais de um dia). Falha de rede/500/timeout no modal vira "resultado incerto" (alerta âmbar, notificação `warn`, sem a palavra "erro"): recarrega a grade na hora e de novo após ~10 s. DPC novo com API antiga cai em `tem_desacordo`.
- 🔵 **Medido (18–19/11/2026):** latência do envio até o evento voltar: **mediana 2,9 h, p90 16,4 h, máx. 30,8 h** (o primeiro caso real ficou 2 h 49 min em estado intermediário). Em prd, aba "tomados", 20 empresas: `S` = 13, `A` = 0, `N` = 197.541, soma 197.554 = total sem filtro; custo da consulta +3% a +5,6% (dentro do critério de 10%). Sem alerta automático para desacordo preso há mais de 48 h (decisão P1).
- ⚠️ **Na beta, o front do DPC fala com a ApiNFE de produção** (`apinfe.beta.dpcnet.com.br` é DNS curinga para o IP da produção): **nunca enviar desacordo real por ali**.
- ⏳ **PENDENTE DE IMPLANTAÇÃO EM PRODUÇÃO:** deploy da ApiNFE (é ela que tira o 500) e da ApiDPC/DPC. O `ddl/05_desacordo_cte` (tabela da trilha) já existia.

## Gestão de NFe — categoria, comprador e devolução × CRM (06/10/2026, categoria reescrita em 13/10/2026)

Tela **Sefaz > Gestão de NFe** (`/sefaz/documentos-fiscais`; ApiDPC `SefazDocumentosFiscaisRepository`). Seis pedidos da equipe fiscal, e o que a medição achou em cada um.

### Só notas autorizadas, e por que a Gestão mostra nota que Documentos não mostra (12/11/2026)

- **Só autorizadas.** `condAutorizada()` = `NVL(cod_situacao, 1) = 1`, aplicada em `queryBase()` (lista, exportação, cards, painel de tempo) e em `wherePermissaoBase()` (donut, tempo, top 5 de compradores, alertas), os dois pontos por onde passa toda consulta de nota da tela. Antes, nota cancelada (`cod_situacao = 3`) aparecia em tudo: em outubro eram 195 pendentes, e no recorte da filial 1 (print da equipe) 72 de 9.871. Domínio em produção: 1 AUTORIZADA, 3 CANCELADA, nulo. **Nulo continua visível** de propósito: 48 `procNF` com XML completo sem situação gravada (falha de normalização, não cancelamento). `compradores()` (dropdown) e o download de XML/DANFE por chave ficaram de fora. ApiDPC `a4575845` (alpha em 12/11; produção pendente de PR).
- **O alerta "canceladas após captura" foi removido (12/11/2026).** Usava `cod_situacao IN (101, 135, 110)`, que não existem na base (o domínio é 1/3), então nunca disparou; e com a tela só de autorizadas, contar cancelada a contradiria. Saíram a consulta e a chave da resposta (`alertas` e o ramo `sem_permissao`) na ApiDPC `da9fceef`, e o card no DPC `a4dc3ceba`. Sobram os alertas de prazo (`fora_prazo`) e de manifestação Desconhecida. PRs para `master`: ApiDPC #1107 e DPC #1334 (API antes do front); alpha em dia nos dois.
- **Por que uma nota aparece na Gestão e não em Documentos:** a tela de Documentos separa por **aba de papel** (`mapaDeAbas`: Recebidas = `DEST`, Emitidas, Transporte = `TRANSP`, Citadas, Indefinidas) e a aba padrão é "Recebidas". A Gestão **não filtra papel**: só tira o CNPJ do emitente igual ao da empresa e a cópia TRANSP duplicada. Caso real, NF 208 (Mercado Nova Opção, `procNF`, autorizada): papel `TRANSP` na empresa 1, destinatário (CNPJ 21895144000123) que **não é empresa DPC**, sem registro em `rf_notamestre`/`mlf_*`; aparece na Gestão como pendente e, em Documentos, só na aba **Transporte**. Em produção a Gestão traz 68.351 notas `TRANSP` pendentes (68.299 com destinatário externo, a maioria categoria "Nota própria"). **Decisão do Joabe: não mudar**; esconder as de transporte esvaziaria "Nota própria" e mudaria todos os números do painel. **SUPERADO no mesmo dia (12/11/2026): a equipe fiscal pediu e a mudança foi feita, ver a seção abaixo.**

### Só notas em que a DPC é a destinatária (12/11/2026)

Pedido da equipe fiscal, depois da explicação da NF 208: *"nessa tela de gestão, vamos considerar apenas quando a DPC estiver relacionada como destinatário da nota fiscal"*. A Gestão é a tela de quem cobra o **lançamento no ERP**, e só a destinatária lança; nota em que a empresa só transporta nunca entra no ERP e ficava pendente para sempre.

- **Regra:** `condDestinataria()` = `(n.sig_papel_empresa = 'DEST' OR de.num_cnpj = n.num_cnpj_cpf_dest)`, em `queryBase()` e `wherePermissaoBase()` (os mesmos dois pontos de `condAutorizada()`). O segundo ramo mantém a cópia `TRANSP` de nota destinada a **outra empresa DPC**: a `joinEmpresaEfetiva` a remapeia para a destinatária, e então a DPC é, sim, a destinatária (9 notas). `DEST` com CNPJ destinatário nulo (90, resumos) continua: o papel manda. Domínio de papel em produção: só `DEST` (94.192 autorizadas) e `TRANSP` (68.868).
- **Efeito medido em produção (só SELECT), filial 1, 01 a 31/10/2026:** total 9.799 → 3.091; **pendentes 7.484 → 776**; valor pendente R$ 53,8 mi → R$ 42,3 mi; "Nota própria" 6.718 → 9; compras 427, devolução 257, sem classificação 57, suprimentos 26. As "registradas no ERP" (2.315) não mudam (são todas `DEST`). Em todo o acervo, dos ~74 mil pendentes da Gestão, 68.432 eram `TRANSP` com destinatário externo.
- **Consequência a saber:** a categoria "Notas próprias – DPC" quase some da Gestão, porque eram as vendas da própria DPC em que a empresa 1 aparecia só como transportadora. Essas notas continuam visíveis em **Documentos > aba Transporte**.
- ApiDPC `f75f4634` (feature), alpha `b4dda03d`, **beta** `b7c63af5` (cherry-pick dos 3 commits da Gestão: autorizadas, alerta, destinatária). **Em produção desde 13/11/2026 13:49** (ApiDPC #1115 → #1116, DPC #1334 → #1340; deploys `43437006761` e `43437015209` ok em `stable00` e `stable02`).
- **Teste em produção (13/11, dentro do container `apidpc-php-1`, só leitura):** filial 1, outubro: total 3.091, registradas 2.324, **pendentes 767**, valor pendente R$ 40,3 mi, 0 canceladas, 0 `TRANSP` com destinatário externo, NF 208 fora; card = lista = donut = painel de tempo (767); categorias: compras 418, devolução 257, sem classificação 57, suprimentos 26, próprias 9; alertas só `fora_prazo` (159) e `manifestacao_desconhecida` (3). DANFE: as NF 76875 e 77093 (BIC) saem com PDF, e uma amostra de 149 notas deu 0 falhas (antes ~23%).

### Gestão de NFe — Filial múltipla, filtro de Manifestação e comprador nos indicadores (18–19/11/2026)

> Estado de implantação: ⏳ **PENDENTE DE IMPLANTAÇÃO EM PRODUÇÃO** (ver a tabela em [Filtros e estados novos nas telas de Documentos](#-estado-de-implantação-em-24112026)). Filial e Manifestação estão **commitadas** na branch (ApiDPC `2056d6eb`, DPC `27b81e9ca`); o **Top 5 só de pendentes** e o **`comprador` nos indicadores** estão **só no working tree** (não commitados). **Ordem: ApiDPC antes do DPC.**

**Filial com múltipla escolha.** O parâmetro continua **`nroempresa`** e agora aceita **um valor, CSV (`"17,20"`) ou array**, nos **dois pontos** por onde passa toda consulta da tela: `queryBase()` (lista, exportação, cards) e `wherePermissaoBase()` (donut, tempo, Top 5, alertas). `empresasDoFiltro()` cruza com as empresas permitidas e **nunca amplia o acesso**: vazio, ausente ou nada numérico = sem filtro (`abc` e `""` não dão ORA-01722); só empresas sem acesso = zero (`1=0`); mistura = só as permitidas. No DPC, o select virou **treeselect múltiplo** (`filtros.empresas`, `empresasParam()` = CSV nos três GETs: `indicadores`, lista e `exportar`), em **uma linha de 34 px** (a altura real dos campos da barra; o comentário antigo que dizia 37 px está errado) e com `limitText` "+ N". 🔵 **Conferido em prd (18/11/2026, usuário com 27 empresas, outubro):** com `17,20` o total (1.719) e os pendentes (242) são a soma das duas filiais isoladas, em todos os painéis, e `17,20,22` = 3.808; `indicadores` leva 1,0 a 2,1 s com 1 a 3 filiais e 1,9 s com 19, **sem piora com o `IN`**.

**Filtro geral de Manifestação.** Parâmetro **`manifestacao`** (CSV ou array) com **6 tokens**, os mesmos da tela de NF-e: `210210` (Ciência), `210200` (Confirmação), `210220` (Desconhecimento), `210240` (Operação não Realizada), `MANIFESTADA` ("Qive (manifestada fora do módulo)": o XML completo chegou sem evento nosso) e `SEM_MANIFESTACAO`. Múltiplo = OR; token desconhecido = vazio (`1 = 0`), nunca "tudo"; **nota em fila de pedido em massa conta como "Sem manifestação"**. **Regra única** com a tela de NF-e: `SefazNfeRepository::condicaoFiltroManifestacao()`, para o mesmo token nunca significar duas coisas. Vale para **todos** os painéis (cards, donut, tempo, Top 5, alertas, lista, exportação); o front manda o parâmetro em `indicadores`, lista e `exportar`. Sem o filtro o SQL é **idêntico byte a byte** ao de antes.

- **Custo, por que o `OUTER APPLY` é sob demanda.** A manifestação é a "última" entre duas fontes (`subqueryManifestacao`) e custa 2 a 3 buscas por índice **por nota**; os KPIs varrem o período inteiro. O lateral só entra com o filtro, e o `doc` (XML completo) só com `SEM_MANIFESTACAO` ou `MANIFESTADA`. Lateral e não subconsulta escalar no `WHERE`: a correlação com `UNION ALL` + `FETCH FIRST` o Oracle pode recusar (ORA-00904), como já ocorreu com a `casCategoria`.
- 🔵 **Medido em prd (18–19/11/2026), `/indicadores` inteiro (8 SQL), 1 mês × todas as filiais:** sem filtro 1,1 a 1,4 s; **1 opção 1,5 a 2,1 s** (~1,3× a 1,5×); **os 6 tokens** (equivale a "sem filtro") 5,99 s a frio e 3,11 s na repetição. **3 meses × todas as filiais:** sem filtro 3,7 s; 1 opção 6,1 a 6,5 s; 6 tokens **26 a 28 s**. Filial 1, 1 mês: 0,9 a 1,3 s. **Decisão do Joabe (19/11): aceitar como está**, sem plano B (limitar o período, um lateral por requisição ou coluna materializada). Uso real = 1 a 3 opções.

**Comprador nos indicadores e Top 5 só de pendentes** (⏳ working tree). 
- O filtro **Comprador** já valia na lista e na exportação, mas o front **não o mandava em `indicadores`**: cards e painéis seguiam mostrando o universo todo, e ninguém via porque a lista filtrava. O DPC passou a enviar `comprador` também em `buscarIndicadores()`; a ApiDPC já o aplicava em `wherePermissaoBase()` (comprador **do emitente**, `seq_comprador_erp`, entre a filial e a manifestação na ordem dos bindings).
- **Corrige a ressalva da seção "Comprador: o do fornecedor"** (acima): o painel **"Pendências por comprador (Top 5)"** agora conta **só pendentes**, com o critério do donut e do painel por tempo (`NVL(n.num_estado_erp, 0) < 3` + `wherePermissaoPendentes`). Antes usava `wherePermissaoBase` sem esse filtro e contava **todas** as notas capturadas do período: 🔵 uma usuária via 895 no painel contra 219 pendentes no card.
- Ajuste visual do mesmo arquivo: valor em reais dos KPIs deixa de vazar pela borda do card (fonte acompanha a janela, com `calc()` e `vw`, nunca `min()`/`max()`, que o LibSass do DPC não aceita).

### Categoria: o grupo do emitente no cadastro de pessoas do C5 (13/10/2026)

> **Regra do time fiscal, em vigor desde 13/10/2026.** Substitui a categoria por CFOP/escrituração descrita nas duas seções seguintes, que ficam como registro do que foi medido e **derrubado**.

| Aba | O emitente da nota, no C5 (`consinco.ge_pessoa.grupo`), é… |
|---|---|
| Compras | `FORNECEDOR` — fornecedor de mercadoria para **revenda** |
| Suprimentos | `FORNECEDOR CONSUMO` — fornecedor de **consumo** |
| Devolução | `CLIENTE` (a tela traz a NF de venda referenciada no XML e o atendimento do CRM) |
| Sem classificação | CNPJ **não encontrado** — e, por decisão do usuário, também o achado em **outro grupo** (`PRESTADOR DE SERVIÇOS`, `CONTATO`, `REPRESENTANTE`…), que o fiscal corrige no C5 se for engano |
| Próprias | raiz do CNPJ do emitente = a da empresa que recebeu: **continua sendo o primeiro ramo** (o fiscal não tratou desse caso) |

**Como funciona.** O `dfe:conciliar` ganhou uma etapa 0 que, para cada emitente, procura o CNPJ em `ge_pessoa` (conexão `dfe_conexao_erp`, a de produção) e grava o grupo em `dpc_dfe_emitente`. Cadência: nunca conferido → na hora; **não achado** → reconfere após 1 dia (pode ter sido cadastrado); achado → após 7 dias. A busca compara `nrocgccpf` como **texto** e `digcgccpf` como número, o que usa o índice `XIE3IV_CLIENTE` (~0,2 s por lote de 300); montar o CNPJ com `lpad()` derrubaria o índice. O `CASE` da ApiDPC lê a coluna — **não** junta o Consinco, porque roda no `WHERE` de contagens, filtros e permissão por aba, e a homolog tem um clone defasado do ERP. Nota recém-capturada pode ficar uns minutos em Sem Classificação até o próximo ciclo.

**Medido em 13/10/2026** nos 1.097 emitentes das 9.658 notas recebidas: 853 `CLIENTE` (3.880 notas), 163 `FORNECEDOR` (5.432), 49 `FORNECEDOR CONSUMO` (240), 27 `PRESTADOR DE SERVIÇOS` (88), 1 `CONTATO` (14), **4 não encontrados**. **Nenhum CNPJ cai em dois grupos.** `maf_fornecedor.tipfornecedor` (D/S/I) **não** serve: é tipo para tributação, não revenda × consumo.

**Efeito** (regra nova × categoria anterior, nota a nota): **651 de 9.658 mudam de aba.** Nas **pendentes**, Sem Classificação cai de 239 para **22**. Contagem por aba na tela (ApiDPC local sobre a homolog, usuário com todas as abas): Devolução 575 · Compras 493 · Próprias 127 · Suprimentos 38 · Sem classificação 22 — e a exportação de cada aba bate com o donut. As ~60 notas que o ERP escriturou como devolução mas cujo emitente é fornecedor (FARMAX, Falcon…) passam a Compras/Suprimentos: **manda o cadastro**, decisão do usuário.

- ⚠️ **Premissa a confirmar com o fiscal:** que o "Grupo" do cadastro de pessoas é o campo que eles consultam. Os nomes batem (revenda: indústrias e distribuidoras; consumo: serralheria, informática, fundação), mas é inferência dos dados.
- ✅ **126 notas com papel `TRANSP`** (a DPC como transportadora) apareciam na Filial errada e caíam **todas em Compras**. **Resolvido em 13/10/2026** pela empresa efetiva da nota (seção "Empresa efetiva", logo abaixo).
- ⚠️ Emitente cadastrado com o grupo errado (ex.: Dunax Lubrificantes e Vitta Pane, hoje `PRESTADOR DE SERVIÇOS`) vai para Sem Classificação: o ajuste é no C5.
- O `CASE` é o mesmo da permissão por aba (`filtroAbas`): quem só tem uma aba passa a ver o que a regra nova manda.
- A **categoria "prevista"** (selo tracejado, legenda, sufixo "(prevista)" no Excel) **deixou de existir**: a categoria já não depende da escrituração. A coluna **CFOP (XML)** ficou só como informação; ganhou a coluna **Grupo no C5** (e no Excel e no modal), e o tooltip diz o motivo pelo cadastro.
- **Devolução:** a NF de venda e o atendimento (seção "Devolução × NF de venda × atendimento do CRM") passaram a aparecer também no **modal** da nota.

### Categoria por CFOP: o ERP só classifica depois da escrituração (🔴 superado em 13/10/2026)

> 🔴 **Superado.** Esta era a regra até 12/10/2026; o texto fica como registro do que foi medido.

A categoria é um `CASE` sobre `cod_cfop_erp` e `dsc_ocorr_dev_erp`, que o `dfe:conciliar` grava **só para nota ESCRITURADA**. Medido: **0 de 1.191 pendentes** tinham esses campos; 8.342 de 8.342 escrituradas tinham. Toda pendente caía em "Sem Classificação" **por construção**, e as abas Compras / Devolução / Suprimentos apareciam vazias para quem trabalha justamente as pendentes.

Solução: **prever pelo XML enquanto o ERP não deu o dele**, e o valor do ERP **sempre vence** depois (`cod_cfop_erp IS NULL` é a condição da previsão). A linha ganha `categoria_prevista = 'S'` e a tela a desenha em itálico tracejado.

| Categoria | Regra da previsão | Acerto medido | Estado |
|---|---|---|---|
| Devolução | `cod_finalidade = 4` **e** emitente fora do grupo (raiz do CNPJ ≠ `SUBSTR(de.num_cnpj,1,8)`) | **1.293 de 1.298 (99,6%)** | 🟢 medido |
| Compras | `cod_cfop_xml` mapeado para entrada: 5→1, 6→2, 7→3, e `101/105/106/401/403`→`102` (o `106` entrou em 07/10/2026: 6106 → 2102 em 38 de 38) | **4.675 de 4.736 (98,7%)** | 🟢 medido |
| Suprimentos | **só por CFOP específico** do XML: `5104, 5656, 5929, 6108, 6404` (`CFOPS_XML_SUPRIMENTOS`, desde 07/10/2026) | **80 de 80 (100%)** nas escrituradas — 5104, 6108 e 6404 com amostra pequena (7, 2, 1) | 🟢 medido |
| Suprimentos, em geral | **não dá para prever** | 53% do que o ERP chama de Suprimentos aparece como Compras (o CFOP 5102 serve aos dois) | 🔴 derrubado |

- **`finNFe = 4` sozinho erra.** De **filial do grupo** é *transferência* (CFOP 2209), que o ERP **não** classifica: 1.754 notas. A regra exige emitente externo. **0 falsos positivos** nas 2.060 que o ERP deixa sem classificação.
- **Suprimentos:** o XML de uma compra para revenda e o de uma para consumo trazem o mesmo CFOP 5102. A diferença é decisão de quem escritura. Na tela essas notas aparecem como **Compras** até escrituradas (133 das 252 escrituradas como Suprimentos).
- **Efeito nas pendentes** (medido na cópia): Devolução 1 → **547**, Compras 0 → **447**, Sem Classificação 349. Com as regras de CFOP de 07/10/2026: Compras **+4** (6106) e Suprimentos **0 → 18**.

### Por que uma nota ficava em Sem Classificação, pelo CFOP (07/10/2026, 🔴 superado em 13/10/2026)

> 🔴 **Superado.** A afirmação de que "a categoria vem do CFOP, não do fornecedor" **deixou de valer**: o fiscal respondeu que a categoria vem do cadastro do emitente no C5 (seção acima).

**A categoria vem do CFOP da nota — não do fornecedor nem do comprador.** Ter o fornecedor cadastrado, com comprador vinculado, não classifica nada: o comprador só nasce na escrituração, e a categoria olha a natureza da operação. Caso que originou a pergunta: NF 512935 da BDF Nívea (empresa 17), único item *INDUSTRIAL PALLET CHEP BRASIL*, **CFOP 6949** ("outra saída não especificada"). O ERP também deixa esse CFOP em Sem Classificação: **50 de 50** no histórico (entra como 2920/2949). O comportamento estava certo; faltava a tela dizer por quê.

O que mais cai em Sem Classificação, medido nas 250 pendentes (sem filtro de data) e conferido contra as escrituradas:

| CFOP do XML | Pendentes | O que o ERP faz no histórico | Situação |
|---|---:|---|---|
| 6209 (devolução de transferência) | 69 | Sem Classificação em 1.756 de 1.758 | 🟢 correto continuar |
| 6949 / 6920 / 6910 / 6923 / 5910 (pallet, vasilhame, bonificação) | 47 | Sem Classificação (50/50, 139/139, 72 de 74, 4/4, 1/1) | 🟢 correto continuar |
| 5405 | 13 | Suprimentos 38 · Compras 10 | 🟡 ambíguo (79%/21%): **não prevemos** |
| 2152 (a própria DPC emitindo entrada, `tpNF = 0`) | 53 | **nenhuma escriturada** para comparar | 🟡 sem histórico: **não prevemos** |
| 1949, 2949, 2202, 1415, 1920, 2209, 1102, 2102, 6916 | ~44 | sem histórico escriturado | 🟡 sem histórico |
| resumo sem item (`resNFe`) | 101 no acervo | — | sem CFOP: só depois que o XML completo chegar |
| 6106 → Compras · 5656/5929/5104/6108/6404 → Suprimentos | 22 | Compras 38/38 · Suprimentos 80/80 | 🟢 passaram a ser **previstos** |

A tela agora mostra a coluna **CFOP (XML)** e, no selo de Sem Classificação, o texto do motivo: o CFOP com a descrição (`consinco.ge_cfop`) e o **histórico medido** do ERP para aquele CFOP (`cfop_xml_historico`, uma consulta agrupada por página) — nunca um texto escrito à mão por CFOP, para não envelhecer. O Excel ganhou três colunas: CFOP do XML, Natureza do CFOP e Por que sem classificação. Custo medido: 0,18 s por página.
- O `CASE` é o mesmo da permissão por aba (`filtroAbas`): quem só tem a aba Compras passa a ver as pendentes **previstas** como Compras. Coerente, mas é mudança de alcance.
- Depende de `dpc_dfe_nota.cod_cfop_xml` (bloco `12_01`) preenchida pela ApiNFE e pelo ajuste `2026-10-06_nota_cfop_xml`.

### Quatro pedidos de 07/10/2026 (colunas, manifestação, aba própria, Excel numérico)

**Colunas separadas.** A grade traz **NF-e**, **Chave de acesso**, **Emitente** e **CNPJ** em colunas próprias (antes eram duas colunas de texto com quebra de linha); o Excel já saía separado.

**Coluna Manifestação** (antes de Status), com a **mesma regra e os mesmos rótulos da tela de NF-e**: o tipo do último evento; **Na fila (pedido N)** se a nota espera num pedido em massa; **QIVE** se o XML completo já chegou sem evento nosso (manifestada fora do módulo — a SEFAZ nunca devolve ao destinatário o tipo do próprio evento); senão **Sem manifestação**. A regra é `SefazNfeRepository::subqueryManifestacao()`/`subqueryDocCompleto()`, agora `public static` para as duas telas não divergirem. O `OUTER APPLY` só entra na **lista e na exportação** (`queryBase(..., $comManifestacao)`), nunca nos KPIs; medido: contagem 0,10 s com e sem ele.

**Aba "Notas próprias - DPC"** (categoria `PROPRIAS`). Emitente com a **raiz do CNPJ igual à da empresa receptora** (`SUBSTR(chave,7,8) = SUBSTR(de.num_cnpj,1,8)`, vale 66.471.517; a lista já exclui o mesmo CNPJ de 14 dígitos). **Exclusiva:** é o **primeiro** ramo do `CASE`, então essas notas saem de Compras, Devolução, Suprimentos e Sem Classificação — inclusive as já escrituradas (3.990; as 2.186 com CFOP do ERP 2152 eram contadas como Compras). **"Todas" continua com tudo.** Medido: 136 pendentes; nenhuma nota de outro emitente cai nela. É uma aba como as outras: **precisa ser concedida** em Sefaz > Parâmetros, e `dpc_dfe_usuario_aba` tem uma CHECK com lista fechada, então **qualquer aba nova exige DDL** (`14_01`) e quem não recebe a permissão deixa de ver essas notas em qualquer aba. O ajuste único libera aos usuários que já têm Sem Classificação.

**Excel numérico nas telas de documento (NF-e, CT-e, NFS-e e Relatório Avançado).** A planilha lia o texto da grade ("R$ 15.656,12") e o time apagava o "R$" para somar. Agora valor, alíquota, peso e quantidade saem como **número** (`config.camposNumericos`, montado por `montaCamposNumericos()`); nulo vira célula vazia, não "-"; datas, CNPJ, CFOP e códigos continuam texto; a grade na tela não muda. ⚠️ **Armadilha medida:** o `xlsx` 0.9.13 só registra formatos **embutidos** do Excel — um formato como `#,##0.000` (peso) vira `numFmtId="undefined"` no `styles.xml` e o arquivo fica inválido (o Excel pede para "reparar"). Por isso só há `#,##0.00` e `#,##0`; o peso fica no formato Geral, que mostra todos os dígitos. No CT-e, `qtd_nfe` sobrescreve o próprio campo com o texto formatado, então o número cru vive em `qtd_nfe_num`.

### Comprador: o do fornecedor no cadastro do C5 (13/10/2026)

> **Pedido do time fiscal.** Só exibir o comprador quando o CNPJ do emitente está no C5 **como fornecedor** e tem um **comprador relacionado**. Em devolução de cliente não faz sentido mostrar o comprador do item devolvido: pode confundir, e uma nota tem itens da carteira de vários compradores. **Substitui** o comprador do item de maior valor, descrito na seção "Comprador: o filtro nunca teve o que filtrar" (🔴 superada nesse ponto).

- **De onde vem:** `consinco.maf_fornecdivisao` (`nrodivisao = 1`, Atacado) → `seqcomprador` → `max_comprador`, com `maf_fornecedor.statusgeral = 'A'` e comprador ativo. É o mesmo critério da view `DPCV_COMPRADORFORNECEDOR` do próprio C5. `maf_fornecdivisaocomprador` está vazia e não serve.
- **Onde fica:** `dpc_dfe_emitente.seq_comprador_erp` e `dsc_comprador_erp` (VARCHAR2 40), gravados pelo `dfe:conciliar` na mesma etapa que grava o grupo. **Só** para grupo `FORNECEDOR` ou `FORNECEDOR CONSUMO`; qualquer outro grupo grava nulo (e apaga o que ficou se o grupo mudou). As telas leem o emitente: Gestão de NFe (`SefazDocumentosFiscaisRepository`: lista, filtro, `compradores()` e o Top 5) e a tela NF-e (`SefazNfeRepository`: coluna e ordenação).
- **Filiais da própria DPC ficam sem comprador**, decisão do usuário. Três delas estão no C5 com grupo `FORNECEDOR` (CNPJ `...2030`, `...2897`, `...2978`: 2.195 notas), então o grupo sozinho não bastava: `completaComComprador()` pula quem tem a raiz de CNPJ de uma empresa do módulo (a mesma regra da aba Próprias).
- **Medido em 13/10/2026 (homolog):** 170 emitentes com comprador (160 `FORNECEDOR` + 10 `FORNECEDOR CONSUMO`), **3.394 notas**; os outros 39 `FORNECEDOR CONSUMO` não têm comprador no C5. Nenhum comprador inativo.
- **Efeito:** nas notas `FORNECEDOR` o comprador do item e o do fornecedor **diferiam em 46%** (2.319 de 5.080), então a mudança troca o comprador exibido em quase metade delas. O comprador agora existe **desde a captura** (antes só depois da escrituração), e por isso saiu o aviso "o comprador só é conhecido depois da escrituração" e a exceção que, com comprador escolhido, tirava o recorte "só pendentes". Devolução, Próprias e Sem classificação ficam sempre vazios.
- **Rótulo:** a coluna passou a se chamar "Comprador do fornecedor" (Gestão de NFe, modal e tela NF-e).
- As colunas `seq_comprador_erp`/`dsc_comprador_erp` de `dpc_dfe_nota` (comprador do item) **continuam sendo gravadas pelo `detalheEscrituracao()`, mas não são mais lidas por tela nenhuma**. Não foram removidas.
- 🔴 **Superado em 19/11/2026** (⏳ só no working tree, não commitado; ver [Gestão — comprador nos indicadores](#gestão-de-nfe--filial-múltipla-filtro-de-manifestação-e-comprador-nos-indicadores-18192026)): o painel "Pendências por comprador (Top 5)" **não filtrava por pendente**, apesar do título, e contava todas as notas do recorte que têm comprador (o `$where2` de pendentes era montado e não usado). Agora conta só as pendentes.
- ⚠️ A **produção** precisa das 2 colunas novas (`ddl/01_estrutura_motor`, só com ordem explícita) antes do deploy da ApiDPC: sem elas a lista dá ORA-00904.

### Empresa efetiva da nota: quando a DPC é só a transportadora (13/10/2026)

O DistDFe entrega o documento a **qualquer CNPJ que apareça nele**. Quando a DPC aparece só como **transportadora** (`sig_papel_empresa = 'TRANSP'`), `cod_dfe_empresa` é a empresa que **capturou**, não aquela contra a qual a nota foi emitida. Caso que levou ao ajuste: NF 859042 (ALPARGATAS, R$ 108.592,20), capturada pela 17 e emitida contra a **18**; o fiscal a via na Filial 17.

- **Medido:** 126 notas `TRANSP`, todas capturadas pela 17, destinadas à **18 (76)** e à **20 (50)**. Todas pendentes e nenhuma escriturada, porque a conciliação procurava no ERP pela empresa 17 e a entrada foi feita na 18/20: **pendências falsas**, "Aguardando entrada" para sempre. Ao conciliar pela empresa certa, as 126 vieram `ESCRITURADA`. A empresa 18 não tem captura própria (0 notas capturadas); as 50 da 20 já tinham cópia própria como `DEST`.
- **Regra (empresa efetiva):** para `TRANSP`, é a empresa cujo `num_cnpj` é o `num_cnpj_cpf_dest` do XML; nos demais papéis é `cod_dfe_empresa` (nas notas `DEST` o destinatário já é quem capturou).
- **Onde vale:** (1) **ApiDPC, Gestão de NFe**: `joinEmpresaEfetiva()` troca as 8 junções de `dpc_dfe_empresa de`, então filtro de Filial, permissão, limiar de alerta e a coluna "Empresa (DPC)" seguem a empresa efetiva de uma vez; `condNaoDuplicataTransp()` esconde a cópia `TRANSP` quando a empresa efetiva já tem a cópia `DEST` (as 50 da 20, sem apagar nada). (2) **ApiNFE, `dfe:conciliar`**: `empresaEfetivaSql()` em `pendentes()`, para procurar a nota no ERP pela empresa certa (a opção `--empresa=` também filtra pela efetiva).
- **O que não mudou, de propósito:** `cod_dfe_empresa` e o papel da nota. A aba **Transporte** da tela NF-e depende de `cod_dfe_empresa` ser a que capturou, e a manifestação só atua em `DEST`.
- **Efeito medido (ApiDPC local sobre a homolog):** a Filial 17 perdeu as 126 (6.187 → 6.061 capturadas); a 18 passou a ter 76; a 20 ficou em 1.499, sem duplicata (1.374 linhas, 1.374 chaves distintas na lista). A NF 859042 aparece só na 18.
- **Sem DDL e sem script de dados.**

### DANFE com o EAN do produto (13/10/2026)

Pedido da logística: o DANFE da Qive mostra o EAN sob cada produto e isso facilita a identificação na conferência; o nosso não mostrava. Basta o número, sem código de barras.

- **Onde:** `ApiDPC/app/Support/DanfeComEan.php`, subclasse de `\NFePHP\DA\NFe\Danfe`, usada por `SefazNfeRepository::renderizaPdf()` (o ponto único do DANFE da Gestão de NFe e do ZIP de PDFs). A biblioteca (`m-galdino/sped-doc-aux`) é dependência do Composer e o `vendor` não é versionado, então **não se edita a biblioteca**.
- **Como:** sobrescreve só `pDescricaoProduto()`, o texto que a biblioteca usa para **medir** a altura da linha e para **desenhar**; a linha a mais repagina sozinha. Insere `EAN: <número>` logo após o nome do produto (antes de FCI e das linhas de ST).
- **Regra:** usa `cEAN` (o GTIN comercial, que a Qive rotula "Comercial"); só mostra se for 8 a 14 dígitos. Item `SEM GTIN` (ou vazio) não ganha linha.
- **Custo:** a nota fica mais longa. Medido: 16 itens, de 1 para 2 páginas; 300 itens, de 7 para 11.
- **Fora do escopo:** os DANFEs da **ApiNFE** (`DaRepository::emitirDanfe`, `NotaFiscalController`) têm cópia própria da biblioteca e não mudaram.
- 🔄 **Atualização de 16/12/2026 (card #3486):** quando a nota traz os grupos da Reforma Tributária, o DANFE sai por outro caminho (`DanfeRtcComEan`, espelho do `sped-da` em `app/Support/SpedDa/`) nas **duas** APIs, e na ApiNFE esse caminho **também imprime o EAN**. A nota sem os grupos da Reforma segue pelo DANFE clássico, como descrito acima. Ver [15 §4](15_reforma-tributaria-card-3486.md#4-frente-b--danfe-com-os-impostos-da-reforma-nt-2026010-v110).

### DANFE que quebrava com "<" na informação complementar (12/11/2026)

- **Sintoma:** DANFE não sai para parte das notas (log de produção `DANFE: falha ao renderizar o XML completo`, `DOMDocument::loadXML(): StartTag: invalid element name in Entity`). Exemplos NF 76875 e 77093 (BIC AMAZONIA SA).
- **Causa:** `Danfe::pAnfavea()` (biblioteca, `Danfe.php:810`, chamada para o `infCpl` da nota e para o `infAdProd` de cada item) trata **todo `<`** como começo de um bloco XML do padrão ANFAVEA (montadoras) e lê com `loadXML()`. Texto livre como `---- > Pedido SUPPLOG-SP: 1505031 < ---- ===== > Nosso Pedido: 525003 SO < =====` faz o `loadXML` recusar; o Laravel converte o warning em `ErrorException`; `renderizaPdf()` captura e devolve `null`. O XML guarda `&amp;gt;`/`&amp;lt;`, a biblioteca decodifica e o `<` chega cru.
- **Alcance (amostra de 0,4% das NF-e completas em prd, 12/11):** 158 de 696 (23%), ~37 mil das 162 mil, de mais de um emitente (na amostra, DRL Distribuidor Atacadista; a BIC não caiu nela).
- **Correção:** `DanfeComEan::pAnfavea()` chama o pai com um `set_error_handler` local e, em qualquer `\Throwable`, **devolve o texto como veio**. Texto sem `<` ou ANFAVEA válido passa pelo pai igual a antes (551 notas comparadas, 0 diferenças; nova amostra de 700, 0 falhas). Sem log por nota. A DANFE é gerada na hora, então vale para todas as notas sem reprocesso. ApiDPC `4f18bae7`, PR #1110 (master) e #1111 (Master → production).

### Comprador: o filtro nunca teve o que filtrar (🔴 comprador do item, superado em 13/10/2026)

> 🔴 **Superado** quanto a *de onde vem* o comprador: hoje é o do fornecedor (seção acima). O resto, o select preenchido por `GET documentos-fiscais/compradores`, continua valendo.

`compradoresList` era declarada vazia e **nunca preenchida** — o select só tinha "Todos". Além disso o comprador também só nasce na escrituração (0 de 1.191 pendentes). Agora `GET documentos-fiscais/compradores` preenche a lista (8 compradores no acervo), e **com um comprador escolhido a lista não corta em "só pendentes"** — senão nunca devolveria nada. A tela avisa; os cartões e números das abas continuam contando todas as pendências.

> 🔴 **Prever o comprador não vale a pena:** pelo histórico do fornecedor o acerto é de **61%** (um fornecedor atende vários compradores). Decisão: não prever, mostrar "—".

### Devolução × NF de venda × atendimento do CRM

`dsc_nfe_referenciada` (VARCHAR2 500, várias chaves separadas por vírgula) guarda a `refNFe` da devolução. Da chave: CNPJ do emitente = posições 7–20, série 23–25, número 26–34. O CRM: **`consinco.dpc_atendimentonf`** (`nf` VARCHAR2 sem zeros à esquerda, `seriedocto` e `nroempresa` NUMBER, índice em `nf`, 0,02 s). **Não usar a view `dpcv_atd_atendimentos`: ~6 s por busca.**

- Casa por **empresa + série + número** (o número repete entre emitentes); a empresa vem do CNPJ da NF referenciada via `consinco.ge_empresa`. **Uma consulta por página**, só para linhas de Devolução.
- Conexão = parâmetro `dfe_conexao_erp` (o mesmo do `dfe:conciliar`); se esta API não tem a conexão configurada, cai na do módulo. **Falha do CRM nunca derruba a lista** (log + coluna "—").
- Exemplo do usuário conferido na produção: devolução NF 2581 → venda **2116906** → atendimento **2376180** (empresa 17, série 55). ✔
- ⚠️ **Nem toda devolução tem atendimento por este caminho:** das pendentes de venda de filial DPC, **45% casam com um atendimento, 13% com vários, 41% com nenhum**. Contradiz "toda devolução tem atendimento" — a tela mostra "—", não esconde.
- ⚠️ **A homolog está defasada** para o CRM: último atendimento 2.357.532 no clone × 2.381.694 na produção; o 2376180 **só existe na produção**. A ApiDPC da alpha só tem a conexão de teste, então lá o atendimento só aparece se existir no clone.

### Outros dois, sem mistério

- **Botão XML falhava** (`Erro ao baixar XML`): o SQL antigo ligava `dpc_dfe_documento` a `dpc_dfe_nota` por `d.cod_dfe_nota`, coluna que a tabela de documentos **não tem** (`ORA-00904`, HTTP 500). E a cópia **não conferia a empresa do usuário**. Agora delega a `SefazNfeRepository::xml`, que lê por `chave_nf` só das empresas liberadas. Nota só com resumo (`resNFe`) desabilita XML e DANFE com explicação.
- **Exportar Excel:** `GET documentos-fiscais/exportar` — mesmo filtro e ordem da grade, sem paginação, **teto de 20.000 linhas** (a tela avisa se cortar; confirma acima de 5.000).

## Eventos RTC e Relatório por item na tela de NF-e (card #3486, 16/12/2026)

> Detalhe, travas e o que não foi testado: [15_reforma-tributaria-card-3486.md](15_reforma-tributaria-card-3486.md). Aqui, só o que a tela consome.

**Metadados da listagem.** `SefazNfeRepository::metadadosListagem()` devolve, além de `pode_manifestar`, **`pode_eventos_rtc`** (o usuário tem a permissão `EVENTO_RTC`, vinda de `PERMISSOES_VALIDAS` da ApiDPC) e **`eventos_rtc_ativo`** (a trava global `dfe_evento_rtc_ativo` está em `S`). O botão só aparece com o primeiro (`pode_eventos_rtc`). O segundo viaja para a tela poder avisar "envio desligado" (comentário no código); 🟡 hoje o front lê só `pode_eventos_rtc`, e quem recusa com a trava em `N` é o servidor da ApiNFE.

**Botão "Eventos RTC"** (`nfe/Main.vue`): `v-if="acoes.metadados.pode_eventos_rtc === true"`, habilitado com **exatamente uma** nota selecionada. Abre `ModalEventoRtc.vue` (abas **Enviar evento** e **Histórico**; `ModalConfirmarEventoRtc.vue` pede a confirmação) e `HistoricoEventosRtc.vue`. O `ModalDetalheNota.vue` ganhou o bloco "Eventos RTC enviados pela DPC".

**Esse modal fala direto com a ApiNFE, não com a ApiDPC.** Rotas do grupo `dfe` da ApiNFE (token em query string, resposta com `mensagem`):

| Rota | Método | Para quê |
|---|---|---|
| `dfe/evento-rtc/nota/{chave}` | GET | catálogo de eventos elegíveis para aquela nota e o histórico. **Não** exige a trava global, para a tela poder explicar por que está desligada |
| `dfe/evento-rtc/enviar` | POST | valida, reserva a sequência, assina, envia e grava o retorno |
| `dfe/evento-rtc/cancelar` | POST | cancela um evento aceito (110001) |

Ordem das recusas no servidor: usuário → trava global → coerência de ambiente → permissão `EVENTO_RTC` e chave da empresa → validação no XSD → certificado → reserva → SEFAZ → grava o resultado.

**Relatório Avançado, visão Nota ou Item.** Seletor no Relatório Avançado de NF-e (`:key="visao"` remonta a casca). A visão Item é outra família de rotas na **ApiDPC**, grupo `sefaz/documentos/nfe-item`: `/` (listagem), `/empresas`, `/fornecedores`, `/colunas` (GET e POST), `/ultima-consulta`, `/exportar`, `/valores-coluna`, `/modelos` (+ `/{id}`, POST e `/excluir`) e `/cfops`. Configuração no front (`configItem` em `Main.vue`): `idTela: "sefaz-nfe-item"`, `endpoint: "/documentos/nfe-item"`, tela `NFE_ITEM` (colunas guardadas como `NFE_ITEM_REL`), arquivo `nfe-item-sefaz-relatorio.xlsx`.

Limites que a tela espelha da API (`modoItem.js` e `SefazNfeItemRepository`): **recorte obrigatório de até 31 dias, ou lista de chaves**, e **exportação de até 5.000 linhas** (env `SEFAZ_ITEM_MAX_DIAS_PERIODO` e `SEFAZ_ITEM_MAX_LINHAS_EXPORTACAO`). Sem a DDL do card (`ddl-a/` e `ddl-c/`, **não aplicadas**), salvar colunas e modelos na visão Item falha com `ORA-02290`.

## Queries de partida

**Listagem com conciliação**

```sql
select n.cod_dfe_nota, n.chave_nf, n.nro_nf, n.nro_serie, n.dta_emissao,
       n.vlr_nota, n.dsc_situacao, n.dsc_tipo_doc,
       -- manifestacao NAO se le de n.status_manifestacao (congelada desde 23/09/2026) -
       -- ver SefazNfeRepository::subqueryManifestacao()/subqueryDocCompleto() para o OUTER APPLY real
       n.status_recebimento, n.seq_nf_erp, n.dta_entrada_erp, n.dta_conciliacao,
       em.num_cnpj_cpf, em.dsc_razao_social,
       e.nro_empresa,
       (select count(*) from poseidon.dpc_dfe_evento v
         where v.cod_dfe_nota = n.cod_dfe_nota) as qtd_evento
  from poseidon.dpc_dfe_nota n
  join poseidon.dpc_dfe_empresa e  on e.cod_dfe_empresa  = n.cod_dfe_empresa
  left join poseidon.dpc_dfe_emitente em on em.cod_dfe_emitente = n.cod_dfe_emitente
 where e.nro_empresa = :empresa
   and n.dta_emissao >= :de
   and n.dta_emissao <  :ate + 1
 order by n.dta_emissao desc, n.nro_nf desc;
```

**Painel de fluxos** (tela de monitoramento)

```sql
select e.nro_empresa, e.num_cnpj, c.cod_tipo_dfe, c.status_sincronismo,
       c.nro_ultimo_nsu, c.nro_maximo_nsu,
       c.nro_maximo_nsu - c.nro_ultimo_nsu as atraso,
       c.dta_ultima_consulta, c.dta_liberado_em, c.dsc_ultimo_motivo
  from poseidon.dpc_dfe_cursor  c
  join poseidon.dpc_dfe_empresa e on e.cod_dfe_empresa = c.cod_dfe_empresa
 order by atraso desc;
```

**Eventos da nota** — pelas duas pontas, porque o evento pode estar órfão:

```sql
select cod_tipo_evento, dsc_evento, nro_seq_evento, nro_protocolo,
       cod_status, dsc_motivo, dta_evento
  from poseidon.dpc_dfe_evento
 where cod_dfe_nota = :cod_dfe_nota
    or chave_nf     = :chave_nf
 order by dta_evento;
```

**XML para download** — o mais recente da chave, preferindo o completo. Serve para as três famílias: a chave é única entre elas, e o `order by` só precisa saber quais tipos são "completos":

```sql
select cod_dfe_documento, dsc_tipo_doc, nro_nsu
  from poseidon.dpc_dfe_documento
 where chave_nf = :chave
 order by case when dsc_tipo_doc in ('procNF','procCTe','adnNFSe') then 0 else 1 end,
          nro_nsu desc;
```

O endpoint precisa fazer `gzdecode()` no BLOB antes de devolver. Em PHP a leitura é direta — o driver `oci8` entrega string.

**Caixa de entrada unificada** — quando a tela quiser as três famílias na mesma lista, o `union all` fica no banco, não no frontend. Só os campos comuns:

```sql
select 'NFE'  as familia, n.chave_nf as chave, n.nro_nf as numero,
       n.dta_emissao as data, n.vlr_nota as valor,
       n.dsc_situacao, null as papel, n.cod_dfe_empresa
  from poseidon.dpc_dfe_nota n
 where n.cod_dfe_empresa = :emp
union all
select 'CTE', c.chave_cte, c.nro_cte, c.dta_emissao, c.vlr_prestacao,
       c.dsc_situacao, c.sig_papel_empresa, c.cod_dfe_empresa
  from poseidon.dpc_dfe_cte c
 where c.cod_dfe_empresa = :emp
union all
select 'NFSE', s.chave_nfse, to_number(s.nro_nfse), s.dta_competencia, s.vlr_servico,
       s.dsc_situacao, s.sig_papel_empresa, s.cod_dfe_empresa
  from poseidon.dpc_dfe_nfse s
 where s.cod_dfe_empresa = :emp;
```

> Repita o filtro **dentro de cada braço** do `union all`, como acima. Filtrar por fora materializa as três tabelas inteiras antes de descartar.

**NFS-e por competência e papel** — a consulta que a contabilidade pede:

```sql
select s.chave_nfse, s.nro_nfse, s.dta_competencia, s.dsc_razao_prest,
       s.dsc_municipio_incid, s.vlr_servico, s.vlr_issqn, s.vlr_retido,
       s.vlr_liquido, s.dsc_situacao
  from poseidon.dpc_dfe_nfse    s
  join poseidon.dpc_dfe_empresa e on e.cod_dfe_empresa = s.cod_dfe_empresa
 where e.nro_empresa       = :empresa
   and s.sig_papel_empresa = 'TOMA'
   and s.dta_competencia  >= :de
   and s.dta_competencia  <  :ate + 1
 order by s.dta_competencia desc, s.vlr_servico desc;
```

## Oito armadilhas

**1. Nota pode ser só resumo.** `dsc_tipo_doc = 'resNFe'` significa que só o resumo chegou. Quando o `procNFe` chega, a **mesma linha** é atualizada para `procNF` (promoção). Só o `procNF` tem valor fiscal e XML completo — a UI deve deixar claro qual dos dois está ali.

**2. Evento órfão não é "aguardando a nota".** `cod_dfe_nota` nulo é o caso comum, e boa parte **nunca** vai ter nota nesta base: o `NFeDistribuicaoDFe` entrega documentos *de interesse*, o que inclui eventos sobre notas que **a própria empresa emitiu** — e essas vivem no ERP. Verificado em dois CNPJs (empresas 1 e 30): **todos** os 100 eventos capturados têm o CNPJ da própria empresa dentro da `chave_nf`.

> Separe por `substr(chave_nf, 7, 14) = e.num_cnpj` (posições 7–20 são o CNPJ do emitente): igual = evento de nota própria, nunca religa; diferente = nota de terceiro, ainda pode chegar. Não exiba os primeiros como pendência — o `dfe:monitorar` já faz essa distinção.

**3. `status_recebimento = 'N'` não é erro.** A nota chega da SEFAZ na emissão e é lançada no ERP dias depois. Combine com `dta_conciliacao`: **nulo** = nunca conferida; **preenchida com `N`** = conferida e realmente ainda não recebida — essa é a lista que a contabilidade quer ver.

> `seq_nf_erp` guarda **`SEQNF`**, não `SEQNOTAFISCAL` — conferido em dado real que `SEQNOTAFISCAL` vem nulo. E é uma **referência**, não chave: a PK de `mlf_notafiscal` é composta e o índice de `SEQNF` não é único. Para deep link na tela do ERP, confirme qual chave ela aceita.

**4. O XML está em gzip.** `bin_documento` não é texto.

**5. CNPJ sem máscara.** `num_cnpj`, `num_cnpj_cpf` e `chave_nf` são só dígitos. Formatação é da tela.

**6. `dta_emissao` é DATE sem hora.** Filtro por período com `>= :de and < :ate + 1`, senão o último dia se perde. Na NFS-e o campo equivalente para filtro é **`dta_competencia`**, não `dta_processamento` — o ADN pode entregar hoje uma nota de competência de meses atrás (o primeiro documento real capturado é de out/2022).

**7. A chave da NFS-e tem 50 caracteres, não 44.** Um `varchar(44)` no frontend, ou uma máscara de exibição feita para chave de NF-e, trunca em silêncio. `DPC_DFE_NOTA.chave_nf` e `DPC_DFE_CTE.chave_cte` seguem com 44, que é o correto para elas — e o padrão da rota da NFS-e na ApiDPC é `[0-9]{50}`, não `[0-9]{44}`.

> ✅ `DPC_DFE_DOCUMENTO.chave_nf` foi alargada para 50, e **desde 03/10/2026 o dado também tem 50**. Até ali o código da ingestão cortava em 44 e as 10.428 `adnNFSe` estavam truncadas; o código foi corrigido e o acervo, refeito por um `MERGE` a partir de `dpc_dfe_nfse.chave_nfse`. Ligar documento e NFS-e pela chave volta a funcionar — `(cod_dfe_empresa, nro_nsu)` continua valendo.

> Ainda no fluxo `NFSE`, **`nro_maximo_nsu` fica nulo**. O ADN não informa o total de documentos — o sinal de fim é a resposta "nenhum documento localizado". Logo `nro_maximo_nsu - nro_ultimo_nsu` é **nulo, não zero**, e a coluna de backlog do painel deve mostrar `-` em vez de calcular. Zero ali seria número inventado.

**8. `sig_papel_empresa` existe porque a DPC está nos dois lados.** A empresa 3 é transportadora e **emite** CT-e e NFS-e; as demais **tomam**. Sem filtrar o papel, a tela de "serviços contratados" mostra também o que a própria DPC vendeu, e o total deixa de significar despesa. Precedência aplicada na gravação: quando a empresa é as duas coisas no mesmo documento, vale **`TOMA`** — o caso de uso que motivou o projeto é o serviço tomado.

## Estado das estruturas

Todas as tabelas existem **somente em homologação (`tst`)**. Nada foi instalado em produção.

| Estrutura | Situação |
|---|---|
| NF-e — `nota`, `emitente`, `evento`, `manifestacao` | instalada e com dado real |
| CT-e — `dpc_dfe_cte`, `dpc_dfe_cte_nfe` | instaladas (`alter_v5`) |
| NFS-e — `dpc_dfe_nfse` | **instalada** (`alter_v6`, 20/08/2026) e **com dado real** |
| Fluxo `NFSE` no cursor + `chave_nf` com 50 | aplicados no mesmo `alter_v6` |

Todas as três famílias estão fechadas ponta a ponta. A NFS-e foi validada com
captura real do ADN em produção, nas duas empresas livres da Qive: **39
documentos capturados, 37 NFS-e normalizadas, 0 erros**, todas com a empresa como
**tomador**. Os 2 restantes são `adnEvento` — tipo sem parser ainda, marcados
`IGNORADO` e reprocessáveis.

### Cobertura medida do ADN (20/08/2026)

Medido nas duas empresas que a Qive não atende — a **900** (ALL CARS) e a **30**
(filial MS). É o número que a decisão sobre a Qive pedia, com dado em vez de
estimativa:

| IBGE | Município | UF | Notas | Prestadores | Valor |
|---|---|---|---|---|---|
| 5002704 | Campo Grande | MS | 9 | 3 | R$ 354.940,25 |
| 3113404 | Caratinga | MG | 9 | 3 | R$ 678,00 |
| 3106200 | Belo Horizonte | MG | 8 | 6 | R$ 5.401,90 |
| 3505708 | Barueri | SP | 3 | 1 | R$ 3,00 |
| 5003702 | Dourados | MS | 2 | 1 | R$ 7.450,36 |
| 3170107 | Uberaba | MG | 2 | 1 | R$ 245,05 |
| 3202454 | Ibatiba | ES | 1 | 1 | R$ 10.857,00 |
| 3205309 | Vitória | ES | 1 | 1 | R$ 150,00 |
| 3130903 | Inhapim | MG | 1 | 1 | R$ 209,00 |
| 2919207 | Lauro de Freitas | BA | 1 | 1 | R$ 50,00 |

**10 municípios · 5 UFs · 37 notas · R$ 379.984,56 · 37 de 37 como tomador.**

Três coisas que essa medição mostra e que valem para quem for montar a tela:

1. **Município pequeno aparece.** Inhapim, Ibatiba, Caratinga e Lauro de Freitas
   não são capitais. A adesão ao padrão nacional não está restrita a cidade grande.
2. **A profundidade do histórico varia por CNPJ.** A ALL CARS trouxe competência
   de **out/2024**; a empresa 30 começa em **mar/2026**. O ADN guarda histórico —
   bem mais que os 90 dias da SEFAZ — mas não o mesmo intervalo para todos. A tela
   não pode assumir janela fixa.
3. **A ordem de grandeza depende do perfil da empresa.** A empresa 30 tem uma nota
   de R$ 92 mil (transportadora) ao lado de outra de R$ 1,00 (benefícios). Formatação
   de valor e ordenação precisam suportar as duas pontas.

> `coberturaPorMunicipio()` agrupa pelo **código do IBGE**, nunca pelo nome. O
> mesmo 3106200 chegou como `BELO HORIZONTE` e `Belo Horizonte`, e 3113404 como
> `Caratinga` nas duas empresas — a grafia é digitada por quem emite, e agrupar por
> ela contava o município duas vezes, inflando exatamente o número que sustenta a
> decisão.

### Massa de teste (medição de 19/08/2026, antes do `alter_v6`)

| Tabela | Linhas |
|---|---|
| `dpc_dfe_empresa` | 14 |
| `dpc_dfe_cursor` | 42 (14 `NFE` + 14 `CTE` + 14 `MDFE`; 2 fluxos ativos — empresas 30 e 900) |
| `dpc_dfe_documento` | 166 |
| `dpc_dfe_nota` | 30 (8 ALL CARS + 22 empresa 30; **10 conciliadas com o ERP**) |
| `dpc_dfe_emitente` | 22 |
| `dpc_dfe_evento` | 128 (118 órfãos, quase todos de notas próprias) |
| `dpc_dfe_manifestacao` | 0 |

As 8 notas da ALL CARS são a massa mais útil para montar tela: valores de R$ 17,80 a R$ 1.752,00, séries 0/1/11/890, de 1 a 4 itens, uma com `tipo_nf = 0` e um emitente MEI — cobrem os casos de borda de formatação.

> Números de `dpc_dfe_cte` e `dpc_dfe_nfse` não constam porque são posteriores a essa medição. Confira direto no banco antes de dimensionar paginação.

---

Referência de operação dos commands (opções, roteiros e armadilhas): [dfe-comandos.md](06_operacao-comandos.md)
