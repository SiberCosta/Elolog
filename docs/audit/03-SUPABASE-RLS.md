# 03 · Supabase e Row Level Security

Auditoria técnica integral de 17/12/2026 (só leitura). Produção `wcggcpdiswbzrdpwgdpb`; repositório `supabase/migrations` (linha de base + 38 migrações).

## 1. Estado medido na produção

| Indicador | Valor | Comentário |
|---|---|---|
| Migrações aplicadas | 39 (`20261205000000` … `20261217600000`) | **iguais ao repositório** |
| Tabelas em `public` | 93, todas com RLS ativa | 0 tabelas sem RLS |
| Políticas em `public` | 194 | 30 tabelas sem política = acesso só por funções |
| Grants de `anon` em tabelas de `public` | 0 | anónimo não lê tabelas (confirmado também pelo teste 76, C6) |
| Funções `anon` | `rastrear_encomenda`, `site_conteudo`, `validar_empresa` | a 3.ª é AUD-027 |
| Funções `SECURITY DEFINER` para `authenticated` | 143 | verificar papel por dentro é obrigatório |
| Tabelas com DELETE concedido a `authenticated` | 40 | só têm efeito onde há política DELETE/ALL (31 políticas) — AUD-033, AUD-070 |
| Esquema `private` | `USAGE` para `authenticated` | funções `private.*` sem EXECUTE para utilizadores (verificado nas migrações recentes) |
| Esquema `copia_limpeza_20261216` | sem `USAGE` para `authenticated` | não exposto; AUD-076 |
| Buckets | `documentos` privado (20 MB, 8 tipos MIME); `site-publico` público (1 MB, imagens) | 0 objetos |
| Funções com CR | 68 | AUD-077 |

## 2. Modelo de isolamento

- **Empresa (prestador):** `private.minha_empresa()` devolve a empresa só com funcionário ativo, empresa aprovada, sessão de empresa válida, aal2 para `admin_empresa` e sem acesso temporário. Todas as políticas de empresa usam esta função.
- **Cliente:** `cliente_id = auth.uid()` (encomendas, pagamentos, pedidos de pagamento, faturas, tickets, simulações); documentos por visibilidade `cliente` e verificados.
- **Plataforma:** leitura global `admin_plataforma_le`; escrita por `e_admin_plataforma_papel(…)`; MFA obrigatório.
- **Operador de terreno:** só vê as encomendas que criou ou que lhe foram atribuídas.
- **Exceções intencionais:** `viagens_maritimas` publicadas (calendário público); `encomendas_diretas` abertas a prestadores (pedidos do cliente para cotação); `tarifas_*` gerais (sem `empresa_id`) visíveis a quem tem empresa.

## 3. Teste de isolamento criado (`servidor/supabase/testes/76_matriz_isolamento.sql`)

Corre no CI (`testes-sql`, 2.ª fase, dados sintéticos), dentro de uma transação desfeita. Percorre o **catálogo**, por isso cobre também tabelas criadas no futuro.

| Verificação | O que prova | Resultado (CI 17/12) |
|---|---|---|
| C0a–c | controlos positivos: as sessões de teste funcionam (admin B vê os 5 funcionários de B; financeiro A vê o seu pagamento; cliente 1 vê a sua encomenda) | OK |
| C1 | 5 papéis da empresa B × cada tabela com linhas `empresa_id = A` → 0 linhas | OK, 0 fugas (≥ 4 tabelas exigidas) |
| C2 | 5 papéis de B × cada tabela com linhas da encomenda de A (`encomenda_id`), incluindo tabelas sem `empresa_id` (histórico, entregas, recibos…) → 0 linhas | OK, 0 fugas |
| C3 | admin, operador e financeiro de B: `UPDATE` e `DELETE` de linhas da empresa A em cada tabela → 0 linhas alteradas ou recusa | OK, 0 fugas |
| C4 | cliente 2 × cada tabela com `cliente_id = cliente 1` → 0 linhas | OK |
| C5 | cliente 2 × cada tabela com a encomenda do cliente 1 → 0 linhas | OK |
| C6 | anónimo × todas as tabelas e vistas de `public` → 0 linhas | OK (≥ 50 relações) |
| C7–C12 | RPCs com o id de outra conta: `cancelar_encomenda`, `registar_pagamento`, `avancar_encomenda`, `encomenda_ficha` (B e cliente 2), `escolher_plano_prestacoes` → recusadas ou vazias | OK |
| C13 | os dados da empresa A ficaram intactos depois das tentativas | OK |

Limites do teste: os dados sintéticos têm linhas da empresa A só nas tabelas centrais (encomendas, pagamentos, funcionários, tarifas, subscrições, avisos, histórico, auditoria); tabelas sem linhas de A não são testadas nessa execução (o teste conta-as e exige um mínimo). Não testa Storage nem Edge Functions.

## 4. Problemas de RLS e privilégios

| ID | Gr. | Problema | Recomendação |
|---|---|---|---|
| AUD-025 | P2 | `enc_cliente_ver` devolve a linha inteira: o cliente lê pela API `preco_detalhe` (comissão, líquido do prestador, regra), `pin_validacao_hash`, `criado_por`; `enc_historico_ver` mostra notas internas | vista ou RPC para o cliente; GRANT por colunas; histórico com campo «visível ao cliente» |
| AUD-024 | P2 | GRANT UPDATE em `pin_validacao_hash` e `assinatura_documento_id` (portão do terreno só testa «não nulo») | gravar só por RPC que valida o PIN/documento |
| AUD-070 | P1 | políticas FOR ALL permitem DELETE de provas operacionais sem auditoria | ver inventário |
| AUD-033 | P2 | `alter default privileges … grant select, insert, update, delete … to authenticated` (`B:14003`) | retirar; conceder explicitamente; teste CI «tabela nova sem RLS» |
| AUD-027 | P2 | `validar_empresa` com EXECUTE para `anon` | retirar a `anon` (a entrada do funcionário já é autenticada) |
| AUD-020 | P1 parcial | matriz perfil × RPC (143 funções) | gerar a partir do catálogo, como o teste 76 |

## 5. Funções e gatilhos críticos (verificados)

`private.pagamento_estado` (estado e faltas), `registar_pagamento`/`registar_reembolso` (idempotência, `FOR UPDATE`, ≤ em falta), `pagamento_pago_imutavel`, `coerencia_empresa`, `pagamento_reembolso_limite`, `encomenda_cancelar_so_funcao`, `private.cancelar_nucleo`, `comissao_lancar`, `regra_comissao_nao_apagar`, `auditoria_imutavel`, `limitar_escritas`, `nome_seguro`, `encomenda_preco_zero`. Todos com teste SQL no CI (testes 44–75).

## 6. Recomendações Supabase

1. Plano Pro (AUD-074): proteção de senhas divulgadas, sem pausa, cópias e PITR, ramo de testes.
2. Retirar `validar_empresa` de `anon`; `search_path` fixo em `private.viatura_info`.
3. Apagar (com autorização) `copia_limpeza_20261216` após o prazo de retenção.
4. Rever no painel: confirmação de email, expiração do OTP ≤ 1 h, CAPTCHA, SMTP próprio, limites de Auth (AUD-079).
5. Executar o Security Advisor no CI semanalmente e falhar com avisos novos.
