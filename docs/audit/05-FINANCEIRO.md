# 05 · Financeiro

Auditoria técnica integral de 17/12/2026 (só leitura). Modelo em vigor (decisões do Siber): o cliente paga ao **prestador** (ifthenpay por prestador ou registo manual); a ELOLog cobra ao prestador a **comissão de 8 % incluída no preço** (base = serviço do prestador, sem seguro nem IVA), devida no pagamento total, faturada **à mão** uma vez por mês; 3 % do valor retido num cancelamento; subscrições dos prestadores.

## 1. Estado da produção (17/12)

| Indicador | Valor |
|---|---|
| Regra de comissão ativa | 1 (8 %, `incluida`) |
| Lançamentos de comissão | 0 (só há encomendas `ELO_DEMO`, excluídas) |
| Pagamentos | 6; 0 com moeda diferente da encomenda; 0 com empresa diferente; 0 encomendas pagas acima do preço |
| Reembolsos pendentes | 0 |
| Chaves ifthenpay configuradas | **0** → nenhum pagamento online possível hoje |
| Faturas de comissão | registo manual disponível (PR 118–123) |

## 2. Avaliação por tema

| Tema | Implementação verificada | Testes | Estado | Problemas |
|---|---|---|---|---|
| Pagamentos faseados | prestações 2/3/4/6 com percentagens por prestador, versionadas na encomenda (`condicoes_pagamento`, `encomenda_planos`); cliente escolhe; depois do 1.º pagamento só admin/financeiro com motivo | 41, 69, 70 | Funcional | AUD-013 (falta ensaio real no navegador) |
| Pagamentos duplicados | `registar_pagamento`/`registar_reembolso` com chave de idempotência única por empresa, `FOR UPDATE`, ≤ em falta; sem INSERT/UPDATE diretos | 61, 62 | **Corrigido** | — |
| Imutabilidade | gatilho `pagamento_pago_imutavel`; correção por reembolso | 59 | Corrigido | AUD-082 (sem função de reconciliação) |
| Comissão 8 % | congelada na aceitação; mesma base nos 3 caminhos (`private.comissao_base`); lançada a 100 % pago; estorno proporcional; regra desligada → cobra a congelada | 46–51, 65 | Funcional | AUD-081 (preço base errado em W/M e contentor); AUD-042 (rota por substring escolhe tarifa errada, ex.: «Porto» bate em «Porto Santo») |
| Receitas ELOLog | livro `comissao_lancamentos` (só acrescenta); resumo mensal por moeda (Europe/Lisbon); fatura manual, anular, marcar paga | 71, 72, 75 | Parcial | AUD-014 (sem faturação certificada integrada, D3); AUD-062 (subscrições só manuais, recibo em EUR) |
| Valores dos prestadores | líquido = preço − comissão, congelado; prestador só sobe preço depois do 1.º pagamento | 50, 51 | Funcional | AUD-025 (cliente vê comissão e líquido pela API); AUD-023 (preço ainda alterável em `entregue`) |
| Subscrições | `planos`, `subscricoes`, recibos em `faturas_plataforma` | — | Parcial | AUD-062; recibos de subscrição apagáveis pelo admin da plataforma (política `faturas_admin_apagar`, com auditoria) |
| Reembolsos | `registar_reembolso` ≤ pago líquido; `concluir_reembolso`; reembolso automático no cancelamento e em pagamento tardio | 56, 58, 66, 67, 74 | Corrigido | — |
| Cancelamentos | retenção só admin/financeiro; 3 % do retido; pedido da ELOLog com 48 h | 66, 68, 73 | Corrigido | constante de 3 % no código (mudar exige migração) |
| Moedas | moeda = encomenda; online só EUR; STN por registo manual | 54, 61 | Corrigido | AUD-072 (declaração de carga em EUR) |
| Reconciliação | colunas existem, sem função nem ecrã; sem relatório recebido × comissão × faturado | — | **Aberto** | AUD-082 |
| Documentos comprovativos | comprovativo PDF de recibos (só EUR), documentos emitidos numerados com validação pública | 30 | Funcional | AUD-080 (nenhum documento real carregado); ADR-013 (faturas só por software certificado) |
| Pagamentos online | `pagamentos`, `pagamentos-aviso`, `servico_confirmar_pedido` | 45, TS 163 | Funcional mas **sem chaves** | AUD-029 (chaves em texto, chave anti-phishing no URL, comparação não constante) |

## 3. Riscos financeiros por ordem

1. **AUD-081 (P1)** — preço (e comissão) errado nas tarifas W/M e contentor. Latente: 0 tarifas reais hoje.
2. **AUD-014 (P1 parcial)** — a comissão é faturada à mão: risco de esquecimento e de divergência entre o livro e a fatura. Mitigado por `registar_fatura_comissao` (lança a fatura sobre os lançamentos do mês) e `marcar_fatura_comissao_paga`.
3. **AUD-082 (P2)** — sem reconciliação dentro da plataforma.
4. **AUD-029 (P2)** — antes de configurar a primeira chave ifthenpay: guardar no Vault, comparação em tempo constante e resposta uniforme.
5. **AUD-023 (P2)** — preço alterável numa encomenda já entregue (com motivo e auditoria, mas sem limite de estado).

## 4. Fluxos financeiros testados (CI do commit `14bb894`, todos OK)

| Fluxo | Testes |
|---|---|
| Aceitação congela preço e comissão; 100 % pago lança comissão; reembolso estorna; regra desligada cobra a congelada | 46, 48, 65 |
| Alterar preço antes/depois do 1.º pagamento; alterar comissão (só admin) | 50, 51 |
| Pagamento duplicado com a mesma chave → 1 linha; valor acima da falta → recusado | 61 |
| Prestações 2/3/4/6; 5 → recusado; mudar plano depois do 1.º pagamento | 69, 70 |
| Cancelar com retenção → reembolso pendente e 3 %; pagamento tardio → reembolso | 66, 67, 68, 74 |
| Fatura mensal: registar, anular, marcar paga; só admin; só meses terminados | 71, 72, 75 |
| Isolamento financeiro entre prestadores e clientes | 57, 76 |

Não foi testado: pagamento online real em ambiente de testes ifthenpay (sem chaves), nem conferência com extratos.
