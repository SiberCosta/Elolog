-- Teste 51: alterar a comissão de uma encomenda aceite (20261209700000_comissao_alterar_manual; CT-COM-3; Siber 09/12 15:15).
-- CC-01..04 acesso (empresa e operador da plataforma recusados), motivo, sem comissão, limites; CC-05 antes de 100 %; CC-06..08 débito, estorno e complemento (origem comissao);
-- CC-09 ajuste de preço mantém a comissão manual; CC-10 limitada pela base; CC-11 subir antes de 100 %; CC-12 ficha (pode_alterar_comissao, comissao_base) e extrato.
begin;
create temp table t51 (n serial, passo text, ok boolean, info text) on commit drop;
create function pg_temp.ok(p text, c boolean, i text default null) returns void language sql as
  $$ insert into t51 (passo, ok, info) values (p, coalesce(c, false), i) $$;
create function pg_temp.quem(u uuid) returns void language sql as
  $$ select set_config('request.jwt.claims', case when u is null then '' else json_build_object('sub', u, 'role', 'authenticated', 'aal', 'aal2')::text end, true) $$;
create function pg_temp.erro(q text) returns text language plpgsql as $f$
begin execute q; return null; exception when others then return sqlstate || ' ' || sqlerrm; end $f$;
create function pg_temp.criar(idl text, preco numeric) returns encomendas language plpgsql as $f$
declare r jsonb; e encomendas;
begin
  r := public.criar_encomenda_prestador(jsonb_build_object('id_local', idl, 'cliente_nome', 'Cliente T51', 'origem', 'Lisboa', 'destino', 'São Tomé',
         'tipo_carga', 'Comercial', 'quantidade', 1, 'peso_kg', 50, 'preco_total', preco));
  select * into e from encomendas where id = (r ->> 'id')::uuid;
  return e;
end $f$;
create function pg_temp.pagar(enc uuid, v numeric, tipo text default 'prestacao') returns void language plpgsql as $f$
declare cl text := current_setting('request.jwt.claims', true);
begin
  perform set_config('request.jwt.claims', '', true);
  insert into pagamentos (empresa_id, encomenda_id, tipo, valor, estado, metodo, pago_em)
    select empresa_id, id, tipo::tipo_pagamento, v, 'pago', 'transferencia', now() from encomendas where id = enc;
  perform set_config('request.jwt.claims', coalesce(cl, ''), true);
end $f$;
grant execute on all functions in schema pg_temp to authenticated;
create function pg_temp.liquida(enc uuid) returns numeric language sql as $$ select coalesce(sum(valor), 0) from comissao_lancamentos where encomenda_id = enc $$;
grant execute on all functions in schema pg_temp to authenticated;
do $$
declare emp constant uuid := 'b0000000-0000-4000-8000-000000000001'; adm constant uuid := 'e0000000-0000-4000-8000-000000000001';
  op constant uuid := 'e0000000-0000-4000-8000-000000000002'; fin constant uuid := 'e0000000-0000-4000-8000-000000000005';
  pa constant uuid := 'a0000000-0000-4000-8000-000000000001';
  r uuid; e encomendas; e0 encomendas; b encomendas; d jsonb; x text; j jsonb;
begin
  if not exists (select 1 from empresas where id = emp) then raise exception 'RELATORIO sem dados de teste'; end if;
  update regras_comissao set ativa = false, motivo_alteracao = 'Teste 51: partir sem regras (desfeito)' where ativa;
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (adm, emp, now() + interval '1 hour'), (op, emp, now() + interval '1 hour'), (fin, emp, now() + interval '1 hour');
  perform pg_temp.quem(op);
  e0 := pg_temp.criar('T51-LOCAL-0000', 500);                               -- sem regra
  insert into regras_comissao (empresa_id, escopo, evento, tipo_valor, valor, ativa, nome, apresentacao, prioridade, motivo_alteracao)
    values (null, 'encomenda', 'pagamento_total', 'percentagem', 8, true, 'T51 8 %', 'incluida', 0, 'Teste 51 (desfeito)') returning id into r;
  e := pg_temp.criar('T51-LOCAL-0001', 1000);
  b := pg_temp.criar('T51-LOCAL-0002', 500);

  -- CC-01..04
  perform pg_temp.quem(adm);
  x := pg_temp.erro(format('select alterar_comissao_encomenda(%L, 50, %L)', e.id, 'Acordo comercial'));
  perform pg_temp.ok('CC-01 a empresa não altera a comissão (42501)', x like '42501%', x);
  update administradores_plataforma set papel = 'operador' where user_id = pa;
  perform pg_temp.quem(pa);
  x := pg_temp.erro(format('select alterar_comissao_encomenda(%L, 50, %L)', e.id, 'Acordo comercial'));
  perform pg_temp.ok('CC-01b operador da plataforma não altera a comissão (42501)', x like '42501%', x);
  update administradores_plataforma set papel = 'admin' where user_id = pa;
  x := pg_temp.erro(format('select alterar_comissao_encomenda(%L, 50, %L)', e.id, 'ok'));
  perform pg_temp.ok('CC-02 motivo curto é recusado', x like '%motivo%', x);
  x := pg_temp.erro(format('select alterar_comissao_encomenda(%L, 10, %L)', e0.id, 'Acordo comercial'));
  perform pg_temp.ok('CC-03 encomenda sem comissão congelada é recusada', x like '%sem comissão%', x);
  x := pg_temp.erro(format('select alterar_comissao_encomenda(%L, 1000.01, %L)', e.id, 'Acordo comercial'));
  perform pg_temp.ok('CC-04 acima da base é recusado', x like '%entre 0 e a base%', x);

  -- CC-05: antes de 100 %
  j := alterar_comissao_encomenda(e.id, 50, 'Campanha de lançamento acordada');
  select * into e from encomendas where id = e.id; d := e.preco_detalhe;
  perform pg_temp.ok('CC-05a comissão 50, líquido 950, preço igual, manual',
    (d ->> 'comissao')::numeric = 50 and (d ->> 'liquido_prestador')::numeric = 950 and e.preco_total = 1000 and (d ->> 'comissao_manual')::boolean
    and jsonb_array_length(d -> 'comissao_ajustes') = 1 and (j ->> 'comissao_antes')::numeric = 80, d::text);
  perform pg_temp.ok('CC-05b sem lançamento, auditada e empresa avisada', pg_temp.liquida(e.id) = 0
    and exists (select 1 from auditoria where acao = 'alterar_comissao' and entidade_id = e.id::text and motivo = 'Campanha de lançamento acordada')
    and exists (select 1 from notificacoes where empresa_id = emp and tipo = 'comissao_alterada' and referencia_id = e.id));

  -- CC-06..08
  perform pg_temp.pagar(e.id, 1000);
  perform pg_temp.ok('CC-06 100 % pago: débito 50 (a comissão manual)', pg_temp.liquida(e.id) = 50);
  perform pg_temp.quem(pa);
  perform alterar_comissao_encomenda(e.id, 30, 'Compensação por atraso');
  perform pg_temp.ok('CC-07 desce depois do débito: estorno −20 origem comissao', pg_temp.liquida(e.id) = 30
    and exists (select 1 from comissao_lancamentos where encomenda_id = e.id and tipo = 'estorno' and origem = 'comissao' and valor = -20));
  perform alterar_comissao_encomenda(e.id, 60, 'Correção da compensação');
  perform pg_temp.ok('CC-08 sobe com 100 % pago: complemento +30 origem comissao', pg_temp.liquida(e.id) = 60
    and exists (select 1 from comissao_lancamentos where encomenda_id = e.id and tipo = 'debito' and origem = 'comissao' and valor = 30 and estorna_id is not null));

  -- CC-09: ajuste de preço mantém a comissão manual
  perform pg_temp.quem(adm);
  perform alterar_preco_encomenda(e.id, 1100, 'Armazenagem extra');
  select * into e from encomendas where id = e.id; d := e.preco_detalhe;
  perform pg_temp.ok('CC-09a subir o preço mantém 60 (manual), líquido sobe 100', (d ->> 'comissao')::numeric = 60 and (d ->> 'liquido_prestador')::numeric = 1040,
    format('com=%s liq=%s', d ->> 'comissao', d ->> 'liquido_prestador'));
  perform pg_temp.pagar(e.id, 100);
  perform pg_temp.ok('CC-09b paga a diferença: sem complemento (60 já lançado)', pg_temp.liquida(e.id) = 60, pg_temp.liquida(e.id)::text);

  -- CC-10: limitada pela base
  perform pg_temp.quem(pa);
  perform alterar_preco_encomenda(e.id, 40, 'Serviço quase todo cancelado');
  select * into e from encomendas where id = e.id; d := e.preco_detalhe;
  perform pg_temp.ok('CC-10 base 40 abaixo de 60: comissão 40, linha «limitado pela base», estorno −20, plataforma avisada',
    (d ->> 'comissao')::numeric = 40 and d -> 'comissao_ajustes' -> -1 ->> 'motivo' = 'limitado pela base' and pg_temp.liquida(e.id) = 40
    and exists (select 1 from notificacoes where para_plataforma and tipo = 'comissao_alterada' and referencia_id = e.id),
    format('com=%s liq=%s', d ->> 'comissao', pg_temp.liquida(e.id)));

  -- CC-11: subir antes de 100 %
  perform alterar_comissao_encomenda(b.id, 70, 'Serviço premium acordado');
  perform pg_temp.ok('CC-11a sobe antes de 100 %: sem lançamento', pg_temp.liquida(b.id) = 0 and (select (preco_detalhe ->> 'comissao')::numeric from encomendas where id = b.id) = 70);
  perform pg_temp.pagar(b.id, 500);
  perform pg_temp.ok('CC-11b a 100 %: débito normal de 70', pg_temp.liquida(b.id) = 70
    and exists (select 1 from comissao_lancamentos where encomenda_id = b.id and tipo = 'debito' and origem = 'pagamento' and valor = 70));

  -- CC-12: ficha e extrato
  perform pg_temp.quem(pa);
  j := encomenda_ficha(e.codigo) -> 'financeiro';
  perform pg_temp.ok('CC-12a ficha: moeda, ajustes, comissao_ajustes e comissao_manual', j ->> 'moeda' = 'EUR' and jsonb_array_length(j -> 'ajustes') = 2
    and jsonb_array_length(j -> 'comissao_ajustes') = 4 and (j ->> 'comissao_manual')::boolean, j::text);
  perform pg_temp.ok('CC-12c admin: pode_alterar_comissao e comissao_base na ficha; sem comissão congelada, não pode',
    (encomenda_ficha(e.codigo) ->> 'pode_alterar_comissao')::boolean and (j ->> 'comissao_base')::numeric > 0
    and not (encomenda_ficha(e0.codigo) ->> 'pode_alterar_comissao')::boolean, j::text);
  update administradores_plataforma set papel = 'operador' where user_id = pa;
  perform pg_temp.ok('CC-12d operador da plataforma: pode_alterar_comissao = false',
    not (encomenda_ficha(e.codigo) ->> 'pode_alterar_comissao')::boolean);
  update administradores_plataforma set papel = 'admin' where user_id = pa;
  perform pg_temp.quem(fin);
  perform pg_temp.ok('CC-12e financeiro da empresa: pode_alterar_comissao = false',
    not (encomenda_ficha(e.codigo) ->> 'pode_alterar_comissao')::boolean);
  perform pg_temp.quem(pa);
  j := minhas_comissoes_lancamentos(current_date, emp);
  perform pg_temp.ok('CC-12b extrato com origem', exists (select 1 from jsonb_array_elements(j -> 'linhas') l where l ->> 'origem' = 'comissao')
    and not exists (select 1 from jsonb_array_elements(j -> 'linhas') l where l ->> 'origem' is null), (j -> 'linhas')::text);
end $$;
do $$ begin
  raise exception E'RELATORIO ok=% falhas=%\n%', (select count(*) from t51 where ok), (select count(*) from t51 where not ok),
    (select string_agg(n || '. ' || case when ok then 'OK ' else 'FALHA ' end || passo || coalesce(' → ' || info, ''), E'\n' order by n) from t51);
end $$;
rollback;
