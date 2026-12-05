-- Elolog — reverter o registo da linha de base: repõe exatamente as 86 entradas do histórico guardadas na cópia.
-- Só mexe na tabela supabase_migrations.schema_migrations. Corre numa só transação.
\set ON_ERROR_STOP on
begin;
lock table supabase_migrations.schema_migrations in exclusive mode;
do $$ begin
  if (select count(*) from supabase_migrations.schema_migrations_copia_20261205) <> 86 then
    raise exception 'A cópia não tem 86 entradas. Nada foi alterado.';
  end if;
end $$;
delete from supabase_migrations.schema_migrations;
insert into supabase_migrations.schema_migrations select * from supabase_migrations.schema_migrations_copia_20261205;
select count(*) as historico_reposto from supabase_migrations.schema_migrations;
commit;
