-- 54: o cliente de um pagamento é sempre o da encomenda (20261210100000_pagamentos_cliente; Conselho 10/12/2026).
-- PC-01 o pagamento registado pelo financeiro fica com o cliente da encomenda; PC-02 o cliente lê o seu e outro cliente não;
-- PC-03 um cliente_id forjado no insert e no update fica corrigido; PC-04 uma encomenda de terreno que ganha cliente propaga-o.
-- Usa os dados sintéticos (supabase/testes-dados.sql). Tudo dentro de uma transação desfeita no fim.
begin;
create temp table t54 (n serial, passo text, ok boolean, info text) on commit drop;
create temp table t54a on commit drop as select 'b0000000-0000-4000-8000-000000000001'::uuid emp, 'e0000000-0000-4000-8000-000000000005'::uuid fin,
  'c0000000-0000-4000-8000-000000000001'::uuid cli, 'c0000000-0000-4000-8000-0000000000b2'::uuid cli2, gen_random_uuid() e1, gen_random_uuid() e2, gen_random_uuid() p1, gen_random_uuid() p2;
grant all on t54, t54a to authenticated; grant usage on sequence t54_n_seq to authenticated;
create function pg_temp.ok(p text, c boolean, i text) returns void language sql as $f$ insert into t54(passo, ok, info) values (p, coalesce(c, false), i) $f$;
grant execute on function pg_temp.ok(text, boolean, text) to authenticated, anon;   -- funções novas já não são executáveis por PUBLIC (20261217920000)
insert into auth.users (id, email) select cli2, 'cliente2-t54@teste.invalid' from t54a;
insert into clientes (id, nome, email) select cli2, 'Cliente T54', 'cliente2-t54@teste.invalid' from t54a;
insert into encomendas (id, codigo, empresa_id, cliente_id, cliente_nome, origem, destino, quantidade, preco_total, estado)
  select e1, 'T54-0001', emp, cli, 'Cliente Teste', 'Lisboa', 'São Tomé', 1, 100, 'armazenamento'::estado_encomenda from t54a union all
  select e2, 'T54-0002', emp, null, 'Cliente sem conta', 'Lisboa', 'São Tomé', 1, 100, 'armazenamento'::estado_encomenda from t54a;
delete from sessoes_empresa where user_id = (select fin from t54a);
insert into sessoes_empresa (user_id, empresa_id, valida_ate) select fin, emp, now() + interval '1 hour' from t54a;
-- Desde 20261216900000 os utilizadores já não inserem em pagamentos (só pelas funções do servidor): os inserts forjados correm
-- pela base de dados, que é onde o gatilho pagamento_cliente tem de valer.
insert into pagamentos (id, empresa_id, encomenda_id, tipo, valor, estado, metodo, registado_por, pago_em) select p1, emp, e1, 'prestacao', 40, 'pago', 'Numerário', fin, now() from t54a;
insert into pagamentos (id, empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, registado_por, pago_em) select p2, emp, e1, cli2, 'prestacao', 10, 'pago', 'Numerário', fin, now() from t54a;
insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, registado_por, pago_em) select emp, e2, cli2, 'total', 100, 'pago', 'Numerário', fin, now() from t54a;
set local role authenticated;
do $t$
declare a t54a; n int;
begin
  select * into a from t54a;
  perform set_config('request.jwt.claims', json_build_object('sub', a.fin, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  -- PC-01 e PC-03 (insert): o ecrã não envia cliente_id; um insert forjado com o cliente 2 fica com o cliente da encomenda
  perform pg_temp.ok('PC-01 sem cliente_id fica com o da encomenda', (select cliente_id from pagamentos where id = a.p1) = a.cli, null);
  perform pg_temp.ok('PC-03a cliente_id forjado no insert corrigido', (select cliente_id from pagamentos where id = a.p2) = a.cli, null);
  -- PC-02 leitura pelo cliente
  perform set_config('request.jwt.claims', json_build_object('sub', a.cli, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  select count(*) into n from pagamentos where encomenda_id = a.e1;
  perform pg_temp.ok('PC-02a o cliente lê os seus pagamentos', n = 2, 'linhas=' || n);
  perform set_config('request.jwt.claims', json_build_object('sub', a.cli2, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  select count(*) into n from pagamentos where encomenda_id = a.e1;
  perform pg_temp.ok('PC-02b outro cliente não lê', n = 0, 'linhas=' || n);
  -- PC-04 encomenda sem cliente: pagamento sem cliente; ao ganhar cliente, o pagamento acompanha
  perform set_config('request.jwt.claims', json_build_object('sub', a.fin, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  perform pg_temp.ok('PC-04a encomenda sem cliente: pagamento sem cliente', (select bool_and(cliente_id is null) from pagamentos where encomenda_id = a.e2), null);
end $t$;
reset role;
-- PC-03b pela base de dados (desde 20261216940000 o utilizador já não faz UPDATE em pagamentos)
update pagamentos set cliente_id = (select cli2 from t54a) where id = (select p1 from t54a);
select pg_temp.ok('PC-03b cliente_id forjado no update corrigido', (select cliente_id from pagamentos where id = (select p1 from t54a)) = (select cli from t54a), null);
update encomendas set cliente_id = (select cli2 from t54a) where id = (select e2 from t54a);
select pg_temp.ok('PC-04b encomenda ganha cliente: pagamento acompanha', (select bool_and(cliente_id = (select cli2 from t54a)) from pagamentos where encomenda_id = (select e2 from t54a)), null);
select passo, ok, info from t54 order by n;
select 'RELATORIO ok=' || count(*) filter (where ok) || ' falhas=' || count(*) filter (where not ok) from t54;
rollback;
