-- Teste 82: migração 20261217930000 (AUD-025): preco_detalhe e pin_validacao_hash fora do alcance da API.
-- Usa os dados sintéticos (EL-TESTE-0001 do cliente de teste, financeiro da empresa de teste). Transação desfeita no fim.
begin;
do $teste$
declare
  ea constant uuid := 'b0000000-0000-4000-8000-000000000001';
  fa constant uuid := 'e0000000-0000-4000-8000-000000000005';  -- financeiro da empresa de teste
  c1 constant uuid := 'c0000000-0000-4000-8000-000000000001';  -- cliente dono de EL-TESTE-0001
  en encomendas; o text := ''; ok int := 0; falhas int := 0; r record; n int;
begin
  execute $f$ create function pg_temp.t(p_nome text, p_user uuid, p_sql text, p_esperado text)
  returns text language plpgsql as $b$ declare v_n bigint; v_ok boolean := false; v_det text := ''; begin
    perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
    set local role authenticated;
    begin
      if p_esperado = 'erro' then execute p_sql; v_det := 'devia ter falhado';
      else execute 'select count(*) from (' || p_sql || ') q' into v_n; v_ok := v_n = substr(p_esperado, 8)::bigint; v_det := 'linhas=' || v_n; end if;
    exception when others then v_ok := p_esperado = 'erro'; v_det := left(sqlerrm, 120); end;
    reset role; perform set_config('request.jwt.claims', '', true);
    return case when v_ok then 'OK' else 'FALHA' end || '|' || p_nome || ' (' || v_det || ')'; end $b$ $f$;
  grant execute on function pg_temp.t(text, uuid, text, text) to authenticated;

  select * into en from encomendas where codigo = 'EL-TESTE-0001';
  if en.id is null then raise exception 'RELATORIO sem encomenda de teste'; end if;
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (fa, ea, now() + interval '1 hour') on conflict do nothing;

  for r in select x from (values
    (pg_temp.t('1 cliente lê as colunas da sua encomenda', c1, format('select id, codigo, estado, preco_total, moeda from encomendas where id = %L', en.id), 'linhas=1')),
    (pg_temp.t('2 cliente não lê preco_detalhe (comissão)', c1, format('select preco_detalhe from encomendas where id = %L', en.id), 'erro')),
    (pg_temp.t('3 cliente não lê pin_validacao_hash', c1, format('select pin_validacao_hash from encomendas where id = %L', en.id), 'erro')),
    (pg_temp.t('4 cliente não usa select *', c1, format('select * from encomendas where id = %L', en.id), 'erro')),
    (pg_temp.t('5 cliente não filtra pela comissão', c1, $$select id from encomendas where preco_detalhe ? 'comissao'$$, 'erro')),
    (pg_temp.t('6 funcionário lê as colunas da encomenda da empresa', fa, format('select id, codigo, preco_total, cliente_nome from encomendas where id = %L', en.id), 'linhas=1')),
    (pg_temp.t('7 funcionário também não lê preco_detalhe pela API', fa, format('select preco_detalhe from encomendas where id = %L', en.id), 'erro'))
  ) v(x) loop
    o := o || E'\n' || r.x; if r.x like 'OK|%' then ok := ok + 1; else falhas := falhas + 1; end if;
  end loop;

  -- 8: catálogo: authenticated sem SELECT de tabela; todas as colunas legíveis menos as duas privadas
  select count(*) into n from pg_attribute a
   where a.attrelid = 'public.encomendas'::regclass and a.attnum > 0 and not a.attisdropped
     and has_column_privilege('authenticated', 'public.encomendas', a.attname, 'SELECT') = (a.attname in ('preco_detalhe', 'pin_validacao_hash'));
  o := o || E'\n8 colunas com permissão errada: ' || n;
  if n = 0 and not has_table_privilege('authenticated', 'public.encomendas', 'SELECT') then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 9: anon continua sem nada; service_role continua com a tabela inteira
  if not has_any_column_privilege('anon', 'public.encomendas', 'SELECT') and has_table_privilege('service_role', 'public.encomendas', 'SELECT')
  then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n9 FALHA anon/service_role'; end if;
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $teste$;
rollback;
