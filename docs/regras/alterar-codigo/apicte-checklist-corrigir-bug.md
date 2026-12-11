# ApiCTE — Checklist: corrigir bug

> Estende [_checklist-base-bug.md](_checklist-base-bug.md). Convenções: [apicte-convencoes.md](apicte-convencoes.md). Arquitetura: [apicte-arquitetura.md](../../arquitetura/apicte-arquitetura.md).

### Camadas a verificar
- Controller → Repository → Model (`app/*.php`) → Oracle. Há **um** Service: `IntegracaoCteService` (integração CT-e → Consinco).
- Repositories de integração: `CTeRepository` (SEFAZ), `DaRepository` (DACTE/PDF), `CteCgoRepository` (procedures do Consinco).
- Commands agendados (`integrar-cte`, `integrar-cgo`): o mesmo service/repository costuma ser usado por **rota e por cron**.
- Consumidor: DPC — *Faturamento → CT-e* (`ProcessarCTe`, `ConsultarCTe`, `DivergenciaCTe`, `NumeracaoCTe`, ...) e *Contabilidade → Parâmetros* (`ParametroCte`, `CobrancaCTe`, `ParametroIntegracaoCTe`, `CertificadoDigital`), via `process.env.ENDERECO_APICTE`.
- **CGO/recebimento de CT-e**: existe também na **ApiDPC** (`CteCgoRepository`, `DpcItgCteRecebimento`). Bug nesse fluxo pode estar nos dois.

### Regras específicas
- **Preservar as chaves do JSON** de retorno (tabela em [apicte-convencoes.md](apicte-convencoes.md)) — o DPC lê por nome.
- Erro de negócio é `['error' => 1, 'mensagem' => ...]` (**`mensagem`**). O middleware JWT é a exceção (`{"error": "texto"}`).
- Manter `$request->auth['user_id']` (Lumen 5.8). Não portar o padrão do ApiNFE.
- Manter o `throw $e` dos `catch` existentes; nunca trocar `response()->json()` por `echo`.
- Query Oracle validada no **MCP DPC** antes de virar código.
- Alterou `$fillable` de model? Ele é a lista do `SELECT` e alimenta o `fill()` dos updates. Nunca incluir `certificado`.
- Bug em PHP: confirmar que a correção roda em **7.4** (e no 7.2 local). Nada de `match`/`??=`/`fn()`.

### Antes de culpar o código
- **`TIPO_AMBIENTE`** bate com o esperado? `1` = produção, `2` = homologação. Ele decide `tpAmb` do XML, **qual linha de `dpc_cte_numero`** é usada e o ambiente da consulta de status. "Não existe número de DACTE correspondente as configurações" quase sempre é ambiente sem linha de numeração.
- `DB_CONNECTION_ORACLE` aponta para `oracle` ou `oracle_tst`? E `DB_CONNECTION` (Postgres) está conectável? Todo controller faz `User::find`, que usa o Postgres.
- Rota autenticada falhando com `SQLSTATE[08006]`/`ORA-12541`/`ORA-03114` = **túnel SSH** (`ssh -N tunnel-dpc`), não código.
- `Class 'SOAPHeader' not found` = extensão **`soap`** desabilitada no PHP.
- Certificado: `$buscaCertificado[0]` estourando = a empresa não tem linha **ativa** (`status = 1`) em `dpc_conta_certif_digital_emp`; PFX inválido/vencido falha em `Certificate::readPfx`.
- `gerar` respondeu `error: 0` mas o CT-e não saiu? **Olhar `retorno_sefaz[]`** — a rejeição da SEFAZ não vira `error` na raiz.
- CT-e autorizado na SEFAZ mas sem registro no banco? Provável **rollback depois do envio** (risco conhecido em `gerarCTe`); consultar a chave na SEFAZ antes de reemitir, para não duplicar número.
- DACTE não entrou no Consinco? Conferir `cstat` (só 100/135), divergência pendente, e — no cron — se a emissão foi **exatamente há 2 dias** e se `RUN_SCHEDULE=1`.
- Erro 500 com HTML enorme = `APP_DEBUG=true` e `throw $e`; body vazio = `APP_DEBUG=false`. Em ambos, a causa está no log do dia em `storage/logs/`.
- `inutiliza/*` retornando **405** **é esperado** (rotas comentadas porque a SEFAZ desativou); o bug está no front.

### Validação extra
- Testar com token ausente (401), inválido/expirado (400) — o token vai em **`?token=`**, não no header.
- Teste de ponta a ponta **sem efeito colateral**: `POST /cte/consulta-status-sefaz` (`cod_empresa` válido) — exercita JWT, Oracle, certificado, `soap` e a SEFAZ.
- **Nunca** testar `gerar`, `cancelar` ou `integrar` com `TIPO_AMBIENTE=1`. Em homologação, `gerar` consome número da série de teste e `integrar` grava no Consinco da base apontada.
- Conferir que o retorno de `gerar` continua trazendo `retorno_sefaz` com `cStat`/`xMotivo`/`nProt`.
- Correção em integração: conferir a transação (`commit`/`rollBack`) e o resumo `dacteSituacao`.

### Testes e deploy
- Não há suíte real (só `ExampleTest`); validar pela tela do DPC e pelos logs. `php vendor/bin/phpunit` roda o teste de fumaça.
- Logs: `storage/logs/lumen-AAAA-MM-DD.log` (log diário; no container: `docker exec apicte-app bash -c "ls -t /var/www/storage/logs/*.log | head -1 | xargs tail -80"`).
- Mudança em command agendado não precisa reiniciar nada (o scheduler relê a cada minuto); mudança em `.env` exige reiniciar o PHP-FPM.
- Sem CI/CD no repositório: o deploy é manual (`master`/`dev`). Quem opera o ambiente precisa ser avisado.
