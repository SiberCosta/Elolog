# Ferramentas Supabase — linha de base

- **Linha de base** (`supabase/migrations/20261205000000_linha_de_base.sql`): esquema da produção (public, private) sem dados, com as permissões por omissão e o Storage (`linha-de-base-antes.sql` + dump + `linha-de-base-depois.sql`).
- **Validação**: o workflow `linha-de-base-esquema.yml` exporta o esquema, aplica-o numa base local e compara a impressão digital (`impressao-esquema.sql`, resumo em `impressao-resumo.sql`) com a produção. Em 05/12/2026: 2 464 objetos, 0 diferenças.
- **Registo na produção (feito a 05/12/2026, commit c5c314d)**: `registar-linha-de-base.sql` substituiu as 86 entradas antigas do histórico por `20261205000000 linha_de_base`. As 86 entradas estão em `supabase_migrations.schema_migrations_copia_20261205` — manter pelo menos 30 dias; só apagar com autorização.
- **Reverter**: `psql "$SUPABASE_DB_URL" -f ferramentas/supabase/reverter-linha-de-base.sql` (repõe as 86 entradas; não mexe no esquema).
- Migrações novas: `supabase/migrations/<data>_<nome>.sql` (formato da CLI). As antigas em `servidor/supabase/migrations/` ficam como histórico.
- **Testes SQL no CI** (job `testes-sql` em `verificar.yml`, base Supabase descartável, sem segredos): linha de base + `supabase/seed.sql` (só configuração de referência) → 1.ª fase `correr-testes-sql.py "$LOCAL"` → `supabase/testes-dados.sql` (dados sintéticos, emails `.invalid`, recusa-se se a base já tiver empresas) → 2.ª fase `correr-testes-sql.py "$LOCAL" --com-dados`. O executor recusa endereços `supabase.co`/`pooler`. Nunca correr contra a produção.
