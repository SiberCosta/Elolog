-- 55: encomendas de demonstração (ELO_DEMO-…) não geram avisos automáticos (20261216000000_demo_sem_avisos; Conselho D1 16/12/2026).
-- DA-01 aprovação parada há mais de 24 h: avisa a real, não a DEMO; DA-02 chegada ultrapassada: idem; DA-03 pagamento pendente há 3 dias: idem.
-- Usa os dados sintéticos (supabase/testes-dados.sql). Tudo dentro de uma transação desfeita no fim.
begin;
create temp table t55 (n serial, passo text, ok boolean, info text) on commit drop;
create function pg_temp.ok(p text, c boolean, i text) returns void language sql as $f$ insert into t55(passo, ok, info) values (p, coalesce(c, false), i) $f$;
create temp table t55a on commit drop as select 'b0000000-0000-4000-8000-000000000001'::uuid emp, gen_random_uuid() r1, gen_random_uuid() d1,
  gen_random_uuid() r2, gen_random_uuid() d2, gen_random_uuid() pr, gen_random_uuid() pd;
insert into encomendas (id, codigo, empresa_id, origem, destino, quantidade, preco_total, estado, created_at, navio, chegada_prevista)
  select r1, 'T55-0001', emp, 'Lisboa', 'São Tomé', 1, 100, 'aprovacao'::estado_encomenda, now() - interval '3 days', null::text, null::date from t55a union all
  select d1, 'ELO_DEMO-T55001', emp, 'Lisboa', 'São Tomé', 1, 100, 'aprovacao'::estado_encomenda, now() - interval '3 days', null::text, null::date from t55a union all
  select r2, 'T55-0002', emp, 'Lisboa', 'São Tomé', 1, 100, 'em_transito'::estado_encomenda, now() - interval '30 days', 'N', current_date - 2 from t55a union all
  select d2, 'ELO_DEMO-T55002', emp, 'Lisboa', 'São Tomé', 1, 100, 'em_transito'::estado_encomenda, now() - interval '30 days', 'N', current_date - 2 from t55a;
insert into pagamentos (id, empresa_id, encomenda_id, tipo, valor, estado, created_at)
  select pr, emp, r2, 'total'::tipo_pagamento, 100, 'pendente'::estado_pagamento, now() - interval '5 days' from t55a union all
  select pd, emp, d2, 'total', 100, 'pendente', now() - interval '5 days' from t55a;
select private.automacao_plataforma();
select pg_temp.ok('DA-01 aprovação parada: avisa a real', exists (select 1 from notificacoes where tipo = 'auto_aprovacao' and referencia_id = (select r1 from t55a)), null);
select pg_temp.ok('DA-01 aprovação parada: DEMO sem aviso', not exists (select 1 from notificacoes where tipo = 'auto_aprovacao' and referencia_id = (select d1 from t55a)), null);
select pg_temp.ok('DA-02 chegada ultrapassada: avisa a real', exists (select 1 from notificacoes where tipo = 'auto_atraso' and referencia_id = (select r2 from t55a)), null);
select pg_temp.ok('DA-02 chegada ultrapassada: DEMO sem aviso', not exists (select 1 from notificacoes where tipo = 'auto_atraso' and referencia_id = (select d2 from t55a)), null);
select pg_temp.ok('DA-03 pagamento pendente: avisa o real', exists (select 1 from notificacoes where tipo = 'auto_pagamento' and referencia_id = (select pr from t55a)), null);
select pg_temp.ok('DA-03 pagamento pendente: DEMO sem aviso', not exists (select 1 from notificacoes where tipo = 'auto_pagamento' and referencia_id = (select pd from t55a)), null);
select passo, ok, info from t55 order by n;
select 'RELATORIO ok=' || count(*) filter (where ok) || ' falhas=' || count(*) filter (where not ok) from t55;
rollback;
