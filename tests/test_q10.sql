\set ON_ERROR_STOP on
BEGIN;

\set q10 `awk '/^-- Q10:/ {ler=1; next} ler {print}' /sql/03_consultas.sql`
SELECT 'CREATE TEMP VIEW q10_obtida AS ' || :'q10' \gexec

DO $teste$
DECLARE
    pedido_teste integer;
BEGIN
    IF (SELECT count(*) FROM q10_obtida) <> 5 OR EXISTS (
        SELECT 1
        FROM (VALUES
            (1, 'Mariana Costa',         'ENTREGUE'),
            (2, 'Ricardo Almeida',       'EM_PRODUCAO'),
            (3, 'Fernanda Souza',        'PRONTO'),
            (4, 'Construtora Horizonte', 'CADASTRADO'),
            (5, 'Mariana Costa',         'CADASTRADO')
        ) AS e(id, nome, estado)
        WHERE NOT EXISTS (
            SELECT 1 FROM q10_obtida AS q
            WHERE q.pedido_id = e.id AND q.cliente = e.nome
              AND q.de_status = '(CRIAÇÃO)' AND q.para_status = e.estado
              AND q.mais_recente AND q.aud_id IS NOT NULL
              AND q.usuario_banco IS NOT NULL AND q.data_hora IS NOT NULL
        )
    ) THEN
        RAISE EXCEPTION 'Q10: divergência no histórico inicial dos cinco pedidos.';
    END IF;
    RAISE NOTICE 'OK Q10: os cinco eventos de criação conferem.';

    INSERT INTO public.pedido (cliente_id, data_entrega_prevista)
    VALUES (5, CURRENT_DATE + 10)
    RETURNING pedido_id INTO pedido_teste;

    CALL public.sp_avancar_status_pedido(pedido_teste, 'CANCELADO');

    IF (SELECT count(*) FROM q10_obtida WHERE pedido_id = pedido_teste) <> 2
       OR NOT EXISTS (
           SELECT 1 FROM q10_obtida WHERE pedido_id = pedido_teste
             AND de_status = '(CRIAÇÃO)' AND para_status = 'CADASTRADO'
             AND mais_recente IS FALSE
       )
       OR NOT EXISTS (
           SELECT 1 FROM q10_obtida WHERE pedido_id = pedido_teste
             AND de_status = 'CADASTRADO' AND para_status = 'CANCELADO'
             AND mais_recente IS TRUE
       ) THEN
        RAISE EXCEPTION 'Q10: histórico ou marcação do último evento incorretos.';
    END IF;
    RAISE NOTICE 'OK Q10: criação e cancelamento preservados, só o último marcado.';
END;
$teste$;

ROLLBACK;