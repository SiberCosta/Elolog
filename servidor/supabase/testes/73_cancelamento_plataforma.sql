-- Teste 73: migração 20261217400000 (decisão do Siber 17/12 00:12): a ELOLog pede o cancelamento, o prestador conclui;
-- sem resposta em 48 horas, o administrador da ELOLog conclui com devolução total. Usa EL-TESTE-0001 (120 €, em Recolha)
-- e duas encomendas próprias. Corre numa transação que termina com raise exception: nada fica gravado.
begin;
do $teste$
declare
  ea  constant uuid := 'b0000000-0000-4000-8000-000000000001';
  cli constant uuid := 'c0000000-0000-4000-8000-000000000001';
  aa  constant uuid := 'e0000000-0000-4000-8000-000000000001';  -- admin da empresa
  fa  constant uuid := 'e0000000-0000-4000-8000-000000000005';  -- financeiro
  pa  constant uuid := 'a0000000-0000-4000-8000-000000000001';  -- admin da ELOLog
  k1  constant uuid := '73000000-0000-4000-8000-000000000001';
  k2 uuid := gen_random_uuid(); k3 uuid := gen_random_uuid(); k4 uuid := gen_random_uuid();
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
  delete from sessoes_empresa where user_id in (aa, fa);
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (aa, ea, now() + interval '1 hour'), (fa, ea, now() + interval '1 hour');
  set local session_replication_role = replica;
  insert into encomendas (id, codigo, empresa_id, cliente_id, cliente_nome, origem, destino, quantidade, preco_total, estado, moeda, preco_detalhe) values
    (k2, 'EL-T73-2', ea, cli, 'Cliente Teste', 'Lisboa', 'São Tomé', 1, 100, 'aprovacao', 'EUR', '{}'),
    (k3, 'EL-T73-3', ea, cli, 'Cliente Teste', 'Lisboa', 'São Tomé', 1, 100, 'entregue', 'EUR', '{}'),
    (k4, 'EL-T73-4', ea, cli, 'Cliente Teste', 'Lisboa', 'São Tomé', 1, 100, 'aprovacao', 'EUR', '{}');
  set local session_replication_role = origin;

  for r in select x from (values
    (pg_temp.t('1 administrador da empresa não pede à ELOLog', aa, format($$select pedir_cancelamento(%L, 'Reclamação do cliente')$$, en.id), 'erro:Só os administradores da ELOLog')),
    (pg_temp.t('2 sem motivo é recusado', pa, format($$select pedir_cancelamento(%L, 'x')$$, en.id), 'erro:motivo')),
    (pg_temp.t('3 encomenda já entregue não se pode cancelar', pa, format($$select pedir_cancelamento(%L, 'Reclamação do cliente')$$, k3), 'erro:já não pode ser cancelada')),
    (pg_temp.t('4 financeiro regista 50 € pagos', fa, format($$select registar_pagamento(%L, 50, 'Transferência', 'TR-73', %L)$$, en.id, k1), 'ok')),
    (pg_temp.t('5 admin da ELOLog pede o cancelamento', pa, format($$select pedir_cancelamento(%L, 'Reclamação do cliente')$$, en.id), 'ok')),
    (pg_temp.t('6 segundo pedido aberto é recusado', pa, format($$select pedir_cancelamento(%L, 'Outra reclamação')$$, en.id), 'erro:Já há um pedido')),
    (pg_temp.t('7 prestador avisado', null,
       format($$select 1 from notificacoes where referencia_id = %L and tipo = 'cancelamento_pedido' and user_id = %L$$, en.id, aa), 'linhas=1', 'postgres')),
    (pg_temp.t('8 a empresa vê o pedido aberto', aa, format($$select 1 where (pedido_cancelamento(%L) ->> 'aberto')::boolean$$, en.id), 'linhas=1')),
    (pg_temp.t('9 escrever diretamente no pedido é recusado', aa, format($$update cancelamento_pedidos set estado = 'retirado' where encomenda_id = %L$$, en.id), 'erro:')),
    (pg_temp.t('10 concluir antes das 48 horas é recusado', pa, format($$select concluir_cancelamento_plataforma(%L)$$, en.id), 'erro:O prestador tem até')),
    (pg_temp.t('11 admin retira o pedido', pa, format($$select retirar_pedido_cancelamento(%L, 'Cliente e prestador entenderam-se')$$, en.id), 'ok')),
    (pg_temp.t('12 sem pedido aberto, concluir é recusado', pa, format($$select concluir_cancelamento_plataforma(%L)$$, en.id), 'erro:Não há pedido')),
    (pg_temp.t('13 novo pedido', pa, format($$select pedir_cancelamento(%L, 'Prestador não responde ao cliente')$$, en.id), 'ok')),
    (pg_temp.t('14 passam 49 horas', null,
       format($$update cancelamento_pedidos set criado_em = now() - interval '49 hours' where encomenda_id = %L and estado = 'aberto'$$, en.id), 'ok', 'postgres')),
    (pg_temp.t('15 a ELOLog vê que já pode concluir', pa, format($$select 1 where (pedido_cancelamento(%L) ->> 'pode_concluir')::boolean$$, en.id), 'linhas=1')),
    (pg_temp.t('16 admin da ELOLog conclui', pa,
       format($$select 1 where (concluir_cancelamento_plataforma(%L) ->> 'a_devolver')::numeric = 50$$, en.id), 'linhas=1')),
    (pg_temp.t('17 cancelada, reembolso pendente de 50 € (devolução total) e pedido concluído', null,
       format($$select 1 from encomendas e where e.id = %L and e.estado = 'cancelada'
                 and exists (select 1 from pagamentos where encomenda_id = e.id and tipo = 'reembolso' and estado = 'pendente' and valor = 50)
                 and exists (select 1 from cancelamento_pedidos where encomenda_id = e.id and estado = 'concluido')
                 and not exists (select 1 from cancelamento_pedidos where encomenda_id = e.id and estado = 'aberto')$$, en.id), 'linhas=1', 'postgres')),
    (pg_temp.t('18 histórico «ELOLog (plataforma)» e auditoria própria', null,
       format($$select 1 from encomenda_historico h where h.encomenda_id = %L and h.para = 'cancelada' and h.responsavel = 'ELOLog (plataforma)'
                 and exists (select 1 from auditoria a where a.acao = 'cancelar_encomenda_plataforma' and a.entidade_id = %L and (a.depois ->> 'retido')::numeric = 0)$$, en.id, en.id::text), 'linhas=1', 'postgres')),
    (pg_temp.t('19 cliente e financeiro avisados', null,
       format($$select 1 from notificacoes where referencia_id = %L and tipo = 'encomenda_cancelada' group by referencia_id
                 having count(*) filter (where user_id = %L) = 1 and count(*) filter (where user_id = %L) = 1$$, en.id, fa, en.cliente_id), 'linhas=1', 'postgres')),
    (pg_temp.t('20 pedido noutra encomenda', pa, format($$select pedir_cancelamento(%L, 'Cliente pediu à ELOLog')$$, k2), 'ok')),
    (pg_temp.t('21 o prestador cancela ele próprio', aa, format($$select cancelar_encomenda(%L, 'Cancelada a pedido da ELOLog', 0)$$, k2), 'ok')),
    (pg_temp.t('22 o pedido fecha-se sozinho', null,
       format($$select 1 from cancelamento_pedidos where encomenda_id = %L and estado = 'concluido' and fechado_por = %L$$, k2, aa), 'linhas=1', 'postgres')),
    (pg_temp.t('24 pedido numa encomenda que depois deixa de se poder cancelar', pa, format($$select pedir_cancelamento(%L, 'Cliente reclamou do prazo')$$, k4), 'ok')),
    (pg_temp.t('24b prestador avança (simulado)', null,
       format($$update encomendas set estado = 'expedicao' where id = %L and set_config('session_replication_role', 'replica', true) = 'replica'$$, k4), 'ok', 'postgres')),
    (pg_temp.t('24b2 repõe os gatilhos', null, $$select set_config('session_replication_role', 'origin', true)$$, 'ok', 'postgres')),
    (pg_temp.t('24c já não se pode concluir, só retirar', pa,
       format($$select 1 where not (pedido_cancelamento(%L) ->> 'cancelavel')::boolean and not (pedido_cancelamento(%L) ->> 'pode_concluir')::boolean
                 and (pedido_cancelamento(%L) ->> 'pode_retirar')::boolean$$, k4, k4, k4), 'linhas=1')),
    (pg_temp.t('25 operador da plataforma passa a operador', null, format($$update administradores_plataforma set papel = 'operador' where user_id = %L$$, pa), 'ok', 'postgres')),
    (pg_temp.t('25b operador não pede', pa, format($$select pedir_cancelamento(%L, 'Reclamação do cliente')$$, k2), 'erro:Só os administradores da ELOLog')),
    (pg_temp.t('25c operador não retira', pa, format($$select retirar_pedido_cancelamento(%L, 'Resolvido entretanto')$$, k4), 'erro:Só os administradores da ELOLog')),
    (pg_temp.t('25d operador não conclui', pa, format($$select concluir_cancelamento_plataforma(%L)$$, k4), 'erro:Só os administradores da ELOLog')),
    (pg_temp.t('25e volta a admin', null, format($$update administradores_plataforma set papel = 'admin' where user_id = %L$$, pa), 'ok', 'postgres')),
    (pg_temp.t('23 anon sem execução', null,
       $$select 1 where not has_function_privilege('anon', 'public.pedir_cancelamento(uuid, text)', 'execute')
                    and not has_function_privilege('anon', 'public.concluir_cancelamento_plataforma(uuid)', 'execute')
                    and not has_function_privilege('authenticated', 'private.cancelar_nucleo(uuid, text, numeric, uuid[], boolean)', 'execute')$$, 'linhas=1', 'postgres'))
  ) v(x) loop o := o || r.x || E'\n'; end loop;

  select count(*) filter (where l like 'OK|%'), count(*) filter (where l like 'FALHA|%') into ok, falhas from regexp_split_to_table(trim(o), E'\n') l;
  raise exception E'RELATORIO ok=% falhas=%\n%', ok, falhas, o;
end $teste$;
rollback;
