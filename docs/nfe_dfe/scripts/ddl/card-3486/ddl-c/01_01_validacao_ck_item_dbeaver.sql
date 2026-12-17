-- ============================================================================
--  CARD #3486 / FRENTE C - VALIDACAO da ddl-c/01 (somente leitura)
-- ============================================================================
--  Rode no mesmo banco em que o 01_ck_item rodou (ou deveria ter rodado). Esperado DEPOIS do script:
--    CK1 da tabela de colunas  -> inclui 'NFE_ITEM_REL'
--    CK1 da tabela de modelos  -> inclui 'NFE_ITEM'
--    nenhuma constraint terminada em _CK1_N (provisoria; se aparecer, o script parou no meio)
--    as duas CK1 ENABLED e VALIDATED
--  Esperado ANTES: as duas listas sem os valores novos.
--  Arquivo inteiro com Alt+X; CRLF; so SELECT.
-- ============================================================================
select table_name, constraint_name, status, validated, search_condition_vc from all_constraints where owner = 'POSEIDON' and table_name in ('DPC_DFE_USUARIO_COLUNA', 'DPC_DFE_USUARIO_MODELO') and constraint_type = 'C' and constraint_name like 'DPC_DFE_USUARIO_%_CK1%' order by table_name, constraint_name;
select table_name, column_name, data_type, char_length from all_tab_columns where owner = 'POSEIDON' and table_name in ('DPC_DFE_USUARIO_COLUNA', 'DPC_DFE_USUARIO_MODELO') and column_name = 'DSC_TELA' order by table_name;
select 'dpc_dfe_usuario_coluna' as tabela, dsc_tela, count(*) as qtd from poseidon.dpc_dfe_usuario_coluna group by dsc_tela union all select 'dpc_dfe_usuario_modelo', dsc_tela, count(*) from poseidon.dpc_dfe_usuario_modelo group by dsc_tela order by 1, 2;
