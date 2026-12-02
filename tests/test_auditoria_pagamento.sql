\set ON_ERROR_STOP on
BEGIN;
SAVEPOINT antes_pagamento;

CALL sp_registrar_pagamento(3, 500.00, 'PIX');

DO $teste$
BEGIN
    IF (SELECT SUM(valor_pago) FROM pagamento WHERE pedido_id = 3)
           IS DISTINCT FROM 4000.00
       OR NOT EXISTS (
           SELECT 1
           FROM pagamento AS p
           JOIN auditoria_pagamento AS a
               USING (pagamento_id, pedido_id, valor_pago, forma_pagamento)
           WHERE p.pedido_id = 3 AND p.valor_pago = 500.00
             AND p.forma_pagamento = 'PIX' AND a.usuario_banco = CURRENT_USER
       ) THEN
        RAISE EXCEPTION 'Pagamento ou auditoria divergente no pedido 3.';
    END IF;
    RAISE NOTICE 'OK 1: pagamento de 500 e auditoria conferem.';
END;
$teste$;

ROLLBACK TO SAVEPOINT antes_pagamento;

DO $teste$
BEGIN
    IF (SELECT SUM(valor_pago) FROM pagamento WHERE pedido_id = 3)
           IS DISTINCT FROM 3500.00
       OR EXISTS (SELECT 1 FROM auditoria_pagamento WHERE pedido_id = 3) THEN
        RAISE EXCEPTION 'O rollback nao desfez o pagamento e a auditoria.';
    END IF;
    RAISE NOTICE 'OK 2: rollback restaurou o total de 3500 e desfez a auditoria.';
END;
$teste$;

ROLLBACK;
