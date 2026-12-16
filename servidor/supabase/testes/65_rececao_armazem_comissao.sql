-- Teste 65: migração 20261216950000 (auditoria 16/12). AUD-034: a receção no armazém exige um armazém ativo da empresa
-- quando ela tem armazéns ativos; AUD-035: a comissão congelada é lançada mesmo que a regra seja desligada depois da aceitação
-- (o caso completo está no teste 46, INT-31g); AUD-036: regras de comissão só 'incluida'.
-- Usa os dados sintéticos (EL-TESTE-0001). Corre numa transação que termina com raise exception: nada fica gravado.
begin;
do $teste$
declare
  ea  constant uuid := 'b0000000-0000-4000-8000-000000000001';
  eb  constant uuid := '65000000-0000-4000-8000-0000000000b0';
  aa  constant uuid := 'e0000000-0000-4000-8000-000000000003';  -- funcionário com papel armazém
  a1  constant uuid := '65000000-0000-4000-8000-000000000001';  -- armazém ativo da empresa
  a2  constant uuid := '65000000-0000-4000-8000-000000000002';  -- armazém inativo da empresa
  a3  constant uuid := '65000000-0000-4000-8000-000000000003';  -- armazém de outra empresa
  en encomendas; o text := ''; ok int := 0; falhas int := 0; r record; q text;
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
  delete from sessoes_empresa where user_id = aa;
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (aa, ea, now() + interval '1 hour');
  q := format($$select encomenda_rececao_armazem(%L, coalesce(%s, 1), true, 'Teste 65', null, %%s)$$, en.id, coalesce(en.quantidade::text, 'null'));

  -- 1. sem armazéns ativos na empresa, a receção sem armazém continua aceite
  update armazens set ativo = false where empresa_id = ea;
  o := o || pg_temp.t('1 empresa sem armazéns ativos: receção sem armazém aceite', aa, format(q, 'null'), 'ok') || E'\n';

  insert into empresas (id, nome, nif, email, estado, aprovada_em) values (eb, 'Empresa B (teste 65)', '999999965', 'b@b65-teste.invalid', 'aprovada', now());
  insert into armazens (id, empresa_id, nome, ativo) values (a1, ea, 'Armazém ativo (teste 65)', true), (a2, ea, 'Armazém inativo (teste 65)', false),
    (a3, eb, 'Armazém de outra empresa (teste 65)', true);

  for r in select x from (values
    (pg_temp.t('2 empresa com armazém ativo: receção sem armazém recusada', aa, format(q, 'null'), 'erro:Escolha o armazém')),
    (pg_temp.t('3 armazém de outra empresa recusado', aa, format(q, quote_literal(a3)), 'erro:não é um armazém ativo')),
    (pg_temp.t('4 armazém inativo recusado', aa, format(q, quote_literal(a2)), 'erro:não é um armazém ativo')),
    (pg_temp.t('5 armazém ativo da empresa aceite', aa, format(q, quote_literal(a1)), 'ok')),
    (pg_temp.t('6 receção gravada no armazém escolhido', null,
       format($$select 1 from recibos_armazem where encomenda_id = %L and armazem_id = %L$$, en.id, a1), 'linhas=1', 'postgres')),
    (pg_temp.t('7 regra de comissão «separada» recusada', null,
       $$select 1 from pg_constraint where conname = 'regras_comissao_apresentacao' and pg_get_constraintdef(oid) not like '%separada%'$$, 'linhas=1', 'postgres')),
    (pg_temp.t('8 comissao_lancar já não exige a regra ativa', null,
       $$select 1 from pg_proc where oid = 'private.comissao_lancar(uuid, uuid)'::regprocedure and prosrc not like '%r.ativa%'$$, 'linhas=1', 'postgres')),
    (pg_temp.t('9 anon sem execução da receção', null,
       $$select 1 where not has_function_privilege('anon', 'public.encomenda_rececao_armazem(uuid, integer, boolean, text, text, uuid)', 'execute')$$, 'linhas=1', 'postgres'))
  ) v(x) loop o := o || r.x || E'\n'; end loop;

  select count(*) filter (where l like 'OK|%'), count(*) filter (where l like 'FALHA|%') into ok, falhas from regexp_split_to_table(trim(o), E'\n') l;
  raise exception E'RELATORIO ok=% falhas=%\n%', ok, falhas, o;
end $teste$;
rollback;
