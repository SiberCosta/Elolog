-- Teste 71: migração 20261217200000 (D3 / AUD-014, decisão do Siber 16/12 23:34). Fatura mensal da comissão registada à mão:
-- só admin da ELOLog, só meses terminados, junta os lançamentos sem fatura até ao fim do mês, um documento por empresa/mês/moeda.
-- Encomendas e lançamentos próprios do teste. Transação desfeita no fim.
begin;
do $teste$
declare
  ea  constant uuid := 'b0000000-0000-4000-8000-000000000001';
  cli constant uuid := 'c0000000-0000-4000-8000-000000000001';
  aa  constant uuid := 'e0000000-0000-4000-8000-000000000001';
  fa  constant uuid := 'e0000000-0000-4000-8000-000000000005';
  pa  constant uuid := 'a0000000-0000-4000-8000-000000000001';
  k1 uuid := gen_random_uuid(); k2 uuid := gen_random_uuid(); d1 uuid;
  ant date := (private.mes_lisboa(now()) - interval '1 month')::date; atual date := private.mes_lisboa(now());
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
    (k1, 'EL-T71-1', ea, cli, 'Cliente Teste', 'Lisboa', 'São Tomé', 1, 125, 'entregue', 'EUR', '{}'),
    (k2, 'EL-T71-2', ea, cli, 'Cliente Teste', 'Lisboa', 'São Tomé', 1, 100, 'entregue', 'EUR', '{}');
  set local session_replication_role = origin;
  insert into comissao_lancamentos (empresa_id, encomenda_id, tipo, valor, moeda, mes_referencia, origem, base, percentagem)
    values (ea, k1, 'debito', 10, 'EUR', ant, 'pagamento', 125, 8) returning id into d1;
  insert into comissao_lancamentos (empresa_id, encomenda_id, tipo, estorna_id, valor, moeda, mes_referencia, origem)
    values (ea, k1, 'estorno', d1, -2, 'EUR', ant, 'reembolso');
  insert into comissao_lancamentos (empresa_id, encomenda_id, tipo, valor, moeda, mes_referencia, origem, base, percentagem)
    values (ea, k2, 'debito', 8, 'EUR', atual, 'pagamento', 100, 8);

  for r in select x from (values
    (pg_temp.t('1 administrador da empresa não regista', aa, format($$select registar_fatura_comissao(%L, %L, 'EUR', 'FT 2026/1')$$, ea, ant), 'erro:Só os administradores da ELOLog')),
    (pg_temp.t('2 financeiro da empresa não regista', fa, format($$select registar_fatura_comissao(%L, %L, 'EUR', 'FT 2026/1')$$, ea, ant), 'erro:Só os administradores da ELOLog')),
    (pg_temp.t('3 mês em curso é recusado', pa, format($$select registar_fatura_comissao(%L, %L, 'EUR', 'FT 2026/1')$$, ea, atual), 'erro:ainda não terminou')),
    (pg_temp.t('4 sem número é recusado', pa, format($$select registar_fatura_comissao(%L, %L, 'EUR', 'x')$$, ea, ant), 'erro:número da fatura')),
    (pg_temp.t('5 moeda sem lançamentos é recusada', pa, format($$select registar_fatura_comissao(%L, %L, 'STN', 'FT 2026/1')$$, ea, ant), 'erro:Não há comissão por faturar')),
    (pg_temp.t('6 admin regista a fatura do mês anterior: 8,00 € com 2 lançamentos', pa,
       format($$select 1 where (select (j ->> 'valor')::numeric = 8 and (j ->> 'lancamentos')::int = 2 from registar_fatura_comissao(%L, %L, 'eur', 'FT 2026/1') j)$$, ea, ant), 'linhas=1')),
    (pg_temp.t('7 fatura criada: comissão, emitida, período e número', null,
       format($$select 1 from faturas_plataforma where empresa_id = %L and origem = 'comissao' and periodo = %L and moeda = 'EUR' and tipo = 'fatura'
                 and estado = 'emitida' and numero_fiscal = 'FT 2026/1' and valor = 8$$, ea, ant), 'linhas=1', 'postgres')),
    (pg_temp.t('8 lançamentos do mês ligados; o do mês em curso fica livre', null,
       format($$select 1 where (select count(*) from comissao_lancamentos where encomenda_id = %L and fatura_id is not null) = 2
                   and (select fatura_id from comissao_lancamentos where encomenda_id = %L) is null$$, k1, k2), 'linhas=1', 'postgres')),
    (pg_temp.t('9 segunda fatura para o mesmo mês é recusada', pa, format($$select registar_fatura_comissao(%L, %L, 'EUR', 'FT 2026/2')$$, ea, ant), 'erro:Já há uma fatura')),
    (pg_temp.t('10 resumo mensal mostra a fatura emitida com o número', pa,
       format($$select 1 from jsonb_array_elements((comissoes_resumo_mensal(%L)) -> 'linhas') x where x ->> 'fatura_estado' = 'emitida' and x ->> 'fatura_numero' = 'FT 2026/1'$$, ant), 'linhas=1')),
    (pg_temp.t('11 financeiro e administrador da empresa avisados', null,
       format($$select 1 from notificacoes where tipo = 'fatura_comissao' and empresa_id = %L having count(*) filter (where user_id in (%L, %L)) = 2$$, ea, aa, fa), 'linhas=1', 'postgres')),
    (pg_temp.t('12 auditoria do registo', null, $$select 1 from auditoria where acao = 'registar_fatura_comissao' and depois ->> 'numero' = 'FT 2026/1'$$, 'linhas=1', 'postgres')),
    (pg_temp.t('14 operador da plataforma não regista', null,
       format($$update administradores_plataforma set papel = 'operador' where user_id = %L$$, pa), 'ok', 'postgres')),
    (pg_temp.t('14b operador recusado', pa, format($$select registar_fatura_comissao(%L, %L, 'EUR', 'FT 2026/9')$$, ea, ant), 'erro:Só os administradores da ELOLog')),
    (pg_temp.t('14c volta a admin', null, format($$update administradores_plataforma set papel = 'admin' where user_id = %L$$, pa), 'ok', 'postgres')),
    (pg_temp.t('15 número fiscal repetido: mensagem clara', pa,
       format($$select registar_fatura_comissao(%L, %L, 'EUR', 'FT 2026/1')$$, ea, (ant - interval '1 month')::date), 'erro:já está registado')),
    (pg_temp.t('13 anon sem execução', null, $$select 1 where not has_function_privilege('anon', 'public.registar_fatura_comissao(uuid, date, text, text)', 'execute')$$, 'linhas=1', 'postgres'))
  ) v(x) loop o := o || r.x || E'\n'; end loop;

  select count(*) filter (where l like 'OK|%'), count(*) filter (where l like 'FALHA|%') into ok, falhas from regexp_split_to_table(trim(o), E'\n') l;
  raise exception E'RELATORIO ok=% falhas=%\n%', ok, falhas, o;
end $teste$;
rollback;
