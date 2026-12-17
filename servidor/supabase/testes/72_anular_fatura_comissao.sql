-- Teste 72: migração 20261217300000 (anular a fatura mensal da comissão; recomendação 4 do Conselho ao PR 118).
-- Só admin da ELOLog, motivo obrigatório, só faturas de comissão emitidas; os lançamentos voltam a «Por emitir» e podem ir
-- numa fatura nova com outro número; faturas de comissão não se mexem diretamente pela API. Transação desfeita no fim.
begin;
do $teste$
declare
  ea  constant uuid := 'b0000000-0000-4000-8000-000000000001';
  cli constant uuid := 'c0000000-0000-4000-8000-000000000001';
  fa  constant uuid := 'e0000000-0000-4000-8000-000000000005';
  pa  constant uuid := 'a0000000-0000-4000-8000-000000000001';
  k1 uuid := gen_random_uuid(); fid uuid;
  ant date := (private.mes_lisboa(now()) - interval '1 month')::date;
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
    (k1, 'EL-T72-1', ea, cli, 'Cliente Teste', 'Lisboa', 'São Tomé', 1, 125, 'entregue', 'EUR', '{}');
  set local session_replication_role = origin;
  insert into comissao_lancamentos (empresa_id, encomenda_id, tipo, valor, moeda, mes_referencia, origem, base, percentagem)
    values (ea, k1, 'debito', 10, 'EUR', ant, 'pagamento', 125, 8);
  perform set_config('request.jwt.claims', json_build_object('sub', pa, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  fid := (public.registar_fatura_comissao(ea, ant, 'EUR', 'FT T72/1') ->> 'fatura_id')::uuid;
  perform set_config('request.jwt.claims', '', true);

  for r in select x from (values
    (pg_temp.t('1 financeiro da empresa não anula', fa, format($$select anular_fatura_comissao(%L, 'Erro no valor')$$, fid), 'erro:Só os administradores da ELOLog')),
    (pg_temp.t('2 sem motivo é recusado', pa, format($$select anular_fatura_comissao(%L, ' ')$$, fid), 'erro:motivo')),
    (pg_temp.t('3 admin não altera fatura de comissão diretamente', pa, format($$update faturas_plataforma set estado = 'anulada' where id = %L$$, fid), 'ok')),
    (pg_temp.t('3b a alteração direta não teve efeito', null, format($$select 1 from faturas_plataforma where id = %L and estado = 'emitida'$$, fid), 'linhas=1', 'postgres')),
    (pg_temp.t('4 admin não apaga fatura de comissão diretamente', pa, format($$delete from faturas_plataforma where id = %L$$, fid), 'ok')),
    (pg_temp.t('4b continua lá', null, format($$select 1 from faturas_plataforma where id = %L$$, fid), 'linhas=1', 'postgres')),
    (pg_temp.t('5 admin não cria fatura de comissão diretamente', pa,
       format($$insert into faturas_plataforma (empresa_id, tipo, numero_fiscal, valor, moeda, estado, origem, periodo) values (%L, 'fatura', 'FT T72/X', 1, 'EUR', 'emitida', 'comissao', %L)$$, ea, ant), 'erro:')),
    (pg_temp.t('6 lançamento não se desliga de fatura ainda emitida', null, format($$update comissao_lancamentos set fatura_id = null where fatura_id = %L$$, fid), 'erro:só de acrescentar', 'postgres')),
    (pg_temp.t('7 admin anula com motivo', pa, format($$select anular_fatura_comissao(%L, 'Valor errado na fatura')$$, fid), 'ok')),
    (pg_temp.t('8 fatura fica anulada e o lançamento sem fatura', null,
       format($$select 1 from faturas_plataforma f where f.id = %L and f.estado = 'anulada' and not exists (select 1 from comissao_lancamentos where fatura_id = %L)
                 and exists (select 1 from comissao_lancamentos where encomenda_id = %L and fatura_id is null)$$, fid, fid, k1), 'linhas=1', 'postgres')),
    (pg_temp.t('9 segunda anulação recusada', pa, format($$select anular_fatura_comissao(%L, 'Outra vez')$$, fid), 'erro:já está anulada')),
    (pg_temp.t('10 resumo mostra o mês outra vez por emitir', pa,
       format($$select 1 from jsonb_array_elements((comissoes_resumo_mensal(%L)) -> 'linhas') x where x ->> 'empresa_id' = %L and x ->> 'fatura_estado' = 'por_emitir'$$, ant, ea), 'linhas=1')),
    (pg_temp.t('11 o número anulado não se reutiliza', pa, format($$select registar_fatura_comissao(%L, %L, 'EUR', 'FT T72/1')$$, ea, ant), 'erro:já está registado')),
    (pg_temp.t('12 fatura nova com outro número', pa, format($$select registar_fatura_comissao(%L, %L, 'EUR', 'FT T72/2')$$, ea, ant), 'ok')),
    (pg_temp.t('13 auditoria com o motivo e aviso à empresa', null,
       format($$select 1 from auditoria a where a.acao = 'anular_fatura_comissao' and a.entidade_id = %L and a.motivo = 'Valor errado na fatura'
                 and exists (select 1 from notificacoes n where n.referencia_id = %L and n.user_id = %L and n.titulo like 'Fatura da comissão anulada%%')$$, fid::text, fid, fa), 'linhas=1', 'postgres')),
    (pg_temp.t('14 fatura paga não se anula aqui', null, $$update faturas_plataforma set estado = 'paga', paga_em = current_date, referencia_pagamento = 'TRF T72' where numero_fiscal = 'FT T72/2'$$, 'ok', 'postgres')),
    (pg_temp.t('14b recusa com nota de crédito', pa, $$select anular_fatura_comissao((select id from faturas_plataforma where numero_fiscal = 'FT T72/2'), 'Erro no valor')$$, 'erro:nota de crédito')),
    (pg_temp.t('15 anon sem execução', null, $$select 1 where not has_function_privilege('anon', 'public.anular_fatura_comissao(uuid, text)', 'execute')$$, 'linhas=1', 'postgres'))
  ) v(x) loop o := o || r.x || E'\n'; end loop;

  select count(*) filter (where l like 'OK|%'), count(*) filter (where l like 'FALHA|%') into ok, falhas from regexp_split_to_table(trim(o), E'\n') l;
  raise exception E'RELATORIO ok=% falhas=%\n%', ok, falhas, o;
end $teste$;
rollback;
