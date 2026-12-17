-- ============================================================================
-- CARD #3486 / FRENTE A - VALIDACAO da ddl-a (somente leitura)
-- 
-- Rode no mesmo banco em que os scripts 01 a 03 rodaram (ou deveriam ter rodado). Arquivo inteiro com Alt+X; so SELECT.
-- Esperado DEPOIS dos scripts:
--   1  a tabela e as 7 constraints (PK, UK1, FK1-FK3, CK1) existem, ENABLED e VALIDATED; 3 indices IDX1-IDX3
--   2  DPC_DFE_USUARIO_PERMISSAO_CK1 aceita MANIFESTAR e EVENTO_RTC; NENHUMA constraint terminada em _CK1_N (se
--      aparecer, o script 02 parou no meio)
--   3  status_evento_rtc existe (VARCHAR2(1), NOT NULL, default 'N') e DPC_DFE_EMPRESA_CK5 existe
--   4  todas as empresas com status_evento_rtc = 'N' (ninguem ligado)
--   5  dfe_evento_rtc_ativo existe com valor N
--   6  a trilha esta vazia (nenhum envio ainda)
-- Esperado ANTES: nada disso existe (consultas 1, 3 e 4 voltam vazias; a 5 volta vazia; a 2 mostra so MANIFESTAR).
-- ============================================================================
select constraint_name, constraint_type, status, validated, search_condition_vc from all_constraints where owner = 'POSEIDON' and table_name = 'DPC_DFE_EVENTO_RTC' order by constraint_type, constraint_name;
select index_name, uniqueness, status from all_indexes where owner = 'POSEIDON' and table_name = 'DPC_DFE_EVENTO_RTC' order by index_name;
select constraint_name, status, validated, search_condition_vc from all_constraints where owner = 'POSEIDON' and table_name = 'DPC_DFE_USUARIO_PERMISSAO' and constraint_type = 'C' order by constraint_name;
select table_name, column_name, data_type, data_length, nullable, data_default from all_tab_columns where owner = 'POSEIDON' and table_name = 'DPC_DFE_EMPRESA' and column_name = 'STATUS_EVENTO_RTC';
select constraint_name, status, validated, search_condition_vc from all_constraints where owner = 'POSEIDON' and table_name = 'DPC_DFE_EMPRESA' and constraint_type = 'C' and constraint_name like 'DPC_DFE_EMPRESA_CK%' order by constraint_name;
select status_evento_rtc, count(*) as empresas from poseidon.dpc_dfe_empresa group by status_evento_rtc;
select nome, valor from poseidon.dpc_parametro where lower(nome) = 'dfe_evento_rtc_ativo';
select permissao, count(*) as usuarios from poseidon.dpc_dfe_usuario_permissao group by permissao order by permissao;
select status_envio, count(*) as linhas from poseidon.dpc_dfe_evento_rtc group by status_envio order by status_envio;
