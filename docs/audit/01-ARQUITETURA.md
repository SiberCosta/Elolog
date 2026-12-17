# 01 · Arquitetura

Auditoria técnica integral de 17/12/2026 (só leitura) · `main` @ `405897c` · produção `wcggcpdiswbzrdpwgdpb` (eu-central-1, PostgreSQL 17.11). Problemas: `08-INVENTARIO-BUGS.md`.

## 1. Visão geral (verificada)

```
 Navegador (cliente · prestador · armazém · terreno · administração)
   │  app/area-cliente.html?acesso=…  (JS clássico, pacote único app/comum/pacote.js ≈ 2,1 MB)
   │  site público (index.html, site/) — fora de âmbito (ADR-015)
   ▼
 Cloudflare Workers (ficheiros estáticos; _headers com CSP em /app/*)
   │
   ├──► Supabase Auth (email+senha, MFA TOTP/email; sessões aal1/aal2)
   ├──► PostgREST /rest/v1  → tabelas com RLS + 201 funções em public (143 SECURITY DEFINER)
   ├──► Edge Functions (20 em produção, 18 no repositório) → ifthenpay, Brevo, HERE, WhatsApp, AIS
   └──► Storage (bucket privado «documentos» 20 MB; «site-publico» público 1 MB)
 Postgres: pg_cron (8 tarefas), pg_net, auditoria imutável
 GitHub Actions: verificar (pacote, auditoria, e2e, testes-funcoes, testes-sql), cópia diária + ensaio semanal, vigilância
```

| Camada | Facto | Fonte |
|---|---|---|
| Frontend | 230 ficheiros JS, sem framework (ADR-020); funções globais; `pacote.js` gerado e verificado no CI | `ferramentas/app/pacote.mjs`, `auditoria.cjs` |
| Multi-inquilino | inquilino = `empresas` (prestador); clientes globais (`clientes` sem `empresa_id`) | `B`, `private.minha_empresa()` |
| Sessão da empresa | além do JWT, o funcionário valida a empresa (`validar_empresa`) → linha em `sessoes_empresa`; admin da empresa exige aal2 | `B:1496-1503` |
| Papéis da empresa | `admin_empresa`, `operador`, `operador_terreno`, `armazem`, `financeiro` | enum `papel_funcionario` |
| Papéis da plataforma | `admin` (tudo), `operador` (clientes/pedidos/viagens), `apoio` (tickets/avisos); MFA obrigatório | `M/20261216600000`, prod `exigir_mfa_admin=true` |
| Máquina de estados | `encomenda_transicoes` + `avancar_encomenda`; cancelar só por `cancelar_encomenda` | `M/20261216960000` |
| Dinheiro | pagamentos só por funções (`registar_pagamento`, `registar_reembolso`, `concluir_reembolso`, terreno); pago imutável | `M/20261216900000`, `…940000`, `…300000` |
| Comissão | congelada na aceitação em `preco_detalhe`; livro `comissao_lancamentos` (só acrescenta); regra 8 % ativa | `M/20261209200000…`, prod 1 regra ativa |
| Migrações | linha de base 05/12 + 38 migrações; produção = repositório (39 entradas iguais, verificado hoje) | `list_migrations` |

## 2. Dimensão da produção (17/12, contagens)

93 tabelas em `public`, 194 políticas RLS, 201 funções em `public`, 8 tarefas cron, 1 empresa aprovada, 2 clientes, 9 encomendas (todas `ELO_DEMO`), 6 pagamentos, 0 lançamentos de comissão, 0 chaves ifthenpay, 0 ficheiros no Storage, 1 022 linhas de auditoria, base com 41 MB. **A plataforma ainda não tem operação real.**

## 3. Pontos fortes

1. Regras de negócio críticas no servidor (funções `SECURITY DEFINER` com `FOR UPDATE`, chaves de idempotência, gatilhos de imutabilidade), não no navegador.
2. Contrato único de estado de pagamento (`private.pagamento_estado`) usado por portões, ecrãs e comissão.
3. Livro de comissões só de acréscimo com estornos, regra congelada por encomenda, histórico de regras.
4. Processo de mudança disciplinado: PR → CI (75 + 1 testes SQL, 163 verificações TS, E2E de fumo, auditoria estática) → Conselho → script de produção verificado. Produção e repositório alinhados nas migrações.
5. Cópia diária cifrada com ensaio de reposição automático (0 diferenças).

## 4. Falhas de arquitetura

| # | Falha | Impacto | IDs |
|---|---|---|---|
| A1 | **Deriva fora das migrações**: 2 Edge Functions e 4 tarefas cron existem só na produção; 104 migrações legadas continuam no repositório | uma reconstrução a partir do GitHub perde funcionalidades | AUD-069, AUD-031 |
| A2 | **Ambiente único**: sem base de testes navegável; pré-visualizações apontam para a produção | testes manuais com dados reais; risco de erro humano | AUD-075, AUD-074 |
| A3 | **Superfície RPC larga**: 143 funções `SECURITY DEFINER` executáveis por `authenticated`; segurança depende de cada função verificar papel e empresa | um esquecimento numa função nova é uma fuga; mitigado pela revisão do Conselho e pelo teste 76 (só cobre 6 RPCs) | AUD-020 |
| A4 | **Privilégios por omissão totais** para `authenticated` em tabelas novas | proteção depende de nunca esquecer RLS | AUD-033 |
| A5 | **Frontend por reatribuição global** (56 funções reescritas, `Storage.prototype` alterado) | regressões silenciosas; difícil testar por unidade | AUD-037, AUD-038 |
| A6 | **Plano Free** do Supabase | pausa por inatividade, sem PITR, sem proteção de senhas divulgadas | AUD-074 |
| A7 | **Encomenda editável por colunas** (GRANT UPDATE de 19 colunas) em vez de funções por estado | alterações tardias sem rasto | AUD-023, AUD-024, AUD-071 |

## 5. Recomendações de arquitetura (sem implementar)

1. «Repositório = produção» verificado no CI: comparar Edge Functions, `cron.job` e `md5(prosrc)` (só leitura, com o segredo já usado pela cópia).
2. Toda a escrita de negócio por funções (como já acontece com pagamentos e cancelamento); RLS só para leitura.
3. Gerar a matriz perfil × RPC a partir do catálogo (extensão do teste 76).
4. Plano Pro + ramo de testes antes de clientes reais.
5. Manter ADR-020: evoluir o JS clássico por módulos, começando por retirar os monkey-patches.

## 6. Âmbito não auditado

Site público (ADR-015, só registado), conteúdo das Edge Functions `navios-ais` e `navios-mst` (não estão no repositório), configuração do painel da Supabase (Auth, SMTP, CAPTCHA, limites — AUD-079), conta Cloudflare (regras WAF, DNS), conta ifthenpay e Brevo.
