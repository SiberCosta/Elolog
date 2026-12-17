-- Recuperar a aplicação de autenticação (pedido do Siber, 17/12): quem perdeu o telemóvel, mudou de telemóvel ou tem na
-- aplicação uma entrada que já não é aceite (caso da Consola, 15/11–17/12, resolvido à mão com o script 31) configura-a
-- de novo sozinho, sem SQL.
-- Regra: só numa sessão já reforçada (código de reserva, código por email/SMS ou a própria aplicação: private.sessao_reforcada()).
--   A função apaga os fatores da aplicação (TOTP) da PRÓPRIA conta; a app pede logo um QR novo. A sessão continua reforçada
--   pelo código usado, por isso a pessoa não fica sem acesso entre o apagar e o QR novo.
-- Proteções: limite de 3 pedidos por hora; fica na auditoria; aviso de segurança na conta (como no uso do código de reserva).
-- Mesmo modelo dos códigos de recuperação de outros serviços: quem tem palavra-passe + código de reserva já consegue entrar.

create function public.repor_aplicacao_autenticacao()
 returns integer
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_n integer;
begin
  if auth.uid() is null then raise exception 'Sessão inválida.' using errcode = '42501'; end if;
  if not private.sessao_reforcada() then
    raise exception 'MFA_NECESSARIO: entre primeiro com o código de reserva ou com o código enviado por email.' using errcode = '42501';
  end if;
  if not public.servico_limite('repor_mfa:' || auth.uid(), 3, 60) then
    raise exception 'Demasiados pedidos. Tente de novo daqui a uma hora.' using errcode = '42501';
  end if;
  delete from auth.mfa_factors where user_id = auth.uid() and factor_type = 'totp';
  get diagnostics v_n = row_count;
  insert into auditoria (user_id, acao, entidade, entidade_id, depois)
    values (auth.uid(), 'mfa_aplicacao_reposta', 'auth.mfa_factors', auth.uid()::text, jsonb_build_object('fatores_apagados', v_n));
  insert into notificacoes (user_id, tipo, titulo, corpo)
    values (auth.uid(), 'alerta_seguranca', 'Aplicação de autenticação configurada de novo',
            'A aplicação de autenticação da sua conta foi configurada de novo. Se não foi você, mude já a palavra-passe e gere um novo código de reserva.');
  return v_n;
end $function$;
alter function public.repor_aplicacao_autenticacao() owner to postgres;
revoke all on function public.repor_aplicacao_autenticacao() from public, anon;
grant execute on function public.repor_aplicacao_autenticacao() to authenticated, service_role;
