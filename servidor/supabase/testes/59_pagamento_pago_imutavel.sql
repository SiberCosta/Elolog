-- Teste 59: um pagamento concluído não se altera nem se anula (migração 20261216300000, R6 do Conselho / AUD-005).
-- Usa os dados sintéticos (EL-TESTE-0001, 120 €). Corre numa transação que termina com raise exception: nada fica gravado.
begin;
do $teste$
declare
  ea constant uuid := 'b0000000-0000-4000-8000-000000000001';
  fa constant uuid := 'e0000000-0000-4000-8000-000000000005';  -- financeiro da empresa de teste
  en encomendas; o text := ''; ok int := 0; falhas int := 0; r record; v_pago uuid; v_pend uuid; v_com numeric;
begin
  execute $f$ create function pg_temp.t(p_nome text, p_user uuid, p_sql text, p_esperado text, p_papel text default 'authenticated')
  returns text language plpgsql as $b$ declare v_ok boolean := false; v_det text := ''; begin
    perform set_config('request.jwt.claims', case when p_user is null then '{}' else json_build_object('sub', p_user, 'role', p_papel, 'aal', 'aal2')::text end, true);
    execute format('set local role %I', p_papel);
    begin
      execute p_sql; v_ok := p_esperado = 'ok'; v_det := case when p_esperado = 'ok' then 'aceite' else 'devia ter falhado' end;
    exception when others then
      v_ok := p_esperado like 'erro:%' and sqlerrm ilike '%' || substr(p_esperado, 6) || '%'; v_det := left(sqlerrm, 140); end;
    reset role; perform set_config('request.jwt.claims', '', true);
    return case when v_ok then 'OK' else 'FALHA' end || '|' || p_nome || ' (' || v_det || ')'; end $b$ $f$;

  select * into en from encomendas where codigo = 'EL-TESTE-0001';
  if en.id is null then raise exception 'RELATORIO sem encomenda de teste'; end if;
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (fa, ea, now() + interval '1 hour');
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, pago_em, referencia)
    values (ea, en.id, en.cliente_id, 'prestacao', 60, 'pago', 'numerario', now(), 'REF-59-PAGO') returning id into v_pago;
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, referencia)
    values (ea, en.id, en.cliente_id, 'prestacao', 60, 'pendente', 'numerario', 'REF-59-PEND') returning id into v_pend;

  -- desde 20261216940000 nenhum utilizador faz UPDATE em pagamentos (só funções do servidor): o gatilho testa-se pela base de dados
  for r in select x from (values
    (pg_temp.t('1 financeiro não anula um pagamento pago', fa,
       format($$update pagamentos set estado = 'anulado', motivo_anulacao = 'Teste 59 anular' where id = %L$$, v_pago), 'erro:pagamento concluído', 'postgres')),
    (pg_temp.t('2 financeiro não volta a pôr um pagamento pago em pendente', fa,
       format($$update pagamentos set estado = 'pendente' where id = %L$$, v_pago), 'erro:pagamento concluído', 'postgres')),
    (pg_temp.t('3 financeiro não muda o valor de um pagamento pago', fa,
       format($$update pagamentos set valor = 10 where id = %L$$, v_pago), 'erro:pagamento concluído', 'postgres')),
    (pg_temp.t('4 nem pela base de dados (pago → reembolsado)', null,
       format($$update pagamentos set estado = 'reembolsado' where id = %L$$, v_pago), 'erro:pagamento concluído', 'postgres')),
    (pg_temp.t('5 financeiro pode corrigir a referência de um pagamento pago', fa,
       format($$update pagamentos set referencia = 'REF-59-CORRIGIDA' where id = %L$$, v_pago), 'ok', 'postgres')),
    -- desde 20261217950000 (AUD-082) reconciliar exige referência e data do extrato (CHECK pagamentos_reconciliado_dados)
    (pg_temp.t('6 financeiro pode reconciliar um pagamento pago', fa,
       format($$update pagamentos set reconciliado = true, reconciliado_por = %L, reconciliado_em = now(), extrato_referencia = 'EXT-59', extrato_data = current_date where id = %L$$, fa, v_pago), 'ok', 'postgres')),
    (pg_temp.t('7 pendente continua a poder passar a pago', fa,
       format($$update pagamentos set estado = 'pago', pago_em = now() where id = %L$$, v_pend), 'ok', 'postgres')),
    (pg_temp.t('8 depois de pago também fica fechado', fa,
       format($$update pagamentos set estado = 'anulado', motivo_anulacao = 'Teste 59 anular 2' where id = %L$$, v_pend), 'erro:pagamento concluído', 'postgres'))
  ) v(x) loop
    o := o || E'\n' || r.x; if r.x like 'OK|%' then ok := ok + 1; else falhas := falhas + 1; end if;
  end loop;

  -- 9: as linhas pagas ficaram intactas (estado e valor) e a encomenda continua com 120 pagos
  o := o || format(E'\n9 pago=%s estados=%s', private.pagamento_estado(en.id)->>'pago',
    (select string_agg(estado::text || ':' || valor, ',' order by referencia) from pagamentos where id in (v_pago, v_pend)));
  if (private.pagamento_estado(en.id)->>'pago')::numeric = 120
     and (select count(*) from pagamentos where id in (v_pago, v_pend) and estado = 'pago' and valor = 60) = 2
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 10: a referência e a reconciliação foram gravadas
  if exists (select 1 from pagamentos where id = v_pago and referencia = 'REF-59-CORRIGIDA' and reconciliado)
  then ok := ok + 1; o := o || E'\n10 referência e reconciliação gravadas'; else falhas := falhas + 1; o := o || E'\n10 FALHA referência/reconciliação'; end if;
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $teste$;
rollback;
