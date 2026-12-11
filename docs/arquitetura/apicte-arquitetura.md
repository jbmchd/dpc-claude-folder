# ApiCTE — Arquitetura

**ApiCTE** é a API de **CT-e** (Conhecimento de Transporte Eletrônico, modelo 57) do ecossistema DPC: monta o XML do CT-e a partir de notas fiscais de saída, assina com o certificado digital da empresa, envia à **SEFAZ** (via `nfephp-org/sped-cte`), grava o retorno, cancela, gera o **DACTE** em PDF e **integra o CT-e ao ERP Consinco** (nota de entrada + título a pagar). É uma aplicação **Lumen 5.8**, com banco **Oracle** (schemas `poseidon` e `consinco`) e **PostgreSQL** (schema `acesso`, só para resolver o usuário do JWT).

O único consumidor HTTP é o **DPC (Vue)**, nas telas *Faturamento → CT-e* e *Contabilidade → Parâmetros*, via `ENDERECO_APICTE`. Além da API HTTP, dois commands agendados (`integrar-cte`, `integrar-cgo`) rodam por cron.

> O projeto é um **repositório Git próprio** (`dpcdistribuidor/apicte`, branches `master` e `dev`) dentro da pasta do workspace — não faz parte do repositório do DPC/ApiDPC.

---

## Stack técnica

| Tecnologia | Versão | Uso |
|---|---|---|
| **Lumen** | 5.8 (`laravel/lumen-framework 5.8.*`, instalado 5.8.12) | Micro-framework com `withFacades()` e `withEloquent()` |
| **PHP** | `>=7.1.3` no composer; **7.4** em produção (`php:7.4-fpm`) | Linguagem |
| **nfephp-org/sped-cte** | `dev-master#358cad1` (commit fixado) | Montagem, envio, cancelamento e consulta de CT-e |
| **nfephp-org/sped-common** | 5.1.16 (exige PHP ≥ 7.4) | Certificado (`Certificate::readPfx`), assinatura, comunicação SOAP/cURL |
| **m-galdino/sped-doc-aux** | `dev-master` | Geração do DACTE em PDF (fork do `sped-da`) |
| **yajra/laravel-oci8** | 5.8.* | Driver Oracle (ext. `oci8` + `pdo_oci`, Instant Client 12.1) |
| **firebase/php-jwt** | ^6.0 (instalado 6.10) | Validação do JWT (HS256) |
| **ext-soap** | — | `sped-cte` usa `SoapClient`/`SOAPHeader`; **sem ela o envio e o status da SEFAZ quebram** |
| **nginx + PHP-FPM** | alpine / 7.4 | Servidor (host **8017** → 80) |
| **cron** | — | Roda `artisan schedule:run` a cada minuto |

---

## Arquitetura e padrões

```mermaid
flowchart TB
    subgraph clients [Consumidores]
        DPC[DPC Vue<br/>Faturamento · Parâmetros]
        CRON[cron — scheduler]
    end
    subgraph api [ApiCTE — Lumen 5.8]
        MW[Middleware cors + jwt]
        CTRL[Controllers<br/>CTe · Numero · Parametro · Cobranca · ...]
        CMD[Commands<br/>integrar-cte · integrar-cgo]
        SVC[IntegracaoCteService<br/>CT-e → Consinco]
        REPO[Repositories]
        CTEREPO[CTeRepository<br/>SEFAZ]
        DA[DaRepository<br/>DACTE PDF]
        MOD[Models — ModelBase]
    end
    subgraph data [Dados]
        ORA[(Oracle<br/>poseidon · consinco)]
        PG[(PostgreSQL<br/>acesso.dim_usuario)]
    end
    subgraph ext [Externos]
        SEFAZ[SEFAZ<br/>CT-e 4.00]
    end
    DPC --> MW --> CTRL --> REPO
    CRON --> CMD --> SVC
    CMD --> REPO
    CTRL --> SVC
    REPO --> CTEREPO --> SEFAZ
    REPO --> DA
    REPO --> MOD --> ORA
    SVC --> REPO
    CTRL --> PG
```

**Padrões aplicados:**

- **Camadas:** rota → Controller → Repository → Model → Oracle. Diferente do [ApiNFE](apinfe-arquitetura.md), aqui **os Controllers são pesados** (`CTeController::gerarCTe` tem ~430 linhas e orquestra 15 repositories, transação e envio à SEFAZ). A única classe de `Services/` é `IntegracaoCteService`.
- **Repository sem contrato:** `BaseRepository` é abstrata e só traz `getSysdate()`. Cada repository define o que precisa (`showAll`, `show`, `store`, `update`…).
- **Dois tipos de repository:** os de **tabela** (um por model `Dpc*`) e os de **integração** — `CTeRepository` (SEFAZ, recebe a empresa emitente no construtor e carrega o certificado dela), `DaRepository` (PDF) e `CteCgoRepository` (procedures do Consinco).
- **Model = query builder, não Eloquent puro:** os models estendem `ModelBase` e expõem `protected function showAll($params, $return_data = true)` montando `DB::connection(...)->table(...)`. `$fillable` é a **lista de colunas do `SELECT`** (não é mass-assignment). Os repositories chamam `Model::showAll()` estaticamente — funciona porque o método é `protected` e cai no `__callStatic` do Eloquent.
- **Conexão por model:** `$this->connection = env('DB_CONNECTION_ORACLE')` no `__construct`, permitindo alternar teste/produção sem tocar em código.
- **Resposta padrão:** `{ "error": 0|1, "mensagem": "...", ...dados }` — **`mensagem`**, como no ApiNFE (a ApiDPC usa `msg`).
- **Exceção sobe, não é engolida:** na maioria dos `catch` o controller monta `$retorno['mensagem']` e depois faz `throw $e`. O que o cliente recebe, então, é a resposta do `Handler` (HTML de erro com `APP_DEBUG=true`), **não** o JSON com `mensagem`.

---

## Organização de pastas

```
ApiCTE/
├── app/
│   ├── Console/
│   │   ├── Commands/IntegrarCte.php     # integrar-cte  — CT-e → Consinco (20h)
│   │   ├── Commands/IntegrarCteCgo.php  # integrar-cgo  — recebimento de CT-e de terceiros (2h)
│   │   └── Kernel.php                   # scheduler com guard RUN_SCHEDULE
│   ├── Http/
│   │   ├── Controllers/                 # CTe, Numero, Parametro, Cobranca, Pessoa, NotaFiscal, ...
│   │   └── Middleware/                  # JwtMiddleware, CorsMiddleware (+ scaffold Authenticate/Example)
│   ├── Repositories/                    # 35 repositories + BaseRepository
│   ├── Services/IntegracaoCteService.php
│   ├── Exceptions/Handler.php
│   ├── ModelBase.php
│   └── Dpc*.php, GeEmpresa.php, ...     # ~40 models na raiz de app/ (inclui ModelBase, User, UserOracle)
├── bootstrap/app.php                    # facades + eloquent + middlewares + rotas
├── config/database.php                  # pgsql, pgsql_tst, oracle, oracle_tst (único config)
├── docker-compose/                      # cron, nginx, php.ini, www.conf
├── routes/web.php                       # todas as rotas
├── storage/imagem/logoDPC.png           # logo do DACTE
├── Dockerfile · docker-compose.yml · build.run
└── laradock/                            # cópia vendored do Laradock (não usada pelo app)
```

---

## Endpoints

Todos em [routes/web.php](../../../ApiCTE/routes/web.php). Protegidos = grupo `['cors', 'jwt']`. **Todas as rotas de negócio são `POST` sob o prefixo `/cte`.** Token **sempre** em query string: `?token=<JWT>`.

| Rota (`/cte/...`) | Controller | Descrição |
|---|---|---|
| `gerar` | CTe | **Emite** CT-e(s): monta, grava, envia à SEFAZ e grava o retorno |
| `cancelar` | CTe | Evento de cancelamento (exige `permitir_cancelar_cte = 1` em `consinco.dpc_usuario`) |
| `download` | CTe | XML + DACTE (PDF em base64) |
| `integrar` | CTe | Integra DACTEs ao Consinco (`IntegracaoCteService`) |
| `consultar` | CTe | **Desativada** — devolve `error 1 "Opção desativada pela Sefaz."` |
| `importar-txt` · `savar-info-xml` | CTe | Importação de arquivo TXT / de XMLs de NF-e para `dpc_cte_nota_fiscal` (`savar` é o nome real da rota) |
| `busca-grupo-processado` · `busca-dacte` | CTe | Listagens da tela de consulta |
| `consulta-status-sefaz` | CTe | `sefazStatus` da UF da empresa (**único teste ponta a ponta sem efeito colateral**) |
| `numero/{buscar,salvar}` | CTeNumero | Numeração (próximo número por empresa/modelo/série/ambiente) |
| `parametro/{buscar,salvar}` | CTeParametro | Parâmetros de emissão (CFOP, modal, RNTRC, ...) |
| `cobranca/{buscar,salvar,buscar-especie}` | CTeCobranca | Regras de cobrança do frete |
| `destinatario-global/{buscar,salvar}` | DestinatarioGlobal | Destinatário para CT-e globalizado |
| `nota-fiscal/{buscar,cadastrar-nf-manual}` | CTeNotaFiscal | NFs elegíveis para CT-e |
| `pessoa/{buscar,salvar}` | CTePessoa | Remetente/destinatário/emitente |
| `parametro-integracao/{buscar,salvar}` | CTeParametroIntegracao | Parâmetros da integração com o Consinco |
| `divergencia/{buscar,validar-divergencia-pendente}` | CTeDivergencia | Divergências de integração |
| `inutiliza/*` | CTeInutiliza | **Comentadas em `routes/web.php`** ("Desativado pela Sefaz") |
| `GET /api/status` · `GET /` | — | Públicas: health check e versão do Lumen |

> **Descompasso com o front:** o DPC ainda tem rota e tela ativas (`InutilizarSequenciaCTe`, `DetalheInutilizacaoCTe`) que chamam `inutiliza/buscar`, `inutiliza/inutiliza-sequencia`, `inutiliza/buscar-inutiliza-processada` e `inutiliza/download` — rotas que **não existem** mais na API (a API responde **405**, porque o catch-all `OPTIONS` casa o path). A chamada a `consultar` no `ConsultarCTe.vue` já está comentada. Ver [Dívida técnica](#dívida-técnica-identificável).

---

## Fluxos principais

### 1. Emissão (`POST /cte/gerar`)

O coração do projeto. Tudo corre **dentro de uma transação Oracle** aberta no início do método.

```mermaid
sequenceDiagram
    participant U as DPC (Processar CT-e)
    participant C as CTeController
    participant R as Repositories
    participant T as CTeRepository
    participant Z as SEFAZ
    participant O as Oracle
    U->>C: gerar (cod_empresa, cod_parametro, cod_cobranca, nota_fiscal[], tomador, ...)
    C->>O: BEGIN
    C->>R: empresa, cobrança, parâmetro, cidades origem/término
    C->>O: grava dpc_cte_grupo_processado
    C->>R: NFs → agrupa em DACTEs (montaDadosDacte)
    loop cada DACTE
        C->>R: próximo número (dpc_cte_numero) e incrementa
        C->>R: remetente / destinatário (ou destinatário global)
        C->>T: montaCTe → XML assinado + chave
        C->>O: grava dacte, origem prestação, NFs do dacte, XML
    end
    loop cada XML
        C->>T: enviaCTe
        T->>Z: sefazEnviaCTe
        Z-->>T: cStat (100 = autorizado)
        C->>O: salvaRetornoSefaz (dpc_cte_dacte_retorno_sefaz)
    end
    C->>O: COMMIT
    C-->>U: {error 0, mensagem, retorno_sefaz[]}
```

Detalhes que importam:

- **Numeração:** `dpc_cte_numero.nro_proximo` é lido por empresa + modelo + série + **`TIPO_AMBIENTE`** e incrementado a cada DACTE. Sem linha para o ambiente atual, devolve *"Não existe número de DACTE correspondente as configurações."*.
- **`error: 0` não significa autorizado.** O controller devolve `Dados enviados para a Sefaz com sucesso!` mesmo quando a SEFAZ rejeitou. O resultado real está em **`retorno_sefaz[]`** (cada item com `error`, `cStat`, `xMotivo`, `nProt`). `enviaCTe` marca `error = 1` para qualquer `cStat ≠ 100`.
- **Tomador:** `0` = remetente, `3` = destinatário. Com **destinatário global** (`cod_dest_global`), o destinatário vira "DIVERSOS" e as NFs passam por `validaNotaFiscalParaGeracaoDacte`.
- **Regra de MG:** emitente em MG com origem fora de MG força a observação *"Frete iniciado em UF diferente de MG: ICMS pago por meio do documento de arrecadação anexo."*.
- **IBS/CBS (reforma tributária):** `cst`, `class_trib` e alíquotas (`aliquota_cbs 0.9`, `aliquota_ibs 0.1`) estão **hardcoded** no controller ("aguarda validação"). O CT-e é gerado com esses valores, mas o `store` do dacte os mantém comentados.
- **Data de emissão** pode ser escolhida pelo usuário (feature 2549) e o **término da prestação** pode ser alterado (`seqcidade_termino`, PR #46).

### 2. Cancelamento (`POST /cte/cancelar`)
Valida `permitir_cancelar_cte` do usuário (Oracle `consinco.dpc_usuario`), resolve o modelo pela chave e chama `sefazCancela`. `cStat` 101, 135 ou 155 = sucesso: grava `dpc_cte_dacte_cancelado` e o XML do evento em `dpc_cte_dacte_xml.xml_cancelado`. `DpcCteDacte` calcula a coluna `bloqueio_cancelamento` (1 quando passaram mais dias que `dias_cancelamento` do parâmetro), que a listagem devolve para o front.

### 3. Download / DACTE (`POST /cte/download`)
Prioridade do XML: **cancelado** (se houver) → senão, se `xml_com_protocolo = 1`, **consulta a chave na SEFAZ** (`consultaChaveCTe`), grava o XML protocolado e passa a `2` → senão o XML já salvo. Gera o PDF com `Dacte` (`sped-doc-aux`) e devolve `{xml, pdf (base64)}`.

> Pegadinha de nome: o XML protocolado retornado pela consulta é gravado na coluna **`xml_cancelado`** (mesma do cancelamento). Não "corrigir" sem checar quem lê essa coluna.

### 4. Integração com o Consinco (`integrar` e `integrar-cte`)

```mermaid
flowchart LR
    A[DACTE autorizado<br/>cStat 100 ou 135] --> B[IntegracaoCteService]
    B -->|param. de integração da empresa| C[(rf_notamestre<br/>rf_notaitem)]
    B --> D[(fi_inttitulo<br/>fi_inttituloope)]
    D --> E[integrarTituloAutomaticoConsinco]
    B --> F[(dpc_cte_dacte_integrado<br/>seqnota)]
```

- Uma única transação para o lote inteiro; cada DACTE vira um item de `$dacteSituacao` com `tipo_error` (`0` ok · `1` rejeitado/erro ao montar · `2` já existe no Consinco).
- Pula DACTE com `cod_status > 201` (rejeitado) e detecta duplicidade por `nronota + nroempresa + seqpessoa + serie`.
- **Agendado (`integrar-cte`, 20:00):** seleciona DACTEs com `cstat` em (100, 135), sem `seqnota`, sem divergência pendente e emitidos **exatamente há 2 dias** (`trunc(sysdate) - trunc(dt_emissao) = 2`). Quem não for integrado nessa janela de um dia **só entra por ação manual** (`POST /cte/integrar`).

### 5. Recebimento de CT-e de terceiros — CGO (`integrar-cgo`, 02:00)
Lê `poseidon.dpc_itg_cte_recebimento` com `situacao = 'P'` e `data_integracao = hoje` (linhas criadas pelas telas de CT-e Recebimento do DPC, via **ApiDPC**, que tem seu próprio `CteCgoRepository` e as rotas `cte-recebimento/*`). **Marca todas como `A` antes de processar** — se o processamento falhar, a linha não volta a `P`. Por item: cria/atualiza `consinco.mrl_nfeimportacao`, chama as procedures `PKG_RECEBCTE.SP_CONSISTEIMPCTE` e `SP_GRAVAINCONSISTENCIACTE` e confere `consinco.orf_existenota`.

### 6. Divergências
`dpc_cte_divergencia` registra DACTE que não integra. O tipo em uso é `TSCC` (tomador de serviço sem cadastro no Consinco); `DEC` só aparece em código comentado (`verificarDivergencia`, hoje desativado). `validar-divergencia-pendente` reavalia as pendentes e marca como resolvidas (`status 0`) as que passaram a ter `seqpessoa`.

---

## Autenticação

| Aspecto | Detalhe |
|---|---|
| Método | JWT HS256 (`firebase/php-jwt` 6.x), validado em `JwtMiddleware` |
| Emissor | **O ApiCTE não emite token** — consome o JWT emitido pela ApiDPC (mesmo `JWT_SECRET`) |
| Transporte | **Somente query string** `?token=<JWT>` — o middleware lê `$request->get('token')`; header `Authorization` é ignorado |
| Payload usado | apenas `sub` → `user_id` |
| Propagação | `$request->auth = ['user_id' => $sub]` (padrão Lumen 5.x — ver nota abaixo) |
| Leitura no controller | `$request->auth['user_id']` no construtor |
| Usuário | `acesso.dim_usuario` (PostgreSQL, conexão **default**), model `App\User`; permissões extras em `consinco.dpc_usuario` (`UserOracle`) |
| Erros | `401 {"error":"Token not provided."}` · `400` expirado · `400 {"error":"An error while decoding token."}` |

> Aqui o `$request->auth = [...]` **é o padrão correto** (Lumen 5.8). Não migrar para `$request->attributes->set(...)` — isso é do [ApiNFE (Lumen 10)](apinfe-arquitetura.md) e quebraria todos os controllers.

> **Atenção:** o erro do middleware usa a chave **`error`** (string), diferente do `error` numérico + `mensagem` das respostas de negócio.

---

## Banco de dados

Quatro conexões em [config/database.php](../../../ApiCTE/config/database.php): `oracle`, `oracle_tst`, `pgsql`, `pgsql_tst`. O default é `env('DB_CONNECTION')`, que aponta para **`pgsql`/`pgsql_tst`** (é onde vive `acesso.dim_usuario`). Os models de negócio usam `env('DB_CONNECTION_ORACLE')`. As duas conexões Oracle têm `PDO::ATTR_PERSISTENT => true`.

| Objeto | Schema | Papel |
|---|---|---|
| `dpc_cte_dacte` | `poseidon` | O CT-e emitido (chave, número, valores, tomador) |
| `dpc_cte_dacte_retorno_sefaz` | `poseidon` | `cstat`, `nprot`, `xmotivo` do envio |
| `dpc_cte_dacte_xml` | `poseidon` | XML gerado, XML protocolado/cancelado e flag `xml_com_protocolo` |
| `dpc_cte_dacte_cancelado` · `_consultado` · `_integrado` | `poseidon` | Estados posteriores (`integrado.seqnota` liga ao Consinco) |
| `dpc_cte_dacte_nota_fiscal` · `_origem_prestacao` | `poseidon` | NFs do CT-e e município de origem |
| `dpc_cte_grupo_processado` (`_lote_processado` legado) | `poseidon` | Uma execução de "gerar" (empresa, parâmetro, cobrança, tomador) |
| `dpc_cte_numero` | `poseidon` | Numeração por empresa/modelo/série/ambiente |
| `dpc_cte_parametro` · `_cobranca` · `_destinatario_global` | `poseidon` | Configuração de emissão |
| `dpc_cte_nota_fiscal` · `_pessoa` | `poseidon` | NFs e pessoas importadas |
| `dpc_cte_param_inte` (+ `_nf`, `_nf_item`, `_transporte`) | `poseidon` | Parâmetros da integração com o Consinco |
| `dpc_cte_divergencia` · `_tipo_divergencia` | `poseidon` | Divergências |
| `dpc_cte_inutiliza` · `_processada` | `poseidon` | Inutilização (**funcionalidade desativada**) |
| `dpc_file_import*` · `dpc_file_param_import` | `poseidon` | Importação de TXT (`id_projeto = 'ADRLGCTe'`) |
| `dpc_itg_cte_recebimento` · `dpcv_cte_recebimento` | `poseidon` | Fila/visão do recebimento (CGO) |
| `dpc_conta_certif_digital_emp` | `poseidon` | **Certificados PFX por empresa** (base64 + senha criptografada) |
| `ge_empresa`, `ge_cidade`, `fi_especie` | `consinco` | Cadastros |
| `rf_notamestre`, `rf_notaitem`, `fi_inttitulo`, `fi_inttituloope`, `mrl_nfeimportacao` | `consinco` | Destino da integração |
| `dpc_usuario` | `consinco` | Permissões (`permitir_cancelar_cte`) |
| `dim_usuario` | `acesso` (PG) | Usuário do JWT |
| `consinco.dpcf_desconvertesenhas()` | — | Função usada para ler a senha do PFX |
| `PKG_RECEBCTE.SP_*`, `orf_existenota` | `consinco` | Procedures/funções do recebimento de CT-e |

### Certificado digital
`CTeRepository::__construct($empresa)` busca o PFX em `dpc_conta_certif_digital_emp` (`status = 1`, por `nroempresa`), descriptografa a senha com `dpcf_desconvertesenhas` e chama `Certificate::readPfx()`. **Cada instância de `CTeRepository` é amarrada a uma empresa**; sem certificado ativo, `$buscaCertificado[0]` estoura. O model **nunca** deve expor a coluna `certificado` no `$fillable` (há comentário no código pedindo isso).

> A variável `CERT_PASSOWORD` do `.env` **não é lida por nenhum código** — a senha vem do banco.

---

## Ambiente e deploy

- **Containers:** `apicte-app` (PHP 7.4-fpm + Instant Client 12.1 + cron) e `apicte-nginx` (porta **8017** → 80). Subida: `./build.run` (faz `composer self-update --2` e `composer install` dentro do container). O `Dockerfile` instala `soap`, `oci8 2.2.0`, `pdo_oci`, `pgsql`, `pdo_pgsql`, `zip`, `mbstring`, `gd`, etc. A imagem usa Debian Buster via `archive.debian.org` (EOL).
- **Timeouts generosos:** nginx com `fastcgi_read_timeout 1800s`.
- **Scheduler:** o cron do container roda `artisan schedule:run` a cada minuto, mas o `Kernel` só agenda com **`RUN_SCHEDULE=1`** (default `0`).
- **Ambiente SEFAZ:** `TIPO_AMBIENTE` (**1 = produção, 2 = homologação**) alimenta `tpAmb` do `config.json` do `sped-cte`, a `ide->tpAmb` do XML, a busca de numeração e a consulta de status. **É a variável mais perigosa do projeto:** com `1` qualquer `gerar` emite CT-e **real**, ainda que o banco seja de teste.
- **URLs por ambiente (consumidas pelo DPC):** dev `http://devdpc.local:8017/`, alpha `https://apicte.alpha.dpcnet.com.br/`, beta `https://apicte.beta.dpcnet.com.br/`, produção `https://apicte.dpcnet.com.br/`.
- **Sem CI/CD no repositório** (não há `.github/`). Branches: `master` e `dev`.

### Execução local sem Docker (Windows)

O repositório assume containers, mas o ambiente de desenvolvimento em uso roda **direto na máquina**, no mesmo Apache do `xampp-multi` que serve a ApiDPC e a ApiNFE. Montado e verificado em 11/12/2026.

| Item | Valor |
|---|---|
| PHP | `D:\Joabe\Documents\dev\infra\xampp-multi\php\php.exe` (**7.2.33**). O `php` do `PATH` é 8.2 e **não serve**: Lumen 5.8 não roda em PHP 8 |
| Por que 7.2 e não 7.3/7.4 | é o único PHP local com `oci8` **e** `pdo_pgsql` |
| Dependências | `php72 composer.phar install --ignore-platform-reqs` (o `sped-common` declara PHP ≥ 7.4; com a flag, o Composer 2 não gera `platform_check.php`) |
| Extensões | `oci8_12c`, `pdo_pgsql`, `openssl`, `curl`, `mbstring`, `dom`, `zip` e **`soap`** — a `soap` vem comentada no `php.ini` (`;extension=soap`) e precisa ser habilitada |
| Servidor | vhost do Apache em `*:8017` (`httpd-vhosts-joabe.conf`), `SetHandler application/x-httpd-php72` + `Action … "/php-cgi/php-cgi.exe"`, igual ao da ApiDPC. É a mesma porta que o `dev.env.js` do DPC espera (`http://devdpc.local:8017/`) |
| Oracle | descriptor TNS **inline** no `.env` (`DB_TNS_ORACLE_TST="(DESCRIPTION=…127.0.0.1…1521…SERVICE_NAME=homolog)"`), pois não há `tnsnames.ora` |
| Postgres | `DB_HOST_PGSQL_TST=127.0.0.1`, `DB_PORT_PGSQL_TST=15432` |
| Túnel | `ssh -N tunnel-dpc` precisa estar de pé (1521 Oracle homolog, 1522 Oracle produção, 15432 Postgres teste) |
| `TIPO_AMBIENTE` | **`2`** no `.env` local |

Como o PHP é CGI, **mudanças no `php.ini` valem na próxima requisição** (sem reiniciar o Apache); mudanças no vhost exigem reiniciar o Apache.

Teste de fumaça (sem efeito colateral): `GET /api/status` → 200; `POST /cte/numero/buscar?token=…` → 200 com dados do Oracle; `POST /cte/consulta-status-sefaz?token=…` com `cod_empresa=8` → `cStat 107` em homologação.

---

## Riscos técnicos

| Risco | Impacto |
|---|---|
| **Chave privada versionada** (`aplicativosdpc.com.key` na raiz e em `laradock/apache2/`, com os `.crt`) | Certificado TLS do domínio exposto a quem tem acesso ao repo; exige rotação |
| **`.env.example` com segredos reais** (usuários/senhas Oracle e PG, `JWT_SECRET`, URL de webhook do Discord) | Segredos efetivos em texto claro no git |
| **Transação aberta durante o envio à SEFAZ** em `gerarCTe` | Se algo falhar **depois** de uma autorização (ex.: gravar o retorno do 2º CT-e), o `rollBack` desfaz dacte/numeração locais, mas o CT-e **continua autorizado** na SEFAZ → número reaproveitado e CT-e órfão |
| `error: 0` mesmo com rejeição da SEFAZ | Cliente que olhar só o `error` raiz acha que emitiu; precisa ler `retorno_sefaz[]` |
| `if ($value->tipo_divergencia = 'TSCC')` em `validarDivergenciaPendente` (**atribuição**, não comparação) | Sempre verdadeiro: toda divergência pendente é tratada como `TSCC` |
| Integração automática só pega DACTE emitido **há exatamente 2 dias** | Se o cron não rodar naquele dia (ou `RUN_SCHEDULE=0`), o CT-e nunca entra sozinho |
| `integrar-cgo` marca `P → A` **antes** de processar | Falha no meio deixa linhas em `A` sem retry automático |
| **Token em query string** | JWT vaza em access log do nginx, histórico e referer |
| `Access-Control-Allow-Origin: *` com `Allow-Credentials: true` | Combinação inválida/insegura; navegadores a rejeitam |
| `buscaConteudoCertificado` concatena `cod_empresa`/`status` em `whereRaw` | Valores hoje vêm do banco, mas é SQL por concatenação |
| Controllers com `throw $e` após montar `$retorno` | Com `APP_DEBUG=true` o cliente recebe HTML de erro (>500 KB); com `false`, body vazio |
| `showAll` sem limite em `nota-fiscal/buscar` | Chamada sem filtro passa de 90 s (observado em 11/12/2026, base de teste); o front sempre filtra |
| Dependências no fim da vida (PHP 7.4, Lumen 5.8, Debian Buster EOL, Instant Client 12.1, `sped-cte dev-master`) | Sem patch de segurança; qualquer `composer update` pode quebrar o XML |
| **Quase sem testes** (só `ExampleTest`) | Fluxos fiscais sem rede de segurança |

---

## Dívida técnica identificável

- **Segredos:** remover `.key`/`.crt` do histórico, rotacionar certificado, `JWT_SECRET`, senhas e o webhook; sanear o `.env.example`.
- **Front × API:** as telas de **inutilização** do DPC (rota ativa) apontam para endpoints que a API desativou. Remover as telas ou reativar as rotas.
- **Separar emissão de gravação:** gravar o CT-e e o número **antes** de enviar, ou persistir o retorno da SEFAZ fora da transação principal, para não perder autorização.
- **Retorno honesto de `gerar`:** devolver `error ≠ 0` (ou um campo agregado) quando algum CT-e for rejeitado.
- **Controllers magros:** extrair `gerarCTe` (~430 linhas) para um Service, como já foi feito com a integração.
- **IBS/CBS:** tirar valores hardcoded do controller e ler do parâmetro/nota quando a regra for validada.
- **Limpar o repositório:** `laradock/` inteiro, `composerOLD.lock`, `Example*`, código comentado em `consultaCTe`.
- **`BaseRepository` sem contrato:** definir interface mínima (`showAll`/`store`/`update`) ou assumir a ausência conscientemente.
- **Aceitar o token no header `Authorization`**, mantendo a query string por compatibilidade.
- **Duplicação com a ApiDPC:** `CteCgoRepository`, `DpcItgCteRecebimento` e `DpcvCteRecebimento` existem nos dois projetos — mudar um exige olhar o outro.
- **Testes:** ao menos cobertura de montagem de chave/DV (`montaChave`, `calculaDV`) e de `IntegracaoCteService`.

---

## Referências

- Convenções de código: [apicte-convencoes.md](../regras/alterar-codigo/apicte-convencoes.md)
- Checklists: [bug](../regras/alterar-codigo/apicte-checklist-corrigir-bug.md) · [feature](../regras/alterar-codigo/apicte-checklist-nova-feature.md)
- Projeto irmão (também Lumen, mas 10): [apinfe-arquitetura.md](apinfe-arquitetura.md)
- Visão do ecossistema: [visao-geral-ecossistema-dpc.md](visao-geral-ecossistema-dpc.md)
- Domínio fiscal (SEFAZ/CT-e): **não usar Context7** — ver a exceção em `.claude/CLAUDE.md` e consultar o Portal Nacional do CT-e (`cte.fazenda.gov.br`) e bases de provedores.
