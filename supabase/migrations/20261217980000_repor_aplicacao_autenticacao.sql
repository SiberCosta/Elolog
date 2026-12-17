-- Recuperar a aplicação de autenticação (pedido do Siber, 17/12): quem perdeu o telemóvel, mudou de telemóvel ou tem na
-- aplicação uma entrada que já não é aceite (caso da Consola, 15/11–17/12, resolvido à mão com o script 31) configura-a
-- de novo sozinho, sem SQL.
-- Regras (revistas com o Conselho, E1/E2):
--  1. repor_aplicacao_autenticacao() só numa sessão reforçada pelo código de reserva ou do email/SMS (sessoes_reserva desta
--     sessão). Apaga os fatores da aplicação (TOTP) da PRÓPRIA conta, termina as outras sessões da conta e marca a conta com
--     «reposição pendente» (mfa_reposicoes), presa a esta sessão.
--  2. Enquanto a reposição está pendente, a sessão aal2 da Supabase NÃO conta como reforçada (private.sessao_reforcada,
--     gerar_codigo_reserva e, nas Edge Functions, servico_reposicao_pendente): quem só souber a palavra-passe e registar a sua
--     própria aplicação nessa janela não ganha acesso nem gera códigos de reserva.
--  3. confirmar_reposicao_autenticacao() limpa a marca: exige aal2 (aplicação nova confirmada) NA MESMA sessão que repôs e com o
--     reforço do código ainda válido.
--  4. Limite de 3 reposições por hora; auditoria; aviso de segurança na conta, que também segue por email (tipo alerta_seguranca,
--     private.tipo_envia_email → emails_fila).

create table public.mfa_reposicoes (
  user_id uuid primary key references auth.users(id) on delete cascade,
  session_id uuid not null,
  criado_em timestamptz not null default now()
);
alter table public.mfa_reposicoes enable row level security;
revoke all on public.mfa_reposicoes from anon, authenticated;
grant all on public.mfa_reposicoes to service_role;

-- 2. aal2 só conta sem reposição pendente; o reforço pelo código desta sessão conta sempre (como antes)
create or replace function private.sessao_reforcada()
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select (coalesce(auth.jwt() ->> 'aal', '') = 'aal2'
          and not exists (select 1 from mfa_reposicoes r where r.user_id = auth.uid()))
      or exists (select 1 from sessoes_reserva s
                  where s.session_id::text = auth.jwt() ->> 'session_id' and s.user_id = auth.uid() and s.valida_ate > now())
$function$;

create or replace function public.gerar_codigo_reserva()
 returns text
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_alf text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; v_b bytea := extensions.gen_random_bytes(16); v_c text := ''; i int;
begin
  if auth.uid() is null then raise exception 'SESSAO_INVALIDA'; end if;
  if coalesce(auth.jwt() ->> 'aal', '') <> 'aal2' then
    raise exception 'MFA_NECESSARIO: confirme primeiro o código da aplicação de autenticação.'; end if;
  if exists (select 1 from mfa_reposicoes r where r.user_id = auth.uid()) then
    raise exception 'MFA_NECESSARIO: termine primeiro a configuração da aplicação de autenticação.'; end if;
  for i in 0..15 loop
    v_c := v_c || substr(v_alf, (get_byte(v_b, i) % 32) + 1, 1);
    if i in (3, 7, 11) then v_c := v_c || '-'; end if;
  end loop;
  insert into codigos_reserva (user_id, hash) values (auth.uid(), extensions.crypt(v_c, extensions.gen_salt('bf', 10)))
  on conflict (user_id) do update set hash = excluded.hash, criado_em = now(), usado_em = null, usos = 0;
  insert into auditoria (user_id, acao, entidade, entidade_id) values (auth.uid(), 'codigo_reserva_gerado', 'codigos_reserva', auth.uid()::text);
  return v_c;
end $function$;

-- 1. repor
create function public.repor_aplicacao_autenticacao()
 returns integer
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_n integer; v_sess uuid;
begin
  if auth.uid() is null then raise exception 'Sessão inválida.' using errcode = '42501'; end if;
  begin v_sess := (auth.jwt() ->> 'session_id')::uuid; exception when others then v_sess := null; end;
  if v_sess is null or not exists (select 1 from sessoes_reserva s
                                    where s.session_id = v_sess and s.user_id = auth.uid() and s.valida_ate > now()) then
    raise exception 'MFA_NECESSARIO: entre primeiro com o código de reserva ou com o código enviado por email.' using errcode = '42501';
  end if;
  if not public.servico_limite('repor_mfa:' || auth.uid(), 3, 60) then
    raise exception 'Demasiados pedidos. Tente de novo daqui a uma hora.' using errcode = '42501';
  end if;
  insert into mfa_reposicoes (user_id, session_id) values (auth.uid(), v_sess)
    on conflict (user_id) do update set session_id = excluded.session_id, criado_em = now();
  delete from auth.mfa_factors where user_id = auth.uid() and factor_type = 'totp';
  get diagnostics v_n = row_count;
  delete from auth.sessions where user_id = auth.uid() and id <> v_sess;
  insert into auditoria (user_id, acao, entidade, entidade_id, depois)
    values (auth.uid(), 'mfa_aplicacao_reposta', 'auth.mfa_factors', auth.uid()::text, jsonb_build_object('fatores_apagados', v_n));
  insert into notificacoes (user_id, tipo, titulo, corpo)
    values (auth.uid(), 'alerta_seguranca', 'Aplicação de autenticação configurada de novo',
            'A aplicação de autenticação da sua conta foi configurada de novo e as outras sessões foram terminadas. Se não foi você, mude já a palavra-passe e gere um novo código de reserva.');
  return v_n;
end $function$;

-- 3. confirmar
create function public.confirmar_reposicao_autenticacao()
 returns boolean
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_sess uuid;
begin
  if auth.uid() is null or coalesce(auth.jwt() ->> 'aal', '') <> 'aal2' then return false; end if;
  begin v_sess := (auth.jwt() ->> 'session_id')::uuid; exception when others then return false; end;
  if not exists (select 1 from mfa_reposicoes r where r.user_id = auth.uid() and r.session_id = v_sess)
     or not exists (select 1 from sessoes_reserva s where s.session_id = v_sess and s.user_id = auth.uid() and s.valida_ate > now()) then
    return false;
  end if;
  delete from mfa_reposicoes where user_id = auth.uid();
  insert into auditoria (user_id, acao, entidade, entidade_id) values (auth.uid(), 'mfa_aplicacao_confirmada', 'auth.mfa_factors', auth.uid()::text);
  return true;
end $function$;

-- Edge Functions (nivelSessao): uma sessão aal2 só vale sem reposição pendente
create function public.servico_reposicao_pendente(p_user uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$ select exists (select 1 from mfa_reposicoes r where r.user_id = p_user) $function$;

alter function public.repor_aplicacao_autenticacao() owner to postgres;
alter function public.confirmar_reposicao_autenticacao() owner to postgres;
alter function public.servico_reposicao_pendente(uuid) owner to postgres;
revoke all on function public.repor_aplicacao_autenticacao() from public, anon;
revoke all on function public.confirmar_reposicao_autenticacao() from public, anon;
revoke all on function public.servico_reposicao_pendente(uuid) from public, anon, authenticated;
grant execute on function public.repor_aplicacao_autenticacao() to authenticated, service_role;
grant execute on function public.confirmar_reposicao_autenticacao() to authenticated, service_role;
grant execute on function public.servico_reposicao_pendente(uuid) to service_role;
