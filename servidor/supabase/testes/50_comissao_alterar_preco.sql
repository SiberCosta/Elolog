-- Teste 50: alteração do preço e comissão (20261209600000_comissao_alterar_preco; CT-COM-2; Siber 09/12 15:05 «Prestador sobe, só plataforma desce»).
-- CP-01..03 permissões e motivo; CP-04 descer antes de pagamentos; CP-05 regra ativada entretanto não conta; CP-06 depois do 1.º pagamento;
-- CP-07 correções no livro depois do débito; CP-08 reembolso e regresso a 100 % (COM-03); CP-09 moeda STN;
-- CP-10 a plataforma baixa abaixo do pago → reembolso pendente pelo excesso e aviso (Conselho 09/12).
-- Usa os dados sintéticos (empresa aprovada com equipa e plataforma). Transação desfeita no fim.
begin;
create temp table t50 (n serial, passo text, ok boolean, info text) on commit drop;
create function pg_temp.ok(p text, c boolean, i text default null) returns void language sql as
  $$ insert into t50 (passo, ok, info) values (p, coalesce(c, false), i) $$;
create function pg_temp.quem(u uuid) returns void language sql as
  $$ select set_config('request.jwt.claims', case when u is null then '' else json_build_object('sub', u, 'role', 'authenticated', 'aal', 'aal2')::text end, true) $$;
create function pg_temp.erro(q text) returns text language plpgsql as $f$
begin execute q; return null; exception when others then return sqlstate || ' ' || sqlerrm; end $f$;
create function pg_temp.criar(idl text, preco numeric) returns encomendas language plpgsql as $f$
declare r jsonb; e encomendas;
begin
  r := public.criar_encomenda_prestador(jsonb_build_object('id_local', idl, 'cliente_nome', 'Cliente T50', 'origem', 'Lisboa', 'destino', 'São Tomé',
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
  r uuid; e encomendas; e2 encomendas; d jsonb; x text; j jsonb; n int;
begin
  if not exists (select 1 from empresas where id = emp) then raise exception 'RELATORIO sem dados de teste'; end if;
  update regras_comissao set ativa = false, motivo_alteracao = 'Teste 50: partir sem regras (desfeito)' where ativa;
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (adm, emp, now() + interval '1 hour'), (op, emp, now() + interval '1 hour'), (fin, emp, now() + interval '1 hour');
  perform pg_temp.quem(op);
  e2 := pg_temp.criar('T50-LOCAL-0000', 500);                               -- criada sem regra
  insert into regras_comissao (empresa_id, escopo, evento, tipo_valor, valor, ativa, nome, apresentacao, prioridade, motivo_alteracao)
    values (null, 'encomenda', 'pagamento_total', 'percentagem', 8, true, 'T50 8 %', 'incluida', 0, 'Teste 50 (desfeito)') returning id into r;
  e := pg_temp.criar('T50-LOCAL-0001', 1000);

  -- CP-01..03
  perform pg_temp.quem(adm);
  x := pg_temp.erro(format('select alterar_preco_encomenda(%L, 900, %L)', e.id, 'ok'));
  perform pg_temp.ok('CP-01 motivo curto é recusado', x like '%motivo%', x);
  perform pg_temp.quem(op);
  x := pg_temp.erro(format('select alterar_preco_encomenda(%L, 900, %L)', e.id, 'Peso real menor'));
  perform pg_temp.ok('CP-02 operador não altera o preço (42501)', x like '42501%', x);
  perform pg_temp.quem(adm);
  set local role authenticated;
  x := pg_temp.erro(format('update encomendas set preco_total = 1 where id = %L', e.id));
  reset role;
  perform pg_temp.ok('CP-03 UPDATE direto de preco_total é recusado', x is not null and (select preco_total from encomendas where id = e.id) = 1000, x);

  -- CP-04: antes de pagamentos, o administrador desce
  j := alterar_preco_encomenda(e.id, 900, 'Peso real menor que o declarado');
  select * into e from encomendas where id = e.id; d := e.preco_detalhe;
  perform pg_temp.ok('CP-04a desce antes de pagamentos: comissão 72 sobre 900, líquido 828',
    e.preco_total = 900 and (d ->> 'comissao')::numeric = 72 and (d ->> 'comissao_base')::numeric = 900 and (d ->> 'liquido_prestador')::numeric = 828
    and (d ->> 'comissao_base_inicial')::numeric = 1000, format('total=%s com=%s base=%s liq=%s', e.preco_total, d ->> 'comissao', d ->> 'comissao_base', d ->> 'liquido_prestador'));
  perform pg_temp.ok('CP-04b ajuste registado e auditado com motivo',
    jsonb_array_length(d -> 'ajustes') = 1 and (d -> 'ajustes' -> 0 ->> 'valor')::numeric = -100 and d -> 'ajustes' -> 0 ->> 'papel' = 'admin_empresa'
    and exists (select 1 from auditoria where acao = 'alterar_preco' and entidade_id = e.id::text and motivo = 'Peso real menor que o declarado'
                and (antes ->> 'preco')::numeric = 1000 and (depois ->> 'preco')::numeric = 900), d -> 'ajustes' ->> 0);

  -- CP-05: regra mais específica ativada depois não conta; encomenda sem regra congelada continua sem comissão
  insert into regras_comissao (empresa_id, escopo, evento, tipo_valor, valor, ativa, nome, apresentacao, prioridade, motivo_alteracao)
    values (emp, 'encomenda', 'pagamento_total', 'percentagem', 20, true, 'T50 20 % empresa', 'incluida', 10, 'Teste 50 (desfeito)');
  perform pg_temp.quem(fin);
  perform alterar_preco_encomenda(e.id, 1100, 'Recolha adicional pedida');
  select * into e from encomendas where id = e.id; d := e.preco_detalhe;
  perform pg_temp.ok('CP-05a financeiro sobe: 8 % congelados (88), não os 20 % ativos', (d ->> 'comissao')::numeric = 88 and (d -> 'comissao_regra' ->> 'id')::uuid = r
    and (d ->> 'comissao_base')::numeric = 1100, format('com=%s base=%s', d ->> 'comissao', d ->> 'comissao_base'));
  perform alterar_preco_encomenda(e2.id, 600, 'Volume maior que o previsto');
  select * into e2 from encomendas where id = e2.id;
  perform pg_temp.ok('CP-05b sem regra congelada continua sem comissão', (e2.preco_detalhe ->> 'comissao')::numeric = 0 and e2.preco_total = 600
    and (e2.preco_detalhe ->> 'liquido_prestador')::numeric = 600, e2.preco_detalhe ->> 'comissao');

  -- CP-06: depois do 1.º pagamento
  perform pg_temp.pagar(e.id, 500);
  perform pg_temp.quem(adm);
  x := pg_temp.erro(format('select alterar_preco_encomenda(%L, 1000, %L)', e.id, 'Desconto ao cliente'));
  perform pg_temp.ok('CP-06a depois de pagar, a empresa não desce (42501)', x like '42501%', x);
  perform alterar_preco_encomenda(e.id, 1200, 'Peso real maior na pesagem');
  perform pg_temp.ok('CP-06b depois de pagar, a empresa sobe: comissão 96', (select (preco_detalhe ->> 'comissao')::numeric from encomendas where id = e.id) = 96);
  perform pg_temp.quem(pa);
  perform alterar_preco_encomenda(e.id, 1000, 'Correção pedida pelo cliente à ELOLog');
  select * into e from encomendas where id = e.id; d := e.preco_detalhe;
  perform pg_temp.ok('CP-06c a plataforma desce: comissão 80; ajuste com papel plataforma; empresa avisada',
    (d ->> 'comissao')::numeric = 80 and d -> 'ajustes' -> -1 ->> 'papel' = 'plataforma'
    and exists (select 1 from notificacoes where empresa_id = emp and tipo = 'preco_alterado' and referencia_id = e.id),
    format('com=%s ajustes=%s', d ->> 'comissao', jsonb_array_length(d -> 'ajustes')));
  perform pg_temp.ok('CP-06d sem débito enquanto não está 100 % pago', not exists (select 1 from comissao_lancamentos where encomenda_id = e.id));

  -- CP-07: correções no livro depois do débito
  perform pg_temp.pagar(e.id, 500);
  perform pg_temp.ok('CP-07a 100 % pago: débito 80', pg_temp.liquida(e.id) = 80 and (select count(*) from comissao_lancamentos where encomenda_id = e.id) = 1);
  perform pg_temp.quem(pa);
  perform alterar_preco_encomenda(e.id, 900, 'Avaria parcial, desconto acordado');
  perform pg_temp.ok('CP-07b a plataforma desce depois do débito: estorno −8 (origem preço), líquido 72',
    pg_temp.liquida(e.id) = 72 and exists (select 1 from comissao_lancamentos where encomenda_id = e.id and tipo = 'estorno' and origem = 'preco' and valor = -8),
    pg_temp.liquida(e.id)::text);
  perform pg_temp.quem(adm);
  perform alterar_preco_encomenda(e.id, 1000, 'Desconto anulado, avaria do cliente');
  perform pg_temp.ok('CP-07c sobe com o pago já em 100 %: complemento +8 imediato, líquido 80',
    pg_temp.liquida(e.id) = 80 and exists (select 1 from comissao_lancamentos where encomenda_id = e.id and tipo = 'debito' and origem = 'preco' and valor = 8 and estorna_id is not null),
    pg_temp.liquida(e.id)::text);
  perform alterar_preco_encomenda(e.id, 1100, 'Armazenagem extra de 5 dias');
  perform pg_temp.ok('CP-07d sobe sem estar pago: sem lançamento até 100 %', pg_temp.liquida(e.id) = 80);
  perform pg_temp.pagar(e.id, 100);
  perform pg_temp.ok('CP-07e paga a diferença: complemento +8, líquido 88', pg_temp.liquida(e.id) = 88, pg_temp.liquida(e.id)::text);
  perform pg_temp.ok('CP-07f nenhum lançamento foi alterado (só novos)', (select count(*) from comissao_lancamentos where encomenda_id = e.id) = 4);

  -- CP-08: reembolso de metade e regresso a 100 %
  perform pg_temp.pagar(e.id, 550, 'reembolso');
  perform pg_temp.ok('CP-08a reembolso de metade: líquido 44 (estorno origem reembolso)', pg_temp.liquida(e.id) = 44
    and exists (select 1 from comissao_lancamentos where encomenda_id = e.id and origem = 'reembolso' and valor = -44), pg_temp.liquida(e.id)::text);
  perform pg_temp.pagar(e.id, 550);
  perform pg_temp.ok('CP-08b volta a 100 %: sem débito novo (COM-03)', pg_temp.liquida(e.id) = 44, pg_temp.liquida(e.id)::text);

  -- CP-10: 120 pago, a plataforma baixa para 100 → reembolso pendente de 20 e aviso ao financeiro/admin
  perform pg_temp.quem(op);
  e := pg_temp.criar('T50-LOCAL-0010', 120);
  perform pg_temp.pagar(e.id, 120);
  perform pg_temp.quem(pa);
  j := alterar_preco_encomenda(e.id, 100, 'Serviço prestado só em parte');
  perform pg_temp.ok('CP-10a reembolso pendente de 20 pelo excesso',
    (select count(*) from pagamentos where encomenda_id = e.id and tipo = 'reembolso' and estado = 'pendente' and valor = 20) = 1 and j ->> 'reembolso_pendente' is not null,
    (select string_agg(tipo || ' ' || estado || ' ' || valor, '; ') from pagamentos where encomenda_id = e.id));
  perform pg_temp.ok('CP-10b aviso pagamento_excesso ao financeiro e ao administrador',
    (select count(distinct user_id) from notificacoes where tipo = 'pagamento_excesso' and referencia_id = (j ->> 'reembolso_pendente')::uuid
      and user_id in (adm, fin)) = 2);
  perform alterar_preco_encomenda(e.id, 90, 'Segunda correção do preço');
  perform pg_temp.ok('CP-10c nova descida: só o excesso ainda não coberto (mais 10)',
    (select sum(valor) from pagamentos where encomenda_id = e.id and tipo = 'reembolso' and estado = 'pendente') = 30
    and (select count(*) from pagamentos where encomenda_id = e.id and tipo = 'reembolso') = 2);

  -- CP-09: moeda STN
  perform pg_temp.quem(null);
  update empresas set pais = 'São Tomé e Príncipe' where id = emp;
  perform pg_temp.quem(op);
  e := pg_temp.criar('T50-LOCAL-0009', 10000);
  perform pg_temp.pagar(e.id, 10000);
  perform pg_temp.ok('CP-09 empresa de São Tomé: encomenda e comissão em STN',
    e.moeda = 'STN' and e.preco_detalhe ->> 'moeda' = 'STN'
    and exists (select 1 from comissao_lancamentos where encomenda_id = e.id and tipo = 'debito' and moeda = 'STN' and valor = (e.preco_detalhe ->> 'comissao')::numeric and valor > 0),
    format('moeda=%s det=%s com=%s', e.moeda, e.preco_detalhe ->> 'moeda', e.preco_detalhe ->> 'comissao'));
end $$;
do $$ begin
  raise exception E'RELATORIO ok=% falhas=%\n%', (select count(*) from t50 where ok), (select count(*) from t50 where not ok),
    (select string_agg(n || '. ' || case when ok then 'OK ' else 'FALHA ' end || passo || coalesce(' → ' || info, ''), E'\n' order by n) from t50);
end $$;
rollback;
