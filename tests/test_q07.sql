\set ON_ERROR_STOP on
BEGIN;

\set q07 `awk '/^-- Q08:/ {exit} /^-- Q07:/ {ler=1; next} ler {print}' /sql/03_consultas.sql`
SELECT 'CREATE TEMP VIEW q07_obtida AS ' || :'q07' \gexec

CREATE TEMP TABLE q07_esperada AS
SELECT * FROM (VALUES
    ('PIX',           2, 5850.00, 2925.00),
    ('TRANSFERENCIA', 2, 5250.00, 2625.00),
    ('DINHEIRO',      1, 1999.99, 1999.99),
    ('CARTAO',        1, 1500.00, 1500.00)
) AS e(forma_pagamento, qtd_lancamentos, total_recebido, ticket_medio_parcela);

CREATE TEMP VIEW q07_diferencas AS
    (TABLE q07_esperada EXCEPT ALL TABLE q07_obtida)
    UNION ALL
    (TABLE q07_obtida EXCEPT ALL TABLE q07_esperada);

DO $teste$
BEGIN
    IF EXISTS (SELECT 1 FROM q07_diferencas) THEN
        RAISE EXCEPTION 'Q07: divergencia nos recebimentos da carga inicial.';
    END IF;
    RAISE NOTICE 'OK Q07: as quatro formas de pagamento conferem.';

    INSERT INTO public.pagamento (pedido_id, valor_pago, forma_pagamento)
    VALUES (2, 100.01, 'PIX');

    UPDATE q07_esperada
    SET qtd_lancamentos = 3, total_recebido = 5950.01, ticket_medio_parcela = 1983.34
    WHERE forma_pagamento = 'PIX';

    IF EXISTS (SELECT 1 FROM q07_diferencas) THEN
        RAISE EXCEPTION 'Q07: divergencia apos a terceira parcela PIX.';
    END IF;
    RAISE NOTICE 'OK Q07: tres parcelas PIX, total 5950.01 e media 1983.34.';
END;
$teste$;

ROLLBACK;
