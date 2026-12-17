# 09 · Plano de correções

**Estado: nada iniciado. Aguarda autorização do Siber.** Nenhuma correção foi feita nesta auditoria (o único ficheiro de código acrescentado é o teste 76, só de leitura e desfeito no fim).

Processo por tarefa (o mesmo de 16/12): ramo + PR → CI verde → revisão do Conselho Técnico (≥ 8/10) → OK do Siber → merge → script de produção em `elolog-producao/` corrido pelo Siber (ou por Claude com «Corre») → verificação → `CHANGELOG.md` → atualizar `08-INVENTARIO-BUGS.md`.

Complexidade: S ≤ 1 dia · M 2–4 dias · L ≥ 1 semana.

## 1. Decisões necessárias do Siber

| # | Decisão | Bloqueia |
|---|---|---|
| E1 | Passar a organização Supabase ao plano **Pro** antes de clientes reais (custo mensal) | AUD-074, AUD-075 (base de testes), proteção de senhas |
| E2 | `navios-ais` e `navios-mst`: guardar no repositório ou desligar | AUD-069 |
| E3 | Provas operacionais: proibir apagar (anulação lógica com motivo) ou permitir só ao admin da empresa com auditoria | AUD-070 |
| E4 | Tarifas W/M e contentor: regra de cálculo (1 t = 1 m³? contentores 20'/40'?) | AUD-081 |
| E5 | Prazo de retenção das cópias `copia_limpeza_20261216` e `schema_migrations_copia_20261205` | AUD-076 |
| E6 | O cliente vê o detalhe do preço (comissão/líquido)? Recomendado: não | AUD-025 |
| D3 (pendente) | Integração de faturação certificada (InvoiceXpress) e IVA da comissão | AUD-014 |
| GEO-001/002 (pendente) | Dados geográficos CAOP/INE | AUD-042 |

## 2. Sequência recomendada

### Fase A — Antes de qualquer cliente real (bloqueante)
| Ordem | Tarefa | IDs | Cx | Depende de |
|---|---|---|---|---|
| A1 | Decidir e executar o plano Pro; ligar proteção de senhas divulgadas; rever Auth no painel (CAPTCHA, OTP ≤ 1 h, SMTP próprio, confirmação de email) | AUD-074, AUD-079 | S | E1 |
| A2 | Trazer `navios-ais`/`navios-mst` para o repositório (ou desligar) e criar migração com as 4 tarefas cron em falta | AUD-069, AUD-031 | S/M | E2 |
| A3 | Provas operacionais: DELETE só por função com motivo + auditoria em DELETE | AUD-070 | M | E3 |
| A4 | Tarifas W/M e contentor corretas (ou recusar gravá-las até lá) | AUD-081 | S/M | E4 |
| A5 | Estados finais: bloquear preço, receção e colunas operacionais a partir de Expedição/Entregue; auditar origem/destino/destinatário | AUD-023, AUD-071 | M | — |
| A6 | PIN/assinatura do levantamento só por função que valida | AUD-024 | M | — |
| A7 | Cliente sem acesso a comissão, líquido, hash do PIN e notas internas | AUD-025 | M | E6 |
| A8 | Ensaio real ponta a ponta numa conta de teste: documento carregado, prestações escolhidas pelo cliente e financeiro, pagamento manual, cancelamento | AUD-080, AUD-013 | S | — |

### Fase B — Segurança e superfície (paralelo à fase A)
| Tarefa | IDs | Cx |
|---|---|---|
| `validar_empresa` sem `anon`; limites por `cf-connecting-ip` e limite global | AUD-027, AUD-028 | S |
| Privilégios por omissão retirados + teste «tabela nova sem RLS» | AUD-033 | S |
| Webhooks: validar IP resolvido | AUD-032 | M |
| ifthenpay: chaves no Vault, comparação constante, resposta uniforme (antes da 1.ª chave) | AUD-029 | M |
| `?demo=1` só fora do domínio real; `dados-demo.js` fora do pacote | AUD-040 | S |
| `search_path` em `viatura_info`; CR das 68 funções; CORS restrito | AUD-078, AUD-077, AUD-064 | S |

### Fase C — Testes (contínuo)
| Tarefa | IDs | Cx |
|---|---|---|
| Testes das Edge Functions críticas (`recuperar-acesso`, `entrar-funcionario`, `criar-prestador`, `pagamentos-aviso`, `webhooks`) | AUD-019 | L |
| Matriz perfil × RPC gerada do catálogo (extensão do teste 76) | AUD-020 | M |
| E2E em sessão real contra a base do CI | AUD-017, AUD-004 | L |
| Converter testes 35–40 para `RELATORIO ok=N`; HTTP das funções no CI; tickets, rastreio, WhatsApp | AUD-044, 045, 046 | M |

### Fase D — Operação financeira
| Tarefa | IDs | Cx |
|---|---|---|
| Reconciliação de pagamentos + relatório mensal por prestador | AUD-082 | M |
| Faturação certificada da comissão (após D3) | AUD-014 | L |
| Subscrições: confirmação, moeda, renovação (após decisão) | AUD-062 | M |
| Declaração de carga com QR real e moeda da encomenda | AUD-072 | S |

### Fase E — Infraestrutura e manutenção
Monitor externo (AUD-073); pré-visualizações sem produção (AUD-075, depende de A1); comparação «repositório = produção» no CI; apagar cópias antigas (AUD-076, após E5); ações por SHA (AUD-050); frontend AUD-037 → AUD-038 → AUD-039 (retirar `unsafe-inline`); P3 restantes (AUD-051…068).

## 3. Dependências entre tarefas

```
E1 (Pro) ─► A1 ─► AUD-075 (pré-visualizações com base de testes) ─► E2E em sessão real (C)
E2 ─► A2 ─► comparação repositório = produção (E)
E3 ─► A3        E4 ─► A4        E6 ─► A7
A5 ─► A6 (mesmo gatilho de estado)
AUD-037 ─► AUD-038 ─► AUD-039 (unsafe-inline só sai sem onclick inline)
D3 ─► AUD-014        AUD-029 antes da 1.ª chave ifthenpay
```

## 4. Critério para «pronto para clientes reais»

Todos os itens da fase A concluídos e verificados na produção; fase B sem P1/P2 de autenticação abertos; CI verde com o teste 76 e testes das Edge Functions críticas; um ensaio real ponta a ponta registado; decisão E1 tomada. Até lá o veredicto mantém-se: **apto para demonstração e operação assistida, não para operação comercial aberta.**
