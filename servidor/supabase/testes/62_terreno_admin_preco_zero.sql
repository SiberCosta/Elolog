-- Teste 62: pagamento no terreno só pela função registar_pagamento_terreno, sem INSERT direto em pagamentos (20261216900000);
-- funções de administração pelos papéis da plataforma (20261216910000, AUD-026 parte 2);
-- preço 0 € só pela plataforma (20261216920000, AUD-010, decisão do Siber 16/12 20:11).
-- Usa os dados sintéticos (EL-TESTE-0001, 120 €). Corre numa transação que termina com raise exception: nada fica gravado.
begin;
do $teste$
declare
  ea  constant uuid := 'b0000000-0000-4000-8000-000000000001';
  aa  constant uuid := 'e0000000-0000-4000-8000-000000000001';  -- admin da empresa
  oa  constant uuid := 'e0000000-0000-4000-8000-000000000002';  -- operador da empresa
  ta  constant uuid := 'e0000000-0000-4000-8000-000000000004';  -- operador de terreno
  fa  constant uuid := 'e0000000-0000-4000-8000-000000000005';  -- financeiro
  pa  constant uuid := 'a0000000-0000-4000-8000-000000000001';  -- admin da plataforma
  po  constant uuid := 'a0000000-0000-4000-8000-000000000071';  -- operador da plataforma
  pq  constant uuid := 'a0000000-0000-4000-8000-000000000072';  -- apoio da plataforma
  k1  constant uuid := '62000000-0000-4000-8000-000000000001';
  en encomendas; ez encomendas; o text := ''; ok int := 0; falhas int := 0; r record; n int;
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
  insert into encomendas (codigo, empresa_id, cliente_nome, origem, destino, quantidade, preco_total, estado)
    values ('T62-PRECO', ea, 'Cliente Preço 62', 'Lisboa', 'São Tomé', 1, 50, 'recolha') returning * into ez;
  insert into auth.users (id, email) values (po, 'operador62@teste.invalid'), (pq, 'apoio62@teste.invalid');
  insert into administradores_plataforma (user_id, nome, email, papel, ativo) values
    (po, 'Operador 62', 'operador62@teste.invalid', 'operador', true), (pq, 'Apoio 62', 'apoio62@teste.invalid', 'apoio', true);
  delete from sessoes_empresa where user_id in (fa, oa, ta);
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (fa, ea, now() + interval '1 hour'), (oa, ea, now() + interval '1 hour'), (ta, ea, now() + interval '1 hour');
  update funcionarios set permissoes = array_append(coalesce(permissoes, '{}'), 'confirm_field_prepayment') where id = ta;

  for r in select x from (values
    -- terreno
    (pg_temp.t('1 operador de terreno regista 20 € em numerário (fica pendente)', ta,
       format($$select x from registar_pagamento_terreno(%L, 20, 'Numerário', null, %L) x where x->>'estado' = 'pendente' and x->>'repetido' = 'false'$$, en.id, k1), 'linhas=1')),
    (pg_temp.t('2 o mesmo pedido repetido não duplica', ta,
       format($$select x from registar_pagamento_terreno(%L, 20, 'Numerário', null, %L) x where x->>'repetido' = 'true'$$, en.id, k1), 'linhas=1')),
    (pg_temp.t('3 MB WAY sem referência é recusado', ta, format($$select registar_pagamento_terreno(%L, 10, 'MB WAY')$$, en.id), 'erro:referência')),
    (pg_temp.t('4 valor acima do que falta é recusado', ta, format($$select registar_pagamento_terreno(%L, 500, 'Numerário')$$, en.id), 'erro:numerário de terreno por confirmar')),  -- desde 20261216930000 a frase indica o pendente
    (pg_temp.t('5 operador da empresa sem o papel não regista', oa, format($$select registar_pagamento_terreno(%L, 10, 'Numerário')$$, en.id), 'erro:Sem permissão')),
    (pg_temp.t('6 financeiro regista o total em falta (fica pago; desde 20261216930000 descontado o numerário pendente: 100)', fa,
       format($$select x from registar_pagamento_terreno(%L, null, 'Numerário') x where x->>'estado' = 'pago' and (x->>'valor')::numeric = 100$$, en.id), 'linhas=1')),
    (pg_temp.t('7 financeiro já não cria pagamentos por INSERT direto', fa,
       format($$insert into pagamentos (empresa_id, encomenda_id, tipo, valor, estado, metodo, registado_por) values (%L, %L, 'prestacao', 1, 'pago', 'Numerário', %L)$$, ea, en.id, fa),
       'erro:permission denied')),
    (pg_temp.t('8 operador de terreno também não', ta,
       format($$insert into pagamentos (empresa_id, encomenda_id, tipo, valor, estado, metodo, numerario_terreno, registado_por) values (%L, %L, 'prestacao', 1, 'pendente', 'Numerário', true, %L)$$, ea, en.id, ta),
       'erro:permission denied')),
    -- funções de administração
    (pg_temp.t('9 operador da plataforma não decide tarifas', po, $$select tarifa_decidir(gen_random_uuid(), 'aprovar', 'Teste 62 operador')$$, 'erro:Só a administração Elolog decide sobre tarifas')),
    (pg_temp.t('10 operador da plataforma não aprova empresas', po, $$select decidir_empresa(gen_random_uuid(), true, 'Teste 62 operador')$$, 'erro:Apenas a administração')),
    (pg_temp.t('11 operador da plataforma marca comprovativos de encomendas diretas', po, $$select admin_comprovativo_visto(gen_random_uuid())$$, 'ok')),
    (pg_temp.t('12 apoio da plataforma não', pq, $$select admin_comprovativo_visto(gen_random_uuid())$$, 'erro:Apenas a administração')),
    (pg_temp.t('13 as 13 funções usam os papéis', null,
       $$select 1 from pg_proc where pronamespace = 'public'::regnamespace and prosrc like '%e_admin_plataforma_papel(%' and proname in ('autorizar_preco_abaixo_custo','confirmar_pagamento_subscricao','decidir_empresa','espaco_definir_acordado','guardar_recomendacao_pesos','suplemento_decidir','tarifa_decidir','veiculo_decidir','viatura_nova_versao','admin_comprovativo_visto','admin_corrigir_encomenda_direta','admin_encomenda_direta','admin_registar_pedido') having count(*) = 13$$,
       'linhas=1', 'postgres')),
    (pg_temp.t('14 criar_encomenda_direta continua a recusar a administração (não mudou)', null,
       $$select 1 from pg_proc where proname = 'criar_encomenda_direta' and prosrc like '%private.e_admin_plataforma()%'$$, 'linhas=1', 'postgres')),
    -- preço 0 € (pelo gatilho; a função de alterar preço e as políticas aplicam-se por cima)
    (pg_temp.t('15 admin da empresa não põe o preço a 0 €', aa,
       format($$update encomendas set preco_total = 0 where id = %L and set_config('elolog.alterar_preco', 'sim', true) = 'sim'$$, ez.id), 'erro:maior que 0', 'postgres')),
    (pg_temp.t('16 admin da empresa não cria encomenda a 0 €', aa,
       format($$insert into encomendas (codigo, empresa_id, cliente_nome, origem, destino, quantidade, preco_total, estado) values ('T62-ZERO', %L, 'Cliente 62', 'Lisboa', 'São Tomé', 1, 0, 'recolha')$$, ea),
       'erro:maior que 0', 'postgres')),
    (pg_temp.t('17 apoio da plataforma também não', pq,
       format($$update encomendas set preco_total = 0 where id = %L and set_config('elolog.alterar_preco', 'sim', true) = 'sim'$$, ez.id), 'erro:maior que 0', 'postgres')),
    (pg_temp.t('18 operador da plataforma pode pôr a 0 €', po,
       format($$update encomendas set preco_total = 0 where id = %L and set_config('elolog.alterar_preco', 'sim', true) = 'sim'$$, ez.id), 'ok', 'postgres')),
    (pg_temp.t('19 sem sessão (serviços) não muda nada', null,
       format($$insert into encomendas (codigo, empresa_id, cliente_nome, origem, destino, quantidade, preco_total, estado) values ('T62-SERV', %L, 'Cliente 62', 'Lisboa', 'São Tomé', 1, 0, 'recolha')$$, ea),
       'ok', 'postgres'))
  ) v(x) loop
    o := o || E'\n' || r.x; if r.x like 'OK|%' then ok := ok + 1; else falhas := falhas + 1; end if;
  end loop;
  -- 20–22: efeitos
  select count(*) into n from pagamentos where encomenda_id = en.id and numerario_terreno and estado = 'pendente' and valor = 20 and registado_por = ta;
  o := o || E'\n20 pagamento de terreno pendente e só um: ' || n; if n = 1 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  select count(*) into n from pagamentos where encomenda_id = en.id and numerario_terreno and estado = 'pago' and valor = 100 and pago_em is not null;
  o := o || E'\n21 pagamento do escritório pago: ' || n; if n = 1 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  select preco_total into r from encomendas where id = ez.id;
  o := o || E'\n22 preço final da encomenda T62-PRECO: ' || r.preco_total; if r.preco_total = 0 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $teste$;
rollback;
