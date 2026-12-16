-- Teste 67: migração 20261216970000 (AUD-023, nota C3 do Conselho). Encomenda cancelada não aceita pagamentos novos; dinheiro
-- que entre depois (aviso da ifthenpay) fica registado e gera um reembolso pendente do mesmo valor.
-- Usa os dados sintéticos (EL-TESTE-0001, 120 €, em Recolha). Corre numa transação que termina com raise exception: nada fica gravado.
begin;
do $teste$
declare
  ea  constant uuid := 'b0000000-0000-4000-8000-000000000001';
  aa  constant uuid := 'e0000000-0000-4000-8000-000000000001';  -- admin da empresa
  ta  constant uuid := 'e0000000-0000-4000-8000-000000000004';  -- operador de terreno
  fa  constant uuid := 'e0000000-0000-4000-8000-000000000005';  -- financeiro
  k1  constant uuid := '67000000-0000-4000-8000-000000000001';
  k2  constant uuid := '67000000-0000-4000-8000-000000000002';
  k3  constant uuid := '67000000-0000-4000-8000-000000000003';
  en encomendas; o text := ''; ok int := 0; falhas int := 0; r record;
begin
  execute $f$ create function pg_temp.t(p_nome text, p_user uuid, p_sql text, p_esperado text, p_papel text default 'authenticated')
  returns text language plpgsql as $b$ declare v_n bigint; v_ok boolean := false; v_det text := ''; begin
    perform set_config('request.jwt.claims', case when p_user is null then '{}' else json_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text end, true);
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
  delete from sessoes_empresa where user_id in (aa, ta, fa);
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (aa, ea, now() + interval '1 hour'), (ta, ea, now() + interval '1 hour'), (fa, ea, now() + interval '1 hour');
  update funcionarios set permissoes = array_append(coalesce(permissoes, '{}'), 'confirm_field_prepayment') where id = ta;

  for r in select x from (values
    (pg_temp.t('1 financeiro regista 50 € antes de cancelar', fa, format($$select registar_pagamento(%L, 50, 'Transferência', 'TR-67', %L)$$, en.id, k1), 'ok')),
    (pg_temp.t('2 administrador cancela sem reter (50 € a devolver)', aa,
       format($$select 1 where (cancelar_encomenda(%L, 'Cliente desistiu', 0) ->> 'a_devolver')::numeric = 50$$, en.id), 'linhas=1')),
    (pg_temp.t('3 financeiro já não regista pagamentos', fa, format($$select registar_pagamento(%L, 10, 'Transferência', 'TR-67b', %L)$$, en.id, k2), 'erro:cancelada')),
    (pg_temp.t('4 terreno já não declara numerário', ta, format($$select registar_pagamento_terreno(%L, 10, 'Numerário', null, %L)$$, en.id, k3), 'erro:cancelada')),
    (pg_temp.t('5 não se cria pedido de pagamento online', null,
       format($$insert into pedidos_pagamento (order_id, empresa_id, encomenda_id, cliente_id, metodo, valor) values ('T67-1', %L, %L, %L, 'multibanco', 10)$$, ea, en.id, en.cliente_id),
       'erro:cancelada', 'postgres')),
    (pg_temp.t('6 aviso da ifthenpay depois de cancelar: pagamento registado', null,
       format($$insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, referencia, pago_em) values (%L, %L, %L, 'prestacao', 30, 'pago', 'mbway', 'T67-online', now())$$, ea, en.id, en.cliente_id),
       'ok', 'postgres')),
    (pg_temp.t('7 reembolso pendente de 30 € criado logo', null,
       format($$select 1 from pagamentos where encomenda_id = %L and tipo = 'reembolso' and estado = 'pendente' and valor = 30 and referencia like 'Pago depois do cancelamento%%'$$, en.id), 'linhas=1', 'postgres')),
    (pg_temp.t('8 financeiro e administrador avisados', null,
       format($$select 1 from notificacoes where tipo = 'pagamento_excesso' and titulo like 'Pagamento numa encomenda cancelada%%' and user_id in (%L, %L)$$, aa, fa), 'linhas=2', 'postgres')),
    (pg_temp.t('9 os dois reembolsos pendentes (50 + 30) podem ser concluídos', fa,
       format($$select concluir_reembolso(id, 'Transferência', 'TR-67-R') from pagamentos where encomenda_id = %L and tipo = 'reembolso' and estado = 'pendente'$$, en.id), 'ok')),
    (pg_temp.t('10 pago líquido 0 € no fim', null,
       format($$select 1 where (select sum(case when tipo = 'reembolso' then -valor else valor end) from pagamentos where encomenda_id = %L and estado = 'pago') = 0$$, en.id), 'linhas=1', 'postgres')),
    (pg_temp.t('11 três gatilhos ativos', null,
       $$select 1 from pg_trigger where not tgisinternal and tgenabled = 'O'
          and tgname in ('pedido_encomenda_cancelada', 'pagamento_encomenda_cancelada', 'pagamento_depois_cancelar')$$, 'linhas=3', 'postgres'))
  ) v(x) loop o := o || r.x || E'\n'; end loop;

  select count(*) filter (where l like 'OK|%'), count(*) filter (where l like 'FALHA|%') into ok, falhas from regexp_split_to_table(trim(o), E'\n') l;
  raise exception E'RELATORIO ok=% falhas=%\n%', ok, falhas, o;
end $teste$;
rollback;
