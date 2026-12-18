-- Teste 90: migração 20261218300000 (fase 4, Clientes): ficha 360° do cliente só para a administração da ELOLog,
-- sem campos privados, e auditoria do bloqueio do cliente (sem empresa_id). Usa os dados sintéticos. Transação desfeita no fim.
begin;
do $teste$
declare
  ad constant uuid := 'a0000000-0000-4000-8000-000000000001';  -- administrador da plataforma de teste
  fa constant uuid := 'e0000000-0000-4000-8000-000000000005';  -- financeiro da empresa de teste
  c1 constant uuid := 'c0000000-0000-4000-8000-000000000001';  -- cliente dono de EL-TESTE-0001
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

  -- 1: o administrador lê a ficha do cliente com as encomendas
  r := pg_temp.chama(ad, format($$select (j->'cliente'->>'nome') || ':' || ((j->'encomendas'->>'total')::int >= 1) || ':' || (j->'ultimas'->0->>'codigo')
                                  from public.admin_cliente_ficha(%L) j$$, c1));
  o := o || E'\n1 ficha: ' || r; if r = 'OK:Cliente Teste:true:EL-TESTE-0001' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 2: a ficha não traz campos privados das encomendas
  r := pg_temp.chama(ad, format($$select (j::text like '%%preco_detalhe%%' or j::text like '%%pin_validacao%%')::text from public.admin_cliente_ficha(%L) j$$, c1));
  o := o || E'\n2 sem campos privados: ' || r; if r = 'OK:false' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 3 e 4: funcionário de empresa e o próprio cliente são recusados
  r := pg_temp.chama(fa, format($$select 1 from public.admin_cliente_ficha(%L)$$, c1));
  o := o || E'\n3 funcionário: ' || left(r, 40); if r like 'ERRO:Só a administração%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  r := pg_temp.chama(c1, format($$select 1 from public.admin_cliente_ficha(%L)$$, c1));
  o := o || E'\n4 cliente: ' || left(r, 40); if r like 'ERRO:Só a administração%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 5: bloquear o cliente (política clientes_admin_upd) fica na auditoria, sem empresa_id
  r := pg_temp.chama(ad, format($$update public.clientes set estado = 'bloqueado' where id = %L returning estado$$, c1));
  select count(*) into n from public.auditoria where entidade = 'clientes' and entidade_id = c1::text and acao = 'update'
     and empresa_id is null and depois->>'estado' = 'bloqueado' and user_id = ad and created_at >= now();
  o := o || E'\n5 bloqueio auditado: ' || r || ':' || n; if r = 'OK:bloqueado' and n = 1 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 6: mudar só o nome não cria registo de estado
  update public.clientes set nome = 'Cliente Teste 90' where id = c1;
  select count(*) into n from public.auditoria where entidade = 'clientes' and entidade_id = c1::text and acao = 'update' and created_at >= now();
  o := o || E'\n6 nome sem registo: ' || n; if n = 1 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 7: a atividade da ficha mostra o bloqueio
  r := pg_temp.chama(ad, format($$select j->'atividade'->0->>'acao' from public.admin_cliente_ficha(%L) j$$, c1));
  o := o || E'\n7 atividade: ' || r; if r = 'OK:update' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 8: anónimos não executam a função
  if not has_function_privilege('anon', 'public.admin_cliente_ficha(uuid)', 'EXECUTE')
     and has_function_privilege('authenticated', 'public.admin_cliente_ficha(uuid)', 'EXECUTE')
  then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n8 FALHA permissões'; end if;
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $teste$;
rollback;
