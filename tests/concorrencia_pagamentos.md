# Teste de concorrência de pagamentos

Executado no PostgreSQL 17, com duas sessões conectadas ao mesmo banco de demonstração.

O pedido 3 começou com valor total de R$ 4.000, total recebido de R$ 3.500 e saldo de R$ 500.

1. A sessão A abriu uma transação com `BEGIN` e executou `CALL sp_registrar_pagamento(3, 300.00, 'PIX');`.
2. Com a transação A aberta, a sessão B executou a mesma chamada e ficou aguardando.
3. A sessão A executou `COMMIT`. A sessão B recebeu `MARCENARIA-003`, pois o total já pago havia subido para R$ 3.800.
4. A sessão B consultou o pedido, os pagamentos e a auditoria. O resultado foi:

| Total recebido | Saldo | Parcelas de R$ 300 | Auditorias dessas parcelas |
|---:|---:|---:|---:|
| R$ 3.800,00 | R$ 200,00 | 1 | 1 |
