-- Teste 66: migração 20261216960000 (AUD-015, decisão do Siber 16/12 21:44). Ao cancelar, o prestador indica quanto retém do que
-- o cliente pagou, com motivo; o resto fica como reembolso pendente; trabalhos de terreno cancelados; financeiro avisado.
-- Usa os dados sintéticos (EL-TESTE-0001, 120 €, em Recolha). Corre numa transação que termina com raise exception: nada fica gravado.
begin;
do $teste$
declare
  ea  constant uuid := 'b0000000-0000-4000-8000-000000000001';
  aa  constant uuid := 'e0000000-0000-4000-8000-000000000001';  -- admin da empresa
  oa  constant uuid := 'e0000000-0000-4000-8000-000000000002';  -- operador da empresa
  ta  constant uuid := 'e0000000-0000-4000-8000-000000000004';  -- operador de terreno
  fa  constant uuid := 'e0000000-0000-4000-8000-000000000005';  -- financeiro
  k1  constant uuid := '66000000-0000-4000-8000-000000000001';
  k2  constant uuid := '66000000-0000-4000-8000-000000000002';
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
  delete from sessoes_empresa where user_id in (aa, oa, ta, fa);
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (aa, ea, now() + interval '1 hour'), (oa, ea, now() + interval '1 hour'),
    (ta, ea, now() + interval '1 hour'), (fa, ea, now() + interval '1 hour');
  update funcionarios set permissoes = array_append(coalesce(permissoes, '{}'), 'confirm_field_prepayment') where id = ta;
  insert into trabalhos_terreno (empresa_id, encomenda_id, tipo, data, operador_id) values (ea, en.id, 'recolha', current_date, ta);

  for r in select x from (values
    (pg_temp.t('1 financeiro regista 50 € pagos', fa, format($$select registar_pagamento(%L, 50, 'Transferência', 'TR-66', %L)$$, en.id, k1), 'ok')),
    (pg_temp.t('2 mudar o estado para cancelada diretamente é recusado', aa,
       format($$select avancar_encomenda(%L, 'cancelada', 'Cancelar sem função', null, null)$$, en.id), 'erro:só em «Cancelar encomenda»')),
    (pg_temp.t('3 sem motivo é recusado', aa, format($$select cancelar_encomenda(%L, 'x', 0)$$, en.id), 'erro:motivo')),
    (pg_temp.t('4 reter mais do que o pago é recusado', aa, format($$select cancelar_encomenda(%L, 'Cliente desistiu', 60)$$, en.id), 'erro:não pode passar')),
    (pg_temp.t('5 reter valor negativo é recusado', aa, format($$select cancelar_encomenda(%L, 'Cliente desistiu', -1)$$, en.id), 'erro:negativo')),
    (pg_temp.t('6 financeiro não cancela (papel sem a transição)', fa, format($$select cancelar_encomenda(%L, 'Cliente desistiu', 0)$$, en.id), 'erro:não permitida')),
    (pg_temp.t('7 terreno declara 10 € em numerário (pendente)', ta,
       format($$select registar_pagamento_terreno(%L, 10, 'Numerário', null, %L)$$, en.id, k2), 'ok')),
    (pg_temp.t('8 com numerário por confirmar, cancelar é recusado', aa, format($$select cancelar_encomenda(%L, 'Cliente desistiu', 0)$$, en.id), 'erro:numerário de terreno')),
    (pg_temp.t('9 financeiro anula o numerário que não chegou', fa,
       format($$select anular_numerario_terreno((select id from pagamentos where chave_idempotencia = %L), 'Não chegou ao escritório')$$, k2), 'ok')),
    (pg_temp.t('10 operador não pode reter valor (decisão do Siber 16/12 22:22)', oa,
       format($$select cancelar_encomenda(%L, 'Cliente desistiu depois da recolha', 20)$$, en.id), 'erro:Só o administrador da empresa ou o financeiro')),
    (pg_temp.t('10b administrador cancela retendo 20 € (recolha já feita)', aa,
       format($$select 1 where (cancelar_encomenda(%L, 'Cliente desistiu depois da recolha', 20) ->> 'a_devolver')::numeric = 30$$, en.id), 'linhas=1')),
    (pg_temp.t('11 encomenda cancelada e histórico com pago, retido e a devolver', null,
       format($$select 1 from encomendas e join encomenda_historico h on h.encomenda_id = e.id and h.para = 'cancelada'
                 where e.id = %L and e.estado = 'cancelada' and h.nota like '%%retido: 20,00 €%%' and h.nota like '%%a devolver: 30,00 €%%'$$, en.id), 'linhas=1', 'postgres')),
    (pg_temp.t('12 reembolso pendente de 30 €', null,
       format($$select 1 from pagamentos where encomenda_id = %L and tipo = 'reembolso' and estado = 'pendente' and valor = 30$$, en.id), 'linhas=1', 'postgres')),
    (pg_temp.t('13 trabalho de recolha cancelado', null,
       format($$select 1 from trabalhos_terreno where encomenda_id = %L and estado in ('planeada', 'em_curso')$$, en.id), 'linhas=0', 'postgres')),
    (pg_temp.t('14 financeiro e administrador avisados; cliente avisado', null,
       format($$select 1 from notificacoes where referencia_id = %L and tipo = 'encomenda_cancelada' group by referencia_id
                 having count(*) filter (where user_id in (%L, %L)) = 2 and count(*) filter (where user_id = %L) = 1$$, en.id, aa, fa, en.cliente_id), 'linhas=1', 'postgres')),
    (pg_temp.t('15 cancelar outra vez é recusado', aa, format($$select cancelar_encomenda(%L, 'Outra vez', 0)$$, en.id), 'erro:já está cancelada')),
    (pg_temp.t('16 financeiro conclui o reembolso de 30 €', fa,
       format($$select concluir_reembolso((select id from pagamentos where encomenda_id = %L and tipo = 'reembolso' and estado = 'pendente'), 'Transferência', 'TR-66-R')$$, en.id), 'ok')),
    (pg_temp.t('17 fica pago líquido 20 € (o retido)', null,
       format($$select 1 where (select sum(case when tipo = 'reembolso' then -valor else valor end) from pagamentos where encomenda_id = %L and estado = 'pago') = 20$$, en.id), 'linhas=1', 'postgres')),
    (pg_temp.t('18 auditoria do cancelamento com retido', null,
       format($$select 1 from auditoria where acao = 'cancelar_encomenda' and entidade_id = %L and (depois ->> 'retido')::numeric = 20$$, en.id), 'linhas=1', 'postgres')),
    (pg_temp.t('19 anon sem execução', null,
       $$select 1 where not has_function_privilege('anon', 'public.cancelar_encomenda(uuid, text, numeric, uuid[])', 'execute')$$, 'linhas=1', 'postgres'))
  ) v(x) loop o := o || r.x || E'\n'; end loop;

  select count(*) filter (where l like 'OK|%'), count(*) filter (where l like 'FALHA|%') into ok, falhas from regexp_split_to_table(trim(o), E'\n') l;
  raise exception E'RELATORIO ok=% falhas=%\n%', ok, falhas, o;
end $teste$;
rollback;
