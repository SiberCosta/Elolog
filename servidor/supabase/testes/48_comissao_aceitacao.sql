-- Teste 48: comissão recalculada quando o prestador aceita sem mudar o preço (20261209400000_comissao_aceitacao; Siber 09/12 10:33).
-- COM-12: simulado antes de ativar a regra e aceite depois → tem comissão; o preço ao cliente não muda, o líquido desce.
-- COM-13: simulado com a regra ativa e aceite depois de a desativar → sem comissão; o líquido sobe.
-- Usa os dados sintéticos (empresa aprovada, tarifa Lisboa → São Tomé). Transação desfeita no fim.
begin;
create temp table t48 (n serial, passo text, ok boolean, info text) on commit drop;
create function pg_temp.ok(p text, c boolean, i text default null) returns void language sql as
  $$ insert into t48 (passo, ok, info) values (p, coalesce(c, false), i) $$;
create function pg_temp.quem(u uuid) returns void language sql as
  $$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true) $$;
do $$
declare emp constant uuid := 'b0000000-0000-4000-8000-000000000001'; cli constant uuid := 'c0000000-0000-4000-8000-000000000001';
  op constant uuid := 'e0000000-0000-4000-8000-000000000002';
  r uuid; s simulacoes; e encomendas; d0 jsonb; d jsonb;
begin
  if not exists (select 1 from empresas where id = emp) then raise exception 'RELATORIO sem dados de teste'; end if;
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (op, emp, now() + interval '1 hour');

  -- COM-12: simulação sem regra ativa; o administrador ativa 8 %; o prestador aceita ao preço calculado
  perform pg_temp.quem(cli);
  insert into simulacoes (cliente_id, origem, destino, tipo_carga, quantidade, peso_kg, volume_m3) values (cli, 'Lisboa', 'São Tomé', 'Comercial', 2, 120, 0.4) returning * into s;
  s := public.enviar_simulacao(s.id, emp);
  d0 := s.preco_detalhe;
  insert into regras_comissao (empresa_id, escopo, evento, tipo_valor, valor, ativa, nome, apresentacao, prioridade, motivo_alteracao)
    values (null, 'encomenda', 'pagamento_total', 'percentagem', 8, true, 'T48 8 %', 'incluida', 0, 'Teste 48 (desfeito)') returning id into r;
  perform pg_temp.quem(op);
  e := public.aceitar_simulacao(s.id);
  d := e.preco_detalhe;
  perform pg_temp.ok('COM-12a simulado sem regra (comissão 0)', coalesce((d0 ->> 'comissao')::numeric, 0) = 0, d0 ->> 'comissao');
  perform pg_temp.ok('COM-12b aceite com a regra ativa: 8 % da base congelada',
    (d ->> 'comissao')::numeric = round((d ->> 'comissao_base')::numeric * 0.08, 2) and (d ->> 'comissao')::numeric > 0 and (d -> 'comissao_regra' ->> 'id')::uuid = r,
    format('base=%s com=%s', d ->> 'comissao_base', d ->> 'comissao'));
  perform pg_temp.ok('COM-12c preço ao cliente igual ao simulado', e.preco_total = s.preco_estimado and (d ->> 'preco_final')::numeric = (d0 ->> 'preco_final')::numeric,
    format('simulado=%s encomenda=%s', s.preco_estimado, e.preco_total));
  perform pg_temp.ok('COM-12d líquido do prestador desce a comissão; comissão da simulação guardada',
    (d ->> 'liquido_prestador')::numeric = (d0 ->> 'liquido_prestador')::numeric - (d ->> 'comissao')::numeric and (d ->> 'comissao_simulacao')::numeric = 0,
    format('antes=%s depois=%s', d0 ->> 'liquido_prestador', d ->> 'liquido_prestador'));

  -- COM-13: simulação com a regra ativa; o administrador desativa; o prestador aceita
  perform pg_temp.quem(cli);
  insert into simulacoes (cliente_id, origem, destino, tipo_carga, quantidade, peso_kg, volume_m3) values (cli, 'Lisboa', 'São Tomé', 'Comercial', 2, 120, 0.4) returning * into s;
  s := public.enviar_simulacao(s.id, emp);
  d0 := s.preco_detalhe;
  update regras_comissao set ativa = false, motivo_alteracao = 'Teste 48: desligar (desfeito)' where id = r;
  perform pg_temp.quem(op);
  e := public.aceitar_simulacao(s.id);
  d := e.preco_detalhe;
  perform pg_temp.ok('COM-13a simulado com a regra: comissão > 0', (d0 ->> 'comissao')::numeric > 0, d0 ->> 'comissao');
  perform pg_temp.ok('COM-13b aceite depois de desativar: sem comissão nem regra', (d ->> 'comissao')::numeric = 0 and d -> 'comissao_regra' = 'null'::jsonb,
    format('com=%s regra=%s', d ->> 'comissao', d ->> 'comissao_regra'));
  perform pg_temp.ok('COM-13c preço igual; líquido sobe a comissão da simulação',
    e.preco_total = s.preco_estimado and (d ->> 'liquido_prestador')::numeric = (d0 ->> 'liquido_prestador')::numeric + (d0 ->> 'comissao')::numeric
    and (d ->> 'valor_liquidar')::numeric = (d0 ->> 'valor_liquidar')::numeric + (d0 ->> 'comissao')::numeric,
    format('líquido antes=%s depois=%s', d0 ->> 'liquido_prestador', d ->> 'liquido_prestador'));
  perform pg_temp.quem(op);
  perform pg_temp.ok('COM-13d a ficha mostra «aceite sem regra de comissão»', encomenda_ficha(e.codigo) -> 'financeiro' ->> 'comissao_regra' = 'aceite sem regra de comissão',
    encomenda_ficha(e.codigo) -> 'financeiro' ->> 'comissao_regra');
end $$;
do $$ begin
  raise exception E'RELATORIO ok=% falhas=%\n%', (select count(*) from t48 where ok), (select count(*) from t48 where not ok),
    (select string_agg(n || '. ' || case when ok then 'OK ' else 'FALHA ' end || passo || coalesce(' → ' || info, ''), E'\n' order by n) from t48);
end $$;
rollback;
