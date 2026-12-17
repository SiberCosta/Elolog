-- Teste 88: migração 20261218100000 (Centro de Comando): admin_ocorrencias lista as ocorrências de todas as empresas,
-- só para a administração da ELOLog, com filtros e paginação no servidor. Usa os dados sintéticos (EL-TESTE-0001).
-- Transação desfeita no fim.
begin;
do $teste$
declare
  ad constant uuid := 'a0000000-0000-4000-8000-000000000001';  -- administrador da plataforma de teste
  ea constant uuid := 'b0000000-0000-4000-8000-000000000001';
  fa constant uuid := 'e0000000-0000-4000-8000-000000000005';  -- financeiro da empresa de teste
  c1 constant uuid := 'c0000000-0000-4000-8000-000000000001';  -- cliente dono de EL-TESTE-0001
  en encomendas; o text := ''; ok int := 0; falhas int := 0; r text;
begin
  execute $f$ create function pg_temp.chama(p_user uuid, p_sql text, p_aal text default 'aal2') returns text language plpgsql as $b$
  declare v text; begin
    perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)::text, true);
    set local role authenticated;
    begin execute p_sql into v; v := 'OK:' || coalesce(v, ''); exception when others then v := 'ERRO:' || sqlerrm; end;
    reset role; perform set_config('request.jwt.claims', '', true);
    return v; end $b$ $f$;
  grant execute on function pg_temp.chama(uuid, text, text) to authenticated;

  select * into en from encomendas where codigo = 'EL-TESTE-0001';
  if en.id is null then raise exception 'RELATORIO sem encomenda de teste'; end if;
  insert into ocorrencias (codigo, encomenda_id, empresa_id, tipo, gravidade, estado, descricao)
    values ('OC-T88-1', en.id, ea, 'atraso', 'baixa', 'resolvida', 'Atraso resolvido 88'),
           ('OC-T88-2', en.id, ea, 'dano', 'critica', 'aberta', 'Caixa partida 88 100%_x'),
           ('OC-T88-3', en.id, ea, 'documentacao', 'media', 'em_resolucao', 'Falta fatura 88');

  -- 1: o administrador vê as três, abertas primeiro e a crítica à frente
  r := pg_temp.chama(ad, $$select (j->>'total') || ':' || (j->'linhas'->0->>'codigo') from public.admin_ocorrencias(p_texto => '88') j$$);
  o := o || E'\n1 administrador: ' || r; if r = 'OK:3:OC-T88-2' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 2: filtro «abertas» junta aberta e em_resolucao
  r := pg_temp.chama(ad, $$select j->>'total' from public.admin_ocorrencias(p_estado => 'abertas', p_texto => '88') j$$);
  o := o || E'\n2 abertas: ' || r; if r = 'OK:2' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 3: gravidade, tipo e paginação
  r := pg_temp.chama(ad, $$select (select j->>'total' from public.admin_ocorrencias(p_gravidade => 'media', p_tipo => 'documentacao', p_texto => '88') j)
                             || ':' || (select jsonb_array_length(j->'linhas') from public.admin_ocorrencias(p_texto => '88', p_limite => 2, p_desvio => 2) j)$$);
  o := o || E'\n3 filtros e página: ' || r; if r = 'OK:1:1' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 4: «%» e «_» na pesquisa são texto, não curingas
  r := pg_temp.chama(ad, $$select (select j->>'total' from public.admin_ocorrencias(p_texto => '100%_x') j) || ':' || (select j->>'total' from public.admin_ocorrencias(p_texto => '1_0') j)$$);
  o := o || E'\n4 pesquisa literal: ' || r; if r = 'OK:1:0' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 5: a linha traz o código da encomenda e o prestador
  r := pg_temp.chama(ad, $$select (j->'linhas'->0->>'encomenda') || ':' || ((j->'linhas'->0->>'prestador') is not null) from public.admin_ocorrencias(p_texto => 'OC-T88-1') j$$);
  o := o || E'\n5 contexto: ' || r; if r = 'OK:EL-TESTE-0001:true' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 6: funcionário de uma empresa é recusado
  r := pg_temp.chama(fa, $$select j->>'total' from public.admin_ocorrencias() j$$);
  o := o || E'\n6 funcionário: ' || left(r, 40); if r like 'ERRO:Só a administração%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 7: cliente é recusado
  r := pg_temp.chama(c1, $$select j->>'total' from public.admin_ocorrencias() j$$);
  o := o || E'\n7 cliente: ' || left(r, 40); if r like 'ERRO:Só a administração%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 8: com o MFA exigido (como na produção), administrador sem segundo fator (aal1) é recusado
  insert into private.plataforma_config (chave, valor) values ('exigir_mfa_admin', 'true')
    on conflict (chave) do update set valor = excluded.valor;
  r := pg_temp.chama(ad, $$select j->>'total' from public.admin_ocorrencias() j$$, 'aal1');
  o := o || E'\n8 sem MFA: ' || left(r, 40);
  if r like 'ERRO:Só a administração%'
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 9: anónimos não executam a função
  if not has_function_privilege('anon', 'public.admin_ocorrencias(text,text,text,text,integer,integer)', 'EXECUTE')
     and has_function_privilege('authenticated', 'public.admin_ocorrencias(text,text,text,text,integer,integer)', 'EXECUTE')
  then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n9 FALHA permissões'; end if;
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $teste$;
rollback;
