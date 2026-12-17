-- Teste 84: migração 20261217950000 (AUD-082): reconciliar_pagamento e reconciliacao_mensal.
-- Usa os dados sintéticos (EL-TESTE-0001, financeiro e operador da empresa de teste). Transação desfeita no fim.
begin;
do $teste$
declare
  ea constant uuid := 'b0000000-0000-4000-8000-000000000001';
  fa constant uuid := 'e0000000-0000-4000-8000-000000000005';  -- financeiro
  op constant uuid := 'e0000000-0000-4000-8000-000000000002';  -- operador
  c1 constant uuid := 'c0000000-0000-4000-8000-000000000001';  -- cliente
  en encomendas; pg uuid; pend uuid; o text := ''; ok int := 0; falhas int := 0; r text; j jsonb; n int; hoje date := (now() at time zone 'Europe/Lisbon')::date;
begin
  execute $f$ create function pg_temp.chama(p_user uuid, p_sql text) returns text language plpgsql as $b$
  declare v text; begin
    perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
    set local role authenticated;
    begin execute p_sql into v; v := 'OK:' || coalesce(v, ''); exception when others then v := 'ERRO:' || sqlerrm; end;
    reset role; perform set_config('request.jwt.claims', '', true);
    return v; end $b$ $f$;
  grant execute on function pg_temp.chama(uuid, text) to authenticated;

  select * into en from encomendas where codigo = 'EL-TESTE-0001';
  if en.id is null then raise exception 'RELATORIO sem encomenda de teste'; end if;
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (fa, ea, now() + interval '1 hour'), (op, ea, now() + interval '1 hour')
    on conflict (user_id) do update set empresa_id = excluded.empresa_id, valida_ate = excluded.valida_ate;
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, pago_em, referencia)
    values (ea, en.id, c1, 'prestacao', 40, 'pago', 'transferencia', now(), 'REF-84') returning id into pg;
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, referencia)
    values (ea, en.id, c1, 'prestacao', 10, 'pendente', 'transferencia', 'REF-84P') returning id into pend;

  -- 1: o operador não reconcilia
  r := pg_temp.chama(op, format($$select public.reconciliar_pagamento(%L, 'EXT-001', %L)::text$$, pg, hoje));
  o := o || E'\n1 operador: ' || left(r, 90); if r like 'ERRO:Só o administrador%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 2: o cliente não reconcilia
  r := pg_temp.chama(c1, format($$select public.reconciliar_pagamento(%L, 'EXT-001', %L)::text$$, pg, hoje));
  o := o || E'\n2 cliente: ' || left(r, 90); if r like 'ERRO:Pagamento não encontrado%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 3: referência curta e data futura recusadas
  r := pg_temp.chama(fa, format($$select public.reconciliar_pagamento(%L, 'X', %L)::text$$, pg, hoje))
       || ' | ' || pg_temp.chama(fa, format($$select public.reconciliar_pagamento(%L, 'EXT-001', %L)::text$$, pg, hoje + 1));
  o := o || E'\n3 validações: ' || left(r, 160);
  if r like 'ERRO:Indique a referência%| ERRO:A data do extrato não pode ser futura%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 4: movimento pendente não se reconcilia
  r := pg_temp.chama(fa, format($$select public.reconciliar_pagamento(%L, 'EXT-002', %L)::text$$, pend, hoje));
  o := o || E'\n4 pendente: ' || left(r, 90); if r like 'ERRO:Só se reconciliam%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 5: o financeiro reconcilia; colunas preenchidas, valor/estado/referência intactos, linha em auditoria
  r := pg_temp.chama(fa, format($$select public.reconciliar_pagamento(%L, '  EXT-001  ', %L)::text$$, pg, hoje));
  o := o || E'\n5 financeiro: ' || left(r, 120);
  if r like 'OK:%' and exists (select 1 from pagamentos where id = pg and reconciliado and reconciliado_por = fa and reconciliado_em is not null
        and extrato_referencia = 'EXT-001' and extrato_data = hoje and valor = 40 and estado = 'pago' and referencia = 'REF-84')
     and exists (select 1 from auditoria where acao = 'reconciliar_pagamento' and entidade_id = pg::text and user_id = fa)
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 6: não se reconcilia duas vezes
  r := pg_temp.chama(fa, format($$select public.reconciliar_pagamento(%L, 'EXT-003', %L)::text$$, pg, hoje));
  o := o || E'\n6 repetido: ' || left(r, 90); if r like 'ERRO:Este movimento já está reconciliado%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 7: UPDATE direto continua recusado; o CHECK impede reconciliado sem dados (mesmo como postgres)
  r := pg_temp.chama(fa, format($$update pagamentos set reconciliado = true where id = %L returning 'x'$$, pend));
  begin update pagamentos set reconciliado = true where id = pend; o := o || E'\n7 CHECK não travou'; n := 0;
  exception when check_violation then n := 1; end;
  o := o || E'\n7 update direto: ' || left(r, 80);
  if r like 'ERRO:%' and n = 1 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 8: relatório mensal da empresa
  r := pg_temp.chama(fa, format($$select public.reconciliacao_mensal(%L)::text$$, hoje));
  o := o || E'\n8 relatório: ' || left(r, 200);
  if r like 'OK:%' then
    j := (select m from jsonb_array_elements(substr(r, 4)::jsonb -> 'moedas') m where m ->> 'moeda' = 'EUR');
    if (j ->> 'recebido')::numeric >= 40 and (j ->> 'reconciliados')::int >= 1
       and (j ->> 'movimentos')::int = (j ->> 'reconciliados')::int + (j ->> 'por_reconciliar')::int
       and (j ->> 'liquido')::numeric = (j ->> 'recebido')::numeric - (j ->> 'reembolsado')::numeric
    then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA valores'; end if;
  else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 9: operador e cliente não veem o relatório; cliente não pede o de outra empresa
  r := pg_temp.chama(op, format($$select public.reconciliacao_mensal(%L)::text$$, hoje)) || ' | '
    || pg_temp.chama(c1, format($$select public.reconciliacao_mensal(%L, %L)::text$$, hoje, ea));
  o := o || E'\n9 sem permissão: ' || left(r, 160);
  if r like 'ERRO:Só o administrador%| ERRO:Sem permissão%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 10: anónimos não executam as funções novas
  if not has_function_privilege('anon', 'public.reconciliar_pagamento(uuid,text,date)', 'EXECUTE')
     and not has_function_privilege('anon', 'public.reconciliacao_mensal(date,uuid)', 'EXECUTE')
     and has_function_privilege('authenticated', 'public.reconciliar_pagamento(uuid,text,date)', 'EXECUTE')
  then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n10 FALHA permissões'; end if;
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $teste$;
rollback;
