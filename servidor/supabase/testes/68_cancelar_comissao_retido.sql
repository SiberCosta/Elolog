-- Teste 68: migração 20261216990000 (decisão do Siber 16/12 22:46, nota C4 do Conselho). Num cancelamento a ELOLog cobra 3 % do
-- valor retido, só em encomendas aceites com comissão congelada. O reembolso do cancelamento não volta a estornar.
-- Encomendas próprias do teste (EL-T68-*). Corre numa transação que termina com raise exception: nada fica gravado.
begin;
do $teste$
declare
  ea  constant uuid := 'b0000000-0000-4000-8000-000000000001';
  cli constant uuid := 'c0000000-0000-4000-8000-000000000001';
  aa  constant uuid := 'e0000000-0000-4000-8000-000000000001';  -- admin da empresa
  fa  constant uuid := 'e0000000-0000-4000-8000-000000000005';  -- financeiro
  ka uuid := gen_random_uuid(); kb uuid := gen_random_uuid(); kc uuid := gen_random_uuid(); kd uuid := gen_random_uuid();
  rg uuid; det jsonb; o text := ''; ok int := 0; falhas int := 0; r record;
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
  insert into regras_comissao (empresa_id, escopo, evento, tipo_valor, valor, ativa, nome, apresentacao, prioridade)
    values (ea, 'encomenda', 'pagamento_total', 'percentagem', 8, false, 'T68 8 %', 'incluida', 9) returning id into rg;
  det := jsonb_build_object('preco_prestador', 110, 'suplementos_total', 10, 'comissao', 9.6, 'moeda', 'EUR',
    'comissao_regra', jsonb_build_object('id', rg, 'nome', 'T68 8 %', 'tipo_valor', 'percentagem', 'valor', 8));
  set local session_replication_role = replica;   -- encomendas de partida com o preço aceite já congelado
  insert into encomendas (id, codigo, empresa_id, cliente_id, cliente_nome, origem, destino, quantidade, preco_total, estado, moeda, preco_detalhe) values
    (ka, 'EL-T68-A', ea, cli, 'Cliente Teste', 'Lisboa', 'São Tomé', 1, 120, 'recolha', 'EUR', det),
    (kb, 'EL-T68-B', ea, cli, 'Cliente Teste', 'Lisboa', 'São Tomé', 1, 120, 'recolha', 'EUR', det),
    (kc, 'EL-T68-C', ea, cli, 'Cliente Teste', 'Lisboa', 'São Tomé', 1, 120, 'recolha', 'EUR', det),
    (kd, 'EL-T68-D', ea, cli, 'Cliente Teste', 'Lisboa', 'São Tomé', 1, 120, 'recolha', 'EUR', det || '{"comissao": 0, "comissao_regra": null}');
  set local session_replication_role = origin;
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, pago_em) values
    (ea, ka, cli, 'prestacao', 50, 'pago', 'transferencia', now()), (ea, kb, cli, 'total', 120, 'pago', 'transferencia', now()),
    (ea, kc, cli, 'total', 120, 'pago', 'transferencia', now()), (ea, kd, cli, 'prestacao', 50, 'pago', 'transferencia', now());
  delete from sessoes_empresa where user_id in (aa, fa);
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (aa, ea, now() + interval '1 hour'), (fa, ea, now() + interval '1 hour');

  for r in select x from (values
    (pg_temp.t('1 partida: B e C pagas a 100 % com débito de 9,60 €; A e D sem débito', null,
       format($$select 1 where (select count(*) from comissao_lancamentos where encomenda_id in (%L, %L) and tipo = 'debito' and valor = 9.6 and origem = 'pagamento') = 2
                 and not exists (select 1 from comissao_lancamentos where encomenda_id in (%L, %L))$$, kb, kc, ka, kd), 'linhas=1', 'postgres')),
    (pg_temp.t('2 A (50 € pagos, sem débito) cancelada retendo 20 € → resposta com comissão 0,60 €', aa,
       format($$select 1 where (cancelar_encomenda(%L, 'Cliente desistiu depois da recolha', 20) ->> 'comissao')::numeric = 0.6$$, ka), 'linhas=1')),
    (pg_temp.t('3 A: um débito de cancelamento de 0,60 € (base 20, 3 %)', null,
       format($$select 1 from comissao_lancamentos where encomenda_id = %L and tipo = 'debito' and estorna_id is null and origem = 'cancelamento'
                 and valor = 0.6 and base = 20 and percentagem = 3 and regra_id = %L having count(*) = 1$$, ka, rg), 'linhas=1', 'postgres')),
    (pg_temp.t('4 A: financeiro conclui o reembolso de 30 €', fa,
       format($$select concluir_reembolso((select id from pagamentos where encomenda_id = %L and tipo = 'reembolso' and estado = 'pendente'), 'Transferência', 'TR-68-A')$$, ka), 'ok')),
    (pg_temp.t('5 A: o reembolso não estorna (líquido continua 0,60 €, 1 lançamento)', null,
       format($$select 1 from comissao_lancamentos where encomenda_id = %L having count(*) = 1 and sum(valor) = 0.6$$, ka), 'linhas=1', 'postgres')),
    (pg_temp.t('6 B (paga a 100 %) cancelada retendo 40 €', aa,
       format($$select 1 where (cancelar_encomenda(%L, 'Cliente desistiu já com tudo pago', 40) ->> 'comissao')::numeric = 1.2$$, kb), 'linhas=1')),
    (pg_temp.t('7 B: estorno de cancelamento −8,40 € ligado ao débito; líquido 1,20 €', null,
       format($$select 1 from comissao_lancamentos l where l.encomenda_id = %L group by l.encomenda_id
                 having sum(l.valor) = 1.2 and count(*) filter (where l.tipo = 'estorno' and l.origem = 'cancelamento' and l.valor = -8.4
                   and l.estorna_id = (select d.id from comissao_lancamentos d where d.encomenda_id = %L and d.tipo = 'debito' and d.estorna_id is null)) = 1$$, kb, kb), 'linhas=1', 'postgres')),
    (pg_temp.t('8 B: concluir o reembolso de 80 € não mexe na comissão', fa,
       format($$select concluir_reembolso((select id from pagamentos where encomenda_id = %L and tipo = 'reembolso' and estado = 'pendente'), 'Transferência', 'TR-68-B')$$, kb), 'ok')),
    (pg_temp.t('9 B: líquido continua 1,20 € (2 lançamentos)', null,
       format($$select 1 from comissao_lancamentos where encomenda_id = %L having count(*) = 2 and sum(valor) = 1.2$$, kb), 'linhas=1', 'postgres')),
    (pg_temp.t('10 B: pagamento tardio de 10 € na cancelada (aviso da ifthenpay)', null,
       format($$insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, pago_em) values (%L, %L, %L, 'prestacao', 10, 'pago', 'transferencia', now())$$, ea, kb, cli), 'ok', 'postgres')),
    (pg_temp.t('10b B: o pagamento tardio não cria débito (continuam 2 lançamentos)', null,
       format($$select 1 from comissao_lancamentos where encomenda_id = %L having count(*) = 2 and sum(valor) = 1.2$$, kb), 'linhas=1', 'postgres')),
    (pg_temp.t('11 C (paga a 100 %) cancelada com devolução total → comissão 0', aa,
       format($$select 1 where (cancelar_encomenda(%L, 'Prestador não consegue fazer o serviço', 0) ->> 'comissao')::numeric = 0$$, kc), 'linhas=1')),
    (pg_temp.t('12 C: estorno total (líquido 0)', null,
       format($$select 1 from comissao_lancamentos where encomenda_id = %L having sum(valor) = 0 and count(*) filter (where origem = 'cancelamento' and valor = -9.6) = 1$$, kc), 'linhas=1', 'postgres')),
    (pg_temp.t('13 D (aceite sem comissão) cancelada retendo 20 € → sem comissão', aa,
       format($$select 1 where (cancelar_encomenda(%L, 'Cliente desistiu depois da recolha', 20) ->> 'comissao')::numeric = 0$$, kd), 'linhas=1')),
    (pg_temp.t('14 D: nenhum lançamento', null,
       format($$select 1 from comissao_lancamentos where encomenda_id = %L$$, kd), 'linhas=0', 'postgres')),
    (pg_temp.t('15 auditoria do cancelamento de A com a comissão', null,
       format($$select 1 from auditoria where acao = 'cancelar_encomenda' and entidade_id = %L and (depois ->> 'comissao')::numeric = 0.6$$, ka), 'linhas=1', 'postgres')),
    (pg_temp.t('16 débito de cancelamento sem ligação ao débito da encomenda continua único (índice)', null,
       format($$insert into comissao_lancamentos (empresa_id, encomenda_id, tipo, valor, moeda, mes_referencia, origem)
                 values (%L, %L, 'debito', 1, 'EUR', private.mes_lisboa(now()), 'cancelamento')$$, ea, ka), 'erro:comissao_um_debito_por_encomenda', 'postgres')),
    (pg_temp.t('17 authenticated e anon sem execução de comissao_cancelamento', null,
       $$select 1 where not has_function_privilege('authenticated', 'private.comissao_cancelamento(uuid, numeric)', 'execute')
                   and not has_function_privilege('anon', 'private.comissao_cancelamento(uuid, numeric)', 'execute')$$, 'linhas=1', 'postgres'))
  ) v(x) loop o := o || r.x || E'\n'; end loop;

  select count(*) filter (where l like 'OK|%'), count(*) filter (where l like 'FALHA|%') into ok, falhas from regexp_split_to_table(trim(o), E'\n') l;
  raise exception E'RELATORIO ok=% falhas=%\n%', ok, falhas, o;
end $teste$;
rollback;
