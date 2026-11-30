\set ON_ERROR_STOP on
BEGIN;

\set q09 `awk '/^-- Q10:/ {exit} /^-- Q09:/ {ler=1; next} ler {print}' /sql/03_consultas.sql`
SELECT 'CREATE TEMP VIEW q09_obtida AS ' || :'q09' \gexec

-- Prepara os prazos dos cinco pedidos de exemplo.
UPDATE public.pedido AS p
SET data_pedido = CURRENT_DATE - 10,
    data_entrega_prevista = CURRENT_DATE + e.dias
FROM (VALUES (1, -2), (2, -1), (3, 0), (4, 7), (5, 8)) AS e(pedido_id, dias)
WHERE p.pedido_id = e.pedido_id;

CREATE TEMP TABLE q09_esperada AS
SELECT * FROM (VALUES
    (2, 'Ricardo Almeida',       'EM_PRODUCAO', CURRENT_DATE - 1, -1),
    (4, 'Construtora Horizonte', 'CADASTRADO',  CURRENT_DATE + 7,  7)
) AS e(pedido_id, cliente, status, data_entrega_prevista, dias_restantes);

CREATE TEMP VIEW q09_diferencas AS
    (TABLE q09_esperada EXCEPT ALL TABLE q09_obtida)
    UNION ALL
    (TABLE q09_obtida EXCEPT ALL TABLE q09_esperada);

DO $teste$
BEGIN
    IF EXISTS (SELECT 1 FROM q09_diferencas) THEN
        RAISE EXCEPTION 'Q09: eram esperados apenas os pedidos 2 e 4.';
    END IF;
    RAISE NOTICE 'OK Q09: atrasado e prazo de 7 dias entram; prazo de 8 dias fica fora.';

    UPDATE public.pedido SET data_entrega_prevista = CURRENT_DATE WHERE pedido_id = 5;
    INSERT INTO q09_esperada VALUES (5, 'Mariana Costa', 'CADASTRADO', CURRENT_DATE, 0);

    IF EXISTS (SELECT 1 FROM q09_diferencas) THEN
        RAISE EXCEPTION 'Q09: o pedido 5 deveria aparecer com zero dias restantes.';
    END IF;
    RAISE NOTICE 'OK Q09: pedido que vence hoje aparece com zero dias restantes.';

    CALL public.sp_avancar_status_pedido(5, 'CANCELADO');
    DELETE FROM q09_esperada WHERE pedido_id = 5;

    IF EXISTS (SELECT 1 FROM q09_diferencas) THEN
        RAISE EXCEPTION 'Q09: resultado divergente apos cancelar o pedido 5.';
    END IF;
    RAISE NOTICE 'OK Q09: pedido cancelado saiu da lista mesmo vencendo hoje.';
END;
$teste$;

ROLLBACK;
