-- Teste 61: funções de pagamento manual (registar_pagamento, registar_reembolso, concluir_reembolso, reembolsos_pendentes;
-- migração 20261216500000) e papéis da equipa da plataforma (migração 20261216600000, AUD-026).
-- Usa os dados sintéticos (EL-TESTE-0001, 120 €). Corre numa transação que termina com raise exception: nada fica gravado.
begin;
do $teste$
declare
  ea  constant uuid := 'b0000000-0000-4000-8000-000000000001';
  fa  constant uuid := 'e0000000-0000-4000-8000-000000000005';  -- financeiro
  oa  constant uuid := 'e0000000-0000-4000-8000-000000000002';  -- operador da empresa
  pa  constant uuid := 'a0000000-0000-4000-8000-000000000001';  -- admin da plataforma
  po  constant uuid := 'a0000000-0000-4000-8000-000000000061';  -- operador da plataforma
  pq  constant uuid := 'a0000000-0000-4000-8000-000000000062';  -- apoio da plataforma
  c1  constant uuid := 'c0000000-0000-4000-8000-000000000001';
  k1  constant uuid := '61000000-0000-4000-8000-000000000001'; k2 constant uuid := '61000000-0000-4000-8000-000000000002';
  en encomendas; pend uuid; o text := ''; ok int := 0; falhas int := 0; r record; n int;
begin
  execute $f$ create function pg_temp.t(p_nome text, p_user uuid, p_sql text, p_esperado text, p_papel text default 'authenticated')
  returns text language plpgsql as $b$ declare v_n bigint; v_ok boolean := false; v_det text := ''; begin
    perform set_config('request.jwt.claims', case when p_user is null then '{}' else json_build_object('sub', p_user, 'role', p_papel, 'aal', 'aal2')::text end, true);
    execute format('set local role %I', p_papel);
    begin
      if p_esperado like 'erro%' then execute p_sql; v_det := 'devia ter falhado';
      elsif p_esperado like 'linhas=%' then execute 'select count(*) from (' || p_sql || ') q' into v_n; v_ok := v_n = substr(p_esperado, 8)::bigint; v_det := 'linhas=' || v_n;
      else execute p_sql; v_ok := true; end if;
    exception when others then
      v_ok := p_esperado like 'erro:%' and sqlerrm ilike '%' || substr(p_esperado, 6) || '%'; v_det := left(sqlerrm, 140); end;
    reset role; perform set_config('request.jwt.claims', '', true);
    return case when v_ok then 'OK' else 'FALHA' end || '|' || p_nome || ' (' || v_det || ')'; end $b$ $f$;

  select * into en from encomendas where codigo = 'EL-TESTE-0001';
  if en.id is null then raise exception 'RELATORIO sem encomenda de teste'; end if;
  insert into auth.users (id, email) values (po, 'operador61@teste.invalid'), (pq, 'apoio61@teste.invalid');
  insert into administradores_plataforma (user_id, nome, email, papel, ativo) values
    (po, 'Operador 61', 'operador61@teste.invalid', 'operador', true), (pq, 'Apoio 61', 'apoio61@teste.invalid', 'apoio', true);
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (fa, ea, now() + interval '1 hour'), (oa, ea, now() + interval '1 hour');

  for r in select x from (values
    (pg_temp.t('1 financeiro regista 50 € com chave', fa, format($$select x from registar_pagamento(%L, 50, 'Numerário', 'R61', %L) x where x->>'repetido' = 'false'$$, en.id, k1), 'linhas=1')),
    (pg_temp.t('2 o mesmo pedido repetido devolve a mesma linha', fa, format($$select x from registar_pagamento(%L, 50, 'Numerário', 'R61', %L) x where x->>'repetido' = 'true'$$, en.id, k1), 'linhas=1')),
    (pg_temp.t('3 pagamento acima do que falta (80 de 70) é recusado', fa, format($$select registar_pagamento(%L, 80, 'Numerário')$$, en.id), 'erro:em dívida')),
    (pg_temp.t('4 operador da empresa não regista pagamentos', oa, format($$select registar_pagamento(%L, 10, 'Numerário')$$, en.id), 'erro:Só o administrador')),
    (pg_temp.t('5 reembolso sem motivo suficiente é recusado', fa, format($$select registar_reembolso(%L, 20, 'Numerário', null, 'curto')$$, en.id), 'erro:motivo')),
    (pg_temp.t('6 reembolso de 20 € com chave', fa, format($$select x from registar_reembolso(%L, 20, 'Numerário', null, 'Teste 61 devolução', %L) x where x->>'repetido' = 'false'$$, en.id, k2), 'linhas=1')),
    (pg_temp.t('7 reembolso repetido com a mesma chave não duplica', fa, format($$select x from registar_reembolso(%L, 20, 'Numerário', null, 'Teste 61 devolução', %L) x where x->>'repetido' = 'true'$$, en.id, k2), 'linhas=1')),
    (pg_temp.t('8 reembolso acima do pago líquido (31 de 30) é recusado', fa, format($$select registar_reembolso(%L, 31, 'Numerário', null, 'Teste 61 acima do pago')$$, en.id), 'erro:valor pago líquido'))
  ) v(x) loop
    o := o || E'\n' || r.x; if r.x like 'OK|%' then ok := ok + 1; else falhas := falhas + 1; end if;
  end loop;
  -- 9: uma só linha por chave e moeda da encomenda
  select count(*) into n from pagamentos where chave_idempotencia in (k1, k2) and moeda = coalesce(en.moeda, 'EUR');
  o := o || E'\n9 linhas com chave (esperado 2, moeda da encomenda): ' || n; if n = 2 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 10–12: reembolso pendente criado pelo servidor → listar e concluir
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, motivo_anulacao)
    values (ea, en.id, en.cliente_id, 'reembolso', 10, 'pendente', 'Transferência bancária', 'Excesso (teste 61)') returning id into pend;
  for r in select x from (values
    (pg_temp.t('10 financeiro vê o reembolso pendente', fa, format('select * from reembolsos_pendentes(%L)', en.id), 'linhas=1')),
    (pg_temp.t('11 financeiro conclui o reembolso pendente', fa, format($$select x from concluir_reembolso(%L, 'Transferência bancária', 'TRF-61') x where x->>'repetido' = 'false'$$, pend), 'linhas=1')),
    (pg_temp.t('12 concluir outra vez não faz nada de novo', fa, format($$select x from concluir_reembolso(%L, 'Transferência bancária') x where x->>'repetido' = 'true'$$, pend), 'linhas=1')),
    -- AUD-026
    (pg_temp.t('13 operador da plataforma não altera planos', po, $$update planos set nome = nome || ' OP61' where nome = 'Básico'$$, 'ok')),
    (pg_temp.t('14 operador da plataforma continua a ler planos', po, $$select * from planos where nome like 'Básico%'$$, 'linhas=1')),
    (pg_temp.t('15 operador da plataforma altera clientes', po, format($$update clientes set nome = 'Cliente Operador 61' where id = %L$$, c1), 'ok')),
    (pg_temp.t('16 apoio da plataforma não altera clientes', pq, format($$update clientes set nome = 'Cliente Apoio 61' where id = %L$$, c1), 'ok')),
    (pg_temp.t('17 apoio não conta como operador nem admin', pq, $$select 1 where private.e_admin_plataforma_papel(array['admin','operador'])$$, 'linhas=0')),
    (pg_temp.t('18 admin da plataforma altera planos', pa, $$update planos set nome = nome || ' AD61' where nome = 'Básico'$$, 'ok'))
  ) v(x) loop
    o := o || E'\n' || r.x; if r.x like 'OK|%' then ok := ok + 1; else falhas := falhas + 1; end if;
  end loop;
  -- 19–22: efeitos
  o := o || format(E'\n19 pago líquido: %s (esperado 20: 50 − 20 − 10)', private.pagamento_estado(en.id)->>'pago');
  if (private.pagamento_estado(en.id)->>'pago')::numeric = 20 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  select count(*) into n from planos where nome like '%OP61%';
  o := o || E'\n20 planos alterados pelo operador: ' || n; if n = 0 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  select count(*) into n from clientes where id = c1 and nome = 'Cliente Operador 61';
  o := o || E'\n21 cliente alterado pelo operador e não pelo apoio: ' || n; if n = 1 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  select count(*) into n from planos where nome like '%AD61%';
  o := o || E'\n22 planos alterados pelo admin: ' || n; if n = 1 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 23–24: pagamento online só em euros (decisão do Siber 16/12 17:40)
  begin
    insert into pedidos_pagamento (order_id, empresa_id, encomenda_id, cliente_id, metodo, valor) values ('T61-EUR', ea, en.id, c1, 'multibanco', 10);
    ok := ok + 1; o := o || E'\n23 pedido online em euros aceite';
  exception when others then falhas := falhas + 1; o := o || E'\n23 FALHA pedido em euros: ' || sqlerrm; end;
  update encomendas set moeda = 'STN' where id = en.id;
  begin
    insert into pedidos_pagamento (order_id, empresa_id, encomenda_id, cliente_id, metodo, valor) values ('T61-STN', ea, en.id, c1, 'multibanco', 10);
    falhas := falhas + 1; o := o || E'\n24 FALHA pedido online em STN devia ser recusado';
  exception when others then
    if sqlerrm like '%só está disponível em euros%' then ok := ok + 1; o := o || E'\n24 pedido online em STN recusado'; else falhas := falhas + 1; o := o || E'\n24 FALHA ' || sqlerrm; end if;
  end;
  -- 25–26: terreno — numerário declarado (pendente) não conta como 1.º pagamento (decisão do Siber 16/12 17:41)
  declare et encomendas; pt uuid; begin
    insert into encomendas (codigo, empresa_id, cliente_nome, origem, destino, quantidade, preco_total, estado, criada_no_terreno)
      values ('T61-TERRENO', ea, 'Cliente Terreno 61', 'Lisboa', 'São Tomé', 1, 50, 'recolha', true) returning * into et;
    insert into pagamentos (empresa_id, encomenda_id, tipo, valor, estado, metodo, numerario_terreno) values (ea, et.id, 'prestacao', 20, 'pendente', 'Numerário', true) returning id into pt;
    if not (private.pagamento_estado(et.id)->'etapas'->0->>'cumprida')::boolean and 'primeiro pagamento' = any (private.encomenda_falta(et, 'armazenamento', null))
    then ok := ok + 1; o := o || E'\n25 numerário pendente não conta como 1.º pagamento';
    else falhas := falhas + 1; o := o || E'\n25 FALHA ' || (private.pagamento_estado(et.id)->'etapas')::text; end if;
    update pagamentos set estado = 'pago', pago_em = now() where id = pt;
    if (private.pagamento_estado(et.id)->'etapas'->0->>'cumprida')::boolean and not ('primeiro pagamento' = any (private.encomenda_falta(et, 'armazenamento', null)))
    then ok := ok + 1; o := o || E'\n26 depois de confirmado já conta';
    else falhas := falhas + 1; o := o || E'\n26 FALHA ' || (private.pagamento_estado(et.id)->'etapas')::text; end if;
  end;
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $teste$;
rollback;
