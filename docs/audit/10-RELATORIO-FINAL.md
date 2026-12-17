# 10 · Relatório final

**Auditoria técnica integral da ELOLog — 17/12/2026 — só leitura.**
Versão: `main` @ `405897c` (PR 127). Produção: Supabase `wcggcpdiswbzrdpwgdpb` (consultas `SELECT` ao catálogo e contagens; nenhum dado pessoal lido, nada escrito).

## 1. Veredicto

**A ELOLog está apta para demonstração e operação assistida, mas ainda não para operação comercial aberta.** Não afirmamos que esteja 100 % segura: as conclusões valem para o que foi verificado (§5) e há áreas não auditadas (§6).

- **0 problemas P0 abertos.** Os dois P0 de 16/12 (XSS armazenado e reembolsos) estão corrigidos, testados no CI e verificados na produção.
- **25 de 82** problemas corrigidos, decididos ou mitigados; **11 parciais**; **46 abertos** (5 P1, 23 P2, 18 P3).
- **Isolamento entre contas: sem fugas** no novo teste 76 (todas as tabelas de `public`, 5 papéis, clientes, anónimo, 6 RPCs) e no teste 57.
- **A produção não tem operação real**: 1 empresa, 9 encomendas, todas de demonstração; 0 chaves de pagamento online; 0 documentos no Storage.

## 2. O que mudou desde 16/12

Entre os PRs 102 e 127 e os scripts de produção 11–31 foram fechados: XSS (AUD-001/003/041), reembolsos (002, 009), pagamentos só por funções com idempotência e imutabilidade (005), MFA obrigatório para administradores (006), coerência entre empresas (007), moedas (008), preço 0 € (010), papéis da plataforma (011, 026), INSERT direto de encomendas (012), prestações por prestador (013, parcial), fatura manual da comissão (014, parcial), cancelamento com consequências (015), numerário de terreno (016), DEMO fora de emails e comissões (021), ensaio de reposição (022), receção em armazém (034), comissão congelada (035, 036), CI com auditoria estática e E2E de fumo (017 parcial, 018, 047).

## 3. Problemas abertos mais importantes

| ID | Gr. | Área | Problema |
|---|---|---|---|
| AUD-069 | P1 | Infraestrutura | 2 Edge Functions na produção sem código no GitHub |
| AUD-070 | P1 | Operações / logs | provas de entrega, recibos, manifestos e trabalhos de terreno apagáveis sem rasto |
| AUD-081 | P1 | Tarifação | W/M e contentor cobrados como m³ (preço e comissão errados) |
| AUD-074 | P1 | Infraestrutura | plano Free: pausa por inatividade, sem PITR, sem proteção de senhas divulgadas |
| AUD-019 | P1 | QA | 13 de 18 Edge Functions sem testes |
| AUD-023/071 | P2 | Operações | encomenda entregue ainda alterável; mudanças de destino sem rasto |
| AUD-024 | P2 | Terreno | PIN/assinatura do levantamento graváveis sem validação |
| AUD-025 | P2 | Privacidade | cliente lê comissão e líquido do prestador pela API |
| AUD-082 | P2 | Financeiro | sem reconciliação de pagamentos dentro da plataforma |
| AUD-031 | P2 | Migrações | 4 tarefas cron só na produção |

Lista completa e detalhe (módulo, ficheiro, descrição, causa, impacto, gravidade, solução, teste, dependências): `08-INVENTARIO-BUGS.md` e, para os de 16/12, `anexos/2026-12-16-BUG_REGISTER.md`.

## 4. Prioridades e sequência

Ver `09-PLANO-CORRECOES.md`: **Fase A** (bloqueante antes de clientes reais: plano Pro e Auth, funções e cron no repositório, provas operacionais, tarifas W/M, estados finais, PIN, privacidade do cliente, ensaio real ponta a ponta) → **B** segurança → **C** testes → **D** operação financeira → **E** infraestrutura e manutenção. Seis decisões do Siber (E1–E6) desbloqueiam a fase A.

## 5. Evidências

| Evidência | Resultado |
|---|---|
| CI do PR 128, commit `14bb894` | pacote ✔, auditoria ✔ (0 problemas em 230 ficheiros), e2e ✔ (4 perfis × 3 larguras), testes-funcoes ✔ (163 verificações), testes-sql ✔ (75 ficheiros + **76 novo**, 16/16) |
| Produção — migrações | 39 aplicadas = 39 no repositório |
| Produção — Security Advisor (10:30 UTC) | 57 RLS sem política (25 no esquema de cópia, 30 intencionais), 1 `search_path`, 3 funções anónimas, 143 `SECURITY DEFINER`, senhas divulgadas desligadas |
| Produção — integridade financeira | 0 pagamentos com moeda ou empresa incoerente, 0 encomendas sobrepagas, 0 reembolsos pendentes |
| Produção — configuração | `exigir_mfa_admin=true`; 8 tarefas cron; buckets privado/público com limites; 0 grants `anon` em tabelas |
| Documentação Supabase (consultada 17/12) | pausa no Free após 7 dias; sem cópias descarregáveis no Free; proteção de senhas divulgadas só no Pro |

## 6. Módulos não auditados (explicitamente)

- Site público (`index.html`, `site/`) — ADR-015 (não se toca); só registado.
- Código de `navios-ais` e `navios-mst` (não está no repositório).
- Painel da Supabase (Auth, SMTP, CAPTCHA, limites, segredos das Edge Functions) — AUD-079.
- Conta Cloudflare (WAF, HSTS, DNS), conta Brevo (SPF/DKIM/DMARC), conta ifthenpay.
- Exploração em navegador contra a produção e testes de carga (regras desta auditoria).
- Auditoria WCAG por ecrã e escape de todos os PDFs (AUD-068 parcial).
- Conteúdo das 143 funções `SECURITY DEFINER` uma a uma (amostra + teste 76).

## 7. Referências

OWASP ASVS 5.0; OWASP API Security Top 10 (2023); Supabase — Production Checklist, Database Linter, Row Level Security, Password security, Project pausing; boas práticas SaaS multi-inquilino (isolamento por inquilino em todas as camadas, menor privilégio, auditoria imutável, testes de isolamento automáticos).

## 8. Próximo passo

**Aguardar autorização do Siber para iniciar a fase de correções** e as decisões E1–E6.
