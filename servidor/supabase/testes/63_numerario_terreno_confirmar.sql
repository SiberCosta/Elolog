-- Teste 63: nota R7 do Conselho (migração 20261216930000). O numerário de terreno por confirmar conta no máximo que se pode
-- registar (não se paga duas vezes o mesmo dinheiro) e o financeiro confirma-o pela função confirmar_numerario_terreno.
-- Usa os dados sintéticos (EL-TESTE-0001, 120 €). Corre numa transação que termina com raise exception: nada fica gravado.
begin;
do $teste$
declare
  ea  constant uuid := 'b0000000-0000-4000-8000-000000000001';
  oa  constant uuid := 'e0000000-0000-4000-8000-000000000002';  -- operador da empresa
  ta  constant uuid := 'e0000000-0000-4000-8000-000000000004';  -- operador de terreno
  fa  constant uuid := 'e0000000-0000-4000-8000-000000000005';  -- financeiro
  k1  constant uuid := '63000000-0000-4000-8000-000000000001';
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
  delete from sessoes_empresa where user_id in (fa, oa, ta);
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (fa, ea, now() + interval '1 hour'), (oa, ea, now() + interval '1 hour'), (ta, ea, now() + interval '1 hour');
  update funcionarios set permissoes = array_append(coalesce(permissoes, '{}'), 'confirm_field_prepayment') where id = ta;

  for r in select x from (values
    (pg_temp.t('1 terreno declara 50 € em numerário (pendente)', ta,
       format($$select x from registar_pagamento_terreno(%L, 50, 'Numerário', null, %L) x where x->>'estado' = 'pendente'$$, en.id, k1), 'linhas=1')),
    (pg_temp.t('2 escritório não regista 120 € por cima do pendente', fa, format($$select registar_pagamento(%L, 120, 'Transferência bancária')$$, en.id),
       'erro:numerário de terreno por confirmar')),
    (pg_temp.t('3 escritório regista os 70 € que faltam de facto', fa,
       format($$select x from registar_pagamento(%L, 70, 'Transferência bancária') x where x->>'repetido' = 'false'$$, en.id), 'linhas=1')),
    (pg_temp.t('4 pagamento de terreno pelo total também respeita o pendente', fa, format($$select registar_pagamento_terreno(%L)$$, en.id),
       'erro:numerário de terreno por confirmar')),
    (pg_temp.t('5 financeiro vê o numerário por confirmar', fa, format('select * from numerario_terreno_pendente(%L)', en.id), 'linhas=1')),
    (pg_temp.t('6 operador da empresa não vê a lista', oa, format('select * from numerario_terreno_pendente(%L)', en.id), 'erro:Sem permissão')),
    (pg_temp.t('7 operador da empresa não confirma', oa,
       format($$select confirmar_numerario_terreno((select id from pagamentos where chave_idempotencia = %L))$$, k1), 'erro:')),
    (pg_temp.t('8 operador de terreno não confirma o próprio numerário', ta,
       format($$select confirmar_numerario_terreno((select id from pagamentos where chave_idempotencia = %L))$$, k1), 'erro:')),
    (pg_temp.t('9 financeiro confirma o recebimento', fa,
       format($$select x from confirmar_numerario_terreno((select id from pagamentos where chave_idempotencia = %L), 'DEP-63') x where x->>'repetido' = 'false'$$, k1), 'linhas=1')),
    (pg_temp.t('10 confirmar outra vez não faz nada de novo', fa,
       format($$select x from confirmar_numerario_terreno((select id from pagamentos where chave_idempotencia = %L)) x where x->>'repetido' = 'true'$$, k1), 'linhas=1')),
    (pg_temp.t('11 a encomenda fica paga uma só vez (120 €)', null,
       format($$select 1 where (private.pagamento_estado(%L)->>'pago')::numeric = 120 and (private.pagamento_estado(%L)->>'falta')::numeric = 0$$, en.id, en.id), 'linhas=1', 'postgres')),
    (pg_temp.t('12 nada mais a registar', fa, format($$select registar_pagamento(%L, 1, 'Numerário')$$, en.id), 'erro:em dívida'))
  ) v(x) loop
    o := o || E'\n' || r.x; if r.x like 'OK|%' then ok := ok + 1; else falhas := falhas + 1; end if;
  end loop;
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $teste$;
rollback;
