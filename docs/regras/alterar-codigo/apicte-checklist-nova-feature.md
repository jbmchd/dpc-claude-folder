# ApiCTE — Checklist: nova feature

> Estende [_checklist-base-feature.md](_checklist-base-feature.md). Convenções: [apicte-convencoes.md](apicte-convencoes.md). Arquitetura: [apicte-arquitetura.md](../../arquitetura/apicte-arquitetura.md).

### Antes de codar (delta ApiCTE)
- Confirmar que a feature é de **CT-e** (emissão, cancelamento, DACTE, integração do CT-e ao Consinco, parametrização). NF-e/SEFAZ de entrada/manifestação é do [ApiNFE](../../arquitetura/apinfe-arquitetura.md); dado de negócio comum é da **ApiDPC**.
- **Regra fiscal nova** (campo, CST, grupo do XML, NT): consultar o Portal Nacional do CT-e e a Nota Técnica — **não o Context7** (exceção fiscal em `.claude/CLAUDE.md`). Hoje há trabalho em curso de **IBS/CBS** (valores hardcoded em `gerarCTe`); mexer nisso é decisão do usuário.
- Banco: Oracle (`poseidon` para as tabelas `dpc_cte_*`, `consinco` para o ERP); PostgreSQL só para `acesso.dim_usuario`.
- Verificar se já existe Controller/Repository/Model para o recurso (projeto de escopo fechado — reuso é o normal).
- Definir com o front do DPC: método, path, body e **nomes das chaves** da resposta.
- Decidir o gatilho: rota HTTP, command agendado, ou tabela compartilhada com a ApiDPC (como o CGO).
- Mudou algo de **numeração, ambiente ou envio**? Planejar o teste em `TIPO_AMBIENTE=2` e a reversão.

### Model e dados
- Novo model na **raiz de `app/`**, estendendo `ModelBase`, com `$table`/`$primaryKey`/`$connection`/`$fillable` no `__construct` (sem `parent::__construct()`).
- `showAll($params, $return_data = true)` seguindo o padrão: filtros `isset && !empty`, `whereIn` para array, `limit`+`offset`, `order_by`, e `count()` quando `$return_data = false`.
- **Sem migration** — DDL é do DBA. Entregar o script SQL em `.claude/.work-items/cards/<card>/`, validar a estrutura no **MCP DPC** e **nunca** rodar DROP/DELETE/TRUNCATE em produção.
- Padrões Oracle (sequence, schema, maiúsculas) em [apidpc-oracle-padroes.md](apidpc-oracle-padroes.md).

### Repository
- `app/Repositories/`, estendendo `BaseRepository`; métodos `store`/`update`/`showAll`/`show`.
- Retorna array/Collection; nunca `response()->json()`.
- Gravar em mais de uma tabela → transação explícita com `DB::connection(env('DB_CONNECTION_ORACLE'))`.
- **Efeito externo irreversível (SEFAZ) nunca fica dentro de transação que possa ser revertida depois dele.**
- Integração externa nova → repository dedicado, sem acesso a tabela (modelo: `DaRepository`).

### Controller
- Estende `Controller`; construtor lê `$request->auth['user_id']` e `$request->token`; `unset($params['token'])` antes de delegar.
- `try/catch` + `response()->json(['error' => 0|1, 'mensagem' => ..., ...])`, mantendo o `throw $e` do padrão.
- Orquestração com mais de uns poucos repositories → **Service** em `app/Services/` (modelo: `IntegracaoCteService`), não mais código no controller.
- Se a operação **pode ser rejeitada pela SEFAZ**, devolver o status por item (como `retorno_sefaz[]`) e ser explícito sobre o que significa `error: 0`.

### Rotas
- `routes/web.php`, dentro do grupo `['cors', 'jwt']` e do `prefix => 'cte'`; tudo `POST`.
- Rota pública só com decisão explícita do usuário.
- Rota nova no DPC: o front usa `process.env.ENDERECO_APICTE + api.env.CTE + "/<rota>"` (`api.env.CTE = "cte"`, em `DPC/config/api.env.js`).

### Command agendado (quando aplicável)
- Registrar em `Console/Kernel.php` (`$commands`) e agendar sob `if (env('RUN_SCHEDULE') == 1)`.
- Processar item a item com `try/catch` individual; logar contadores de sucesso/erro; **não marcar o item como processado antes de processar** (o `integrar-cgo` atual faz isso — não repetir).
- Critério de seleção explícito e idempotente (evitar o "exatamente há 2 dias" do `integrar-cte`, que perde o que não rodou naquele dia).
- Oferecer `--dry-run`/filtro pontual se o command escrever no ERP.

### Certificado / SEFAZ
- Certificado sempre de `poseidon.dpc_conta_certif_digital_emp` (`CTeRepository` já faz); nada de PFX no repositório. Nunca expor a coluna `certificado`.
- Respeitar `TIPO_AMBIENTE`; tratar `cStat` explicitamente e persistir o retorno para auditoria.
- Dependência nova de SEFAZ exige `ext-soap`; qualquer pacote precisa rodar em **PHP 7.4**.

### Testes e deploy
- Não há suíte real; validar pela tela do DPC e pelos logs. Para o que for puro cálculo (chave, DV, valores), vale **escrever teste PHPUnit** — é uma das dívidas do projeto.
- Teste de ponta a ponta sem efeito colateral: `consulta-status-sefaz`. Para o resto, só em `TIPO_AMBIENTE=2` e base de teste.
- Sem CI/CD no repositório: deploy manual (`master`/`dev`) — combinar com quem opera.
- Variável de ambiente nova → `.env.example` **sem valor real** (hoje ele contém segredos; não agravar) e aviso a quem opera o ambiente.
