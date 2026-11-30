# Activest — Plano de ajustes depois do uso de múltiplas IAs

> Fase: **Encerrado em 29/11/2026** — as etapas E0–E8 feitas; escopo declarado resolvido pelo Guilherme, que faz as
> operações de git (commit e PR da `TRACK_01-ajustes_multiplas_ia` para a `develop`). D1–D7 respondidas.
> Origem: ESCOPO "Ajustes Activest depois do uso de multiplas IA" (29/11/2026), aberto a partir das DÚVIDAS do mesmo
> dia. Entre 20 e 22/11/2026 o projeto foi trabalhado por outra conta (gateway — ESCOPO "Melhoria Activest ponytail",
> escopos A a D), com resultado insatisfatório. A `develop` voltou ao PR #23 em 29/11/2026, e só ficaram as alterações
> de front (PR #23) e os índices da `V25__listing_indexes.sql`.
> Objetivo: deixar o código, o banco do dev, o ambiente no ar e a documentação coerentes entre si depois da
> interferência. Isso inclui validar os índices da V25, documentar o que fica, tirar da documentação o que não existe
> e conferir a aplicação inteira. Pelas respostas de 29/11, entram também a revisão da bonificação, a falha da
> `FOREIGN_DIVIDENDS` e a avaliação da branch do valor aplicado da renda fixa.

---

## D. Discovery

### D.1 Linha do tempo (git, só leitura)

| Data | O que | Onde está hoje |
|---|---|---|
| 17/11 | `750a632` "Encerrando as requisições claude pessoal" (PR #20) | `develop` |
| 18/11 | Eventos do papel em Transações e bonificação sem custo no preço médio (PRs #21 e #22). **Não** foi feito pela outra conta (Guilherme, 29/11) | `develop` |
| 19/11 | `8d625d4` Valor aplicado da renda fixa pelo aplicado em aberto — escopo encerrado e comitado pelo Guilherme, sem PR | **só** na branch `TRACK_01-valor_aplicado_rf` (local e origin) |
| 20–21/11 | Melhoria do front-end, tema "Instrumento" (PR #23) | `develop` — **mantido** |
| 21/11 | Regra do ticker base no core (PR #24, escopo A da outra conta) | desfeito |
| 22/11 | Consultas repetidas (PR #25, escopo B) | desfeito |
| 22/11, noite | "E5" do escopo D (`PLANO_PERFIL_JAVA.md`, nunca comitado) — dele só ficou a `V25__listing_indexes.sql` | V25 no working tree |
| 29/11, 04:35 | `develop` resetada para `68b93ff` (merge do PR #23); `origin/develop` igual | — |

`uat` e `master` não contêm nada disso (pararam antes do PR #23). Os PRs #24 e #25 não tinham migration.

### D.2 Os índices da V25 (medidos no banco do dev em 29/11/2026)

A V25 foi aplicada pela app-api em 22/11/2026 às 18:40 e o checksum gravado (`-29444078`) é o do arquivo atual. Para
medir sem os índices, eles foram apagados dentro de uma transação desfeita com `ROLLBACK` — nada mudou no banco.
Tempos com o cache quente, 5 rodadas de cada consulta, a SQL exata do `IndicatorService.currentAll`.

| Índice | Com | Sem | Plano do PostgreSQL | Custo |
|---|---|---|---|---|
| `idx_fii_monthly_listing (issuer_id, reference_month DESC)` | 5,8 – 8,8 ms | 16,4 – 17,7 ms | com ele, o `DISTINCT ON` lê o índice já na ordem, sem `Sort` | 1,4 MB; `fii_monthly` só é gravada uma vez por mês |
| `idx_asset_cash_events_listing (asset_id, data_com) WHERE type IN (DIVIDENDO, JCP, RENDIMENTO)` | 21,7 – 27,4 ms | 21,3 – 22,9 ms | `Parallel Seq Scan` nos dois casos: **o índice não é usado pela listagem** | 12 MB e mais escrita em toda carga de proventos |

Por que o índice de proventos não serve:

- **O filtro dele não filtra.** `asset_cash_events` tem 396.191 linhas, das quais 395.519 (99,8%) são dos três tipos.
  O índice parcial é praticamente uma cópia do `idx_asset_cash_events_asset_date (asset_id, data_com)`, que já existe.
  As 50.628 leituras dele em `pg_stat_user_indexes` vêm de consultas por ativo, que o índice antigo já atendia.
- **A premissa do comentário está errada.** A listagem lê os proventos de 12 meses de **todos** os ativos da aba
  (48.126 linhas na janela); para isso o PostgreSQL prefere ler a tabela, com ou sem índice.
- **A medição da outra conta foi mal lida.** O "131 mil linhas" do comentário é o que cada um dos três processos do
  `Parallel Seq Scan` leu (16.004 + 116.059 por processo); a tabela tem 396 mil.

O comentário da V25 ainda:

- cita o `cvm_documents` como problema, mas não cria índice para ele. Também não precisa: a junção
  `company_quarters` × `cvm_documents` da listagem leva ~11 ms (19.703 documentos);
- aponta para `docs/planos/PLANO_PERFIL_JAVA.md`, arquivo que não existe.

**Desfazer a V25 já aplicada** (pergunta da D1). O Flyway gratuito não tem "undo", e a V25 só cria dois índices (não
mexe em dado). Por isso o desfazer manual é exato: apagar os dois índices e a linha da versão 25 em
`flyway_schema_history`, com as APIs paradas. Na subida seguinte, o Flyway vê a V25 (já reescrita) como nova e a
aplica. É o procedimento do `Claude.md` para migration provisória ("Convenções das migrations"). Nenhum outro banco
tem a V25: a pilha `activest-teste` não existe nesta máquina (sem contêineres nem volumes).

### D.3 O ambiente no ar roda código desfeito

Com `DEV_WATCH=false` (padrão), o rollback de 29/11 não chegou às APIs:

| Contêiner | Último reinício do Spring | Código em memória |
|---|---|---|
| `activest-app-api` | 22/11/2026, 18:40 (quando aplicou a V25) | a `develop` com os PRs #24 e #25 + o trabalho não comitado do "E5" daquela noite |
| `activest-adm-api` | 21/11/2026, 14:25 | a `develop` com o PR #24 |

Dentro dos dois contêineres, `target/classes` tem o `Tickers.class` do PR #24, cujo código-fonte não existe mais, e o
`IndicatorService.class` da app-api é de 22/11 18:40. O `dev-watch.sh reload` não resolve: arquivo apagado não sai de
`target/classes`. Só o reinício do contêiner limpa (`rm -rf $TARGETS` na subida).

Dados que esse código pode ter gravado:

- **Catálogo (adm-api, regra do ticker base):** nenhum provento dos tickers que a regra mudava (fracionário de classe
  B, ticker com hífen) foi buscado desde 21/11, e nenhum ativo foi inativado desde 21/11. Não há sinal de dado de
  catálogo afetado.
- **Dado de usuário (app-api):** a valorização e os proventos (tarefa `POSITIONS_REFRESH`, 21:00) se refazem na
  próxima rodada com o código certo. As fotografias das metas estão em D.9.

### D.4 Bateria em 29/11/2026

Rodada numa cópia isolada do repositório (`mvn verify`), para não mexer nos `target/` em uso:

| Módulo | Unitários | Integração |
|---|---|---|
| core | 266, **1 falha** | — |
| integration | 116 | — |
| adm-api | 171 | 110 |
| app-api | 242 | 319 |

A falha é o `SchemaTest.appliedMigrations`, que espera a V24 como última versão: **a V25 quebra o teste**. Front:
`tsc --noEmit` sem erro, `eslint` com 0 erro e 0 aviso, Vitest com 195 testes verdes; a tela responde em
`127.0.0.1:5173`.

### D.5 Documentação

- **A V25 não aparece em nenhum documento.** O precedente é a V18 (`PLANO_PERFORMANCE.md`): linha na tabela Flyway do
  `Claude.md`, seção no plano e verificação no `SchemaTest`.
- **O `Claude.md` anuncia uma funcionalidade que não está na `develop`.** O cabeçalho ("Antes: 19/11/2026 (Valor
  aplicado da renda fixa…") cita o `PLANO_VALOR_APLICADO_RENDA_FIXA.md` e a seção "Valor aplicado da renda fixa" em
  Fluxo de Transações; nenhum dos dois existe na `develop`. O texto entrou junto com o commit do front (`d26a48a`).
  Fica resolvido se a branch vier (D.7, D2).
- **A tabela Flyway do `Claude.md` está incompleta.**
  - Faltam a V9, a V10, a V11 e a V22.
  - A V12 e a V21 estão fora de ordem.
  - O título ainda é "V1 a V6 (consolidadas em 23/10/2026), V7 e V8".
- **"V25" tem dois sentidos.** "Tabelas — 16 + integrações (V25)", `integration_connections` "(V25)" e a convenção
  "(25/09/2026, V25)" falam da V25 **do PrimeVest** (integrações, hoje dentro da V1). Os comentários do código com
  numeração antiga ficam como estão (`Claude.md`, "Flyway"); a ambiguidade é só no texto do `Claude.md`.
- `docs/PENDENCIAS.md`, `README.md` e o `PLANO_FRONT_DESIGN.md` estão coerentes com a `develop`. O `README.md` não
  lista migrations.

### D.6 Bonificação e eventos do papel (PRs #21/#22)

Feitos pela conta pessoal (Guilherme, 29/11). Entram para revisão (D3), como Review de código contra o
`PLANO_EVENTOS_TRANSACOES.md`. A bateria de D.4 já os cobre: `PositionCalculatorAppliedEventsTest`,
`StockEventEntriesIT` e `stockEventRows.test.ts` estão verdes.

### D.7 Avaliação da branch `TRACK_01-valor_aplicado_rf` (D2, "exceção para avaliar")

- **O que é.** Um commit (`8d625d4`, 19/11/2026), 12 arquivos, +483/−39. Na renda fixa privada, o valor investido das
  telas (Dashboard, Carteira — coluna, totais, Top 5 — e Metas) passa a ser o **aplicado em aberto**: as compras menos
  o principal que os resgates levaram, separado do rendimento pelos lotes (`FixedIncomeLots`). `Position`, a
  valorização gravada e as regras E/F/G não mudam.
- **Origem.** Diferença de R$ 1.800,00 com o Investidor10 (Caixinha Turbo Flaviane).
- **Estado.** Plano próprio, encerrado em 19/11 com a Review do Guilherme e as D1–D7 aprovadas, comitado por ele.
  **Só nunca teve PR.**
- **Bateria da branch sozinha** (cópia isolada, 29/11): core 266, integration 116, adm-api 171 + 110, app-api
  246 + 320 — **tudo verde**. São 4 + 1 testes a mais que a `develop`, de `PortfolioServiceTest`, `FixedIncomeCurveIT` e
  `TransactionsIT`.
- **Conflitos com a `develop`** (`git merge-tree`, só leitura). O "Can't automatically merge" do GitHub é **um trecho
  só**: o cabeçalho "Última revisão" do `Claude.md`. Os dois lados reescreveram a mesma linha, e a `develop` já tem o
  texto do valor aplicado.
  - O `PortfolioPage.tsx`, alterado também pelo PR #23, junta sem conflito de texto. Mas a parte da branch usa
    `decoration-gray-500`, da paleta crua do Tailwind que o PR #23 tirou: vira `decoration-content-4`, como em
    `DividendsPage` e `IndicatorHistoryModal`.
  - O resto (`README.md`, Java, testes, `types/index.ts`, o plano) entra sem conflito.
- **Leitura do código.**
  - Mudança pequena e concentrada em `PortfolioService.displayInvested` (renda fixa: aplicado em aberto dos lotes; sem
    curva, aplicado − resgatado, nunca negativo).
  - `PositionValuationInfo.Info.openInvested` e dois campos novos no DTO (`appliedTotal`, `soldPrincipal`).
  - `GoalFactsLoader` passa a usar o mesmo valor (G7: metas = telas).
  - Os totais do front (`utils/portfolioTotals.ts`) somam campo a campo e continuam certos.
- **Efeito na tela:** o "Valor investido" do Dashboard cai pelo principal já resgatado (R$ 1.800,00 na Caixinha, na
  conciliação de 19/11).
- **Parecer:** a branch é trabalho revisado e aprovado, com testes, e o conflito é trivial. Recomendação: trazer neste
  escopo (D2 = b). Assim o `Claude.md` passa a descrever o código.

### D.8 Causa da falha da `FOREIGN_DIVIDENDS` (D4)

- **O que acontece.** 6 rodadas `FAILED` (20, 21, 24, 25, 26 e 27/11); a última boa foi em 28/11. O erro é chave
  duplicada em `uk_asset_cash_events (asset_id, type, data_com, value_per_share, seq)` no `UPDATE_CASH` do
  `ForeignCorporateEventsService`, e o lote inteiro aborta. Começou antes da V25 e não tem relação com a interferência.
- **Mecanismo, conferido no arquivo do Massive (`carga/data/massive/dividends/2026/2026-11.json.gz`) e no banco:**
  1. O Massive dá ao STRC (`asset_id` 122332) um provento por **dia corrido**, inclusive sábado e domingo (ex-dates
     21, 22, 28 e 29/11/2026).
  2. A data-com é o último pregão antes da ex-date (D5 do `PLANO_PROVENTOS_INTERNACIONAIS.md`). Assim, ex-dates de
     sexta a segunda caem na mesma data-com, e eventos de mesmo valor ganham parcelas 1, 2, 3…
  3. Quando a fonte corrige um evento (achado pelo `source_ref`), o `UPDATE_CASH` muda data-com e valor, mas mantém o
     `seq` antigo.
  4. Se a nova chave já tem um evento com aquele `seq`, a gravação bate na unicidade.
- **Exemplo do banco:** data-com 20/11 tem `E3ad…` 0,03 seq 1, `P4b35…` 0,04 seq 1 e `P2b63…` 0,03 seq 2.
- **Correção proposta (S8):** o `seq` passa a ser recalculado quando a correção muda a chave.

### D.9 As fotografias das metas (D6, explicada)

- **O que são.** A "fotografia" é a linha diária de `goal_snapshots`: indicador, alvo, progresso e situação de cada
  meta ativa, gravados pela tarefa `GOALS_SNAPSHOT` (21:30) e também depois de transação ou de "catálogo mudou"
  (upsert do dia).
- **Onde aparecem.** No gráfico **Evolução** da página da meta (`/goals/:id`): a linha é recalculada a cada abertura;
  os **pontos** são as fotografias.
- **O período em questão.** De 21/11 (código com o PR #24) a 29/11 (PR #25 e o "E5"), as fotografias foram tiradas
  pelo código desfeito: 17 metas ativas, 126 fotografias de 22 a 28/11, mais as de 21 e 29/11.
- **Risco esperado: baixo.** O PR #25 dizia "sem mudar nenhum número visível ao usuário" (`PLANO_CONSULTAS_REPETIDAS`,
  objetivo).
- **Como conferir.** Depois do reinício (S3), o `GET /goals/{id}/history` devolve, para as mesmas datas, a linha
  recalculada pelo código certo e as fotografias. Comparando as duas, se baterem, não há nada a fazer. A fotografia
  de hoje é regravada pela própria tarefa das 21:30.

---

## I. Impact

| Componente | Efeito |
|---|---|
| `V25__listing_indexes.sql` (core) | fica só com o índice do `fii_monthly`; comentário corrigido |
| Banco do dev (`db_activest`) | sai o `idx_asset_cash_events_listing` (12 MB); a linha 25 de `flyway_schema_history` é refeita |
| `SchemaTest` (core) | passa a esperar a V25 e confere os dois índices |
| `activest-app-api` e `activest-adm-api` no ar | reiniciados: passam a rodar o código da `develop` (+ este escopo). O que os PRs #24 e #25 e o "E5" mudavam **some das APIs no ar**, que é o efeito esperado do rollback |
| Valor aplicado da renda fixa (D2 = b) | `PortfolioService`, `PositionValuationInfo`, `PortfolioAssetDetailDTO`, `GoalFactsLoader`, `PortfolioPage.tsx`, `types/index.ts`, testes, `README.md`, o plano da branch. O valor investido da renda fixa privada muda no Dashboard, na Carteira, no Top 5 e nas Metas |
| `ForeignCorporateEventsService` (adm-api) e `ForeignCorporateEventsIT` | `seq` recalculado na correção que muda a chave; teste novo |
| Dado de usuário derivado | valorização e proventos refeitos pela `POSITIONS_REFRESH`; proventos em dólar da carteira refeitos pelo "catálogo mudou" da `FOREIGN_DIVIDENDS` |
| `Claude.md`, `docs/PENDENCIAS.md`, `PLANO_PERFORMANCE.md`, este plano | documentação |
| Endpoints e entidades JPA | não mudam. O DTO da Carteira ganha `appliedTotal` e `soldPrincipal` (D2 = b), campos novos e opcionais |

Riscos e dependências:

- **Reiniciar interrompe rodada em andamento.** Uma tarefa `RUNNING` vira `FAILED` na subida (`TaskStartup`). O
  reinício é feito fora dos horários das tarefas (nenhuma entre ~10:00 e 13:30, salvo a fila de integrações). Na
  subida, as tarefas com `run_on_startup` sem rodada no dia rodam sozinhas.
- **Ordem obrigatória na E1:** APIs paradas → banco acertado → V25 reescrita → APIs de pé. Com a V25 editada e o
  histórico antigo no banco, o Flyway recusa a subida por *checksum mismatch*.
- **O merge da branch é git, e o git é do Guilherme (REGRAS 3.1).** Ele roda o merge na branch do escopo; o Claude
  resolve o conflito editando os arquivos e confere; o commit é dele.
- **Mudança de número visível (D2 = b):** o valor investido da renda fixa privada com resgate cai pelo principal
  resgatado. É o objetivo daquele escopo, já aprovado em 19/11; aqui é só reconferido com o código atual.
- **A correção da `FOREIGN_DIVIDENDS` muda a numeração de parcela** só dos eventos corrigidos que mudam de chave. A
  parcela não aparece na tela, e o provento da carteira é pelo evento.

---

## 2. Planning

### 2.1 Solução

**S1 — V25 enxuta (D1 = A).**

1. Com as duas APIs paradas: `DROP INDEX idx_asset_cash_events_listing; DROP INDEX idx_fii_monthly_listing;
   DELETE FROM flyway_schema_history WHERE version = '25';`
2. A V25 é reescrita só com `idx_fii_monthly_listing`, com o comentário verdadeiro: números de 29/11, por que o índice
   de proventos não entrou, referência a este plano.
3. Na subida, o Flyway aplica a V25 nova.

**S2 — `SchemaTest`.** `appliedMigrations` espera a V25 e confere que `idx_fii_monthly_listing` existe (com
`reference_month DESC` na definição) e que `idx_asset_cash_events_listing` não existe. O `@DisplayName` ganha "o
índice do último informe de FII".

**S3 — Ambiente alinhado ao repositório.**

1. `docker compose restart app-api adm-api` — a subida limpa `target/classes`, compila o que está no disco e aplica
   a V25.
2. Conferir no log:
   - "Successfully applied 1 migration … v25";
   - "Started" nas duas;
   - nenhum `Tickers.class` nos contêineres.
3. Rodar a `POSITIONS_REFRESH` pela tela de Tarefas (Run) e conferir `SUCCEEDED`.
4. Conferir as metas com `node carga/scripts/conferencia/metas.mjs` (G7).
5. Comparar, em `/goals/{id}/history`, as fotografias de 21 a 29/11 com a linha recalculada (D.9). (Na execução,
   esse método se mostrou inválido — ver o andamento de 29/11, E4 — e foi trocado pela refotografia do dia.)

**S7 — Valor aplicado da renda fixa (D2 = b, recomendada).**

1. O Guilherme roda `git merge origin/TRACK_01-valor_aplicado_rf` na branch do escopo.
2. O Claude resolve o conflito do cabeçalho do `Claude.md`: "Última revisão" de 29/11, com as entradas de 20/11 e
   19/11 preservadas. Troca `decoration-gray-500` por `decoration-content-4` no `PortfolioPage.tsx`.
3. Reconferência no dev:
   - "Valor investido" do Dashboard e da Carteira (Caixinha Turbo: aplicado em aberto × aplicado total, dica
     principal/rendimento no RESGATADO);
   - conferência das metas (G7);
   - Carteira nos dois temas.

(D2 = a: tirar do `Claude.md` o texto do valor aplicado e registrar a branch no `PENDENCIAS.md`.)

**S8 — `FOREIGN_DIVIDENDS` (D4 = b).**

1. Em `ForeignCorporateEventsService.writeDividends`, quando a correção muda a chave `(ativo, data-com, valor)`, o
   evento recebe a próxima parcela livre da chave nova, pelo mesmo mapa `seqByKey` que numera as inserções.
   `UPDATE_CASH` passa a gravar o `seq`. Correção que não muda a chave mantém a parcela.
2. Caso novo no `ForeignCorporateEventsIT`: dois eventos na mesma data-com (ex-dates de sábado e segunda), e a
   correção de um terceiro para a chave deles. A rodada termina sem erro e com os três eventos distintos.
3. Depois da subida: Run da `FOREIGN_DIVIDENDS` → `SUCCEEDED`, e nenhum evento duplicado (ativo, tipo, data-com,
   valor, `source_ref`).

**S5 — Revisão da bonificação (D3).** Review do PR #21/#22 contra o `PLANO_EVENTOS_TRANSACOES.md`: código, testes,
casos de borda (fração, posição zerada, bonificação do exterior) e a conferência da KLBN4 no navegador (preço médio
R$ 3,46 como a corretora; R$ 3,53 na base do IR, no (i)). O que a revisão apontar vira correção neste escopo, se for
pequeno, ou item no `PENDENCIAS.md`, com a sua decisão.

**S4 — Documentação.**

- `Claude.md`:
  - "Última revisão" de 29/11/2026;
  - tabela Flyway completa e em ordem até a V25 (D5), com o título "V1 a V6 (consolidadas em 23/10/2026) e V7 a V25";
  - "(V25 do PrimeVest)" nos três pontos de D.5;
  - em "Proventos dos ativos internacionais", a regra da parcela na correção;
  - a linha de testes com a contagem nova.
- `docs/PENDENCIAS.md`: só o que ficar em aberto (fotografias divergentes, se houver; achados da revisão).
- `PLANO_PERFORMANCE.md`: adendo de uma linha apontando para este plano (índice do `fii_monthly`).
- Este plano: andamento e resultado.

**S6 — Limpeza.** Os dois arquivos de medição (`.claude/logs/v25/explain.sql` e `bench.sql`) são apagados (regra
6.4; o Claude pede a permissão de exclusão da pasta).

### 2.2 Critérios de aceitação

1. A V25 cria só `idx_fii_monthly_listing`. O comentário não cita arquivo inexistente e traz os números medidos.
2. No banco do dev, `idx_asset_cash_events_listing` não existe, `idx_fii_monthly_listing` existe, e o checksum da V25
   em `flyway_schema_history` é o do arquivo.
3. O `EXPLAIN` da consulta do `fii_monthly` da listagem usa `idx_fii_monthly_listing`, sem `Sort`.
4. `mvn clean verify` todo verde (com o `SchemaTest`, os testes da branch e o caso novo da `FOREIGN_DIVIDENDS`).
   `tsc`, `eslint` e Vitest verdes.
5. Reinício e tarefas:
   - as duas APIs reiniciadas depois das alterações, com "Started" no log e sem classes órfãs em `target/classes`;
   - `POSITIONS_REFRESH` e `FOREIGN_DIVIDENDS` terminam `SUCCEEDED`;
   - a conferência de metas fica verde.
6. Fotografias de 21 a 29/11 iguais à linha recalculada, ou a diferença levada a você (D6).
7. Telas, nos dois temas:
   - as abas Ações e FIIs de Ativos abrem;
   - Carteira e Dashboard mostram o valor aplicado em aberto da renda fixa (D2 = b).
8. Nenhum documento cita arquivo que não existe na `develop`. O `Claude.md` descreve o código. A tabela Flyway chega
   à V25.

### 2.3 Decisões

#### 2.3.1 Tomadas em 29/11/2026

| # | Decisão |
|---|---|
| D1 | **A** — reescrever a V25 só com o índice do `fii_monthly` e desfazer a V25 aplicada no banco do dev (D.2, "Desfazer a V25 já aplicada") |
| D3 | não foi feita pela outra conta, mas **entra para revisão** (S5) |
| D4 | **entra neste escopo** (lida como "b — corrigir aqui"; a resposta foi "Sim" à pergunta "entra aqui?") (S8) |
| D5 | **sim** — tabela Flyway completa e em ordem |
| D7 | branch `TRACK_01-ajustes_multiplas_ia` |

#### 2.3.2 Para o Guilherme responder

| # | Pergunta | Opções | Recomendação |
|---|---|---|---|
| **D2** | Depois da avaliação (D.7): trazer a branch `TRACK_01-valor_aplicado_rf`? | **a** não agora: tirar o texto do `Claude.md` e registrar a branch no `PENDENCIAS.md` · **b** trazer neste escopo (S7): você faz o merge, eu resolvo o conflito e reconfiro | **b**: trabalho já revisado e aprovado por você em 19/11, bateria verde, um conflito só (texto do cabeçalho) |
| **D6** | Fotografias das metas de 21 a 29/11 (D.9) | **a** conferir depois do reinício; se baterem com a linha recalculada, nada a fazer; se não, eu trago a diferença para você decidir · **b** apagar essas fotografias sem conferir | **a** |

### 2.4 Etapas do plano

| # | Etapa | O que | Conferência |
|---|---|---|---|
| E0 | Branch | você cria `TRACK_01-ajustes_multiplas_ia` a partir da `develop` e, com D2 = b, faz o merge da `TRACK_01-valor_aplicado_rf` | — |
| E1 | V25 e `SchemaTest` | S1 e S2 (APIs paradas durante a S1) | critérios 1 e 2 |
| E2 | Valor aplicado | S7: conflito resolvido, token de cor | compila; testes da branch |
| E3 | `FOREIGN_DIVIDENDS` | S8: código e teste | `ForeignCorporateEventsIT` |
| E4 | Ambiente | S3 + conferências da S7 e da S8 no dev | critérios 3, 5, 6 e 7 |
| E5 | Bateria | `.\.claude\build.ps1 -Verify`, front (`tsc`, `eslint`, Vitest) | critério 4 |
| E6 | Revisão da bonificação | S5 | relatório da revisão |
| E7 | Documentação | S4 | critério 8 |
| E8 | Limpeza e Commit | S6; conferência final (`git status`, `git diff`) e sugestão da mensagem | — |

### 2.5 Quem faz

| Quem | O quê |
|---|---|
| Guilherme | responde D2 e D6 e aprova o plano ("mandou executar"); E0 (branch e, com D2 = b, o merge); commit e PR |
| Claude | E1 a E8: banco, migration, código, testes, resolução do conflito, reinício das APIs, tarefas, conferências, revisão, documentação e a sugestão da mensagem de commit |

### 2.6 Andamento

| Data | Etapa | O que |
|---|---|---|
| 29/11/2026 | Discovery, Impact, Planning | levantamento a partir das DÚVIDAS do mesmo dia (git, banco, logs, bateria numa cópia isolada); primeira versão do plano com D1–D7 |
| 29/11/2026 | Planning (revisão) | D1, D3, D4, D5 e D7 respondidas; avaliação da branch do valor aplicado (bateria verde, um conflito); causa da `FOREIGN_DIVIDENDS` (parcela mantida na correção que muda a chave); explicação das fotografias. Aguardando D2, D6 e a aprovação |
| 29/11/2026 | Decisões | D2 = b (o Guilherme fez o merge da `TRACK_01-valor_aplicado_rf` na `TRACK_01-ajustes_multiplas_ia`), D4 = b (corrigir aqui), D6 = a (conferir). Implementation autorizada |
| 29/11/2026 | E2 | conflito do `Claude.md` resolvido (fica o cabeçalho da `develop`, que já descrevia o valor aplicado); `decoration-gray-500` → `decoration-content-4` no `PortfolioPage.tsx` |
| 29/11/2026 | E1 | APIs paradas (nenhuma rodada `RUNNING`); `DROP INDEX` dos dois índices e `DELETE` da linha 25 de `flyway_schema_history`, numa transação; V25 reescrita só com `idx_fii_monthly_listing`; `SchemaTest` na V25 (confere os dois índices) — 10 testes verdes |
| 29/11/2026 | E3 | `ForeignCorporateEventsService`: parcela da chave nova na correção que muda data-com ou valor (`UPDATE_CASH` com `seq = COALESCE(CAST(? AS SMALLINT), seq)`); `ForeignCorporateEventsIT.correctionOntoTakenKey` — 5 testes verdes |
| 29/11/2026 | E4 (parcial) | adm-api de pé: Flyway "Successfully applied 1 migration … v25", checksum `-396978081` = arquivo, `Tickers.class` fora de `target/classes`; `EXPLAIN` da aba FIIs com `Index Scan using idx_fii_monthly_listing`. A app-api não subiu: o `MTAgentService` (MiniTool ShadowMaker) ocupou a 8080 enquanto ela estava parada ("Porta 8080 sequestrada" no `Claude.md`) e pará-lo exige administrador — pedido ao Guilherme |
| 29/11/2026 | E5 | `.\.claude\build.ps1 -Verify` (`mvn clean verify`, 7 min 31 s): core 266; integration 116; adm-api 171 + 111; app-api 246 + 320 — **todos verdes**. Front: `tsc` sem erro, `eslint` 0/0, Vitest 195 verdes |
| 29/11/2026 | E6 | revisão da bonificação (PRs #21/#22): consulta escopada pelo dono (`StockEventEntryService` pela carteira do usuário), base BROKER/TAX coerente (`positionsWithTaxOf` só onde o custo difere; venda do exterior e "Informar custo" na TAX), fração e evento sobre posição zerada fora da linha (D2), origem do custo do IR (`CATALOG`/`USER`/`MISSING`). Achado menor: a data ex dos eventos do **exterior** sai do calendário da B3 (`AppliedStockEvent.exDateOf` → `BusinessCalendar`), na linha do extrato e no aviso "evento aplicado" — num feriado brasileiro ou americano o dia mostrado difere do da bolsa dos EUA. Só exibição; a posição não usa a data ex. Vai para o `PENDENCIAS.md`; a conferência da KLBN4 no navegador fica para quando a app-api subir |
| 29/11/2026 | E7 | `Claude.md`: revisão de 29/11, tabela Flyway completa e em ordem (V9, V10, V11, V22 e V25 acrescentadas; V12 e V21 no lugar; título "V7 a V25"), "(V25 do PrimeVest)" nos três pontos, regra da parcela na `FOREIGN_DIVIDENDS`, nota da V25 em "Performance das listagens", contagem dos testes; `PENDENCIAS.md` seção 52 (52.1, data ex do exterior); adendo no `PLANO_PERFORMANCE.md`; andamento no `PLANO_VALOR_APLICADO_RENDA_FIXA.md` |
| 29/11/2026 | E4 | o Guilherme parou o `MTAgentService` (administrador); app-api de pé: Flyway "Successfully validated 25 migrations … up to date", "Started", sem `Tickers.class` nem `GoalProfile.class` em `target/classes`; na subida, "Valorizacao regravada: 1 posicoes" (o BTC, cujo fechamento a adm-api recuperou na subida dela). `POSITIONS_REFRESH` (rodada 628) `SUCCEEDED` — 61 posições, 0 proventos novos. `FOREIGN_DIVIDENDS` (rodada 627, manual) `SUCCEEDED` em 6 min 20 s — 24.448 proventos lidos, 7.262 iguais, nenhum atualizado (a fonte não corrigiu nada hoje; o caminho da correção fica provado pelo teste); nenhum evento duplicado por (ativo, tipo, data-com, valor, `source_ref`). Conferência das metas (`metas.mjs`): 8 de 8 "ok". Telas no navegador (1440 px, claro e escuro, sem erro de console): Carteira › Renda Fixa com VALOR APLICADO R$ 2.434,96 no RDB Nubank (aplicado total R$ 4.210,00), RESGATADO R$ 1.810,14 com a dica "Principal: R$ 1.775,04 · Rendimento: R$ 35,10" sublinhada em `decoration-content-4`; Dashboard com valor investido R$ 89.800,21; Ativos › Ações (405) e FIIs (331); Transações da KLBN4 com a linha "Bonificação 1%" (300 → 303, R$ 0,00, IR R$ 12,9456). API: KLBN4 preço médio R$ 3,46456667 e R$ 2.078,74; para o IR R$ 3,52929492 e R$ 2.117,58 — os números do `PLANO_EVENTOS_TRANSACOES.md`. Listagem pela API (3 chamadas): FIIs 102–159 ms, Ações 131–146 ms |
| 29/11/2026 | E4 — fotografias (D6) | a comparação foto × linha recalculada de `/goals/{id}/history` (S3, passo 5) **não serve**: as diferenças aparecem também em 16–19/11, antes da outra conta, porque a linha usa os dados e as janelas de hoje (preços, índices que chegaram depois, janela móvel) e, em parte das metas, mede outra grandeza que o indicador da foto. Trocada por uma prova limpa: as 18 fotografias de 29/11 tiradas às 21:22 pelo código desfeito foram guardadas e a `GOALS_SNAPSHOT` (rodada 629, `SUCCEEDED`) refez o dia com o código certo — 10 iguais e 8 com diferença pequena (PAT-1 R$ 93.487,49 → R$ 93.528,14; RNT/RIS/ALO até 0,05 p.p.), explicada pelo fechamento do BTC de 21:50, posterior à foto antiga. Nada indica que o código desfeito calculava diferente; as fotografias de 21 a 28/11 ficam (D6 = a) e a de 29/11 já é a do código certo |
| 29/11/2026 | E6 | conferência da KLBN4 no navegador e pela API feita (ver E4): sem achado novo além do 52.1 |
| 29/11/2026 | E8 | arquivos de medição apagados (`.claude/logs/v25/`, com a permissão de exclusão da pasta); scripts e planilhas temporários fora do repositório apagados. Conferência final só de leitura (`git status`, `git diff`) e mensagem sugerida |
| 29/11/2026 | Encerramento | escopo declarado resolvido pelo Guilherme ("escopo resolvido, feche que faço o PR"); commit e PR com ele |
| 29/11/2026 | Pós-encerramento | o Guilherme desinstalou o MiniTool ShadowMaker (o `MTAgentService` não existe mais; a 8080 só com o Docker, conferido); nota em "Porta 8080 sequestrada pelo WinNAT" do `Claude.md` |
