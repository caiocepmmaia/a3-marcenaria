\set ON_ERROR_STOP on
BEGIN;

\set q06 `awk '/^-- Q07:/ {exit} /^-- Q06:/ {ler=1; next} ler {print}' /sql/03_consultas.sql`
SELECT 'CREATE TEMP VIEW q06_obtida AS ' || :'q06' \gexec

CREATE TEMP TABLE q06_esperada AS
SELECT * FROM (VALUES
    ('Cozinha',    2, 2, 10500.00),
    ('Escritório', 1, 2,  4000.00),
    ('Dormitório', 1, 1,  3800.00),
    ('Banheiro',   1, 1,  2800.00),
    ('Sala',       1, 1,  1400.00)
) AS e(ambiente, qtd_pedidos, total_pecas, faturamento_ambiente);

CREATE TEMP VIEW q06_diferencas AS
    (TABLE q06_esperada EXCEPT ALL TABLE q06_obtida)
    UNION ALL
    (TABLE q06_obtida EXCEPT ALL TABLE q06_esperada);

DO $teste$
BEGIN
    IF EXISTS (SELECT 1 FROM q06_diferencas) THEN
        RAISE EXCEPTION 'Q06: divergência nos cinco ambientes da carga inicial.';
    END IF;
    RAISE NOTICE 'OK Q06: os cinco ambientes conferem.';

    INSERT INTO public.item_pedido
        (pedido_id, descricao_movel, ambiente, quantidade, valor_unitario)
    VALUES (5, 'Prateleira de teste', 'Banheiro', 2, 100.00);

    UPDATE q06_esperada
    SET total_pecas = 3, faturamento_ambiente = 3000.00
    WHERE ambiente = 'Banheiro';

    IF EXISTS (SELECT 1 FROM q06_diferencas) THEN
        RAISE EXCEPTION 'Q06: Banheiro deveria ter 1 pedido, 3 peças e R$ 3000.';
    END IF;
    RAISE NOTICE 'OK Q06: duas peças extras e o pedido foi contado uma única vez.';

    CALL public.sp_avancar_status_pedido(5, 'CANCELADO');
    DELETE FROM q06_esperada WHERE ambiente = 'Banheiro';

    IF EXISTS (SELECT 1 FROM q06_diferencas) THEN
        RAISE EXCEPTION 'Q06: o resultado após cancelar o pedido 5 divergiu.';
    END IF;
    RAISE NOTICE 'OK Q06: pedido cancelado saiu do faturamento.';
END;
$teste$;

ROLLBACK;