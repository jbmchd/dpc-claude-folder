# Tabelas do módulo DFe — para que serve cada uma

> **Atualizado em 02/09/2026.** As tabelas do motor (**17** em 13/10/2026), criadas por [`scripts/ddl/01_estrutura_motor_dbeaver.sql`](../scripts/ddl/01_estrutura_motor_dbeaver.sql), no schema `POSEIDON`. As de tela (**6**) vêm do [02_estrutura_telas](../scripts/ddl/02_estrutura_telas_dbeaver.sql). Os nomes de bloco citados abaixo (`04_01`, `07_01`, `08_01`…) são os dos scripts de antes da consolidação de 13/10/2026; o mapa está em [09_catalogo-scripts.md](09_catalogo-scripts.md).

Este documento responde **o que cada tabela é e por que existe separada**. Para coluna a coluna, com queries e armadilhas de tela, ver [05_dados-consumo-frontend.md](05_dados-consumo-frontend.md). Para operar, [06_operacao-comandos.md](06_operacao-comandos.md).

## O mapa

```mermaid
flowchart TB
    subgraph cad["CADASTRO E ESTADO"]
        EMP[DPC_DFE_EMPRESA<br/>identidade fiscal<br/>1 por CNPJ]
        CUR[DPC_DFE_CURSOR<br/>posição de leitura<br/>1 por CNPJ + tipo]
    end
    subgraph aq["AQUISIÇÃO"]
        DOC[DPC_DFE_DOCUMENTO<br/>o XML bruto<br/>e a fila]
        EXE[DPC_DFE_EXECUCAO<br/>trilha de cada ciclo]
    end
    subgraph norm["NORMALIZADO — uma por família"]
        NOTA[DPC_DFE_NOTA<br/>NF-e e NFC-e]
        ITEM[DPC_DFE_NOTA_ITEM<br/>os itens da nota]
        EMI[DPC_DFE_EMITENTE<br/>o fornecedor]
        EVE[DPC_DFE_EVENTO<br/>eventos]
        CTE[DPC_DFE_CTE<br/>o frete]
        CTENFE[DPC_DFE_CTE_NFE<br/>o que o frete levava]
        CTEEVE[DPC_DFE_CTE_EVENTO<br/>entrega e cancelamento<br/>do frete]
        NFSE[DPC_DFE_NFSE<br/>serviço tomado]
    end
    MAN[DPC_DFE_MANIFESTACAO<br/>ato fiscal]

    EMP --> CUR
    CUR --> DOC
    CUR --> EXE
    DOC --> NOTA
    DOC --> CTE
    DOC --> NFSE
    DOC --> EVE
    NOTA --> ITEM
    NOTA --> EMI
    CTE --> CTENFE
    CTE --> CTEEVE
    NOTA --> MAN
```

| Grupo | Tabelas | Existe para |
|---|---|---|
| Cadastro e estado | `EMPRESA` · `CURSOR` | saber **quem** monitorar e **de onde** continuar |
| Aquisição | `DOCUMENTO` · `EXECUCAO` | guardar o documento **antes** de entendê-lo, e registrar o que a rotina fez |
| Normalizado | `NOTA` · `NOTA_ITEM` · `EMITENTE` · `EVENTO` · `CTE` · `CTE_NFE` · `CTE_EVENTO` · `NFSE` | o dado consultável, uma tabela por família |
| Ato fiscal | `MANIFESTACAO` | registrar o que foi declarado à SEFAZ |

---

## Cadastro e estado

### `DPC_DFE_EMPRESA` — identidade fiscal

**Uma linha por CNPJ monitorado.** Guarda razão social, CNPJ, UF e inscrição estadual — exatamente os campos que o `sped` precisa para montar o `configJson` da comunicação.

**Por que não lê isso do ERP:** lia, e custou dois diagnósticos difíceis. `GeEmpresa::showAll` faz `INNER JOIN` com `consinco.ge_cidade`, então uma linha com `seqcidade` nulo **desaparecia do resultado** e o erro dizia *"empresa não encontrada"* com a linha existindo. E `montacpfcnpj` não é formatador: consulta `consinco.ge_pessoa` e devolve `NULL` em silêncio via `NO_DATA_FOUND`, reprovando o CNPJ na validação.

A identidade passou a ser nossa. Efeito colateral bom: cadastrar um CNPJ saiu de 4 inserts para 1.

> `nro_empresa` é o identificador do **cofre de certificados** (`dpc_conta_certif_digital_emp.cod_empresa`). **Não** é chave para o Consinco.

**Escala:** 13 linhas em produção. Não cresce.

### `DPC_DFE_CURSOR` — a posição de leitura

**Uma linha por CNPJ *e tipo de documento*.** Guarda onde a leitura parou, o estado do fluxo (`A` ativo · `P` pausado · `B` bloqueado · `C` certificado inválido) e o cooldown.

**Por que é separada da empresa:** os quatro serviços têm sequências de NSU **independentes** para o mesmo CNPJ. Uma coluna só de cursor na tabela de empresa não conseguiria guardar quatro posições.

**Esta é a tabela mais sensível do módulo.** `nro_ultimo_nsu` é um **token** que a fonte devolve e que só pode ser *continuado* — e **nem a SEFAZ nem o ADN guardam a posição de leitura**. Ela existe somente aqui. Perder essa coluna não tem reconstrução; enviar valor arbitrário retorna `cStat 656` e bloqueia o certificado por 1 hora, atingindo todas as filiais que compartilham o e-CNPJ da matriz.

Por isso `avancaCursor` usa `greatest()`: **retroceder é impossível por construção**, não por disciplina de quem chama.

> `nro_maximo_nsu` pode ser 0 legitimamente. A SEFAZ informa o total; o **ADN não**. Nesse caso o atraso é **desconhecido, não zero** — nunca calcule `maximo - ultimo` sem checar `maximo >= ultimo`.

**Escala:** 52 linhas em produção (13 × 4). Não cresce.

---

## Aquisição

### `DPC_DFE_DOCUMENTO` — o XML bruto, **e a fila**

**Uma linha imutável por (fluxo, NSU).** Guarda o `docZip` como a fonte entregou — **gzip, não texto** — em `BLOB`.

Acumula dois papéis de propósito:

1. **O acervo.** É o documento fiscal original, com guarda legal de **11 anos** (Ajuste SINIEF 2/2025, que ampliou de 5).
2. **A fila de trabalho.** `status_process` (`P` pendente · `A` andamento · `C` concluído · `E` erro · `I` ignorado) faz dela uma fila durável, consultável em SQL e reprocessável por filtro. Não precisa de broker.

**Por que existe antes de qualquer interpretação:** a SEFAZ retém por 90 dias. Se o parser falhar e o documento não tiver sido guardado, a perda é **definitiva** — há prova disso no próprio banco, nos cursores da rotina antiga parados em 2019. Com esta tabela, bug de parser vira `dfe:normalizar --status=E` depois da correção.

> A UK é `(cod_dfe_cursor, nro_nsu)`, **não** `(empresa, nsu)`. O NSU é sequencial **por fluxo**: o NSU 100 da NF-e e o NSU 100 do CT-e são documentos diferentes. Com a UK antiga eles colidiriam, e a unique que protege contra duplicidade viraria **perda**.

> `chave_nf` tem **50** caracteres, não 44 — a chave de NFS-e tem 50. `VARCHAR2(44)` truncaria em silêncio.

**Escala:** é a tabela que cresce. ~2,3 GB/ano em gzip para o corpus completo de NF-e; dimensione para ~25 GB pelos 11 anos de guarda.

### `DPC_DFE_EXECUCAO` — a trilha

**Uma linha por ciclo, por fluxo.** Registra início e fim, faixa de NSU percorrida, contadores e o **`cod_resultado`** — que é a primeira coisa a olhar quando algo parece errado:

| `cod_resultado` | |
|---|---|
| `EM_DIA` | não há mais nada a buscar |
| `ORCAMENTO` | acabou o orçamento do ciclo |
| `AGUARDANDO` | ainda em cooldown |
| `CURSOR_TRAVADO` | fonte não avançou; **fluxo pausado** |
| `CONSUMO_INDEVIDO` | `cStat 656` |
| `ERRO_SEFAZ` · `ERRO_BD` · `CERT_INVALIDO` | ver `dsc_resultado` |

**Por que não é só log em arquivo:** o freio de emergência **consulta esta tabela**. Ele conta bloqueios por consumo indevido nas últimas 24h e para a rotina ao atingir `dfe_max_bloqueios_dia` (hoje **10**) — não pela regra dos "50 bloqueios", que **não está na NT** ([§3.1](02_conhecimento-sefaz.md)), e sim para conter defeito nosso: em 28–31/08/2026 um bug de fuso fez o motor consultar dentro da hora de bloqueio, todos os dias. Log em arquivo não serve de base para uma decisão automática.

**Escala:** ~96 linhas/dia com 52 fluxos ativos a cada 15 min. Vale política de expurgo depois de alguns meses.

---

## Normalizado — uma tabela por família

Os campos não se sobrepõem: NF-e tem emitente/destinatário e valor de mercadoria; CT-e tem **cinco papéis** e quem paga é o tomador; NFS-e tem prestador/tomador, ISSQN com alíquota e um município de incidência.

Tabela única ficaria quase toda nula, nenhum `not null` seria possível, nenhum índice seria seletivo, e toda consulta precisaria do discriminador de tipo. Em compensação, as três usam os **mesmos nomes** para o que é comum — `nro_nsu`, `cod_situacao`/`dsc_situacao`, `sig_papel_empresa`, auditoria — o que as mantém unionáveis por view quando a tela precisar de caixa de entrada única.

### `DPC_DFE_NOTA` — NF-e e NFC-e

**Uma linha por (empresa, chave).** A empresa entra na chave de dedup porque a mesma nota pode interessar a mais de um estabelecimento.

**A coluna que muda o comportamento da tela é `dsc_tipo_doc`:** `resNFe` significa que só o **resumo** chegou; `procNF` é o XML completo. Quando o completo chega depois, a **mesma linha** é atualizada — é a *promoção*. Sem isso, a nota ficaria eternamente com os dados do resumo, que foi o defeito da rotina antiga.

**`sig_papel_empresa` é o que permite recortar o acervo por papel.** O `NFeDistribuicaoDFe` entrega toda NF-e em que o CNPJ apareça — em **qualquer** papel — e sem essa coluna não há como separar as quatro visões que a tela precisa:

| Valor | Aba | De onde vem |
|---|---|---|
| `DEST` | Recebidas | `dest/CNPJ` |
| `EMIT` | Emitidas | `emit/CNPJ` |
| `TRANSP` | Transporte | `transp/transporta/CNPJ` |
| `AUTXML` | Citadas | `autXML/CNPJ` (lista, até 10) |
| `OUTRO` | — | XML completo lido, CNPJ em nenhum papel conhecido |
| `INDEF` | Indefinidas | não sabemos nem o nosso próprio CNPJ — hoje, caso raro |

> 🔴 **A regra anterior caiu em 01/10/2026.** Este documento dizia que nota com
> só o resumo é `INDEF`, porque o `resNFe` tem 546 bytes e não traz `dest`,
> `transp` nem `autXML` — o único CNPJ ali é o do emitente. O fato está certo;
> a conclusão não.
>
> **Só o destinatário recebe o resumo.** NT 2014.002 v.1.40, tabela de
> distribuição por ator: `Resumo de NF-e` → Emitente **Não**, Destinatário
> **Sim**, Transportador **Não**, Terceiros **Não**. Transportador e terceiros
> recebem o XML completo direto e nunca veem um resumo. Ver
> [02_conhecimento-sefaz.md](02_conhecimento-sefaz.md) para a citação.
>
> Então o resumo **grava `DEST`**. `INDEF` sobrou só para a guarda de CNPJ
> vazio — não é mais o caso comum, é caso raro de verdade.
>
> **O que o `INDEF` custava:** nota cancelada nunca é manifestada
> (`candidatas()` filtra `cod_situacao = 1`), o `procNF` nunca chega, e o papel
> ficava `INDEF` para sempre. Eram **96 notas** invisíveis na aba Recebidas —
> a equipe fiscal achou 9 delas no confronto com a Qive em setembro.
> Corrigido no código e retroativamente por
> o ajuste único de 01/10/2026 (`papel_resumo`, hoje só no git — [09 §6](09_catalogo-scripts.md)).
>
> `OUTRO` continua significando o que significava: **definitivo**, o XML
> completo foi lido e o nosso CNPJ não está em nenhum dos quatro papéis.

Precedência no preenchimento: `dest → emit → transp → autXML`. Uma nota pode ter a empresa em mais de um papel — destinatária **e** autorizada a baixar — e `DEST` vence porque o caso de uso do módulo é a nota recebida.

> Garantia do código, não da sorte: quando o resumo é reprocessado sobre nota que já é completa, o anti-rebaixamento devolve `IGNORADA` e **não escreve** — então um papel lido do XML completo (`TRANSP`, `AUTXML`, `OUTRO`) não é sobrescrito pelo `DEST` que o resumo infere, qualquer que seja a ordem do reprocessamento. Importa mais agora que o resumo grava `DEST`: sem essa guarda, reprocessar um resumo sobre nota de transporte a moveria para a aba errada.

Tem as quatro colunas de **conciliação com o ERP** (`status_recebimento`, `seq_nf_erp`, `dta_entrada_erp`, `dta_conciliacao`) porque NF-e é a única família que o ERP também registra. `dta_entrada_erp - dta_emissao` é o **atraso de lançamento**, a métrica que a contabilidade quer.

> `seq_nf_erp` guarda **`SEQNF`**, não `SEQNOTAFISCAL` — conferido em dado real que `SEQNOTAFISCAL` vem nulo. E é **referência**, não chave: a PK de `mlf_notafiscal` é composta.

**`cod_cfop_xml` (bloco 12_01, 06/10/2026) é o CFOP que o XML declara**, e não o que o ERP escriturou — esse é `cod_cfop_erp`, que só nasce depois da escrituração. Vale o CFOP do item de **maior `vlr_item`** (empate: menor `cod_dfe_nota_item`). Existe para a Gestão de NFe **prever** a categoria da nota pendente, e **nunca substitui** `cod_cfop_erp`. Nulo = não calculado ou só resumo (`resNFe` não traz item). Medido em 06/10/2026: 9.582 das 9.689 notas têm item, 351 delas misturam mais de um CFOP, e há 24.322 empates de valor — o desempate decide, por isso é regra e não detalhe.

### `DPC_DFE_NOTA_ITEM` — os itens da nota

**Uma linha por (nota, `nro_item`).** É o detalhe da mercadoria: código e descrição do fornecedor, NCM, CFOP, quantidade, valor unitário, e os impostos do item — ICMS, ICMS-ST, IPI, PIS, COFINS e **IBS/CBS**.

**Uma nota pode não ter item, e isso não é erro.** Só o `procNFe` traz `<det>`. O `resNFe` é o **resumo** — chega antes, às vezes dias antes, e não tem itens. Enquanto só o resumo tiver chegado, a nota existe em `DPC_DFE_NOTA` sem nenhuma linha aqui. Quando o completo chega, a nota é promovida e os itens entram. O que distingue os dois casos é `dpc_dfe_nota.dsc_tipo_doc`.

**Os itens são extraídos do XML já gravado**, na normalização — a ingestão não olha conteúdo. Isso tem consequência prática: acrescentar campo de item, ou corrigir a extração, **não exige consultar a SEFAZ de novo**. É `dfe:normalizar` sobre o acervo, sem gastar cota e sem depender da janela de 90 dias.

**Substitui, não atualiza.** O XML traz o conjunto completo, e o número de itens pode mudar entre duas versões do mesmo documento. Upsert item a item deixaria órfão o item que existia antes e não existe mais — então reprocessar apaga os itens daquela nota e regrava todos, **numa transação**. É a única transação do módulo, e existe porque entre o delete e o último insert a nota fica com menos itens do que tinha: uma queda ali destruiria o que estava correto, e o próximo ciclo não repararia (o documento já está marcado como concluído).

#### Quatro coisas que o dado real mostrou e o layout não deixa óbvias

Projetada sobre **833 itens** do acervo capturado, não sobre a especificação lida de fora:

| O que aparece | Por que importa na modelagem |
|---|---|
| **O subgrupo de imposto varia por item** — no mesmo acervo houve `ICMS00`, `ICMS40`, `ICMS60`, `ICMS61`, `ICMSSN102`; `PISAliq`, `PISNT`, `PISOutr`; `IPINT`, `IPITrib` | não há coluna por subgrupo: há coluna por **fato** (CST, base, alíquota, valor), e a extração busca a tag dentro do grupo |
| **`ICMS60` não tem `vBC` nem `vICMS`** — tem `vBCSTRet`/`vICMSSTRet` | as colunas de ST guardam os **dois nomes** que o XML usa para o mesmo fato. Ler só `vBC` deixaria itens com ICMS nulo sem motivo aparente |
| **IBS/CBS já chega hoje** — 826 dos 833 itens trazem o CST do grupo `IBSCBS` | a reforma tributária não é campo para depois. Deixar de fora seria criar lacuna conhecida |
| **`cEAN` vem a string `SEM GTIN`** quando o produto não tem código de barras | é **texto**, nunca número. Tratar como numérico zeraria o campo |

E uma quinta, de precisão: `vUnCom` usa **até 10 decimais** no dado real (`6.4580725910`). A coluna é `NUMBER` sem escala definida de propósito — fixar escala arredondaria, e a conferência de total deixaria de fechar.

#### Duas armadilhas para quem for consultar

**`status_compoe_total` (o `indTot`).** O layout admite item que **não** entra no total da nota. Somar `vlr_produto` sem filtrar por `'1'` pode não fechar com `dpc_dfe_nota.vlr_nota`.

**`cod_produto` é o código do fornecedor, não o nosso.** Não serve de chave para o ERP. Para casar com o cadastro da DPC, o caminho é NCM + descrição, ou o EAN quando existir.

> Vale a conferência que compara **dois caminhos independentes do mesmo XML**: o `ICMSTot`, que virou `dpc_dfe_nota.vlr_nota`, contra a soma dos `<det>`. Divergência aí aponta extração incompleta — é a única verificação do módulo com essa propriedade. Está pronta em `DfeNotaItemRepository::divergenciaDeTotal()`.

**Escala:** a maior nota do acervo tem **300 itens**; a média é ~44. É a tabela que mais cresce depois de `dpc_dfe_documento`.

> **Como criar:** o [`ddl/01_estrutura_motor_dbeaver.sql`](../scripts/ddl/01_estrutura_motor_dbeaver.sql), em qualquer base — vazia, parcial ou completa. A seção 3 dele confere as colunas uma a uma e acrescenta a que faltar, então não existe mais um script de alteração à parte. Depois, um `dfe:normalizar` popula o acervo já capturado — sem nenhuma chamada à SEFAZ.

### `DPC_DFE_EMITENTE` — o fornecedor

**Uma linha por CNPJ/CPF**, deduplicada. Existe para a razão social do fornecedor não ser repetida em cada nota, e para a tela filtrar por fornecedor sem varrer `dpc_dfe_nota`.

**Por que é tabela e não coluna:** a estrutura equivalente da rotina antiga **não tinha índice** no CPF/CNPJ, e a aplicação usava esse campo como chave de `UPDATE` — full scan a cada gravação, com risco de atingir múltiplas linhas. Aqui é `UK`.

Só serve NF-e. Transportadora e prestador de serviço ficam na própria linha do CT-e e da NFS-e — misturar tornaria esta tabela ambígua.

**Grupo no ERP (13/10/2026):** `dsc_grupo_erp` (VARCHAR2 40, `consinco.ge_pessoa.grupo`: `FORNECEDOR`, `FORNECEDOR CONSUMO`, `CLIENTE`…), `seq_pessoa_erp` e `dta_conferencia_erp` (TIMESTAMP). Gravados pelo `dfe:conciliar`; **definem a categoria da nota** na Gestão de NFe. Nulo com `seq_pessoa_erp` nulo = CNPJ não encontrado (ou ainda não conferido); `dta_conferencia_erp` distingue os dois. Ver [05](05_dados-consumo-frontend.md#categoria-o-grupo-do-emitente-no-cadastro-de-pessoas-do-c5-13102026).

**Comprador do fornecedor (13/10/2026):** `seq_comprador_erp` (NUMBER) e `dsc_comprador_erp` (VARCHAR2 40), gravados pelo `dfe:conciliar` a partir de `maf_fornecdivisao` (divisão 1). **Só** para emitente de grupo `FORNECEDOR` ou `FORNECEDOR CONSUMO` e fora das filiais da própria DPC; nulo nos demais. É o que a coluna Comprador das telas mostra. As colunas homônimas de `dpc_dfe_nota` (comprador do item) seguem gravadas, mas **sem uso**. Ver [05](05_dados-consumo-frontend.md#comprador-o-do-fornecedor-no-cadastro-do-c5-13102026).

### `DPC_DFE_EVENTO` — eventos

**Uma linha por (chave, tipo de evento, sequência).** Ciência, confirmação, cancelamento, carta de correção, MDF-e autorizado.

**`cod_dfe_nota` é NULLABLE, e isso é o ponto da tabela.** Na rotina antiga, evento cuja nota ainda não estava na base era **descartado em silêncio** e o NSU avançava — perda definitiva. Aqui o evento é gravado como órfão e religado quando a nota aparecer.

> **Órfão não é "aguardando a nota".** O `NFeDistribuicaoDFe` entrega documentos *de interesse*, o que inclui eventos de notas que a **própria empresa emitiu** — essas vivem no ERP e **nunca** vão religar. Verificado em dois CNPJs: todos os 100 eventos capturados tinham o CNPJ da própria empresa dentro da `chave_nf`. Separe por `substr(chave_nf, 7, 14)`.

**O `110111` escreve fora da tabela.** Desde 30/09/2026 o cancelamento marca `DPC_DFE_NOTA.cod_situacao = 3`, como o CT-e já fazia — é a única escrita do repositório de eventos de NF-e fora da própria tabela. Idempotente e só de ida: o `WHERE` exige situação diferente de cancelada, e nada aqui "descancela".

> Religar um órfão **não bastava**. Vincular só preenche `cod_dfe_nota`; se o evento religado for um cancelamento, a situação continua precisando ser aplicada — senão a nota nasce autorizada e fica assim, com o evento ao lado dizendo o contrário. Por isso o religamento chama `aplicaCancelamentoPendente()` em seguida.

### `DPC_DFE_CTE` — o frete

**Uma linha por (empresa, chave).** O CT-e não tem "emitente e destinatário": tem **cinco papéis** — remetente, expedidor, recebedor, destinatário, emitente — e quem paga é o **tomador**.

Os cinco CNPJs ficam na própria linha, sem tabela de partes: a transportadora aparece como emitente aqui e nunca como fornecedora de mercadoria.

**`sig_papel_empresa` é a coluna que a tela vai usar.** `cod_tomador` diz qual *papel* paga, não se somos nós — cruzar os cinco CNPJs no frontend seria refazer um trabalho que a gravação já fez. `TOMA` = frete que a DPC contratou.

> Os valores possíveis são `REM`, `EXPED`, `RECEB`, `DEST`, `TOMA` e `OUTRO` — **não existe `EMIT`**. Quando a própria DPC emite o CT-e (a empresa 3 é transportadora), o CNPJ não aparece em nenhum dos quatro papéis que o parser lê, e a linha fica `OUTRO`. Hoje `OUTRO` mistura "frete que emitimos" com "aparecemos por outro motivo"; para separar, compare `num_cnpj_emitente`.

Sem colunas de conciliação: CT-e não entra em `mlf_notafiscal`.

#### As 15 colunas do bloco 09_01 (03/10/2026)

Materializadas a pedido do **"Modelo Conferência Mensal CTE"**, que a equipe fiscal mantém salvo no relatório avançado da Qive. Ver [`ddl/01_estrutura_motor`](../scripts/ddl/01_estrutura_motor_dbeaver.sql) (antigo bloco `09_01`).

| Coluna | Tag no XML | Preenchimento medido |
|---|---|---|
| `dsc_razao_remetente` | `rem/xNome` | 100% |
| `dsc_razao_destinat` | `dest/xNome` | 100% |
| `dsc_razao_expedidor` | `exped/xNome` | 31,6% |
| `dsc_razao_recebedor` | `receb/xNome` | 30,0% |
| `num_cnpj_tomador4` · `dsc_razao_tomador4` | `ide/toma4/CNPJ` · `/xNome` | 9,45% — **é o `cod_tomador = 4`** |
| `cod_cst_icms` | `imp/ICMS/<grupo>/CST` | 100% dos blocos ICMS |
| `vlr_bc_icms` · `vlr_icms` · `pct_icms` | `ICMS00/vBC` · `ICMSOutraUF/vBCOutraUF` · `ICMS60/vBCSTRet` (e os pares de valor e alíquota) | **22,8%** |
| `dta_autorizacao` | `protCTe/infProt/dhRecbto` | 100% — **com hora**, e ≠ `dta_emissao` |
| `chave_cte_complementado` | `infCteComp/chCTe` | 2,31% (os `cod_tipo_cte = 1`) |
| `vlr_ibs_mun` · `vlr_ibs_uf` · `vlr_cbs` | `imp/IBSCBS/gIBSCBS/gIBSMun` · `/gIBSUF` · `/gCBS` | 79,2% — o acervo começa em 24/06/2026 e a reforma foi entrando |

> **Base e valor do ICMS nulos em 77% é o certo, não falha.** O grupo de ICMS é uma *escolha*: `ICMS45` (isento, CST 40) são 70,2% e `ICMSSN` (Simples) 7,0%, e nenhum dos dois tem o que declarar. Por isso `cod_cst_icms` foi materializado junto — sem ele a célula vazia parece defeito. Leia sempre os dois em par.

> **Três armadilhas de XPath**, medidas em 40 CT-e antes de escrever o parser: `chCTe` existe em `protCTe/infProt/chCTe` em **100%** dos CT-e (é a chave do *próprio* documento, não a do complementado); `CST` existe também em `imp/IBSCBS/CST`, que é o da reforma; e `xNome` aparece até **12×** por documento em `vPrest/Comp/xNome`, que são os componentes do frete. Busca global erra nos três — o parser resolve por caminho explícito.

> O **nome do tomador** não é campo do XML: é o nome de outro papel, apontado por `ide/toma3/toma`. A ApiDPC monta em `razaoDoTomador()`, e é por isso que expedidor e recebedor foram materializados mesmo não estando no modelo da Qive — sem eles a coluna sairia vazia em 4,13% dos casos.

### `DPC_DFE_CTE_NFE` — o que o frete levava

**Uma linha por (CT-e, chave de NF-e).** É o elo entre frete e mercadoria, e **a razão de existir da captura de CT-e**: responde *"o que estava neste caminhão"* e *"quanto custou trazer esta nota"*.

Só o `procCTe` traz as chaves — o `resCTe` não tem a lista.

> A junção com `dpc_dfe_nota` é sempre `LEFT JOIN`: a nota transportada pode não estar na base (de terceiro, ou emitida fora da janela de retenção).

### `DPC_DFE_CTE_EVENTO` — entrega e cancelamento do frete

**Uma linha por (CT-e, tipo de evento, sequência).** Criada em 02/09/2026 pelo
`v10`, e o que ela trouxe ao ser ligada diz por que ela precisava existir:
**2.853 eventos**, **936 comprovantes de entrega** e **20 CT-e cancelados
totalizando R$ 26.796,56** que até então passavam por válidos na base.

Antes dela, todo `procEvCTe` que chegava era marcado `IGNORADO` — 3.085
documentos parados, e um frete cancelado continuava indistinguível de um frete
devido.

| Coluna | Para que |
|---|---|
| `cod_tipo_evento` | `110111` cancelamento · `110180` comprovante de entrega · `110181` cancelamento do comprovante · `110110` carta de correção · `310610`/`310611` CT-e autorizado/cancelado em MDF-e |
| `dta_entrega`, `num_doc_recebedor`, `dsc_nome_recebedor`, `dsc_hash_entrega` | o comprovante de entrega. **Todos os 936 têm data; só 225 têm nome de recebedor utilizável** — quem for montar tela conta com a data, não com o nome |
| `chave_mdfe` | o MDF-e que autorizou o CT-e, nos eventos `3106xx` |
| `cod_dfe_cte` | **nulável**: evento cujo CT-e ainda não chegou fica órfão e é religado depois, pela `chave_cte` |

O cancelamento (`110111`) escreve `cod_situacao = 3` na `DPC_DFE_CTE`, com
`WHERE` idempotente — reprocessar o mesmo evento não muda nada.

> **Armadilha do layout:** no `procEvCTe` a tag `nProt` aparece **duas vezes**, em
> níveis diferentes. A leitura tem de ser escopada ao nó do evento, senão grava o
> protocolo errado.

### `DPC_DFE_NOTA_TOTAL`, `_TRANSPORTE`, `_COBRANCA` — o que estava só no XML

Criadas em 02/10/2026 (DDL `08_01`) para o Monitor NF-e poder **filtrar, ordenar e exportar** por campos que só existiam dentro do XML — que é BLOB gzip, sem índice.

**PK = `cod_dfe_nota` nas três.** É 1:1 com a nota, e a PK sozinha garante isso, sem trigger nem sequence — ao contrário das irmãs 1:N (`dpc_dfe_nota_item`, `dpc_dfe_cte_nfe`), que repetem o pai e precisam de chave própria.

| Tabela | Conteúdo | Presença medida (400 notas) |
|---|---|---|
| `_total` | 27 valores do bloco `total`: ICMS, ST, IPI, PIS, COFINS, frete, seguro, desconto + a reforma (IBS, CBS) | `ICMSTot` 100%, `IBSCBSTot` 94% |
| `_transporte` | frete, transportadora, veículo e volumes | `vol` 90%, `transporta` 24%, `veicTransp` **0%** |
| `_cobranca` | fatura e formas de pagamento | `pag` 100%, `cobr/fat` 24% |

**Os grupos 1:N vêm agregados**, porque a tela precisa de uma célula por nota: `vol` (até 10) vira soma de peso/quantidade e lista de espécies; `detPag` (até 2) vira lista de formas e soma de valores. As **duplicatas** (`cobr/dup`, 23%) ficaram de fora: são um extrato de parcelas e não cabem em célula.

Três armadilhas do leiaute que a medição revelou, e que o parser documenta:

1. **O telefone do emitente está em `enderEmit`**, não em `emit` — buscar em `emit` devolve nulo em 100% das notas.
2. **A reforma é aninhada:** `IBSCBSTot/gIBS/gIBSUF/vIBSUF`, não `IBSCBSTot/vIBSUF`.
3. **`vNFTot` é filho direto de `total`**, fora do `IBSCBSTot`.

> **`dsc_inf_complementar` é CLOB e a listagem o lê com `DBMS_LOB.SUBSTR`.** Não é estilo: o driver oci8 abre um LOB locator por linha, e sobre as 2.239 notas de setembro a consulta foi de **2,06s para 208,67s** — a exportação estourava os 120s do PHP com erro 500. Com `SUBSTR`: 2,08s. O banco é `WE8ISO8859P15` (1 byte por caractere), então 4.000 caracteres cabem no `VARCHAR2`. O texto inteiro continua no detalhe, que lê uma linha só. Isto **não** contradiz a regra de ler CLOB direto: aquela vale para o XML, onde cortar em 4.000 destrói o conteúdo.

---

### `DPC_DFE_NFSE` — serviço tomado

**Uma linha por (empresa, chave).** Prestador, tomador, ISSQN com base/alíquota/retenção, e o **município de incidência**, que nem sempre é o do prestador — é ele que define para onde vai o ISSQN.

**Duas coisas que surpreendem:**

`chave_nfse` tem **50** caracteres. E há **dois blocos de valor**: `vlr_servico` é o bruto da prestação; `vlr_base_calculo`/`pct_aliquota`/`vlr_issqn`/`vlr_retido`/`vlr_liquido` são o apurado. Não são o mesmo número, e a tela precisa mostrar bruto → retenções → líquido, senão o valor exibido não fecha com o pagamento.


> 🟡 **O ADN não manda a quebra das retenções federais.** Medido em 03/10/2026, listando os **94 caminhos de tag folha** de 60 NFS-e reais: não existe `vPIS`, `vCOFINS`, `vCSLL`, `vINSS` nem `vIR`. O que vem é **`valores/vTotalRet`** — o total retido **agregado**, num número só (98,3% preenchido), mais `tribMun/tpRetISSQN` e `trib/totTrib/indTotTrib`.

> O relatório avançado da Qive **exibe** as seis como coluna, e foi daí que veio a ideia de materializá-las. Não dá: a origem não tem o dado. Serve de regra geral — **coluna que o fornecedor mostra não prova que o dado chega**; conferir sempre no XML antes de desenhar DDL.

> Disponível e ainda não materializado, caso a equipe fiscal peça: `valores/vTotalRet` (98,3%), `prest/regTrib/regEspTrib` e `opSimpNac` (100%), `tribMun/tribISSQN` e `tpRetISSQN` (100%), `xTribNac` (100%), `interm/...` e `toma/end/...` (98,3%).
**Não tem colunas de conciliação, e isso muda o peso da tabela.** Verificado no banco: a DPC **não registra NFS-e recebida** no ERP — nem em `mlf_notafiscal`, nem no módulo MRL. Confirmado pela área: *"só olhamos na Qive"*. Não há com o que conciliar, e **esta tabela passa a ser o registro**, não uma cópia dele. É a única das três em que um erro nosso não tem segunda fonte para aparecer.

> Filtre por `dta_competencia`, não por `dta_processamento`: o ADN pode entregar hoje uma nota de competência de anos atrás. Ele **guarda histórico**, ao contrário dos 90 dias da SEFAZ.

**Situação vem de evento, não da nota.** `cod_situacao` é 1 (autorizada) ou 3 (sem efeito). O `cStat` do XML é o **tipo de emissão** e vai para `cod_tipo_emissao` — nunca cancela. Só os quatro eventos de cancelamento do ADN levam a 3, e é aí que `dta_cancelamento` e, na substituição, `chave_nfse_substituta` são gravadas. Regra e fonte em [02 §8](02_conhecimento-sefaz.md). Leia a situação pelo **código**: até 02/10/2026 o `dsc_situacao` misturava `'CANCELADA'` e `'Cancelada'`.

Colunas do bloco `07_01` (02/10/2026):

| Coluna | Origem no XML | Para quê |
|---|---|---|
| `cod_tipo_emissao` / `dsc_tipo_emissao` | `infNFSe/cStat` | GERADA, SUBSTITUTA, DECISAO JUDICIAL OU ADMINISTRATIVA, AVULSA, MEI |
| `dta_emissao` | `infDPS/dhEmi` (com hora) | "Data de Emissão" |
| `dta_cancelamento` | `infEvento/dhProc` do evento de cancelamento | "Data de Cancelamento" |
| `chave_nfse_substituta` | `e105102/chSubstituta` | qual nota substituiu esta |
| `dsc_local_emissao` / `dsc_local_prestacao` | `infNFSe/xLocEmi` / `xLocPrestacao` | município por extenso — `cod_municipio_prest` é só o código IBGE |
| `dsc_logradouro_prest`, `nro_endereco_prest`, `dsc_complemento_prest`, `dsc_bairro_prest`, `num_cep_prest` | `emit/enderNac/*` | "Endereço e CEP – Prestador" |

---

## Ato fiscal

### `DPC_DFE_MANIFESTACAO` — o que foi declarado à SEFAZ

**Uma linha por (nota, tipo de evento).** Registra o envio, o retorno, o protocolo, as tentativas e o XML de resposta.

**A UK `(cod_dfe_nota, cod_tipo_evento, nro_seq_evento)` é a razão principal da tabela existir separada:** ela **impede manifestar em duplicidade**. Manifestação é ato fiscal com efeito jurídico, e o banco é a última barreira — a primeira é a flag `--confirmar`, que depende de alguém lembrar. A UK não depende de ninguém. `nro_seq_evento` entrou na UK em 23/09/2026 (`04_01`): sem ela, uma nota não podia ter Ciência (seq 1) e depois Confirmação (também seq 1, tabela separada por tipo) nem duas conclusivas do mesmo tipo (a NT admite até 2).

Deixou de estar vazia em 21/09/2026 (Fase 0: 10 Ciências reais, empresa 29). Desde 24/09/2026 o `dfe:manifestar` está **agendado** (`--auto`, Ciência e Confirmação), mas as trancas por empresa (`status_manifestar` e as duas flags de automação) estão todas em `'N'` — nada novo é gravado sozinho. Colunas novas da Fase 1 (`nro_seq_evento`, `dsc_justificativa`, `dta_registro_evento`, `cod_dfe_empresa`, `dsc_id_lote`, `dta_proxima_tentativa`) e da Fase 2-4 (nenhuma nesta tabela) — ver `04_01`/`04_02` em `scripts/ddl/`.

#### Pedido em massa (bloco 13_01, 07/10/2026)

`dpc_dfe_manifestacao.cod_dfe_manif_pedido` liga a linha ao **pedido** de manifestação em massa (nulo no envio manual de até 20 e no agendador automático). A linha **`P`** (na fila) nasce no pedido e é enviada em segundo plano pelo `dfe:manifestar --fila`; o `registra()` a atualiza para `E` ou `F` sem criar outra (a UK `(nota, evento, seq)` é a mesma).

### `DPC_DFE_MANIF_PEDIDO` — o cabeçalho do pedido em massa

Quem pediu, o evento (só **Ciência 210210** e **Confirmação 210200** — CK1), `qtd_solicitada` / `qtd_aceita` / `qtd_recusada` e `status_pedido` (`A` ativo, `C` cancelado — CK2). **O andamento não é guardado:** quantas saíram e quantas faltam saem de **contar** `dpc_dfe_manifestacao.status_envio` (`P` na fila, `E` enviada, `F` falhou) por pedido, pelo índice `IX2`. "Concluído" não é status: é não restar linha `P`.

As recusadas na entrada (fora do prazo, já manifestadas, já na fila, sem acesso) **nunca viram linha** — só a contagem no cabeçalho. Cancelar apaga **só as `P`** que nunca foram tentadas; uma linha `P` que era uma **falha antiga reaproveitada** (qtd_tentativa > 0) volta a `F`, intacta, para não perder o histórico do ato fiscal.

### `DPC_DFE_EVENTO_RTC` — eventos RTC do destinatário (card #3486) 🔵 DDL aplicada no `oracle_tst` em 17/12/2026 (beta e produção: não)

> Documento da frente: [15_reforma-tributaria-card-3486.md](15_reforma-tributaria-card-3486.md).
> O script vive em [`scripts/ddl/card-3486/ddl-a/`](../scripts/ddl/card-3486/ddl-a/) (versionado). **Rodado e validado no `oracle_tst` em 17/12/2026; não rodado na beta nem em produção.** A tabela não entra na contagem do cabeçalho deste documento até estar na produção. Incorporação ao `scripts/ddl/`: pendência registrada em [07](07_ddl-instalacao.md) e [09](09_catalogo-scripts.md).

**Trilha de auditoria dos eventos da NT 2026.011 mandados pela tela** Sefaz > Documentos > NF-e: quem enviou, o que digitou, o XML assinado, o retorno da SEFAZ. É tabela própria, e não a `DPC_DFE_MANIFESTACAO`, porque aquela é de **manifestação** (os 4 tipos de evento da NT 2020.001) e esta guarda eventos com **conteúdo por item** (`dsc_payload`).

| Coluna / restrição | O que é |
|---|---|
| `cod_dfe_evento_rtc` | PK (`DPC_DFE_EVENTO_RTC_PK`), identity |
| `UK1` `(chave_nf, cod_tipo_evento, nro_seq_evento)` | o banco é a última barreira contra o mesmo evento duas vezes, como na manifestação |
| `cod_dfe_nota` (FK1), `cod_dfe_empresa` (FK2) | a nota da empresa destinatária e a empresa dona do certificado que enviou |
| `chave_nf`, `cod_tipo_evento`, `nro_seq_evento` | chave copiada (consulta sem join), `tpEvento` (211122 … 211150 ou **110001**) e `nSeqEvento` de 1 a 99. No 110001 a coluna é um **contador interno da trilha** (respeita a UK); o `nSeqEvento` enviado à SEFAZ é a sequência do evento cancelado (NT 2026.011, item 2.32.1 P15); ver [15 §7](15_reforma-tributaria-card-3486.md#7-riscos-e-pendências), pendência 7 |
| `usuario` | login de quem mandou |
| `status_envio` (`CK1`) | `P` reservada antes de falar com a SEFAZ · `E` aceito · `F` recusado ou sem retorno · `C` aceito e depois cancelado |
| `cod_status_retorno`, `dsc_status_retorno`, `nro_protocolo`, `dta_registro_evento` | `cStat`, `xMotivo`, `nProt` e `dhRegEvento` devolvidos pela SEFAZ (135 e 136 = registrado) |
| `cod_dfe_evento_rtc_ref` (FK3, autorreferência) | no 110001, a linha do evento cancelado |
| `qtd_tentativa` | a linha `F` é **reaproveitada** no reenvio, e a contagem sobe |
| `dsc_payload` (CLOB, JSON) | o que o usuário digitou (`cabecalho` e `itens`); no 110001, o evento alvo |
| `dsc_xml_enviado`, `dsc_xml_retorno` (CLOB) | `envEvento` assinado e a resposta bruta, para auditoria |
| `dta_envio`, `created_at` | última tentativa e criação da linha |

Três índices: `IDX1` `(cod_dfe_nota, cod_tipo_evento)`, `IDX2` `(cod_dfe_empresa, status_envio)` e `IDX3` `(cod_dfe_evento_rtc_ref)`. Sem automação: **nada escreve aqui sozinho**, só o clique de um usuário com a permissão `EVENTO_RTC`.

**Mesma DDL (`ddl-a/02`), duas mudanças em tabelas que já existem:**

| Tabela | Mudança |
|---|---|
| `DPC_DFE_USUARIO_PERMISSAO` | a `CK1` passa a aceitar `'EVENTO_RTC'` além de `'MANIFESTAR'` (troca por criar `_N`, apagar a antiga e renomear) |
| `DPC_DFE_EMPRESA` | coluna nova `status_evento_rtc VARCHAR2(1) default 'N' not null`, com a `CK5` (`'N'` ou `'S'`): a **chave por empresa**, separada de `status_manifestar` |

E a trava **global** é uma linha de `DPC_PARAMETRO`, `dfe_evento_rtc_ativo`, que nasce `'N'` (`ddl-a/03`). Sem a DDL, o sistema recusa com a mensagem "DDL pendente" e **não** toca a SEFAZ (ver [15 §3.5](15_reforma-tributaria-card-3486.md#35-banco-ddl-entregue-não-aplicada)).

### `DPC_DFE_USUARIO_MODELO` — os modelos do Relatório Avançado

**Uma linha por (usuário, família, tipo, nome).** Guarda os modelos **nomeados** da busca avançada: `tip_modelo` `F` (filtro) ou `C` (colunas). É o que a equipe fiscal faz hoje na Qive com o "Modelo Conferência Mensal CTE" — escolhe o modelo, troca o período, exporta.

Não substitui `DPC_DFE_USUARIO_COLUNA` (bloco `06_01`), que guarda **uma** escolha corrente por tela. Esta guarda **N escolhas com nome**, para reusar. As duas convivem: aplicar um modelo de colunas também regrava a escolha corrente.

`dsc_conteudo` é **CLOB com JSON, deliberadamente não normalizado**: o conteúdo é um retrato da *tela*, e cada família tem filtros próprios que mudam quando a tela muda. Normalizar exigiria uma tabela por família e migração a cada filtro novo. O servidor só confere que é JSON válido e que cabe no teto (200 KB); quem interpreta é a tela que salvou. Medido em 05/10/2026 no container (PHP 7.2 + `yajra/laravel-oci8` 5.5): o driver grava e lê CLOB de 200 KB inteiro, sem binding especial.

O modelo é **pessoal**: `usuario` vem sempre do token, e toda escrita leva `where usuario = <token>` além do id — um id de outra pessoa não casa, e a operação não afeta nada (conferido na alpha: ler e excluir modelo alheio respondem "não encontrado"). A UK `(usuario, dsc_tela, tip_modelo, nom_modelo)` é o que transforma nome repetido em mensagem na tela, em vez de linha duplicada. Modelo compartilhado com a equipe ficou **fora de escopo** por decisão do usuário em 05/10/2026.

---

## Estado em homologação (20/08/2026)

| Tabela | Linhas | |
|---|---|---|
| `dpc_dfe_documento` | 255 | o acervo bruto |
| `dpc_dfe_evento` | 128 | 118 órfãos, quase todos de nota própria |
| `dpc_dfe_cursor` | 56 | 14 empresas × 4 tipos |
| `dpc_dfe_nfse` | 37 | ALL CARS + empresa 30 |
| `dpc_dfe_cte` | 30 | |
| `dpc_dfe_cte_nfe` | 30 | notas transportadas |
| `dpc_dfe_nota` | 19 | |
| `dpc_dfe_nota_item` | 0 | tabela nova; o acervo tem **833 itens** esperando o primeiro `dfe:normalizar` |
| `dpc_dfe_empresa` | 14 | inclui a ALL CARS de teste |
| `dpc_dfe_execucao` | 14 | |
| `dpc_dfe_emitente` | 9 | |
| `dpc_dfe_manifestacao` | 0 | nunca enviado, por decisão |

Note que `cte` e `cte_nfe` têm o mesmo número por coincidência da massa: cada CT-e capturado trouxe exatamente uma nota. Não é regra — um CT-e pode carregar dezenas.

---

## Uma pergunta que a estrutura responde de propósito

**Por que 13 tabelas e não 5?** Cada separação paga uma dívida concreta da rotina anterior:

| Separação | O que evita |
|---|---|
| `EMPRESA` ≠ `CURSOR` | quatro sequências de NSU não caberem numa coluna só |
| bruto ≠ normalizado | bug de parser virar perda definitiva de documento |
| `EVENTO` com FK nullable | evento de nota ausente ser descartado em silêncio |
| `EMITENTE` com UK | `UPDATE` por campo sem índice, em full scan |
| uma tabela por família | tabela majoritariamente nula, sem índice seletivo |
| `NOTA_ITEM` separada, com UK `(nota, item)` | item duplicado a cada reprocessamento, e item órfão quando o documento muda de versão |
| `MANIFESTACAO` com UK | manifestar em duplicidade — risco jurídico |
| `EXECUCAO` em tabela | o freio de emergência não teria como decidir |
