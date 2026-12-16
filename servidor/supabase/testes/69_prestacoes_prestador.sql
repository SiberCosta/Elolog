-- Teste 69: migração 20261217000000 (D2 / AUD-013; decisões do Siber 16/12 23:09 e 23:13). Prestações 2/3/4/6 com percentagens e
-- prazos do prestador, plano congelado na encomenda e escolhido pelo cliente; depois do 1.º pagamento só admin/financeiro mudam.
-- Encomendas próprias do teste (EL-T69-*). Corre numa transação que termina com raise exception: nada fica gravado.
begin;
do $teste$
declare
  ea  constant uuid := 'b0000000-0000-4000-8000-000000000001';
  cli constant uuid := 'c0000000-0000-4000-8000-000000000001';
  aa  constant uuid := 'e0000000-0000-4000-8000-000000000001';  -- admin da empresa
  oa  constant uuid := 'e0000000-0000-4000-8000-000000000002';  -- operador
  fa  constant uuid := 'e0000000-0000-4000-8000-000000000005';  -- financeiro
  pa  constant uuid := 'a0000000-0000-4000-8000-000000000001';  -- admin da plataforma
  outro uuid := gen_random_uuid();
  ka uuid := gen_random_uuid(); kc uuid := gen_random_uuid();
  v1 constant text := '{"2": [{"pct": 50, "dias": 0}, {"pct": 50, "dias": 30}], "3": [{"pct": 40, "dias": 0}, {"pct": 30, "dias": 30}, {"pct": 30, "dias": 60}]}';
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
    (ka, 'EL-T69-A', ea, cli, 'Cliente Teste', 'Lisboa', 'São Tomé', 1, 120, 'recolha', 'EUR', '{}'),
    (kc, 'EL-T69-C', ea, cli, 'Cliente Teste', 'Lisboa', 'São Tomé', 1, 120, 'cancelada', 'EUR', '{}');
  set local session_replication_role = origin;
  delete from sessoes_empresa where user_id in (aa, oa, fa);
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (aa, ea, now() + interval '1 hour'), (oa, ea, now() + interval '1 hour'),
    (fa, ea, now() + interval '1 hour');

  for r in select x from (values
    (pg_temp.t('1 sem condição registada: opções gerais 2/3/4/6 com 1.ª ≥ 25 %', cli,
       format($$select 1 where (select o ->> 'origem' = 'geral' and jsonb_array_length(o -> 'opcoes') = 4
                   and (o -> 'opcoes' -> 3 -> 'prestacoes' -> 0 ->> 'pct')::numeric = 25 and (o -> 'opcoes' -> 3 -> 'prestacoes' -> 5 ->> 'valor')::numeric = 18
                 from opcoes_prestacoes(%L) o)$$, 'EL-T69-A'), 'linhas=1')),
    (pg_temp.t('2 operador não define condições', oa, format($$select guardar_condicao_pagamento(%L, 'Condição da empresa')$$, v1), 'erro:Só o administrador da empresa ou o financeiro')),
    (pg_temp.t('3 soma diferente de 100 é recusada', aa,
       $$select guardar_condicao_pagamento('{"2": [{"pct": 50, "dias": 0}, {"pct": 40, "dias": 30}]}', 'Condição da empresa')$$, 'erro:somar 100')),
    (pg_temp.t('4 cinco prestações são recusadas', aa,
       $$select guardar_condicao_pagamento('{"5": [{"pct": 20, "dias": 0}, {"pct": 20, "dias": 1}, {"pct": 20, "dias": 2}, {"pct": 20, "dias": 3}, {"pct": 20, "dias": 4}]}', 'Condição da empresa')$$, 'erro:2, 3, 4 ou 6')),
    (pg_temp.t('5 1.ª prestação abaixo de 25 % é recusada', aa,
       $$select guardar_condicao_pagamento('{"2": [{"pct": 20, "dias": 0}, {"pct": 80, "dias": 30}]}', 'Condição da empresa')$$, 'erro:pelo menos 25')),
    (pg_temp.t('6 dias fora de ordem são recusados', aa,
       $$select guardar_condicao_pagamento('{"3": [{"pct": 40, "dias": 0}, {"pct": 30, "dias": 60}, {"pct": 30, "dias": 30}]}', 'Condição da empresa')$$, 'erro:os dias começam em 0')),
    (pg_temp.t('7 mais de 365 dias é recusado', aa,
       $$select guardar_condicao_pagamento('{"2": [{"pct": 50, "dias": 0}, {"pct": 50, "dias": 400}]}', 'Condição da empresa')$$, 'erro:não passam de 365')),
    (pg_temp.t('8 sem motivo é recusado', aa, format($$select guardar_condicao_pagamento(%L, 'x')$$, v1), 'erro:motivo')),
    (pg_temp.t('9 administrador guarda a versão 1 (2 e 3 prestações)', aa,
       format($$select 1 where (guardar_condicao_pagamento(%L, 'Condição inicial da empresa') ->> 'versao')::int = 1$$, v1), 'linhas=1')),
    (pg_temp.t('10 escrita direta na tabela é recusada', aa,
       format($$insert into condicoes_pagamento (empresa_id, versao, planos, motivo) values (%L, 9, %L, 'direto')$$, ea, v1), 'erro:permission denied')),
    (pg_temp.t('11 cliente vê as opções do prestador (2 e 3)', cli,
       format($$select 1 where (select o ->> 'origem' = 'prestador' and (o ->> 'versao')::int = 1 and jsonb_array_length(o -> 'opcoes') = 2 from opcoes_prestacoes(%L) o)$$, 'EL-T69-A'), 'linhas=1')),
    (pg_temp.t('12 cliente não pode ler a condição da empresa diretamente', cli, $$select 1 from condicoes_pagamento$$, 'linhas=0')),
    (pg_temp.t('13 4 prestações não oferecidas: recusado', cli, format($$select escolher_plano_prestacoes(%L, 4)$$, 'EL-T69-A'), 'erro:não oferece')),
    (pg_temp.t('14 outro utilizador não escolhe nesta encomenda', outro, format($$select escolher_plano_prestacoes(%L, 3)$$, 'EL-T69-A'), 'erro:não encontrada')),
    (pg_temp.t('15 encomenda cancelada: recusado', cli, format($$select escolher_plano_prestacoes(%L, 3)$$, 'EL-T69-C'), 'erro:cancelada')),
    (pg_temp.t('16 cliente escolhe 3 prestações: 48 + 36 + 36', cli,
       format($$select 1 where (select string_agg(x ->> 'valor', ',' order by (x ->> 'numero')::int) from jsonb_array_elements(escolher_plano_prestacoes(%L, 3) -> 'prestacoes') x) = '48.00,36.00,36.00'$$, 'EL-T69-A'), 'linhas=1')),
    (pg_temp.t('17 financeiro e administrador avisados da escolha', null,
       format($$select 1 from notificacoes where referencia_id = %L and tipo = 'plano_prestacoes' having count(*) filter (where user_id in (%L, %L)) = 2$$, ka, aa, fa), 'linhas=1', 'postgres')),
    (pg_temp.t('18 antes de pagar, o cliente muda para 2', cli, format($$select escolher_plano_prestacoes(%L, 2)$$, 'EL-T69-A'), 'ok')),
    (pg_temp.t('19 calendário: versão 1, 2 prestações por pagar, vencimentos a 0 e 30 dias', null,
       format($$select 1 where (select s -> 'condicao' ->> 'versao' = '1' and jsonb_array_length(s -> 'calendario') = 2
                   and s -> 'calendario' -> 0 ->> 'estado' = 'por_pagar' and (s -> 'calendario' -> 1 ->> 'vencimento')::date - (s -> 'calendario' -> 0 ->> 'vencimento')::date = 30
                 from private.pagamento_estado(%L) s)$$, ka), 'linhas=1', 'postgres')),
    (pg_temp.t('20 cliente lê o seu plano; outro não', cli, format($$select 1 from encomenda_planos where encomenda_id = %L$$, ka), 'linhas=1')),
    (pg_temp.t('20b outro utilizador não lê o plano', outro, format($$select 1 from encomenda_planos where encomenda_id = %L$$, ka), 'linhas=0')),
    (pg_temp.t('21 escrita direta no plano é recusada', cli, format($$update encomenda_planos set n = 6 where encomenda_id = %L$$, ka), 'erro:permission denied')),
    (pg_temp.t('22 pagamento de 70 € (1.ª paga, 2.ª parcial)', null,
       format($$insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, pago_em) values (%L, %L, %L, 'prestacao', 70, 'pago', 'transferencia', now())$$, ea, ka, cli), 'ok', 'postgres')),
    (pg_temp.t('23 calendário paga / parcial com 10 € na 2.ª', null,
       format($$select 1 where (select s -> 'calendario' -> 0 ->> 'estado' = 'paga' and s -> 'calendario' -> 1 ->> 'estado' = 'parcial'
                   and (s -> 'calendario' -> 1 ->> 'valor_pago')::numeric = 10 from private.pagamento_estado(%L) s)$$, ka), 'linhas=1', 'postgres')),
    (pg_temp.t('24 depois do 1.º pagamento, o cliente não muda', cli, format($$select escolher_plano_prestacoes(%L, 3)$$, 'EL-T69-A'), 'erro:Depois do 1.º pagamento')),
    (pg_temp.t('25 depois do 1.º pagamento, o operador não muda', oa, format($$select escolher_plano_prestacoes(%L, 3, 'Pedido do cliente')$$, 'EL-T69-A'), 'erro:Depois do 1.º pagamento')),
    (pg_temp.t('26 financeiro sem motivo: recusado', fa, format($$select escolher_plano_prestacoes(%L, 3)$$, 'EL-T69-A'), 'erro:motivo')),
    (pg_temp.t('27 financeiro muda para 3 com motivo', fa, format($$select escolher_plano_prestacoes(%L, 3, 'Cliente pediu mais prazo')$$, 'EL-T69-A'), 'ok')),
    (pg_temp.t('28 cliente avisado da mudança pela empresa', null,
       format($$select 1 from notificacoes where referencia_id = %L and tipo = 'plano_prestacoes' and user_id = %L$$, ka, cli), 'linhas=1', 'postgres')),
    (pg_temp.t('29 nova versão da condição não muda o plano congelado', aa,
       $$select guardar_condicao_pagamento('{"2": [{"pct": 30, "dias": 0}, {"pct": 70, "dias": 15}]}', 'Só 2 prestações a partir de agora')$$, 'ok')),
    (pg_temp.t('30 plano continua na versão 1 com 3 prestações', null,
       format($$select 1 from encomenda_planos where encomenda_id = %L and versao = 1 and n = 3 and jsonb_array_length(ajustes) = 3$$, ka), 'linhas=1', 'postgres')),
    (pg_temp.t('31 administrador sobe o preço para 150 €', aa, format($$select alterar_preco_encomenda(%L, 150, 'Peso real maior na pesagem')$$, ka), 'ok')),
    (pg_temp.t('32 1.ª paga mantém 48; o resto (102) repartido 51 + 51', null,
       format($$select 1 from encomenda_planos where encomenda_id = %L
                 and (select string_agg(x ->> 'valor', ',' order by (x ->> 'numero')::int) from jsonb_array_elements(prestacoes) x) = '48.00,51.00,51.00'
                 and ajustes -> -1 ->> 'tipo' = 'preco'$$, ka), 'linhas=1', 'postgres')),
    (pg_temp.t('33 ELOLog baixa o preço para 50 € (abaixo do pago)', pa, format($$select alterar_preco_encomenda(%L, 50, 'Correção pedida pelo cliente')$$, ka), 'ok')),
    (pg_temp.t('34 abaixo do pago: plano não muda', null,
       format($$select 1 from encomenda_planos where encomenda_id = %L
                 and (select string_agg(x ->> 'valor', ',' order by (x ->> 'numero')::int) from jsonb_array_elements(prestacoes) x) = '48.00,51.00,51.00'$$, ka), 'linhas=1', 'postgres')),
    (pg_temp.t('35 comissão sem lançamentos (não chegou a 100 % pela comissão congelada)', null,
       format($$select 1 from comissao_lancamentos where encomenda_id = %L$$, ka), 'linhas=0', 'postgres')),
    (pg_temp.t('36 anon sem execução das funções novas', null,
       $$select 1 where not has_function_privilege('anon', 'public.escolher_plano_prestacoes(text, integer, text)', 'execute')
                   and not has_function_privilege('anon', 'public.opcoes_prestacoes(text)', 'execute')
                   and not has_function_privilege('anon', 'public.guardar_condicao_pagamento(jsonb, text)', 'execute')$$, 'linhas=1', 'postgres'))
  ) v(x) loop o := o || r.x || E'\n'; end loop;

  select count(*) filter (where l like 'OK|%'), count(*) filter (where l like 'FALHA|%') into ok, falhas from regexp_split_to_table(trim(o), E'\n') l;
  raise exception E'RELATORIO ok=% falhas=%\n%', ok, falhas, o;
end $teste$;
rollback;
