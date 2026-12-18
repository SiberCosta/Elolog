-- Teste 92: migração 20261218500000 (gestor de conteúdos do site, fase 5): rascunho, agendamento com hora, fixar, imagem,
-- pré-visualização só para a administração e auditoria. Usa os dados sintéticos. Transação desfeita no fim.
begin;
do $teste$
declare
  ad constant uuid := 'a0000000-0000-4000-8000-000000000001';  -- administrador da plataforma de teste
  c1 constant uuid := 'c0000000-0000-4000-8000-000000000001';  -- cliente de teste
  ep constant uuid := 'b0000000-0000-4000-8000-000000000001';  -- Transportes Teste (aprovada)
  o text := ''; ok int := 0; falhas int := 0; r text; n int; j jsonb; rasc uuid; pub uuid;
begin
  execute $f$ create function pg_temp.chama(p_user uuid, p_sql text) returns text language plpgsql as $b$
  declare v text; begin
    if p_user is null then perform set_config('request.jwt.claims', '', true); set local role anon;
    else perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
         set local role authenticated; end if;
    begin execute p_sql into v; v := 'OK:' || coalesce(v, ''); exception when others then v := 'ERRO:' || sqlerrm; end;
    reset role; perform set_config('request.jwt.claims', '', true);
    return v; end $b$ $f$;
  grant execute on function pg_temp.chama(uuid, text) to authenticated, anon;

  -- 1: o administrador cria um rascunho e uma publicada fixada (pela API, com as regras de RLS)
  r := pg_temp.chama(ad, format($$insert into public.site_publicacoes (tipo, titulo, texto, estado, empresa_id) values ('novidade', 'Rascunho 92', 'x', 'rascunho', %L) returning id$$, ep));
  rasc := nullif(substr(r, 4), '')::uuid;
  r := pg_temp.chama(ad, $$insert into public.site_publicacoes (tipo, titulo, estado, fixado, publico) values ('novidade', 'Fixada 92', 'publicado', true, 'ambos') returning id$$);
  pub := nullif(substr(r, 4), '')::uuid;
  o := o || E'\n1 criar: ' || coalesce(rasc::text, '?') || ' ' || coalesce(pub::text, r);
  if rasc is not null and pub is not null then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 2: o rascunho não aparece no site; a publicada aparece em primeiro (fixada), com empresa_id e imagem no JSON
  r := pg_temp.chama(null, $$select public.site_conteudo()::text$$); j := substr(r, 4)::jsonb;
  if not (j -> 'feed')::text like '%Rascunho 92%' and j -> 'feed' -> 0 ->> 'titulo' = 'Fixada 92' and (j -> 'feed' -> 0) ? 'imagem'
  then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n2 FALHA site: ' || left((j -> 'feed')::text, 200); end if;
  -- 3: agendada para daqui a uma hora e já terminada não aparecem; a que começou há um minuto aparece
  insert into public.site_publicacoes (tipo, titulo, inicio) values ('novidade', 'Futura 92', now() + interval '1 hour');
  insert into public.site_publicacoes (tipo, titulo, fim) values ('novidade', 'Terminada 92', now() - interval '1 minute');
  insert into public.site_publicacoes (tipo, titulo, inicio) values ('novidade', 'Agora 92', now() - interval '1 minute');
  r := pg_temp.chama(null, $$select public.site_conteudo()::text$$); j := substr(r, 4)::jsonb;
  if not (j -> 'feed')::text like '%Futura 92%' and not (j -> 'feed')::text like '%Terminada 92%' and (j -> 'feed')::text like '%Agora 92%'
  then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n3 FALHA agendamento'; end if;
  -- 4: imagem de fora do armazenamento site-publico e fim antes do início são recusados
  r := pg_temp.chama(ad, $$insert into public.site_publicacoes (tipo, titulo, imagem) values ('novidade', 'Imagem 92', 'https://exemplo.invalid/a.png') returning id$$)
       || '|' || pg_temp.chama(ad, $$insert into public.site_publicacoes (tipo, titulo, inicio, fim) values ('novidade', 'Datas 92', now(), now() - interval '1 hour') returning id$$);
  o := o || E'\n4 validação: ' || left(r, 120); if r like 'ERRO:%imagem%|ERRO:%site_publicacoes_check%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 5: a pré-visualização mostra o rascunho em primeiro só à administração
  r := pg_temp.chama(ad, format($$select public.site_conteudo_previa(%L)::text$$, rasc)); j := substr(r, 4)::jsonb;
  o := o || E'\n5 prévia: ' || left(r, 60);
  if j -> 'feed' -> 0 ->> 'titulo' = 'Rascunho 92' and j ->> 'previa' = rasc::text and (j -> 'feed' -> 0 ->> 'empresa_id')::uuid = ep
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 6: cliente e anónimo não pré-visualizam
  r := pg_temp.chama(c1, format($$select public.site_conteudo_previa(%L)::text$$, rasc)) || '|' || pg_temp.chama(null, format($$select public.site_conteudo_previa(%L)::text$$, rasc));
  o := o || E'\n6 sem acesso: ' || left(r, 90); if r like 'ERRO:Só a administração%|ERRO:%permission denied%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 7: a plataforma também ignora rascunhos
  update public.site_publicacoes set publico = 'ambos' where id = rasc;
  r := pg_temp.chama(c1, $$select public.plataforma_avisos()::text$$);
  if r like 'OK:%' and not r like '%Rascunho 92%' and r like '%Fixada 92%' then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n7 FALHA plataforma: ' || left(r, 120); end if;
  -- 8: o cliente não publica (RLS: só a administração altera)
  r := pg_temp.chama(c1, format($$with u as (update public.site_publicacoes set estado = 'publicado' where id = %L returning 1) select count(*)::text from u$$, rasc));
  select count(*) into n from public.site_publicacoes where id = rasc and estado = 'rascunho';
  o := o || E'\n8 cliente: ' || r; if r in ('OK:0') or r like 'ERRO:%' then if n = 1 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 9: publicar fica na auditoria, sem empresa_id (só a plataforma a lê)
  r := pg_temp.chama(ad, format($$with u as (update public.site_publicacoes set estado = 'publicado' where id = %L returning 1) select count(*)::text from u$$, rasc));
  select count(*) into n from public.auditoria where entidade = 'site_publicacoes' and entidade_id = rasc::text and acao = 'update'
     and depois ->> 'estado' = 'publicado' and empresa_id is null and user_id = ad;
  o := o || E'\n9 auditoria: ' || r || ':' || n; if r = 'OK:1' and n = 1 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 10: tipos e permissões
  select count(*) into n from information_schema.columns where table_schema = 'public' and table_name = 'site_publicacoes'
     and column_name in ('inicio', 'fim') and data_type = 'timestamp with time zone';
  if n = 2 and not has_function_privilege('anon', 'public.site_conteudo_previa(uuid)', 'EXECUTE')
     and has_function_privilege('authenticated', 'public.site_conteudo_previa(uuid)', 'EXECUTE')
     and not has_function_privilege('authenticated', 'private.site_novidade_json(public.site_publicacoes)', 'EXECUTE')
     and has_function_privilege('anon', 'public.site_conteudo()', 'EXECUTE')
  then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n10 FALHA tipos/permissões ' || n; end if;
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $teste$;
rollback;
