-- Conselho, revisão do PR 140 (18/12): um cliente bloqueado ou eliminado só era travado na app (perfil-servidor.js fecha a área
-- de cliente). Nenhuma função nem política consultava clientes.estado: com o token que já tinha, o cliente continuava a chamar
-- as RPC (aceitar_proposta, avaliar_prestador, ocorrencia_criar, …) e a escrever nas tabelas.
-- Correção:
--  1. private.cliente_ativo(uid): verdadeiro para quem não é cliente e para clientes com estado «ativo».
--  2. public.verificar_pedido(): pré-pedido do PostgREST (pgrst.db_pre_request). Corre antes de CADA pedido à API (tabelas e RPC,
--     leitura e escrita) e recusa com HTTP 403 os pedidos de um cliente bloqueado ou eliminado. Cobre também as RPC futuras.
--     Fica em public (e não em private) porque o pré-pedido corre com o papel do pedido e anon não tem USAGE em private; é
--     security definer e não devolve nada, por isso chamá-la como RPC não revela informação.
--  3. Gatilho em pedidos_pagamento: a Edge Function «pagamentos» usa a service_role (não passa pelo pré-pedido); um cliente
--     bloqueado deixa de poder criar pedidos de pagamento.
--  4. admin_cliente_estado(p_cliente, p_bloquear, p_motivo) (recomendação R2): bloquear/desbloquear com motivo obrigatório,
--     só a coluna estado, papéis admin e operador da ELOLog. O motivo fica na auditoria. A ficha 360° passa a usá-la.
--  5. Storage (não passa pelo PostgREST): política restritiva em storage.objects com cliente_ativo (Conselho E2).
--     Edge Functions que recebem o token do cliente e escrevem com service_role verificam o estado no código
--     (_shared/cliente-ativo.ts em verificar-ficheiro e mapas-here; pagamentos já fica coberto pelo ponto 3).
--     Realtime: o cliente só lê os próprios dados; com a conta bloqueada a app termina a sessão (perfil-servidor.js).
-- Para desfazer o ponto 2: alter role authenticator reset pgrst.db_pre_request; notify pgrst, 'reload config';

create function private.cliente_ativo(p_uid uuid)
 returns boolean
 language sql
 stable
 security definer
 set search_path to ''
as $function$
  select not exists (select 1 from public.clientes c where c.id = p_uid and c.estado <> 'ativo')
$function$;
alter function private.cliente_ativo(uuid) owner to postgres;
revoke all on function private.cliente_ativo(uuid) from public, anon;
grant execute on function private.cliente_ativo(uuid) to authenticated, service_role;

-- ATENÇÃO: o PostgREST chama esta função antes de cada pedido (pgrst.db_pre_request). Não a apagar, renomear nem mudar a
-- assinatura sem antes fazer «alter role authenticator reset pgrst.db_pre_request; notify pgrst, 'reload config';»:
-- sem ela a API inteira deixa de responder.
create function public.verificar_pedido()
 returns void
 language plpgsql
 stable
 security definer
 set search_path to ''
as $function$
begin
  if not private.cliente_ativo(auth.uid()) then
    raise exception 'A sua conta está bloqueada. Contacte a ELOLog.' using errcode = 'PT403';
  end if;
end $function$;
alter function public.verificar_pedido() owner to postgres;
revoke all on function public.verificar_pedido() from public;
grant execute on function public.verificar_pedido() to anon, authenticated, service_role;

alter role authenticator set pgrst.db_pre_request to 'public.verificar_pedido';
notify pgrst, 'reload config';

create function private.pedido_pagamento_cliente_ativo()
 returns trigger
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  if new.cliente_id is not null and not private.cliente_ativo(new.cliente_id) then
    raise exception 'A conta deste cliente está bloqueada: não é possível criar pagamentos.' using errcode = '42501';
  end if;
  return new;
end $function$;
alter function private.pedido_pagamento_cliente_ativo() owner to postgres;
revoke all on function private.pedido_pagamento_cliente_ativo() from public, anon, authenticated;
create trigger cliente_ativo before insert on public.pedidos_pagamento
  for each row execute function private.pedido_pagamento_cliente_ativo();

create function public.admin_cliente_estado(p_cliente uuid, p_bloquear boolean, p_motivo text)
 returns text
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare v_antes text; v_novo text := case when p_bloquear then 'bloqueado' else 'ativo' end; v_motivo text := btrim(coalesce(p_motivo, ''));
begin
  if not coalesce(private.e_admin_plataforma_papel(array['admin', 'operador']), false) then
    raise exception 'Só a equipa ELOLog (administração ou operação) pode bloquear ou desbloquear clientes.' using errcode = '42501';
  end if;
  if length(v_motivo) < 3 or length(v_motivo) > 500 then raise exception 'Indique o motivo (3 a 500 caracteres).'; end if;
  select c.estado into v_antes from public.clientes c where c.id = p_cliente for update;
  if v_antes is null then raise exception 'Cliente inexistente.' using errcode = 'P0002'; end if;
  if v_antes = 'eliminado' then raise exception 'A conta deste cliente foi eliminada e não pode ser reativada.'; end if;
  if v_antes = v_novo then return v_novo; end if;
  update public.clientes set estado = v_novo where id = p_cliente;  -- o gatilho auditar_estado regista antes → depois
  insert into public.auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, depois, motivo)
    values (null, auth.uid(), 'plataforma', case when p_bloquear then 'bloquear_cliente' else 'desbloquear_cliente' end,
            'clientes', p_cliente::text, jsonb_build_object('estado', v_novo), v_motivo);
  return v_novo;
end $function$;
alter function public.admin_cliente_estado(uuid, boolean, text) owner to postgres;
revoke all on function public.admin_cliente_estado(uuid, boolean, text) from public, anon;
grant execute on function public.admin_cliente_estado(uuid, boolean, text) to authenticated, service_role;

-- Storage: um cliente bloqueado ou eliminado não lê, envia, altera nem apaga ficheiros (as outras políticas mantêm-se)
create policy storage_cliente_ativo on storage.objects as restrictive for all to authenticated
  using (private.cliente_ativo(auth.uid())) with check (private.cliente_ativo(auth.uid()));
