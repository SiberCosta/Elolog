-- Teste 81: migração 20261217920000 (AUD-033, AUD-077, AUD-078): privilégios por omissão, DELETE sem política, search_path.
-- Só leitura do catálogo e uma tabela temporária de prova; transação desfeita no fim.
begin;
do $teste$
declare ok int := 0; falhas int := 0; o text := ''; n int;
begin
  -- 1: privilégios por omissão do postgres em public já não incluem authenticated (tabelas, sequências, funções)
  select count(*) into n from pg_default_acl d join pg_namespace s on s.oid = d.defaclnamespace
   where s.nspname = 'public' and pg_get_userbyid(d.defaclrole) = 'postgres' and d.defaclacl::text like '%authenticated=%';
  if n = 0 then ok := ok + 1; else falhas := falhas + 1; o := o || ' 1 omissão ainda concede a authenticated (' || n || ');'; end if;
  -- 2: uma tabela nova em public nasce sem acesso para authenticated
  create table public.teste81_nova (id int);
  if not has_table_privilege('authenticated', 'public.teste81_nova', 'SELECT') and not has_table_privilege('authenticated', 'public.teste81_nova', 'DELETE')
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' 2 tabela nova com acesso;'; end if;
  -- 3: uma função nova (sem REVOKE nem GRANT) não é executável por anon nem por authenticated
  create function public.teste81_f() returns int language sql as 'select 1';
  create function private.teste81_g() returns int language sql as 'select 1';
  if not has_function_privilege('authenticated', 'public.teste81_f()', 'EXECUTE') and not has_function_privilege('anon', 'public.teste81_f()', 'EXECUTE')
     and not has_function_privilege('authenticated', 'private.teste81_g()', 'EXECUTE') then ok := ok + 1;
  else falhas := falhas + 1; o := o || ' 3 função nova executável;'; end if;
  -- 4: nenhuma tabela com RLS concede DELETE a authenticated sem política que o permita
  select count(*) into n from pg_class c join pg_namespace s on s.oid = c.relnamespace
   where s.nspname = 'public' and c.relkind = 'r' and c.relrowsecurity and has_table_privilege('authenticated', c.oid, 'DELETE')
     and not exists (select 1 from pg_policy p where p.polrelid = c.oid and p.polcmd in ('d', '*'));
  if n = 0 then ok := ok + 1; else falhas := falhas + 1; o := o || ' 4 DELETE sem política em ' || n || ' tabela(s);'; end if;
  -- 5: provas operacionais (fase A3) sem DELETE; manifesto_encomendas mantém (só rascunho, pela política)
  if not has_table_privilege('authenticated', 'public.entregas', 'DELETE') and not has_table_privilege('authenticated', 'public.recibos_armazem', 'DELETE')
     and has_table_privilege('authenticated', 'public.manifesto_encomendas', 'DELETE') then ok := ok + 1;
  else falhas := falhas + 1; o := o || ' 5 DELETE das provas;'; end if;
  -- 6: viatura_info com search_path fixo
  if exists (select 1 from pg_proc where oid = 'private.viatura_info(public.tarifas_viaturas)'::regprocedure and proconfig is not null) then ok := ok + 1;
  else falhas := falhas + 1; o := o || ' 6 viatura_info sem search_path;'; end if;
  -- 7: nenhuma função do postgres em public/private com CR
  select count(*) into n from pg_proc p join pg_namespace s on s.oid = p.pronamespace
   where s.nspname in ('public', 'private') and pg_get_userbyid(p.proowner) = 'postgres' and position(chr(13) in p.prosrc) > 0;
  if n = 0 then ok := ok + 1; else falhas := falhas + 1; o := o || ' 7 funções com CR: ' || n || ';'; end if;
  -- 8: as tabelas que a app usa continuam com SELECT (exemplos)
  if has_column_privilege('authenticated', 'public.encomendas', 'codigo', 'SELECT') and has_any_column_privilege('authenticated', 'public.notificacoes', 'UPDATE')
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' 8 permissões existentes perdidas;'; end if;
  raise notice '%', coalesce(nullif(o, ''), ' sem falhas');
  raise exception 'RELATORIO ok=% falhas=%', ok, falhas;
end $teste$;
rollback;
