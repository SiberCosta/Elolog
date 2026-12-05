-- Elolog — linha de base: início. Durante a criação dos objetos, o papel postgres não dá permissões automáticas a ninguém no
-- esquema public: cada objeto fica só com as permissões que o esquema exportado lhe dá (como na produção).
-- No fim (linha-de-base-depois.sql) repõem-se as permissões por omissão que a produção tem hoje.
alter default privileges for role postgres in schema public revoke all on tables from anon, authenticated, service_role;
alter default privileges for role postgres in schema public revoke all on sequences from anon, authenticated, service_role;
alter default privileges for role postgres in schema public revoke all on functions from anon, authenticated, service_role, public;
