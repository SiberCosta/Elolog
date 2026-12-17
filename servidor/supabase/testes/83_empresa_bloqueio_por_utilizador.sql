-- Teste 83: migração 20261217940000 (AUD-027): terceiros não bloqueiam a entrada da empresa.
-- Cria uma empresa, um funcionário e um cliente de teste; transação desfeita no fim.
begin;
do $teste$
declare
  emp constant uuid := 'b0000000-0000-4000-8000-000000000083';
  fu  constant uuid := 'e0000000-0000-4000-8000-000000000083';  -- operador da empresa
  cl  constant uuid := 'c0000000-0000-4000-8000-000000000083';  -- conta de cliente (terceiro)
  o text := ''; ok int := 0; falhas int := 0; i int; v record; n int;
begin
  insert into auth.users (id, email) values (fu, 'op@empresa83.invalid'), (cl, 'terceiro@teste83.invalid');
  insert into empresas (id, nome, nif, email, estado, aprovada_em) values (emp, 'Empresa 83', '599999983', 'g@empresa83.invalid', 'aprovada', now());
  insert into empresa_segredos (empresa_id, segredo_hash) values (emp, extensions.crypt('Empresa83Certa', extensions.gen_salt('bf')));
  insert into funcionarios (id, empresa_id, nome, email, papel) values (fu, emp, 'Operador 83', 'op@empresa83.invalid', 'operador');
  insert into clientes (id, nome, email) values (cl, 'Terceiro 83', 'terceiro@teste83.invalid');

  -- 1: anónimos já não executam validar_empresa; funcionários continuam a executar abrir_sessao_empresa
  if not has_function_privilege('anon', 'public.validar_empresa(text,text,text)', 'EXECUTE')
     and has_function_privilege('authenticated', 'public.abrir_sessao_empresa(text,text,text)', 'EXECUTE')
     and not has_function_privilege('authenticated', 'private.verificar_empresa(text,text,text,text)', 'EXECUTE')
  then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n1 FALHA permissões'; end if;

  -- 2: um terceiro com conta erra 6 vezes: fica ELE bloqueado
  perform set_config('request.jwt.claims', json_build_object('sub', cl, 'role', 'authenticated')::text, true);
  set local role authenticated;
  for i in 1..6 loop select * into v from public.validar_empresa('Empresa 83', '599999983', 'errada'); end loop;
  select * into v from public.validar_empresa('Empresa 83', '599999983', 'Empresa83Certa');
  reset role;
  o := o || E'\n2 terceiro depois de 6 falhas: ' || coalesce(v.mensagem, 'entrou');
  if not v.ok and v.mensagem like 'Demasiadas tentativas%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;

  -- 3: a empresa não ficou bloqueada (nenhuma linha com a chave da empresa)
  select count(*) into n from tentativas_gate where chave = emp::text;
  if n = 0 and exists (select 1 from tentativas_gate where chave = 'u:' || cl::text and bloqueado_ate > now()) then ok := ok + 1;
  else falhas := falhas + 1; o := o || E'\n3 FALHA bloqueio na chave errada'; end if;

  -- 4: o funcionário entra logo a seguir com a palavra-passe certa
  perform set_config('request.jwt.claims', json_build_object('sub', fu, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  set local role authenticated;
  select * into v from public.abrir_sessao_empresa('Empresa 83', '599999983', 'Empresa83Certa');
  reset role;
  o := o || E'\n4 funcionário entra: ' || coalesce(v.ok::text, 'null') || ' ' || coalesce(v.mensagem, '');
  if v.ok then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;

  -- 5: o próprio funcionário que erra 5 vezes fica bloqueado (o limite continua a existir)
  delete from sessoes_empresa where user_id = fu;
  perform set_config('request.jwt.claims', json_build_object('sub', fu, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  set local role authenticated;
  for i in 1..5 loop select * into v from public.abrir_sessao_empresa('Empresa 83', '599999983', 'errada'); end loop;
  select * into v from public.abrir_sessao_empresa('Empresa 83', '599999983', 'Empresa83Certa');
  reset role;
  o := o || E'\n5 funcionário depois de 5 falhas: ' || coalesce(v.mensagem, 'entrou');
  if not v.ok and v.mensagem like 'Demasiadas tentativas%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;

  -- 6: mensagem igual para empresa inexistente e palavra-passe errada (sem enumeração)
  perform set_config('request.jwt.claims', json_build_object('sub', cl, 'role', 'authenticated')::text, true);
  delete from tentativas_gate where chave = 'u:' || cl::text;
  set local role authenticated;
  select * into v from public.validar_empresa('Empresa Inexistente', '599999984', 'x');
  reset role;
  if v.mensagem = 'Os dados de autenticação da empresa estão incorretos.' then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n6 FALHA mensagem: ' || coalesce(v.mensagem, ''); end if;

  perform set_config('request.jwt.claims', '', true);
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $teste$;
rollback;
