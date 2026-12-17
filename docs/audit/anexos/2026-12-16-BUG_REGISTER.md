# BUG_REGISTER — Auditoria integral ELOLog (16/12/2026)

Versão auditada: `SiberCosta/Elolog` main @ `f24e90d` (PR 101). Só leitura: nenhum ficheiro, base de dados, política ou configuração foi alterado.
`B` = `supabase/migrations/20261205000000_linha_de_base.sql`. `M/` = `supabase/migrations/`. Caminhos JS relativos à raiz do repositório.

**Tipo:** EC = erro confirmado · SF = suspeita fundamentada · FI = funcionalidade incompleta · NI = não implementada · MR = melhoria recomendada · NV = limitação não verificável.
**Estado:** todos os problemas estão `Aberto` (nenhuma correção foi feita nesta missão). «Decisão» = precisa de decisão de negócio do Siber antes de corrigir.
**Origem:** IDs provisórios dos especialistas (FE = 01 Frontend, BE = 02 Backend/Segurança, RN = 03 Regras de negócio, QA = 04 QA). Complexidade: S (≤ 1 dia), M (2–4 dias), L (≥ 1 semana).

Totais: **68 problemas únicos** (78 achados, 10 fundidos) — **P0: 2 · P1: 20 · P2: 28 · P3: 18**.

---

## P0 — Crítico

### AUD-001 · Segurança / Administração · EC (código) · P0 · M
- **Descrição:** XSS armazenado. No ecrã de clientes da administração, o nome do cliente é posto dentro de `onclick="adminClientHistory('${esc(c.nome)}')"`. `esc()` converte `'` em `&#39;`, mas o navegador descodifica a entidade antes de compilar o handler, e a plica fecha a string JS. Um cliente que se registe com o nome `');…;//` executa código na sessão do administrador da plataforma quando este clica em «Histórico».
- **Evidência:** `app/administracao/dados-servidor.js:40` (excerto verificado à mão) e `:8` (definição de `esc`). Servidor sem validação do nome: `clientes.nome text NOT NULL` sem CHECK nem gatilho (`B:7324-7334`); o INSERT é feito pelo navegador (`app/comum/servidor-adaptador.js:19`) e a política `clientes_criar` (`B:11063`) só verifica `id = auth.uid()`. CSP com `script-src 'unsafe-inline'` (`app/area-cliente.html:4`). Sessão em `sessionStorage`.
- **Impacto:** o administrador da plataforma lê todas as tabelas (`admin_plataforma_le`) e altera comissões, planos e clientes. Sem MFA obrigatório (AUD-006), o código injetado age com esse poder.
- **Causa:** escape HTML usado num contexto JavaScript; confiança na validação do cliente.
- **Dependências:** agrava-se com AUD-006 e AUD-039; mesma família de AUD-003, AUD-004 e AUD-041.
- **Solução:** trocar `onclick` com valores por `data-*` + delegação (`addEventListener`), como já faz `adminSelectOperationProvider`; CHECK/gatilho no servidor para `clientes.nome` (comprimento e caracteres `<>"'\``); retirar `'unsafe-inline'` (AUD-039).
- **Critério de aceitação:** um nome com `'`, `);` e `<img onerror>` aparece como texto e não executa; INSERT com esses caracteres é recusado pelo servidor.
- **Teste:** E2E (Playwright, base de teste) com cliente malicioso → ecrã de clientes da administração; teste SQL de recusa do INSERT. **Exploração não demonstrada em navegador** (regra de só leitura).
- **Origem:** FE-02, BE-03, FE-06.

### AUD-002 · Pagamentos / Comissões · EC · P0 · M
- **Descrição:** o reembolso registado pelo prestador no ecrã é gravado com `estado:'reembolsado'`, mas todos os cálculos só somam linhas com `estado='pago'`. O reembolso nunca desce o total pago: o portão de Expedição (100 % pago) deixa passar uma encomenda reembolsada, o cliente vê o valor como pago e a comissão não é estornada.
- **Evidência:** `app/prestador/pagamentos-servidor.js:48` (`tipo:"reembolso",…,estado:"reembolsado"`); `M/20261209000000_pagamento_estado.sql:27, 63, 129` (`… estado = 'pago'`); gatilho de comissão só reage a `new.estado='pago'` (`M/20261209200000_comissoes.sql:140-151`). Nenhuma função trata `'reembolsado'`.
- **Impacto:** dinheiro devolvido conta como recebido; expedição sem pagamento; livro de comissões errado (contraria a decisão «reembolso → estorno proporcional»). Possíveis dados históricos afetados (não verificável sem ler a produção).
- **Causa:** contrato de 09/12 assumiu reembolso concluído = `estado 'pago'` + `tipo 'reembolso'`; o ecrã não foi alinhado.
- **Dependências:** AUD-007, AUD-010.
- **Solução:** alinhar o ecrã ao contrato (`estado:'pago'`, `tipo:'reembolso'`) ou aceitar `reembolsado` nas três funções e no gatilho; migração para corrigir linhas existentes (só com autorização e após leitura da produção).
- **Critério de aceitação:** depois de um reembolso pelo ecrã: total pago desce, falta sobe, Expedição recusada, estorno proporcional lançado.
- **Teste:** SQL em base descartável que reproduz o INSERT do ecrã e verifica `pagamento_estado`, `encomenda_falta('expedicao')` e `comissao_lancamentos`.
- **Origem:** RN-01 (confirmado à mão pelo agente central).

---

## P1 — Alto

### AUD-003 · Prestador / Equipa · EC (código) · P1 · S
- **Descrição:** a lista de funcionários insere `e.name` e `e.email` em `innerHTML` sem escape. O servidor só limita o tamanho do nome (2–100), não os caracteres.
- **Evidência:** `app/prestador/equipa-terreno-1.js:32`; `servidor/supabase/functions/_shared/validar.ts:117`.
- **Causa:** ecrã do modo local reaproveitado no modo servidor. **Dependências:** AUD-001 (mesma correção de base).
- **Solução:** `escapeHtml()` em todos os campos; validação de caracteres no servidor.
- **Critério/Teste:** funcionário com nome `<img src=x onerror=…>` aparece como texto. Origem: FE-01, BE-03.

### AUD-004 · Operações (ficha, propostas, apoio) · SF · P1 · M
- **Descrição:** os renderizadores de encomendas e propostas colocam texto livre (cliente, origem, destino, notas, mensagem da proposta, destinatário) em `innerHTML` sem escape.
- **Evidência:** `app/comum/operacoes-2.js:79-132` (`showOperationDetail`), `app/comum/operacoes-3.js:42`, `app/cliente/apoio-acompanhamento.js`. Os dados chegam do servidor via `cliente/sincronizar.js:24` e `prestador/encomendas-servidor.js`.
- **Por confirmar:** se, no modo servidor, outro renderizador se sobrepõe a estes.
- **Solução:** escape sistemático. **Teste:** encomenda com notas `<img onerror>` no detalhe (cliente e prestador). Origem: FE-03.

### AUD-005 · Pagamentos · EC · P1 · M/L
- **Descrição:** pagamentos manuais (financeiro, numerário de terreno) são INSERT/UPDATE diretos na tabela. O servidor só impõe `valor > 0`: não verifica valor ≤ falta, reembolso ≤ pago, coerência do tipo, moeda, nem idempotência (duplo clique = dois pagamentos). Uma linha `pago` pode passar a `anulado/pendente/reembolsado` sem estorno de comissão.
- **Evidência:** políticas `pag_financeiro_criar` e `pag_financeiro_editar` (`B:11436`, `B:11440`); CHECK só `valor>0` (`B:7907-7925`); limites só no ecrã (`app/prestador/pagamentos-servidor.js:21-26`, `app/prestador/extras-servidor.js:37`); nenhum gatilho de imutabilidade (`B:9595-9971`). Confirmado pelos especialistas 02 e 03.
- **Dependências:** AUD-002, AUD-007, AUD-009, AUD-010.
- **Solução:** RPC `registar_pagamento` / `registar_reembolso` (SECURITY DEFINER, `FOR UPDATE` da encomenda, chave de idempotência); retirar INSERT/UPDATE direto da RLS aos papéis de empresa; gatilho de imutabilidade em linhas `pago`; anulação gera lançamento negativo.
- **Teste:** pedido duplicado, valor acima da falta, reembolso acima do pago, pagar→anular. Origem: RN-02, RN-03.

### AUD-006 · Autenticação / Administração · EC (configuração por omissão) · P1 · S
- **Descrição:** o MFA do administrador da plataforma só é exigido se `plataforma_config.exigir_mfa_admin='true'`; o valor por omissão é `'false'`. Sessões aal1 de administrador têm leitura global.
- **Evidência:** `B:1489` (`private.mfa_ok`); `supabase/seed.sql:17` (comentário: «desligada, como na produção a 05/12/2026»). Valor atual na produção **não verificado** (exige leitura da produção).
- **Solução:** ativar depois de todos os administradores terem segundo fator, ou tornar aal2 obrigatório em `e_admin_plataforma()`.
- **Teste:** JWT aal1 de admin → `select * from clientes` devolve 0 linhas; aal2 → devolve. Exige escrita na produção (configuração). Origem: BE-01.

### AUD-007 · Pagamentos / Documentos / Terreno · EC (lógica) · P1 · M
- **Descrição:** INSERTs validam `empresa_id = minha_empresa()` mas não que `encomenda_id` (ou `cliente_id`) pertença à mesma empresa. Um financeiro pode registar um pagamento `pago` numa encomenda de outro prestador (precisa do UUID, não adivinhável): altera o estado de pagamento e a comissão alheios, e o cliente alheio passa a ver essa linha.
- **Evidência:** FK simples `pagamentos_encomenda_id_fkey` (`B:10534`); `M/20261209000000_pagamento_estado.sql:27-28` soma por `encomenda_id` sem filtrar empresa; `docs_empresa_criar` (`B:11146`), `documento_validar` (`B:879`), `terreno_gerir` (`B:11659`).
- **Solução:** FK composta `(empresa_id, encomenda_id)` ou gatilho de coerência; filtrar por empresa em `pagamento_estado`. **Teste:** financeiro da empresa A com `encomenda_id` da empresa B → recusado. Origem: BE-02.

### AUD-008 · Pagamentos / Moedas · EC · P1 · S/M
- **Descrição:** `pagamentos.moeda` tem default `'EUR'` e nenhum caminho a define a partir da encomenda; pagamentos de encomendas em STN ficam como EUR. `pagamento_estado` soma sem comparar moedas; mensagens do prestador fixas em «€». `servico_preparar_pedido` (online, MB/MB WAY) não recusa encomendas em STN.
- **Evidência:** `B:7909`; `app/prestador/pagamentos-servidor.js:12,48`; `M/20261209100000` (`servico_preparar_pedido`).
- **Solução:** gatilho `moeda := encomendas.moeda`; recusar pagamento online se `moeda <> 'EUR'` (Decisão: STP fora do online?); formatação por moeda. **Teste:** encomenda STN com pagamento e reembolso. Origem: RN-04, RN-23, BE-13.

### AUD-009 · Pagamentos · FI · P1 · M
- **Descrição:** reembolsos `pendente` criados pelo servidor (excesso de pagamento online ou descida de preço) não têm ecrã nem função para serem concluídos.
- **Evidência:** criados em `M/20261209100000` e `M/20261209600000:226-236`; nenhum `from("pagamentos").update` em `app/`.
- **Dependências:** AUD-002, AUD-005. **Solução:** RPC `concluir_reembolso` + botão. **Teste:** excesso → concluir → estorno. Origem: RN-10.

### AUD-010 · Encomendas / Pagamentos · EC · P1 · S · Decisão
- **Descrição:** o portão de 100 % antes de Expedição só se aplica se `preco_total > 0`; `preco_total` tem default 0 e `alterar_preco_encomenda` aceita 0 → encomenda a 0 passa sem pagamento e sem comissão. `criar_encomenda_prestador` sem preço dá erro técnico (NOT NULL).
- **Evidência:** `M/20261209000000_pagamento_estado.sql:95`, `B:1231`; `M/20261209600000:141`.
- **Decisão pedida:** preço 0 é permitido? A dispensa dos 100 % é do administrador da **empresa** (como no código) ou da **plataforma** (texto da decisão)? Origem: RN-07.

### AUD-011 · Comissões · EC · P1 · S
- **Descrição:** a política `comissoes_admin` dá ALL em `regras_comissao` a qualquer membro ativo da equipa da plataforma, incluindo papéis `operador` e `apoio`. Decisão aprovada: só admins alteram a comissão.
- **Evidência:** `B:11085` (verificado à mão); `e_admin_plataforma()` não verifica o papel (`B:944`). `private.e_admin_plataforma_admin()` já existe (`M/20261209900000:27`).
- **Solução:** usar `e_admin_plataforma_admin()` na política. **Teste:** operador/apoio a ativar uma regra → recusado. Origem: RN-08, BE-05.

### AUD-012 · Encomendas · SF · P1 · S/M
- **Descrição:** a política `enc_empresa_criar` permite INSERT direto de encomendas pela API (preço e `preco_detalhe` livres), contornando `criar_encomenda_prestador` (comissão congelada, código idempotente). A app só usa a RPC.
- **Evidência:** `B:11245`, grant de INSERT `B:12165`; `app/prestador/encomendas-servidor.js:40`.
- **Solução:** retirar o INSERT direto ou validar por gatilho. **Teste:** INSERT direto com `preco_detalhe={}` → recusado. Origem: RN-17.

### AUD-013 · Pagamentos (prestações) · NI · P1 · L · Decisão parcial
- **Descrição:** o modelo único de prestações (2/3/4/6, sem extensão) e as condições de pagamento por prestador versionadas na encomenda não existem. O servidor aceita qualquer valor entre `prestacao_minima` (máx(10 €, 25 %)) e a falta; 5 e 7+ prestações não são recusadas por regra. `pagamento_estado` devolve `versao null`, `calendario []`; a interface já está preparada (`app/comum/pagamento-etapas.js`).
- **Evidência:** `B:1804-1808`; `M/20261209000000:10-11, 40-50`.
- **Decisão pendente:** calendário (datas e percentagens) de cada prestação. Origem: RN-05.

### AUD-014 · Faturação / Comissões · NI · P1 · L · Decisão
- **Descrição:** a fatura mensal da comissão ao prestador não é gerada (nenhuma função escreve `comissao_lancamentos.fatura_id` nem `faturas_plataforma` com `origem='comissao'`); o resumo mostra «por emitir» indefinidamente. Não há integração InvoiceXpress nem Moloni (0 ocorrências no repositório).
- **Evidência:** `M/20261209200000:282`; `app/administracao/extras-servidor.js:41-47` (fatura inserida à mão).
- **Decisão pendente:** conta e credenciais InvoiceXpress; IVA da comissão; regras de STP (FIN-002). Origem: RN-09.

### AUD-015 · Encomendas · FI · P1 · M · Decisão
- **Descrição:** cancelar uma encomenda não tem consequência financeira nem operacional (sem reembolso pendente, sem estorno, trabalhos de terreno ativos, financeiro não avisado).
- **Evidência:** `avancar_encomenda` (`B:3177-3227`) sem ramo para `cancelada`.
- **Decisão pendente:** política de cancelamento por estado (reembolso total/parcial, taxa). Origem: RN-11.

### AUD-016 · Encomendas de terreno · SF · P1 · S · Decisão
- **Descrição:** o portão «1.º pagamento antes de Armazenamento» conta linhas `pendente`; um registo sem dinheiro recebido desbloqueia a etapa.
- **Evidência:** `M/20261209000000:30, 85`; `B:11444`.
- **Decisão pendente:** numerário de terreno declarado mas não confirmado conta como 1.º pagamento? Origem: RN-06.

### AUD-017 · QA / Frontend · NI · P1 · L
- **Descrição:** zero testes unitários e zero testes E2E do frontend (222 ficheiros JS) no CI. `package.json` sem script de teste.
- **Evidência:** `.github/workflows/*.yml`; `find -name "*.test.*"` só devolve `servidor/supabase/functions/_testes`. Origem: QA-01.
- **Solução:** Playwright no CI em modo demonstração + base descartável; fumo por perfil.

### AUD-018 · QA / Runner SQL · SF · P1 · S
- **Descrição:** `ferramentas/supabase/correr-testes-sql.py` aceita como OK um ficheiro sem nenhuma asserção e um `ERROR:` depois de uma verificação válida.
- **Evidência:** condição `erro_sem_relatorio = erros and bons==0`; ramo OK sem mínimo de `bons`. **Solução:** exigir `bons ≥ 1` e falhar com qualquer `ERROR:` inesperado. Origem: QA-03.

### AUD-019 · QA / Edge Functions · FI · P1 · L
- **Descrição:** 13 das 18 Edge Functions sem testes, incluindo `recuperar-acesso`, `entrar-funcionario` e `criar-prestador` (críticas para segurança), e `_shared/cofre.ts`. Origem: QA-08.

### AUD-020 · QA / RLS e permissões · FI · P1 · L
- **Descrição:** não há matriz sistemática de testes RLS (tabela × papel × operação) nem perfil × RPC; isolamento entre prestadores só verificado por análise estática (especialista 02: sem fuga de leitura encontrada). Armazém e terreno são os perfis menos testados.
- **Evidência:** `servidor/supabase/testes/01_instalacao.sql:44-55` só verifica existência de RLS/políticas. Origem: QA-10, QA-11.

### AUD-021 · Encomendas ELO_DEMO · FI · P1 · M
- **Descrição:** as encomendas DEMO só estão excluídas de `automacao_plataforma`. Continuam a gerar emails (`estado_encomenda`, `pagamento_recebido`, `simulacao_aceite`), `alerta_pagamento_pendente` e lançamentos de comissão se pagas a 100 % com regra ativa. Há encomendas ELO_DEMO na produção e a comissão de 8 % está ativa.
- **Evidência:** `M/20261216000000:14, 30, 37`; gatilho `enfileirar_emails`; `B:287`; `comissao_lancar`. Mitigação: o script 9 cria-as «sem comissão» (comissão congelada nula) — não verificado na produção.
- **Solução:** `private.e_demo(encomenda)` usada em todos esses pontos. Origem: RN-15.

### AUD-022 · Cópia de segurança · NV · P1 · S
- **Descrição:** a cópia diária (`copia-seguranca.yml`) depende de segredos do GitHub (`SUPABASE_DB_URL`, `COPIA_SENHA`, `SUPABASE_SERVICE_ROLE_KEY`). O CI do commit f24e90d mostra o job `copia` com sucesso, mas não foi verificado se houve uma restauração de teste. Sem restauração testada, a recuperação de dados não está demonstrada.
- **Evidência:** `.github/workflows/copia-seguranca.yml`; `documentacao/COPIAS_DE_SEGURANCA.md`. **Solução:** ensaio de restauração numa base descartável, registado. Origem: agente central.

---

## P2 — Médio

| ID | Módulo | Tipo | Descrição | Evidência | Solução | Teste | Cx | Origem |
|---|---|---|---|---|---|---|---|---|
| AUD-023 | Encomendas | EC | Estados finais alteráveis: preço/comissão em `entregue`; navio, receção e `carga_conferida` depois da Expedição; edição de origem/destino/cliente em qualquer estado; pedido de pagamento em encomenda cancelada | `M/20261209600000:147`, `M/20261209700000:99,208`, `B:3914`, `B:4017`, `B:11249`, `B:12170-12242`, `M/20261209100000` | Gatilho BEFORE UPDATE que bloqueia colunas operacionais em `entregue`/`cancelada`; validar estado nas RPC | Mutações em entregue/cancelada recusadas | M | RN-12 |
| AUD-024 | Encomendas de terreno | SF | `assinatura_documento_id` e `pin_validacao_hash` graváveis por UPDATE direto (admin_empresa, operador, operador_terreno); o portão só verifica que não são nulos | `B:12222-12226` | Gravar só por RPC com validação do PIN/documento | UPDATE direto recusado | M | RN-18 |
| AUD-025 | Encomendas / Comissões | EC | O cliente lê a linha inteira da encomenda pela API: comissão, líquido do prestador, regra, `pin_validacao_hash`; no histórico vê notas internas. O operador de terreno também vê a comissão | `enc_cliente_ver` `B:11241` (verificado), `B:12165`, `enc_historico_ver` `B:11259` | Vista/RPC para o cliente; GRANT por colunas | `encomendas?select=preco_detalhe` como cliente sem comissão | M | BE-04 |
| AUD-026 | Administração | EC | Papéis da plataforma (admin/operador/apoio) sem distinção: «apoio» tem leitura global e escrita em clientes, planos, faturas, tarifas, conformidade, site | `e_admin_plataforma` `B:944`, `clientes_admin_upd` `B:11059` | `e_admin_plataforma_papel(array)` nas políticas de escrita | Sessão «apoio» a escrever → recusado | M | BE-05 |
| AUD-027 | Autenticação | EC | `validar_empresa` executável por anónimos; 5 falhas bloqueiam a **empresa** 15 min e cada falha renova a janela → bloqueio contínuo por terceiros. **Contradição:** a auditoria de 25/11 aceitou este risco (A-10) | `B:13522`, `B:2619`, `B:6179-6192` | Retirar a anon; limite também por origem | Anónimo 6× errado não bloqueia o titular | S | BE-06 |
| AUD-028 | RPC/Edge públicas | SF | Limites por IP usam o 1.º valor de `x-forwarded-for` (falsificável se o gateway não o reescrever); com o limite contornado, o código de rastreio de 6 dígitos é enumerável | `rastrear_encomenda` `B:5119-5138`, `recuperar-acesso`, `validar-documento`, `seguimento` | `cf-connecting-ip`/último salto; limite global; sufixo aleatório | 100 pedidos com XFF diferentes → limite global | S | BE-07 |
| AUD-029 | Pagamentos online | MR (parte EC) | Chaves ifthenpay em texto (sem Vault); chave anti-phishing aceite no URL (fica em logs); comparação não constante; resposta 403 vs 400 revela `order_id` | `B:7517`, `servico_exportar_dados` `B:6128`, `servico_confirmar_pedido` `B:5666+` | Vault/cifra; comparação constante; resposta uniforme | Chave errada e orderId inexistente → mesma resposta | M | BE-08 |
| AUD-030 | CI / Cópias | EC (higiene) | `copia-seguranca.yml` usa ações por etiqueta e `setup-cli version: latest` com segredos de produção no `env` do job (os outros workflows fixam por SHA) | `.github/workflows/copia-seguranca.yml` | Fixar SHA e versão; segredos só nos passos | Revisão do workflow | S | BE-09 |
| AUD-031 | Migrações / Cron | FI | Duas árvores de migrações (`supabase/migrations` 14; `servidor/supabase/migrations` 104 legadas, incluindo `00217` que ativaria 8 % se aplicada); cron `elolog-seguimento`, `elolog-webhooks`, `elolog-terreno` só na árvore legada → uma base reconstruída perde-os; aplicação manual pelo SQL Editor pode gerar deriva | `M/20261209800000` (CRLF), `B:277-279`, `servidor/supabase/migrations/00182, 00183, 00217` | Uma só fonte; migração com todos os cron; arquivar a pasta legada; comparar `cron.job` da produção | `05_producao.sql` contra a produção (leitura) | M | BE-10, RN-20, FE-15 |
| AUD-032 | Webhooks | SF | SSRF cego: o destino de cada prestador é validado por expressão regular do nome, não pelo IP resolvido | `servidor/supabase/functions/webhooks/index.ts` (`destinoValido`) | Resolver DNS e validar IP | Domínio público que resolve para 169.254.x → recusado | M | BE-11 |
| AUD-033 | Postgres | MR | `alter default privileges … grant select, insert, update, delete … to authenticated`: tabelas novas nascem com DML total; a proteção depende de nunca esquecer RLS | `B:14003-14006` | Retirar; conceder explicitamente; teste CI «tabela sem RLS» | Tabela nova sem grant | S | BE-12 |
| AUD-034 | Armazéns | SF | `encomenda_rececao_armazem` aceita armazém nulo e não valida que pertence à empresa (lacuna de 10/12 continua no servidor) | `app/comum/ficha-operacao-acoes.js:58-65`, `encomenda_falta` | Exigir armazém da empresa quando há armazéns ativos | Receção sem armazém recusada | S | RN-16 |
| AUD-035 | Comissões | MR · Decisão | Se a regra for desativada entre aceitação e pagamento total, a comissão não é lançada nem sinalizada | `M/20261209600000:90` | Decidir: cobrar pela regra aceite ou sinalizar | — | S | RN-13 |
| AUD-036 | Comissões | SF · Decisão | `regras_comissao.apresentacao` aceita `'separada'` (soma ao preço), contra a decisão «incluída»; resultados divergentes entre caminhos se usada | `B:556-559` | CHECK só `'incluida'` | — | S | RN-14 |
| AUD-037 | Frontend global | EC (desenho) | Dois monkey-patches a `Storage.prototype` (`getItem`, `setItem`) com efeito oculto em toda a app | `app/comum/so-servidor-leituras.js:10`, `app/administracao/extras-servidor.js:50` | Função própria `lerLocal()` | Unidade com/sem sessão | M | FE-04 |
| AUD-038 | Frontend / arquitetura | MR | Sobreposição por reatribuição: 56 funções globais reatribuídas; `startApp` embrulhado 14×, `showProviderPage` 11×; embrulhos saltam em silêncio se o alvo faltar. Hoje a cadeia está consistente (0 alvos em falta) | `ferramentas/app/pacote-lista.txt` (ordem crítica) | Registo central que falha visivelmente + teste CI | Teste de ordem de embrulhos | L | FE-05 |
| AUD-039 | Segurança do navegador | EC (configuração) | CSP só em `<meta>` com `'unsafe-inline'`; `frame-ancestors` impossível em meta; supabase-js, jsQR, pdf.js, MapLibre de CDN sem SRI; `app/comum/supabase.js` não existe apesar do LEIA-ME | `app/area-cliente.html:4`, `app/comum/servidor-adaptador.js:5`, `servidor-config.js` (`usarCdn:true`) | CSP em `_headers`; alojar supabase-js; `integrity`; Permissions-Policy/HSTS | Sem violações CSP na consola | M | FE-06 |
| AUD-040 | Modo demonstração | SF | `?demo=1` ativa o modo demonstração no domínio real; `dados-demo.js` (palavras-passe e PIN de contas demo em claro) vai no pacote de produção. Não acede ao servidor | `app/comum/servidor-adaptador.js:6-7`, `partilhado/scripts/dados-demo.js:5-32` | Só em localhost/pré-visualizações; tirar do pacote | `?demo=1` em produção ignorado | S | FE-07 |
| AUD-041 | Frontend (vários) | EC (padrão) | Outras 51 ocorrências de `esc()` dentro de `onclick="f('…')"`, sobretudo com ids gerados pelo sistema (risco baixo) | `prestador/manifestos.js` (11), `propostas.js` (7), `financeiro.js` (6), `encomendas.js` (6), `servidor.js` (5) | Mesma correção de AUD-001 | Varredura estática no CI | M | FE-02 |
| AUD-042 | Geografia | NI · Decisão | Sem tabela CAOP 2025 nem INE STP; origens/destinos em texto livre; afeta `rota_bate` (casa por substring), tarifas e comissão por rota | `app/comum/locais-sugestoes.js:6` | Importação CAOP/INE (GEO-001/002) | — | L | RN-24 |
| AUD-043 | QA / UI | FI | Scripts Playwright da auditoria anterior não reprodutíveis (11 de 16 com caminho fixo `/home/claude/…`), fora do CI; sem teste automático de responsividade | `ferramentas/auditoria-integral/acoes.py:5`, `perfis.py` | Parametrizar; job E2E com 375/768/1280 | Job `e2e-auditoria` | M | QA-02, QA-14 |
| AUD-044 | QA / SQL | MR | Testes 35–40 só imprimem relatório; a validação depende de textos fixos (`ESPERADO`); 37 e 38 contam 1 verificação, 39 conta 4 de 22 passos | `ferramentas/supabase/correr-testes-sql.py` | Converter para `RELATORIO ok=N falhas=0` | Mesmos testes com contagem | M | QA-04 |
| AUD-045 | QA / Edge HTTP | FI | `03_funcoes_http.sh` fora do CI, cobre 3 de 18 funções, nunca executado (diz o cabeçalho) | `servidor/supabase/testes/03_funcoes_http.sh` | `supabase functions serve` no CI | Fumo HTTP | M | QA-09 |
| AUD-046 | QA / módulos | FI | Sem testes para: limite do rastreio; tickets; manifestos (só 01/14); WhatsApp; conformidade só 1 ficheiro | `servidor/supabase/testes/` | Testes por módulo | — | M | QA-12, QA-13 |
| AUD-047 | QA / CI | MR | `ferramentas/auditoria.cjs` (sintaxe, ficheiros em falta, limite de linhas; 0 problemas hoje) e uma verificação dos nomes de RPC não correm no CI | `.github/workflows/verificar.yml` | Acrescentar job | — | S | QA-16, QA-18 |
| AUD-048 | Documentação de testes | EC (documental) | LEIA-ME cita testes inexistentes (`19_pesquisa_maritima.sql (17/17)`, `20_viagens_elolog`); não há teste de viagens marítimas | `LEIA-ME.md:821`, `servidor/supabase/LEIA-ME.md` | Atualizar; recriar teste | — | S/M | QA-07 |
| AUD-049 | Administração / painel | SF | Partes do painel da administração mostram números fixos (demonstração misturada com dados reais) | `app/administracao/painel.js:70`, `painel-vivo.js:20` | Ligar ou marcar como exemplo | Comparar com `painel_administracao` | M | RN (módulo Administração) |
| AUD-050 | CI | MR | Ações a correr em Node 20 forçado para 24 (aviso de descontinuação) | anotação do check `testes-sql` em f24e90d | Atualizar SHAs das ações | — | S | agente central |

---

## P3 — Baixo

| ID | Módulo | Tipo | Descrição | Evidência | Cx | Origem |
|---|---|---|---|---|---|---|
| AUD-051 | Frontend | MR | Dados demo mortos («João Silva», «Empresa ABC») em blocos `if(false)` e estado local por omissão; filtro `o.servidor===true` resolve-os numa sessão real | `app/comum/estado.js:13-24`, `app/cliente/so-meus.js` | S | FE-08, RN-22 |
| AUD-052 | Frontend / site | MR | Código morto: `toggleClientOrdersMenu`, `applyProviderDirectTariff`, `saveShipmentFromSimulation`; simulador público com preços inventados (só registar — site público não se toca, ADR-015) | `prestador/encomendas.js`, `prestador/simulacao-direta.js:15,173`, `site/scripts/simulador.js:121-123` | S | FE-09, RN-26 |
| AUD-053 | Frontend | MR | 49 definições locais de `esc`; 16 não escapam `'`; algumas apagam o número 0 | `prestador/calendario-maritimo.js:1`, `comum/registo.js:115` | M | FE-10 |
| AUD-054 | Manutenção | MR · Decisão | Ficheiros compactados com linhas até 5322 caracteres; corpo da app em `document.write` (194 KB) | `app/comum/pagina-1.js` | L | FE-11 |
| AUD-055 | PWA | MR | `SHELL` do service worker pré-carrega 167 scripts já dentro de `pacote.js` (~2 MB duplicados) e não inclui `pacote.js` | `app/service-worker.js:1` | S | FE-12 |
| AUD-056 | CSS | MR | 356 `@media` com 15+ pontos de quebra, 1324 `!important`, 18 `outline:none` (61 `:focus-visible`) | `app/**/*.css` | L | FE-13 |
| AUD-057 | i18n | FI | Tradução PT→EN por dicionário no DOM; 112 `alert`, 250 formatações `pt-PT` fixas; PDFs, emails e erros do servidor fora | `partilhado/scripts/idioma*.js` | L | FE-14 |
| AUD-058 | Documentação | MR | `app/LEIA-ME.md` desatualizado (pagina-1..8, base-1..10, tema.css); `CNAME` herdado; 3 stubs HTML duplicados; `manifest id:"./operador-terreno"` | `app/LEIA-ME.md`, `app/manifest.webmanifest` | S | FE-15 |
| AUD-059 | Frontend | MR | `window.open` para sites externos sem `noopener` | `prestador/equipa-terreno-1.js:177`, `comum/mapa-vivo.js:24-25` | S | FE-16 |
| AUD-060 | Fluxo | MR · **Decidido 16/12 21:42: mantém-se como passo interno da Recolha** | Estado `agendamento` («Recolha por atribuir») não está no fluxo oficial; sem salto Aprovação→Recolha | `supabase/seed.sql`, `comum/ficha-operacao-dados.js:11` | S | RN-19 |
| AUD-061 | Notificações | MR | `avancar_encomenda` grava o código técnico; ecrã e email traduzem (depende das versões publicadas) | `B:3217`, `comum/notificacoes-servidor.js:35-37`, `_shared/emails.ts:21-42` | S | RN-21 |
| AUD-062 | Subscrições | FI · Decisão | Confirmação de pagamento de subscrição só manual, recibo fixo em EUR, sem renovação automática | `B:3606-3650` | M | RN-25 |
| AUD-063 | Dados | MR | Moeda sem CHECK de formato; `faturas.empresa_id` ON DELETE CASCADE; 23 colunas `*_id` sem FK (4 são erro de modelação: `faturas.cliente_id`, `documentos_emitidos.cliente_id`, `pedidos_pagamento.cliente_id`, `avaliacoes_prestador.cliente_id`) | `B:10409`, `B:10304` | M | BE-13 |
| AUD-064 | Edge Functions | MR | CORS `*`; sal do limite de `entrar-funcionario` derivado da chave de serviço; bloqueio de funcionário alheio possível (8/15 min) | `_shared/http.ts`, `entrar-funcionario/index.ts` | S | BE-14 |
| AUD-065 | Cópias | MR | `copia-dados` exporta tudo numa resposta com um só token (cifrado; custo forçável) | `servico_exportar_dados` | S | BE-15 |
| AUD-066 | QA | MR | Contagens de verificações frágeis; teste arquivado `21_funis`; lacunas 04/19/20/21; 01/02/33/34 sem `rollback` explícito (resíduos não verificados) | log CI; `servidor/supabase/testes/arquivo/` | S | QA-05, QA-06, QA-17 |
| AUD-067 | Regras de código | EC (menor) | Regra das 200 linhas: violada por `servidor/supabase/migrations/00147_ocorrencias.sql` (237) e `_testes/fn.test.mts` (244); gerados/instaladores não estão isentos no texto da regra; verificação fora do CI | `/tmp` (wc -l) | S | QA-15 |
| AUD-068 | Frontend | NV | Escape campo a campo nos PDFs/manifestos gerados por `document.write` (`manifestos.js`, `auditoria.js`, `declaracoes-pdf.js`) não auditado | — | M | FE (não verificado) |
