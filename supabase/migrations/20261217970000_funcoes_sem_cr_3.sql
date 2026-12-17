-- Fins de linha na função historico_cliente (Conselho 17/12/2026, script 40).
-- O script 40 foi corrido na produção pelo SQL Editor (Windows), que deixou CR (chr(13)) no corpo de historico_cliente.
-- O comportamento é o mesmo, mas a impressão de esquema compara o texto. Recria com o mesmo corpo sem chr(13)
-- (create or replace mantém dono, SECURITY DEFINER e permissões), como a 20261217920000. Noutra base (CI, local) não muda nada.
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
