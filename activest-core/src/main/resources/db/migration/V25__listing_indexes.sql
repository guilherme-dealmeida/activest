-- Índices da listagem de Ativos (docs/planos/PLANO_PERFIL_JAVA.md, E5 — 22/11/2026).
--
-- A listagem (`GET /api/v1/assets/indicators?kind=COMPANY|FII`) lia três tabelas inteiras por requisição:
-- `asset_cash_events` (131 mil linhas, varrida para achar os 2.009 proventos dos 12 meses), `cvm_documents`
-- (19,7 mil, só para saber se o documento era DFP) e `fii_monthly` (44 mil, ordenada inteira para o último
-- informe de cada fundo). Com os índices de baixo, a mesma tela passa de 75 ms de SQL para ~34 ms.
--
-- 1) Os proventos dos 12 meses dos ativos listados: índice parcial com os três tipos que a listagem usa
--    (`DIVIDENDO`, `JCP`, `RENDIMENTO`). O `idx_asset_cash_events_asset_date` (asset_id, data_com) não serve,
--    porque o filtro por tipo fica fora do índice e o planeador acabava varrendo a tabela toda.
CREATE INDEX idx_asset_cash_events_listing ON asset_cash_events (asset_id, data_com)
    WHERE type IN ('DIVIDENDO', 'JCP', 'RENDIMENTO');

-- 2) O último informe de cada fundo: o `pk_fii_monthly` (issuer_id, reference_month) em ordem crescente
--    obrigava o planeador a ordenar as 44 mil linhas para o DISTINCT ON. Com a ordem decrescente, o índice
--    já entrega as linhas na ordem do DISTINCT ON, sem ordenação.
CREATE INDEX idx_fii_monthly_listing ON fii_monthly (issuer_id, reference_month DESC);
