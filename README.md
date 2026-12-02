# Projeto A3 — Controle de Encomendas e Pagamentos de uma Marcenaria

Sistema de banco de dados relacional em **PostgreSQL 17** integrado a uma aplicação **Java 21 (JDBC)** para controle ponta a ponta de orçamentos, pedidos sob medida, pagamentos parcelados, compras de insumos e auditoria de produção de uma marcenaria.

---

## 1. Estrutura do Repositório

    a3-marcenaria/
    ├── der/                          # Diagrama Entidade-Relacionamento (DER) e Fluxograma
    │   ├── der_marcenaria.puml       # Modelo editável em PlantUML
    │   ├── der_marcenaria.png        # Imagem gerada a partir do modelo
    │   └── fluxograma_regras.png
    ├── sql/
    │   ├── 01_ddl.sql                # Criação das 9 tabelas com PK, FK, UK, CHECK e IDENTITY
    │   ├── 02_inserts.sql            # Massa de dados inicial e cenários de fronteira
    │   ├── 03_consultas.sql          # 10 consultas analíticas e operacionais (JOIN, CTE, Window)
    │   └── 04_indices.sql            # Índices estratégicos para filtros de status, prazos e FKs
    ├── procedures/
    │   └── postgresql_procedures.sql # 3 triggers (auditoria, recálculo e limite de pagamentos) e 2 procedures
    ├── performance/
    │   ├── carga_e_explain.sql       # Carga isolada e consulta antes e depois dos índices
    │   └── explain_antes_depois.txt  # Planos e tempos medidos no PostgreSQL 17
    ├── java/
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

### Decisões de modelagem

- **`compra_material` como entidade associativa ternária:** resolve o relacionamento N:M entre pedidos, materiais e fornecedores, permitindo registrar `quantidade` e `custo_unitario` histórico para apurar a margem bruta real de cada encomenda.
- **Política de exclusão (`CASCADE` vs. `RESTRICT`):** apenas `item_pedido` utiliza `ON DELETE CASCADE` (excluir um pedido em rascunho remove seus itens); `pedido`, `pagamento` e `compra_material` utilizam `ON DELETE RESTRICT` para proteger o histórico financeiro e fiscal.
- **Preservação do histórico.** As duas auditorias guardam os IDs de origem sem uma FK para o registro operacional. Assim, o evento de criação continua consultável mesmo após a exclusão de um pedido em rascunho. O pagamento e sua auditoria são gravados na mesma transação pela procedure e um `ROLLBACK` desfaz ambos.

---

## 3. Regras de Negócio Implementadas no Banco

Toda a integridade financeira e operacional é garantida diretamente no SGBD via *Stored Procedures* e *Triggers* (sem `COMMIT` interno, preservando o controle transacional da aplicação):

| Código | Regra de Negócio | Mecanismo no PostgreSQL | Erro em Caso de Violação |
| :--- | :--- | :--- | :--- |
| **RN-01** | Início da produção (`EM_PRODUCAO`) exige pagamento de sinal **>= 50%** do `valor_total`. | `sp_avancar_status_pedido` | `MARCENARIA-001` |
| **RN-02** | Não permite pagamento `<= 0`, em pedido `CANCELADO`/`ENTREGUE`, ou soma **> 100%** do pedido. | `sp_registrar_pagamento` | `MARCENARIA-002` / `MARCENARIA-003` |
| **RN-03** | Entrega (`ENTREGUE`) exige status anterior `PRONTO` e **100% do valor quitado**. | `sp_avancar_status_pedido` | `MARCENARIA-004` / `MARCENARIA-005` |
| **RN-04** | Toda criação ou alteração de status grava um evento em `auditoria_pedido`. | `trg_auditoria_pedido` | Automático (`AFTER INSERT/UPDATE`) |
| **RN-05** | O `valor_total` do pedido é recalculado automaticamente ao inserir/alterar/remover itens. | `trg_atualiza_valor_pedido` | Automático (`AFTER INSERT/UPDATE/DELETE`) |

---

## 4. Como Executar o Projeto

### Pré-requisitos
* **Docker Desktop** em execução
* **Java 17+** e **Maven** (ou IntelliJ IDEA)

### Passo 1: Subir o Banco de Dados (PostgreSQL 17)
Na raiz do projeto (`a3-marcenaria/`), execute:

    docker compose up -d --wait

Na primeira inicialização, o contêiner `marcenaria_pg` cria as nove tabelas, instala os três triggers e as duas procedures, carrega os dados iniciais e cria os índices.

### Passo 2: Executar as 10 Consultas SQL

    Get-Content sql/03_consultas.sql | docker exec -i marcenaria_pg psql -U marcenaria -d marcenaria

### Passo 3: Executar a Aplicação Java (CRUD + Testes de Fronteira)
Execute a classe `br.com.marcenaria.Main` pelo IntelliJ IDEA ou via terminal Maven:

    mvn -f java/pom.xml compile exec:java -Dexec.mainClass="br.com.marcenaria.Main"

### Resetar o Banco para o Estado Inicial Limpo

    docker compose down -v
    docker compose up -d --wait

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

## 6. Uso do Agente de IA

Em conformidade com os requisitos da disciplina, registra-se abaixo como o agente de Inteligência Artificial Generativa (Google Gemini) foi utilizado como ferramenta de apoio técnico durante o desenvolvimento deste projeto, bem como a validação realizada pela equipe:

| Etapa do Projeto | Apoio do Agente de IA | Validação e Autoria da Equipe |
| :--- | :--- | :--- |
| **Modelagem & DDL (`01_ddl.sql`)** | Revisão da normalização (3FN), nomenclatura de constraints (`pk_`, `fk_`, `uk_`, `ck_`) e política de integridade referencial (`CASCADE` vs. `RESTRICT`). | Definição do domínio da marcenaria, modelagem inicial de oito entidades, geração dos diagramas e execução limpa no PostgreSQL 17. |
| **Regras de Negócio (`postgresql_procedures.sql`)** | Estruturação sintática em *PL/pgSQL* para triggers de auditoria/recálculo e procedures com controle transacional externo e bloqueio `FOR UPDATE`. | Especificação das regras `RN-01` a `RN-05` e validação prática dos cenários de fronteira (`MARCENARIA-001` a `005`). |
| **Consultas & Performance (`03_consultas.sql`, `carga_e_explain.sql`)** | Apoio na escrita de CTEs, Window Functions (`SUM() OVER`, `RANK() OVER`) e geração da carga sintética de 20.000 registros. | Execução local das 10 consultas, medição real dos planos no `EXPLAIN (ANALYZE, BUFFERS)` e interpretação dos ganhos. |
| **Aplicação Java (`Main.java`) & Docker (`docker-compose.yml`)** | Estruturação do cliente Maven/JDBC (`PreparedStatement` e `CallableStatement`) e orquestração do container PostgreSQL 17. | Integração ponta a ponta no IntelliJ IDEA, depuração dos fluxos CRUD e conferência dos logs de execução. |
| **Documentação (`README.md`)** | Organização estrutural da documentação técnica e revisão textual. | Revisão integral do conteúdo, inserção dos diagramas e domínio técnico para a defesa oral. |
