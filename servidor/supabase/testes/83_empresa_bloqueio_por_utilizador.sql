-- Teste 83: migração 20261217940000 (AUD-027): terceiros não bloqueiam a entrada da empresa.
-- Cria uma empresa com dois funcionários e usa o cliente e o operador dos dados sintéticos; transação desfeita no fim.
begin;
do $teste$
declare
  emp constant uuid := 'b0000000-0000-4000-8000-000000000083';
  fu  constant uuid := 'e0000000-0000-4000-8000-000000000083';  -- operador que erra
  fu2 constant uuid := 'e0000000-0000-4000-8000-000000000084';  -- colega que entra a seguir
  op  constant uuid := 'e0000000-0000-4000-8000-000000000002';  -- operador da empresa de teste (outra empresa)
  cl  constant uuid := 'c0000000-0000-4000-8000-000000000001';  -- cliente dos dados sintéticos
  o text := ''; ok int := 0; falhas int := 0; i int; v record; n int; r text;
begin
  insert into auth.users (id, email) values (fu, 'op@empresa83.invalid'), (fu2, 'op2@empresa83.invalid');
  insert into empresas (id, nome, nif, email, estado, aprovada_em) values (emp, 'Empresa 83', '599999983', 'g@empresa83.invalid', 'aprovada', now());
  insert into empresa_segredos (empresa_id, segredo_hash) values (emp, extensions.crypt('Empresa83Certa', extensions.gen_salt('bf')));
  insert into funcionarios (id, empresa_id, nome, email, papel) values (fu, emp, 'Operador 83', 'op@empresa83.invalid', 'operador'),
    (fu2, emp, 'Colega 83', 'op2@empresa83.invalid', 'operador');

  -- 1: validar_empresa só para a chave de serviço; abrir_sessao_empresa para utilizadores; verificar_empresa interna
  if not has_function_privilege('anon', 'public.validar_empresa(text,text,text)', 'EXECUTE')
     and not has_function_privilege('authenticated', 'public.validar_empresa(text,text,text)', 'EXECUTE')
     and has_function_privilege('service_role', 'public.validar_empresa(text,text,text)', 'EXECUTE')
     and has_function_privilege('authenticated', 'public.abrir_sessao_empresa(text,text,text)', 'EXECUTE')
     and not has_function_privilege('authenticated', 'private.verificar_empresa(text,text,text,text)', 'EXECUTE')
  then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n1 FALHA permissões'; end if;

  -- 2: uma conta de cliente não testa palavras-passe de empresas
  perform set_config('request.jwt.claims', json_build_object('sub', cl, 'role', 'authenticated')::text, true);
  set local role authenticated;
  begin perform public.validar_empresa('Empresa 83', '599999983', 'errada'); r := 'executou';
  exception when insufficient_privilege then r := 'recusado'; end;
  reset role;
  o := o || E'\n2 cliente chama validar_empresa: ' || r;
  if r = 'recusado' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;

  -- 3: o funcionário que erra 5 vezes fica ele bloqueado (mesmo com a palavra-passe certa a seguir)
  perform set_config('request.jwt.claims', json_build_object('sub', fu, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  set local role authenticated;
  for i in 1..5 loop select * into v from public.abrir_sessao_empresa('Empresa 83', '599999983', 'errada'); end loop;
  select * into v from public.abrir_sessao_empresa('Empresa 83', '599999983', 'Empresa83Certa');
  reset role;
  o := o || E'\n3 funcionário depois de 5 falhas: ' || coalesce(v.mensagem, 'entrou');
  if not v.ok and v.mensagem like 'Demasiadas tentativas%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;

  -- 4: o bloqueio é do utilizador, não da empresa
  select count(*) into n from tentativas_gate where chave = emp::text;
  if n = 0 and exists (select 1 from tentativas_gate where chave = 'u:' || fu::text and bloqueado_ate > now()) then ok := ok + 1;
  else falhas := falhas + 1; o := o || E'\n4 FALHA bloqueio na chave errada'; end if;

  -- 5: o colega entra logo a seguir
  perform set_config('request.jwt.claims', json_build_object('sub', fu2, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  set local role authenticated;
  select * into v from public.abrir_sessao_empresa('Empresa 83', '599999983', 'Empresa83Certa');
  reset role;
  o := o || E'\n5 colega entra: ' || coalesce(v.ok::text, 'null') || ' ' || coalesce(v.mensagem, '');
  if v.ok then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;

  -- 6: funcionário de outra empresa não testa a palavra-passe desta (mensagem genérica, nada contado) e
  --    a mensagem é a mesma para empresa inexistente
  perform set_config('request.jwt.claims', json_build_object('sub', op, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  set local role authenticated;
  select * into v from public.abrir_sessao_empresa('Empresa 83', '599999983', 'Empresa83Certa');
  r := v.mensagem;
  select * into v from public.abrir_sessao_empresa('Empresa Inexistente', '599999984', 'x');
  reset role;
  o := o || E'\n6 outra empresa: ' || coalesce(r, 'entrou') || ' / inexistente: ' || coalesce(v.mensagem, '');
  if r = 'Os dados de autenticação da empresa estão incorretos.' and v.mensagem = r
     and not exists (select 1 from tentativas_gate where chave = 'u:' || op::text) then ok := ok + 1;
  else falhas := falhas + 1; o := o || ' FALHA'; end if;

  perform set_config('request.jwt.claims', '', true);
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $teste$;
rollback;
