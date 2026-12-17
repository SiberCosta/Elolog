-- Teste 57: isolamento dos dados financeiros entre prestadores e entre clientes (auditoria de 16/12/2026, fase 0, AUD-020).
-- Usa os dados sintéticos (empresa de teste + EL-TESTE-0001 do cliente de teste) e cria uma 2.ª empresa e um 2.º cliente.
-- Corre numa transação que termina com raise exception: nada fica gravado. Complementa o teste 02 (funcionários, segredos, tarifas).
begin;
do $teste$
declare
  ea  constant uuid := 'b0000000-0000-4000-8000-000000000001'; eb constant uuid := 'b0000000-0000-4000-8000-000000000009';
  fa  constant uuid := 'e0000000-0000-4000-8000-000000000005';  -- financeiro da empresa de teste (A)
  fb  constant uuid := 'e0000000-0000-4000-8000-000000000091';  -- financeiro da empresa B
  ab  constant uuid := 'e0000000-0000-4000-8000-000000000092';  -- administrador da empresa B
  c1  constant uuid := 'c0000000-0000-4000-8000-000000000001';  -- cliente dono de EL-TESTE-0001
  c2  constant uuid := 'c0000000-0000-4000-8000-000000000002';  -- outro cliente
  en encomendas; v_plano uuid; o text := ''; ok int := 0; falhas int := 0; r record; n int;
begin
  execute $f$ create function pg_temp.t(p_nome text, p_user uuid, p_sql text, p_esperado text, p_papel text default 'authenticated')
  returns text language plpgsql as $b$ declare v_n bigint; v_ok boolean := false; v_det text := ''; begin
    perform set_config('request.jwt.claims', case when p_user is null then '{}' else json_build_object('sub', p_user, 'role', p_papel, 'aal', 'aal2')::text end, true);
    execute format('set local role %I', p_papel);
    begin
      if p_esperado = 'erro' then execute p_sql; v_det := 'devia ter falhado';
      elsif p_esperado = 'nada' then execute 'select count(*) from (' || p_sql || ') q' into v_n; v_ok := v_n = 0; v_det := 'linhas=' || v_n;
      elsif p_esperado like 'linhas=%' then execute 'select count(*) from (' || p_sql || ') q' into v_n; v_ok := v_n = substr(p_esperado, 8)::bigint; v_det := 'linhas=' || v_n;
      else execute p_sql; v_ok := true; end if;
    exception when others then v_ok := p_esperado in ('erro', 'nada'); v_det := left(sqlerrm, 120); end;
    reset role; perform set_config('request.jwt.claims', '', true);
    return case when v_ok then 'OK' else 'FALHA' end || '|' || p_nome || ' (' || v_det || ')'; end $b$ $f$;

  select * into en from encomendas where codigo = 'EL-TESTE-0001';
  if en.id is null then raise exception 'RELATORIO sem encomenda de teste'; end if;
  -- preparação (como administrador da base de dados)
  insert into auth.users (id, email) values (fb, 'financeiro@b-teste.invalid'), (ab, 'admin@b-teste.invalid'), (c2, 'cliente2@teste.invalid');
  insert into empresas (id, nome, nif, email, estado, aprovada_em) values (eb, 'Empresa B (teste 57)', '999999998', 'b@b-teste.invalid', 'aprovada', now());
  select id into v_plano from planos where nome = 'Básico';
  insert into subscricoes (empresa_id, plano_id, estado, valor) values (eb, v_plano, 'ativa', 0);
  insert into funcionarios (id, empresa_id, nome, email, papel) values (fb, eb, 'Financeiro B', 'financeiro@b-teste.invalid', 'financeiro'),
    (ab, eb, 'Admin B', 'admin@b-teste.invalid', 'admin_empresa');
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (fa, ea, now() + interval '1 hour'), (fb, eb, now() + interval '1 hour'), (ab, eb, now() + interval '1 hour');
  insert into clientes (id, nome, email) values (c2, 'Outro Cliente', 'cliente2@teste.invalid');
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, pago_em, referencia)
    values (ea, en.id, c1, 'prestacao', 50, 'pago', 'numerario', now(), 'REF-57');

  for r in select x from (values
    (pg_temp.t('1 financeiro A vê o pagamento da sua encomenda', fa, format('select * from pagamentos where encomenda_id = %L', en.id), 'linhas=1')),
    (pg_temp.t('2 financeiro B não vê pagamentos da empresa A', fb, format('select * from pagamentos where empresa_id = %L', ea), 'nada')),
    (pg_temp.t('3 admin B não vê encomendas da empresa A', ab, format('select id, codigo from encomendas where empresa_id = %L', ea), 'nada')),
    (pg_temp.t('4 admin B não vê o histórico da encomenda A', ab, format('select * from encomenda_historico where encomenda_id = %L', en.id), 'nada')),
    (pg_temp.t('5 cliente vê a sua encomenda', c1, format('select id, codigo from encomendas where id = %L', en.id), 'linhas=1')),
    (pg_temp.t('6 cliente vê o seu pagamento', c1, format('select * from pagamentos where encomenda_id = %L', en.id), 'linhas=1')),
    (pg_temp.t('7 outro cliente não vê a encomenda', c2, 'select id, codigo from encomendas', 'nada')),
    (pg_temp.t('8 outro cliente não vê o pagamento', c2, 'select * from pagamentos', 'nada')),
    (pg_temp.t('9 financeiro B não regista pagamento na empresa A', fb,
       format($$insert into pagamentos (empresa_id, encomenda_id, tipo, valor, estado, metodo) values (%L, %L, 'prestacao', 1, 'pago', 'numerario')$$, ea, en.id), 'erro')),
    (pg_temp.t('10 financeiro B tenta alterar o pagamento da empresa A', fb, $$update pagamentos set referencia = 'ALTERADO-B' where referencia = 'REF-57'$$, 'erro')),  -- desde 20261216940000 sem UPDATE para utilizadores
    (pg_temp.t('11 anónimo não lê pagamentos', null, 'select * from pagamentos', 'nada', 'anon')),
    (pg_temp.t('12 anónimo não lê encomendas', null, 'select id, codigo from encomendas', 'nada', 'anon')),
    (pg_temp.t('13 financeiro B não lê o livro de comissões', fb, 'select * from comissao_lancamentos', 'nada')),
    (pg_temp.t('14 cliente não lê regras de comissão', c1, 'select * from regras_comissao', 'nada')),
    (pg_temp.t('15 financeiro B não lê a configuração de pagamentos', fb, 'select * from empresa_pagamentos_config', 'nada'))
  ) v(x) loop
    o := o || E'\n' || r.x; if r.x like 'OK|%' then ok := ok + 1; else falhas := falhas + 1; end if;
  end loop;
  -- 10b: a tentativa do financeiro B não alterou nada
  select count(*) into n from pagamentos where referencia = 'ALTERADO-B';
  o := o || E'\n10b pagamento da empresa A intacto: alterados=' || n;
  if n = 0 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $teste$;
rollback;
