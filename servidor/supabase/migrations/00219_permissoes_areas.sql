-- 00219 — Permissões por área para cada funcionário do prestador.
-- O administrador da empresa pode ESCONDER áreas do menu a um funcionário (areas_negadas) ou MOSTRAR áreas
-- que a função dele não traz (areas_concedidas). Ids = grupos do menu lateral (app/prestador/menu-lateral.js).
-- No servidor, uma área negada corta também o acesso aos dados de Propostas (escrita) e Financeiro.
-- Concessões não alargam o RLS: Propostas e Financeiro só podem ser dados a quem a função já dá esses dados.

alter table public.funcionarios
  add column if not exists areas_negadas    text[] not null default '{}',
  add column if not exists areas_concedidas text[] not null default '{}';

create or replace function private.areas_validas(p text[]) returns boolean
language sql immutable set search_path = '' as $$
  select coalesce(p <@ array['prop','op','rec','arm','tr','cli','eq','fin','doc']::text[], false)
$$;

alter table public.funcionarios drop constraint if exists funcionarios_areas_validas;
alter table public.funcionarios add constraint funcionarios_areas_validas
  check (private.areas_validas(areas_negadas) and private.areas_validas(areas_concedidas));

-- Verdadeiro, exceto se quem pede for um funcionário ativo (não administrador) com esta área negada.
create or replace function private.area_ativa(a text) returns boolean
language sql stable security definer set search_path = public as $$
  select not exists (select 1 from funcionarios f where f.id = (select auth.uid()) and f.ativo
                       and f.papel <> 'admin_empresa' and a = any (f.areas_negadas))
$$;
revoke all on function private.area_ativa(text) from public;
grant execute on function private.area_ativa(text) to authenticated;

create or replace function public.servico_atualizar_funcionario(p_empresa uuid, p_alvo uuid, p_autor uuid, p_alt jsonb)
returns funcionarios language plpgsql security definer set search_path to 'public' as $function$ declare
  v_old funcionarios; v_new funcionarios; v_papel papel_funcionario; v_ativo boolean; v_perm text[];
  v_neg text[]; v_con text[]; v_tira_acesso boolean; begin
  if jsonb_typeof(p_alt) is distinct from 'object' then raise exception 'Alterações inválidas.'; end if;
  v_old := (select f from funcionarios f where f.id = p_alvo and f.empresa_id = p_empresa);
  if v_old.id is null then raise exception 'Funcionário não encontrado nesta empresa.'; end if;
  v_papel := coalesce((p_alt ->> 'papel')::papel_funcionario, v_old.papel);
  v_ativo := coalesce((p_alt ->> 'ativo')::boolean, v_old.ativo); v_perm  := case when p_alt ? 'permissoes'
                  then array(select jsonb_array_elements_text(p_alt -> 'permissoes')) else v_old.permissoes end;
  if not private.permissoes_validas(coalesce(v_perm, '{}')) then raise exception 'Permissão desconhecida.'; end if;
  v_neg := case when p_alt ? 'areas_negadas' then array(select distinct jsonb_array_elements_text(p_alt -> 'areas_negadas')) else v_old.areas_negadas end;
  v_con := case when p_alt ? 'areas_concedidas' then array(select distinct jsonb_array_elements_text(p_alt -> 'areas_concedidas')) else v_old.areas_concedidas end;
  if not private.areas_validas(coalesce(v_neg, '{}')) or not private.areas_validas(coalesce(v_con, '{}')) then raise exception 'Área desconhecida.'; end if;
  if v_neg && v_con then raise exception 'Uma área não pode estar negada e concedida ao mesmo tempo.'; end if;
  -- o administrador vê tudo e o operador de terreno tem um menu fixo: não guardam áreas
  if v_papel in ('admin_empresa', 'operador_terreno') then v_neg := '{}'; v_con := '{}'; end if;
  if v_papel not in ('operador', 'financeiro') and v_con && array['prop', 'fin'] then
    raise exception 'Propostas e Financeiro só podem ser dados a operadores e financeiros.'; end if;
  v_tira_acesso := (v_old.ativo and not v_ativo) or (v_old.papel = 'admin_empresa' and v_papel <> 'admin_empresa');
  if v_tira_acesso then perform private.validar_alteracao_acesso(p_empresa, p_alvo, p_autor, true); end if;
  if v_ativo and not v_old.ativo then perform public.servico_verificar_limite_funcionarios(p_empresa); end if;
  update funcionarios set nome             = coalesce(nullif(trim(p_alt ->> 'nome'), ''), nome),
      papel            = v_papel, ativo            = v_ativo,
      numero_interno   = case when p_alt ? 'numero_interno'   then nullif(trim(p_alt ->> 'numero_interno'), '')   else numero_interno end,
      veiculo_habitual = case when p_alt ? 'veiculo_habitual' then nullif(trim(p_alt ->> 'veiculo_habitual'), '') else veiculo_habitual end,
      telefone         = case when p_alt ? 'telefone'         then nullif(trim(p_alt ->> 'telefone'), '')         else telefone end,
      licenca_conducao = case when p_alt ? 'licenca_conducao' then nullif(trim(p_alt ->> 'licenca_conducao'), '') else licenca_conducao end,
      permissoes       = coalesce(v_perm, '{}'), areas_negadas = coalesce(v_neg, '{}'), areas_concedidas = coalesce(v_con, '{}')
    where id = p_alvo and empresa_id = p_empresa
   returning * into v_new;
  -- perder acesso ou mudar de função fecha logo a sessão de empresa (obriga a novo login)
  if v_tira_acesso or v_new.papel is distinct from v_old.papel then
    delete from sessoes_empresa where user_id = p_alvo; end if;
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, antes, depois)
    values (p_empresa, p_autor, 'admin_empresa', 'atualizar_funcionario', 'funcionarios', p_alvo::text,
            jsonb_build_object('papel', v_old.papel, 'ativo', v_old.ativo, 'permissoes', v_old.permissoes,
                               'areas_negadas', v_old.areas_negadas, 'areas_concedidas', v_old.areas_concedidas),
            jsonb_build_object('papel', v_new.papel, 'ativo', v_new.ativo, 'permissoes', v_new.permissoes,
                               'areas_negadas', v_new.areas_negadas, 'areas_concedidas', v_new.areas_concedidas));
  return v_new; end $function$;

-- Propostas: negar a área impede criar/editar propostas (a leitura fica, porque encomendas e preços dependem dela).
alter policy prop_prestador_criar on public.propostas with check ((empresa_id = private.minha_empresa())
  and private.papel_em(array['admin_empresa','operador','financeiro']) and (select private.area_ativa('prop'))
  and exists (select 1 from simulacoes s where s.id = propostas.simulacao_id and s.empresa_destinatario_id = propostas.empresa_id
              and s.estado = any (array['enviada'::estado_simulacao, 'respondida'::estado_simulacao])));
alter policy prop_prestador_editar on public.propostas using ((empresa_id = private.minha_empresa())
  and private.papel_em(array['admin_empresa','operador','financeiro']) and (select private.area_ativa('prop')));

-- Financeiro: negar a área tira a leitura e a escrita de pagamentos, faturas e regras.
alter policy pag_empresa_ver on public.pagamentos using ((empresa_id = private.minha_empresa())
  and ((private.papel_em(array['admin_empresa','financeiro','operador']) and (select private.area_ativa('fin')))
       or registado_por = (select auth.uid())));
alter policy pag_financeiro_criar on public.pagamentos with check ((empresa_id = private.minha_empresa())
  and registado_por = (select auth.uid()) and private.papel_em(array['admin_empresa','financeiro']) and (select private.area_ativa('fin')));
alter policy pag_financeiro_editar on public.pagamentos using ((empresa_id = private.minha_empresa())
  and private.papel_em(array['admin_empresa','financeiro']) and (select private.area_ativa('fin')));
alter policy faturas_empresa_ver on public.faturas using ((empresa_id = private.minha_empresa())
  and private.papel_em(array['admin_empresa','financeiro','operador']) and (select private.area_ativa('fin')));
alter policy pedidos_empresa_ver on public.pedidos_pagamento using ((empresa_id = private.minha_empresa())
  and private.papel_em(array['admin_empresa','financeiro','operador']) and (select private.area_ativa('fin')));
alter policy regras_fin_empresa on public.regras_financeiras
  using ((empresa_id = private.minha_empresa()) and private.papel_em(array['admin_empresa','financeiro']) and (select private.area_ativa('fin')))
  with check ((empresa_id = private.minha_empresa()) and private.papel_em(array['admin_empresa','financeiro']) and (select private.area_ativa('fin')));
alter policy subscricoes_propria on public.subscricoes using ((empresa_id = private.minha_empresa())
  and private.papel_em(array['admin_empresa','financeiro']) and (select private.area_ativa('fin')));
alter policy faturas_empresa on public.faturas_plataforma using ((empresa_id = private.minha_empresa())
  and private.papel_em(array['admin_empresa','financeiro']) and (select private.area_ativa('fin')));
alter policy comissoes_empresa on public.regras_comissao using ((empresa_id = private.minha_empresa())
  and private.papel_em(array['admin_empresa','financeiro']) and (select private.area_ativa('fin')));

-- Clientes: negar a área tira as notas internas (a lista continua legível porque as encomendas mostram o cliente).
alter policy cliente_notas_empresa on public.cliente_notas
  using ((empresa_id = private.minha_empresa()) and private.papel_em(array['admin_empresa','operador','financeiro']) and (select private.area_ativa('cli')))
  with check ((empresa_id = private.minha_empresa()) and autor_id = (select auth.uid())
              and private.papel_em(array['admin_empresa','operador','financeiro']) and (select private.area_ativa('cli')));
