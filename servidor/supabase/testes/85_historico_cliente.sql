-- Teste 85: migração 20261217960000 (AUD-025, parte 2): o cliente lê o histórico só pela função, sem campos internos.
-- Usa os dados sintéticos (EL-TESTE-0001 do cliente de teste, financeiro da empresa de teste). Transação desfeita no fim.
begin;
do $teste$
declare
  ea constant uuid := 'b0000000-0000-4000-8000-000000000001';
  fa constant uuid := 'e0000000-0000-4000-8000-000000000005';  -- financeiro da empresa de teste
  c1 constant uuid := 'c0000000-0000-4000-8000-000000000001';  -- cliente dono de EL-TESTE-0001
  c2 constant uuid := 'c0000000-0000-4000-8000-000000000085';  -- outro cliente
  en encomendas; o text := ''; ok int := 0; falhas int := 0; r text;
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
  insert into auth.users (id, email) values (c2, 'cliente85@teste.invalid');
  insert into clientes (id, nome, email) values (c2, 'Cliente 85', 'cliente85@teste.invalid');
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (fa, ea, now() + interval '1 hour')
    on conflict (user_id) do update set empresa_id = excluded.empresa_id, valida_ate = excluded.valida_ate;
  insert into encomenda_historico (encomenda_id, empresa_id, de, para, nota, user_id, codigo, responsavel, motivo_excecao)
    values (en.id, ea, 'aprovacao', 'recolha', 'Recolha marcada para amanhã', fa, en.codigo, 'Equipa de teste', 'INTERNO-85');

  -- 1: o cliente já não lê a tabela diretamente
  r := pg_temp.chama(c1, format('select count(*)::text from encomenda_historico where encomenda_id = %L', en.id));
  o := o || E'\n1 cliente lê a tabela: ' || r; if r = 'OK:0' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 2: pela função vê o passo, com a observação
  r := pg_temp.chama(c1, format($$select count(*)::text from public.historico_cliente(array[%L]::uuid[]) where nota = 'Recolha marcada para amanhã' and responsavel = 'Equipa de teste'$$, en.id));
  o := o || E'\n2 cliente pela função: ' || r; if r = 'OK:1' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 3: a função não devolve o motivo interno nem o funcionário
  if not exists (select 1 from pg_proc p, unnest(p.proargnames) a where p.oid = 'public.historico_cliente(uuid[])'::regprocedure
                   and a in ('motivo_excecao', 'user_id', 'documentos', 'empresa_id'))
     and position('INTERNO-85' in pg_temp.chama(c1, format('select string_agg(t::text, '','') from public.historico_cliente(array[%L]::uuid[]) t', en.id))) = 0
  then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n3 FALHA campos internos'; end if;
  -- 4: outro cliente não vê o histórico pela função
  r := pg_temp.chama(c2, format('select count(*)::text from public.historico_cliente(array[%L]::uuid[])', en.id));
  o := o || E'\n4 outro cliente: ' || r; if r = 'OK:0' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 5: a equipa da empresa continua a ler a tabela, com o motivo interno
  r := pg_temp.chama(fa, format($$select count(*)::text from encomenda_historico where encomenda_id = %L and motivo_excecao = 'INTERNO-85'$$, en.id));
  o := o || E'\n5 equipa lê a tabela: ' || r; if r = 'OK:1' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 6: anónimos não executam a função
  if not has_function_privilege('anon', 'public.historico_cliente(uuid[])', 'EXECUTE')
     and has_function_privilege('authenticated', 'public.historico_cliente(uuid[])', 'EXECUTE')
  then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n6 FALHA permissões'; end if;
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $teste$;
rollback;
