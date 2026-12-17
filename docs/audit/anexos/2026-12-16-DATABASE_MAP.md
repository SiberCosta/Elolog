# DATABASE_MAP — ELOLog (a partir de `supabase/migrations/`, main @ f24e90d)

Fonte: análise estática das migrações (linha de base 20261205000000 + 13 migrações). **A produção não foi lida**: contagens reais e deriva por confirmar (ver AUDIT_REPORT §15).

## 1. Números

| Objeto | Quantidade |
|---|---|
| Tabelas | 90 (88 `public` + 2 `private`), **RLS ligada em 90/90** |
| Políticas | 166 (159 `public`, 7 `storage.objects`) |
| Funções | 182 `public` (todas SECURITY DEFINER) + 135 `private` (100 SECURITY DEFINER); todas com `search_path` fixo |
| `servico_*` | 58 nomes únicos, só `service_role` |
| Funções executáveis por anónimos | 3: `rastrear_encomenda`, `site_conteudo`, `validar_empresa` |
| Gatilhos / índices / FKs / enums | 114 / 162 / 167 / 15 |
| Buckets | `documentos` (privado, 20 MB, lista de tipos), `site-publico` (público, 1 MB, imagens; escrita só admin) |
| Cron (migrações atuais) | `elolog-emails` 5 min, `elolog-pagamentos` 10 min, `elolog-limpar-net` diário, `elolog-conformidade` 07:10 |
| Cron só na árvore legada | `elolog-seguimento`, `elolog-webhooks`, `elolog-terreno` (AUD-031) |
| Edge Functions | 18 |

## 2. Áreas e tabelas principais

| Área | Tabelas | Relações-chave |
|---|---|---|
| Identidade e acesso | `empresas`, `funcionarios`, `administradores_plataforma`, `clientes`, `sessoes_empresa`, `sessoes_reserva`, `acessos_temporarios`, `empresa_segredos`, `tentativas_gate`, `codigos_email`, `codigos_reserva`, `dispositivos_confiaveis` | `funcionarios → auth.users, empresas`; `clientes.id = auth.users.id` (cascade) |
| Comercial | `simulacoes`, `propostas`, `tarifas`, `tarifas_gerais`, `tarifa_suplementos`, `tarifas_veiculos` (veículos do prestador), `tarifas_viaturas` (viaturas transportadas), `tarifas_historico`, `precos_autorizacoes`, `planos`, `subscricoes` | `simulacoes(cliente_id, empresa_destinatario_id) → propostas(simulacao_id, empresa_id) → encomendas` |
| Operações | `encomendas`, `encomenda_transicoes`, `encomenda_historico`, `trabalhos_terreno`, `trabalhos_seguimento`, `comprovativos_terreno`(+fotos), `entregas`, `recibos_armazem`, `armazens`, `manifestos`, `manifesto_encomendas`, `ocorrencias`, `declaracoes_carga`, `encomendas_diretas`(+anexos, histórico), `viagens_maritimas`, `viagens_elolog`, `navios_*`, `veiculos` | `encomendas(cliente_id, empresa_id, simulacao_id, proposta_id)`; filhos com cascade a partir de `encomendas` |
| Financeiro | `pagamentos`, `pedidos_pagamento`, `empresa_pagamentos_config`, `regras_financeiras`, `regras_comissao`, `regras_comissao_eventos`, `comissao_lancamentos`, `faturas`, `faturas_plataforma` | `pagamentos(encomenda_id, empresa_id, cliente_id)` numeric(14,2), FK sem cascade; `comissao_lancamentos` só acrescentar, FK RESTRICT, 1 débito por encomenda |
| Documentos | `documentos` (↔ `storage.objects`, gatilho `documento_validar`), `documentos_emitidos`, `documentos_eventos`, `documentos_numeracao` | `documentos(empresa_id, encomenda_id, cliente_id)` |
| Comunicação | `notificacoes`, `tickets`, `ticket_mensagens`, `chat_*`, `caixas_email`(+acesso, Vault), `emails_fila`, `email_atribuicoes`, `whatsapp_conversas`, `eventos_saida`, `integracoes_webhook` | — |
| Plataforma | `auditoria` (mascara segredos), `site_definicoes`, `site_publicacoes`, `regras_conformidade`, `categorias_conformidade`, `conformidade_avisos`, `here_uso`, `contadores`, `private.plataforma_config` | — |

## 3. Matriz de acesso por perfil (tabelas centrais)

R = ler · W = escrever · RPC = só por função · T = só o próprio inquilino · U = só o próprio utilizador.

| Perfil | encomendas | pagamentos | clientes | documentos | comissões |
|---|---|---|---|---|---|
| anónimo | RPC `rastrear_encomenda` | — | — | via Edge `validar-documento` | — |
| cliente | R U (linha inteira — AUD-025); aceitar por RPC | R U; pagar por Edge | R/INSERT a própria linha | R U | — |
| admin_empresa | R/W T (INSERT direto — AUD-012) | R/INSERT/UPDATE T (AUD-005) | R ligados | R/INSERT T | R regras próprias |
| operador | R/W T | R T | R ligados | R/INSERT T | — |
| operador_terreno | R atribuídas/criadas; UPDATE de colunas | INSERT numerário | — | R/INSERT T | — |
| armazem | R T; transições de armazém | — | R ligados | R/INSERT T | — |
| financeiro | R T | R/INSERT/UPDATE T | R ligados | R/INSERT T | R regras próprias |
| plataforma (admin/operador/apoio) | R todos | R todos | R/UPDATE | R todos | ALL em regras (AUD-011); livro só por RPC |

Isolamento entre prestadores na leitura: **sem fuga encontrada** (46 tabelas com `empresa_id` filtradas por `minha_empresa()` ou funções de visibilidade). Escrita com referências cruzadas possível em `pagamentos`, `documentos`, `trabalhos_terreno` (AUD-007).

## 4. Cascatas e riscos de dados

- `empresas`/`encomendas` → `pagamentos`, `documentos`, `propostas`: NO ACTION (financeiro protegido).
- Cascade a partir de `empresas`: `faturas` (fiscal — AUD-063), `funcionarios`, `tarifas`, `notificacoes`, `pedidos_pagamento`, `regras_comissao`.
- Cascade a partir de `encomendas`: histórico, receções, entregas, ocorrências, declarações, pedidos de pagamento.
- Sem política DELETE para `authenticated` nas tabelas centrais; só `service_role` apaga.
- Tabelas de cópia a manter ≥ 30 dias: `supabase_migrations.schema_migrations_copia_20261205`, `copia_limpeza_20261216` (não verificadas).
- Privilégios por omissão dão DML a `authenticated` em tabelas futuras (AUD-033).
- Valores monetários em `numeric` (sem float). Moeda `char(3)` sem CHECK; pagamentos sem coerência de moeda (AUD-008).
