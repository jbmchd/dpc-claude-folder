-- ============================================================================
--  CARD #3486 / FRENTE C - ROLLBACK da ddl-c/01 (volta as CHECKs ao estado anterior)
-- ============================================================================
--  ATENCAO: se ja existir linha com dsc_tela = 'NFE_ITEM_REL' (colunas) ou 'NFE_ITEM' (modelos), a CHECK antiga NAO
--  pode ser recriada (ORA-02293). Primeiro entregue ao responsavel o SQL abaixo para APAGAR essas linhas, que sao so
--  preferencia de tela da visao por item (nao e dado fiscal); NUNCA apague em producao por conta propria:
--      -- delete from poseidon.dpc_dfe_usuario_coluna where dsc_tela = 'NFE_ITEM_REL';
--      -- delete from poseidon.dpc_dfe_usuario_modelo where dsc_tela = 'NFE_ITEM';
--  (deixados comentados de proposito.)
--
--  DDL EM PRODUCAO SO FORA DO HORARIO DE TRABALHO. ROLLBACK NAO EXECUTADO EM NENHUM BANCO (a DDL do card foi aplicada em oracle_tst e em producao em 17/12/2026).
--  Arquivo inteiro com Alt+X; CRLF; statements avulsos, sem PL/SQL.
-- ============================================================================
alter table poseidon.dpc_dfe_usuario_coluna add constraint DPC_DFE_USUARIO_COLUNA_CK1_N check (dsc_tela in ('NFE', 'CTE', 'NFSE', 'NFE_REL', 'CTE_REL', 'NFSE_REL'));
alter table poseidon.dpc_dfe_usuario_coluna drop constraint DPC_DFE_USUARIO_COLUNA_CK1;
alter table poseidon.dpc_dfe_usuario_coluna rename constraint DPC_DFE_USUARIO_COLUNA_CK1_N to DPC_DFE_USUARIO_COLUNA_CK1;
alter table poseidon.dpc_dfe_usuario_modelo add constraint DPC_DFE_USUARIO_MODELO_CK1_N check (dsc_tela in ('NFE', 'CTE', 'NFSE'));
alter table poseidon.dpc_dfe_usuario_modelo drop constraint DPC_DFE_USUARIO_MODELO_CK1;
alter table poseidon.dpc_dfe_usuario_modelo rename constraint DPC_DFE_USUARIO_MODELO_CK1_N to DPC_DFE_USUARIO_MODELO_CK1;
