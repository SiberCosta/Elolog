-- Elolog — linha de base: início. Repõe as permissões por omissão que a produção tem para o papel postgres no esquema public
-- (o papel anon não recebe nada automaticamente; authenticated não recebe TRUNCATE). Sem isto, uma base nova daria a anon
-- acesso a todas as tabelas e funções criadas a seguir. As permissões de cada objeto vêm depois, do próprio esquema exportado.
alter default privileges for role postgres in schema public revoke all on tables from anon;
alter default privileges for role postgres in schema public revoke all on functions from anon;
alter default privileges for role postgres in schema public revoke all on sequences from anon;
alter default privileges for role postgres in schema public revoke truncate on tables from authenticated;
