\set ON_ERROR_STOP on
BEGIN;

-- Executa a Q04 original do projeto.
\set q04 `awk '/^-- Q05:/ {exit} /^-- Q04:/ {ler=1; next} ler {print}' /sql/03_consultas.sql`
SELECT 'CREATE TEMP TABLE q04_obtida AS ' || :'q04' \gexec

CREATE TEMP TABLE q04_esperada AS
SELECT * FROM (VALUES
    (1, 'Mariana Costa',         'ENTREGUE',    6500.00, 1924.00, 4576.00,  70.40),
    (2, 'Ricardo Almeida',       'EM_PRODUCAO', 5200.00, 1925.00, 3275.00,  62.98),
    (3, 'Fernanda Souza',        'PRONTO',      4000.00, 1045.00, 2955.00,  73.88),
    (4, 'Construtora Horizonte', 'CADASTRADO',  4000.00,    0.00, 4000.00, 100.00),
    (5, 'Mariana Costa',         'CADASTRADO',  2800.00,    0.00, 2800.00, 100.00)
) AS e(pedido_id, cliente, status, receita, custo_materiais, lucro_bruto, margem_pct);

DO $teste$
DECLARE
    pedido_divergente integer;
BEGIN
    SELECT pedido_id INTO pedido_divergente
    FROM (
        (TABLE q04_esperada EXCEPT ALL TABLE q04_obtida)
        UNION ALL
        (TABLE q04_obtida EXCEPT ALL TABLE q04_esperada)
    ) AS diferencas
    ORDER BY pedido_id
    LIMIT 1;

    IF FOUND THEN
        RAISE EXCEPTION 'Q04: resultado divergente no pedido %', pedido_divergente;
    END IF;

    RAISE NOTICE 'OK Q04: receita, custo, lucro e margem dos cinco pedidos conferem.';
END;
$teste$;

ROLLBACK;
