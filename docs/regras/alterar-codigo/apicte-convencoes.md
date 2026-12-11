# ApiCTE — Convenções de código

> Backend PHP / **Lumen 5.8** (não é Laravel completo, e **não é o Lumen 10 do ApiNFE**). Aplicar em `ApiCTE/app/**/*.php` e `ApiCTE/routes/**`.
> Runtime de produção: **PHP 7.4**. Regras transversais (não refatorar fora de escopo, não alterar `node_modules`, comentários em PT) estão em `CLAUDE.md`.

Ver também: [apicte-arquitetura.md](../../arquitetura/apicte-arquitetura.md) · [apidpc-oracle-padroes.md](apidpc-oracle-padroes.md) · projeto irmão: [apinfe-convencoes.md](apinfe-convencoes.md)

## Compatibilidade de PHP (não regredir)
- Escrever para **PHP 7.4** (`composer.json` aceita `>=7.1.3`, o container roda 7.4). **Proibido** sintaxe de 8.x: `match`, `??=`, *named arguments*, *constructor promotion*, `?->`, `str_contains`/`str_starts_with`. Arrow function `fn()` e *typed properties* existem a partir da 7.4 — evitar mesmo assim, porque o ambiente local roda **PHP 7.2** (ver arquitetura).
- `php -l` **não pega** incompatibilidade de versão em runtime; validar chamando a rota.
- Não rodar `composer update`: `sped-cte` está fixado em `dev-master#358cad1` e `sped-doc-aux` em `dev-master`. Mudar a versão pode alterar o XML do CT-e.

## Cuidados de Lumen 5.8 (não regredir)
- **`$request->auth = [...]` é o padrão correto aqui** (`JwtMiddleware` grava, os controllers leem `$request->auth['user_id']` no construtor). Não migrar para `$request->attributes->set()` — isso é do ApiNFE (Lumen 10).
- `bootstrap/app.php` liga `withFacades()` e `withEloquent()`; os middlewares `jwt` e `cors` são `routeMiddleware`. Não remover.
- O JWT é decodificado com `JWT::decode($token, new \Firebase\JWT\Key(env('JWT_SECRET'), 'HS256'))` (assinatura da `firebase/php-jwt` 6).
- `App\Providers\AppServiceProvider` registra `Yajra\Oci8\Oci8ServiceProvider`. Sem ele, o driver `oracle` some.
- O único arquivo de `config/` é `database.php`. Config nova: criar o arquivo **e** chamar `$app->configure('<nome>')` em `bootstrap/app.php`.
- `Handler::report/render` usam `Exception` (não `Throwable`) — correto para 5.8; não "atualizar".

## Controllers (`app/Http/Controllers/`)
- Estende `Controller`, namespace `App\Http\Controllers`.
- Construtor recebe `Request` e guarda `$this->userId = $request->auth['user_id']` e `$this->token = $request->token`.
- Parâmetros via `$request->all()`; **`unset($params['token'])` antes de repassar** ao repository/model (o token cairia nos filtros).
- Instancia repositories com `new` e delega. Regra de negócio nova **não** entra no controller — o `CTeController::gerarCTe` (~430 linhas) é dívida conhecida, não modelo. Orquestração longa vai para `app/Services/` (modelo: `IntegracaoCteService`).
- Sempre `return response()->json($retorno)`. Nunca `echo`/`print_r`/`die` (existem restos comentados; não copiar).
- Usuário logado: `User::find($this->userId)->usuario` (grava em `created_by`). Permissões finas vêm de `UserOracle` (`consinco.dpc_usuario`), como em `permitir_cancelar_cte`.
- Em `catch`, o padrão do projeto é montar `$retorno['error'] = 1; $retorno['mensagem'] = '...'` **e fazer `throw $e`** (o log fica com o Handler). Ao mexer num método, **manter** esse comportamento; não trocar por `return` sem alinhar, porque o front hoje já convive com ele.

## Repositories (`app/Repositories/`)
- Estende `BaseRepository` (abstrata; só tem `getSysdate()`), namespace `App\Repositories`.
- Repository de **tabela**: métodos `store($params)`, `update($where, $params)`, `showAll($params, $return_data = true)` e `show($cod)`. `store` instancia o model, atribui coluna a coluna, `save()` e **devolve a PK**. `show` devolve `->toArray()`; `showAll` devolve Collection (ou `int` quando `$return_data = false`).
- Repository de **integração**: `CTeRepository` (SEFAZ — o construtor recebe o array da empresa emitente e carrega o certificado dela), `DaRepository` (PDF), `CteCgoRepository` (procedures do Consinco). Não misturar com acesso a tabela.
- Transação quando gravar em mais de uma tabela:
  ```php
  $connection = DB::connection(env('DB_CONNECTION_ORACLE'));
  $connection->beginTransaction();
  try { /* ... */ $connection->commit(); }
  catch (\Exception $e) { $connection->rollBack(); throw $e; }
  ```
- **Nunca enviar à SEFAZ com transação local aberta e depois dar rollback.** Autorização na SEFAZ não se desfaz. Hoje `gerarCTe` faz isso (ver riscos na arquitetura); código novo deve persistir o retorno da SEFAZ de forma que não seja revertido.

## Models (`app/*.php`)
- Ficam na **raiz de `app/`** (não em `app/Models/`), estendem `ModelBase` (`$timestamps = false`).
- `$table`, `$primaryKey`, `$connection` e `$fillable` são definidos **no `__construct`**, **sem** chamar `parent::__construct()` (padrão deste projeto — diferente do ApiNFE):
  ```php
  public function __construct()
  {
      $this->table      = "poseidon.dpc_cte_numero";
      $this->primaryKey = "cod_numero";
      $this->connection = env('DB_CONNECTION_ORACLE');
      $this->fillable   = ['n.cod_numero', 'n.nro_proximo', DB::raw('...')];
  }
  ```
- **`$fillable` aqui é a lista de colunas do `SELECT`** (com alias de tabela), não mass-assignment. Por isso `$model->fill($params)` nos `update` recebe o próprio array de colunas — cuidado ao alterar a lista.
- `showAll()` é `protected` e chamado estaticamente (`Model::showAll($params, $return_data)`) via `__callStatic`. Manter a assinatura; com `$return_data = false` devolve `count()`.
- Filtros no padrão `isset($params['x']) && !empty($params['x'])` + `gettype(...) == "array" ? whereIn : where`.
- Paginação/ordenação: `limit` + `offset` (ambos obrigatórios juntos) e `order_by = [{coluna, ordem}]`; sem `order_by`, ordena pela PK `DESC`.
- Sempre qualificar o schema (`poseidon.`, `consinco.`) e usar alias de tabela.
- **Nunca** pôr a coluna `certificado` (PFX) no `$fillable`; só `buscaConteudoCertificado()` a lê.

## Oracle
- Datas do servidor: `DB::raw('sysdate')` ou `DB::raw('SYSTIMESTAMP')`.
- Valor interpolado em `whereRaw` **só** se for numérico controlado; preferir binding (`?`). O `buscaConteudoCertificado` concatena — não copiar.
- Procedure/função do Consinco via `$connection->statement('BEGIN pkg.proc(?); END;', [...])` e `select('select consinco.func(?) as x from dual', [...])`, como no `CteCgoRepository`.
- Validar toda query nova no **MCP DPC** antes de virar código; padrões em [apidpc-oracle-padroes.md](apidpc-oracle-padroes.md). DDL é do DBA — não há migrations.

## Rotas (`routes/web.php`)
- Arquivo único. Rotas autenticadas **dentro** de `Route::group(['middleware' => ['cors', 'jwt']], ...)` e do `prefix => 'cte'`, agrupadas por sub-prefixo (`numero`, `parametro`, ...).
- **Tudo é `POST`** (o front manda filtros no corpo). Manter, mesmo para leitura.
- Sintaxe `'Controller@metodo'`; o namespace vem do `bootstrap/app.php`.
- Rota pública só com decisão explícita do usuário (hoje: `/` e `/api/status`).
- Funcionalidade que a SEFAZ desativou fica **comentada** na rota com o motivo (`inutiliza`); se reativar/remover, conferir o front do DPC.

## Commands (`app/Console/Commands/`)
- Registrar em `Console/Kernel.php` (`$commands`) e agendar **sempre** dentro de `if (env('RUN_SCHEDULE') == 1)`.
- Hoje: `integrar-cgo` às 02:00 e `integrar-cte` às 20:00. Mudar horário/critério muda o que entra no ERP: **avisar**.
- Processar item a item com `try/catch` individual e contador de sucesso/erro (modelo: `IntegrarCteCgo`).
- Command que escreve em ERP/SEFAZ deve ganhar `--dry-run`/filtro pontual antes de ser testado fora de homologação.

## Integração SEFAZ (`sped-cte`)
- Sempre via `CTeRepository` (`NFePHP\CTe\Tools` + `Certificate::readPfx`); config em `json_encode` com `tpAmb = env('TIPO_AMBIENTE')`, `versao 4.00`, `schemes PL_CTe_300`.
- **Qualquer código que use `TIPO_AMBIENTE` precisa ser testado com `2`.** Nunca apontar o ambiente local para `1`.
- Resposta da SEFAZ: `Standardize` → `toStd()`/`toArray()`. Autorizado = `cStat 100`; cancelamento OK = `101`, `135` ou `155`.
- Grave sempre o retorno (`salvaRetornoSefaz`) com `cstat`, `xmotivo`, `nprot`; a integração e as listagens dependem disso.
- Regra fiscal (SEFAZ/CT-e): **não usar Context7** — ver exceção fiscal em `.claude/CLAUDE.md`.

## Resposta padrão da API
```json
{ "error": 0, "mensagem": "...", "numero": [], "qntdNum": 4 }
```
Cada endpoint nomeia as próprias chaves e o DPC lê **por nome** — ao editar endpoint existente, **preservar as chaves**:

| Endpoint | Chaves de dados |
|---|---|
| `numero/buscar` | `numero`, `qntdNum` |
| `parametro/buscar` | `parametro`, `qntdParam` |
| `cobranca/buscar` | `cobranca`, `qntdCobranca` |
| `destinatario-global/buscar` | `destinatario`, `qntdDest` |
| `nota-fiscal/buscar` | `notaFiscal`, `qntdNf` |
| `pessoa/buscar` | `pessoa`, `qntdPessoa` |
| `parametro-integracao/buscar` | `paramInte`, `qntdRegistro` |
| `divergencia/buscar` | `divergencia` |
| `busca-grupo-processado` | `grupoProcessado`, `qntdGrupoProce` |
| `busca-dacte` | `dacte`, `contador` |
| `gerar` | `retorno_sefaz[]` (cada item: `error`, `cStat`, `xMotivo`, `nProt`, `cod_dacte`, `numero_cte`, `nf`) |
| `download` | `xml`, `pdf` (base64) |
| `integrar` | `retorno`, `resumo[]` (`tipo_error`, `numero_cte`, `seqnota`/`mensagem`) |

> O middleware JWT responde com `{"error": "<texto>"}` (string), diferente do `error` numérico das demais respostas.

## Estilo
- `.editorconfig`: UTF-8, **LF**, indentação de 4 espaços, newline final.
- O código existente mistura tabs e espaços (repositories usam tab). **Seguir o arquivo que está editando**; não reformatar.
- Comentários em português. Nome de variável descritivo (`codigoUsuario`, não `u`); chaves de coluna do banco ficam como estão.
