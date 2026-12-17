-- ============================================================================
-- CARD #3486 / FRENTE A - ROLLBACK do ddl-a/03 (parametro) - volta ao estado anterior
-- 
-- Remove a trava global. Nao ha dado fiscal aqui, e o DELETE e de uma linha so. Sem a linha, o codigo trata a
-- trava como DESLIGADA (nada e enviado).
-- 
-- DDL EM PRODUCAO SO FORA DO HORARIO DE TRABALHO. ROLLBACK NAO EXECUTADO EM NENHUM BANCO (a DDL do card foi aplicada em oracle_tst e em producao em 17/12/2026).
-- Arquivo inteiro com Alt+X; CRLF; statements avulsos, sem PL/SQL.
-- ============================================================================
delete from poseidon.dpc_parametro where lower(nome) = 'dfe_evento_rtc_ativo';
commit;
