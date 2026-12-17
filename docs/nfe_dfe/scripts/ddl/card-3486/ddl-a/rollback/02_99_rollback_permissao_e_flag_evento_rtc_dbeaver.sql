-- ============================================================================
-- CARD #3486 / FRENTE A - ROLLBACK do ddl-a/02 (permissao e flag) - volta ao estado anterior
-- 
-- ATENCAO 1: se ja existir linha com permissao = 'EVENTO_RTC', a CHECK antiga NAO pode ser recriada (ORA-02293).
-- Primeiro entregue ao responsavel o SQL abaixo para tirar a permissao (e so configuracao de acesso, nao dado fiscal);
-- NUNCA apague em producao por conta propria (deixado comentado de proposito):
--     -- delete from poseidon.dpc_dfe_usuario_permissao where permissao = 'EVENTO_RTC';
-- ATENCAO 2: derrubar a coluna status_evento_rtc perde a configuracao de quais empresas estavam ligadas. O DROP COLUMN
-- fica COMENTADO: tire o '-- ' conscientemente, depois de conferir 04_validacao (consulta 6).
-- 
-- DDL EM PRODUCAO SO FORA DO HORARIO DE TRABALHO. ROLLBACK NAO EXECUTADO EM NENHUM BANCO (a DDL do card foi aplicada em oracle_tst e em producao em 17/12/2026).
-- Arquivo inteiro com Alt+X; CRLF; statements avulsos, sem PL/SQL.
-- ============================================================================
alter table poseidon.dpc_dfe_usuario_permissao add constraint DPC_DFE_USUARIO_PERMISSAO_CK1_N check (permissao in ('MANIFESTAR'));
alter table poseidon.dpc_dfe_usuario_permissao drop constraint DPC_DFE_USUARIO_PERMISSAO_CK1;
alter table poseidon.dpc_dfe_usuario_permissao rename constraint DPC_DFE_USUARIO_PERMISSAO_CK1_N to DPC_DFE_USUARIO_PERMISSAO_CK1;
alter table poseidon.dpc_dfe_empresa drop constraint DPC_DFE_EMPRESA_CK5;
-- alter table poseidon.dpc_dfe_empresa drop column status_evento_rtc;
