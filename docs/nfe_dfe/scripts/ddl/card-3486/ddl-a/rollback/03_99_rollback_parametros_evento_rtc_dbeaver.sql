-- ============================================================================
-- CARD #3486 / FRENTE A - ROLLBACK do ddl-a/03 (parametro) - volta ao estado anterior
-- 
-- Remove a trava global. Nao ha dado fiscal aqui, e o DELETE e de uma linha so. Sem a linha, o codigo trata a
-- trava como DESLIGADA (nada e enviado).
-- 
-- DDL EM PRODUCAO SO FORA DO HORARIO DE TRABALHO. NAO APLICADO EM NENHUM BANCO.
-- Arquivo inteiro com Alt+X; CRLF; statements avulsos, sem PL/SQL.
-- ============================================================================
delete from poseidon.dpc_parametro where lower(nome) = 'dfe_evento_rtc_ativo';
commit;
