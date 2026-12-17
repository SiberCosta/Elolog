-- Higiene de privilégios e funções (auditoria 17/12: AUD-033, AUD-077, AUD-078). Sem mudança de comportamento da app.
--  1. AUD-033: as tabelas, sequências e funções NOVAS criadas pelo postgres em public deixam de nascer com acesso total para
--     authenticated (nem, nas funções, para PUBLIC). Cada migração passa a conceder explicitamente o que for preciso (como já fazem as recentes).
--     As tabelas existentes mantêm as suas permissões, com uma exceção:
--  2. DELETE retirado a authenticated nas tabelas de public com RLS ligada e SEM nenhuma política que permita apagar
--     (FOR DELETE ou FOR ALL). Hoje o RLS já recusa esses DELETE; fica recusado também pelo privilégio, mesmo se um dia
--     alguém desligar a RLS ou criar uma política FOR ALL por engano.
--  3. AUD-078: private.viatura_info passa a ter search_path fixo (aviso function_search_path_mutable do advisor).
--  4. AUD-077: corpos de funções (public/private, do postgres) com CR (\r) deixado pelo SQL Editor no Windows são
--     regravados sem CR. Só muda o fim de linha; a lógica, o dono, SECURITY DEFINER e as permissões mantêm-se.

-- 1 ----------------------------------------------------------------------------------------------------------------------
alter default privileges for role postgres in schema public revoke all on tables from authenticated;
alter default privileges for role postgres in schema public revoke all on sequences from authenticated;
alter default privileges for role postgres in schema public revoke execute on functions from authenticated;
-- O PostgreSQL dá EXECUTE a PUBLIC (logo a anon e authenticated) em todas as funções novas; retirado globalmente (Conselho).
-- As funções novas passam a precisar de GRANT explícito, incluindo as auxiliares usadas em políticas RLS.
alter default privileges for role postgres revoke execute on functions from public;

-- 2 ----------------------------------------------------------------------------------------------------------------------
do $$
declare r record;
begin
  for r in
    select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relkind = 'r' and c.relrowsecurity
       and has_table_privilege('authenticated', c.oid, 'DELETE')
       and not exists (select 1 from pg_policy p where p.polrelid = c.oid and p.polcmd in ('d', '*'))
  loop
    execute format('revoke delete on public.%I from authenticated', r.relname);
  end loop;
end $$;

-- 3 ----------------------------------------------------------------------------------------------------------------------
alter function private.viatura_info(public.tarifas_viaturas) set search_path to 'public';

-- 4 ----------------------------------------------------------------------------------------------------------------------
do $$
declare r record;
begin
  for r in
    select p.oid from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname in ('public', 'private') and p.prokind = 'f' and pg_get_userbyid(p.proowner) = 'postgres'
       and position(chr(13) in p.prosrc) > 0
  loop
    execute replace(pg_get_functiondef(r.oid), chr(13), '');
  end loop;
end $$;
