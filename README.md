# Projeto A3 — Controle de Encomendas e Pagamentos de uma Marcenaria

Sistema de banco de dados relacional em **PostgreSQL 17** integrado a uma aplicação **Java 21 (JDBC)** para controle ponta a ponta de orçamentos, pedidos sob medida, pagamentos parcelados, compras de insumos e auditoria de produção de uma marcenaria.

---

## 1. Domínio e estrutura do projeto

Um pedido pode reunir vários móveis sob medida, receber o sinal em parcelas e consumir materiais de fornecedores diferentes. A marcenaria precisa saber quais pedidos já podem entrar em produção, quanto falta receber na entrega e quanto os materiais custaram em cada encomenda. Por exemplo, em um pedido de R$ 4.000,00, um sinal de R$ 1.999,99 mantém o pedido em cadastro. Mais R$ 0,01 permite iniciar a produção.

    a3-marcenaria/
    ├── der/                          # Diagrama Entidade-Relacionamento (DER) e Fluxograma
    │   ├── der_marcenaria.puml       # Modelo editável em PlantUML
    │   ├── der_marcenaria.png        # Imagem gerada a partir do modelo
    │   └── fluxograma_regras.png
    ├── sql/
    │   ├── 01_ddl.sql                # Criação das 9 tabelas com PK, FK, UK, CHECK e IDENTITY
    │   ├── 02_inserts.sql            # Massa de dados inicial e cenários de fronteira
    │   ├── 03_consultas.sql          # 10 consultas analíticas e operacionais (JOIN, CTE, Window)
    │   ├── 04_indices.sql            # Índices estratégicos para filtros de status, prazos e FKs
    │   └── 99_criar_banco_demo.sql   # Copia a carga inicial para a demonstração Java
    ├── procedures/
    │   └── postgresql_procedures.sql # 3 triggers (auditoria, recálculo e limite de pagamentos) e 2 procedures
    ├── performance/
    │   ├── carga_e_explain.sql       # Carga isolada e consulta antes e depois dos índices
    │   └── explain_antes_depois.txt  # Planos e tempos medidos no PostgreSQL 17
    ├── tests/                        # Testes SQL das consultas, pagamentos, auditoria e integridade
    │   └── concorrencia/             # Teste de pagamento em duas sessões simultâneas
    ├── java/
    │   ├── Dockerfile                # Compilação e execução da aplicação Java 21
    │   ├── pom.xml                   # Projeto Maven com driver PostgreSQL JDBC 42.7.4
    │   └── src/main/java/br/com/marcenaria/Main.java # CRUD completo + testes automatizados das regras
    ├── docker-compose.yml            # Orquestração do PostgreSQL 17 com inicialização automática
    └── README.md

---

## 2. Diagrama Entidade-Relacionamento (DER) e Fluxograma

![Diagrama Entidade-Relacionamento da Marcenaria](der/der_marcenaria.png)

As linhas contínuas representam as seis chaves estrangeiras do banco. As linhas pontilhadas indicam os IDs guardados pelas auditorias. Os números nas extremidades de cada linha mostram quantos registros podem participar do relacionamento. [Modelo editável em PlantUML](der/der_marcenaria.puml)

![Fluxograma do Processo de Pedido e Entrega](der/fluxograma_regras.png)

O banco tem **9 tabelas**. O DDL nomeia as restrições com os prefixos `pk_`, `fk_`, `uk_` e `ck_`.

* **`cliente`**: Cadastro de clientes pessoa física ou jurídica (`cpf_cnpj` único).
* **`pedido`**: Encomenda vinculada a um cliente, com datas de pedido/entrega prevista (`ck_pedido_datas`), `valor_total` e ciclo de status (`CADASTRADO`, `EM_PRODUCAO`, `PRONTO`, `ENTREGUE`, `CANCELADO`).
* **`item_pedido`**: Móveis planejados pertencentes a um pedido (ambiente, descrição, quantidade e valor unitário), com exclusão em cascata (`ON DELETE CASCADE`).
* **`pagamento`**: Lançamentos financeiros vinculados ao pedido (`PIX`, `TRANSFERENCIA`, `CARTAO`, `DINHEIRO`).
* **`fornecedor`**: Cadastro de fornecedores de chapas, ferragens e insumos (`cnpj` e `razao_social` únicos).
* **`material`**: Catálogo de insumos utilizados na fabricação (`CHAPA`, `UN`, `M`, `L`, `KG`).
* **`compra_material`**: Registro de compra de materiais associando pedido, material e fornecedor para apuração de custo direto e margem bruta.
* **`auditoria_pedido`** guarda um evento quando o pedido é criado e outro a cada mudança de status. Cada evento identifica o pedido, os estados anterior e novo, o usuário e o horário.
* **`auditoria_pagamento`** guarda o ID do pedido, o valor, a forma de pagamento, o usuário e o horário de cada pagamento registrado pela procedure `sp_registrar_pagamento`. A chave primária `pagamento_id` limita a auditoria a um registro por pagamento.

---

## 3. Decisões de modelagem e regras de negócio

- **`compra_material` como entidade associativa ternária:** resolve o relacionamento N:M entre pedidos, materiais e fornecedores, permitindo registrar `quantidade` e `custo_unitario` histórico para apurar a margem bruta real de cada encomenda.
- **Política de exclusão (`CASCADE` vs. `RESTRICT`):** apenas `item_pedido` utiliza `ON DELETE CASCADE` (excluir um pedido em rascunho remove seus itens); `pedido`, `pagamento` e `compra_material` utilizam `ON DELETE RESTRICT` para proteger o histórico financeiro e fiscal.
- **Preservação do histórico.** As duas auditorias guardam os IDs de origem sem uma FK para o registro operacional. Assim, o evento de criação continua consultável mesmo após a exclusão de um pedido em rascunho. O pagamento e sua auditoria são gravados na mesma transação pela procedure e um `ROLLBACK` desfaz ambos.

### Regras de negócio implementadas no banco

As procedures registram os pagamentos e controlam as mudanças de status. Como o `COMMIT` cabe à aplicação, é possível desfazer o pagamento e sua auditoria na mesma transação.

| Código | Regra de Negócio | Mecanismo no PostgreSQL | Erro em Caso de Violação |
| :--- | :--- | :--- | :--- |
| **RN-01** | Início da produção (`EM_PRODUCAO`) exige pagamento de sinal **>= 50%** do `valor_total`. | `sp_avancar_status_pedido` | `MARCENARIA-001` |
| **RN-02** | Não permite pagamento `<= 0`, em pedido `CANCELADO`/`ENTREGUE`, ou soma **> 100%** do pedido. | `sp_registrar_pagamento` | `MARCENARIA-002` / `MARCENARIA-003` |
| **RN-03** | Entrega (`ENTREGUE`) exige status anterior `PRONTO` e **100% do valor quitado**. | `sp_avancar_status_pedido` | `MARCENARIA-004` / `MARCENARIA-005` |
| **RN-04** | Toda criação ou alteração de status grava um evento em `auditoria_pedido`. | `trg_auditoria_pedido` | Automático (`AFTER INSERT/UPDATE`) |
| **RN-05** | O `valor_total` do pedido é recalculado automaticamente ao inserir/alterar/remover itens. | `trg_atualiza_valor_pedido` | Automático (`AFTER INSERT/UPDATE/DELETE`) |

O limite da RN-02 também vale ao inserir uma parcela diretamente ou alterar seu valor ou pedido. O trigger impede ultrapassar o total e a restrição `ck_pagamento_valor` exige um valor positivo. [Teste do limite](tests/test_limite_pagamentos.sql) · [Teste de integridade](tests/test_restricoes_integridade.sql)

---

## 4. Como executar o projeto

Para reproduzir a partir de um clone novo, inicie o Docker Desktop com contêineres Linux. Abra o PowerShell na pasta que contém o `docker-compose.yml`. O Compose fornece PostgreSQL 17, Maven e Java 21.

### 1. Iniciar o PostgreSQL

```powershell
docker compose up -d --wait
docker compose ps
```

Na primeira inicialização com um volume vazio, o PostgreSQL cria o banco `marcenaria` com cinco pedidos e copia essa carga para `marcenaria_demo`. Quando o serviço `postgres` aparecer como `healthy`, prossiga.

Se a sua versão do Compose não reconhecer `--wait`, execute `docker compose up -d` e repita `docker compose ps` até `postgres` indicar `healthy`.

### 2. Consultar a carteira e os demais relatórios

```powershell
docker compose run --rm testes psql -X -v ON_ERROR_STOP=1 -P pager=off -f /sql/03_consultas.sql
```

O arquivo executa Q01 a Q10 no banco `marcenaria`. Na Q01, o pedido 3 de Fernanda Souza aparece como `PRONTO`, com total de R$ 4.000,00, R$ 3.500,00 pagos e R$ 500,00 de saldo.

### 3. Rodar os testes automáticos

```powershell
docker compose run --rm testes
$LASTEXITCODE
```

O serviço executa os arquivos `tests/test_*.sql` e o teste de concorrência em duas sessões. No último cenário, duas sessões tentam pagar R$ 300,00 sobre um saldo de R$ 500,00. Uma parcela é aceita. A outra é recusada e o saldo final fica em R$ 200,00. Esse cenário roda em uma cópia temporária do banco. O código de saída esperado no PowerShell é `0`.

### 4. Executar o CRUD em Java

```powershell
docker compose --profile apps run --rm --build app
$LASTEXITCODE
```

O serviço `app` usa o banco `marcenaria_demo`. Ele cria um cliente e um pedido, registra parcelas, tenta avançar a produção antes e depois do sinal de 50% e tenta entregar antes e depois da quitação. A saída mostra os bloqueios esperados, a trilha de auditoria, a atualização do telefone e a exclusão de um pedido em rascunho. O fluxo completo termina com `[OK]` e código `0`.

Ao encerrar o laboratório, `docker compose down` para os serviços e preserva os bancos no volume local.

---

## 5. Análise de desempenho dos índices

Quanto já foi pago nos pedidos em produção com entrega prevista até sete dias a partir de hoje? A consulta inclui pedidos atrasados. No PostgreSQL 17.12, usamos uma carga de 20.000 pedidos e 20.000 pagamentos no esquema `a3_medicao_indices`. A mesma consulta retornou 930 pedidos antes e depois da criação dos índices.

| Métrica | Antes dos índices do projeto | Depois dos índices do projeto |
| --- | --- | --- |
| Acesso à tabela `pedido` | `Seq Scan` | `Bitmap Index Scan` em `idx_pedido_entrega_status` seguido de `Bitmap Heap Scan` |
| Pedidos retornados | 930 | 930 |
| Acessos a blocos já em memória na execução (`shared hit`) | 282 | 216 |
| Tempo total de execução | 3,979 ms | 3,196 ms |

O primeiro plano percorreu os 20.000 pedidos e descartou 19.070 pelo filtro. No segundo, o índice composto sobre `status` e `data_entrega_prevista` localizou os 930 pedidos selecionados. O PostgreSQL manteve a varredura sequencial dos pagamentos e a junção por hash nos dois planos. Nesta medição, a consulta levou **0,783 ms a menos (19,7%)**. [Planos completos com `EXPLAIN (ANALYZE, BUFFERS)`](performance/explain_antes_depois.txt)

Para reproduzir, suba o serviço `postgres` e execute o comando abaixo na raiz do repositório pelo PowerShell. O script aquece cada cenário uma vez, mede a execução seguinte e encerra a transação com `ROLLBACK` para descartar a carga. [Script da medição](performance/carga_e_explain.sql)

```powershell
Get-Content -Raw -Encoding UTF8 .\performance\carga_e_explain.sql | docker compose exec -T postgres psql -X -q -U marcenaria -d marcenaria -f -
```

---

## 6. Dificuldades encontradas

- **Um pedido da demonstração apareceu entre os cinco pedidos de teste.** Ao executar o Java pela primeira vez, a Q01 passou a retornar seis pedidos. Conferimos os IDs e removemos os dados daquela execução em uma transação. O serviço Java passou a usar `marcenaria_demo`. Em uma inicialização limpa, confirmamos que a cópia também começava com cinco pedidos. [Configuração dos serviços](docker-compose.yml)
- **A sessão B esperava até o teste de concorrência expirar no Windows.** A sessão A registrava a parcela, mas seu script SQL tinha quebras de linha CRLF e o arquivo de sinalização esperado pelo Linux não aparecia. Fixamos LF para esse script no Git. Na repetição, o PostgreSQL confirmou que B aguardava o bloqueio de A. Ao final havia um único PIX de R$ 300,00 e uma única auditoria correspondente. [Roteiro do teste](tests/concorrencia_pagamentos.md)

---

## 7. Uso de IA e validação pela dupla

Na primeira versão, a equipe registrou o uso do Google Gemini para apoiar a modelagem, o SQL e a integração JDBC. Nas revisões, Cauê usou o ChatGPT com Codex para preparar alterações e interpretar as saídas do PowerShell. As versões exatas dos modelos e os nomes de eventuais *skills* não constam nos registros dessas sessões.

Na revisão da seção 4, Cauê executou o OpenCode em modo `plan`, com o modelo `nvidia/nemotron-3-ultra-550b-a55b:free` via OpenRouter. O registro da sessão confirmou o carregamento da skill `caveman-review` e a leitura do README, do Compose e do SQL que cria o banco de demonstração. [Skill usada no projeto](.agents/skills/caveman-review/SKILL.md)

| # | Artefato | Pedido resumido | Erro ou omissão identificada | O que a dupla fez para validar ou corrigir |
| --- | --- | --- | --- | --- |
| 1 | DER e DDL | Representar as entidades e explicar as cardinalidades. | O diagrama inicial ficou desatualizado após a inclusão da auditoria de pagamentos. | Confrontamos o diagrama com as nove tabelas do DDL e identificamos separadamente as seis FKs e os vínculos lógicos de auditoria. [DER editável](der/der_marcenaria.puml) |
| 2 | Procedure e trigger | Impedir que a soma das parcelas exceda o valor do pedido. | A validação inicial pela procedure deixava passar uma inserção direta na tabela. | Testamos o pedido 3 com saldo de R$ 500,00. Após incluir o trigger, um INSERT de R$ 600,00 foi recusado e outro de R$ 500,00 foi aceito. [Teste SQL](tests/test_limite_pagamentos.sql) |
| 3 | Consulta Q10 | Identificar o evento mais recente de cada pedido e preservar o histórico. | A primeira versão listava os eventos sem indicar qual era o último. | Simulamos um cancelamento e verificamos que criação e cancelamento continuavam visíveis, com a marca apenas no último evento. [Teste da Q10](tests/test_q10.sql) |
| 4 | Java e Docker | Executar o CRUD sem alterar a base usada pelas consultas. | O primeiro comando sugerido para a demonstração apontava para a base dos testes. | Conferimos os seis pedidos, restauramos os cinco da carga e configuramos o banco de demonstração no Compose. [Script de inicialização](sql/99_criar_banco_demo.sql) |
| 5 | Teste de concorrência | Reproduzir duas tentativas de pagamento simultâneas. | A orientação inicial para preservar LF contemplou o shell e deixou de fora o SQL da sessão A. | Corrigimos a regra do Git e repetimos as duas sessões até confirmar o bloqueio, a recusa e o saldo final. [Script da sessão A](tests/concorrencia/sessao_a.sql) |
| 6 | Índices e planos de execução | Medir o efeito dos índices em 20 mil pedidos. | A análise inicial precisava do plano de referência sem os índices do projeto. | Executamos a mesma consulta nos dois cenários e conferimos tempo, blocos acessados e as 930 linhas retornadas em ambos. [Planos medidos](performance/explain_antes_depois.txt) |
| 7 | README e Docker Compose | Conferir os comandos que o professor executará em um clone novo. | O agente disse que faltava `--profile testes` nos dois comandos que chamam o serviço pelo nome. Também sugeriu `docker compose wait` para aguardar a inicialização. | Conferimos que o perfil é ativado ao chamar o serviço diretamente e que a suíte já havia terminado com código 0. Para versões sem `up --wait`, documentamos como conferir se o PostgreSQL está saudável com `docker compose ps`. O comando `docker compose wait` aguarda o encerramento dos contêineres. [Perfis](https://docs.docker.com/compose/how-tos/profiles/) · [Comando wait](https://docs.docker.com/reference/cli/docker/compose/wait/) |

A IA ajudou a transformar regras da marcenaria em casos que podemos repetir, como comparar R$ 1.999,99 com os R$ 2.000,00 exigidos para iniciar a produção. Ao executar as sugestões no nosso ambiente, identificamos tanto o banco incorreto do Java quanto as quebras de linha da sessão A. Se recomeçássemos, separaríamos os bancos já no primeiro teste e executaríamos o roteiro em um clone novo no Windows antes de documentá-lo.
