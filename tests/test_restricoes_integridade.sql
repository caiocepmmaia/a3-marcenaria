\set ON_ERROR_STOP on
BEGIN;

DO $teste$
DECLARE
    restricao text;
BEGIN
    INSERT INTO public.pagamento (pedido_id, valor_pago, forma_pagamento)
    VALUES (3, 0.00, 'PIX');

    RAISE EXCEPTION 'O banco aceitou indevidamente um pagamento de valor zero.';
EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS restricao = CONSTRAINT_NAME;
    IF restricao IS DISTINCT FROM 'ck_pagamento_valor' THEN
        RAISE;
    END IF;
    RAISE NOTICE 'OK: ck_pagamento_valor recusou o INSERT direto de valor zero.';
END;
$teste$;

ROLLBACK;
