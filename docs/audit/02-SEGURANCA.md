# 02 · Segurança

Auditoria técnica integral de 17/12/2026 (só leitura). Referências: OWASP ASVS 5.0, OWASP API Security Top 10 (2023), documentação de segurança Supabase (Production Checklist, Database Linter, Password security). IDs em `08-INVENTARIO-BUGS.md`.

## 1. Resultado por área

| Área | Estado | Evidência principal | Abertos |
|---|---|---|---|
| Autenticação e sessões | **Bom, com lacunas de configuração** | MFA obrigatório para admins da plataforma (prod `exigir_mfa_admin=true`, 3 fatores verificados); admin da empresa exige aal2 (`sessao_reforcada`); sessão da empresa com validade (`sessoes_empresa`) | AUD-027, AUD-074 (senhas divulgadas), AUD-079 (NV), AUD-064 |
| Autorização e RBAC | **Bom** | 5 papéis de empresa + 3 da plataforma; escrita de dinheiro só por funções que verificam papel; 13 RPCs de admin por papel | AUD-033 (privilégios por omissão) |
| Row Level Security | **Bom** | 93/93 tabelas de `public` com RLS (prod); 194 políticas; teste 76 sem fugas | ver `03-SUPABASE-RLS.md` |
| Isolamento cliente/prestador | **Bom para leitura; exposição de campos ao cliente** | testes 57 e 76 verdes | AUD-025 |
| Proteção de APIs | **Razoável** | 143 funções `SECURITY DEFINER` para `authenticated` (verificam papel por dentro, amostra verificada); 3 para `anon` | AUD-027, AUD-028, AUD-032, AUD-069 |
| Proteção de documentos | **Bom no Storage; fraco nas provas operacionais** | bucket `documentos` privado, 20 MB, tipos MIME fechados; leitura só de documentos visíveis e verificados | AUD-070, AUD-072, AUD-080 |
| Exposição de credenciais | **Bom** | só a chave `anon` no navegador (JWT `role=anon`, verificado); `.assetsignore` exclui `supabase/`, `servidor/supabase`, `documentacao`, `ferramentas`; segredos de CI só em jobs fixados por SHA | AUD-029 (chaves ifthenpay em texto, 0 configuradas), AUD-040 (senhas demo no pacote) |
| Validação de entradas | **Bom** | CHECK e gatilho `nome_seguro`; limites de texto nas RPC; `jsArg` + regra 9 no CI contra XSS em `on…=` | AUD-039 (`unsafe-inline`), AUD-004 (parcial) |
| Duplicações e abuso | **Bom** | chaves de idempotência nos pagamentos; `limitar_escritas` em 16 tabelas (20–150 escritas / 10 min por utilizador); limite no rastreio | AUD-028 (limite por IP falsificável) |
| Logs e auditoria | **Parcial** | tabela `auditoria` imutável (gatilho `auditoria_imutavel`, 1 022 linhas), só leitura para admin da empresa e plataforma | AUD-070, AUD-071 |

## 2. Achados novos de segurança (detalhe no inventário)

- **AUD-069 (P1)** — `navios-ais` e `navios-mst` ativas na produção com `verify_jwt=false` e sem código no GitHub: superfície pública não revista.
- **AUD-070 (P1)** — DELETE pela API de entregas, recibos de armazém, declarações de carga, manifestos e trabalhos de terreno, sem registo.
- **AUD-071 (P2)** — alterações a origem/destino/destinatário depois da Expedição sem rasto.
- **AUD-074 (P1, decisão)** — sem proteção contra senhas divulgadas (só no plano Pro).
- **AUD-079 (NV)** — configuração de Auth (CAPTCHA, limites, SMTP, expiração do OTP) não verificável por SQL.

## 3. Supabase Security Advisor (produção, 17/12/2026 10:30 UTC)

| Aviso | N | Leitura |
|---|---|---|
| `rls_enabled_no_policy` | 57 | 25 no esquema `copia_limpeza_20261216` (AUD-076), 2 em `private`, 30 em `public` = tabelas só para funções (negar tudo por omissão; intencional) |
| `function_search_path_mutable` | 1 | `private.viatura_info` (AUD-078) |
| `anon_security_definer_function_executable` | 3 | `rastrear_encomenda` (público por desenho, com limite), `site_conteudo` (público por desenho), `validar_empresa` (AUD-027) |
| `authenticated_security_definer_function_executable` | 143 | superfície; cada função verifica papel/empresa por dentro. Coberta por amostragem e pelo teste 76 (6 RPCs). Matriz completa por fazer (AUD-020) |
| `auth_leaked_password_protection` | 1 | AUD-074 |

## 4. OWASP API Security Top 10 (2023)

| Risco | Situação | IDs |
|---|---|---|
| API1 BOLA (autorização ao nível do objeto) | RLS por empresa/cliente; RPCs com `minha_empresa()`; teste 76 tenta 6 RPCs com o id de outra empresa → recusadas | AUD-020 (cobertura) |
| API2 Autenticação | MFA admin; aal2 admin empresa; limite e bloqueio em `entrar-funcionario` | AUD-027, AUD-028, AUD-074 |
| API3 Autorização ao nível da propriedade | cliente lê colunas internas (comissão, líquido, hash do PIN); UPDATE de colunas sensíveis | AUD-025, AUD-024 |
| API4 Consumo de recursos | `limitar_escritas`; limites de Storage; pg_net limpo diariamente | AUD-028 |
| API5 Autorização ao nível da função | funções de admin por papel (PR 106) | — |
| API6 Fluxos de negócio sensíveis | pagamentos idempotentes; cancelar só por função | AUD-023 (entregue) |
| API7 SSRF | webhooks validam o nome do destino, não o IP | AUD-032 |
| API8 Má configuração | CSP com `unsafe-inline`; CORS `*`; `?demo=1` em produção | AUD-039, AUD-064, AUD-040 |
| API9 Inventário | 2 Edge Functions e 4 tarefas cron fora do repositório | AUD-069, AUD-031 |
| API10 Consumo inseguro de APIs | ifthenpay: chave anti-phishing no URL, comparação não constante | AUD-029 |

## 5. ASVS 5.0 — capítulos com lacunas

- **V6 Autenticação**: proteção contra senhas divulgadas (AUD-074); bloqueio de empresa por terceiros (AUD-027).
- **V8 Autorização**: autorização por propriedade (AUD-025, AUD-024).
- **V3 Segurança do frontend web**: CSP sem `unsafe-inline` e SRI nos CDN (AUD-039); `noopener` (AUD-059).
- **V16 Registo e tratamento de erros**: eliminação sem rasto (AUD-070), colunas não auditadas (AUD-071), monitorização (AUD-073).
- **V13 Configuração**: inventário de funções em produção (AUD-069), privilégios por omissão (AUD-033).

## 6. Testes de segurança executados nesta auditoria

| Teste | Onde | Resultado |
|---|---|---|
| `76_matriz_isolamento.sql` (novo): 5 papéis × todas as tabelas com `empresa_id`/`encomenda_id`; UPDATE/DELETE cruzados; cliente × cliente; anónimo × todas as tabelas; 6 RPCs | CI `testes-sql`, commit `14bb894` | **OK, 16/16** |
| 75 testes SQL existentes (inclui 56–59 segurança, 57 isolamento financeiro) | mesmo CI | OK |
| `auditoria.cjs` (XSS em `on…=`, nomes de RPC, CSP) | local e CI | 0 problemas em 230 ficheiros |
| Advisor e consultas de catálogo | produção, só leitura | ver §3 |

Exploração em navegador contra a produção **não foi feita** (regra de só leitura e «não modificar dados reais»).
