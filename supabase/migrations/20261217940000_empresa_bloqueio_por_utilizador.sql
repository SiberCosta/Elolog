-- AUD-027 (auditoria 17/12): bloqueio da entrada da empresa provocado por terceiros.
-- Antes: validar_empresa era executável por anónimos e cada palavra-passe errada contava para um bloqueio POR EMPRESA
-- (5 falhas em 15 min → 15 min bloqueada). Como o nome e o NIF de uma empresa são públicos, qualquer pessoa podia
-- manter a empresa bloqueada e impedir todos os funcionários de entrar.
-- Agora:
--  1. As falhas contam POR UTILIZADOR com sessão (chave 'u:<id>'): quem erra só se bloqueia a si próprio.
--     Para tentar a palavra-passe da empresa é preciso ter conta e entrar primeiro (o Supabase Auth limita essas entradas).
--  2. validar_empresa deixa de estar disponível a anónimos e a utilizadores (só a chave de serviço). A app deixa de a chamar antes do login: a palavra-passe da
--     empresa é verificada por abrir_sessao_empresa, já com o funcionário autenticado (mesmo limite de 5 falhas / 15 min).
--  3. Chamadas sem utilizador (chave de serviço) continuam a contar pela empresa, como antes.
-- Sem mudança na palavra-passe, nas mensagens nem nas regras de MFA.

drop function if exists private.verificar_empresa(text, text, text);

create function private.verificar_empresa(p_nome text, p_nif text, p_senha text, p_chave text default null, out p_empresa uuid, out p_mensagem text)
 returns record
 language plpgsql
 security definer
 set search_path to 'public', 'extensions'
as $function$
declare v_emp empresas; v_hash text; v_t tentativas_gate; v_chave text;
begin
  p_empresa := null;
  p_mensagem := 'Os dados de autenticação da empresa estão incorretos.';
  if coalesce(trim(p_nome), '') = '' or coalesce(trim(p_nif), '') = '' or coalesce(p_senha, '') = '' then return; end if;
  select e.* into v_emp from empresas e
   where private.norm(e.nif) = private.norm(p_nif) and private.norm(e.nome) = private.norm(p_nome);
  if not found then return; end if;       -- mesma mensagem para empresa inexistente
  -- AUD-027: com utilizador, o bloqueio é dele; sem utilizador (serviço), é da empresa
  v_chave := coalesce(p_chave, v_emp.id::text);
  select * into v_t from tentativas_gate where chave = v_chave;
  if found and v_t.bloqueado_ate is not null and v_t.bloqueado_ate > now() then
    p_mensagem := 'Demasiadas tentativas. Tente novamente dentro de alguns minutos.'; return;
  end if;
  select s.segredo_hash into v_hash from empresa_segredos s where s.empresa_id = v_emp.id;
  if v_hash is null or extensions.crypt(p_senha, v_hash) <> v_hash then
    insert into tentativas_gate (chave, falhas, ultima_falha) values (v_chave, 1, now())
    on conflict (chave) do update
      set falhas = case when tentativas_gate.ultima_falha < now() - interval '15 minutes'
                        then 1 else tentativas_gate.falhas + 1 end,
          ultima_falha = now(),
          bloqueado_ate = case when (case when tentativas_gate.ultima_falha < now() - interval '15 minutes'
                                          then 1 else tentativas_gate.falhas + 1 end) >= 5
                               then now() + interval '15 minutes' else null end;
    return;
  end if;
  if v_emp.estado = 'pendente'  then p_mensagem := 'O registo da empresa aguarda validação da administração.'; return; end if;
  if v_emp.estado <> 'aprovada' then p_mensagem := 'A empresa não está autorizada a aceder à plataforma.'; return; end if;
  delete from tentativas_gate where chave = v_chave;
  p_empresa := v_emp.id; p_mensagem := null;
end $function$;

revoke all on function private.verificar_empresa(text, text, text, text) from public, anon, authenticated;

create or replace function public.validar_empresa(p_nome text, p_nif text, p_senha text)
 returns table(ok boolean, empresa_id uuid, empresa_nome text, mensagem text)
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare r record;
begin
  select * into r from private.verificar_empresa(p_nome, p_nif, p_senha, 'u:' || auth.uid()::text);
  if r.p_empresa is null then
    return query select false, null::uuid, null::text, r.p_mensagem;
  else
    return query select true, e.id, e.nome, null::text from empresas e where e.id = r.p_empresa;
  end if;
end $function$;

-- Conselho: só a chave de serviço a usa; contas de cliente (gratuitas) não podem testar palavras-passe de empresas.
revoke execute on function public.validar_empresa(text, text, text) from anon, authenticated, public;
grant execute on function public.validar_empresa(text, text, text) to service_role;

create or replace function public.abrir_sessao_empresa(p_nome text, p_nif text, p_senha text)
 returns table(ok boolean, mensagem text, empresa_id uuid, empresa_nome text, papel papel_funcionario, funcionario_nome text, email text, valida_ate timestamp with time zone)
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare r record; v_f funcionarios; v_validade timestamptz := now() + interval '12 hours';
begin
  select * into v_f from funcionarios where id = auth.uid() and ativo;
  if not found then
    return query select false, 'Esta conta não é de um funcionário ativo de uma empresa.', null::uuid, null::text, null::papel_funcionario, null::text, null::text, null::timestamptz; return;
  end if;
  -- Conselho: o funcionário só testa a palavra-passe da SUA empresa (mesma mensagem genérica, sem contar falha)
  if not exists (select 1 from empresas e where e.id = v_f.empresa_id
                   and private.norm(e.nif) = private.norm(p_nif) and private.norm(e.nome) = private.norm(p_nome)) then
    return query select false, 'Os dados de autenticação da empresa estão incorretos.'::text, null::uuid, null::text, null::papel_funcionario, null::text, null::text, null::timestamptz; return;
  end if;
  select * into r from private.verificar_empresa(p_nome, p_nif, p_senha, 'u:' || auth.uid()::text);
  if r.p_empresa is null then
    return query select false, r.p_mensagem, null::uuid, null::text, null::papel_funcionario, null::text, null::text, null::timestamptz; return;
  end if;
  if r.p_empresa <> v_f.empresa_id then
    return query select false, 'Esta conta de funcionário não pertence à empresa indicada.', null::uuid, null::text, null::papel_funcionario, null::text, null::text, null::timestamptz; return;
  end if;
  if v_f.papel = 'admin_empresa' and not private.aal2() then
    return query select false, 'MFA_NECESSARIO', null::uuid, null::text, v_f.papel, v_f.nome, v_f.email, null::timestamptz; return;
  end if;
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (auth.uid(), v_f.empresa_id, v_validade)
  on conflict (user_id) do update set empresa_id = excluded.empresa_id, valida_ate = excluded.valida_ate;
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id)
    values (v_f.empresa_id, auth.uid(), v_f.papel::text, 'abrir_sessao_empresa', 'funcionarios', auth.uid()::text);
  return query select true, null::text, e.id, e.nome, v_f.papel, v_f.nome, v_f.email, v_validade from empresas e where e.id = v_f.empresa_id;
end $function$;
