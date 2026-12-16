-- Teste 64: notas R9 e R8 do Conselho (migração 20261216940000). O financeiro anula, com motivo, o numerário de terreno que
-- nunca chegou; os utilizadores já não fazem UPDATE direto em pagamentos.
-- Usa os dados sintéticos (EL-TESTE-0001, 120 €). Corre numa transação que termina com raise exception: nada fica gravado.
begin;
do $teste$
declare
  ea  constant uuid := 'b0000000-0000-4000-8000-000000000001';
  oa  constant uuid := 'e0000000-0000-4000-8000-000000000002';  -- operador da empresa
  ta  constant uuid := 'e0000000-0000-4000-8000-000000000004';  -- operador de terreno
  fa  constant uuid := 'e0000000-0000-4000-8000-000000000005';  -- financeiro
  k1  constant uuid := '64000000-0000-4000-8000-000000000001';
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
    (pg_temp.t('1 terreno declara 30 € em numerário (pendente)', ta,
       format($$select x from registar_pagamento_terreno(%L, 30, 'Numerário', null, %L) x where x->>'estado' = 'pendente'$$, en.id, k1), 'linhas=1')),
    (pg_temp.t('2 anular sem motivo suficiente é recusado', fa,
       format($$select anular_numerario_terreno((select id from pagamentos where chave_idempotencia = %L), 'curto')$$, k1), 'erro:motivo')),
    (pg_temp.t('3 operador da empresa não anula', oa,
       format($$select anular_numerario_terreno((select id from pagamentos where chave_idempotencia = %L), 'O dinheiro não chegou')$$, k1), 'erro:')),
    (pg_temp.t('4 financeiro anula o numerário que não chegou', fa,
       format($$select x from anular_numerario_terreno((select id from pagamentos where chave_idempotencia = %L), 'O dinheiro não chegou') x where x->>'repetido' = 'false'$$, k1), 'linhas=1')),
    (pg_temp.t('5 anular outra vez não faz nada de novo', fa,
       format($$select x from anular_numerario_terreno((select id from pagamentos where chave_idempotencia = %L), 'O dinheiro não chegou') x where x->>'repetido' = 'true'$$, k1), 'linhas=1')),
    (pg_temp.t('6 o anulado já não conta como pendente', null,
       format($$select 1 from pagamentos where chave_idempotencia = %L and estado = 'anulado' and motivo_anulacao = 'O dinheiro não chegou' and private.numerario_pendente(%L) = 0$$, k1, en.id), 'linhas=1', 'postgres')),
    (pg_temp.t('7 financeiro já não altera pagamentos diretamente', fa,
       format($$update pagamentos set referencia = 'X-64' where encomenda_id = %L$$, en.id), 'erro:permission denied')),
    (pg_temp.t('8 o escritório regista agora o total (120 €)', fa,
       format($$select x from registar_pagamento(%L, 120, 'Transferência bancária') x where x->>'repetido' = 'false'$$, en.id), 'linhas=1'))
  ) v(x) loop
    o := o || E'\n' || r.x; if r.x like 'OK|%' then ok := ok + 1; else falhas := falhas + 1; end if;
  end loop;
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $teste$;
rollback;
