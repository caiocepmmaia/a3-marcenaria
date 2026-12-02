\set ON_ERROR_STOP on
\pset pager off

-- Executar com psql no servico postgres do Compose, que monta o DDL e os indices.
-- Todas as tabelas deste ensaio nascem no esquema abaixo e somem no ROLLBACK.
BEGIN;
CREATE SCHEMA a3_medicao_indices;
SET LOCAL search_path TO a3_medicao_indices;
\i /docker-entrypoint-initdb.d/01_ddl.sql

INSERT INTO cliente (nome, cpf_cnpj, telefone)
SELECT 'Cliente ' || g, lpad(g::text, 11, '0'), '0000000000'
FROM generate_series(1, 5) AS g;

-- Datas relativas. Variamos o prazo separadamente da data do pedido.
INSERT INTO pedido (cliente_id, data_pedido, data_entrega_prevista, valor_total, status)
SELECT (g % 5) + 1,
       CURRENT_DATE - (g % 31),
       CURRENT_DATE - (g % 31) + 15 + ((g / 31) % 46),
       4000.00,
       CASE g % 4
           WHEN 0 THEN 'CADASTRADO'
           WHEN 1 THEN 'EM_PRODUCAO'
           WHEN 2 THEN 'PRONTO'
           ELSE 'ENTREGUE'
       END
FROM generate_series(1, 20000) AS g;

INSERT INTO pagamento (pedido_id, data_pagamento, valor_pago, forma_pagamento)
SELECT pedido_id, data_pedido,
       CASE WHEN status = 'ENTREGUE' THEN valor_total ELSE valor_total / 2 END,
       'PIX'
FROM pedido;

ANALYZE cliente;
ANALYZE pedido;
ANALYZE pagamento;

-- A mesma consulta nos dois planos: inclui pedidos atrasados e os que vencem ate D+7.
CREATE VIEW pedidos_producao_com_pagamentos AS
SELECT p.pedido_id, c.nome, p.data_entrega_prevista, SUM(pg.valor_pago) AS total_pago
FROM pedido AS p
JOIN cliente AS c ON c.cliente_id = p.cliente_id
JOIN pagamento AS pg ON pg.pedido_id = p.pedido_id
WHERE p.status = 'EM_PRODUCAO'
  AND p.data_entrega_prevista <= CURRENT_DATE + 7
GROUP BY p.pedido_id, c.nome, p.data_entrega_prevista;

\echo CARGA E CONSULTA
SELECT current_setting('server_version') AS versao_postgresql,
       (SELECT count(*) FROM pedido) AS pedidos,
       (SELECT count(*) FROM pagamento) AS pagamentos,
       (SELECT count(*) FROM pedidos_producao_com_pagamentos) AS pedidos_na_consulta;

-- Aquecer uma vez em cada cenario; guardar o plano da execucao seguinte.
\o /dev/null
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM pedidos_producao_com_pagamentos;
\o
\echo ANTES - somente indices de chaves primarias e restricoes UNIQUE
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM pedidos_producao_com_pagamentos;

\i /docker-entrypoint-initdb.d/04_indices.sql
\o /dev/null
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM pedidos_producao_com_pagamentos;
\o
\echo DEPOIS - com os indices do projeto
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM pedidos_producao_com_pagamentos;

ROLLBACK;
\echo FIM - medicao concluida e esquema de teste desfeito.
