-- Teste 87: migração 20261218000000 (decisão do Siber 17/12 22:03). As prestações contam da data da escolha do plano:
-- encomenda aceite há 60 dias → 1.ª prestação vence hoje; mudar de plano depois mantém a âncora da 1.ª escolha.
-- Encomenda própria do teste (EL-T87-A). Transação desfeita no fim.
begin;
do $teste$
declare
  ea  constant uuid := 'b0000000-0000-4000-8000-000000000001';
  cli constant uuid := 'c0000000-0000-4000-8000-000000000001';
  ka uuid := gen_random_uuid(); hoje date := (now() at time zone 'Europe/Lisbon')::date;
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
  insert into encomendas (id, codigo, empresa_id, cliente_id, cliente_nome, origem, destino, quantidade, preco_total, estado, moeda, preco_detalhe, created_at) values
    (ka, 'EL-T87-A', ea, cli, 'Cliente Teste', 'Lisboa', 'São Tomé', 1, 300, 'recolha', 'EUR',
     jsonb_build_object('comissao_calculada_em', now() - interval '60 days'), now() - interval '60 days');
  set local session_replication_role = origin;

  -- Chamadas em sequência (a ordem importa: escolher, mexer na âncora, mudar de plano).
  o := o || pg_temp.t('1 sem plano: as opções contam de hoje (não da aceitação há 60 dias)', cli,
       format($$select 1 where (opcoes_prestacoes(%L) -> 'opcoes' -> 0 -> 'prestacoes' -> 0 ->> 'vencimento')::date = %L::date$$, 'EL-T87-A', hoje), 'linhas=1') || E'\n';
  o := o || pg_temp.t('2 o cliente escolhe 3 prestações', cli, format($$select escolher_plano_prestacoes(%L, 3)$$, 'EL-T87-A'), 'ok') || E'\n';
  o := o || pg_temp.t('3 1.ª prestação vence hoje e a 2.ª 30 dias depois', cli,
       format($$select 1 from encomenda_planos p join encomendas e on e.id = p.encomenda_id where e.codigo = %L
                 and (p.prestacoes -> 0 ->> 'vencimento')::date = %L::date and (p.prestacoes -> 1 ->> 'vencimento')::date = %L::date + 30$$, 'EL-T87-A', hoje, hoje),
       'linhas=1', 'postgres') || E'\n';
  o := o || pg_temp.t('4 âncora gravada = momento da escolha', cli,
       format($$select 1 from encomenda_planos where encomenda_id = %L::uuid and ancora = now()$$, ka), 'linhas=1', 'postgres') || E'\n';
  -- Simula uma escolha feita há 10 dias.
  update encomenda_planos set ancora = now() - interval '10 days' where encomenda_id = ka;
  o := o || pg_temp.t('5 o cliente muda para 2 prestações antes de pagar', cli, format($$select escolher_plano_prestacoes(%L, 2)$$, 'EL-T87-A'), 'ok') || E'\n';
  o := o || pg_temp.t('6 mudar de plano mantém a âncora da 1.ª escolha (vence há 10 dias)', cli,
       format($$select 1 from encomenda_planos where encomenda_id = %L::uuid and n = 2 and ancora = now() - interval '10 days'
                 and (prestacoes -> 0 ->> 'vencimento')::date = ((now() - interval '10 days') at time zone 'Europe/Lisbon')::date$$, ka), 'linhas=1', 'postgres') || E'\n';
  o := o || pg_temp.t('7 com plano escolhido, as opções contam da âncora gravada', cli,
       format($$select 1 where (opcoes_prestacoes(%L) -> 'opcoes' -> 0 -> 'prestacoes' -> 0 ->> 'vencimento')::date
                 = ((now() - interval '10 days') at time zone 'Europe/Lisbon')::date$$, 'EL-T87-A'), 'linhas=1') || E'\n';

  select count(*) filter (where l like 'OK|%'), count(*) filter (where l like 'FALHA|%') into ok, falhas from regexp_split_to_table(trim(o), E'\n') l;
  raise exception E'RELATORIO ok=% falhas=%\n%', ok, falhas, o;
end $teste$;
rollback;
