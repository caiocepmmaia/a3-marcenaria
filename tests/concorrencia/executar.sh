#!/bin/sh
set -eu

# Copia o banco de testes para que o COMMIT de A fique isolado.
pasta=$(mktemp -d /tmp/a3_concorrencia_XXXXXXXX)
banco=${pasta##*/}
banco_criado=0
pid_a=
export SINAL_A="$pasta/a_pronta"

limpar() {
    if [ -n "$pid_a" ]; then
        kill "$pid_a" 2>/dev/null || true
        wait "$pid_a" 2>/dev/null || true
    fi
    if [ "$banco_criado" = 1 ]; then
        dropdb --maintenance-db=postgres --force "$banco"
    fi
    rm -f "$pasta/base.dump" "$SINAL_A"
    rmdir "$pasta"
}
trap limpar EXIT
trap 'exit 1' HUP INT TERM

pg_dump -Fc --schema=public --file="$pasta/base.dump" "$PGDATABASE"
createdb --template=template0 "$banco"
banco_criado=1
export PGDATABASE="$banco"
PGOPTIONS='-c client_min_messages=warning' pg_restore --exit-on-error --clean --if-exists \
    --no-owner --no-privileges --dbname="$banco" "$pasta/base.dump"

conferir_pedido() {
    obtido=$(psql -XAt -F '|' -v ON_ERROR_STOP=1 <<'SQL'
SELECT SUM(pg.valor_pago), p.valor_total - SUM(pg.valor_pago),
       COUNT(*) FILTER (WHERE pg.valor_pago = 300 AND pg.forma_pagamento = 'PIX'),
       COUNT(a.pagamento_id) FILTER (WHERE pg.valor_pago = 300 AND pg.forma_pagamento = 'PIX')
FROM public.pedido p
JOIN public.pagamento pg USING (pedido_id)
LEFT JOIN public.auditoria_pagamento a USING (pagamento_id, pedido_id, valor_pago, forma_pagamento)
WHERE p.pedido_id = 3
GROUP BY p.pedido_id, p.valor_total;
SQL
    )
    if [ "$obtido" != "$1" ]; then
        echo "Pedido 3: esperado $1, obtido $obtido" >&2
        exit 1
    fi
}

conferir_pedido '3500.00|500.00|0|0'
PGAPPNAME=a3_concorrencia_a psql -X -f /tests/concorrencia/sessao_a.sql &
pid_a=$!
if ! timeout 30 sh -c 'until [ -f "$SINAL_A" ]; do kill -0 "$1" 2>/dev/null || exit 1; sleep 0.1; done' sh "$pid_a"; then
    echo "A sessao A nao sinalizou que registrou a primeira parcela." >&2
    exit 1
fi
PGAPPNAME=a3_concorrencia_b PGOPTIONS='-c statement_timeout=35s' \
    psql -X -f /tests/concorrencia/sessao_b.sql
wait "$pid_a"
pid_a=

conferir_pedido '3800.00|200.00|1|1'
echo 'OK final: recebido 3800.00, saldo 200.00, uma parcela PIX de 300 e uma auditoria.'
