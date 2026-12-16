-- Teste 49: comissão nas encomendas criadas pelo prestador (20261209500000_comissao_encomenda_prestador; Siber 09/12 10:40 «Sim, deve»).
-- COM-16: criação sem regra ativa → comissão 0, sem regra; base e líquido = preço indicado.
-- COM-17: criação com a regra ativa (8 %, sem método) → comissão 8 % do preço, incluída; líquido = preço − comissão; preço igual.
-- COM-18: uma regra só para um método (peso, 20 %) não se aplica a estas encomendas (sem método).
-- COM-19: preço indicado 0 (ainda por definir) → comissão 0 e sem regra, mesmo com regra ativa.
-- COM-20: criada no terreno também paga; o débito só nasce com 100 % pago (C3).
-- Usa os dados sintéticos (empresa aprovada com equipa). Transação desfeita no fim.
begin;
create temp table t49 (n serial, passo text, ok boolean, info text) on commit drop;
create function pg_temp.ok(p text, c boolean, i text default null) returns void language sql as
  $$ insert into t49 (passo, ok, info) values (p, coalesce(c, false), i) $$;
create function pg_temp.quem(u uuid) returns void language sql as
  $$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true) $$;
create function pg_temp.criar(idl text, preco numeric) returns encomendas language plpgsql as $f$
declare r jsonb; e encomendas;
begin
  r := public.criar_encomenda_prestador(jsonb_strip_nulls(jsonb_build_object('id_local', idl, 'cliente_nome', 'Cliente T49', 'origem', 'Lisboa', 'destino', 'São Tomé',
         'tipo_carga', 'Comercial', 'quantidade', 1, 'peso_kg', 50, 'preco_total', preco)));
  select * into e from encomendas where id = (r ->> 'id')::uuid;
  return e;
end $f$;
do $$
declare emp constant uuid := 'b0000000-0000-4000-8000-000000000001'; op constant uuid := 'e0000000-0000-4000-8000-000000000002';
  ter constant uuid := 'e0000000-0000-4000-8000-000000000004';
  r uuid; r2 uuid; e encomendas; d jsonb; n int;
begin
  if not exists (select 1 from empresas where id = emp) then raise exception 'RELATORIO sem dados de teste'; end if;
  update regras_comissao set ativa = false, motivo_alteracao = 'Teste 49: partir sem regras (desfeito)' where ativa;
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (op, emp, now() + interval '1 hour'), (ter, emp, now() + interval '1 hour');

  -- COM-16: sem regra ativa
  perform pg_temp.quem(op);
  e := pg_temp.criar('T49-LOCAL-0001', 500); d := e.preco_detalhe;
  perform pg_temp.ok('COM-16 sem regra: comissão 0, sem regra; base e líquido = preço',
    (d ->> 'comissao')::numeric = 0 and d -> 'comissao_regra' = 'null'::jsonb and (d ->> 'comissao_base')::numeric = 500 and (d ->> 'liquido_prestador')::numeric = 500
    and d ->> 'origem' = 'prestador' and d ? 'comissao_calculada_em', d::text);

  -- COM-17: regra geral de 8 % ativa
  insert into regras_comissao (empresa_id, escopo, evento, tipo_valor, valor, ativa, nome, apresentacao, prioridade, motivo_alteracao)
    values (null, 'encomenda', 'pagamento_total', 'percentagem', 8, true, 'T49 8 %', 'incluida', 0, 'Teste 49 (desfeito)') returning id into r;
  e := pg_temp.criar('T49-LOCAL-0002', 1000); d := e.preco_detalhe;
  perform pg_temp.ok('COM-17a com a regra ativa: 8 % do preço indicado (80), regra congelada',
    (d ->> 'comissao')::numeric = 80 and (d ->> 'comissao_base')::numeric = 1000 and (d -> 'comissao_regra' ->> 'id')::uuid = r,
    format('com=%s base=%s regra=%s', d ->> 'comissao', d ->> 'comissao_base', d -> 'comissao_regra' ->> 'nome'));
  perform pg_temp.ok('COM-17b comissão incluída: preço igual, líquido 920', e.preco_total = 1000 and (d ->> 'liquido_prestador')::numeric = 920 and d ->> 'apresentacao' = 'incluida',
    format('total=%s liq=%s', e.preco_total, d ->> 'liquido_prestador'));

  -- COM-18: regra só para «peso», da própria empresa (mais específica) não se aplica
  insert into regras_comissao (empresa_id, escopo, evento, tipo_valor, valor, ativa, nome, apresentacao, prioridade, metodo, motivo_alteracao)
    values (emp, 'encomenda', 'pagamento_total', 'percentagem', 20, true, 'T49 só peso', 'incluida', 10, 'peso', 'Teste 49 (desfeito)') returning id into r2;
  e := pg_temp.criar('T49-LOCAL-0003', 1000); d := e.preco_detalhe;
  perform pg_temp.ok('COM-18 regra de um método não se aplica: continua 8 %', (d ->> 'comissao')::numeric = 80 and (d -> 'comissao_regra' ->> 'id')::uuid = r,
    format('com=%s regra=%s', d ->> 'comissao', d -> 'comissao_regra' ->> 'nome'));

  -- COM-19: preço 0 — desde 20261216920000 (decisão do Siber 16/12 20:11) o prestador já não cria encomendas a 0 €; só a plataforma
  begin
    e := pg_temp.criar('T49-LOCAL-0004', 0);
    perform pg_temp.ok('COM-19 prestador não cria encomenda a 0 €', false, 'foi criada');
  exception when others then
    perform pg_temp.ok('COM-19 prestador não cria encomenda a 0 €', sqlerrm like '%maior que 0%', sqlerrm);
  end;

  -- COM-20: criada no terreno; débito só com 100 % pago
  perform pg_temp.quem(ter);
  e := pg_temp.criar('T49-LOCAL-0005', 200); d := e.preco_detalhe;
  perform pg_temp.ok('COM-20a criada no terreno: comissão 16', e.criada_no_terreno and (d ->> 'comissao')::numeric = 16, format('terreno=%s com=%s', e.criada_no_terreno, d ->> 'comissao'));
  perform set_config('request.jwt.claims', '', true);
  insert into pagamentos (empresa_id, encomenda_id, tipo, valor, estado, metodo, pago_em) values (emp, e.id, 'prestacao', 100, 'pago', 'transferencia', now());
  perform pg_temp.ok('COM-20b metade paga: sem débito', not exists (select 1 from comissao_lancamentos where encomenda_id = e.id));
  insert into pagamentos (empresa_id, encomenda_id, tipo, valor, estado, metodo, pago_em) values (emp, e.id, 'prestacao', 100, 'pago', 'transferencia', now());
  select count(*) into n from comissao_lancamentos where encomenda_id = e.id and tipo = 'debito' and valor = 16 and base = 200 and regra_id = r;
  perform pg_temp.ok('COM-20c 100 % pago: um débito de 16 sobre 200', n = 1, (select string_agg(tipo || ' ' || valor || ' base ' || base, '; ') from comissao_lancamentos where encomenda_id = e.id));
end $$;
do $$ begin
  raise exception E'RELATORIO ok=% falhas=%\n%', (select count(*) from t49 where ok), (select count(*) from t49 where not ok),
    (select string_agg(n || '. ' || case when ok then 'OK ' else 'FALHA ' end || passo || coalesce(' → ' || info, ''), E'\n' order by n) from t49);
end $$;
rollback;
