-- Teste 47 (INT-27): a base da comissão é a mesma nos três cálculos de preço (20261209300000_comissao_base; decisão C1).
-- Base = preço do prestador (com taxas e suplemento de não operacional) + suplementos; sem seguro, custos operacionais nem IVA.
-- Uma regra só para um método não se aplica a viaturas nem a cotações. A base fica congelada e o débito usa-a.
-- Usa os dados sintéticos (empresa aprovada com tarifa Lisboa → São Tomé). Transação desfeita no fim.
begin;
create temp table t47 (n serial, passo text, ok boolean, info text) on commit drop;
create function pg_temp.ok(p text, c boolean, i text default null) returns void language sql as
  $$ insert into t47 (passo, ok, info) values (p, coalesce(c, false), i) $$;
do $$
declare emp constant uuid := 'b0000000-0000-4000-8000-000000000001'; cli constant uuid := 'c0000000-0000-4000-8000-000000000001';
  op constant uuid := 'e0000000-0000-4000-8000-000000000002';
  r uuid; d jsonb; m jsonb; s simulacoes; e encomendas; n int;
begin
  if not exists (select 1 from empresas where id = emp) then raise exception 'RELATORIO sem dados de teste'; end if;
  -- regra geral de 8 % e uma regra de 20 % só para o método «peso» (mais específica)
  insert into regras_comissao (empresa_id, escopo, evento, tipo_valor, valor, ativa, nome, apresentacao, prioridade, motivo_alteracao)
    values (null, 'encomenda', 'pagamento_total', 'percentagem', 8, true, 'T47 geral', 'incluida', 0, 'Teste 47 (desfeito)') returning id into r;
  insert into regras_comissao (empresa_id, escopo, evento, tipo_valor, valor, ativa, nome, apresentacao, prioridade, metodo, motivo_alteracao)
    values (emp, 'encomenda', 'pagamento_total', 'percentagem', 20, true, 'T47 só peso', 'incluida', 9, 'peso', 'Teste 47 (desfeito)');
  -- viatura: 900 + taxas 50 + 5 % (45) = 995; seguro e custos operacionais à parte
  insert into tarifas_viaturas (empresa_id, nome, metodo, categoria, preco, taxas, seguro_pct, seguro_minimo, inoperacional_tipo, inoperacional_valor,
                                custo_operacional, prazo_dias, modalidade, destino)
  values (emp, 'T47 Ligeiro', 'categoria', 'ligeiro', 900, '[{"nome":"Porto","tipo":"fixo","valor":50},{"nome":"Documentação","tipo":"percentual","valor":5}]',
          1.5, 30, 'fixo', 150, 40, 21, 'Ro-Ro', 'São Tomé');

  perform pg_temp.ok('1 comissao_base = preco_prestador + suplementos_total, arredondado',
    private.comissao_base('{"preco_prestador": 100.004, "suplementos_total": 10}') = 110 and private.comissao_base('{}') = 0
    and private.comissao_base('{"preco_prestador": 995, "seguro": 150, "custos_operacionais": 40}') = 995);

  -- carga (motor_preco_d, método volume): base congelada e 8 % da regra geral (a regra «peso» não serve ao volume)
  d := private.motor_preco_d(emp, null, 'Lisboa', 'São Tomé', 'Comercial', 2, 120, 0.4, 0, 'teste');
  perform pg_temp.ok('2 carga: comissão = 8 % da base congelada',
    (d ->> 'comissao_base')::numeric = private.comissao_base(d) and (d ->> 'comissao')::numeric = round((d ->> 'comissao_base')::numeric * 0.08, 2)
    and (d -> 'comissao_regra' ->> 'id')::uuid = r, format('base=%s com=%s regra=%s', d ->> 'comissao_base', d ->> 'comissao', d -> 'comissao_regra' ->> 'nome'));

  -- viatura (motor_preco_v): base 995 (sem seguro 150 nem custos operacionais 40); a regra «peso» já não se aplica
  m := private.motor_preco_v(emp, null, 'Lisboa', 'São Tomé', 'Veículo', 1, 0, 0, 0, null, '{"categoria":"ligeiro","operacional":true}', 10000);
  perform pg_temp.ok('3 viatura: base 995 sem seguro nem custos operacionais',
    (m ->> 'comissao_base')::numeric = 995 and (m ->> 'seguro')::numeric = 150 and (m ->> 'custos_operacionais')::numeric = 40,
    format('base=%s seguro=%s op=%s', m ->> 'comissao_base', m ->> 'seguro', m ->> 'custos_operacionais'));
  perform pg_temp.ok('4 viatura: regra só para «peso» não se aplica; 8 % geral = 79,60',
    (m ->> 'comissao')::numeric = 79.60 and (m -> 'comissao_regra' ->> 'id')::uuid = r, format('com=%s regra=%s', m ->> 'comissao', m -> 'comissao_regra' ->> 'nome'));
  m := private.motor_preco_v(emp, null, 'Lisboa', 'São Tomé', 'Veículo', 1, 0, 0, 0, null, '{"categoria":"ligeiro","operacional":false}', 10000);
  perform pg_temp.ok('5 viatura não operacional: o suplemento de 150 entra na base (1145)', (m ->> 'comissao_base')::numeric = 1145, m ->> 'comissao_base');

  -- cotação com preço do prestador (aceitar_simulacao): base = preço indicado, regra geral, base congelada na proposta
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (op, emp, now() + interval '1 hour');
  perform set_config('request.jwt.claims', json_build_object('sub', cli, 'role', 'authenticated')::text, true);
  insert into simulacoes (cliente_id, origem, destino, tipo_carga, quantidade, peso_kg, volume_m3) values (cli, 'Lisboa', 'São Tomé', 'Comercial', 2, 120, 0.4) returning * into s;
  s := public.enviar_simulacao(s.id, emp);
  perform set_config('request.jwt.claims', json_build_object('sub', op, 'role', 'authenticated')::text, true);
  e := public.aceitar_simulacao(s.id, coalesce(s.preco_estimado, 0) + 300);
  select preco_detalhe into d from propostas where simulacao_id = s.id and estado = 'enviada';
  perform pg_temp.ok('6 cotação: base = preço indicado, 8 % da regra geral, base congelada',
    (d ->> 'comissao_base')::numeric = (d ->> 'preco_prestador')::numeric and (d ->> 'comissao')::numeric = round((d ->> 'comissao_base')::numeric * 0.08, 2)
    and (d -> 'comissao_regra' ->> 'id')::uuid = r, format('base=%s com=%s regra=%s', d ->> 'comissao_base', d ->> 'comissao', d -> 'comissao_regra' ->> 'nome'));

  -- o débito usa a base congelada (mesmo que preco_prestador mude no detalhe)
  perform set_config('request.jwt.claims', json_build_object('sub', cli, 'role', 'authenticated')::text, true);
  e := public.aceitar_proposta((select id from propostas where simulacao_id = s.id and estado = 'enviada'));
  set local session_replication_role = replica;
  update encomendas set preco_detalhe = preco_detalhe || '{"preco_prestador": 1}' where id = e.id;
  set local session_replication_role = origin;
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, pago_em) values (emp, e.id, cli, 'total', e.preco_total, 'pago', 'transferencia', now());
  select count(*) into n from comissao_lancamentos where encomenda_id = e.id and tipo = 'debito' and base = (d ->> 'comissao_base')::numeric and valor = (d ->> 'comissao')::numeric;
  perform pg_temp.ok('7 débito com a base e a comissão congeladas', n = 1, (select string_agg(base || ' / ' || valor, ',') from comissao_lancamentos where encomenda_id = e.id));
end $$;
do $$ begin
  raise exception E'RELATORIO ok=% falhas=%\n%', (select count(*) from t47 where ok), (select count(*) from t47 where not ok),
    (select string_agg(n || '. ' || case when ok then 'OK ' else 'FALHA ' end || passo || coalesce(' → ' || info, ''), E'\n' order by n) from t47);
end $$;
rollback;
