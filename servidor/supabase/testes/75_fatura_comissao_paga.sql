-- Teste 75: migração 20261217600000 (marcar a fatura mensal da comissão como paga; nota do Conselho ao PR 120).
-- Só admin da ELOLog, data e referência obrigatórias, só faturas de comissão emitidas; uma fatura paga não se anula aqui.
-- Transação desfeita no fim.
begin;
do $teste$
declare
  ea  constant uuid := 'b0000000-0000-4000-8000-000000000001';
  cli constant uuid := 'c0000000-0000-4000-8000-000000000001';
  fa  constant uuid := 'e0000000-0000-4000-8000-000000000005';
  pa  constant uuid := 'a0000000-0000-4000-8000-000000000001';
  k1 uuid := gen_random_uuid(); fid uuid; fan uuid := gen_random_uuid();
  ant date := (private.mes_lisboa(now()) - interval '1 month')::date;
  hoje date := (now() at time zone 'Europe/Lisbon')::date;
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
    (k1, 'EL-T75-1', ea, cli, 'Cliente Teste', 'Lisboa', 'São Tomé', 1, 125, 'entregue', 'EUR', '{}');
  set local session_replication_role = origin;
  insert into comissao_lancamentos (empresa_id, encomenda_id, tipo, valor, moeda, mes_referencia, origem, base, percentagem)
    values (ea, k1, 'debito', 10, 'EUR', ant, 'pagamento', 125, 8);
  perform set_config('request.jwt.claims', json_build_object('sub', pa, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  fid := (public.registar_fatura_comissao(ea, ant, 'EUR', 'FT T75/1') ->> 'fatura_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  insert into faturas_plataforma (id, empresa_id, tipo, numero_fiscal, valor, moeda, estado, origem, periodo)
    values (fan, ea, 'fatura', 'FT T75/ANULADA', 5, 'EUR', 'anulada', 'comissao', ant);

  for r in select x from (values
    (pg_temp.t('1 financeiro da empresa não marca', fa, format($$select marcar_fatura_comissao_paga(%L, %L, 'TRF 123')$$, fid, hoje), 'erro:Só os administradores da ELOLog')),
    (pg_temp.t('2 sem referência é recusado', pa, format($$select marcar_fatura_comissao_paga(%L, %L, ' ')$$, fid, hoje), 'erro:referência')),
    (pg_temp.t('3 sem data é recusado', pa, format($$select marcar_fatura_comissao_paga(%L, null, 'TRF 123')$$, fid), 'erro:data do pagamento')),
    (pg_temp.t('4 data futura recusada', pa, format($$select marcar_fatura_comissao_paga(%L, %L, 'TRF 123')$$, fid, hoje + 1), 'erro:futura')),
    (pg_temp.t('5 data dentro do mês da comissão recusada', pa, format($$select marcar_fatura_comissao_paga(%L, %L, 'TRF 123')$$, fid, (ant + interval '1 month' - interval '1 day')::date), 'erro:anterior')),
    (pg_temp.t('6 fatura anulada não se marca', pa, format($$select marcar_fatura_comissao_paga(%L, %L, 'TRF 123')$$, fan, hoje), 'erro:anulada')),
    (pg_temp.t('7 fatura que não é de comissão', pa, format($$select marcar_fatura_comissao_paga(%L, %L, 'TRF 123')$$, gen_random_uuid(), hoje), 'erro:não encontrada')),
    (pg_temp.t('8 admin marca como paga no 1.º dia do mês seguinte (antes do registo)', pa, format($$select marcar_fatura_comissao_paga(%L, %L, '  TRF 123  ')$$, fid, (ant + interval '1 month')::date), 'ok')),
    (pg_temp.t('9 fatura paga com data e referência', null,
       format($$select 1 from faturas_plataforma where id = %L and estado = 'paga' and paga_em = %L and referencia_pagamento = 'TRF 123'$$, fid, (ant + interval '1 month')::date), 'linhas=1', 'postgres')),
    (pg_temp.t('10 segunda vez recusada', pa, format($$select marcar_fatura_comissao_paga(%L, %L, 'TRF 124')$$, fid, hoje), 'erro:já está paga')),
    (pg_temp.t('11 paga não se anula aqui', pa, format($$select anular_fatura_comissao(%L, 'Erro no valor')$$, fid), 'erro:nota de crédito')),
    (pg_temp.t('12 resumo mostra paga', pa,
       format($$select 1 from jsonb_array_elements((comissoes_resumo_mensal(%L)) -> 'linhas') x where x ->> 'empresa_id' = %L and x ->> 'fatura_estado' = 'paga'$$, ant, ea), 'linhas=1')),
    (pg_temp.t('13 lançamentos continuam ligados à fatura', null, format($$select 1 from comissao_lancamentos where encomenda_id = %L and fatura_id = %L$$, k1, fid), 'linhas=1', 'postgres')),
    (pg_temp.t('14 auditoria com a referência e aviso à empresa', null,
       format($$select 1 from auditoria a where a.acao = 'marcar_fatura_comissao_paga' and a.entidade_id = %L and a.depois ->> 'referencia' = 'TRF 123'
                 and exists (select 1 from notificacoes n where n.referencia_id = %L and n.user_id = %L and n.titulo like 'Fatura da comissão paga%%')$$, fid::text, fid, fa), 'linhas=1', 'postgres')),
    (pg_temp.t('15b paga sem referência viola o CHECK', null, format($$update faturas_plataforma set estado = 'paga' where id = %L$$, fan), 'erro:faturas_comissao_paga_dados', 'postgres')),
    (pg_temp.t('15 anon sem execução', null, $$select 1 where not has_function_privilege('anon', 'public.marcar_fatura_comissao_paga(uuid, date, text)', 'execute')$$, 'linhas=1', 'postgres'))
  ) v(x) loop o := o || r.x || E'\n'; end loop;

  select count(*) filter (where l like 'OK|%'), count(*) filter (where l like 'FALHA|%') into ok, falhas from regexp_split_to_table(trim(o), E'\n') l;
  raise exception E'RELATORIO ok=% falhas=%\n%', ok, falhas, o;
end $teste$;
rollback;
