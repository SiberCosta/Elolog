-- Teste 52: Conformidade, fase 1 (20261209900000_conformidade_fase1; Conselho 09/12/2026, C1–C5).
-- CF-01 validações da regra (avisos, ação só «alertar», categoria do vocabulário); CF-02..05 estado (em falta, não verificado, a vencer, renovação);
-- CF-06..09 avisos idempotentes e por ciclo (2 corridas = 1 aviso; renovar e vencer abrem ciclo novo); CF-10..13 permissões (operador da plataforma,
-- empresa, anon, tarefa) e as duas funções de estado.
begin;
create temp table t52 (n serial, passo text, ok boolean, info text) on commit drop;
create function pg_temp.ok(p text, c boolean, i text default null) returns void language sql security definer as
  $$ insert into t52 (passo, ok, info) values (p, coalesce(c, false), i) $$;
create function pg_temp.quem(u uuid, papel text default 'authenticated') returns void language sql as
  $$ select set_config('request.jwt.claims', case when u is null then '' else json_build_object('sub', u, 'role', papel, 'aal', 'aal2')::text end, true) $$;
create function pg_temp.erro(q text) returns text language plpgsql as $f$
begin execute q; return null; exception when others then return sqlstate || ' ' || sqlerrm; end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;
alter table documentos disable trigger documento_validar;   -- os documentos de teste não têm ficheiro no armazenamento (desfeito no rollback)
do $$
declare emp constant uuid := 'b0000000-0000-4000-8000-000000000001'; op constant uuid := 'e0000000-0000-4000-8000-000000000002';
  pa constant uuid := 'a0000000-0000-4000-8000-000000000001';
  r uuid; da uuid; db uuid; dc uuid; hoje date := (now() at time zone 'Europe/Lisbon')::date; x text; n integer; j jsonb; est text;
begin
  if not exists (select 1 from empresas where id = emp) then raise exception 'RELATORIO sem dados de teste'; end if;
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (op, emp, now() + interval '1 hour');
  update regras_conformidade set ativa = false where ativa;

  -- CF-01
  x := pg_temp.erro($q$insert into regras_conformidade (escopo, nome, categoria_documento, aviso_1_dias, aviso_2_dias) values ('global', 'T52 mau', 'licenca_atividade', 5, 10)$q$);
  perform pg_temp.ok('CF-01a aviso 1 tem de ser maior que o aviso 2 (23514)', x like '23514%', x);
  x := pg_temp.erro($q$insert into regras_conformidade (escopo, nome, categoria_documento, acao) values ('global', 'T52 mau', 'licenca_atividade', 'suspender')$q$);
  perform pg_temp.ok('CF-01b a ação só pode ser «alertar» nesta fase (23514)', x like '23514%', x);
  x := pg_temp.erro($q$insert into regras_conformidade (escopo, nome, categoria_documento) values ('global', 'T52 mau', 'categoria_inventada')$q$);
  perform pg_temp.ok('CF-01c categoria fora do vocabulário (23503)', x like '23503%', x);
  x := pg_temp.erro($q$insert into regras_conformidade (escopo, nome, categoria_documento, tolerancia_dias) values ('global', 'T52 mau', 'licenca_atividade', -1)$q$);
  perform pg_temp.ok('CF-01d tolerância negativa (23514)', x like '23514%', x);

  insert into regras_conformidade (escopo, nome, categoria_documento, obrigatorio, exige_validade, validade_dias, aviso_1_dias, aviso_2_dias, tolerancia_dias, ativa)
    values ('global', 'T52 Licença', 'licenca_atividade', true, true, 365, 30, 7, 5, true) returning id into r;
  -- CF-02..04
  select estado into est from private.conformidade_linhas(emp) where regra_id = r;
  perform pg_temp.ok('CF-02 sem documento: em falta', est = 'em_falta', est);
  insert into documentos (empresa_id, categoria, nome, storage_path, versao, verificado, valido_ate)
    values (emp, 'licenca_atividade', 'T52 não verificado', 'emp/t52-a.pdf', 1, false, hoje + 20);
  select estado into est from private.conformidade_linhas(emp) where regra_id = r;
  perform pg_temp.ok('CF-03 documento não verificado não conta', est = 'em_falta', est);
  insert into documentos (empresa_id, categoria, nome, storage_path, versao, verificado, valido_ate)
    values (emp, 'licenca_atividade', 'T52 licença', 'emp/t52-b.pdf', 1, true, hoje + 20) returning id into da;
  select estado, dias into est, n from private.conformidade_linhas(emp) where regra_id = r;
  perform pg_temp.ok('CF-04 documento verificado a 20 dias: a vencer', est = 'a_vencer' and n = 20, est || ' ' || n);

  -- CF-06, CF-07: idempotência
  perform private.conformidade_avisar();
  perform pg_temp.ok('CF-06 primeira corrida: 1 aviso (aviso_1) e 2 notificações (empresa e plataforma)',
    (select count(*) from conformidade_avisos where regra_id = r) = 1 and (select limiar from conformidade_avisos where regra_id = r) = 'aviso_1'
    and (select count(*) from notificacoes where tipo = 'conformidade_aviso' and referencia_id = da and empresa_id = emp) = 1
    and (select count(*) from notificacoes where tipo = 'conformidade_aviso' and referencia_id = da and para_plataforma) = 1);
  perform private.conformidade_avisar();
  perform pg_temp.ok('CF-07a segunda corrida: continua 1 aviso e 2 notificações',
    (select count(*) from conformidade_avisos where regra_id = r) = 1 and (select count(*) from notificacoes where tipo = 'conformidade_aviso' and referencia_id = da) = 2);
  x := pg_temp.erro(format('insert into conformidade_avisos (empresa_id, regra_id, limiar, ciclo) values (%L, %L, %L, %L)', emp, r, 'aviso_1', hoje + 20));
  perform pg_temp.ok('CF-07b o mesmo aviso não se repete (índice único, 23505)', x like '23505%', x);

  -- CF-08: a 5 dias → aviso_2
  update documentos set valido_ate = hoje + 5 where id = da;
  perform private.conformidade_avisar();
  perform pg_temp.ok('CF-08 a 5 dias: aviso_2', exists (select 1 from conformidade_avisos where regra_id = r and limiar = 'aviso_2') and (select count(*) from conformidade_avisos where regra_id = r) = 2);

  -- CF-05, CF-09: renovação (versão nova substitui a antiga) e vencimento
  insert into documentos (empresa_id, categoria, nome, storage_path, versao, verificado, valido_ate, substitui_id)
    values (emp, 'licenca_atividade', 'T52 licença renovada', 'emp/t52-c.pdf', 2, true, hoje + 400, da) returning id into db;
  select estado, documento_id into est, dc from private.conformidade_linhas(emp) where regra_id = r;
  perform pg_temp.ok('CF-05 renovada: conta só a versão mais recente (ok)', est = 'ok' and dc = db, est);
  perform private.conformidade_avisar();
  perform pg_temp.ok('CF-09a renovada e longe do fim: sem avisos novos', (select count(*) from conformidade_avisos where regra_id = r) = 2);
  update documentos set valido_ate = hoje - 2 where id = db;
  select estado into est from private.conformidade_linhas(emp) where regra_id = r;
  perform pg_temp.ok('CF-09b vencido há 2 dias, dentro da tolerância de 5', est = 'em_tolerancia', est);
  update documentos set valido_ate = hoje - 10 where id = db;
  perform private.conformidade_avisar();
  perform private.conformidade_avisar();
  perform pg_temp.ok('CF-09c vencido há 10 dias: 1 aviso «vencido», sem repetir',
    (select count(*) from conformidade_avisos where regra_id = r and limiar = 'vencido') = 1 and (select count(*) from conformidade_avisos where regra_id = r) = 3);

  -- CF-10: escrita das regras só pelo papel admin
  update administradores_plataforma set papel = 'operador' where user_id = pa;
  perform pg_temp.quem(pa); set local role authenticated;
  x := pg_temp.erro($q$insert into regras_conformidade (escopo, nome, categoria_documento) values ('global', 'T52 operador', 'licenca_atividade')$q$);
  perform pg_temp.ok('CF-10a operador da plataforma não escreve regras (42501)', x like '42501%', x);
  x := pg_temp.erro($q$update regras_conformidade set nome = 'T52 outra' where nome = 'T52 Licença'$q$);
  select nome into est from regras_conformidade where id = r;
  perform pg_temp.ok('CF-10b nem altera regras', est = 'T52 Licença', coalesce(x, 'sem erro'));
  perform pg_temp.ok('CF-10c mas lê o estado das empresas', jsonb_array_length(public.conformidade_prestadores()) >= 1);
  reset role;
  update administradores_plataforma set papel = 'admin' where user_id = pa;
  perform pg_temp.quem(pa); set local role authenticated;
  x := pg_temp.erro($q$insert into regras_conformidade (escopo, nome, categoria_documento) values ('global', 'T52 admin', 'certidao_comercial')$q$);
  perform pg_temp.ok('CF-10d o admin da plataforma escreve regras', x is null, x);
  reset role;
  delete from regras_conformidade where nome = 'T52 admin';

  -- CF-11: empresa
  perform pg_temp.quem(op); set local role authenticated;
  x := pg_temp.erro($q$insert into regras_conformidade (escopo, nome, categoria_documento) values ('global', 'T52 empresa', 'licenca_atividade')$q$);
  perform pg_temp.ok('CF-11a a empresa não escreve regras (42501)', x like '42501%', x);
  x := pg_temp.erro($q$select public.conformidade_prestadores()$q$);
  perform pg_temp.ok('CF-11b a empresa não vê a conformidade dos outros (42501)', x like '42501%', x);
  j := public.minha_conformidade();
  perform pg_temp.ok('CF-11c minha_conformidade: a regra da própria empresa, sem empresa_id',
    exists (select 1 from jsonb_array_elements(j) e where e ->> 'regra' = 'T52 Licença' and e ->> 'estado' = 'vencido') and not exists (select 1 from jsonb_array_elements(j) e where e ? 'empresa_id'), j::text);
  x := pg_temp.erro($q$select * from private.conformidade_linhas()$q$);
  perform pg_temp.ok('CF-11d a empresa não chama o cálculo geral (42501)', x like '42501%', x);
  x := pg_temp.erro($q$select private.conformidade_avisar()$q$);
  perform pg_temp.ok('CF-11e a empresa não corre a tarefa (42501)', x like '42501%', x);
  perform pg_temp.ok('CF-11f a empresa não lê os avisos (sem linhas)', (select count(*) from conformidade_avisos) = 0);
  reset role;

  -- CF-12: anon
  perform pg_temp.quem(null); set local role anon;
  x := pg_temp.erro($q$select public.conformidade_prestadores()$q$);
  perform pg_temp.ok('CF-12a anon sem acesso ao estado (42501)', x like '42501%', x);
  x := pg_temp.erro($q$select public.minha_conformidade()$q$);
  perform pg_temp.ok('CF-12b anon sem acesso a minha_conformidade (42501)', x like '42501%', x);
  x := pg_temp.erro($q$select count(*) from conformidade_avisos$q$);
  perform pg_temp.ok('CF-12c anon sem acesso aos avisos (42501)', x like '42501%', x);
  reset role;
  perform pg_temp.ok('CF-13 a tarefa diária está agendada', exists (select 1 from cron.job where jobname = 'elolog-conformidade'));
end $$;
do $$ begin
  raise exception E'RELATORIO ok=% falhas=%\n%', (select count(*) from t52 where ok), (select count(*) from t52 where not ok),
    (select string_agg(n || '. ' || case when ok then 'OK ' else 'FALHA ' end || passo || coalesce(' → ' || info, ''), E'\n' order by n) from t52);
end $$;
rollback;
