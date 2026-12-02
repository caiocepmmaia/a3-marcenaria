\set ON_ERROR_STOP on
BEGIN;
SET LOCAL statement_timeout = '30s';
CALL public.sp_registrar_pagamento(3, 300.00, 'PIX');

-- A primeira parcela ainda nao foi confirmada. Libera a inicializacao de B.
\! touch "$SINAL_A"

DO $teste$
BEGIN
    LOOP
        PERFORM pg_stat_clear_snapshot();
        EXIT WHEN EXISTS (
            SELECT 1 FROM pg_stat_activity
            WHERE datname = current_database()
              AND application_name = 'a3_concorrencia_b'
              AND pg_backend_pid() = ANY(pg_blocking_pids(pid))
        );
        PERFORM pg_sleep(0.1);
    END LOOP;
    RAISE NOTICE 'OK A: PostgreSQL confirmou que B aguarda o bloqueio de A.';
END;
$teste$;
COMMIT;
