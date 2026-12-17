# 07 · Infraestrutura

Auditoria técnica integral de 17/12/2026 (só leitura).

## 1. Componentes

| Componente | Configuração verificada | Observações |
|---|---|---|
| Alojamento web | Cloudflare Workers, só ficheiros estáticos (`wrangler.jsonc`, `html_handling: none`); pré-visualização por ramo | `.assetsignore` exclui `.github`, `supabase`, `servidor/supabase`, `documentacao`, `ferramentas`, `LEIA-ME.md` (verificado) |
| Cabeçalhos | `_headers`: `nosniff`, `Referrer-Policy`, `X-Frame-Options`; em `/app/*` CSP com `frame-ancestors 'self'`, `Permissions-Policy`, `COOP` | HSTS depende da zona Cloudflare (não verificado) |
| Base de dados | Supabase, plano **Free**, eu-central-1, Postgres 17.11, 41 MB | AUD-074 |
| Edge Functions | 20 em produção (19 com `verify_jwt=false`, validam por dentro); 18 no repositório | AUD-069 |
| Tarefas agendadas | 8 em `cron.job` (emails 5 min, pagamentos 10 min, webhooks 2 min, terreno 5 min, automação 15 min, seguimento hora a hora, conformidade diária, limpeza pg_net diária) | 4 fora das migrações (AUD-031) |
| Email | Brevo (Edge Functions de emails da app) | SMTP dos emails de Auth não verificado (AUD-079) |
| CI | `verificar.yml`: pacote, auditoria, e2e, testes-funcoes, testes-sql (Supabase CLI 3.5.0 local) | 3 ações ainda por etiqueta `@v4` em jobs sem segredos (AUD-050) |
| Cópias | `copia-seguranca.yml`: cópia diária cifrada; ensaio de reposição às segundas (0 diferenças, 146 tabelas, 1 695 linhas) | Storage só ensaio manual trimestral (0 ficheiros hoje) |
| Vigilância | `vigilancia.yml` («hora a hora») | na prática ~6 em 6 h (AUD-073) |

## 2. Variáveis de ambiente e segredos

- Navegador: só `supabaseUrl` e a chave `anon` (`app/comum/servidor-config.js`; JWT com `role=anon`, verificado). Nenhuma chave `service_role` no repositório (procura por padrões `service_role`, `sb_secret`, JWT: só o comentário de aviso).
- Edge Functions: segredos lidos por `Deno.env.get` (Brevo, ifthenpay por empresa na base, HERE, WhatsApp, cofre). Não auditados no painel.
- GitHub: `SUPABASE_DB_URL`, `COPIA_SENHA`, `SUPABASE_SERVICE_ROLE_KEY` só no workflow de cópias (ações fixadas por SHA, CLI 3.5.0 — AUD-030 corrigido).
- Chaves ifthenpay em `empresa_pagamentos_config` em texto (AUD-029); 0 configuradas.

## 3. Dependências

| Dependência | Versão | Origem | Nota |
|---|---|---|---|
| supabase-js | 2.45.4 | copiado para `app/comum/supabase.js` (MIT) | atualizações manuais; sem verificação automática de vulnerabilidades |
| jsQR | 1.4.0 | `app/comum/jsQR.js` (Apache-2.0) | idem |
| pdf.js, MapLibre | — | `cdnjs.cloudflare.com` | sem SRI (AUD-039) |
| esbuild, acorn | ^0.25, ^8.12 | `devDependencies` (só ferramentas) | sem `package-lock.json` no repositório |
| Playwright | 1.63.0 | instalado no job e2e | fixo |
| Deno std / libs das Edge Functions | — | imports por URL | não auditado versão a versão |

Recomendação: Dependabot (ou equivalente) para as ações e um registo das bibliotecas copiadas com versão e data.

## 4. Builds

- Não há compilação: o pacote `pacote.js` é gerado por `ferramentas/app/pacote.mjs` e o CI falha se não corresponder às fontes; `precarregar.py` idem. Publicação no Cloudflare a cada push (produção em `main`).
- Cache por hash (`pacote.js?h=…`, PR 64) e `no-cache` no service worker e manifesto.

## 5. Backups e recuperação

| Item | Estado |
|---|---|
| Cópia lógica diária da base (cifrada, GitHub) | OK (última execução agendada 17/12 08:35 com sucesso) |
| Ensaio de reposição | automático semanal, 0 diferenças (AUD-022 corrigido) |
| Ficheiros do Storage | ensaio manual trimestral; 0 ficheiros hoje |
| Cópias da Supabase / PITR | **não disponíveis no plano Free** (documentação oficial) — AUD-074 |
| Plano de resposta a incidentes | `documentacao/PLANO_RESPOSTA_INCIDENTES.md` existe (não ensaiado) |
| RTO/RPO definidos | não encontrados; RPO efetivo ≈ 24 h (cópia diária) |

## 6. Desempenho e disponibilidade

- Base pequena (41 MB); Performance Advisor não analisado em detalhe (sem carga real). Sem testes de carga.
- Frontend: 2,1 MB de JS num pacote, guardado 1 h + revalidação; service worker duplica ~2 MB (AUD-055).
- Disponibilidade: plano Free pausa o projeto após 7 dias de pouca atividade e não tem SLA nem suporte (AUD-074). Monitorização só pelo GitHub Actions (AUD-073).

## 7. Problemas desta área

AUD-031, AUD-050, AUD-069, AUD-073, AUD-074, AUD-075, AUD-076, AUD-077, AUD-078, AUD-079 — ver `08-INVENTARIO-BUGS.md`.

## 8. Não verificado

Configuração da zona Cloudflare (WAF, HSTS, DNSSEC, regras de cache), painel de Auth da Supabase, conta Brevo (SPF/DKIM/DMARC do domínio), conta ifthenpay, segredos das Edge Functions.
