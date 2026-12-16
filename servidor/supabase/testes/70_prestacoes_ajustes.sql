-- Teste 70: migração 20261217100000 (recomendações do Conselho ao PR 116). Encomenda sem preço recusa plano; opções trazem o mínimo
-- de cada pagamento; a encomenda encontra-se por id ou por código. Encomendas próprias do teste (EL-T70-*). Transação desfeita no fim.
begin;
do $teste$
declare
  ea  constant uuid := 'b0000000-0000-4000-8000-000000000001';
  cli constant uuid := 'c0000000-0000-4000-8000-000000000001';
  ka uuid := gen_random_uuid(); kz uuid := gen_random_uuid();
  o text := ''; ok int := 0; falhas int := 0; r record;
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

  if not exists (select 1 from empresas where id = ea) then raise exception 'RELATORIO sem dados de teste'; end if;
  set local session_replication_role = replica;
  insert into encomendas (id, codigo, empresa_id, cliente_id, cliente_nome, origem, destino, quantidade, preco_total, estado, moeda, preco_detalhe) values
    (ka, 'EL-T70-A', ea, cli, 'Cliente Teste', 'Lisboa', 'São Tomé', 1, 30, 'recolha', 'EUR', '{}'),
    (kz, 'EL-T70-Z', ea, cli, 'Cliente Teste', 'Lisboa', 'São Tomé', 1, 0, 'recolha', 'EUR', '{}');
  set local session_replication_role = origin;

  for r in select x from (values
    (pg_temp.t('1 opções trazem o mínimo de cada pagamento (30 € → 10 €)', cli,
       format($$select 1 where (opcoes_prestacoes(%L) ->> 'minimo')::numeric = 10$$, 'EL-T70-A'), 'linhas=1')),
    (pg_temp.t('2 a encomenda encontra-se pelo id', cli, format($$select 1 where (opcoes_prestacoes(%L) ->> 'total')::numeric = 30$$, ka::text), 'linhas=1')),
    (pg_temp.t('3 id de outra encomenda inexistente: não encontrada', cli, format($$select opcoes_prestacoes(%L)$$, gen_random_uuid()::text), 'erro:não encontrada')),
    (pg_temp.t('4 encomenda sem preço recusa o plano', cli, format($$select escolher_plano_prestacoes(%L, 2)$$, 'EL-T70-Z'), 'erro:ainda não tem preço')),
    (pg_temp.t('5 com preço, o plano é aceite pelo id', cli, format($$select escolher_plano_prestacoes(%L, 2)$$, ka::text), 'ok'))
  ) v(x) loop o := o || r.x || E'\n'; end loop;

  select count(*) filter (where l like 'OK|%'), count(*) filter (where l like 'FALHA|%') into ok, falhas from regexp_split_to_table(trim(o), E'\n') l;
  raise exception E'RELATORIO ok=% falhas=%\n%', ok, falhas, o;
end $teste$;
rollback;
