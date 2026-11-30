\set ON_ERROR_STOP on
BEGIN;

-- A view executa a Q02 original a cada consulta, usando o pagamento do caso.
\set q02 `awk '/^-- Q03:/ {exit} /^-- Q02:/ {ler=1; next} ler {print}' /sql/03_consultas.sql`
SELECT 'CREATE TEMP VIEW q02_aptos AS ' || :'q02' \gexec

DO $teste$
DECLARE
    caso record;
    linhas integer;
    linhas_corretas integer;
BEGIN
    FOR caso IN
        SELECT * FROM (VALUES
            (1999.99, 0, NULL::numeric),
            (2000.00, 1, 50.00),
            (2400.00, 1, 60.00)
        ) AS c(pago, linhas_esperadas, percentual)
        ORDER BY pago
    LOOP
        UPDATE public.pagamento
        SET valor_pago = caso.pago
        WHERE pedido_id = 4;

        SELECT count(*), count(*) FILTER (
            WHERE pedido_id = 4 AND cliente = 'Construtora Horizonte'
              AND valor_total = 4000.00 AND total_pago = caso.pago
              AND percentual_pago = caso.percentual
        )
        INTO linhas, linhas_corretas
        FROM q02_aptos;

        IF linhas <> caso.linhas_esperadas OR linhas_corretas <> caso.linhas_esperadas THEN
            RAISE EXCEPTION 'Q02 com % pagos: esperadas % linhas, obtidas %, corretas %.',
                caso.pago, caso.linhas_esperadas, linhas, linhas_corretas;
        END IF;

        RAISE NOTICE 'OK Q02: % pagos, % pedido(s) apto(s).', caso.pago, linhas;
    END LOOP;
END;
$teste$;

ROLLBACK;
