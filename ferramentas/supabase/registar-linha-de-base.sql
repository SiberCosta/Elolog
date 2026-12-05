-- Elolog — registar a linha de base no histórico de migrações da PRODUÇÃO (só a tabela supabase_migrations.schema_migrations).
-- Não cria, altera nem apaga nenhum objeto do esquema nem nenhum dado das aplicações. Corre numa só transação.
-- Uso (psql): psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 -v ficheiro=supabase/migrations/20261205000000_linha_de_base.sql -f este_ficheiro
\set ON_ERROR_STOP on
\set conteudo `cat :ficheiro`
begin;
lock table supabase_migrations.schema_migrations in exclusive mode;
do $$ begin
  if (select count(*) from supabase_migrations.schema_migrations) <> 86
     or (select max(version) from supabase_migrations.schema_migrations) <> '20261203200941' then
    raise exception 'O histórico mudou desde a validação (esperado: 86 entradas, última 20261203200941). Nada foi alterado.';
  end if;
  if to_regclass('supabase_migrations.schema_migrations_copia_20261205') is not null then
    raise exception 'A cópia schema_migrations_copia_20261205 já existe. Nada foi alterado.';
  end if;
end $$;
-- 1) cópia integral do histórico atual (para reverter)
create table supabase_migrations.schema_migrations_copia_20261205 as table supabase_migrations.schema_migrations;
-- 2) as 86 entradas antigas deixam o histórico ativo (equivale a «supabase migration repair --status reverted»)
delete from supabase_migrations.schema_migrations;
-- 3) a linha de base passa a ser a única migração aplicada (equivale a «supabase migration repair --status applied 20261205000000»)
insert into supabase_migrations.schema_migrations (version, statements, name, created_by)
values ('20261205000000', array[:'conteudo'], 'linha_de_base', 'linha-de-base-elolog');
select (select count(*) from supabase_migrations.schema_migrations_copia_20261205) as copia,
       (select count(*) from supabase_migrations.schema_migrations) as historico,
       (select length(statements[1]) from supabase_migrations.schema_migrations where version = '20261205000000') as bytes;
commit;
