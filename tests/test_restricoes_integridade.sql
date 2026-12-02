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
DO $teste$
DECLARE
    restricao text;
BEGIN
    INSERT INTO public.pagamento (pedido_id, valor_pago, forma_pagamento)
    VALUES (-1, 1.00, 'PIX');

    RAISE EXCEPTION 'O banco aceitou um pagamento para um pedido inexistente.';
EXCEPTION WHEN foreign_key_violation THEN
    GET STACKED DIAGNOSTICS restricao = CONSTRAINT_NAME;
    IF restricao IS DISTINCT FROM 'fk_pagamento_pedido' THEN
        RAISE;
    END IF;
    RAISE NOTICE 'OK: fk_pagamento_pedido recusou o pagamento sem pedido.';
END;
$teste$;

ROLLBACK;
