# 08 · Inventário de problemas

Auditoria técnica integral, 17/12/2026, só de leitura. Versão auditada: `main` @ `405897c` (PR 127) e produção Supabase `wcggcpdiswbzrdpwgdpb` (só consultas `SELECT` ao catálogo e contagens, sem dados pessoais).

Este inventário **continua** a lista central da auditoria de 16/12/2026 (`AUD-001…068`, cópia integral com todos os campos em `anexos/2026-12-16-BUG_REGISTER.md`). Os identificadores antigos mantêm-se; cada um tem agora um **estado verificado hoje**. Os problemas novos começam em `AUD-069`.

## Legenda

- **Gravidade:** P0 crítica (segurança ou perda financeira/dados) · P1 falha funcional importante · P2 desempenho/consistência · P3 experiência/manutenção.
- **Estado:** `Corrigido` (código + teste no CI + produção, verificado) · `Parcial` · `Aberto` · `Decidido` (decisão do Siber sem código a fazer) · `Mitigado` · `NV` (não verificável nesta auditoria).
- **Evidência:** `B` = `supabase/migrations/20261205000000_linha_de_base.sql`; `M/` = `supabase/migrations/`; `T/` = `servidor/supabase/testes/`; «prod» = consulta feita hoje à produção.

## Resumo

| | P0 | P1 | P2 | P3 | Total |
|---|---|---|---|---|---|
| Registados (68 de 16/12 + 14 novos de 17/12) | 2 | 24 | 35 | 21 | 82 |
| Corrigidos, decididos ou mitigados | 2 | 14 | 8 | 1 | 25 |
| Parciais | 0 | 5 | 6 | 2 | 13 |
| **Abertos** (inclui 1 NV) | **0** | **5** | **21** | **18** | **44** |

**Não há nenhum P0 aberto.** Os P1 abertos são AUD-019 (testes das Edge Functions), AUD-069 (funções em produção sem código no repositório), AUD-070 (provas operacionais apagáveis sem rasto) AUD-074 (limites do plano Free do Supabase, decisão de custo do Siber) e AUD-081 (tarifas W/M e contentor calculadas como volume). Os P1 parciais são AUD-004, 013, 014, 017 e 020. Ver `09-PLANO-CORRECOES.md`.

## Problemas novos (17/12/2026)

### AUD-069 · Infraestrutura / Edge Functions · P1 · Corrigido (fase A2; produção 17/12)
- **Ficheiro/localização:** produção, Edge Functions `navios-ais` (v29) e `navios-mst` (v9); não existem em `servidor/supabase/functions/`.
- **Descrição:** duas funções ativas na produção, com `verify_jwt=false`, não têm código no GitHub. O repositório tem 18 funções; a produção tem 20.
- **Causa provável:** publicadas à mão antes da linha de base de 05/12 (seguimento de navios, AIS/MarineTraffic).
- **Impacto:** código público na Internet que ninguém pode rever, testar nem repor a partir do repositório; contraria «GitHub como fonte central». Pode conter chaves ou chamadas externas sem limite.
- **Solução:** descarregar o código (`supabase functions download`), rever, guardar no repositório e testar; ou desligar se já não forem usadas (com autorização).
- **Teste:** comparar a lista `list_edge_functions` com as pastas do repositório num job do CI (só leitura).
- **Dependências:** AUD-031 (deriva entre produção e repositório).
- **Correção (17/12, fase A2):** código das duas funções copiado da produção sem alterações para `servidor/supabase/functions/navios-ais` e `navios-mst`; teste `_testes/navios.test.mts` (24 verificações das funções puras). Falta a verificação automática da lista de funções no CI (fase C).

### AUD-070 · Operações / Logs · P1 · Corrigido (fase A3; produção 17/12)
- **Ficheiro/localização:** políticas `entregas_gerir`, `recibos_gerir`, `decl_gerir`, `manif_gerir`, `manif_enc_gerir`, `terreno_gerir` (FOR ALL), prod e `B`.
- **Descrição:** administrador da empresa, operador, operador de terreno ou armazém podem **apagar** pela API provas de entrega, recibos de armazém, declarações de carga, manifestos e trabalhos de terreno. Estas tabelas não têm gatilho de auditoria em DELETE (prod: `delete_triggers = null`).
- **Causa provável:** políticas `FOR ALL` herdadas do modo local; a auditoria só foi ligada a encomendas, pagamentos e regras.
- **Impacto:** num litígio (carga perdida, levantamento contestado) a prova pode desaparecer sem rasto; contraria ASVS V7 (registo de eventos de segurança).
- **Solução:** separar `FOR ALL` em SELECT/INSERT/UPDATE; DELETE só por função com motivo, ou anulação lógica; gatilho `auditar_alteracao` em DELETE.
- **Teste:** como operador, `delete from entregas …` → recusado; a anulação por função fica em `auditoria`.
- **Correção (17/12, fase A3):** migração `20261217800000_provas_sem_apagar` (políticas INSERT/UPDATE em vez de FOR ALL; só se retira encomenda de manifesto em rascunho; gatilho `auditar_prova` com antes/depois), teste 78 (14), script 33. Decisão E3 tomada pela opção recomendada (sem apagar pela API).

### AUD-071 · Encomendas / Logs · P2 · Corrigido (fase A5; produção 17/12)
- **Ficheiro/localização:** `B:9695` (gatilho `auditar_estado`), `B:12170-12242` (GRANT UPDATE por coluna).
- **Descrição:** origem, destino, nome/NIF/telefone do cliente, destinatário, valor declarado e observações podem ser alterados por UPDATE direto em qualquer estado, e o gatilho de auditoria só regista estado, preço, suspensão, empresa e cliente.
- **Impacto:** mudar o destino depois da Expedição não deixa rasto. **Dependências:** AUD-023.
- **Solução:** bloquear estas colunas a partir de Expedição e alargar a lista do gatilho. **Teste:** UPDATE de `destino` em `em_transito` → recusado; em `aprovacao` → linha em `auditoria`.
- **Correção (17/12, fase A5):** migração `20261217910000_encomendas_estados_finais` (gatilho `encomenda_proteger`, `auditar_estado` alargado), teste 80 (15), script 35.

### AUD-072 · Documentos · P2 · Corrigido (fase D; produção 17/12)
- **Ficheiro/localização:** `app/prestador/manifestos.js:59-61` (`cargoDeclarationQr`, `cargoDeclarationRows`).
- **Descrição:** a declaração de carga impressa mostra um «QR» desenhado com um gerador pseudoaleatório e o título «Validar na Elolog», que não codifica nada nem valida nada. O valor declarado é sempre formatado em EUR, mesmo em encomendas em STN.
- **Impacto:** documento enganador para alfândega/terceiros; valor em moeda errada.
- **Solução:** QR real ligado a `validar-documento` (como os documentos emitidos) ou retirar o desenho; formatar pela moeda da encomenda. **Teste:** ler o QR com um leitor → abre a validação; encomenda STN → «Db».
- **Correção (17/12, fase D):** `app/prestador/manifestos.js`: o falso QR deu lugar a «Referência do documento: ELO-…-Vn» em texto; valores declarados e totais na moeda da encomenda (`elologMoeda`), também na versão impressa e no texto exportado. Sem migração. Um QR verificável exige página pública de validação (decisão futura).

### AUD-073 · Infraestrutura / Monitorização · P2 · Aberto
- **Ficheiro/localização:** `.github/workflows/vigilancia.yml` (cron `17 * * * *`).
- **Descrição:** a vigilância «de hora a hora» correu hoje às 18:02, 00:14 e 06:08 (UTC): o GitHub atrasa ou salta agendamentos. Não há outra monitorização externa nem alerta de erros da aplicação.
- **Impacto:** uma falha pode ficar horas sem alerta. **Solução:** monitor externo (p. ex. UptimeRobot/Better Stack) e alerta nos registos da Supabase. **Teste:** desligar uma página de teste → alerta em < 10 min.

### AUD-074 · Infraestrutura / Supabase · P1 · Aberto · Decisão
- **Ficheiro/localização:** organização Supabase no plano Free (confirmado pelo Siber a 05/12).
- **Descrição:** no plano Free, segundo a documentação oficial: o projeto é **pausado após 7 dias de pouca atividade**; não há cópias da base para descarregar nem PITR; a **proteção contra palavras-passe divulgadas** (HaveIBeenPwned) só existe no Pro (advisor `auth_leaked_password_protection` ativo hoje); não há branching (ambiente de testes navegável); sem suporte.
- **Impacto:** indisponibilidade não controlada e recuperação dependente só da cópia própria (AUD-022, ensaiada); contas de clientes com senhas divulgadas aceites.
- **Solução:** passar ao Pro antes de clientes reais (decisão de custo do Siber). **Teste:** advisor sem `auth_leaked_password_protection`; projeto não pausável.
- **Referências:** supabase.com/docs/guides/platform/free-project-pausing · /docs/guides/deployment/going-into-prod · /docs/guides/auth/password-security.

### AUD-075 · Infraestrutura / Pré-visualizações · P2 · Aberto
- **Ficheiro/localização:** `wrangler.jsonc` (`previews`), `app/comum/servidor-config.js` (um só URL de Supabase).
- **Descrição:** cada ramo publicado no Cloudflare (`*.workers.dev`) usa a base de produção. Código ainda não revisto corre contra dados reais quando alguém abre a pré-visualização com sessão.
- **Solução:** pré-visualizações em modo de demonstração por omissão, ou base de testes (depende de AUD-074). **Teste:** abrir uma pré-visualização → sem pedidos a `wcggcpdiswbzrdpwgdpb`.

### AUD-076 · Base de dados / Retenção · P3 · Aberto
- **Localização:** prod, esquemas `copia_limpeza_20261216` (25 tabelas, 71 linhas) e `supabase_migrations.schema_migrations_copia_20261205`.
- **Descrição:** cópias de dados (incluindo pessoais) da limpeza de 16/12 e do histórico de migrações, sem prazo de apagamento registado. Não estão expostas à API (sem `USAGE` para `authenticated`, verificado).
- **Impacto:** RGPD (limitação da conservação) e 25 avisos no Security Advisor. **Solução:** definir prazo (p. ex. 30 dias) e apagar com autorização do Siber. **Teste:** advisor sem `copia_limpeza_*`.

### AUD-077 · Base de dados · P3 · Corrigido (fase B; produção 17/12)
- **Localização:** prod, 68 funções em `public`/`private` com CR (`\r`) no corpo.
- **Descrição:** restos de execuções pelo SQL Editor no Windows. Não altera o comportamento, mas faz falhar comparações `md5(prosrc)` com o repositório e esconde deriva real.
- **Solução:** migração de limpeza como `20261216800000` (sem mudança de lógica). **Teste:** `count(*) where prosrc like '%\r%' = 0`.

### AUD-078 · Base de dados · P3 · Corrigido (fase B; produção 17/12)
- **Localização:** prod, `private.viatura_info` (advisor `function_search_path_mutable`).
- **Solução:** `set search_path to 'public'`. **Teste:** advisor sem o aviso.
- **Correção (17/12, fase B, com AUD-077):** migração `20261217920000_higiene_privilegios`, teste 81 (8), script 36.

### AUD-079 · Autenticação · P2 · NV
- **Descrição:** não foi possível verificar nesta auditoria (painel da Supabase, sem acesso de leitura por SQL): CAPTCHA no registo/entrada, limites de Auth, duração das sessões, SMTP próprio para os emails de Auth (o limite do SMTP interno é muito baixo), confirmação de email obrigatória.
- **Solução:** o Siber exporta ou fotografa *Authentication › Rate limits / Providers / SMTP / Attack protection*; registar em `07-INFRAESTRUTURA.md`.

### AUD-080 · Operações / Documentos · P2 · Aberto
- **Descrição:** o Storage da produção tem **0 ficheiros** (prod: `storage.objects` vazio). Nenhum carregamento real de documentos (comprovativos, faturas licenciadas, anexos) foi feito em produção; o caminho completo (upload → verificação `verificar-ficheiro` → leitura pelo cliente) só está testado em SQL, não ponta a ponta.
- **Solução:** ensaio real com uma conta de teste antes de abrir a clientes. **Teste:** documento carregado pelo prestador visível ao cliente só depois de verificado.

### AUD-081 · Tarifação · P1 · Corrigido (fase A4; produção 17/12)
- **Ficheiro/localização:** `private.tarifa_medida` (`B:2260-2266`), usada por `motor_preco_d` e `motor_preco_v`.
- **Descrição:** os métodos `wm` (peso/medida) e `contentor` caem no ramo `else` e são cobrados como **metros cúbicos**. W/M deve cobrar o maior entre toneladas e m³; contentor deve cobrar por contentor (unidade de equipamento). Defeito registado a 04/12 pela equipa de Backend/QA e ainda presente.
- **Causa provável:** função escrita só para unidade/peso/volume/fixo; o enum ganhou métodos sem lógica.
- **Impacto:** preço errado na simulação e no preço aceite (subcobrança de carga pesada em W/M; contentor com preço proporcional ao volume). Como a comissão de 8 % é calculada sobre este preço, também fica errada. Hoje 0 tarifas reais na produção, por isso o risco é latente.
- **Solução:** ramos explícitos `wm` = `greatest(peso/1000, vol)` e `contentor` = número de contentores (campo novo ou `q`), com testes; até lá, recusar gravar tarifas com estes métodos.
- **Teste:** 2 000 kg / 1 m³ em W/M → 2 unidades; 1 contentor de 33 m³ → 1 unidade.
- **Dependências:** ADR-006 (tarifação de viaturas), AUD-042 (rotas).
- **Correção (17/12, fase A4):** migração `20261217900000_tarifa_wm_contentor` (W/M = maior de toneladas ou m³, equivalência configurável `regras.wmKgPorM3`; contentor = unidades; `preco_com_tarifa` passa a usar a mesma medida), teste 79 (16), script 34. Decisão E4 tomada pela opção recomendada. Nota: o formulário de tarifas da app ainda não cria tarifas W/M nem por contentor (só peso, volume, quantidade e fixo); ao editar mostra-as como «Por volume»/«Por quantidade».

### AUD-082 · Financeiro / Reconciliação · P2 · Corrigido (produção 17/12, script 39; ecrã no PR seguinte)
- **Ficheiro/localização:** colunas `pagamentos.reconciliado`, `reconciliado_em`, `reconciliado_por` (`B`); `M/20261216940000` (sem UPDATE para utilizadores).
- **Descrição:** desde 16/12 os pagamentos só mudam por funções, mas não existe função nem ecrã para marcar um pagamento como reconciliado com o extrato (banco/ifthenpay) nem para corrigir uma referência. Não há relatório que compare o recebido pelo prestador com o livro de comissões e as faturas da ELOLog.
- **Impacto:** a reconciliação financeira faz-se fora da plataforma; erros de referência não se corrigem; o financeiro não tem prova de conferência.
- **Solução:** `reconciliar_pagamento(id, referência, data)` (financeiro/admin da empresa, auditado) e relatório mensal por prestador (recebido, reembolsado, comissão devida, faturada, paga).
- **Teste:** reconciliar → colunas preenchidas e linha em `auditoria`; outro papel → recusado.
- **Correção (17/12):** migração `20261217950000_reconciliacao_pagamentos`: `reconciliar_pagamento(pagamento, referência do extrato, data)` (admin da empresa/financeiro, só movimentos pagos, uma vez, auditado; colunas novas `extrato_referencia`, `extrato_data`; CHECK `pagamentos_reconciliado_dados`) e `reconciliacao_mensal(mês, empresa)` (recebido, reembolsado, líquido, reconciliados, comissão devida/faturada/paga). Teste 84 (10), script 39 (aplicado 17/12 13:31). Ecrã Financeiro › Reconciliação (`app/prestador/reconciliacao-servidor.js`) no PR seguinte.

## Problemas de 16/12 — estado a 17/12/2026

| ID | Gr. | Módulo | Resumo | Estado | Evidência do estado |
|---|---|---|---|---|---|
| AUD-001 | P0 | Segurança | XSS armazenado no ecrã de clientes da administração | Corrigido | PR 102/103/104; `jsArg`; regra 9 em `ferramentas/auditoria.cjs` (CI: 0 problemas hoje); gatilho `nome_seguro`; teste 56 |
| AUD-002 | P0 | Pagamentos | Reembolso gravado como `reembolsado` não descia o pago | Corrigido | PR 102; gatilho `pagamento_reembolso_estado`; teste 56; prod 0 linhas afetadas |
| AUD-003 | P1 | Equipa | Nomes de funcionários em `innerHTML` sem escape | Corrigido | PR 102 |
| AUD-004 | P1 | Operações | Texto livre sem escape na ficha/propostas | Parcial | escape aplicado (PR 102); falta E2E em modo servidor com dados maliciosos |
| AUD-005 | P1 | Pagamentos | INSERT/UPDATE diretos, sem idempotência | Corrigido | PR 105/106/108; `registar_pagamento` com chave; sem INSERT/UPDATE para utilizadores; testes 59, 61, 62, 64 |
| AUD-006 | P1 | Autenticação | MFA do admin da plataforma opcional | Corrigido | prod `exigir_mfa_admin=true` (verificado hoje) |
| AUD-007 | P1 | Multi-inquilino | INSERT com encomenda de outra empresa | Corrigido | gatilho `coerencia_empresa`; teste 58; prod 0 incoerências |
| AUD-008 | P1 | Moedas | Pagamentos STN gravados como EUR | Corrigido | PR 105; online só EUR; prod 0 pagamentos com moeda ≠ encomenda |
| AUD-009 | P1 | Pagamentos | Reembolsos pendentes sem conclusão | Corrigido | `concluir_reembolso` (PR 105) |
| AUD-010 | P1 | Encomendas | Preço 0 passava sem pagamento | Corrigido | decisão 16/12 20:11; PR 106; teste 62 |
| AUD-011 | P1 | Comissões | Operador/apoio alteravam regras de comissão | Corrigido | prod política `comissoes_admin` = `e_admin_plataforma_admin()` |
| AUD-012 | P1 | Encomendas | INSERT direto de encomendas | Corrigido | prod: `authenticated` só SELECT/DELETE(sem política)/REFERENCES/TRIGGER |
| AUD-013 | P1 | Prestações | Modelo 2/3/4/6 inexistente | Parcial | PR 116/117, testes 69/70; falta ensaio real no navegador (cliente e financeiro) |
| AUD-014 | P1 | Faturação | Fatura mensal da comissão | Parcial | registo manual, anular, marcar paga (PR 118–123); integração certificada (InvoiceXpress) por decidir (D3) |
| AUD-015 | P1 | Cancelamento | Cancelar sem consequências | Corrigido | PR 112–115, 121; testes 66–68, 73 |
| AUD-016 | P1 | Terreno | Numerário pendente desbloqueava Armazenamento | Corrigido | PR 105; teste 63 |
| AUD-017 | P1 | QA | Sem testes de frontend | Parcial | E2E de fumo (modo demonstração) no CI; sem E2E em sessão real |
| AUD-018 | P1 | QA | Runner SQL aceitava 0 asserções | Corrigido | PR 102 |
| AUD-019 | P1 | QA | 13/18 Edge Functions sem testes | **Aberto** | `_testes/` continua com 4 ficheiros (163 verificações) |
| AUD-020 | P1 | RLS | Sem matriz de isolamento | Parcial | teste 57 + **teste 76 novo (este PR)**; falta perfil × RPC completo |
| AUD-021 | P1 | DEMO | Encomendas DEMO geravam emails e comissão | Corrigido | PR 105; teste 60 |
| AUD-022 | P1 | Cópias | Restauro nunca ensaiado | Corrigido | PR 125; ensaio semanal (0 diferenças, 146 tabelas); Storage manual |
| AUD-023 | P2 | Encomendas | Estados finais alteráveis | Corrigido (A5; produção 17/12): migração 20261217910000 (entregue/cancelada sem mudar preço nem carga; receção só até Armazenamento), teste 80, script 35. Antes: | cancelada protegida (PR 113); **entregue** ainda aceita preço (`20261209600000:147` só recusa cancelada), receção de armazém (sem verificação de estado em `20261216950000`) e edição de origem/destino |
| AUD-024 | P2 | Terreno | PIN/assinatura graváveis por UPDATE direto | Corrigido (A5; produção 17/12): REVOKE UPDATE das 2 colunas; portão aceita o comprovativo de recolha assinado; teste 80, script 35. Antes: | `B:12170+` GRANT UPDATE em `pin_validacao_hash`, `assinatura_documento_id`; o portão (`M/20261216700000:57`) só testa «não nulo» |
| AUD-025 | P2 | Privacidade | Cliente lê comissão, líquido, hash do PIN e notas internas | Corrigido (produção 17/12): migração 20261217930000, script 37 (comissão e PIN fora da API, teste 82); migração 20261217960000, script 40 (histórico do cliente só por `historico_cliente`, sem `motivo_excecao`/`user_id`/documentos, teste 85). Decisão E6 = «não» (Siber 17/12 13:02) | `enc_cliente_ver` linha inteira; `enc_historico_ver` |
| AUD-026 | P2 | Administração | Papéis da plataforma sem distinção | Corrigido | PR 105/106 |
| AUD-027 | P2 | Autenticação | `validar_empresa` executável por anónimos; bloqueio por terceiros | Corrigido (produção 17/12): migração 20261217940000, script 38 (bloqueio por utilizador; `validar_empresa` só service_role; funcionário só testa a sua empresa), teste 83 | advisor `anon_security_definer_function_executable` (hoje) |
| AUD-028 | P2 | Limites | Limites por IP com `x-forwarded-for` | **Parcial** (código + testes; falta publicar as 5 funções) | `seguimento`, `validar-documento`, `recuperar-acesso`, `entrar-funcionario`; `B:5126` |
| AUD-029 | P2 | Pagamentos online | Chaves ifthenpay em texto | **Aberto** (latente) | `B:7517`; prod 0 chaves configuradas |
| AUD-030 | P2 | CI | Workflow de cópias sem SHA | Corrigido | PR 125 |
| AUD-031 | P2 | Migrações | Duas árvores; cron fora de `supabase/migrations` | Corrigido (A2; produção 17/12): migração 20261217700000 com as 8 tarefas, script 32 | 104 ficheiros legados; prod 8 tarefas cron, só 4 nas migrações atuais (faltam seguimento, webhooks, terreno, automacao) |
| AUD-032 | P2 | Webhooks | SSRF cego | **Parcial** (DNS + IPs internos + lista opcional, testes; falta publicar `webhooks`) | `webhooks/index.ts:19` valida o nome, não o IP |
| AUD-033 | P2 | Postgres | Privilégios por omissão totais para `authenticated` | Corrigido (B; produção 17/12): migração 20261217920000 (omissões retiradas; DELETE retirado onde não há política), teste 81, script 36. Antes: | `B:14003-14006`; prod: 40 tabelas com DELETE concedido |
| AUD-034 | P2 | Armazéns | Receção sem armazém | Corrigido | PR 111; teste 65 |
| AUD-035 | P2 | Comissões | Regra desligada antes do pagamento total | Decidido + corrigido | decisão 16/12 21:18; PR 111 |
| AUD-036 | P2 | Comissões | `apresentacao 'separada'` | Corrigido | CHECK; formulário (PR 124); ramo morto mantido |
| AUD-037 | P2 | Frontend | Monkey-patch de `Storage.prototype` | **Aberto** | `so-servidor-leituras.js:10`, `administracao/extras-servidor.js:50` |
| AUD-038 | P2 | Frontend | Sobreposição por reatribuição de funções globais | **Aberto** | `ferramentas/app/pacote-lista.txt` |
| AUD-039 | P2 | Navegador | CSP fraca, CDN sem SRI | Parcial | CSP por cabeçalho e supabase-js local (PR 105/106); mantém `'unsafe-inline'` e `cdnjs` sem SRI |
| AUD-040 | P2 | Demonstração | `?demo=1` no domínio real; senhas demo no pacote | **Aberto** | `servidor-adaptador.js:6`; `dados-demo.js` na 3.ª linha de `pacote-lista.txt` e no `SHELL` do service worker |
| AUD-041 | P2 | Frontend | 51 `esc()` em `onclick` | Corrigido | PR 102 |
| AUD-042 | P2 | Geografia | Sem CAOP/INE | **Aberto** (decisão GEO-001/002) | texto livre; `rota_bate` por substring |
| AUD-043 | P2 | QA | Scripts Playwright não reprodutíveis | Parcial | `ferramentas/e2e/fumo.cjs` no CI |
| AUD-044 | P2 | QA | Testes 35–40 só relatório | **Aberto** | `ESPERADO` por texto em `correr-testes-sql.py` |
| AUD-045 | P2 | QA | Teste HTTP das funções fora do CI | **Aberto** | `T/03_funcoes_http.sh` |
| AUD-046 | P2 | QA | Módulos sem testes (rastreio, tickets, WhatsApp) | **Aberto** | — |
| AUD-047 | P2 | CI | `auditoria.cjs` fora do CI | Corrigido | job `auditoria` |
| AUD-048 | P2 | Documentação | LEIA-ME cita testes inexistentes | Aberto (não reverificado) | — |
| AUD-049 | P2 | Administração | Números fixos no painel | Mitigado | os números de exemplo só aparecem em sessão de demonstração (`painel.js`, `sessaoDemo()`) |
| AUD-050 | P2 | CI | Ações antigas | Parcial | `verificar.yml:20,58,59` ainda com `@v4` (sem segredos) |
| AUD-051 | P3 | Frontend | Dados demo mortos | Parcial | PR 97 retirou «João Silva» |
| AUD-052 | P3 | Frontend | Código morto; simulador público inventado | Aberto | site público fora de âmbito (ADR-015) |
| AUD-053 | P3 | Frontend | 49 `esc` locais | Aberto | — |
| AUD-054 | P3 | Manutenção | Ficheiros compactados, `document.write` | Aberto | `pagina-1..5.js` |
| AUD-055 | P3 | PWA | `SHELL` duplica 2 MB e não tem `pacote.js` | Aberto | `app/service-worker.js:1` |
| AUD-056 | P3 | CSS | 1 324 `!important`, 15+ pontos de quebra | Aberto | — |
| AUD-057 | P3 | i18n | `alert` e `pt-PT` fixos | Aberto | 113 `alert(` em `app/` |
| AUD-058 | P3 | Documentação | LEIA-ME/manifest desatualizados | Aberto | — |
| AUD-059 | P3 | Frontend | `window.open` sem `noopener` | Aberto | 5 ocorrências |
| AUD-060 | P3 | Fluxo | Estado `agendamento` | Decidido | 16/12 21:42 |
| AUD-061 | P3 | Notificações | Código técnico do estado | Aberto | — |
| AUD-062 | P3 | Subscrições | Só confirmação manual, recibo EUR | Aberto (decisão) | — |
| AUD-063 | P3 | Dados | FK em falta, moeda sem CHECK | Aberto | — |
| AUD-064 | P3 | Edge Functions | CORS `*` | Aberto | `_shared/http.ts:4` |
| AUD-065 | P3 | Cópias | `copia-dados` num só pedido | Aberto | — |
| AUD-066 | P3 | QA | Contagens frágeis | Aberto | — |
| AUD-067 | P3 | Regras | Ficheiros > 200 linhas | Aberto | — |
| AUD-068 | P3 | Documentos | Escape dos PDFs | Parcial | manifestos e declarações escapam todos os campos de texto (verificado em `manifestos.js:37,59-61`); `centro-doc-pdf.js` e `auditoria.js` escapam títulos; o resto não verificado |

