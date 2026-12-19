-- Teste 95: migração 20261219100000 (sincronização em tempo real).
-- Publicação Realtime com as tabelas novas; notificacoes.updated_at muda ao marcar como lida (pelo próprio utilizador, com RLS);
-- encomendas_diretas atualiza updated_at. Transação desfeita no fim.
begin;
do $teste$
declare ok int := 0; falhas int := 0; o text := ''; t text; n uuid; antes timestamptz; depois timestamptz; u uuid;
begin
  foreach t in array array['encomendas','simulacoes','pagamentos','notificacoes','propostas','recibos_armazem','manifestos','encomendas_diretas'] loop
    if exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then ok := ok + 1;
    else falhas := falhas + 1; o := o || E'\nFALHA publicação sem ' || t; end if;
  end loop;
  if (select is_nullable = 'NO' and column_default like 'now()%' from information_schema.columns where table_schema = 'public' and table_name = 'notificacoes' and column_name = 'updated_at')
    then ok := ok + 1; else falhas := falhas + 1; o := o || E'\nFALHA notificacoes.updated_at'; end if;
  select id into u from auth.users limit 1;
  if u is not null then
    insert into public.notificacoes (user_id, tipo, titulo, corpo) values (u, 'alerta_seguranca', 'Teste 95', 'x') returning id into n;
    -- now() é fixo dentro da transação: recua o carimbo (o gatilho só corre em UPDATE, por isso desliga-se aqui só para preparar)
    alter table public.notificacoes disable trigger trg_updated_at;
    update public.notificacoes set updated_at = now() - interval '1 hour' where id = n returning updated_at into antes;
    alter table public.notificacoes enable trigger trg_updated_at;
    perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true);
    set local role authenticated;
    update public.notificacoes set lida_em = now() where id = n;
    reset role;
    select updated_at into depois from public.notificacoes where id = n;
    if depois > antes then ok := ok + 1; else falhas := falhas + 1; o := o || E'\nFALHA updated_at não mudou ao marcar como lida'; end if;
  else o := o || E'\nPENDENTE sem utilizadores nos dados de teste'; end if;
  if exists (select 1 from pg_trigger where tgrelid = 'public.encomendas_diretas'::regclass and tgname = 'trg_updated_at')
    then ok := ok + 1; else falhas := falhas + 1; o := o || E'\nFALHA gatilho updated_at em encomendas_diretas'; end if;
  raise notice '%', o || E'\nRELATORIO ok=' || ok || ' falhas=' || falhas;
end $teste$;
rollback;
