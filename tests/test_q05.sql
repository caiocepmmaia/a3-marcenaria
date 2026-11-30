\set ON_ERROR_STOP on
BEGIN;

\set q05 `awk '/^-- Q06:/ {exit} /^-- Q05:/ {ler=1; next} ler {print}' /sql/03_consultas.sql`
SELECT 'CREATE TEMP VIEW q05_obtida AS ' || :'q05' \gexec

CREATE TEMP TABLE q05_valores AS
SELECT * FROM (VALUES
    (1, 1, 'CHAPA', 10.000, 2400.00),
    (1, 2, 'CHAPA',  5.000, 1550.00),
    (1, 3, 'CHAPA',  2.000,  240.00),
    (2, 4, 'UN',     8.000,  260.00),
    (2, 5, 'UN',    16.000,  224.00),
    (1, 6, 'M',     30.000,  135.00),
    (3, 7, 'L',      1.000,   85.00)
) AS e(fornecedor_id, material_id, unidade, quantidade, gasto);

CREATE TEMP VIEW q05_esperada AS
SELECT f.razao_social AS fornecedor, m.nome AS material, e.unidade,
       e.quantidade AS qtd_total_comprada, e.gasto AS valor_total_gasto
FROM q05_valores AS e
LEFT JOIN public.fornecedor AS f ON f.fornecedor_id = e.fornecedor_id
LEFT JOIN public.material AS m ON m.material_id = e.material_id;

CREATE TEMP VIEW q05_diferencas AS
    (TABLE q05_esperada EXCEPT ALL TABLE q05_obtida)
    UNION ALL
    (TABLE q05_obtida EXCEPT ALL TABLE q05_esperada);

DO $teste$
BEGIN
    IF EXISTS (SELECT 1 FROM q05_diferencas) THEN
        RAISE EXCEPTION 'Q05: quantidades ou gastos divergentes na carga inicial.';
    END IF;
    RAISE NOTICE 'OK Q05: os sete grupos da carga inicial conferem.';

    -- Duas chapas do mesmo MDF, agora compradas do fornecedor 2.
    INSERT INTO public.compra_material
        (pedido_id, material_id, fornecedor_id, data_compra, quantidade, custo_unitario)
    VALUES (4, 1, 2, CURRENT_DATE, 2.000, 250.00);

    INSERT INTO q05_valores VALUES (2, 1, 'CHAPA', 2.000, 500.00);

    IF EXISTS (SELECT 1 FROM q05_diferencas) THEN
        RAISE EXCEPTION 'Q05: a compra do segundo fornecedor foi agrupada incorretamente.';
    END IF;
    RAISE NOTICE 'OK Q05: o mesmo material ficou separado por fornecedor.';
END;
$teste$;

ROLLBACK;
