-- ============================================================================
-- CARD #3486 / FRENTE A - PERMISSAO EVENTO_RTC e FLAG POR EMPRESA (ddl-a/02)
-- 
-- O QUE FAZ
--   (1) Troca a CHECK DPC_DFE_USUARIO_PERMISSAO_CK1 para aceitar 'EVENTO_RTC' alem de 'MANIFESTAR'.
--       Permissao NOVA e propria: quem pode manifestar NAO passa a poder mandar evento RTC.
--   (2) Acrescenta dpc_dfe_empresa.status_evento_rtc ('N'|'S', default 'N') com a CHECK DPC_DFE_EMPRESA_CK5.
--       Flag PROPRIA por empresa, separada de status_manifestar: ligar a manifestacao nao liga o evento RTC.
--       Todas as empresas nascem em N; ligar uma empresa e um UPDATE consciente (exemplo em 03_parametros).
-- 
-- ESTADO ANTES (conferido em tst em 16/12/2026)
--   DPC_DFE_USUARIO_PERMISSAO_CK1  check (permissao in ('MANIFESTAR'))   [coluna permissao: VARCHAR2(20)]
--   dpc_dfe_empresa: CK2 (status_manifestar), CK3 e CK4 (automacoes). CK5 nao existe; status_evento_rtc nao existe.
-- 
-- COMO TROCA A CHECK SEM JANELA SEM PROTECAO
--   Cria a nova com nome provisorio (_N), derruba a antiga e renomeia a nova. Em nenhum momento a tabela fica
--   sem CHECK. A CHECK nova e validada contra as linhas existentes (todas MANIFESTAR, que continua valido).
--   Adicionar a coluna com default e NOT NULL e operacao de dicionario (sem reescrever a tabela).
-- 
--  ==========================================================================
--   DDL EM PRODUCAO SO FORA DO HORARIO DE TRABALHO. APLICADO em oracle_tst e em PRODUCAO em 17/12/2026 (producao as 14:26), validado depois.
--  ==========================================================================
--   Historico: foi ENTREGUE sem execucao (o agente que o escreveu so tem leitura no banco); depois aplicado como acima. Ordem sugerida na entrega:
--   rodar em tst/homolog, validar com 04_validacao_evento_rtc_dbeaver.sql, depois (se for o caso) em producao,
--   fora do horario de trabalho, por quem tem a autoridade de DDL.
-- 
--  COMO RODAR (DBeaver)
--    Conectado como POSEIDON, arquivo INTEIRO com Alt+X. Sem "/" e sem bloco PL/SQL: sao statements avulsos.
--    E CRLF de proposito (o divisor de statements do DBeaver). NAO e reexecutavel: se parar no meio, use
--    04_validacao para ver em que passo parou e o rollback (rollback/*_99) para voltar ao estado anterior.
--    Nenhum statement tem linha em branco dentro.
-- ============================================================================
alter table poseidon.dpc_dfe_usuario_permissao add constraint DPC_DFE_USUARIO_PERMISSAO_CK1_N check (permissao in ('MANIFESTAR', 'EVENTO_RTC'));
alter table poseidon.dpc_dfe_usuario_permissao drop constraint DPC_DFE_USUARIO_PERMISSAO_CK1;
alter table poseidon.dpc_dfe_usuario_permissao rename constraint DPC_DFE_USUARIO_PERMISSAO_CK1_N to DPC_DFE_USUARIO_PERMISSAO_CK1;
alter table poseidon.dpc_dfe_empresa add (status_evento_rtc VARCHAR2(1) default 'N' not null);
alter table poseidon.dpc_dfe_empresa add constraint DPC_DFE_EMPRESA_CK5 check (status_evento_rtc in ('N', 'S'));
comment on column poseidon.dpc_dfe_empresa.status_evento_rtc is 'N-Nao | S-Sim. Habilita o envio MANUAL dos eventos RTC do destinatario (NT 2026.011) para esta empresa. Flag propria, separada de status_manifestar. Alem dela o envio exige o parametro global dfe_evento_rtc_ativo = S e a permissao EVENTO_RTC do usuario. Default N.';
