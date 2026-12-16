# Comandos do módulo DFe — referência de operação

> **Atualizado em 07/10/2026** (seção do `dfe:replicar` e a tabela de agenda;
> antes, 24/09/2026 para o `dfe:manifestar` — as demais seguem como em 20/08/2026). Cobre os 6 commands do `ApiNFE`
> que operam a captura própria de documento fiscal de entrada — NF-e, CT-e e NFS-e.

Todos rodam pelo `dev.cmd` (que existe porque o `php` do PATH é 7.2 e o projeto exige 8.1+, e porque o certificado A1 precisa de duas variáveis de OpenSSL legacy):

```
cd ApiNFE
dev.cmd dfe:monitorar --sem-certificado
```

## Por que são cinco, e não um

A divisão não é organização de código, é o desenho que impede perda de documento.

```mermaid
flowchart LR
    SEFAZ[SEFAZ / ADN] -->|"consulta"| ING[dfe:ingerir]
    ING -->|"grava gzip cru<br/>avança o cursor"| BRUTO[(dpc_dfe_documento)]
    BRUTO --> NORM[dfe:normalizar]
    NORM -->|"interpreta"| TAB[(nota · cte · nfse<br/>evento · emitente)]
    TAB --> CONC[dfe:conciliar]
    ERP[(consinco.mlf_notafiscal)] -.->|"lê"| CONC
    TAB --> MAN[dfe:manifestar]
    MAN -->|"ato fiscal"| SEFAZ
    BRUTO --> MON[dfe:monitorar]
    TAB --> MON
```

A SEFAZ retém os documentos por **90 dias**. Se o parser falhar e o documento não tiver sido guardado antes, a perda é **definitiva** — há prova disso no próprio banco, nos cursores da rotina antiga parados em 2019.

Por isso a ingestão grava o `docZip` como veio e só depois alguém interpreta. **Bug de parser deixa de ser perda permanente e vira `dfe:normalizar --status=E` depois da correção.**

| | fala com fonte externa | pode ser repetido à vontade |
|---|---|---|
| `dfe:ingerir` | **sim** — SEFAZ e ADN | não: consome cota |
| `dfe:manifestar` | **sim** — SEFAZ | não: é ato fiscal |
| `dfe:normalizar` | **nunca** | sim |
| `dfe:conciliar` | não (lê o ERP) | sim |
| `dfe:monitorar` | não | sim |

---

## O motor roda sozinho?

**Sim, por desenho.** As opções que este documento descreve são para diagnóstico e exceção — no dia a dia ninguém digita nada.

O cron do container roda `schedule:run` a cada minuto (`docker-compose/cron/schedule-cron`) e, sob `RUN_SCHEDULE=1`, cinco linhas se sustentam sem ninguém:

| Comando | Cadência | `withoutOverlapping` | Por que essa cadência |
|---|---|---|---|
| `dfe:ingerir` | 15 min | 30 | folgado de propósito: a NT 2014.002 obriga esperar 1h após um `cStat 137`, e o controle é por fluxo via `dta_liberado_em`. A maioria das execuções só confirma que ninguém está liberado e encerra |
| `dfe:manifestar --evento=210210 --auto --confirmar` | minutos `7,37` de cada hora | 30 | Ciência, desde 24/09/2026. Minuto deliberadamente fora de `:00/:15/:30/:45` (a agenda do `dfe:ingerir`) — os dois falam com a mesma SEFAZ, pelo mesmo certificado por empresa |
| `dfe:manifestar --evento=210200 --auto --confirmar` | minuto `22` de cada hora | 60 | Confirmação, desde 24/09/2026. TTL maior porque o gatilho (`num_estado_erp_max >= 3`) tende a produzir lotes maiores logo depois do `dfe:conciliar` rodar. Na automática, desde 18/11/2026, a nota também precisa estar escriturada **agora** (`num_estado_erp = 3`) |
| `dfe:manifestar --fila --confirmar` | minutos `4,14,24,34,44,54` (a cada 10 min) | 30 | **Fila de manifestação em massa**, desde 07/10/2026. Sem pedido nenhum não faz nada. Roda 24h (sem a janela noturna do `--auto`). Minutos fora de `:00/:15/:30/:45`, `:07/:37` e `:22` |
| `dfe:replicar --agendado --confirmar` | minutos `1,6,11,…,56` (a cada 5 min) | 30 | **Replicação homolog → produção**, desde 07/10/2026. Sai sozinho enquanto `dfe_replicacao_prd` na homolog não for `S` (nasce `N`). Não fala com a SEFAZ. Ver [`dfe:replicar`](#dfereplicar) |
| `dfe:replicar --reconciliar --agendado --confirmar` | `03:00` | 120 | conferência completa por baldes: pega o que o ciclo não pega (linha apagada na origem, filho trocado sem o pai mudar) |
| `dfe:normalizar` | 10 min | 20 | mais frequente que a ingestão, para a fila de brutos não acumular |
| `dfe:conciliar` | 30 min | 30 | mais frequente que o fato que observa — a nota chega da SEFAZ na emissão e é lançada no ERP dias depois |
| `dfe:conciliar --regressao` | `05:48`, 1×/dia | 120 | **Reconferência das escrituradas** (18/11/2026): pega a nota que o ERP desfez depois de escriturada. Minuto 48 porque nenhum outro `dfe:*` roda nele, e 05:48 vem antes da primeira Confirmação automática do dia (06:22). **Nasce desligada** (`dfe_conciliar_dias_regressao = 0`). Ver [a seção](#reconferência-das-escrituradas---regressao-18112026) |

`dfe:manifestar` **agendado não é `dfe:manifestar` ativo**: as duas linhas acima
rodam, chegam em `candidatas()` e saem sem enviar nada enquanto a tranca por
empresa (`status_manifestar` + a flag do evento) estiver fechada — hoje fechada
nas 15 empresas. Ver a seção própria mais abaixo. Em `--auto`, o ciclo inteiro
pula a janela 22h-06h (mais simples que a regra do `dfe:ingerir`, que é por
empresa: aqui não há "atraso" por empresa para decidir quem drena de madrugada).

`dfe:monitorar` roda sob demanda.

O TTL do `withoutOverlapping` precisa ficar **acima** da duração máxima da execução (200 chamadas × 30s), senão uma queda de processo deixa a rotina travada até o restart.

> **`dfe:ingerir` sem `--tipo` pega todos os fluxos cadastrados**, inclusive `NFSE`. Quando uma família nova entra, não é preciso mexer no agendamento.

### Três estados se curam sozinhos

Consulta bem-sucedida devolve o fluxo para `A`. Então:

| Estado | Volta sozinho? |
|---|---|
| `B` bloqueado por consumo indevido | **sim**, depois da hora de espera |
| `C` certificado inválido | **sim**, assim que o certificado for corrigido no cofre — reavalia de hora em hora, para não inundar o log |
| `A` ativo, sem nada novo | segue no ciclo normal |

### Dois estados param e esperam gente — de propósito

| Estado | Por que não se cura sozinho | Como sair |
|---|---|---|
| `P` cursor travado | **não há saída automática conhecida.** Se o cursor aponta para faixa expurgada e a fonte não avança, insistir leva a `656`; reposicionar para valor arbitrário também. O procedimento correto precisa ser perguntado à SEFAZ | `--reposicionar-cursor` **somente** para um `ultNSU` já recebido |
| freio acionado | ao atingir `dfe_max_bloqueios_dia` (hoje **10**, em `DPC_PARAMETRO`) o command para de consultar. O porquê está em [03_conhecimento-motor.md §2.5](03_conhecimento-motor.md): contém defeito nosso, não a regra dos "50 bloqueios" | investigar `dpc_dfe_execucao` e, se for deliberado, `--ignorar-freio` |

Nos dois casos, insistir automaticamente é pior que parar.

### O ponto que exige alguém olhando

**Documento em `E` nunca é retentado sozinho.** O agendamento chama `dfe:normalizar` sem argumento, e o default é `--status=P`. Um documento que falhou na interpretação fica em `E` **indefinidamente**, até alguém rodar:

```
dev.cmd dfe:normalizar --status=E
```

Isso é o comportamento correto — retentar em loop um documento que falha por bug de parser encheria o log e gastaria CPU sem nunca resolver. Mas cria uma dependência humana real, e é o **modo de falha silenciosa** do desenho em duas etapas: o documento está guardado e seguro, e ninguém percebe que ele não foi interpretado.

É para isso que existe a seção 4 do `dfe:monitorar`. **Ela deveria estar num alerta, não só num relatório.**

`IGNORADO` também espera intervenção, mas sem urgência: é tipo sem parser, fica guardado com o relógio de 90 dias parado. Hoje há dois casos — evento de CT-e (`procEvCTe`, por decisão) e evento do ADN (`adnEvento`, sem parser ainda).

### O que nunca vai ser automático

- **Ligar a tranca por empresa do `dfe:manifestar`** — ato fiscal com efeito
  jurídico. O comando está agendado desde 24/09/2026, mas `status_manifestar` e
  as duas flags de automação (`status_manif_auto_ciencia`,
  `status_manif_auto_confirmacao`) exigem decisão humana por empresa, e a
  Confirmação automática tem ainda uma terceira trava
  (`dta_inicio_manif_auto_conf`, para não alcançar o backlog anterior).
- **Eventos RTC do destinatário (Reforma Tributária)** — só **manuais**, um clique
  por evento, por decisão do Joabe (card #3486). Não existe comando, nem agendamento,
  nem fila. Ver abaixo.
- **Ativar um fluxo** — depende da janela de corte da Qive.
- **Normalização de MDF-e** — a captura funciona, o parser não existe; cai em `IGNORADO`.

### Eventos RTC (card #3486): manual, sem comando, sem mudança no motor

> Frente completa: [15_reforma-tributaria-card-3486.md](15_reforma-tributaria-card-3486.md).

- **Nenhum comando Artisan novo e nenhuma linha nova no agendador.** Confirmado em
  16/12/2026: não há referência a RTC em `ApiNFE/app/Console/`; o envio nasce só nas
  rotas `dfe/evento-rtc/*` (ver [05](05_dados-consumo-frontend.md)), atrás de um usuário
  logado. O `dfe:ingerir`, o `dfe:normalizar`, o `dfe:conciliar`, o `dfe:manifestar` e
  o `dfe:monitorar` **não mudaram**.
- **Três travas, todas "desligado" por padrão**, e todas recusam **antes** de tocar a SEFAZ:
  a **global** `dfe_evento_rtc_ativo` (linha de `DPC_PARAMETRO`, nasce `N`; só o valor
  `S` liga), a **da empresa** `dpc_dfe_empresa.status_evento_rtc` (nasce `N`) e a
  **permissão** `EVENTO_RTC` do usuário. Há ainda a coerência de ambiente: banco
  `oracle_tst` só com `TIPO_AMBIENTE=2` (homologação), `oracle` só com `1`; o par
  trocado é recusado.
- **Ligar a trava global é decisão humana**, como a tranca do `dfe:manifestar`. As
  três DDLs do card **não foram aplicadas** em banco algum
  ([07](07_ddl-instalacao.md#scripts-do-card-3486-reforma-tributária-fora-do-layout-por-enquanto)), então
  hoje o envio recusa com "DDL pendente".
- Para desligar tudo de novo: `dfe_evento_rtc_ativo` volta a `N`. Não há processo para parar.
- 🟡 **Não foi testado** com a SEFAZ: nenhum evento RTC foi enviado, nem em
  homologação (os eventos novos só entram em homologação a partir de 11/01/2027,
  NT 2026.011).

### E hoje, está ligado?

**Em produção, sim** (atualizado em 24/11/2026; 🟡 fonte: comentário do `ApiNFE/app/Console/Kernel.php`, que registra `RUN_SCHEDULE=1` e `DFE_SCHEDULE=1` como "único motor, desde 27/10/2026" — o `.env` de produção não foi lido): o motor roda sozinho. O que ainda **não** é automático é o ato fiscal, que fica nas trancas por empresa (ver [`dfe:manifestar`](#dfemanifestar)). A **alpha** teve o motor encerrado em 27/10/2026 (`RUN_SCHEDULE=1`, `DFE_SCHEDULE=0`).

> 🔴 *Texto anterior (superado):* "Não, e são duas travas que se sustentam: os jobs do DFe desligados (`DFE_SCHEDULE=0`) e todos os fluxos pausados."

O risco que justificava as travas continua valendo para quem ligar o agendador em outro ambiente sem a janela de corte da Qive: os CNPJs dela seriam consultados a cada 15 min — dois consumidores na mesma sequência de NSU é causa documentada de `656` (NT 2014.002 item 3.11.4.1), que bloqueia **aquele CNPJ** por 1 hora.

### Configuração

São dois lugares, e a divisão é proposital.

**No `.env`** ficam apenas as duas coisas que definem *o ambiente*, não o comportamento:

| Variável | Default | O que é |
|---|---|---|
| `RUN_SCHEDULE` | `0` | interruptor geral do agendador: com 0, **nada** dispara. Com 1 roda o tick e a averbação Senig |
| `DFE_SCHEDULE` | `0` (ausente = 0) | **só os jobs `dfe:*`** (captura, normalização, conciliação, manifestação, replicação). Exige `RUN_SCHEDULE=1` também. **Produção: 1** (único motor, desde 27/10/2026, conforme o `Kernel.php`). **Alpha: 0** (motor encerrado em 27/10/2026; antes era 1) |
| `TIPO_AMBIENTE` | — | `1` produção · `2` homologação |

**Em `POSEIDON.DPC_PARAMETRO`** ficam os parâmetros operacionais:

| Parâmetro | Valor | Faixa aceita | O que é |
|---|---|---|---|
| `dfe_max_consultas` | `200` | 1 a 5000 | orçamento de `distNSU` por ciclo |
| `dfe_pausa_seg` | `30` | 0 a 600 | segundos entre chamadas |
| `dfe_max_bloqueios_dia` | `10` | 1 a 20 | freio de emergência |
| `dfe_min_backoff_656` | `60` | 60 a 1440 | minutos de espera após bloqueio |

```sql
select nome, valor, explicacao from poseidon.dpc_parametro
 where lower(nome) like 'dfe%' order by nome;
```

A coluna `EXPLICACAO` de cada linha traz o **porquê** do valor. É de lá que se lê, não desta tabela: aqui envelhece sem ninguém notar.

#### Por que saíram do `.env`

`dfe_max_bloqueios_dia` é lido por **dois projetos** — o freio, aqui, e o card "usado / limite" da tela do Monitor DFe, na ApiDPC. Com o valor no `.env` de cada um eles divergiram (10 aqui, 5 lá) e **a tela acusava freio acionado com o motor operando normal**. Um valor que dois projetos precisam ler não pode viver em dois arquivos.

A leitura passa por `DpcParametroRepository`, que **valida tipo e faixa**: valor não numérico ou fora de faixa é recusado, cai no default conservador e gera aviso no `dfe:monitorar` e no log. A tabela não tem PK nem `CHECK` — essa é a única validação que existe, e é por isso que ela existe.

O piso de 60 em `dfe_min_backoff_656` não é preferência: consultar antes de vencer a hora **reinicia o cronómetro** do bloqueio. No `.env`, um `5` datilografado por engano passaria; a faixa recusa.

> `dfe_pausa_seg = 30` é **prudência, não medição**. Recebemos `cStat 656` na segunda chamada consecutiva com pausa de 2s, o que não bate com nenhum limite publicado — existe uma regra mais restritiva que ainda não foi caracterizada. Reduzir só depois de medir, com poucas chamadas e supervisão.
>
> 🔴 **A base deste parágrafo foi retratada em 02/09/2026.** A taxa de ~5/dia
> media de 28 a 31/08 estava contaminada pelo cooldown quebrado (`19c7b25`): o
> motor consultava 15 minutos depois de ter sido mandado esperar uma hora. A
> projeção de ~32/dia com 13 CNPJs multiplicava esse número e não se sustenta.
> Remedir com dado limpo antes de mexer no freio — ver
> [02_conhecimento-sefaz.md §5](02_conhecimento-sefaz.md).
>
> `dfe_max_bloqueios_dia = 10` **não escala**. Com 2 fluxos de NF-e a taxa normal é ~5/dia; com os 13 CNPJs do corte da Qive vai a ~32/dia, e 10 volta a cortar o motor todo dia. A saída é contar bloqueio **por fluxo**, não global.

---

## `dfe:ingerir`

A única coisa no módulo que consulta SEFAZ e ADN. Grava o bruto e avança o cursor; **não interpreta conteúdo fiscal**.

### Modos

O command tem três modos mutuamente exclusivos, e a diferença entre eles é o que pode dar errado:

| Modo | Como | Move o cursor? | Consome cota? |
|---|---|---|---|
| **drenagem** | sem flag de modo | **sim** | sim |
| **sonda** | `--nsu=` ou `--chave=` | **não** | sim |
| **reposicionamento** | `--reposicionar-cursor=` | sim, manualmente | não |

### Opções

| Opção | Para quê |
|---|---|
| `--empresa=` | csv de `nro_empresa`. Sem isso, todos os fluxos ativos e liberados |
| `--tipo=` | csv de `NFE`\|`CTE`\|`MDFE`\|`NFSE`. Sem isso, **todos** os fluxos cadastrados |
| `--max-consultas=` | orçamento global do ciclo. Default: `dfe_max_consultas` (200) |
| `--max-consultas-empresa=40` | orçamento por fluxo |
| `--pausa=` | segundos entre chamadas. Default: `dfe_pausa_seg` (30) |
| `--nsu=` | sonda um NSU específico, **sem** mover o cursor |
| `--chave=` | sonda por chave. Só onde a fonte suporta — ver abaixo |
| `--reposicionar-cursor=` | grava `nro_ultimo_nsu` e reativa o fluxo |
| `--confirmar` | exigido para reposicionar para valor **diferente** do `ultNSU` recebido |
| `--dry-run` | não grava, não consulta, não move cursor |
| `--debug` | salva request e resposta em `storage/logs/dfe-ingerir/` |
| `--ignorar-freio` | ignora o freio de emergência. Ver abaixo |

> **`--chave` não existe para todo tipo.** Quem responde se a busca por chave é possível é a **fonte**, não o command: `sped-nfe` aceita chave, `sped-cte` e `sped-mdfe` não têm o parâmetro, e o ADN tem endpoint por chave mas só devolve **eventos** de uma NFS-e. Pedir `--chave` num fluxo que não suporta recusa com mensagem clara, sem gastar cota.

### O freio de emergência

**10 bloqueios por consumo indevido em 24h** (`dfe_max_bloqueios_dia`, em `DPC_PARAMETRO`) e o command para de consultar, exigindo investigação. O motivo está em [Dois estados param e esperam gente](#dois-estados-param-e-esperam-gente--de-propósito).

Quando aciona, o próprio command mostra a consulta para investigar:

```sql
select * from poseidon.dpc_dfe_execucao
 where cod_resultado = 'CONSUMO_INDEVIDO' order by dta_inicio desc;
```

`--ignorar-freio` existe para o caso deliberado, e o nome é o aviso.

### Como o ciclo termina

O `cod_resultado` gravado em `dpc_dfe_execucao` é a primeira coisa a olhar quando algo parece errado:

| `cod_resultado` | Significa | O que fazer |
|---|---|---|
| `EM_DIA` | não há mais nada a buscar | nada |
| `ORCAMENTO` | acabou o `--max-consultas` do ciclo | nada; o próximo ciclo continua |
| `AGUARDANDO` | ainda em cooldown | nada |
| `CURSOR_TRAVADO` | a fonte não avançou o `ultNSU` mas o máximo segue maior | **fluxo pausado.** Ver a armadilha do cursor |
| `CONSUMO_INDEVIDO` | `cStat 656` | esperar. Não consultar antes de vencer o prazo |
| `ERRO_SEFAZ` | falha de comunicação ou rejeição | ver `dsc_resultado` |
| `ERRO_BD` | **nenhum** documento do lote gravou | cursor **não** avançado, de propósito |
| `CERT_INVALIDO` | PFX ilegível ou expirado | cadastro, não código |

> `ERRO_BD` merece atenção: se **alguns** documentos falham, é documento problemático e o cursor avança para não travar a fila. Se **todos** falham, o problema é do banco (coluna, permissão, LOB) e avançar perderia o lote inteiro em silêncio. Aconteceu de verdade: 50 documentos perdidos por `ORA-01465` com o cursor movido de 0 para 10.258.514.

---

## `dfe:normalizar`

Interpreta o bruto já gravado e popula as tabelas normalizadas.

**Invariante do módulo: nunca fala com a SEFAZ nem com o ADN.** É o que permite testar o parser mil vezes contra documento real sem consumir cota, e o que faz correção de parser ser recuperável.

| Opção | Para quê |
|---|---|
| `--status=P` | `P` pendente · `E` erro · `A` travado em andamento |
| `--empresa=` `--nsu=` `--chave=` | restringe o alvo |
| `--limit=500` | máximo por execução |
| `--max-tentativa=5` | ignora documento que já falhou N vezes |
| `--dry-run` | interpreta e mostra, sem gravar |
| `--debug` | mostra o XML e os campos extraídos |

> **O agendamento processa apenas `P`.** Documento em `E` fica lá até alguém rodar `--status=E` — é de propósito, e é o ponto do módulo que mais depende de alguém olhar. Ver [O ponto que exige alguém olhando](#o-ponto-que-exige-alguém-olhando).

**Depois de corrigir um parser**, o comando é este:

```
dev.cmd dfe:normalizar --status=E --debug --limit=5     # confere em poucos
dev.cmd dfe:normalizar --status=E                       # depois, todos
```

Documento de tipo sem parser não vira erro: fica `IGNORADO`, guardado, com o relógio de 90 dias parado. Hoje há dois casos assim — evento de CT-e (`procEvCTe`, por decisão) e evento do ADN (`adnEvento`, sem parser ainda).

---

## `dfe:conciliar`

Marca quais notas capturadas já entraram no ERP. **É o único ponto do módulo que lê a Consinco**, e essa exceção é deliberada: se o ERP cair, a captura continua. Documento não capturado em 90 dias está perdido; conciliação atrasada não custa nada.

| Opção | Para quê |
|---|---|
| `--empresa=` | csv de `nro_empresa` |
| `--dias=90` | janela de `dta_emissao` a reconsultar |
| `--limit=2000` | máximo de notas por execução |
| `--dry-run` `--debug` | |

Grava `status_recebimento`, `seq_nf_erp`, `dta_entrada_erp` e `dta_conciliacao` em `dpc_dfe_nota`.

**Etapa 0, os emitentes** (`--emitentes-limit`, `--emitentes-todos`, `--sem-emitentes`): confere cada CNPJ em `ge_pessoa` e grava em `dpc_dfe_emitente` o **grupo** (que define a categoria) e, para `FORNECEDOR` e `FORNECEDOR CONSUMO` fora das filiais da DPC, o **comprador do fornecedor** (`maf_fornecdivisao`, divisão 1). Cadência: nunca conferido, na hora; não achado, 1 dia; achado, 7 dias. Para preencher campo novo em quem já foi conferido, rodar uma vez com `--emitentes-todos`. A saída traz "Com comprador do fornecedor: N".

**Empresa efetiva (13/10/2026):** a nota é procurada no ERP pela empresa **destinatária**, não pela que capturou, quando `sig_papel_empresa = 'TRANSP'` (ver [05](05_dados-consumo-frontend.md#empresa-efetiva-da-nota-quando-a-dpc-é-só-a-transportadora-13102026)). `--empresa=` filtra pela efetiva. Reconciliar notas já gravadas: `--sem-emitentes --todas --empresa=18,20`.

> **Nunca envolva `nfechaveacesso` em função** ao mexer nessa consulta. Existe o índice `XIE_MLF_NOTAFISCAL_NFE`, e um `trim()` ou `upper()` ali transforma acesso pontual em full scan numa tabela de 390 colunas, a cada 30 minutos.

Só vale para **NF-e**. CT-e não entra em `mlf_notafiscal`, e NFS-e recebida não é registrada no ERP de forma alguma — para nota de serviço, `dpc_dfe_nfse` **é** o registro.

### Reconferência das escrituradas (`--regressao`, 18/11/2026)

**Por que existe.** A nota escriturada saía do fluxo normal e nunca era reconsultada. Se o ERP a **desintegrasse** depois (voltou à digitação ou sumiu), ela seguia com "Lançamento no ERP" preenchido na tela (caso real: NF 1/61617). O `--regressao` reconsulta, 1×/dia, as escrituradas dos últimos N dias.

| Opção | Para quê |
|---|---|
| `--regressao` | só a reconferência das já escrituradas; sem emitentes e sem a fila normal |
| `--dias=N` | janela em dias sobre `dta_lancamento_erp` (default: parâmetro `dfe_conciliar_dias_regressao`; `0` desliga; a opção vale mesmo com o parâmetro em 0) |
| `--nota=` | csv de `cod_dfe_nota`: reconferir só essas (backfill e teste; implica `--regressao`) |
| `--forcar` | ignora o disjuntor, **depois de olhar a lista** |
| `--dry-run` `--debug` | `--dry-run` não grava nada |

**O que grava.** Quando o ERP diz etapa < 3, a nota perde **só `dta_lancamento_erp`** e mantém `dta_entrada_erp` (a entrada é fato do recebimento e fica congelada).

**Parâmetros** (`POSEIDON.DPC_PARAMETRO`):

| Parâmetro | Default | O que é |
|---|---|---|
| `dfe_conciliar_dias_regressao` | `0` = **desligada** | janela em dias. A ApiNFE não tem beta, então a primeira execução real seria a do cron seguinte ao deploy; com 0 o deploy não muda nada. Ativar = inserir `30` depois do dry-run em produção (script `02_ativar_reconferencia_dbeaver.sql`) |
| `dfe_conciliar_regressao_limite` | `40000` (máximo aceito 200000) | teto de notas por execução (~19 mil em 30 dias) |
| `dfe_conciliar_regressao_disjuntor` | `20` | máximo de regressões vindas de 3 numa execução antes de abortar |

**Defesas** (o pior erro aqui seria apagar milhares de lançamentos de uma vez): relê as que regrediram antes de gravar (a leitura do lote não é atômica); `UPDATE` condicional (só grava se a nota ainda está em 3 com o mesmo `seq_notamestre_erp` lido); e o **disjuntor** absoluto (acima do teto, **nada** é gravado e a saída é 1; vale também no `--todas`). Causa típica do disparo: `dfe_conexao_erp` apontando para um clone do ERP.

🟡 **Status: pendente de implantação em produção** (código mergeado na `master` pelo PR #21 da ApiNFE em 24/11/2026; falta deploy, dry-run, backfill das 5 notas, ativação e o card). Detalhes e scripts: [09](09_catalogo-scripts.md#5b-reconferência-das-escrituradas--scripts-do-item).

---

## `dfe:manifestar`

Manifestação do destinatário. **Ato fiscal com efeito jurídico**, gera protocolo
definitivo na SEFAZ e **não tem desfazer**. Envia em **lote** (`sefazManifestaLote`,
teto de 20 por requisição — o da NT), nunca unitário.

Reescrito em 23-24/09/2026 (Fases 1 a 3). O que existia antes deste trabalho —
`candidatas()` lendo `status_manifestacao`, sem sequência, sem lote, sem
throttling — está descrito só como referência histórica em
`.claude/.work-items/tarefas/manifestacao-destinatario-automatica.md`.

| Opção | Para quê |
|---|---|
| `--empresa=` `--chave=` | alvo. Sem os dois, considera todas as empresas com `status_manifestar='S'` |
| `--evento=210210` (default) | `210200` confirmação · `210220` desconhecimento · `210240` não realizada |
| `--justificativa=` | **obrigatória** no `210240`, mínimo 15 caracteres |
| `--limit=` | teto de notas na execução (default: parâmetro `dfe_manifest_max_ciclo`, hoje 100) |
| `--auto` | modo agendador: exige também a flag de automação daquele evento na empresa (`status_manif_auto_ciencia`/`status_manif_auto_confirmacao`), pula a janela noturna 22h-06h, e — só na Confirmação — respeita `dta_inicio_manif_auto_conf` |
| `--confirmar` | **sem esta flag nada é enviado** — só lista as candidatas |
| `--dry-run` `--debug` | `--debug` salva os envelopes em `storage/logs/dfe-manifestar/` |

**As trancas, em ordem:**
1. `status_manifestar='S'` na empresa — chave-mestra, vale para todo evento, manual ou automático.
2. Só em `--auto`: a flag daquele evento (`status_manif_auto_ciencia`/`_confirmacao`). Permite ligar a Ciência numa filial-piloto sem liberar a Confirmação.
3. Só na Confirmação automática: `dta_inicio_manif_auto_conf` preenchida, e a nota precisa ter `dta_entrada_erp` posterior a essa data — decisão de 24/09/2026 de não drenar o backlog de notas já escrituradas quando a flag for ligada. **Sem `dta_entrada_erp`, vale `dta_lancamento_erp`** (09/11/2026): a entrada só vem do recebimento (`mlf_*`), e nota de **despesa do módulo Orçamento** (`consinco.or_nfdespesa`) ou escriturada direto no fiscal nunca passa por ele — fica ESCRITURADA em `rf_notamestre`, sem data de entrada. Em 06/11, 68 das 923 notas escrituradas no dia ficaram só em Ciência por isso (pergunta do Sérgio; 67 dessas 68 casam com `or_nfdespesa` pela chave). `dta_lancamento_erp` é DATE contra um corte TIMESTAMP: nota lançada no dia do corte, depois dele, fica de fora (lado seguro). Quem tem as duas datas usa a de entrada. Ao entrar no ar, a mudança tornou candidatas 260 notas que já estavam escrituradas e dentro do prazo (69 de 06/11 em diante, 191 de 21/10 a 05/11); a Confirmação não tem desfazer. **E desde 18/11/2026 a nota também precisa estar escriturada agora (`num_estado_erp = 3`)**, para não confirmar sozinha a nota que foi desintegrada do ERP e voltou à digitação; efeito medido na implantação: 0 das 30 candidatas saíram. Limite conhecido: a automática roda de hora em hora e 94% das notas são confirmadas em menos de 1 dia, então a regressão só é vista pela reconferência das 05:48; o que já foi confirmado antes disso é coberto pelo card "NF-e regrediu confirmada" (pendente de implantação).
4. `--confirmar` na chamada.
5. A UK `(cod_dfe_nota, cod_tipo_evento, nro_seq_evento)` no banco — a única que não depende de ninguém lembrar de checar antes.

**Gatilhos:** Ciência (`210210`) — a nota só tem resumo (`resNFe`), ainda não
tem `procNF` para a chave. Confirmação (`210200`) — `sig_papel_empresa='DEST'`
e `num_estado_erp_max >= 3` (ESCRITURADA; usa o MAX porque `dfe:conciliar` pode
regredir `num_estado_erp`, e Confirmação é irreversível — não pode depender só de
coluna que volta; **na automática, desde 18/11/2026, soma-se `num_estado_erp = 3`**,
isto é, escriturada agora; o `--chave` manual segue só pelo MAX). As duas respeitam o prazo legal da NT 2020.001 v1.60, contado
de `dta_recibo` (autorização), não `dta_emissao`: **10 dias** para Ciência,
**90 dias** para as três conclusivas. Fora do prazo a SEFAZ devolve `cStat 596`
(medido em 24/09/2026). Desconhecimento e Operação não Realizada não têm gatilho
automático — só saem por `--chave` ou por pedido manual (a tela, até 20 na hora; acima disso, pela fila `--fila`, liberada em 05/11/2026), decisão caso a caso.

**Freio e cooldown:** conta `656` atribuídos à manifestação nas últimas 24h,
global (`dfe_max_bloqueios_manifest`, hoje 6) e por CNPJ; acima do teto, pausa
sem erro. Também respeita e escreve o MESMO cooldown da captura
(`dpc_dfe_cursor.dta_liberado_em`) — não manifesta CNPJ em espera de 656, e um
656 na manifestação aciona a mesma espera. Não há medição confirmando se o
`NFeRecepcaoEvento` tem cota separada do `NFeDistribuicaoDFe`; por isso os dois
andam juntos enquanto essa dúvida não fechar (experimento em andamento, ver
`.claude/.work-items/tarefas/manifestacao-destinatario-automatica.md`).

**Ação manual (Fase 4):** o mesmo núcleo de envio (`DfeManifestacaoEnvioRepository`)
também atende `POST dfe/manifestar`, chamado pelo botão "Manifestar" do Monitor
NF-e (DPC). Exige a permissão `MANIFESTAR` (`poseidon.dpc_dfe_usuario_permissao`,
concedida em Sefaz → Parâmetros na ApiDPC) e valida cada chave antes de enviar
(empresa, prazo, sequência) — teto de 20 chaves por chamada, o mesmo da NT.

---


### `--fila` — manifestação em massa em segundo plano (07/10/2026)

A tela manifesta até 20 notas na hora (teto da SEFAZ por lote). Acima disso a pessoa faz um **pedido** (`POST dfe/manifestar/pedido`, até `dfe_manifest_fila_max_pedido` = 5.000 chaves): o servidor **valida** com a mesma regra do envio manual (`DfeManifestacaoRepository::validaParaEnvio`) e grava uma linha `P` por nota aceita. **O pedido não fala com a SEFAZ.** Quem envia é o `dfe:manifestar --fila`, de 10 em 10 minutos.

| | |
|---|---|
| Eventos | os **quatro**: Ciência (210210), Confirmação (210200), Desconhecimento (210220) e Operação não realizada (210240). Até 05/11/2026 eram só os dois primeiros; a controladoria autorizou os quatro. Os dois últimos não têm volta, então a tela pede **confirmação reforçada** (digitar o número de notas). A **justificativa** da Operação não realizada (15 a 255 caracteres) é **uma só para o pedido**: vai gravada em `dpc_dfe_manifestacao.dsc_justificativa` de cada linha `P`, e o `--fila` agrupa por empresa + evento + justificativa para mandar cada lote com o `xJust` certo. A DDL do `CHECK` de `dpc_dfe_manif_pedido` está no instalador `01_estrutura_motor` |
| Vazão | `dfe_manifest_fila_max_ciclo` (**200** por ciclo ≈ 1.200/h; 5.000 notas em ~4 h). É parâmetro: sobe-se aos poucos medindo os 656, **sem deploy** |
| Horário | 24h. Um pedido grande feito à tarde termina durante a noite |
| Freio | o mesmo do `--auto`: teto de 656 em 24h (global e por empresa), espera do CNPJ, pausa entre lotes (`dfe_manifest_pausa_seg`) e o mesmo núcleo de envio (`enviaLote`) |
| Revalidação | antes de enviar, **cada nota é conferida de novo** (situação, prazo legal, "já manifestada por outro caminho"). Quem não pode mais sair vira `F` com o motivo, sem gastar requisição. Empresa com `status_manifestar` desligado ou CNPJ em espera: as notas **seguem na fila** |
| Cancelamento | a fila é relida **antes de cada lote de 20**. Cancelar vale para o próximo lote; o que já saiu não volta |
| Disputa com o `--auto` | `candidatas()` ignora nota com linha `P` no mesmo evento, para os dois não mandarem a mesma nota juntos |

Painel (tela de NF-e, "Pedidos de manifestação"): `GET dfe/manifestar/pedidos` (lista com o andamento contado, mais a vazão para a previsão de término), `GET .../pedidos/{id}` (as notas que falharam) e `POST .../pedidos/{id}/cancelar`. Quem tem a permissão `MANIFESTAR` vê e cancela os pedidos das empresas que enxerga.

**Medido em 07/10/2026 (homolog):** validar 5.000 chaves + gravar o pedido leva ~8 s (um insert por nota custava 94 ms e levaria ~8 min; por isso o `INSERT ALL` em blocos de 100). Cancelar 4.846 linhas: 0,5 s. O `RETURNING ... INTO` via PDO devolve o código do pedido (a tabela usa `IDENTITY`, sem sequence nomeada).

**Ainda não exercitado:** o **envio real** de um pedido (SEFAZ). Os testes foram todos sem tocar a SEFAZ (criação, recusas, reaproveitamento de falha, cancelamento, `--fila --dry-run`, e a revalidação por reflexão). O primeiro envio real deve ser um pedido pequeno, acompanhado.

## `dfe:replicar`

**Replicação homolog → produção** do módulo DFe (`poseidon.dpc_dfe_*`). Existe **só até o motor ser ligado em produção**: hoje captura, normalização, conciliação e manifestação vivem na homolog, e as telas de produção só enxergam o que este comando copia. Roda no servidor 16 (`docker exec apinfe-app php artisan dfe:replicar …`), lê a conexão `oracle_tst` e grava na `oracle`. **Não há DB link** entre as bases (os quatro públicos não resolvem) e não há DBA no caminho.

| Modo | O que faz |
|---|---|
| *(padrão)* | ciclo incremental — o que o agendador roda a cada 5 min |
| `--carga-inicial` | copia tudo, **com as mesmas chaves**, em ordem de PK; **retomável** (recomeça do maior PK da produção); no fim avança sequences e identities. Tabelas de tela só entram se o destino estiver **vazio** |
| `--reconciliar` | confere todas as tabelas do motor por baldes, corrige e **apaga** o que sumiu na origem (agendado às 3h) |
| `--estrutura` | compara a **estrutura** das duas bases pelo dicionário (colunas, constraints com a condição das CHECK, índices, triggers, sequences, comentários). **Zero diferenças = estrutura de produção pronta** |
| `--status` | contagens e maior PK das duas pontas |
| `--avanca-sequencias` | só a parte das sequences/identities |
| `--dry-run` | calcula e mostra, não grava |
| `--confirmar` | **obrigatório** para escrever |
| `--tabelas=NOTA,CTE` | restringe (sufixo da tabela) |

### Como detecta mudança — sem depender de `updated_at`

Cada linha vira uma **impressão digital** calculada pelo banco: soma de `ora_hash(coluna, teto, posição)` das colunas (LOB entram só pelo tamanho). As linhas são agrupadas em baldes de 1000 por PK e o balde é comparado por (contagem, soma); só os baldes que divergem descem até a linha. Nenhuma regra depende de a aplicação ter carimbado `updated_at`.

| Classe | Tabelas | No ciclo | No `--reconciliar` |
|---|---|---|---|
| **FULL** | `empresa`, `cursor`, `emitente`, `execucao`, `manif_pedido`, `manifestacao`, `nota` (+ `nota_total/_transporte/_cobranca`), `cte`, `nfse` | compara **inteira**: insere, atualiza, apaga | idem |
| **BIG** | `documento` (1,4 GB de XML), `evento`, `cte_evento`, `nota_item`, `cte_nfe` | só o **novo** (PK maior que o da produção) + regras: documento ainda aberto (`status_process` fora de `C`/`I`); filhos de nota/CT-e que mudou (itens: **regrava** — apaga e reinsere; eventos: grava o que difere) | compara inteira e apaga |
| **TELA** | `usuario_empresa/aba/permissao/coluna/modelo`, `painel_alerta` | **nunca** | nunca — só na carga inicial; depois a produção é a dona |

A permissão **`MANIFESTAR` não é copiada**: é isso que mantém a manifestação desligada nas telas de produção (manifesta-se só pela alpha).

### Travas — nada é gravado antes de elas passarem

- origem tem de ser a instância **`homolog`**; destino, uma instância **`dpcdb*`** (a produção é um **RAC**: aparece `dpcdb1` ou `dpcdb2` conforme a conexão) em **outro servidor**;
- escrita exige `--confirmar`; o `--agendado` só roda com **`dfe_replicacao_prd = 'S'`** na homolog (nasce `N`, criado por `scripts/homolog/02_parametros_homolog`). **Parar sem deploy: `update … set valor = 'N'`**;
- se a **produção** tiver `dfe_motor_ativo_prd = 'S'`, a replicação é **proibida** (dois escritores corrompem o NSU). Esse parâmetro **não existe hoje**: é criado no dia de ligar o motor;
- uma execução por vez (trava de arquivo, além do `withoutOverlapping` do agendador);
- se a estrutura da tabela difere entre as bases, a tabela é **recusada** com a lista do que difere — rode `--estrutura`;
- teste só com `--destino-prefixo=ZZP_DFE_`: o destino vira a própria homolog e as tabelas `ZZP_DFE_*` descartáveis. O teste **não alcança a produção**.

### Por que o desenho é tão cuidadoso com idas e voltas

Medido em 07/10/2026: **~15 ms por ida e volta** até as duas bases, tanto do notebook quanto do servidor 16. Gravar linha a linha dava ~50 linhas/s. O que resolveu: `insert all` em **blocos** (limite do Oracle: 999 colunas somadas, então 14 linhas por bloco na `nota` e 76 no `documento`) e **LOB lido em pedaços inline** (`dbms_lob.substr` de 4000 caracteres / 2000 bytes) em vez de pelo locator, que custava ~6 idas e voltas por linha — 3000 notas levavam 282 s. Do servidor 16: ~700 linhas/s no `documento` e no `cte_evento`, ~1000 no `cte_nfe`, ~280 no `nfse`. **Rode a carga pelo servidor 16**; a VPN do notebook só entrega 60–100 linhas/s.

### O que NÃO resolve sozinho (de propósito)

- **ORA-02291 (pai ausente)** e **ORA-00001 (UK)** viram "conflitos", não erros: o ciclo seguinte ou o `--reconciliar` resolvem. Em tabela BIG o ciclo **para** no primeiro pai ausente (se seguisse, o maior PK passaria da linha e ela nunca mais seria copiada).
- Uma linha **extra no destino com PK enorme** impede a cópia dos novos daquela tabela (a regra é "PK maior que o maior do destino") até o `--reconciliar` apagá-la. Ninguém escreve nessas tabelas em produção, então só acontece por mão humana.
- **Lacuna por PK**: o ciclo copia o novo por "PK maior que o maior do destino". Se uma linha de PK alto entrar por outro caminho (o upsert de filhos de uma nota que mudou) **antes** de a carga terminar, o intervalo abaixo dela deixa de ser copiado no ciclo. Aconteceu no teste (evento e nota_item). **Rode a carga inicial até o fim antes de ligar o agendamento**; qualquer lacuna é fechada pelo `--reconciliar` (no teste: 386 mil eventos e 166 mil itens, sem erro).
- Apagar nota na homolog **não apaga** os itens da produção no ciclo (ele só apaga FULL); o `--reconciliar` apaga filhos antes dos pais.

### Prova em escala (07/10/2026, cópia `ZZP_DFE_*` na homolog, rodando pelo servidor 16)

Carga completa de 1,33 milhão de linhas (documento, evento, itens, CT-e…) e duas reconciliações completas: a segunda só mexeu no que o motor da homolog alterou **durante** o teste (94 CT-e novos, 94 documentos, 117 `cte_nfe`) — **converge**. Amostra de 700 LOB (300 BLOB de documento, 300 CLOB de nota, 100 de manifestação) lida pelo PHP: tamanho e md5 **idênticos**. Um defeito real apareceu e foi corrigido: o `maxlength` do bind estava em bytes do banco e truncava texto acentuado (60 → 58 caracteres); a impressão digital acusou, e a reconciliação consertou as 625 notas já copiadas.

### Ligar o motor em produção — o que fazer com a replicação

1. `update poseidon.dpc_parametro set valor = 'N' where nome = 'dfe_replicacao_prd'` (homolog) e esperar o ciclo em andamento terminar;
2. **sincronismo final**: `dfe:replicar --reconciliar --confirmar` e depois `--avanca-sequencias --confirmar`;
3. `--estrutura` e `--status`: zero diferenças e contagens iguais;
4. criar **`dfe_motor_ativo_prd = 'S'`** na produção (trava definitiva contra a replicação);
5. só então ligar os crons de produção, certificados, `MANIFESTAR` e a manifestação automática.

## `dfe:monitorar`

Somente leitura. É o comando para rodar primeiro quando algo parece errado.

| Opção | Para quê |
|---|---|
| `--empresa=` | restringe |
| `--dias=7` | janela do histórico de execuções |
| `--sem-certificado` | pula a leitura dos PFX — bem mais rápido |

São seis seções, e vale saber o que cada uma responde:

| Seção | Responde |
|---|---|
| 1 · Backlog por fluxo | quanto falta drenar, e quais fluxos estão fora de operação |
| 2 · Certificados | quem tem, quem venceu, quem vence em breve — e é a seção que `--sem-certificado` pula |
| 3 · Fila de documentos brutos | quantos aguardam normalização, e **quantos estão parados há mais de 24h** |
| 4 · Pendências de normalização | erros por tipo, e eventos órfãos separando os que **nunca** vão religar |
| 5 · Execuções | histórico de ciclos na janela de `--dias`, com o `cod_resultado` de cada |
| 6 · Conciliação com o ERP | quantas notas ainda não entraram, e quantas nunca foram conferidas |

**A seção 3 é a que merece alerta**, não relatório. Bruto acumulando sem normalizar é o risco real do desenho em duas etapas: durabilidade sem visibilidade. Documento parado há mais de 24h deve ser **zero** — se não for, a normalização não está dando conta ou está quebrada.

**A seção 2 é a que evita repetir um problema conhecido:** a renovação de certificado foi aplicada em 3 de 12 empresas e o vencimento das outras passou **9 meses** sem ninguém notar. O monitor alerta antes do vencimento — mas só vê o que está cadastrado.

> **Evento órfão não é "aguardando a nota".** O `NFeDistribuicaoDFe` entrega documentos *de interesse*, o que inclui eventos de notas que a **própria empresa emitiu** — essas vivem no ERP e nunca vão religar. Verificado em dois CNPJs: **todos** os 100 eventos capturados tinham o CNPJ da própria empresa dentro da `chave_nf`. O monitor separa por `substr(chave_nf, 7, 14)`.

---


## Roteiros

### Ver o que aconteceu

```
dev.cmd dfe:monitorar --sem-certificado
dev.cmd dfe:ingerir --dry-run                 # não consulta, não grava
```

### Sondar sem risco

Cursor intocado, e é o modo seguro para investigar em produção:

```
dev.cmd dfe:ingerir --empresa=30 --tipo=NFE --nsu=4358 --debug
```

O `--debug` salva request e resposta em `storage/logs/dfe-ingerir/`, o que permite reprocessar o parser offline depois.

### Ligar um fluxo novo

```
dev.cmd dfe:ingerir --empresa=30 --tipo=NFSE --reposicionar-cursor=0 --confirmar
# espera o cooldown de 3 min
dev.cmd dfe:ingerir --empresa=30 --tipo=NFSE --max-consultas=3 --pausa=8
dev.cmd dfe:normalizar --empresa=30
```

O cooldown de 3 min não é decoração: reposicionar e consultar na sequência reenvia a **mesma** requisição, e é assim que se toma `656`.

### Reprocessar depois de corrigir parser

Sem tocar em fonte externa:

```
dev.cmd dfe:normalizar --status=E --debug --limit=5
dev.cmd dfe:normalizar --status=E
```

### Voltar um lote para reprocessamento

```sql
update poseidon.dpc_dfe_documento
   set status_process = 'P', qtd_tentativa = 0
 where cod_dfe_cursor = :cursor and nro_nsu between :a and :b;
commit;
```

E depois `dfe:normalizar`. **Sem nenhuma chamada à SEFAZ** — é o ganho central do desenho em duas etapas.

---

## Três armadilhas que já custaram diagnóstico

**1. O cursor é um token, não um número escolhido por nós.** `nro_ultimo_nsu` é devolvido pela fonte e só pode ser **continuado**. O `xMotivo` do 656 é literal: *"Deve ser utilizado o ultNSU nas solicitações subsequentes"*. Enviar 0 depois de já ter recebido um `ultNSU`, ou enviar um NSU obtido por `consChNFe`, dá 656. Foram **4 bloqueios** até entender.

E a consequência mais séria: nem a SEFAZ nem o ADN guardam a posição de leitura — ela existe **somente** em `dpc_dfe_cursor`. Perder essa coluna não tem reconstrução. Por isso `avancaCursor` usa `greatest()`: retroceder é impossível por construção, não por disciplina do chamador.

**2. `CURSOR_TRAVADO` não tem saída automática conhecida.** Se o cursor apontar para faixa expurgada e a fonte não avançar, o fluxo **para**. Não reposicione para valor arbitrário: gera 656 e bloqueia o certificado inteiro. O procedimento correto de retomada precisa ser perguntado à SEFAZ — ver [12_sefaz-656-consumo-indevido.md](12_sefaz-656-consumo-indevido.md), pergunta 5.

**3. Atraso desconhecido não é atraso zero.** A SEFAZ informa `maxNSU`; o **ADN não**. Nesse caso `nro_maximo_nsu` fica 0 e o atraso é **nulo** — o monitor mostra `-`. Nunca calcule `maximo - ultimo` sem checar `maximo >= ultimo`, senão aparece atraso negativo e o total de backlog encolhe, escondendo o atraso real dos outros fluxos.

---

## Cota: dois domínios independentes

| Domínio | Fluxos | Regra |
|---|---|---|
| `SEFAZ` | `NFE` `CTE` `MDFE` | cota do **CNPJ de 14 dígitos** (NT 2014.002 item 3.11.4.1); `consNSU`/`consChNFe` somados: 20/hora |
| `ADN` | `NFSE` | sem limite publicado |

Isso importa na prática: um bloqueio da SEFAZ aplica espera a **todos** os fluxos do domínio SEFAZ — porque todas as filiais usam o e-CNPJ da matriz e saem do mesmo IP — mas **não** pausa a captura de NFS-e, e vice-versa.

O ADN sinaliza fim de fila com **HTTP 404 + erro `E2220`**, não com um 200. Isso é comportamento normal e o command reporta `EM DIA`, não erro.

---

## Documentos relacionados

Todo o material do modulo esta no mesmo hub — **`workspace/.claude/docs/nfe_dfe/`**,
[indice aqui](readme.md).

| Preciso de… | Onde |
|---|---|
| O comportamento da SEFAZ: cStat, 656, cota, NSU, eventos | [02_conhecimento-sefaz.md](02_conhecimento-sefaz.md) |
| O motor: desenho, parametros, defeitos ja vividos, medicoes | [03_conhecimento-motor.md](03_conhecimento-motor.md) |
| Para que serve cada uma das 13 tabelas | [04_dados-tabelas.md](04_dados-tabelas.md) |
| Modelo de dados coluna a coluna, para montar tela | [05_dados-consumo-frontend.md](05_dados-consumo-frontend.md) |
| Achar um script | [09_catalogo-scripts.md](09_catalogo-scripts.md) |
| Subir em um ambiente | [08_operacao-runbook-deploy.md](08_operacao-runbook-deploy.md) |
| Instalar ou alterar a base | [07_ddl-instalacao.md](07_ddl-instalacao.md) |
| A investigacao do `cStat 656` | [12_sefaz-656-consumo-indevido.md](12_sefaz-656-consumo-indevido.md) |
| A decisao sobre a Qive, para a gestao | [01_decisao-qive.md](01_decisao-qive.md) |
| A tela de monitoramento | [13_tela-monitor-dfe.md](13_tela-monitor-dfe.md) |
