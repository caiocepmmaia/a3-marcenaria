\set ON_ERROR_STOP on
BEGIN;

\set q03 `awk '/^-- Q04:/ {exit} /^-- Q03:/ {ler=1; next} ler {print}' /sql/03_consultas.sql`
SELECT 'CREATE TEMP VIEW q03_pendentes AS ' || :'q03' \gexec

DO $teste$
DECLARE
    caso record;
    linhas integer;
    corretas integer;
BEGIN
    FOR caso IN
        SELECT * FROM (VALUES
            (1,   0.00, 3500.00, 500.00, 1),
            (2, 499.99, 3999.99,   0.01, 1),
            (3,   0.01, 4000.00,   0.00, 0)
        ) AS c(etapa, nova_parcela, recebido, saldo, linhas_esperadas)
        ORDER BY etapa
    LOOP
        IF caso.nova_parcela > 0 THEN
            INSERT INTO public.pagamento (pedido_id, valor_pago, forma_pagamento)
            VALUES (3, caso.nova_parcela, 'PIX');
        END IF;

        SELECT count(*), count(*) FILTER (
            WHERE pedido_id = 3 AND cliente = 'Fernanda Souza'
              AND telefone = '(51) 99333-3003' AND valor_total = 4000.00
              AND total_pago = caso.recebido AND falta_pagar = caso.saldo
        )
        INTO linhas, corretas
        FROM q03_pendentes;

        IF linhas <> caso.linhas_esperadas OR corretas <> caso.linhas_esperadas THEN
            RAISE EXCEPTION 'Q03 com saldo %: esperadas % linhas, obtidas %, corretas %.',
                caso.saldo, caso.linhas_esperadas, linhas, corretas;
        END IF;

        RAISE NOTICE 'OK Q03: saldo %, % pedido(s) na lista.', caso.saldo, linhas;
    END LOOP;
END;
$teste$;

ROLLBACK;
