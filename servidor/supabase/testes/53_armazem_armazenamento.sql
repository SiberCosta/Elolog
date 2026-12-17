-- 53: o armazém passa Recolha → Armazenamento só com a receção confirmada; o operador de terreno continua a poder (20261210000000).
-- Usa os dados sintéticos (supabase/testes-dados.sql). Tudo dentro de uma transação desfeita no fim.
begin;
create temp table t53 (n serial, passo text, ok boolean, info text) on commit drop;
create temp table t53a on commit drop as select 'b0000000-0000-4000-8000-000000000001'::uuid emp, 'e0000000-0000-4000-8000-000000000003'::uuid arm,
  'e0000000-0000-4000-8000-000000000004'::uuid ter, gen_random_uuid() e1, gen_random_uuid() e2;
grant all on t53, t53a to authenticated; grant usage on sequence t53_n_seq to authenticated;
create function pg_temp.ok(p text, c boolean, i text) returns void language sql as $f$ insert into t53(passo, ok, info) values (p, coalesce(c, false), i) $f$;
grant execute on function pg_temp.ok(text, boolean, text) to authenticated, anon;   -- funções novas já não são executáveis por PUBLIC (20261217920000)
insert into encomendas (id, codigo, empresa_id, origem, destino, cliente_nome, quantidade, preco_total, estado)
  select e1, 'T53-0001', emp, 'Lisboa', 'São Tomé', 'Cliente T53', 2, 100, 'recolha'::estado_encomenda from t53a union all
  select e2, 'T53-0002', emp, 'Lisboa', 'São Tomé', 'Cliente T53', 1, 100, 'recolha'::estado_encomenda from t53a;
insert into trabalhos_terreno (empresa_id, encomenda_id, tipo, estado, operador_id, data) select emp, e2, 'recolha', 'planeada', ter, current_date from t53a;
delete from sessoes_empresa where user_id in (select arm from t53a union select ter from t53a);
insert into sessoes_empresa (user_id, empresa_id, valida_ate) select x, (select emp from t53a), now() + interval '1 hour' from (select arm x from t53a union all select ter from t53a) s;
select pg_temp.ok('0 transição tem o papel armazem', exists (select 1 from encomenda_transicoes where de = 'recolha' and para = 'armazenamento' and 'armazem' = any (papeis)), null);
set local role authenticated;
do $t$
declare a t53a; x text;
begin
  select * into a from t53a;
  perform set_config('request.jwt.claims', json_build_object('sub', a.arm, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  -- 1. sem receção: recusado pelas exigências, não pelo papel
  begin perform transitar_encomenda(a.e1, 'armazenamento', 'teste'); perform pg_temp.ok('1 sem receção recusado', false, 'avançou');
  exception when others then perform pg_temp.ok('1 sem receção recusado', sqlerrm like '%receção no armazém%', sqlerrm); end;
  -- 2. com receção confirmada: avança
  perform encomenda_rececao_armazem(a.e1, 2, true, null, 'A1', null);
  begin perform transitar_encomenda(a.e1, 'armazenamento', 'Carga recebida');
    perform pg_temp.ok('2 armazém avança com receção', (select estado from encomendas where id = a.e1) = 'armazenamento', null);
  exception when others then perform pg_temp.ok('2 armazém avança com receção', false, sqlerrm); end;
  -- 3. operador de terreno continua a poder (receção feita pelo armazém)
  perform encomenda_rececao_armazem(a.e2, 1, true, null, null, null);
  perform set_config('request.jwt.claims', json_build_object('sub', a.ter, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  begin perform transitar_encomenda(a.e2, 'armazenamento', 'Entregue no armazém');
    perform pg_temp.ok('3 terreno continua a poder', (select estado from encomendas where id = a.e2) = 'armazenamento', null);
  exception when others then perform pg_temp.ok('3 terreno continua a poder', false, sqlerrm); end;
end $t$;
reset role;
select passo, ok, info from t53 order by n;
select 'RELATORIO ok=' || count(*) filter (where ok) || ' falhas=' || count(*) filter (where not ok) from t53;
rollback;
