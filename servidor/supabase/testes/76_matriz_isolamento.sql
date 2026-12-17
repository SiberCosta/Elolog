-- Teste 76: matriz de isolamento entre contas (auditoria técnica de 17/12/2026, docs/audit/03-SUPABASE-RLS.md, AUD-020).
-- Percorre TODAS as tabelas de public pelo catálogo (não uma lista fixa): uma tabela nova fica coberta sem mexer neste teste.
--  · 5 papéis da empresa B (admin_empresa, operador, operador_terreno, armazem, financeiro) não leem linhas da empresa A
--    (colunas empresa_id e encomenda_id) e não alteram nem apagam linhas da empresa A;
--  · o cliente 2 não lê linhas do cliente 1 (colunas cliente_id e encomenda_id);
--  · o anónimo não lê nenhuma tabela de public;
--  · as funções do servidor (RPC) recusam a empresa B e o cliente 2 sobre a encomenda da empresa A / do cliente 1.
-- Controlos positivos garantem que as sessões funcionam (senão «não vê nada» passava sem provar nada).
-- Exceções documentadas: viagens_maritimas publicadas (calendário público) e encomendas_diretas (pedidos abertos a prestadores).
-- Usa os dados sintéticos (supabase/testes-dados.sql). Termina com raise exception: nada fica gravado.
begin;
do $teste$
declare
  ea constant uuid := 'b0000000-0000-4000-8000-000000000001';   -- empresa de teste (A)
  eb constant uuid := 'b0000000-0000-4000-8000-000000000076';   -- empresa B (criada aqui)
  fa constant uuid := 'e0000000-0000-4000-8000-000000000005';   -- financeiro da empresa A
  c1 constant uuid := 'c0000000-0000-4000-8000-000000000001';   -- cliente dono de EL-TESTE-0001
  c2 constant uuid := 'c0000000-0000-4000-8000-000000000076';   -- outro cliente (criado aqui)
  papeis constant text[] := array['admin_empresa', 'operador', 'operador_terreno', 'armazem', 'financeiro'];
  ub uuid[] := array['e0000000-0000-4000-8000-000000000761', 'e0000000-0000-4000-8000-000000000762', 'e0000000-0000-4000-8000-000000000763',
                     'e0000000-0000-4000-8000-000000000764', 'e0000000-0000-4000-8000-000000000765']::uuid[];
  excluir constant text[] := array['encomendas_diretas'];
  en encomendas; v_plano uuid; r record; i int; n bigint; res text; o text := ''; ok int := 0; falhas int := 0;
  fugas text; tabs int; extra text;
begin
  -- t(nome, utilizador, sql, esperado[, papel]): esperado = 'nada' (0 linhas ou erro), 'erro', 'linhas=N',
  -- 'sem_efeito' (0 linhas alteradas ou erro; desfaz sempre), 'vazio' (resultado nulo ou erro).
  execute $f$ create function pg_temp.t(p_nome text, p_user uuid, p_sql text, p_esperado text, p_papel text default 'authenticated')
  returns text language plpgsql as $b$ declare v_n bigint; v_v text; v_ok boolean := false; v_det text := ''; begin
    perform set_config('request.jwt.claims', case when p_user is null then '{}' else json_build_object('sub', p_user, 'role', p_papel, 'aal', 'aal2')::text end, true);
    execute format('set local role %I', p_papel);
    begin
      if p_esperado = 'erro' then execute p_sql; v_det := 'devia ter falhado';
      elsif p_esperado = 'nada' then execute 'select count(*) from (' || p_sql || ') q' into v_n; v_ok := v_n = 0; v_det := 'linhas=' || v_n;
      elsif p_esperado like 'linhas=%' then execute 'select count(*) from (' || p_sql || ') q' into v_n; v_ok := v_n = substr(p_esperado, 8)::bigint; v_det := 'linhas=' || v_n;
      elsif p_esperado = 'vazio' then execute p_sql into v_v; v_ok := v_v is null; v_det := 'devolveu ' || left(coalesce(v_v, 'null'), 60);
      elsif p_esperado = 'sem_efeito' then execute p_sql; get diagnostics v_n = row_count; raise exception 'SEM_EFEITO:%', v_n;
      else execute p_sql; v_ok := true; end if;
    exception when others then
      if sqlerrm like 'SEM_EFEITO:%' then v_ok := sqlerrm = 'SEM_EFEITO:0'; v_det := 'alteradas=' || substr(sqlerrm, 12);
      else v_ok := p_esperado in ('erro', 'nada', 'sem_efeito', 'vazio'); v_det := left(sqlerrm, 100); end if;
    end;
    reset role; perform set_config('request.jwt.claims', '', true);
    return case when v_ok then 'OK' else 'FALHA' end || '|' || p_nome || ' (' || v_det || ')'; end $b$ $f$;

  select * into en from encomendas where codigo = 'EL-TESTE-0001';
  if en.id is null or en.empresa_id <> ea or en.cliente_id <> c1 then raise exception 'RELATORIO sem a encomenda de teste esperada'; end if;

  -- Preparação (como administrador da base de dados): empresa B com um funcionário por papel, sessões válidas, 2.º cliente,
  -- e mais dados da empresa A (pagamento e aviso) para haver linhas a proteger.
  insert into auth.users (id, email) select ub[k], 'isolamento' || k || '@b76-teste.invalid' from generate_subscripts(ub, 1) k;
  insert into auth.users (id, email) values (c2, 'cliente76@teste.invalid');
  insert into empresas (id, nome, nif, email, estado, aprovada_em) values (eb, 'Empresa B (teste 76)', '999999976', 'b@b76-teste.invalid', 'aprovada', now());
  select id into v_plano from planos where nome = 'Básico';
  insert into subscricoes (empresa_id, plano_id, estado, valor) values (eb, v_plano, 'ativa', 0);
  insert into funcionarios (id, empresa_id, nome, email, papel)
    select ub[k], eb, 'Funcionário B ' || k, 'isolamento' || k || '@b76-teste.invalid', papeis[k]::papel_funcionario from generate_subscripts(ub, 1) k;
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) select ub[k], eb, now() + interval '1 hour' from generate_subscripts(ub, 1) k;
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (fa, ea, now() + interval '1 hour') on conflict do nothing;
  insert into clientes (id, nome, email) values (c2, 'Cliente Dois', 'cliente76@teste.invalid');
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, pago_em, referencia)
    values (ea, en.id, c1, 'prestacao', 10, 'pago', 'numerario', now(), 'REF-76');
  insert into notificacoes (user_id, empresa_id, tipo, titulo, corpo) values (fa, ea, 'encomenda_cancelada', 'Aviso da empresa A (teste 76)', 'teste');

  -- C0 · controlos positivos (as sessões funcionam)
  for res in select x from (values
    (pg_temp.t('C0a admin B vê os 5 funcionários de B', ub[1], format('select 1 from funcionarios where empresa_id = %L', eb), 'linhas=5')),
    (pg_temp.t('C0b financeiro A vê o pagamento da sua encomenda', fa, format('select 1 from pagamentos where referencia = %L', 'REF-76'), 'linhas=1')),
    (pg_temp.t('C0c cliente 1 vê a sua encomenda', c1, format('select 1 from encomendas where id = %L', en.id), 'linhas=1'))
  ) v(x) loop
    o := o || E'\n' || res; if res like 'OK|%' then ok := ok + 1; else falhas := falhas + 1; end if;
  end loop;

  -- C1 · leitura por empresa_id: 5 papéis de B × todas as tabelas com linhas da empresa A
  fugas := ''; tabs := 0;
  for r in select c.relname from pg_class c join pg_attribute a on a.attrelid = c.oid and a.attname = 'empresa_id' and not a.attisdropped
            where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') and not (c.relname = any (excluir)) order by 1 loop
    extra := case when r.relname = 'viagens_maritimas' then ' and not publicada' else '' end;
    execute format('select count(*) from public.%I where empresa_id = %L', r.relname, ea) || extra into n;
    continue when n = 0;
    tabs := tabs + 1;
    for i in 1 .. 5 loop
      res := pg_temp.t(r.relname || '/' || papeis[i], ub[i], format('select 1 from public.%I where empresa_id = %L', r.relname, ea) || extra, 'nada');
      if res not like 'OK|%' then fugas := fugas || ' ' || res; end if;
    end loop;
  end loop;
  o := o || E'\nC1 leitura por empresa_id: ' || tabs || ' tabelas × 5 papéis' || coalesce(nullif(fugas, ''), ', 0 fugas');
  if fugas = '' and tabs >= 4 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;

  -- C2 · leitura por encomenda_id: 5 papéis de B × tabelas com linhas da encomenda da empresa A (inclui tabelas sem empresa_id)
  fugas := ''; tabs := 0;
  for r in select c.relname from pg_class c join pg_attribute a on a.attrelid = c.oid and a.attname = 'encomenda_id' and not a.attisdropped
                                and a.atttypid = 'uuid'::regtype
            where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') and not (c.relname = any (excluir)) order by 1 loop
    execute format('select count(*) from public.%I where encomenda_id = %L', r.relname, en.id) into n;
    continue when n = 0;
    tabs := tabs + 1;
    for i in 1 .. 5 loop
      res := pg_temp.t(r.relname || '/' || papeis[i], ub[i], format('select 1 from public.%I where encomenda_id = %L', r.relname, en.id), 'nada');
      if res not like 'OK|%' then fugas := fugas || ' ' || res; end if;
    end loop;
  end loop;
  o := o || E'\nC2 leitura por encomenda_id: ' || tabs || ' tabelas × 5 papéis' || coalesce(nullif(fugas, ''), ', 0 fugas');
  if fugas = '' and tabs >= 2 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;

  -- C3 · escrita: admin_empresa, operador e financeiro de B não alteram nem apagam linhas da empresa A (0 linhas ou recusa)
  fugas := ''; tabs := 0;
  for r in select c.relname from pg_class c join pg_attribute a on a.attrelid = c.oid and a.attname = 'empresa_id' and not a.attisdropped
            where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') order by 1 loop
    execute format('select count(*) from public.%I where empresa_id = %L', r.relname, ea) into n;
    continue when n = 0;
    tabs := tabs + 1;
    foreach i in array array[1, 2, 5] loop
      res := pg_temp.t('update ' || r.relname || '/' || papeis[i], ub[i], format('update public.%I set empresa_id = empresa_id where empresa_id = %L', r.relname, ea), 'sem_efeito');
      if res not like 'OK|%' then fugas := fugas || ' ' || res; end if;
      res := pg_temp.t('delete ' || r.relname || '/' || papeis[i], ub[i], format('delete from public.%I where empresa_id = %L', r.relname, ea), 'sem_efeito');
      if res not like 'OK|%' then fugas := fugas || ' ' || res; end if;
    end loop;
  end loop;
  o := o || E'\nC3 escrita na empresa A: ' || tabs || ' tabelas × 3 papéis × (update, delete)' || coalesce(nullif(fugas, ''), ', 0 fugas');
  if fugas = '' and tabs >= 4 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;

  -- C4 · cliente 2 não lê linhas do cliente 1 (cliente_id)
  fugas := ''; tabs := 0;
  for r in select c.relname from pg_class c join pg_attribute a on a.attrelid = c.oid and a.attname = 'cliente_id' and not a.attisdropped
            where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') order by 1 loop
    execute format('select count(*) from public.%I where cliente_id::text = %L', r.relname, c1) into n;
    continue when n = 0;
    tabs := tabs + 1;
    res := pg_temp.t(r.relname, c2, format('select 1 from public.%I where cliente_id::text = %L', r.relname, c1), 'nada');
    if res not like 'OK|%' then fugas := fugas || ' ' || res; end if;
  end loop;
  o := o || E'\nC4 cliente 2 × linhas do cliente 1: ' || tabs || ' tabelas' || coalesce(nullif(fugas, ''), ', 0 fugas');
  if fugas = '' and tabs >= 2 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;

  -- C5 · cliente 2 não lê linhas da encomenda do cliente 1 (encomenda_id)
  fugas := ''; tabs := 0;
  for r in select c.relname from pg_class c join pg_attribute a on a.attrelid = c.oid and a.attname = 'encomenda_id' and not a.attisdropped
            where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') order by 1 loop
    execute format('select count(*) from public.%I where encomenda_id::text = %L', r.relname, en.id) into n;
    continue when n = 0;
    tabs := tabs + 1;
    res := pg_temp.t(r.relname, c2, format('select 1 from public.%I where encomenda_id::text = %L', r.relname, en.id), 'nada');
    if res not like 'OK|%' then fugas := fugas || ' ' || res; end if;
  end loop;
  o := o || E'\nC5 cliente 2 × encomenda do cliente 1: ' || tabs || ' tabelas' || coalesce(nullif(fugas, ''), ', 0 fugas');
  if fugas = '' and tabs >= 2 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;

  -- C6 · anónimo: nenhuma tabela de public devolve linhas
  fugas := ''; tabs := 0;
  for r in select c.relname from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p', 'v', 'm') order by 1 loop
    tabs := tabs + 1;
    res := pg_temp.t(r.relname, null, format('select 1 from public.%I', r.relname), 'nada', 'anon');
    if res not like 'OK|%' then fugas := fugas || ' ' || res; end if;
  end loop;
  o := o || E'\nC6 anónimo: ' || tabs || ' tabelas e vistas' || coalesce(nullif(fugas, ''), ', 0 fugas');
  if fugas = '' and tabs >= 50 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;

  -- C7–C12 · funções do servidor sobre a encomenda da empresa A / do cliente 1
  for res in select x from (values
    (pg_temp.t('C7 admin B não cancela a encomenda A', ub[1], format($$select public.cancelar_encomenda(%L, 'teste de isolamento 76', 0)$$, en.id), 'erro')),
    (pg_temp.t('C8 financeiro B não regista pagamento na encomenda A', ub[5], format($$select public.registar_pagamento(%L, 1, 'numerario', 'REF-B76')$$, en.id), 'erro')),
    (pg_temp.t('C9 operador B não avança a encomenda A', ub[2], format($$select public.avancar_encomenda(%L, 'cancelada', 'teste 76')$$, en.id), 'erro')),
    (pg_temp.t('C10 admin B não lê a ficha da encomenda A', ub[1], format($$select public.encomenda_ficha(%L)::text$$, en.codigo), 'vazio')),
    (pg_temp.t('C11 cliente 2 não lê a ficha da encomenda do cliente 1', c2, format($$select public.encomenda_ficha(%L)::text$$, en.codigo), 'vazio')),
    (pg_temp.t('C12 cliente 2 não escolhe o plano de prestações da encomenda do cliente 1', c2, format($$select public.escolher_plano_prestacoes(%L, 2)$$, en.codigo), 'erro'))
  ) v(x) loop
    o := o || E'\n' || res; if res like 'OK|%' then ok := ok + 1; else falhas := falhas + 1; end if;
  end loop;

  -- C13 · nada da empresa A mudou com as tentativas da empresa B
  select count(*) into n from pagamentos where empresa_id = ea and referencia in ('REF-76', 'REF-B76');
  select count(*) + n into n from encomendas where id = en.id and estado = en.estado;
  o := o || E'\nC13 dados da empresa A intactos: ' || n || ' de 2';
  if n = 2 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;

  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $teste$;
rollback;
