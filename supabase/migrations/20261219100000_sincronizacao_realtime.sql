-- Sincronização em tempo real (pedido da ana, 19/12/2026): o motor comum/sincronizador.js ouve postgres_changes e, quando o
-- Realtime cai, lê só o que mudou (carimbo > última leitura). Para isso:
--  1) entram na publicação supabase_realtime as tabelas que a app passa a acompanhar e ainda não estavam:
--     propostas, recibos_armazem, manifestos, encomendas_diretas (o RLS continua a decidir quem recebe cada linha);
--  2) notificacoes ganha updated_at (marcar como lida não mudava nenhuma data, o polling incremental não dava por isso);
--  3) encomendas_diretas tinha a coluna updated_at mas nenhum gatilho a atualizá-la.
-- Idempotente. Sem mudanças de permissões.

do $$
declare t text;
begin
  foreach t in array array['propostas','recibos_armazem','manifestos','encomendas_diretas'] loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table only public.%I', t);
    end if;
  end loop;
end $$;

alter table public.notificacoes add column if not exists updated_at timestamptz;
update public.notificacoes set updated_at = coalesce(lida_em, created_at) where updated_at is null;
alter table public.notificacoes alter column updated_at set default now(), alter column updated_at set not null;
drop trigger if exists trg_updated_at on public.notificacoes;
create trigger trg_updated_at before update on public.notificacoes for each row execute function private.set_updated_at();
create index if not exists notificacoes_updated_at_idx on public.notificacoes (updated_at);

drop trigger if exists trg_updated_at on public.encomendas_diretas;
create trigger trg_updated_at before update on public.encomendas_diretas for each row execute function private.set_updated_at();
