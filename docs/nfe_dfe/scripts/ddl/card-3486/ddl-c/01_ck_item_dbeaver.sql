-- ============================================================================
--  CARD #3486 / FRENTE C - Relatorio Avancado de NF-e por ITEM (ddl-c/01)
-- ============================================================================
--  O QUE FAZ
--    Acrescenta a visao por item do Relatorio Avancado de NF-e as duas listas fechadas (CHECK) que guardam a
--    preferencia de tela do usuario:
--
--      DPC_DFE_USUARIO_COLUNA_CK1   dsc_tela  + 'NFE_ITEM_REL'   (colunas escolhidas na visao por item)
--      DPC_DFE_USUARIO_MODELO_CK1   dsc_tela  + 'NFE_ITEM'       (modelos salvos de filtro e de colunas)
--
--    Sem isto a visao por item LISTA, FILTRA e EXPORTA normalmente, mas "salvar colunas" e "salvar modelo" falham
--    com ORA-02290 (a ApiDPC devolve erro; nada e gravado). A tela cai no padrao de colunas.
--
--  ESTADO ANTES (conferido em tst/homolog em 16/12/2026, igual ao versionado em ddl/02_estrutura_telas)
--      DPC_DFE_USUARIO_COLUNA_CK1  check (dsc_tela in ('NFE','CTE','NFSE','NFE_REL','CTE_REL','NFSE_REL'))
--      DPC_DFE_USUARIO_MODELO_CK1  check (dsc_tela in ('NFE','CTE','NFSE'))
--      dsc_tela: VARCHAR2(30) em dpc_dfe_usuario_coluna e VARCHAR2(10) em dpc_dfe_usuario_modelo
--      ('NFE_ITEM' tem 8 caracteres e cabe; 'NFE_ITEM_REL' tem 12 e so entra na tabela de colunas).
--
--  COMO O SCRIPT TROCA A CHECK SEM JANELA SEM PROTECAO
--    Cria a nova com nome provisorio, derruba a antiga e renomeia a nova para o nome de sempre. Em nenhum momento
--    a tabela fica sem CHECK. Cada CHECK nova e validada contra as linhas existentes (tabelas pequenas).
--
--  ==========================================================================
--   DDL EM PRODUCAO SO FORA DO HORARIO DE TRABALHO. APLICADO em oracle_tst e em PRODUCAO em 17/12/2026 (producao as 14:26), validado depois.
--  ==========================================================================
--   Historico: foi ENTREGUE sem execucao (o agente que o escreveu so tem leitura no banco); depois aplicado como acima. Ordem sugerida na entrega:
--   rodar em tst/homolog, validar com 01_01_validacao_ck_item_dbeaver.sql, depois (se for o caso) em producao,
--   fora do horario de trabalho, por quem tem a autoridade de DDL.
--
--  COMO RODAR (DBeaver)
--    Conectado como POSEIDON, arquivo INTEIRO com Alt+X. Sem "/" e sem bloco PL/SQL: sao statements avulsos.
--    E CRLF de proposito (o divisor de statements do DBeaver). NAO e reexecutavel: se parar no meio, use
--    01_01_validacao para ver em que passo parou e o rollback (01_99) para voltar ao estado anterior.
--    Nenhum statement tem linha em branco dentro.
-- ============================================================================
alter table poseidon.dpc_dfe_usuario_coluna add constraint DPC_DFE_USUARIO_COLUNA_CK1_N check (dsc_tela in ('NFE', 'CTE', 'NFSE', 'NFE_REL', 'CTE_REL', 'NFSE_REL', 'NFE_ITEM_REL'));
alter table poseidon.dpc_dfe_usuario_coluna drop constraint DPC_DFE_USUARIO_COLUNA_CK1;
alter table poseidon.dpc_dfe_usuario_coluna rename constraint DPC_DFE_USUARIO_COLUNA_CK1_N to DPC_DFE_USUARIO_COLUNA_CK1;
alter table poseidon.dpc_dfe_usuario_modelo add constraint DPC_DFE_USUARIO_MODELO_CK1_N check (dsc_tela in ('NFE', 'CTE', 'NFSE', 'NFE_ITEM'));
alter table poseidon.dpc_dfe_usuario_modelo drop constraint DPC_DFE_USUARIO_MODELO_CK1;
alter table poseidon.dpc_dfe_usuario_modelo rename constraint DPC_DFE_USUARIO_MODELO_CK1_N to DPC_DFE_USUARIO_MODELO_CK1;
