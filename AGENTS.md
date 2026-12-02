# Orientações do projeto A3 de Marcenaria

## Domínio e tecnologias

O banco acompanha pedidos de móveis sob medida, itens, compras de materiais e pagamentos parcelados. Use PostgreSQL 17, SQL no dialeto PostgreSQL e PL/pgSQL nas procedures e funções de trigger. A aplicação usa Java 21 e JDBC. Nas instruções de execução, considere PowerShell na raiz do repositório e Docker Compose.

## Regras a preservar

- A produção pode começar quando pelo menos 50% do valor do pedido tiver sido pago. A entrega exige um pedido pronto e 100% de quitação.
- Cada pagamento tem valor positivo. A soma das parcelas deve respeitar o total do pedido, inclusive quando duas sessões tentam pagar ao mesmo tempo.
- A procedure deve registrar o pagamento e a auditoria na mesma transação. Quem a chama controla o `COMMIT` e o `ROLLBACK`.
- Ao propor alterações no modelo, confira as tabelas e restrições em `sql/01_ddl.sql` e os vínculos de auditoria em `der/der_marcenaria.puml`.

## Como trabalhar com a dupla

- O agente propõe o script, explica a mudança e indica o resultado esperado. A dupla executa o SQL no laboratório Docker, confere a saída e faz o `git push`. O agente deve solicitar aprovação para comandos de terminal.
- Use dados fictícios nos testes e exemplos. Mantenha dados de clientes, dados pessoais reais, senhas reais e chaves de API fora dos prompts e do repositório. As credenciais que constam no Compose destinam-se exclusivamente ao laboratório.
- Preserve a carga inicial de cinco pedidos em `marcenaria`. Execute a demonstração Java em `marcenaria_demo`. Não proponha `DROP` nem `TRUNCATE`. Exija `WHERE` em qualquer `DELETE` ou `UPDATE` sugerido.
- Para validar mudanças nas consultas ou regras, indique `docker compose run --rm testes`. Para o CRUD, indique `docker compose --profile apps run --rm --build app`. Os comandos completos e os resultados esperados estão no README.
- Para análise de índices, interprete os planos realmente obtidos com `EXPLAIN (ANALYZE, BUFFERS)`. Registre na seção de uso de IA do README o que foi pedido, o que precisou de correção, quais ferramentas e skills foram usadas e como a dupla verificou o resultado.
