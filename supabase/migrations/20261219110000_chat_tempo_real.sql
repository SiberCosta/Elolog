-- Chat interno em tempo real (pedido da ana, 19/12/2026). As mensagens continuam fechadas: chat_mensagens e
-- chat_grupo_mensagens mantêm RLS sem políticas e só se leem pelas funções chat_conversa/chat_grupo_conversa.
-- Em vez de abrir leitura direta às tabelas (postgres_changes), cada mensagem nova manda um aviso Realtime
-- (broadcast) para o canal privado do destinatário, «chat:<user_id>». O aviso só diz qual conversa mudou
-- (sem texto); a app relê-a pelas funções de sempre. Só o próprio utilizador pode ouvir o seu canal.
-- Idempotente. Sem mudanças de permissões nas tabelas do chat.

create or replace function private.chat_avisar() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  begin
    if tg_table_name = 'chat_mensagens' then
      perform realtime.send(jsonb_build_object('conversa', 'p:' || new.de), 'chat', 'chat:' || new.para, true);
      perform realtime.send(jsonb_build_object('conversa', 'p:' || new.para), 'chat', 'chat:' || new.de, true);
    else
      perform realtime.send(jsonb_build_object('conversa', 'g:' || new.grupo_id), 'chat', 'chat:' || m.user_id, true)
        from chat_grupo_membros m where m.grupo_id = new.grupo_id;
    end if;
  exception when others then
    -- O aviso nunca impede a mensagem de ser gravada; a app continua a reler sozinha.
    raise warning 'chat_avisar: %', sqlerrm;
  end;
  return null;
end $$;
revoke all on function private.chat_avisar() from public;

drop trigger if exists trg_chat_avisar on public.chat_mensagens;
create trigger trg_chat_avisar after insert on public.chat_mensagens for each row execute function private.chat_avisar();
drop trigger if exists trg_chat_avisar on public.chat_grupo_mensagens;
create trigger trg_chat_avisar after insert on public.chat_grupo_mensagens for each row execute function private.chat_avisar();

-- Canais privados: cada utilizador só recebe o seu «chat:<id>». Os canais públicos que a app já usa não passam por aqui.
do $$
begin
  if to_regclass('realtime.messages') is not null then
    drop policy if exists chat_ouvir_o_meu_canal on realtime.messages;
    create policy chat_ouvir_o_meu_canal on realtime.messages for select to authenticated
      using (extension = 'broadcast' and realtime.topic() = 'chat:' || (select auth.uid())::text);
  end if;
end $$;
