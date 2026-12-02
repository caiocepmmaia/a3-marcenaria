\set ON_ERROR_STOP on
BEGIN;

DO $teste$
DECLARE
    caso record;
    codigo_recebido text;
    pagamentos_antes bigint;
    auditorias_antes bigint;
BEGIN
    SELECT count(*) INTO pagamentos_antes FROM public.pagamento;
    SELECT count(*) INTO auditorias_antes FROM public.auditoria_pagamento;

    FOR caso IN
        SELECT * FROM (VALUES
            (0.00,   'MARCENARIA-002'),
            (600.00, 'MARCENARIA-003')
        ) AS c(valor, codigo_esperado)
    LOOP
        codigo_recebido := NULL;
        BEGIN
            CALL public.sp_registrar_pagamento(3, caso.valor, 'PIX');
        EXCEPTION WHEN SQLSTATE 'P0001' THEN
            codigo_recebido := split_part(SQLERRM, ':', 1);
        END;

        IF codigo_recebido IS DISTINCT FROM caso.codigo_esperado THEN
            RAISE EXCEPTION 'Valor %: esperado %, obtido %.',
                caso.valor, caso.codigo_esperado,
                COALESCE(codigo_recebido, 'pagamento aceito');
        END IF;

        IF (SELECT count(*) FROM public.pagamento) <> pagamentos_antes
           OR (SELECT count(*) FROM public.auditoria_pagamento) <> auditorias_antes THEN
            RAISE EXCEPTION 'A recusa do valor % alterou as tabelas.', caso.valor;
        END IF;

        RAISE NOTICE 'OK: valor % recusado com %, sem novos registros.',
            caso.valor, codigo_recebido;
    END LOOP;
END;
$teste$;

ROLLBACK;
