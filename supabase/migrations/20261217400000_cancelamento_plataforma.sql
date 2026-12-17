-- Decisão do Siber (17/12/2026 00:12; nota C1 do Conselho ao PR 112): a ELOLog pode pedir o cancelamento de uma encomenda.
--  · O administrador da ELOLog (papel admin) ABRE o pedido, com motivo (pedir_cancelamento). O prestador é avisado.
--  · O PRESTADOR conclui-o em «Cancelar encomenda» (cancelar_encomenda), como hoje: pode reter parte do pago (só admin_empresa ou
--    financeiro), o resto fica reembolso pendente. Ao cancelar, o pedido fecha-se sozinho (gatilho).
--  · Se o prestador não cancelar em 48 horas, o administrador da ELOLog conclui (concluir_cancelamento_plataforma) com
--    DEVOLUÇÃO TOTAL (retido 0; logo, sem comissão de cancelamento).
--  · O administrador pode retirar o pedido (retirar_pedido_cancelamento), com motivo. Leitura: pedido_cancelamento(encomenda).
--  · Só nos estados em que a encomenda ainda se pode cancelar (encomenda_transicoes → 'cancelada').
--  O corpo do cancelamento passa para private.cancelar_nucleo (o da 20261216990000, sem alterações de regra); cancelar_encomenda
--  mantém a assinatura e as verificações de sessão da empresa e de papel para reter.

create table if not exists public.cancelamento_pedidos (
  id uuid primary key default gen_random_uuid(),
  encomenda_id uuid not null references public.encomendas(id),
  empresa_id uuid not null references public.empresas(id),
  pedido_por uuid not null,
  motivo text not null check (length(trim(motivo)) >= 5),
  estado text not null default 'aberto' check (estado in ('aberto', 'concluido', 'retirado')),
  criado_em timestamptz not null default now(),
  fechado_em timestamptz,
  fechado_por uuid,
  nota_fecho text,
  check ((estado = 'aberto') = (fechado_em is null)));
create unique index if not exists cancelamento_pedidos_um_aberto on public.cancelamento_pedidos (encomenda_id) where estado = 'aberto';
create index if not exists cancelamento_pedidos_empresa on public.cancelamento_pedidos (empresa_id);
alter table public.cancelamento_pedidos enable row level security;
revoke all on public.cancelamento_pedidos from anon, authenticated;
grant select on public.cancelamento_pedidos to authenticated;
drop policy if exists cancelamento_pedidos_ler on public.cancelamento_pedidos;
create policy cancelamento_pedidos_ler on public.cancelamento_pedidos for select to authenticated
  using (private.minha_empresa() = empresa_id or private.e_admin_plataforma_papel(array['admin', 'operador']));

-- Núcleo do cancelamento (corpo da 20261216990000). p_plataforma: a ELOLog conclui (sem sessão da empresa): a transição
-- faz-se aqui, com histórico, em vez de avancar_encomenda (que exige a sessão e o papel da empresa).
create or replace function private.cancelar_nucleo(p_encomenda uuid, p_motivo text, p_retido numeric, p_documentos uuid[], p_plataforma boolean)
  returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare e encomendas; v_pago numeric; v_pend numeric; v_devolver numeric; v_retido numeric := round(coalesce(p_retido, 0), 2);
        v_reemb uuid; v_metodo text; v_txt text; v_com numeric;
begin
  select * into e from encomendas where id = p_encomenda for update;
  if e.id is null then raise exception 'Encomenda inexistente.'; end if;
  if e.estado = 'cancelada' then raise exception 'A encomenda já está cancelada.' using errcode = '22023'; end if;
  if length(trim(coalesce(p_motivo, ''))) < 5 then raise exception 'Indique o motivo do cancelamento (o cliente vê esta observação).' using errcode = '22023'; end if;
  if private.numerario_pendente(e.id) > 0 then
    raise exception 'Há % € em numerário de terreno por confirmar. Confirme-o ou anule-o antes de cancelar.', private.valor_pt(private.numerario_pendente(e.id)) using errcode = '22023'; end if;
  select coalesce(sum(case when tipo = 'reembolso' then -valor else valor end), 0) into v_pago from pagamentos where encomenda_id = e.id and estado = 'pago';
  select coalesce(sum(valor), 0) into v_pend from pagamentos where encomenda_id = e.id and tipo = 'reembolso' and estado in ('pendente', 'parcial');
  v_pago := greatest(round(v_pago - v_pend, 2), 0);                       -- o que ainda está com o prestador e não tem devolução marcada
  if v_retido < 0 then raise exception 'O valor retido não pode ser negativo.' using errcode = '22023'; end if;
  if v_retido > v_pago + 0.005 then
    raise exception 'O valor retido (% €) não pode passar o que o cliente pagou (% €).', private.valor_pt(v_retido), private.valor_pt(v_pago) using errcode = '22023'; end if;
  v_devolver := round(v_pago - v_retido, 2);

  v_txt := trim(p_motivo) || case when v_pago > 0 then ' · Pago: ' || private.valor_pt(v_pago) || ' €; retido: ' || private.valor_pt(v_retido)
             || ' €; a devolver: ' || private.valor_pt(v_devolver) || ' €.' else '' end;
  perform set_config('elolog.cancelar', 'sim', true);
  if p_plataforma then
    if not exists (select 1 from encomenda_transicoes t where t.de = e.estado and t.para = 'cancelada') then
      raise exception 'No estado atual (%) a encomenda já não pode ser cancelada.', e.estado using errcode = '22023'; end if;
    perform set_config('elolog.transicao', 'on', true);
    update encomendas set estado = 'cancelada' where id = e.id;
    perform set_config('elolog.transicao', 'off', true);
    insert into encomenda_historico (encomenda_id, empresa_id, de, para, nota, user_id, codigo, responsavel, prestador, documentos)
      values (e.id, e.empresa_id, e.estado, 'cancelada', 'Cancelada pela ELOLog: ' || v_txt, auth.uid(), e.codigo, 'ELOLog (plataforma)',
              (select coalesce(nome_comercial, nome) from empresas where id = e.empresa_id), p_documentos);
  else
    perform public.avancar_encomenda(e.id, 'cancelada', v_txt, p_documentos, null);
  end if;
  perform set_config('elolog.cancelar', '', true);
  v_com := private.comissao_cancelamento(e.id, v_retido);               -- C4: 3 % do valor retido (só com comissão congelada)

  if v_devolver > 0.009 then
    select pg.metodo into v_metodo from pagamentos pg where pg.encomenda_id = e.id and pg.estado = 'pago' and pg.tipo <> 'reembolso' order by pg.pago_em desc nulls last limit 1;
    insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, moeda, estado, metodo, referencia)
      values (e.empresa_id, e.id, e.cliente_id, 'reembolso', v_devolver, coalesce(e.moeda, 'EUR'), 'pendente', v_metodo, 'Cancelamento de ' || e.codigo)
      returning id into v_reemb;
  end if;
  update trabalhos_terreno set estado = 'cancelada', notas = coalesce(notas || ' · ', '') || 'Encomenda cancelada', updated_at = now()
   where encomenda_id = e.id and estado in ('planeada', 'em_curso');
  update pedidos_pagamento set estado = 'expirado', updated_at = now() where encomenda_id = e.id and estado = 'pendente';

  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, antes, depois, motivo)
    values (e.empresa_id, auth.uid(), case when p_plataforma then 'plataforma' else private.meu_papel()::text end,
            case when p_plataforma then 'cancelar_encomenda_plataforma' else 'cancelar_encomenda' end, 'encomendas', e.id::text,
            jsonb_build_object('estado', e.estado, 'pago', v_pago),
            jsonb_build_object('estado', 'cancelada', 'retido', v_retido, 'a_devolver', v_devolver, 'reembolso_id', v_reemb, 'comissao', v_com), trim(p_motivo));
  if v_pago > 0 or p_plataforma then
    insert into notificacoes (user_id, empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    select f.id, e.empresa_id, 'encomenda_cancelada', 'Encomenda cancelada' || case when p_plataforma then ' pela ELOLog' else '' end || ' · ' || e.codigo,
           case when v_pago > 0 then 'O cliente pagou ' || private.valor_pt(v_pago) || ' €. Retido: ' || private.valor_pt(v_retido) || ' €.'
             || case when v_devolver > 0.009 then ' Ficou ' || private.valor_pt(v_devolver) || ' € como reembolso pendente: conclua-o em Pagamentos.' else '' end
             else 'Motivo: ' || left(trim(p_motivo), 200) end,
           'encomendas', e.id
      from funcionarios f where f.empresa_id = e.empresa_id and f.ativo and f.papel in ('financeiro', 'admin_empresa');
  end if;
  if e.cliente_id is not null and (v_pago > 0 or p_plataforma) then
    insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
      values (e.cliente_id, 'encomenda_cancelada', 'A encomenda ' || e.codigo || ' foi cancelada',
              case when v_pago <= 0 then ''
                   when v_devolver > 0.009 then 'Vai ser devolvido ' || private.valor_pt(v_devolver) || ' €' || case when v_retido > 0 then ' (o prestador reteve ' || private.valor_pt(v_retido) || ' €)' else '' end || '. '
                   else 'O prestador reteve o valor pago (' || private.valor_pt(v_retido) || ' €). ' end || 'Motivo: ' || left(trim(p_motivo), 200),
              'encomendas', e.id);
  end if;
  return jsonb_build_object('codigo', e.codigo, 'pago', v_pago, 'retido', v_retido, 'a_devolver', v_devolver, 'reembolso_id', v_reemb, 'comissao', v_com);
end $$;
alter function private.cancelar_nucleo(uuid, text, numeric, uuid[], boolean) owner to postgres;
revoke all on function private.cancelar_nucleo(uuid, text, numeric, uuid[], boolean) from public, anon, authenticated;

-- Prestador: mesmas regras de antes (sessão da empresa; reter > 0 só admin_empresa/financeiro — 20261216980000).
create or replace function public.cancelar_encomenda(p_encomenda uuid, p_motivo text, p_retido numeric default 0, p_documentos uuid[] default null)
  returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare e encomendas;
begin
  select * into e from encomendas where id = p_encomenda;
  if e.id is null then raise exception 'Encomenda inexistente.'; end if;
  if private.minha_empresa() is distinct from e.empresa_id then raise exception 'Sem permissão para esta encomenda (inicie a sessão da empresa).' using errcode = '42501'; end if;
  if round(coalesce(p_retido, 0), 2) > 0 and not private.papel_em(array['admin_empresa', 'financeiro']) then
    raise exception 'Só o administrador da empresa ou o financeiro podem reter parte do valor pago. Cancele com devolução total ou peça-lhes.' using errcode = '42501'; end if;
  return private.cancelar_nucleo(p_encomenda, p_motivo, p_retido, p_documentos, false);
end $$;
alter function public.cancelar_encomenda(uuid, text, numeric, uuid[]) owner to postgres;
revoke all on function public.cancelar_encomenda(uuid, text, numeric, uuid[]) from public, anon;
grant execute on function public.cancelar_encomenda(uuid, text, numeric, uuid[]) to authenticated;

-- Fecha o pedido aberto quando a encomenda fica cancelada (por quem quer que seja).
create or replace function private.cancelamento_pedido_fechar() returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  if new.estado = 'cancelada' and old.estado is distinct from 'cancelada' then
    update cancelamento_pedidos set estado = 'concluido', fechado_em = now(), fechado_por = auth.uid()
     where encomenda_id = new.id and estado = 'aberto';
  end if;
  return null;
end $$;
alter function private.cancelamento_pedido_fechar() owner to postgres;
revoke all on function private.cancelamento_pedido_fechar() from public, anon, authenticated;
drop trigger if exists cancelamento_pedido_fechar on public.encomendas;
create trigger cancelamento_pedido_fechar after update of estado on public.encomendas
  for each row execute function private.cancelamento_pedido_fechar();

create or replace function public.pedir_cancelamento(p_encomenda uuid, p_motivo text) returns jsonb
  language plpgsql security definer set search_path to 'public' as $$
declare e encomendas; v_mot text := trim(coalesce(p_motivo, '')); v_id uuid;
begin
  if not private.e_admin_plataforma_papel(array['admin']) then
    raise exception 'Só os administradores da ELOLog pedem o cancelamento de uma encomenda.' using errcode = '42501'; end if;
  if length(v_mot) < 5 then raise exception 'Indique o motivo (pelo menos 5 caracteres; o prestador e o cliente veem-no).' using errcode = '22023'; end if;
  select * into e from encomendas where id = p_encomenda for update;
  if e.id is null then raise exception 'Encomenda inexistente.' using errcode = 'P0002'; end if;
  if e.estado = 'cancelada' then raise exception 'A encomenda já está cancelada.' using errcode = '22023'; end if;
  if not exists (select 1 from encomenda_transicoes t where t.de = e.estado and t.para = 'cancelada') then
    raise exception 'No estado atual (%) a encomenda já não pode ser cancelada.', e.estado using errcode = '22023'; end if;
  if exists (select 1 from cancelamento_pedidos c where c.encomenda_id = e.id and c.estado = 'aberto') then
    raise exception 'Já há um pedido de cancelamento aberto para esta encomenda.' using errcode = '23505'; end if;
  insert into cancelamento_pedidos (encomenda_id, empresa_id, pedido_por, motivo) values (e.id, e.empresa_id, auth.uid(), v_mot) returning id into v_id;
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, antes, depois, motivo)
    values (e.empresa_id, auth.uid(), 'plataforma', 'pedir_cancelamento', 'encomendas', e.id::text, jsonb_build_object('estado', e.estado),
            jsonb_build_object('pedido_id', v_id, 'prazo', now() + interval '48 hours'), v_mot);
  insert into notificacoes (user_id, empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
  select f.id, e.empresa_id, 'cancelamento_pedido', 'A ELOLog pede o cancelamento · ' || e.codigo,
         'Motivo: ' || left(v_mot, 200) || '. Cancele a encomenda na ficha (pode reter parte do pago, com motivo). Sem resposta em 48 horas, a ELOLog cancela com devolução total.',
         'encomendas', e.id
    from funcionarios f where f.empresa_id = e.empresa_id and f.ativo and f.papel in ('admin_empresa', 'financeiro', 'operador');
  return jsonb_build_object('pedido_id', v_id, 'codigo', e.codigo, 'prazo', now() + interval '48 hours');
end $$;

create or replace function public.retirar_pedido_cancelamento(p_encomenda uuid, p_motivo text) returns jsonb
  language plpgsql security definer set search_path to 'public' as $$
declare c cancelamento_pedidos; v_mot text := trim(coalesce(p_motivo, '')); v_cod text;
begin
  if not private.e_admin_plataforma_papel(array['admin']) then
    raise exception 'Só os administradores da ELOLog retiram pedidos de cancelamento.' using errcode = '42501'; end if;
  if length(v_mot) < 5 then raise exception 'Indique o motivo (pelo menos 5 caracteres).' using errcode = '22023'; end if;
  select * into c from cancelamento_pedidos x where x.encomenda_id = p_encomenda and x.estado = 'aberto' for update;
  if c.id is null then raise exception 'Não há pedido de cancelamento aberto para esta encomenda.' using errcode = 'P0002'; end if;
  update cancelamento_pedidos set estado = 'retirado', fechado_em = now(), fechado_por = auth.uid(), nota_fecho = v_mot where id = c.id;
  select codigo into v_cod from encomendas where id = c.encomenda_id;
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, antes, depois, motivo)
    values (c.empresa_id, auth.uid(), 'plataforma', 'retirar_pedido_cancelamento', 'encomendas', c.encomenda_id::text,
            jsonb_build_object('pedido_id', c.id, 'motivo_pedido', c.motivo), jsonb_build_object('estado', 'retirado'), v_mot);
  insert into notificacoes (user_id, empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
  select f.id, c.empresa_id, 'cancelamento_pedido', 'A ELOLog retirou o pedido de cancelamento · ' || v_cod, 'Motivo: ' || left(v_mot, 200) || '. A encomenda continua normalmente.',
         'encomendas', c.encomenda_id
    from funcionarios f where f.empresa_id = c.empresa_id and f.ativo and f.papel in ('admin_empresa', 'financeiro', 'operador');
  return jsonb_build_object('pedido_id', c.id, 'estado', 'retirado');
end $$;

create or replace function public.concluir_cancelamento_plataforma(p_encomenda uuid) returns jsonb
  language plpgsql security definer set search_path to 'public' as $$
declare c cancelamento_pedidos;
begin
  if not private.e_admin_plataforma_papel(array['admin']) then
    raise exception 'Só os administradores da ELOLog concluem o cancelamento.' using errcode = '42501'; end if;
  select * into c from cancelamento_pedidos x where x.encomenda_id = p_encomenda and x.estado = 'aberto' for update;
  if c.id is null then raise exception 'Não há pedido de cancelamento aberto para esta encomenda.' using errcode = 'P0002'; end if;
  if c.criado_em > now() - interval '48 hours' then
    raise exception 'O prestador tem até % para cancelar. Depois disso, a ELOLog pode concluir com devolução total.',
      to_char((c.criado_em + interval '48 hours') at time zone 'Europe/Lisbon', 'DD/MM/YYYY HH24:MI') using errcode = '22023'; end if;
  return private.cancelar_nucleo(c.encomenda_id, c.motivo, 0, null, true);   -- devolução total; o gatilho fecha o pedido
end $$;

create or replace function public.pedido_cancelamento(p_encomenda uuid) returns jsonb
  language plpgsql stable security definer set search_path to 'public' as $$
declare e encomendas; c cancelamento_pedidos; adm boolean := private.e_admin_plataforma_papel(array['admin', 'operador']); cancelavel boolean;
begin
  select * into e from encomendas where id = p_encomenda;
  if e.id is null or (not adm and private.minha_empresa() is distinct from e.empresa_id) then
    raise exception 'Encomenda não encontrada.' using errcode = '42501'; end if;
  select * into c from cancelamento_pedidos x where x.encomenda_id = e.id and x.estado = 'aberto';
  cancelavel := e.estado <> 'cancelada' and exists (select 1 from encomenda_transicoes t where t.de = e.estado and t.para = 'cancelada');
  return jsonb_build_object('cancelavel', cancelavel,
    'aberto', c.id is not null, 'motivo', c.motivo, 'criado_em', c.criado_em, 'prazo', c.criado_em + interval '48 hours',
    'pode_pedir', private.e_admin_plataforma_papel(array['admin']) and c.id is null and cancelavel,
    'pode_retirar', private.e_admin_plataforma_papel(array['admin']) and c.id is not null,
    -- Se a encomenda avançou para um estado que já não se cancela, o pedido só se retira (nota do Conselho ao PR 121).
    'pode_concluir', private.e_admin_plataforma_papel(array['admin']) and c.id is not null and cancelavel and c.criado_em <= now() - interval '48 hours');
end $$;

do $$ declare f text; begin
  foreach f in array array['public.pedir_cancelamento(uuid, text)', 'public.retirar_pedido_cancelamento(uuid, text)',
                           'public.concluir_cancelamento_plataforma(uuid)', 'public.pedido_cancelamento(uuid)'] loop
    execute format('alter function %s owner to postgres', f);
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
