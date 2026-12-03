-- v189 — Modelo híbrido C (3/3): envio com o motor de viaturas, proteção de preço e recomendação configurável.
-- A recomendação usa só preço pago pelo cliente, fiabilidade, prazo e serviços. A comissão da Elolog nunca entra na conta.

grant insert (viatura), update (viatura) on public.simulacoes to authenticated;

-- o envio passa a usar o motor com viaturas (sem dados de viatura dá exatamente o mesmo preço de antes)
create or replace function public.enviar_simulacao(p_simulacao uuid, p_empresa uuid)
returns public.simulacoes language plpgsql security definer set search_path = public as $$
declare v_sim simulacoes; m jsonb; v_preco numeric;
begin
  select * into v_sim from simulacoes where id = p_simulacao for update;
  if not found or v_sim.cliente_id is distinct from auth.uid() then raise exception 'Simulação inexistente.'; end if;
  if v_sim.estado <> 'rascunho' then raise exception 'A simulação já foi enviada (%).', v_sim.estado; end if;
  if not exists (select 1 from empresas_disponiveis e where e.id = p_empresa) then raise exception 'Este prestador não está disponível.'; end if;
  m := private.motor_preco_v(p_empresa, null, v_sim.origem, v_sim.destino, v_sim.tipo_carga, v_sim.quantidade, v_sim.peso_kg, v_sim.volume_m3,
         case when v_sim.recolha_na_morada then private.km_recolha(p_empresa, v_sim.recolha_lat, v_sim.recolha_lon, coalesce(nullif(v_sim.recolha_kms ->> p_empresa::text, '')::numeric, v_sim.recolha_distancia_km)) else 0 end,
         v_sim.descricao, v_sim.viatura, v_sim.valor_declarado);
  if (m ->> 'disponivel')::boolean then v_preco := (m ->> 'preco_final')::numeric; end if;
  update simulacoes set estado = 'enviada', empresa_destinatario_id = p_empresa, enviada_em = now(), preco_estimado = v_preco,
         moeda_estimada = coalesce(m ->> 'moeda', 'EUR'), tarifa_estimada_id = (m ->> 'tarifa_id')::uuid, preco_detalhe = case when v_preco is not null then m end
   where id = v_sim.id returning * into v_sim;
  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (p_empresa, 'nova_simulacao', case when v_preco is null then 'Novo pedido de cotação' else 'Nova simulação recebida' end,
            case when v_preco is null then 'De ' || v_sim.origem || ' para ' || v_sim.destino || ': ' || coalesce(m ->> 'mensagem', 'ainda não tem tarifa para este pedido.') || ' Indique o preço ao aceitar.' end,
            'simulacoes', v_sim.id);
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, depois)
    values (p_empresa, auth.uid(), 'cliente', 'enviar_simulacao', 'simulacoes', v_sim.id::text,
            jsonb_build_object('preco_estimado', v_preco, 'tarifa', m ->> 'tarifa_id', 'tarifa_viatura', m ->> 'tarifa_viatura_id', 'origem_tarifa', m ->> 'origem_tarifa', 'pedido_cotacao', v_preco is null));
  return v_sim;
end $$;

-- autorizações de preço abaixo do custo total (administrador da empresa ou Elolog), com motivo
create table if not exists public.precos_autorizacoes (
  id uuid primary key default gen_random_uuid(), simulacao_id uuid not null references public.simulacoes(id) on delete cascade,
  empresa_id uuid not null references public.empresas(id) on delete cascade, preco_minimo numeric not null check (preco_minimo > 0),
  motivo text not null check (length(trim(motivo)) between 5 and 500), autorizado_por uuid references auth.users(id), created_at timestamptz not null default now());
create index if not exists precos_autorizacoes_sim on public.precos_autorizacoes (simulacao_id);
create index if not exists precos_autorizacoes_empresa on public.precos_autorizacoes (empresa_id);
create index if not exists precos_autorizacoes_por on public.precos_autorizacoes (autorizado_por);
alter table public.precos_autorizacoes enable row level security;
revoke all on public.precos_autorizacoes from anon, authenticated;
grant select on public.precos_autorizacoes to authenticated;
do $$ begin if not exists (select 1 from pg_policies where tablename = 'precos_autorizacoes' and policyname = 'pa_ver') then
  create policy pa_ver on public.precos_autorizacoes for select to authenticated using (private.e_admin_plataforma() or empresa_id = private.minha_empresa());
end if; end $$;

create or replace function public.autorizar_preco_abaixo_custo(p_simulacao uuid, p_preco_minimo numeric, p_motivo text)
returns public.precos_autorizacoes language plpgsql security definer set search_path = public as $$
declare s simulacoes; a precos_autorizacoes;
begin
  select * into s from simulacoes where id = p_simulacao;
  if not found then raise exception 'Simulação inexistente.'; end if;
  if not (private.e_admin_plataforma() or (s.empresa_destinatario_id = private.minha_empresa() and private.papel_em(array['admin_empresa']))) then
    raise exception 'Só o administrador da empresa ou a Elolog podem autorizar um preço abaixo do custo.' using errcode = '42501'; end if;
  if coalesce(p_preco_minimo, 0) <= 0 then raise exception 'Indique o preço mínimo autorizado.'; end if;
  if length(trim(coalesce(p_motivo, ''))) < 5 then raise exception 'Explique o motivo (fica registado).'; end if;
  insert into precos_autorizacoes (simulacao_id, empresa_id, preco_minimo, motivo, autorizado_por)
  values (s.id, s.empresa_destinatario_id, round(p_preco_minimo, 2), trim(p_motivo), auth.uid()) returning * into a;
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, depois, motivo)
  values (s.empresa_destinatario_id, auth.uid(), coalesce(private.meu_papel()::text, 'admin_plataforma'), 'autorizar_preco_abaixo_custo', 'simulacoes', s.id::text,
          jsonb_build_object('preco_minimo', a.preco_minimo, 'custo_total', s.preco_detalhe ->> 'custo_total'), a.motivo);
  return a;
end $$;
revoke all on function public.autorizar_preco_abaixo_custo(uuid, numeric, text) from public, anon;
grant execute on function public.autorizar_preco_abaixo_custo(uuid, numeric, text) to authenticated;

-- cada proposta guarda prazo, modalidade, serviços e exclusões; preço abaixo do custo total só com autorização
create or replace function private.proposta_protecao() returns trigger language plpgsql security definer set search_path = public as $$
declare s simulacoes; custo numeric; preco numeric; d jsonb; pd jsonb;
begin
  select * into s from simulacoes where id = new.simulacao_id;
  d := coalesce(new.preco_detalhe, s.preco_detalhe, '{}');
  pd := coalesce(case when new.preco_detalhe ? 'prazo_dias' or new.preco_detalhe ? 'modalidade' then new.preco_detalhe end, s.preco_detalhe, '{}');
  if new.prazo_detalhe is null and (pd ? 'prazo_dias' or pd ? 'modalidade') then
    new.prazo_detalhe := jsonb_build_object('prazo_dias', pd -> 'prazo_dias', 'modalidade', pd -> 'modalidade', 'servicos_incluidos', pd -> 'servicos_incluidos', 'exclusoes', pd -> 'exclusoes');
  end if;
  if new.prazo_dias is null and (pd ->> 'prazo_dias') ~ '^\d+$' then new.prazo_dias := (pd ->> 'prazo_dias')::int; end if;
  if new.estado not in ('enviada', 'aceite') then return new; end if;
  custo := nullif(s.preco_detalhe ->> 'custo_total', '')::numeric;
  if custo is null then return new; end if;                                   -- cotação: não há custo calculado para comparar
  preco := coalesce(nullif(d ->> 'custo_total', '')::numeric, coalesce((d ->> 'preco_prestador')::numeric, new.preco) + coalesce((d ->> 'suplementos_total')::numeric, 0));
  if preco >= custo - 0.005 then return new; end if;
  if private.e_admin_plataforma() or (new.empresa_id = private.minha_empresa() and private.papel_em(array['admin_empresa'])) then
    insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, depois)
    values (new.empresa_id, auth.uid(), coalesce(private.meu_papel()::text, 'admin_plataforma'), 'preco_abaixo_custo', 'simulacoes', s.id::text,
            jsonb_build_object('preco', preco, 'custo_total', custo));
    return new;
  end if;
  if exists (select 1 from precos_autorizacoes a where a.simulacao_id = s.id and a.preco_minimo <= preco + 0.005 and a.created_at > now() - interval '7 days') then return new; end if;
  raise exception 'Este preço (% €) fica abaixo do custo total calculado (% €). Só o administrador da empresa ou a Elolog o podem autorizar.',
    private.valor_pt(preco), private.valor_pt(custo) using errcode = '42501';
end $$;
create or replace trigger propostas_protecao before insert on public.propostas for each row execute function private.proposta_protecao();

-- a encomenda leva os dados da viatura do pedido
create or replace function private.encomenda_viatura() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.viatura is null and new.simulacao_id is not null then select s.viatura into new.viatura from simulacoes s where s.id = new.simulacao_id; end if;
  return new;
end $$;
create or replace trigger encomendas_viatura before insert on public.encomendas for each row execute function private.encomenda_viatura();
