\set ON_ERROR_STOP on
BEGIN;

-- Executa a Q01 original do projeto.
\set q01 `awk '/^-- Q02:/ {exit} /^-- Q01:/ {ler=1; next} ler {print}' /sql/03_consultas.sql`
SELECT 'CREATE TEMP TABLE q01_obtida AS ' || :'q01' \gexec

-- Os prazos em dias permitem conferir as datas mesmo em uma nova carga.
CREATE TEMP TABLE q01_esperada AS
SELECT e.pedido_id, e.cliente, e.status,
       p.data_pedido + e.prazo_dias AS data_entrega_prevista,
       e.valor_total, e.total_pago, e.saldo_devedor, e.pct_faturamento_total
FROM (VALUES
    (1, 'Mariana Costa',         'ENTREGUE',    23, 6500.00, 6500.00,    0.00, 28.89),
    (2, 'Ricardo Almeida',       'EM_PRODUCAO', 19, 5200.00, 2600.00, 2600.00, 23.11),
    (3, 'Fernanda Souza',        'PRONTO',      22, 4000.00, 3500.00,  500.00, 17.78),
    (4, 'Construtora Horizonte', 'CADASTRADO',  23, 4000.00, 1999.99, 2000.01, 17.78),
    (5, 'Mariana Costa',         'CADASTRADO',  31, 2800.00,    0.00, 2800.00, 12.44)
) AS e(pedido_id, cliente, status, prazo_dias,
       valor_total, total_pago, saldo_devedor, pct_faturamento_total)
LEFT JOIN public.pedido AS p ON p.pedido_id = e.pedido_id;

DO $teste$
DECLARE
    pedido_divergente integer;
BEGIN
    SELECT pedido_id INTO pedido_divergente
    FROM (
        (TABLE q01_esperada EXCEPT ALL TABLE q01_obtida)
        UNION ALL
        (TABLE q01_obtida EXCEPT ALL TABLE q01_esperada)
    ) AS diferencas
    ORDER BY pedido_id
    LIMIT 1;

    IF FOUND THEN
        RAISE EXCEPTION 'Q01: resultado divergente no pedido %', pedido_divergente;
    END IF;

    RAISE NOTICE 'OK Q01: os cinco pedidos conferem.';
END;
$teste$;

ROLLBACK;
