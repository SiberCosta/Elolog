-- Teste 91: migração 20261218400000: cliente bloqueado é recusado pelo servidor (pré-pedido do PostgREST e pagamentos),
-- bloqueio com motivo por admin_cliente_estado. Usa os dados sintéticos. Transação desfeita no fim.
begin;
do $teste$
declare
  ad constant uuid := 'a0000000-0000-4000-8000-000000000001';  -- administrador da plataforma de teste
  ap constant uuid := 'a0000000-0000-4000-8000-000000000091';  -- membro da plataforma com papel «apoio»
  fa constant uuid := 'e0000000-0000-4000-8000-000000000005';  -- financeiro da empresa de teste
  c1 constant uuid := 'c0000000-0000-4000-8000-000000000001';  -- cliente dono de EL-TESTE-0001
  o text := ''; ok int := 0; falhas int := 0; r text; n int; en uuid;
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
  insert into auth.users (id, email) values (ap, 'apoio91@teste.invalid');
  insert into public.administradores_plataforma (user_id, nome, email, papel, ativo) values (ap, 'Apoio 91', 'apoio91@teste.invalid', 'apoio', true);
  select id into en from public.encomendas where codigo = 'EL-TESTE-0001';

  -- 1: cliente ativo passa no pré-pedido
  r := pg_temp.chama(c1, $$select public.verificar_pedido()::text$$);
  o := o || E'\n1 ativo: ' || r; if r = 'OK:' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 2: bloquear sem motivo é recusado
  r := pg_temp.chama(ad, format($$select public.admin_cliente_estado(%L, true, ' ')$$, c1));
  o := o || E'\n2 sem motivo: ' || left(r, 40); if r like 'ERRO:Indique o motivo%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 3: papel «apoio» e funcionário de empresa não bloqueiam
  r := pg_temp.chama(ap, format($$select public.admin_cliente_estado(%L, true, 'Teste 91')$$, c1))
       || '|' || pg_temp.chama(fa, format($$select public.admin_cliente_estado(%L, true, 'Teste 91')$$, c1));
  o := o || E'\n3 sem papel: ' || left(r, 80); if r like 'ERRO:Só a equipa%|ERRO:Só a equipa%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 4: o administrador bloqueia com motivo; o motivo fica na auditoria
  r := pg_temp.chama(ad, format($$select public.admin_cliente_estado(%L, true, 'Fraude suspeita 91')$$, c1));
  select count(*) into n from public.auditoria where entidade = 'clientes' and entidade_id = c1::text and acao = 'bloquear_cliente'
     and motivo = 'Fraude suspeita 91' and empresa_id is null and created_at >= now();
  o := o || E'\n4 bloquear: ' || r || ':' || n; if r = 'OK:bloqueado' and n = 1 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 5: cliente bloqueado é recusado no pré-pedido (HTTP 403)
  r := pg_temp.chama(c1, $$select public.verificar_pedido()::text$$);
  o := o || E'\n5 bloqueado: ' || left(r, 50); if r like 'ERRO:A sua conta está bloqueada%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 6: funcionários de empresa e visitantes anónimos não são afetados
  r := pg_temp.chama(fa, $$select public.verificar_pedido()::text$$) || '|' || pg_temp.chama(null, $$select public.verificar_pedido()::text$$);
  o := o || E'\n6 outros: ' || r; if r = 'OK:|OK:' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 7: pedido de pagamento (Edge Function com service_role) para o cliente bloqueado é recusado
  begin
    insert into public.pedidos_pagamento (order_id, empresa_id, encomenda_id, cliente_id, metodo, valor, estado)
      values ('T91-' || gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', en, c1, 'multibanco', 10, 'pendente');
    r := 'aceite';
  exception when others then r := sqlerrm; end;
  o := o || E'\n7 pagamento: ' || left(r, 50); if r like 'A conta deste cliente está bloqueada%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 8: desbloquear devolve o acesso
  r := pg_temp.chama(ad, format($$select public.admin_cliente_estado(%L, false, 'Verificado 91')$$, c1)) || '|' || pg_temp.chama(c1, $$select public.verificar_pedido()::text$$);
  o := o || E'\n8 desbloquear: ' || r; if r = 'OK:ativo|OK:' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 9: o PostgREST está configurado para chamar o pré-pedido
  select count(*) into n from pg_db_role_setting s join pg_roles ro on ro.oid = s.setrole
   where ro.rolname = 'authenticator' and 'pgrst.db_pre_request=public.verificar_pedido' = any (s.setconfig);
  o := o || E'\n9 pré-pedido configurado: ' || n; if n = 1 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 10: a função do pré-pedido existe e tem EXECUTE para anon e authenticated (senão a API inteira falharia); storage protegido
  if to_regprocedure('public.verificar_pedido()') is not null
     and has_function_privilege('anon', 'public.verificar_pedido()', 'EXECUTE')
     and has_function_privilege('authenticated', 'public.verificar_pedido()', 'EXECUTE')
     and exists (select 1 from pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'storage_cliente_ativo' and permissive = 'RESTRICTIVE')
  then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n10 FALHA pré-pedido/storage'; end if;
  -- 11: permissões
  if has_function_privilege('anon', 'public.verificar_pedido()', 'EXECUTE')
     and not has_function_privilege('anon', 'public.admin_cliente_estado(uuid,boolean,text)', 'EXECUTE')
     and not has_function_privilege('anon', 'private.cliente_ativo(uuid)', 'EXECUTE')
  then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n11 FALHA permissões'; end if;
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $teste$;
rollback;
