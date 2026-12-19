-- Teste 96: migração 20261219110000 (chat interno em tempo real por avisos privados).
-- As tabelas do chat continuam fechadas; cada mensagem nova gera um aviso só para os canais «chat:<id>» de quem participa;
-- cada utilizador só lê os avisos do seu canal. Transação desfeita no fim.
begin;
do $teste$
declare ok int := 0; falhas int := 0; o text := ''; u1 uuid; u2 uuid; u3 uuid; g uuid; n int;
begin
  if exists (select 1 from pg_trigger where tgrelid = 'public.chat_mensagens'::regclass and tgname = 'trg_chat_avisar')
    then ok := ok + 1; else falhas := falhas + 1; o := o || E'\nFALHA gatilho em chat_mensagens'; end if;
  if exists (select 1 from pg_trigger where tgrelid = 'public.chat_grupo_mensagens'::regclass and tgname = 'trg_chat_avisar')
    then ok := ok + 1; else falhas := falhas + 1; o := o || E'\nFALHA gatilho em chat_grupo_mensagens'; end if;
  if not exists (select 1 from pg_policies where schemaname = 'public' and tablename in ('chat_mensagens', 'chat_grupo_mensagens'))
    then ok := ok + 1; else falhas := falhas + 1; o := o || E'\nFALHA as tabelas do chat ganharam políticas'; end if;
  if not has_table_privilege('authenticated', 'public.chat_mensagens', 'select') and not has_table_privilege('authenticated', 'public.chat_grupo_mensagens', 'select')
    then ok := ok + 1; else falhas := falhas + 1; o := o || E'\nFALHA leitura direta das tabelas do chat'; end if;

  u1 := gen_random_uuid(); u2 := gen_random_uuid(); u3 := gen_random_uuid();
  insert into auth.users (id, email) values (u1, 't96a-' || u1 || '@teste.pt'), (u2, 't96b-' || u2 || '@teste.pt'), (u3, 't96c-' || u3 || '@teste.pt');
  if to_regclass('realtime.messages') is not null and to_regprocedure('realtime.send(jsonb,text,text,boolean)') is not null then
    if exists (select 1 from pg_policies where schemaname = 'realtime' and tablename = 'messages' and policyname = 'chat_ouvir_o_meu_canal' and cmd = 'SELECT')
      then ok := ok + 1; else falhas := falhas + 1; o := o || E'\nFALHA política do canal privado'; end if;
    insert into public.chat_mensagens (de, para, texto) values (u1, u2, 'Teste 96');
    if exists (select 1 from realtime.messages where topic = 'chat:' || u2 and event = 'chat' and private and payload->>'conversa' = 'p:' || u1)
      then ok := ok + 1; else falhas := falhas + 1; o := o || E'\nFALHA aviso para o destinatário'; end if;
    if exists (select 1 from realtime.messages where topic = 'chat:' || u1 and event = 'chat' and payload->>'conversa' = 'p:' || u2)
      then ok := ok + 1; else falhas := falhas + 1; o := o || E'\nFALHA aviso para quem enviou'; end if;
    if not exists (select 1 from realtime.messages where topic like 'chat:%' and payload::text like '%Teste 96%')
      then ok := ok + 1; else falhas := falhas + 1; o := o || E'\nFALHA o aviso leva o texto da mensagem'; end if;

    insert into public.chat_grupos (org, nome, criado_por) values ('teste96', 'Grupo 96', u1) returning id into g;
    insert into public.chat_grupo_membros (grupo_id, user_id) values (g, u1), (g, u2);
    insert into public.chat_grupo_mensagens (grupo_id, de, texto) values (g, u1, 'Teste 96 grupo');
    if (select count(distinct topic) from realtime.messages where event = 'chat' and payload->>'conversa' = 'g:' || g and topic in ('chat:' || u1, 'chat:' || u2)) = 2
      then ok := ok + 1; else falhas := falhas + 1; o := o || E'\nFALHA aviso do grupo aos membros'; end if;
    if not exists (select 1 from realtime.messages where topic = 'chat:' || u3)
      then ok := ok + 1; else falhas := falhas + 1; o := o || E'\nFALHA aviso a quem não é do grupo'; end if;

    perform set_config('request.jwt.claims', json_build_object('sub', u2, 'role', 'authenticated')::text, true);
    perform set_config('realtime.topic', 'chat:' || u2, true);
    set local role authenticated;
    select count(*) into n from realtime.messages where topic = 'chat:' || u2;
    reset role;
    if n > 0 then ok := ok + 1; else falhas := falhas + 1; o := o || E'\nFALHA o destinatário não lê o seu canal'; end if;

    perform set_config('realtime.topic', 'chat:' || u1, true);
    set local role authenticated;
    select count(*) into n from realtime.messages where topic = 'chat:' || u1;
    reset role;
    if n = 0 then ok := ok + 1; else falhas := falhas + 1; o := o || E'\nFALHA um utilizador lê o canal de outro'; end if;
  else o := o || E'\nPENDENTE esta base não tem o Realtime (realtime.messages); avisos verificados só onde existe'; end if;
  raise notice '%', o || E'\nRELATORIO ok=' || ok || ' falhas=' || falhas;
end $teste$;
rollback;
