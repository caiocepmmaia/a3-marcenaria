\set ON_ERROR_STOP on

DO $teste$
BEGIN
    BEGIN
        CALL public.sp_registrar_pagamento(3, 300.00, 'PIX');
    EXCEPTION WHEN SQLSTATE 'P0001' THEN
        IF split_part(SQLERRM, ':', 1) <> 'MARCENARIA-003' THEN
            RAISE;
        END IF;

        RAISE NOTICE 'OK B: segunda parcela recusada com MARCENARIA-003.';
        RETURN;
    END;

    RAISE EXCEPTION 'A segunda parcela de 300 foi aceita indevidamente.';
END;
$teste$;
