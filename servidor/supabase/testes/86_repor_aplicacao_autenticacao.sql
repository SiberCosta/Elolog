-- Teste 86: migração 20261217980000: configurar de novo a aplicação de autenticação (com as correções E1/E2 do Conselho).
-- Cria duas contas com um fator TOTP; transação desfeita no fim.
begin;
do $teste$
declare
  u  constant uuid := 'f0000000-0000-4000-8000-000000000086';
  u2 constant uuid := 'f0000000-0000-4000-8000-000000000087';
  s1 constant uuid := 'f0000000-0000-4000-8000-0000000000a1';  -- sessão que usou o código de reserva e repôs
  s3 constant uuid := 'f0000000-0000-4000-8000-0000000000a3';  -- outra sessão (quem só sabe a palavra-passe)
  s2 constant uuid := 'f0000000-0000-4000-8000-0000000000a2';  -- sessão da outra conta
  o text := ''; ok int := 0; falhas int := 0; r text; n int; b boolean;
begin
  insert into auth.users (id, email, email_confirmed_at) values (u, 'conta86@teste.invalid', now()), (u2, 'outra86@teste.invalid', now());
  insert into auth.mfa_factors (id, user_id, friendly_name, factor_type, status, created_at, updated_at, secret)
    values (gen_random_uuid(), u, 'Elolog 86', 'totp', 'verified', now(), now(), 'SEGREDO86'),
           (gen_random_uuid(), u2, 'Elolog 87', 'totp', 'verified', now(), now(), 'SEGREDO87');
  insert into auth.sessions (id, user_id, created_at, updated_at) values (s1, u, now(), now()), (s3, u, now(), now()), (s2, u2, now(), now());

  -- 1: permissões
  if not has_function_privilege('anon', 'public.repor_aplicacao_autenticacao()', 'EXECUTE')
     and has_function_privilege('authenticated', 'public.repor_aplicacao_autenticacao()', 'EXECUTE')
     and has_function_privilege('authenticated', 'public.confirmar_reposicao_autenticacao()', 'EXECUTE')
     and not has_function_privilege('authenticated', 'public.servico_reposicao_pendente(uuid)', 'EXECUTE')
     and has_function_privilege('service_role', 'public.servico_reposicao_pendente(uuid)', 'EXECUTE')
     and not has_table_privilege('authenticated', 'public.mfa_reposicoes', 'SELECT')
  then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n1 FALHA permissões'; end if;

  -- 2: só com a palavra-passe (aal1) e 3: com a aplicação (aal2) mas sem código desta sessão: recusado, nada apagado
  perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated', 'aal', 'aal1', 'session_id', s1)::text, true);
  set local role authenticated;
  begin perform public.repor_aplicacao_autenticacao(); r := 'executou'; exception when insufficient_privilege then r := 'recusado'; end;
  reset role;
  if r = 'recusado' and (select count(*) from auth.mfa_factors where user_id = u) = 1 then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n2 FALHA aal1 aceite'; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated', 'aal', 'aal2', 'session_id', s1)::text, true);
  set local role authenticated;
  begin perform public.repor_aplicacao_autenticacao(); r := 'executou'; exception when insufficient_privilege then r := 'recusado'; end;
  reset role;
  if r = 'recusado' then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n3 FALHA aal2 sem código aceite'; end if;

  -- 4: com o código de reserva/email nesta sessão: apaga só o fator desta conta e termina as outras sessões da conta
  insert into sessoes_reserva (session_id, user_id, valida_ate) values (s1, u, now() + interval '1 hour');
  perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated', 'aal', 'aal1', 'session_id', s1)::text, true);
  set local role authenticated;
  n := public.repor_aplicacao_autenticacao();
  reset role;
  o := o || E'\n4 apagados=' || n;
  if n = 1 and not exists (select 1 from auth.mfa_factors where user_id = u) and (select count(*) from auth.mfa_factors where user_id = u2) = 1
     and exists (select 1 from auth.sessions where id = s1) and not exists (select 1 from auth.sessions where id = s3)
     and exists (select 1 from auth.sessions where id = s2) then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;

  -- 5: auditoria, aviso na conta e email na fila
  if exists (select 1 from auditoria where user_id = u and acao = 'mfa_aplicacao_reposta')
     and exists (select 1 from notificacoes where user_id = u and tipo = 'alerta_seguranca' and titulo like 'Aplicação de autenticação%')
     and exists (select 1 from emails_fila where destinatario = 'conta86@teste.invalid' and tipo = 'alerta_seguranca')
  then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n5 FALHA auditoria/aviso/email'; end if;

  -- 6: reposição pendente: aal2 de outra sessão (aplicação registada por quem só sabe a palavra-passe) não é reforçada
  perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated', 'aal', 'aal2', 'session_id', s3)::text, true);
  b := private.sessao_reforcada();
  set local role authenticated;
  begin perform public.gerar_codigo_reserva(); r := 'gerou'; exception when others then r := 'recusado'; end;
  reset role;
  o := o || E'\n6 outra sessão aal2: reforçada=' || b || ' gerar=' || r;
  if not b and r = 'recusado' and public.servico_reposicao_pendente(u) then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;

  -- 7: ... nem confirma a reposição
  set local role authenticated;
  b := public.confirmar_reposicao_autenticacao();
  reset role;
  if not b and exists (select 1 from mfa_reposicoes where user_id = u) then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n7 FALHA outra sessão confirmou'; end if;

  -- 8: a sessão que repôs continua reforçada (não fica sem acesso antes do QR novo)
  perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated', 'aal', 'aal1', 'session_id', s1)::text, true);
  if private.sessao_reforcada() then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n8 FALHA sessão perdeu o reforço'; end if;

  -- 9: sem a aplicação nova confirmada (aal1) não confirma; com aal2 na mesma sessão confirma, e aal2 volta a valer
  set local role authenticated;
  b := public.confirmar_reposicao_autenticacao();
  reset role;
  perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated', 'aal', 'aal2', 'session_id', s1)::text, true);
  set local role authenticated;
  if not b and public.confirmar_reposicao_autenticacao() then r := 'confirmou'; else r := 'não'; end if;
  reset role;
  perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated', 'aal', 'aal2', 'session_id', s3)::text, true);
  b := private.sessao_reforcada();
  set local role authenticated;
  begin perform public.gerar_codigo_reserva(); r := r || ' gerou'; exception when others then r := r || ' recusado'; end;
  reset role;
  o := o || E'\n9 ' || r || ' reforçada=' || b;
  if r = 'confirmou gerou' and b and not public.servico_reposicao_pendente(u) then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;

  -- 10: no máximo 3 reposições por hora
  perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated', 'aal', 'aal1', 'session_id', s1)::text, true);
  set local role authenticated;
  perform public.repor_aplicacao_autenticacao(); perform public.repor_aplicacao_autenticacao();
  begin perform public.repor_aplicacao_autenticacao(); r := 'executou'; exception when insufficient_privilege then r := 'recusado'; end;
  reset role;
  if r = 'recusado' then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n10 FALHA sem limite'; end if;

  -- 11: outra conta não é afetada
  perform set_config('request.jwt.claims', json_build_object('sub', u2, 'role', 'authenticated', 'aal', 'aal2', 'session_id', s2)::text, true);
  if private.sessao_reforcada() and not public.servico_reposicao_pendente(u2) then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n11 FALHA outra conta afetada'; end if;

  perform set_config('request.jwt.claims', '', true);
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $teste$;
rollback;
