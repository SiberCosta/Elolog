-- Elolog — «impressão digital» do esquema das aplicações (public e private): uma linha por objeto, sem dados.
-- Serve para comparar duas bases (produção, ramo staging, base local) linha a linha ou por resumo (md5 por categoria).
-- Só leitura. Exclui objetos que pertencem a extensões.
with ext as (select objid from pg_depend where deptype = 'e'),
sch as (select oid, nspname from pg_namespace where nspname in ('public','private')),
linhas as (
  select 'funcao' cat, n.nspname||'.'||p.proname||'('||pg_get_function_identity_arguments(p.oid)||')' obj,
         md5(pg_get_functiondef(p.oid))||' sd='||p.prosecdef||' acl='||coalesce((select string_agg(z, ',' order by z) from (select (case when x.grantee=0 then 'PUBLIC' else x.grantee::regrole::text end)||'='||x.privilege_type||(case when x.is_grantable then '*' else '' end) z from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) x) w),'-') def
    from pg_proc p join sch n on n.oid = p.pronamespace where p.prokind in ('f','p') and p.oid not in (select objid from ext)
  union all
  select 'coluna', n.nspname||'.'||c.relname||'.'||a.attname,
         format_type(a.atttypid, a.atttypmod)||' nn='||a.attnotnull||' def='||coalesce(md5(pg_get_expr(d.adbin, d.adrelid)),'-')||' gen='||a.attgenerated::text
    from pg_attribute a join pg_class c on c.oid = a.attrelid join sch n on n.oid = c.relnamespace
    left join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
   where a.attnum > 0 and not a.attisdropped and c.relkind in ('r','p','v','m','f')
  union all
  select 'tabela', n.nspname||'.'||c.relname, c.relkind::text||' rls='||c.relrowsecurity||' force='||c.relforcerowsecurity||' acl='||coalesce((select string_agg(z, ',' order by z) from (select (case when x.grantee=0 then 'PUBLIC' else x.grantee::regrole::text end)||'='||x.privilege_type||(case when x.is_grantable then '*' else '' end) z from aclexplode(coalesce(c.relacl, acldefault(case when c.relkind='S' then 's' else 'r' end::"char", c.relowner))) x) w),'-')
    from pg_class c join sch n on n.oid = c.relnamespace where c.relkind in ('r','p','v','m','S','f') and c.oid not in (select objid from ext)
  union all
  select 'restricao', n.nspname||'.'||cl.relname||'.'||co.conname, md5(pg_get_constraintdef(co.oid))
    from pg_constraint co join pg_class cl on cl.oid = co.conrelid join sch n on n.oid = cl.relnamespace
  union all
  select 'indice', n.nspname||'.'||ic.relname, md5(pg_get_indexdef(i.indexrelid))
    from pg_index i join pg_class ic on ic.oid = i.indexrelid join sch n on n.oid = ic.relnamespace
  union all
  select 'politica', schemaname||'.'||tablename||'.'||policyname, cmd||' '||array_to_string(roles,',')||' '||permissive||' q='||coalesce(md5(qual),'-')||' w='||coalesce(md5(with_check),'-')
    from pg_policies where schemaname in ('public','private','storage')
  union all
  select 'gatilho', n.nspname||'.'||c.relname||'.'||t.tgname, md5(pg_get_triggerdef(t.oid))||' en='||t.tgenabled::text
    from pg_trigger t join pg_class c on c.oid = t.tgrelid join sch n on n.oid = c.relnamespace where not t.tgisinternal
  union all
  select 'vista', n.nspname||'.'||c.relname, md5(pg_get_viewdef(c.oid))
    from pg_class c join sch n on n.oid = c.relnamespace where c.relkind in ('v','m')
  union all
  select 'tipo', n.nspname||'.'||t.typname, coalesce((select string_agg(enumlabel, ',' order by enumsortorder) from pg_enum e where e.enumtypid = t.oid), t.typtype::text)
    from pg_type t join sch n on n.oid = t.typnamespace where t.typtype in ('e','d','c') and t.oid not in (select objid from ext)
      and not exists (select 1 from pg_class c where c.reltype = t.oid)
  union all
  select 'padrao', pg_get_userbyid(d.defaclrole)||'.'||coalesce(n.nspname,'*')||'.'||d.defaclobjtype::text,
         coalesce((select string_agg(z, ',' order by z) from (select (case when y.grantee=0 then 'PUBLIC' else y.grantee::regrole::text end)||'='||y.privilege_type z from aclexplode(d.defaclacl) y) w),'-')
    from pg_default_acl d left join pg_namespace n on n.oid = d.defaclnamespace
   where pg_get_userbyid(d.defaclrole) = 'postgres' and coalesce(n.nspname,'*') in ('public','private','*')
  union all
  select 'esquema', nspname, coalesce((select string_agg(z, ',' order by z) from (select (case when y.grantee=0 then 'PUBLIC' else y.grantee::regrole::text end)||'='||y.privilege_type||(case when y.is_grantable then '*' else '' end) z from pg_namespace x, aclexplode(coalesce(x.nspacl, acldefault('n', x.nspowner))) y where x.oid = sch.oid) w),'-') from sch
)
select cat, obj, def from linhas order by cat, obj;
