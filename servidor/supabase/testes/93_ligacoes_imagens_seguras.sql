-- Teste 93: migração 20261218600000 (N-05): ligações do site sem «//» nem «/\» e imagens só do armazenamento da ELOLog.
-- Escreve como o administrador da plataforma (pela API, com RLS). Usa os dados sintéticos. Transação desfeita no fim.
begin;
do $teste$
declare
  ad constant uuid := 'a0000000-0000-4000-8000-000000000001';  -- administrador da plataforma de teste
  ep constant uuid := 'b0000000-0000-4000-8000-000000000001';  -- Transportes Teste (aprovada)
  base constant text := 'https://wcggcpdiswbzrdpwgdpb.supabase.co/storage/v1/object/public/site-publico/';
  o text := ''; ok int := 0; falhas int := 0; r text; t text; lig text; recusadas text[]; aceites text[];
begin
  execute $f$ create function pg_temp.chama(p_user uuid, p_sql text) returns text language plpgsql as $b$
  declare v text; begin
    perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
    set local role authenticated;
    begin execute p_sql into v; v := 'OK:' || coalesce(v, ''); exception when others then v := 'ERRO:' || sqlerrm; end;
    reset role; perform set_config('request.jwt.claims', '', true);
    return v; end $b$ $f$;
  grant execute on function pg_temp.chama(uuid, text) to authenticated;

  -- 1: ligações para outro domínio são recusadas
  recusadas := array['//exemplo.invalid', '//exemplo.invalid/x', '/\exemplo.invalid', 'https://elolog.pt.exemplo.invalid', 'javascript:alert(1)'];
  t := '';
  foreach lig in array recusadas loop
    r := pg_temp.chama(ad, format($$insert into public.site_publicacoes (tipo, titulo, ligacao) values ('novidade', 'Ligação 93', %L) returning id$$, lig));
    if r not like 'ERRO:%site_publicacoes_ligacao_check%' then t := t || ' [' || lig || ' → ' || left(r, 40) || ']'; end if;
  end loop;
  o := o || E'\n1 recusadas:' || coalesce(nullif(t, ''), ' todas'); if t = '' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 2: ligações do site ELOLog continuam aceites
  aceites := array['/', '/site/simulador.html', '#prestadores', '../site/inicio.html', 'https://elolog.pt', 'https://www.elolog.pt/app/area-cliente.html'];
  t := '';
  foreach lig in array aceites loop
    r := pg_temp.chama(ad, format($$insert into public.site_publicacoes (tipo, titulo, ligacao) values ('novidade', 'Ligação 93', %L) returning id$$, lig));
    if r not like 'OK:%' then t := t || ' [' || lig || ' → ' || left(r, 60) || ']'; end if;
  end loop;
  o := o || E'\n2 aceites:' || coalesce(nullif(t, ''), ' todas'); if t = '' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 3: imagem de outro projeto Supabase ou com «..» é recusada; a do projeto ELOLog é aceite
  r := pg_temp.chama(ad, $$insert into public.site_publicacoes (tipo, titulo, imagem) values ('novidade', 'Imagem 93',
         'https://outroprojeto.supabase.co/storage/v1/object/public/site-publico/publicacoes/a.png') returning id$$)
    || '|' || pg_temp.chama(ad, format($$insert into public.site_publicacoes (tipo, titulo, imagem) values ('novidade', 'Imagem 93', %L) returning id$$, base || 'publicacoes/..png'))
    || '|' || pg_temp.chama(ad, format($$insert into public.site_publicacoes (tipo, titulo, imagem) values ('novidade', 'Imagem 93', %L) returning 'aceite'$$, base || 'publicacoes/foto-93.webp'));
  o := o || E'\n3 imagem: ' || left(r, 200);
  if r like 'ERRO:%site_publicacoes_imagem_check%|ERRO:%site_publicacoes_imagem_check%|OK:aceite' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 4: logótipo do prestador: o mesmo para prestador_classificacao.logo
  r := pg_temp.chama(ad, format($$insert into public.prestador_classificacao (empresa_id, logo) values (%L, 'https://outroprojeto.supabase.co/storage/v1/object/public/site-publico/l.png')
         on conflict (empresa_id) do update set logo = excluded.logo returning 'gravado'$$, ep))
    || '|' || pg_temp.chama(ad, format($$insert into public.prestador_classificacao (empresa_id, logo) values (%L, %L)
         on conflict (empresa_id) do update set logo = excluded.logo returning 'aceite'$$, ep, base || 'logos/empresa-93.png'));
  o := o || E'\n4 logótipo: ' || left(r, 200);
  if r like 'ERRO:%prestador_classificacao_logo_check%|OK:aceite' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $teste$;
rollback;
