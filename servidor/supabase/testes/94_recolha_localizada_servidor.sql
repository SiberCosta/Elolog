-- Teste 94: migração 20261218700000 (N-02): a localização da morada de recolha que entra no preço é a do servidor.
-- O cliente não consegue escrever as coordenadas; sem morada localizada, o pedido com recolha chega sem preço automático.
-- Usa os dados sintéticos. Transação desfeita no fim.
begin;
do $teste$
declare
  c1 constant uuid := 'c0000000-0000-4000-8000-000000000001';  -- cliente de teste
  ep constant uuid := 'b0000000-0000-4000-8000-000000000001';  -- Transportes Teste (aprovada, tarifa Lisboa → São Tomé)
  o text := ''; ok int := 0; falhas int := 0; r text; s1 uuid; s2 uuid; v record;
  ins constant text := $$insert into public.simulacoes (cliente_id, origem, destino, tipo_carga, quantidade, peso_kg, volume_m3, recolha_na_morada,
      recolha_distancia_km, morada_recolha, recolha_lat, recolha_lon) values (%L, 'Lisboa', 'São Tomé', 'Carga', 1, 100, 2, true, 0, %L, 38.7200, -9.1400) returning id$$;
begin
  execute $f$ create function pg_temp.chama(p_user uuid, p_sql text) returns text language plpgsql as $b$
  declare v text; begin
    if p_user is null then set local role service_role;
    else perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal1')::text, true);
         set local role authenticated; end if;
    begin execute p_sql into v; v := 'OK:' || coalesce(v, ''); exception when others then v := 'ERRO:' || sqlerrm; end;
    reset role; perform set_config('request.jwt.claims', '', true);
    return v; end $b$ $f$;
  grant execute on function pg_temp.chama(uuid, text) to authenticated, service_role;
  -- armazém do prestador em Lisboa: a recolha passa a contar distância
  insert into public.armazens (empresa_id, nome, morada, latitude, longitude, ativo) values (ep, 'Armazém 94', 'Lisboa', 38.75, -9.15, true);

  -- 1: as coordenadas escritas pelo cliente são ignoradas
  r := pg_temp.chama(c1, format(ins, c1, 'Rua 94, Lisboa')); s1 := nullif(substr(r, 4), '')::uuid;
  select recolha_lat, recolha_lon into v from public.simulacoes where id = s1;
  o := o || E'\n1 cliente escreve coordenadas: ' || left(r, 60) || ' → ' || coalesce(v.recolha_lat::text, 'null');
  if s1 is not null and v.recolha_lat is null and v.recolha_lon is null then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 2: o cliente não escreve as colunas do servidor nem chama a função de serviço
  r := pg_temp.chama(c1, format($$update public.simulacoes set recolha_lat_srv = 1 where id = %L returning id$$, s1))
       || '|' || pg_temp.chama(c1, format($$select public.servico_recolha_localizada(%L, %L, 'Rua 94, Lisboa', 38.7, -9.1)::text$$, s1, c1));
  o := o || E'\n2 sem permissão: ' || left(r, 120);
  if r like 'ERRO:%permission denied%|ERRO:%permission denied%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 3: o servidor localiza a morada; as coordenadas usadas passam a ser as do servidor
  r := pg_temp.chama(null, format($$select public.servico_recolha_localizada(%L, %L, 'Rua 94, Lisboa', 38.7300, -9.1500)::text$$, s1, c1));
  select recolha_lat, recolha_lon into v from public.simulacoes where id = s1;
  o := o || E'\n3 servidor: ' || r || ' → ' || coalesce(v.recolha_lat::text, 'null');
  if r = 'OK:true' and v.recolha_lat = 38.7300 and v.recolha_lon = -9.1500 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 4: o cliente tenta mudar as coordenadas: ficam as do servidor
  r := pg_temp.chama(c1, format($$update public.simulacoes set recolha_lat = 38.75, recolha_lon = -9.15 where id = %L returning recolha_lat::text$$, s1));
  o := o || E'\n4 cliente muda coordenadas: ' || r; if r = 'OK:38.7300' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 5: a morada muda: as coordenadas deixam de valer; a função recusa a morada antiga e outro cliente
  r := pg_temp.chama(c1, format($$update public.simulacoes set morada_recolha = 'Rua 94-B, Porto' where id = %L returning coalesce(recolha_lat::text, 'null')$$, s1))
       || '|' || pg_temp.chama(null, format($$select public.servico_recolha_localizada(%L, %L, 'Rua 94, Lisboa', 38.73, -9.15)::text$$, s1, c1))
       || '|' || pg_temp.chama(null, format($$select public.servico_recolha_localizada(%L, %L, 'Rua 94-B, Porto', 41.15, -8.61)::text$$, s1, gen_random_uuid()));
  o := o || E'\n5 morada nova: ' || r; if r = 'OK:null|OK:false|OK:false' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 6: enviada sem morada localizada: chega sem preço automático (pedido de cotação)
  r := pg_temp.chama(c1, format($$select coalesce(preco_estimado::text, 'sem preço') from public.enviar_simulacao(%L, %L)$$, s1, ep));
  o := o || E'\n6 enviar sem localização: ' || r; if r = 'OK:sem preço' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 7: enviada com a morada localizada pelo servidor: preço calculado e coordenadas do servidor mantidas
  r := pg_temp.chama(c1, format(ins, c1, 'Avenida 94, Lisboa')); s2 := nullif(substr(r, 4), '')::uuid;
  perform pg_temp.chama(null, format($$select public.servico_recolha_localizada(%L, %L, 'Avenida 94, Lisboa', 38.7400, -9.1600)::text$$, s2, c1));
  r := pg_temp.chama(c1, format($$select coalesce(preco_estimado::text, 'sem preço') || '/' || coalesce(recolha_lat::text, 'null') from public.enviar_simulacao(%L, %L)$$, s2, ep));
  o := o || E'\n7 enviar localizada: ' || r; if r like 'OK:%/38.7400' and r not like 'OK:sem preço%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $teste$;
rollback;
