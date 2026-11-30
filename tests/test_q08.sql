\set ON_ERROR_STOP on
BEGIN;

\set q08 `awk '/^-- Q09:/ {exit} /^-- Q08:/ {ler=1; next} ler {print}' /sql/03_consultas.sql`
SELECT 'CREATE TEMP VIEW q08_obtida AS ' || :'q08' \gexec

CREATE TEMP TABLE q08_esperada AS
SELECT * FROM (VALUES
    (1, 'Mariana Costa',         2, 9300.00),
    (2, 'Ricardo Almeida',       1, 5200.00),
    (3, 'Fernanda Souza',        1, 4000.00),
    (3, 'Construtora Horizonte', 1, 4000.00)
) AS e(posicao, cliente, total_pedidos, volume_contratado);

CREATE TEMP VIEW q08_diferencas AS
    (TABLE q08_esperada EXCEPT ALL TABLE q08_obtida)
    UNION ALL
    (TABLE q08_obtida EXCEPT ALL TABLE q08_esperada);

DO $teste$
DECLARE
    pedido_teste integer;
BEGIN
    IF EXISTS (SELECT 1 FROM q08_diferencas) THEN
        RAISE EXCEPTION 'Q08: divergencia no ranking da carga inicial.';
    END IF;
    RAISE NOTICE 'OK Q08: os quatro clientes conferem, com empate no terceiro lugar.';

    INSERT INTO public.pedido (cliente_id, data_entrega_prevista)
    VALUES (5, CURRENT_DATE + 10)
    RETURNING pedido_id INTO pedido_teste;

    INSERT INTO public.item_pedido
        (pedido_id, descricao_movel, ambiente, quantidade, valor_unitario)
    VALUES (pedido_teste, 'Mesa de teste Q08', 'Sala', 1, 1000.00);

    INSERT INTO q08_esperada VALUES (5, 'Carlos Eduardo Lima', 1, 1000.00);

    IF EXISTS (SELECT 1 FROM q08_diferencas) THEN
        RAISE EXCEPTION 'Q08: apos o empate, Carlos deveria ocupar o quinto lugar.';
    END IF;
    RAISE NOTICE 'OK Q08: posicoes 1, 2, 3, 3 e 5 confirmadas.';

    CALL public.sp_avancar_status_pedido(pedido_teste, 'CANCELADO');
    DELETE FROM q08_esperada WHERE cliente = 'Carlos Eduardo Lima';

    IF EXISTS (SELECT 1 FROM q08_diferencas) THEN
        RAISE EXCEPTION 'Q08: divergencia no ranking apos o cancelamento.';
    END IF;
    RAISE NOTICE 'OK Q08: o pedido cancelado saiu do ranking.';
END;
$teste$;

ROLLBACK;
