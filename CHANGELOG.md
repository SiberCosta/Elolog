# CHANGELOG — ELOLog

Registo das alterações feitas no âmbito da auditoria integral de 16/12/2026 (relatório e lista central de problemas AUD-001…068 em `elolog-producao`/projeto: `auditoria-2026-12-16/`). O histórico anterior está em `documentacao/HISTORICO_VERSOES.md`.

## [Por publicar] — 16/12/2026 · Fases 0 e 1 da recuperação

### Fase 0 — rede de testes
- **AUD-018** `ferramentas/supabase/correr-testes-sql.py`: um ficheiro de teste com 0 verificações passa a falhar; um `ERROR` só é aceite quando é o relatório final de propósito (`raise exception 'RELATORIO …'`).
- **AUD-047** `ferramentas/auditoria.cjs` passa a correr no CI (job `auditoria`) e falha com qualquer problema. Regras novas: texto entre plicas em atributos `on…=` (XSS) e nomes de RPC que não existem em `supabase/migrations`.
- **AUD-017** Teste de fumo E2E `ferramentas/e2e/fumo.cjs` no CI (job `e2e`, Playwright 1.63.0, modo de demonstração, sem servidor): 4 perfis × 3 larguras (390/820/1280), cada opção do menu lateral sem erro de JavaScript nem deslocamento horizontal.
- **AUD-020** Teste SQL `57_isolamento_financeiro.sql` (16 verificações): prestadores não veem nem alteram pagamentos/encomendas uns dos outros; clientes só veem os seus; anónimo não lê nada.

### Fase 1 — P0
- **AUD-001 / AUD-041 / AUD-003 / AUD-004 (parcial)** XSS:
  - nova função global `jsArg(v)` (`app/comum/registo.js`): passa texto como literal JavaScript seguro dentro de `on…="f(…)"`;
  - 67 atributos `on…=` em 18 ficheiros deixam de usar `'${esc(…)}'` (o `&#39;` voltava a ser plica antes de o código correr);
  - lista de funcionários (`prestador/equipa-terreno-1.js`), detalhe da operação e propostas (`comum/operacoes-2.js`, `operacoes-3.js`) e destinatário (`cliente/apoio-acompanhamento.js`) passam a escapar o texto;
  - servidor: `clientes`, `funcionarios` e `empresas` recusam nomes com `<`, `>`, `` ` ``, caracteres de controlo ou mais de 200 caracteres (migração `20261216100000_reembolsos_nomes`). Plicas e aspas continuam permitidas.
- **AUD-002** Reembolsos: o ecrã «Registar reembolso» grava `estado 'pago'` (contrato de pagamentos); gatilho `pagamento_reembolso_estado` converte `reembolsado` → `pago` nas linhas `tipo 'reembolso'` (versões antigas em cache). Teste SQL `56_reembolsos_nomes.sql` (9 verificações).
- Produção a 16/12 (leitura): 0 reembolsos afetados; 0 nomes que violem a regra nova.
