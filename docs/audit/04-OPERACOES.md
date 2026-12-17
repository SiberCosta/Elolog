# 04 · Operações

Auditoria técnica integral de 17/12/2026 (só leitura). Fluxo oficial: Simulação → Cotação → Aprovação → Recolha → Pagamento → Armazenamento → Expedição → Em trânsito → Destino → Disponível → Levantado.

## 1. Máquina de estados (produção, `encomenda_transicoes`)

```
aprovacao ─► agendamento ─► recolha ─► armazenamento ─► expedicao ─► em_transito ─► destino ─► disponivel ─► entregue
    │  └──────────────────────────────────►┘   ▲  (entrega direta no armazém)
    │           ◄── recolha (reagendar) ──┘
    └──► cancelada  (de aprovacao, agendamento, recolha, armazenamento)
```

- «Pagamento» não é estado: é condição (1.º pagamento confirmado antes de Armazenamento nas encomendas de terreno; 100 % antes de Expedição) — `private.pagamento_estado`, `encomenda_falta`.
- `agendamento` = «Recolha por atribuir», passo interno da Recolha (decisão D8, 16/12 21:42).
- «Levantado» = estado `entregue`; exige assinatura ou PIN do cliente nas encomendas de terreno.
- A partir de `expedicao` não há cancelamento: perdas e avarias seguem por ocorrências.

## 2. Avaliação por etapa

| Etapa | Implementação | Testes no CI | Estado | Problemas |
|---|---|---|---|---|
| Simulação | `enviar_simulacao`, motores `motor_preco_d/v`; limite 60 escritas/10 min | 39, 42, 43, 47 | Funcional | AUD-042 (rotas em texto livre, `rota_bate` por substring); AUD-081 (tarifas `wm`/`contentor` cobradas como m³, confirmado hoje em `private.tarifa_medida`) |
| Cotação / proposta | `propostas`, `aceitar_simulacao` (congela preço e comissão) | 39, 48 | Funcional | AUD-025 (cliente vê detalhe da comissão) |
| Aprovação | prestador aceita/rejeita; rejeitar usa `cancelar_encomenda` | 39, 66 | Funcional | — |
| Recolha | `trabalhos_terreno`, reagendar com motivo, numerário de terreno por função | 38, 62–64 | Funcional | AUD-024 (PIN/assinatura por UPDATE direto); AUD-070 (trabalhos apagáveis) |
| Pagamento | `registar_pagamento`, prestações 2/3/4/6, online só EUR | 40, 41, 44, 45, 59, 61, 69, 70 | Funcional; **online sem chaves** (prod 0 chaves ifthenpay) | ver `05-FINANCEIRO.md` |
| Armazenamento | `encomenda_rececao_armazem` exige armazém ativo da empresa | 53, 65 | Funcional | AUD-023: a receção não verifica o estado (aceita encomenda já expedida ou entregue); AUD-070 (recibos apagáveis) |
| Expedição | portão de 100 % pago; manifestos e declarações de carga | 40 | Funcional | AUD-072 (QR falso na declaração; valor sempre em EUR); AUD-070 (manifestos apagáveis) |
| Em trânsito / destino | `avancar_encomenda`; seguimento de navios | 39 | Funcional | AUD-069 (`navios-ais`, `navios-mst` sem código no GitHub); AUD-031 (cron `elolog-seguimento` fora das migrações); AUD-071 (destino alterável sem rasto) |
| Disponível / levantamento | `entregue` com PIN/assinatura; documentos automáticos (`documentos_guia`) | 39 (passo 18), 24 | Funcional | AUD-024; AUD-023 (preço ainda alterável em `entregue`) |
| Cancelamento | `cancelar_encomenda` (motivo, retenção só admin/financeiro, reembolso pendente, terreno cancelado, pedidos expirados, avisos); pedido pela ELOLog com 48 h | 66, 67, 68, 73, 74 | **Corrigido** (AUD-015) | — |
| Ocorrências | `ocorrencias`, `ocorrencia_registos` (limite de escrita) | 14 | Funcional, pouco testado | AUD-046; ligação a reembolso/indemnização não existe (sem decisão de negócio) |
| Rastreio público | `rastrear_encomenda` (anon, limitado, sem dados pessoais) | 39 (passo 22) | Funcional | AUD-028 (limite por IP falsificável) |

## 3. Problemas operacionais prioritários

1. **AUD-023 (P2, parcial)** — estados finais ainda alteráveis: preço em `entregue`, receção de armazém depois da Expedição, edição de origem/destino/destinatário em qualquer estado. Solução: gatilho BEFORE UPDATE por estado e verificação de estado em `encomenda_rececao_armazem` e `alterar_preco_encomenda`.
2. **AUD-070 (P1)** — provas operacionais apagáveis. Num litígio é o ponto mais fraco da operação.
3. **AUD-024 (P2)** — PIN/assinatura do levantamento podem ser «preenchidos» sem validação.
4. **AUD-080 (P2)** — nenhum documento real carregado em produção; o circuito documental não foi ensaiado ponta a ponta.
5. **AUD-031 (P2)** — as tarefas automáticas `elolog-seguimento`, `elolog-webhooks`, `elolog-terreno`, `elolog-automacao` existem só na produção.

## 4. Fluxos completos testados

| Fluxo | Teste | Resultado |
|---|---|---|
| Simulação → proposta → aceitação → recolha → armazenamento → expedição → … → levantamento → avaliação → rastreio | `39_fluxo_completo.sql` (22 passos) | OK no CI (commit `14bb894`) |
| Expedição recusada sem 100 % pago | `40_regras_preco_pagamento.sql` | OK |
| Terreno: numerário pendente não desbloqueia Armazenamento; confirmar/anular | 62, 63, 64 | OK |
| Cancelamento com retenção, comissão de 3 %, pagamento tardio, pedido da ELOLog | 66, 67, 68, 73, 74 | OK |
| Isolamento entre prestadores e clientes ao longo do fluxo | 57, 76 | OK |
| Fluxo no navegador em sessão real | — | **Não executado** (sem ambiente de testes navegável; AUD-075, AUD-017) |

## 5. Não auditado

Integração WhatsApp (`whatsapp-elo`), mapas HERE, seguimento AIS (código ausente), regras de automação (`elolog-automacao`) para além da leitura do código; prazos e SLAs operacionais (não definidos no produto).
