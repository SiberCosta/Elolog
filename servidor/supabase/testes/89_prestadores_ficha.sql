-- Teste 89: migração 20261218200000 (fase 3, Prestadores): ficha do prestador só para a administração da ELOLog,
-- apresentação no site validada no servidor (só prestadores aprovados e com subscrição ativa) e auditoria do site.
-- Usa os dados sintéticos (Transportes Teste, aprovada e com subscrição ativa). Transação desfeita no fim.
begin;
do $teste$
declare
  ad constant uuid := 'a0000000-0000-4000-8000-000000000001';  -- administrador (papel admin) da plataforma de teste
  ap constant uuid := 'a0000000-0000-4000-8000-000000000089';  -- membro da plataforma com papel «apoio»
  ea constant uuid := 'b0000000-0000-4000-8000-000000000001';  -- prestador aprovado
  ep constant uuid := 'b0000000-0000-4000-8000-000000000089';  -- prestador pendente (sem aprovação)
  e3 constant uuid := 'b0000000-0000-4000-8000-000000000890';  -- segundo prestador aprovado
  fa constant uuid := 'e0000000-0000-4000-8000-000000000005';  -- financeiro da empresa de teste
  c1 constant uuid := 'c0000000-0000-4000-8000-000000000001';  -- cliente
  o text := ''; ok int := 0; falhas int := 0; r text; n int;
begin
  execute $f$ create function pg_temp.chama(p_user uuid, p_sql text) returns text language plpgsql as $b$
  declare v text; begin
    perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
    set local role authenticated;
    begin execute p_sql into v; v := 'OK:' || coalesce(v, ''); exception when others then v := 'ERRO:' || sqlerrm; end;
    reset role; perform set_config('request.jwt.claims', '', true);
    return v; end $b$ $f$;
  grant execute on function pg_temp.chama(uuid, text) to authenticated;

  insert into auth.users (id, email) values (ap, 'apoio89@teste.invalid');
  insert into public.administradores_plataforma (user_id, nome, email, papel, ativo) values (ap, 'Apoio 89', 'apoio89@teste.invalid', 'apoio', true);
  insert into public.empresas (id, nome, nif, email, estado, cidade) values
    (ep, 'Pendente 89 Lda', '999999989', 'p89@teste.invalid', 'pendente', 'Porto'),
    (e3, 'Segundo 89 Lda', '999999890', 's89@teste.invalid', 'aprovada', 'Faro');
  insert into public.subscricoes (empresa_id, plano_id, estado, valor) select e3, id, 'ativa', 0 from public.planos where nome = 'Básico';
  delete from public.site_definicoes where chave = 'prestadores';

  -- 1: o administrador lê a ficha completa do prestador aprovado
  r := pg_temp.chama(ad, format($$select (j->'empresa'->>'nome') || ':' || (j->'site'->>'disponivel') || ':' || ((j->'encomendas'->>'total')::int >= 1)
                                  || ':' || (jsonb_array_length(j->'servicos'->'tarifas') >= 1) from public.admin_prestador_ficha(%L) j$$, ea));
  o := o || E'\n1 ficha: ' || r; if r = 'OK:Transportes Teste Lda:true:true:true' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 2 e 3: funcionário de empresa e cliente são recusados
  r := pg_temp.chama(fa, format($$select 1 from public.admin_prestador_ficha(%L)$$, ea));
  o := o || E'\n2 funcionário: ' || left(r, 40); if r like 'ERRO:Só a administração%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  r := pg_temp.chama(c1, format($$select 1 from public.admin_prestador_ficha(%L)$$, ea));
  o := o || E'\n3 cliente: ' || left(r, 40); if r like 'ERRO:Só a administração%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 4: destacar dois prestadores aprovados e trocar a ordem
  r := pg_temp.chama(ad, format($$select (public.site_prestador_apresentacao(%L, 'destacar'))::text$$, ea));
  r := pg_temp.chama(ad, format($$select (public.site_prestador_apresentacao(%L, 'destacar'))::text$$, e3));
  r := pg_temp.chama(ad, format($$select public.site_prestador_apresentacao(%L, 'subir')->'escolhidos'->>0$$, e3));
  o := o || E'\n4 destacar e subir: ' || r; if r = 'OK:' || e3 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 5: a ficha mostra a posição no site
  r := pg_temp.chama(ad, format($$select (j->'site'->>'posicao') || ':' || (j->'site'->>'destacados') from public.admin_prestador_ficha(%L) j$$, ea));
  o := o || E'\n5 posição: ' || r; if r = 'OK:2:2' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 6: prestador sem aprovação não pode ser destacado pela função
  r := pg_temp.chama(ad, format($$select (public.site_prestador_apresentacao(%L, 'destacar'))::text$$, ep));
  o := o || E'\n6 pendente pela função: ' || left(r, 50); if r like 'ERRO:Só prestadores aprovados%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 7: nem por escrita direta em site_definicoes (ecrã antigo ou API)
  r := pg_temp.chama(ad, format($$update public.site_definicoes set valor = jsonb_set(valor, '{escolhidos}', (valor->'escolhidos') || to_jsonb(%L::text)) where chave = 'prestadores' returning 1$$, ep));
  o := o || E'\n7 pendente direto: ' || left(r, 50); if r like 'ERRO:Só prestadores aprovados%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 8: nem uma publicação ativa sobre o prestador pendente
  r := pg_temp.chama(ad, format($$insert into public.site_publicacoes (tipo, titulo, texto, empresa_id, ativo, publico, para) values ('destaque', 'Destaque 89', 'x', %L, true, 'site', 'todos') returning 1$$, ep));
  o := o || E'\n8 publicação pendente: ' || left(r, 50); if r like 'ERRO:Só prestadores aprovados%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 9: texto de destaque do aprovado cria a publicação e a ficha mostra-o
  r := pg_temp.chama(ad, format($$select public.site_prestador_apresentacao(%L, 'texto', ' Serviço fiável 89 ')::text$$, ea));
  r := pg_temp.chama(ad, format($$select j->'site'->>'texto' from public.admin_prestador_ficha(%L) j$$, ea));
  o := o || E'\n9 texto: ' || r; if r = 'OK:Serviço fiável 89' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 10: um destacado que entretanto foi suspenso não impede guardar o resto (e ocultar tira-o dos destaques)
  update public.empresas set estado = 'suspensa' where id = e3;
  r := pg_temp.chama(ad, format($$select (j->'escolhidos')::text || (j->'ocultos')::text from public.site_prestador_apresentacao(%L, 'ocultar') j$$, ea));
  o := o || E'\n10 ocultar com suspenso: ' || r; if r = format('OK:["%s"]["%s"]', e3, ea) then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 11: o papel «apoio» da plataforma não muda a apresentação no site
  r := pg_temp.chama(ap, format($$select public.site_prestador_apresentacao(%L, 'mostrar')::text$$, ea));
  o := o || E'\n11 apoio: ' || left(r, 50); if r like 'ERRO:Só um administrador%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 12: as alterações ao site ficam na auditoria
  select count(*) into n from public.auditoria where entidade in ('site_definicoes', 'site_publicacoes') and user_id = ad;
  o := o || E'\n12 auditoria: ' || n; if n >= 5 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 13: a auditoria do site e da classificação nunca fica com empresa_id (a política auditoria_empresa daria a leitura ao prestador)
  --     e site_definicoes fica identificada pela chave (Conselho C1/C2)
  insert into public.prestador_classificacao (empresa_id, nivel, nota_interna) values (ea, 'ouro', 'Nota interna 89')
    on conflict (empresa_id) do update set nota_interna = excluded.nota_interna;
  select count(*) into n from public.auditoria
   where entidade in ('site_definicoes', 'site_publicacoes', 'prestador_classificacao') and empresa_id is not null and created_at >= now();
  r := (select string_agg(distinct coalesce(entidade_id, 'null'), ',') from public.auditoria where entidade = 'site_definicoes' and created_at >= now());
  o := o || E'\n13 auditoria só da plataforma: ' || n || ':' || coalesce(r, '');
  if n = 0 and r = 'prestadores' and exists (select 1 from public.auditoria where entidade = 'prestador_classificacao' and entidade_id = ea::text and created_at >= now())
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 14: anónimos não executam as funções
  if not has_function_privilege('anon', 'public.admin_prestador_ficha(uuid)', 'EXECUTE')
     and not has_function_privilege('anon', 'public.site_prestador_apresentacao(uuid,text,text)', 'EXECUTE')
     and has_function_privilege('authenticated', 'public.admin_prestador_ficha(uuid)', 'EXECUTE')
  then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n14 FALHA permissões'; end if;
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $teste$;
rollback;
