-- Teste 45: pedidos expirados e excesso (P7, INT-24, INT-25), um só pedido pendente (PG-10), rótulo da comissão congelada (COM-09)
-- e recusa de uma de duas propostas (20261209100000_pagamentos_excesso_recusa). Usa os dados sintéticos (EL-TESTE-0001, 120 €).
-- Corre numa transação que termina com raise exception: nada fica gravado. Não chama a ifthenpay.
begin;
do $$
declare en encomendas; r jsonb; f jsonb; o text := ''; ok int := 0; falhas int := 0; msg text; n int; v numeric;
  ord1 text; ord2 text; sim uuid := gen_random_uuid(); p1 uuid := gen_random_uuid(); p2 uuid := gen_random_uuid(); emp2 uuid := gen_random_uuid(); est text;
  cli constant uuid := 'c0000000-0000-4000-8000-000000000001'; op constant uuid := 'e0000000-0000-4000-8000-000000000002';
begin
  select * into en from encomendas where codigo = 'EL-TESTE-0001';
  if en.id is null then raise exception 'RELATORIO sem encomenda de teste'; end if;
  insert into empresa_pagamentos_config (empresa_id, mb_key, mbway_key, chave_antiphishing, ativo, sandbox)
  values (en.empresa_id, 'TESTE-MB', 'TESTE-MBW', 'chave-de-teste-123', true, true)
  on conflict (empresa_id) do update set mb_key = 'TESTE-MB', mbway_key = 'TESTE-MBW', ativo = true, sandbox = true;
  -- 1. PG-10: um pedido Multibanco e depois um MB WAY do total; o Multibanco pendente passa a expirado
  r := servico_preparar_pedido(cli, en.codigo, 'multibanco', '', null); ord1 := r->'pedido'->>'order_id';
  r := servico_preparar_pedido(cli, en.codigo, 'mbway', '912345678', null); ord2 := r->'pedido'->>'order_id';
  select string_agg(metodo || ':' || estado, ',' order by created_at) into msg from pedidos_pagamento where encomenda_id = en.id;
  o := o || E'\n1 pedidos: ' || msg;
  if (select count(*) from pedidos_pagamento where encomenda_id = en.id and estado = 'pendente') = 1
     and (select estado from pedidos_pagamento where order_id = ord1) = 'expirado'
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 2. o MB WAY é pago: 120 de 120, sem reembolso nem aviso de excesso
  msg := servico_confirmar_pedido(ord2, null, 120, 'verificacao');
  r := private.pagamento_estado(en.id);
  o := o || format(E'\n2 MB WAY: %s pago=%s excesso=%s', msg, r->>'pago', r->>'excesso_pendente');
  if msg = 'pago' and (r->>'pago')::numeric = 120 and (r->>'excesso_pendente')::numeric = 0
     and not exists (select 1 from pagamentos where encomenda_id = en.id and tipo = 'reembolso')
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 3. INT-24/25: o Multibanco expirado também é pago na ifthenpay; regista-se (o dinheiro entrou), fica assinalado
  msg := servico_confirmar_pedido(ord1, 'chave-de-teste-123', 120, 'aviso');
  r := private.pagamento_estado(en.id);
  o := o || format(E'\n3 MB expirado: %s pago=%s excesso=%s', msg, r->>'pago', r->>'excesso_pendente');
  if msg = 'pago' and (r->>'pago')::numeric = 240 and (r->>'excesso_pendente')::numeric = 120
     and exists (select 1 from auditoria where acao = 'pagamento_online' and (depois->>'pedido_expirado')::boolean and entidade_id in
                 (select pagamento_id::text from pedidos_pagamento where order_id = ord1))
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 4. o excesso fica como reembolso pendente (não silencioso), uma só vez
  select count(*), coalesce(sum(valor), 0) into n, v from pagamentos where encomenda_id = en.id and tipo = 'reembolso' and estado = 'pendente';
  o := o || format(E'\n4 reembolsos pendentes: %s de %s', n, v);
  if n = 1 and v = 120 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 5. o financeiro e o administrador da empresa são avisados, com menção ao pedido expirado
  select count(*) into n from notificacoes where tipo = 'pagamento_excesso' and empresa_id = en.empresa_id and corpo like '%pedido já expirado%'
    and user_id in ('e0000000-0000-4000-8000-000000000001', 'e0000000-0000-4000-8000-000000000005');
  o := o || E'\n5 avisos: ' || n;
  if n = 2 and exists (select 1 from notificacoes where user_id = cli and corpo like '%vai ser devolvido%') then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 6. o reembolso pendente não conta como pago enquanto não for feito: o excesso continua visível
  if (r->>'reembolsos')::numeric = 0 then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n6 FALHA reembolso pendente contado'; end if;
  -- 7. COM-09: regra ativa de 8 % e encomenda congelada com comissão 0 sem regra → o rótulo não fala da regra ativa
  insert into regras_comissao (nome, escopo, evento, tipo_valor, valor, ativa, motivo_alteracao) values ('Regra de teste 45', 'global', 'aprovacao', 'percentagem', 8, true, 'Teste 45 (desfeito)');
  set local session_replication_role = replica;  -- dados de partida: o preço aceite está protegido contra alterações
  update encomendas set preco_detalhe = coalesce(preco_detalhe, '{}'::jsonb) || jsonb_build_object('comissao', 0, 'comissao_regra', null) where id = en.id;
  set local session_replication_role = origin;
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (op, en.empresa_id, now() + interval '1 hour');
  perform set_config('request.jwt.claims', json_build_object('sub', op, 'role', 'authenticated')::text, true);
  f := encomenda_ficha(en.codigo) -> 'financeiro';
  o := o || format(E'\n7 congelada 0: comissao=%s regra=%s', f->>'comissao', f->>'comissao_regra');
  if f->>'comissao_regra' = 'aceite sem regra de comissão' and (f->>'reembolsos_pendentes')::int = 1 and (f->>'pendentes')::int = 0 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 8. com regra congelada de 5 %, mostra a congelada e não a ativa (8 %)
  set local session_replication_role = replica;
  update encomendas set preco_detalhe = preco_detalhe || jsonb_build_object('comissao', 6, 'comissao_regra',
    jsonb_build_object('nome', 'Congelada', 'tipo_valor', 'percentagem', 'valor', 5)) where id = en.id;
  set local session_replication_role = origin;
  f := encomenda_ficha(en.codigo) -> 'financeiro';
  o := o || format(E'\n8 congelada 5: comissao=%s regra=%s', f->>'comissao', f->>'comissao_regra');
  if f->>'comissao_regra' = '5 %' and (f->>'comissao')::numeric = 6 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 9. recusar uma de duas propostas: a simulação fica «respondida»; recusar a segunda volta a «enviada»
  set local session_replication_role = replica;
  insert into simulacoes (id, cliente_id, origem, destino, estado, empresa_destinatario_id, enviada_em)
    values (sim, cli, 'Lisboa', 'São Tomé', 'respondida', en.empresa_id, now());
  -- segundo prestador fictício (só nesta transação): uma proposta ativa por prestador e simulação
  insert into empresas (id, nome, nif, email, estado) values (emp2, 'Segundo Prestador Teste', '999999998', 'geral@segundo-teste.invalid', 'aprovada');
  insert into propostas (id, simulacao_id, empresa_id, preco, estado) values (p1, sim, en.empresa_id, 500, 'enviada'), (p2, sim, emp2, 450, 'enviada');
  set local session_replication_role = origin;
  perform set_config('request.jwt.claims', json_build_object('sub', cli, 'role', 'authenticated')::text, true);
  perform recusar_proposta(p1, 'caro');
  select estado::text into est from simulacoes where id = sim;
  o := o || E'\n9 uma de duas recusada: ' || est;
  if est = 'respondida' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  perform recusar_proposta(p2, null);
  select estado::text into est from simulacoes where id = sim;
  o := o || E'\n10 as duas recusadas: ' || est;
  if est = 'enviada' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 11. concorrência (não reproduzível num teste SQL): as duas funções bloqueiam a encomenda antes do pedido
  if (select prosrc from pg_proc where proname = 'servico_confirmar_pedido') ilike '%from encomendas where id = p.encomenda_id for update%'
     and (select prosrc from pg_proc where proname = 'servico_preparar_pedido') ilike '%from encomendas where codigo = p_encomenda and cliente_id = p_cliente for update%'
     and position('from encomendas where id = p.encomenda_id for update' in (select prosrc from pg_proc where proname = 'servico_confirmar_pedido'))
       < position('pedidos_pagamento where id = p.id for update' in (select prosrc from pg_proc where proname = 'servico_confirmar_pedido'))
  then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n11 FALHA: falta o bloqueio da encomenda'; end if;
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $$;
rollback;
