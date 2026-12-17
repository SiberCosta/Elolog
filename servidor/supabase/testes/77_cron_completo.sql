-- Teste 77: migração 20261217700000 (tarefas automáticas completas no repositório; AUD-031/AUD-069).
-- agendar_tarefas e agendar_tarefas_extra só para o dono (sem EXECUTE de anon/authenticated); agendar_tarefas_extra cria as 5
-- tarefas que antes só existiam na produção; numa base sem url_projeto no cofre (CI) a migração não agenda nada.
-- Só leitura do catálogo; transação desfeita no fim.
begin;
do $teste$
declare ok int := 0; falhas int := 0; o text := ''; corpo text; nomes text[] := array['elolog-seguimento', 'elolog-terreno', 'elolog-webhooks', 'elolog-automacao', 'elolog-conformidade']; n text;
begin
  -- 1–4: privilégios
  if not has_function_privilege('anon', 'private.agendar_tarefas(text)', 'EXECUTE') then ok := ok + 1; else falhas := falhas + 1; o := o || ' anon executa agendar_tarefas;'; end if;
  if not has_function_privilege('authenticated', 'private.agendar_tarefas(text)', 'EXECUTE') then ok := ok + 1; else falhas := falhas + 1; o := o || ' authenticated executa agendar_tarefas;'; end if;
  if not has_function_privilege('anon', 'private.agendar_tarefas_extra()', 'EXECUTE') then ok := ok + 1; else falhas := falhas + 1; o := o || ' anon executa extra;'; end if;
  if not has_function_privilege('authenticated', 'private.agendar_tarefas_extra()', 'EXECUTE') then ok := ok + 1; else falhas := falhas + 1; o := o || ' authenticated executa extra;'; end if;
  -- 5–9: as 5 tarefas estão no corpo de agendar_tarefas_extra
  select p.prosrc into corpo from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'private' and p.proname = 'agendar_tarefas_extra';
  foreach n in array nomes loop
    if position(quote_literal(n) in corpo) > 0 then ok := ok + 1; else falhas := falhas + 1; o := o || ' falta ' || n || ';'; end if;
  end loop;
  -- 10: agendar_tarefas chama agendar_tarefas_extra
  select p.prosrc into corpo from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'private' and p.proname = 'agendar_tarefas';
  if position('agendar_tarefas_extra' in corpo) > 0 then ok := ok + 1; else falhas := falhas + 1; o := o || ' agendar_tarefas não chama extra;'; end if;
  -- 11: na base de testes (sem url_projeto) a migração não agendou a automação
  if to_regclass('cron.job') is null then ok := ok + 1;
  else
    execute 'select count(*) = 0 from cron.job where jobname = any($1)' into strict corpo using nomes[1:4];
    if corpo::boolean then ok := ok + 1; else falhas := falhas + 1; o := o || ' tarefas agendadas no CI;'; end if;
  end if;
  -- 12–13: sem CR nos corpos novos
  if not exists (select 1 from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'private'
                 and p.proname in ('agendar_tarefas', 'agendar_tarefas_extra') and p.prosrc like '%' || chr(13) || '%') then ok := ok + 1;
  else falhas := falhas + 1; o := o || ' corpo com CR;'; end if;
  if (select count(*) from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'private'
      and p.proname in ('agendar_tarefas', 'agendar_tarefas_extra') and p.prosecdef) = 2 then ok := ok + 1;
  else falhas := falhas + 1; o := o || ' não são SECURITY DEFINER;'; end if;
  raise notice '%', coalesce(nullif(o, ''), ' sem falhas');
  raise exception 'RELATORIO ok=% falhas=%', ok, falhas;
end $teste$;
rollback;
