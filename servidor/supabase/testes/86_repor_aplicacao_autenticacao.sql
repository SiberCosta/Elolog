-- Teste 86: migração 20261217980000: configurar de novo a aplicação de autenticação.
-- Cria uma conta com um fator TOTP; transação desfeita no fim.
begin;
do $teste$
declare
  u  constant uuid := 'f0000000-0000-4000-8000-000000000086';
  u2 constant uuid := 'f0000000-0000-4000-8000-000000000087';
  s1 constant uuid := 'f0000000-0000-4000-8000-0000000000a1';
  s2 constant uuid := 'f0000000-0000-4000-8000-0000000000a2';
  o text := ''; ok int := 0; falhas int := 0; r text; n int;
begin
  insert into auth.users (id, email) values (u, 'conta86@teste.invalid'), (u2, 'outra86@teste.invalid');
  insert into auth.mfa_factors (id, user_id, friendly_name, factor_type, status, created_at, updated_at, secret)
    values (gen_random_uuid(), u, 'Elolog 86', 'totp', 'verified', now(), now(), 'SEGREDO86'),
           (gen_random_uuid(), u2, 'Elolog 87', 'totp', 'verified', now(), now(), 'SEGREDO87');

  -- 1: permissões
  if not has_function_privilege('anon', 'public.repor_aplicacao_autenticacao()', 'EXECUTE')
     and has_function_privilege('authenticated', 'public.repor_aplicacao_autenticacao()', 'EXECUTE')
  then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n1 FALHA permissões'; end if;

  -- 2: só com a palavra-passe (aal1, sem código) é recusado e nada é apagado
  perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated', 'aal', 'aal1', 'session_id', s1)::text, true);
  set local role authenticated;
  begin perform public.repor_aplicacao_autenticacao(); r := 'executou'; exception when insufficient_privilege then r := 'recusado'; end;
  reset role;
  o := o || E'\n2 só palavra-passe: ' || r;
  if r = 'recusado' and (select count(*) from auth.mfa_factors where user_id = u) = 1 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;

  -- 3: depois do código de reserva/email (sessoes_reserva desta sessão) apaga só o fator desta conta
  insert into sessoes_reserva (session_id, user_id, valida_ate) values (s1, u, now() + interval '1 hour');
  set local role authenticated;
  n := public.repor_aplicacao_autenticacao();
  reset role;
  o := o || E'\n3 com código: apagados=' || n;
  if n = 1 and not exists (select 1 from auth.mfa_factors where user_id = u)
     and (select count(*) from auth.mfa_factors where user_id = u2) = 1 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;

  -- 4: fica na auditoria e há aviso de segurança na conta
  if exists (select 1 from auditoria where user_id = u and acao = 'mfa_aplicacao_reposta')
     and exists (select 1 from notificacoes where user_id = u and tipo = 'alerta_seguranca' and titulo like 'Aplicação de autenticação%')
  then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n4 FALHA auditoria/aviso'; end if;

  -- 5: a sessão continua reforçada (não fica sem acesso antes do QR novo)
  r := private.sessao_reforcada()::text;
  if r = 'true' then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n5 FALHA sessão perdeu o reforço'; end if;

  -- 6: o reforço de outra sessão não serve
  perform set_config('request.jwt.claims', json_build_object('sub', u2, 'role', 'authenticated', 'aal', 'aal1', 'session_id', s2)::text, true);
  set local role authenticated;
  begin perform public.repor_aplicacao_autenticacao(); r := 'executou'; exception when insufficient_privilege then r := 'recusado'; end;
  reset role;
  if r = 'recusado' then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n6 FALHA outra sessão aceite'; end if;

  -- 7: no máximo 3 pedidos por hora
  perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated', 'aal', 'aal1', 'session_id', s1)::text, true);
  set local role authenticated;
  perform public.repor_aplicacao_autenticacao(); perform public.repor_aplicacao_autenticacao();
  begin perform public.repor_aplicacao_autenticacao(); r := 'executou'; exception when insufficient_privilege then r := 'recusado'; end;
  reset role;
  if r = 'recusado' then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n7 FALHA sem limite'; end if;

  perform set_config('request.jwt.claims', '', true);
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $teste$;
rollback;
