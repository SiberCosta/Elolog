-- Decisão do Siber (17/12 22:03): as prestações contam a partir da DATA DA ESCOLHA DO PLANO, não da aceitação nem da criação
-- da encomenda. Antes, a âncora era comissao_calculada_em (aceitação) ou created_at, e uma encomenda antiga ficava com
-- prestações já vencidas no momento da escolha (visto no teste real de 17/12: ELO_DEMO-000003, âncora 02/12).
--  - opcoes_prestacoes: sem plano escolhido, as opções mostram o calendário a contar de hoje (now()); com plano, da âncora gravada.
--  - escolher_plano_prestacoes: a 1.ª escolha grava âncora = now(); mudar de plano depois mantém a âncora da 1.ª escolha
--    (o prazo não recomeça ao trocar de plano).
-- Planos já escolhidos não mudam (a âncora gravada mantém-se). Corpos = os da 20261217100000 com só a linha da âncora mudada.

create or replace function public.opcoes_prestacoes(p_encomenda text) returns jsonb language plpgsql stable security definer
  set search_path to 'public' as $$
declare a record; c condicoes_pagamento; planos jsonb; ancora timestamptz; atual encomenda_planos; pago numeric;
begin
  select * into a from private.plano_acesso(p_encomenda);
  c := private.condicao_atual((a.e).empresa_id);
  planos := coalesce(c.planos, private.planos_gerais());
  select * into atual from encomenda_planos where encomenda_id = (a.e).id;
  ancora := coalesce(atual.ancora, now());                                           -- decisão 17/12: conta da escolha do plano
  pago := private.pago_liquido((a.e).id);
  return jsonb_build_object('origem', case when c.id is null then 'geral' else 'prestador' end, 'versao', c.versao,
    'moeda', coalesce((a.e).moeda, 'EUR'), 'total', round(coalesce((a.e).preco_total, 0), 2), 'escolhido', atual.n,
    'minimo', private.prestacao_minima((a.e).preco_total, greatest(0, round(coalesce((a.e).preco_total, 0) - pago, 2))),
    'pode_mudar', (a.e).estado <> 'cancelada' and (not exists (select 1 from pagamentos pg where pg.encomenda_id = (a.e).id and pg.tipo <> 'reembolso' and pg.estado = 'pago')
                   or (a.quem = 'equipa' and private.papel_em(array['admin_empresa', 'financeiro']))),
    'opcoes', (select jsonb_agg(jsonb_build_object('n', k::int, 'prestacoes', private.plano_prestacoes(v, (a.e).preco_total, ancora)) order by k::int)
                 from jsonb_each(planos) x(k, v)));
end $$;
alter function public.opcoes_prestacoes(text) owner to postgres;
revoke all on function public.opcoes_prestacoes(text) from public, anon;
grant execute on function public.opcoes_prestacoes(text) to authenticated;

create or replace function public.escolher_plano_prestacoes(p_encomenda text, p_n integer, p_motivo text default null) returns jsonb
  language plpgsql security definer set search_path to 'public' as $$
declare a record; e encomendas; c condicoes_pagamento; planos jsonb; atual encomenda_planos; pago_um boolean; ancora timestamptz; linhas jsonb;
        prest jsonb; reg jsonb;
begin
  select * into a from private.plano_acesso(p_encomenda);
  select * into e from encomendas where id = (a.e).id for update;
  if e.estado = 'cancelada' then raise exception 'A encomenda está cancelada.' using errcode = '22023'; end if;
  if coalesce(e.preco_total, 0) <= 0 then raise exception 'A encomenda ainda não tem preço: o plano de prestações escolhe-se depois.' using errcode = '22023'; end if;
  if p_n is null or p_n not in (2, 3, 4, 6) then raise exception 'Só são permitidas 2, 3, 4 ou 6 prestações.' using errcode = '22023'; end if;
  c := private.condicao_atual(e.empresa_id);
  planos := coalesce(c.planos, private.planos_gerais());
  linhas := planos -> p_n::text;
  if linhas is null then raise exception 'O prestador não oferece o pagamento em % prestações.', p_n using errcode = '22023'; end if;
  pago_um := exists (select 1 from pagamentos pg where pg.encomenda_id = e.id and pg.tipo <> 'reembolso' and pg.estado = 'pago');
  select * into atual from encomenda_planos where encomenda_id = e.id for update;
  if pago_um and atual.id is not null then
    if not (a.quem = 'equipa' and private.papel_em(array['admin_empresa', 'financeiro'])) then
      raise exception 'Depois do 1.º pagamento, só o administrador da empresa ou o financeiro podem mudar o plano.' using errcode = '42501'; end if;
    if length(trim(coalesce(p_motivo, ''))) < 5 then raise exception 'Indique o motivo da mudança do plano.' using errcode = '22023'; end if;
  end if;
  ancora := coalesce(atual.ancora, now());                                           -- decisão 17/12: conta da escolha do plano
  prest := private.plano_prestacoes(linhas, e.preco_total, ancora);
  reg := jsonb_build_object('em', now(), 'tipo', 'plano', 'por', auth.uid(), 'quem', a.quem, 'de_n', atual.n, 'para_n', p_n,
                            'versao', c.versao, 'motivo', nullif(trim(coalesce(p_motivo, '')), ''));
  if atual.id is null then
    insert into encomenda_planos (encomenda_id, empresa_id, condicao_id, versao, n, ancora, prestacoes, ajustes, escolhido_por)
      values (e.id, e.empresa_id, c.id, c.versao, p_n, ancora, prest, jsonb_build_array(reg), auth.uid());
  else
    update encomenda_planos set condicao_id = c.id, versao = c.versao, n = p_n, prestacoes = prest, ajustes = ajustes || reg,
           escolhido_por = auth.uid(), updated_at = now() where id = atual.id;
  end if;
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, antes, depois, motivo)
    values (e.empresa_id, auth.uid(), coalesce(private.meu_papel()::text, a.quem), 'escolher_plano_prestacoes', 'encomendas', e.id::text,
            jsonb_build_object('n', atual.n, 'versao', atual.versao), jsonb_build_object('n', p_n, 'versao', c.versao, 'prestacoes', prest),
            nullif(trim(coalesce(p_motivo, '')), ''));
  -- Aviso à outra parte.
  if a.quem = 'cliente' then
    insert into notificacoes (user_id, empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    select f.id, e.empresa_id, 'plano_prestacoes', 'Plano de prestações · ' || e.codigo, 'O cliente escolheu pagar em ' || p_n || ' prestações.', 'encomendas', e.id
      from funcionarios f where f.empresa_id = e.empresa_id and f.ativo and f.papel in ('financeiro', 'admin_empresa');
  elsif e.cliente_id is not null then
    insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
      values (e.cliente_id, 'plano_prestacoes', 'Plano de prestações · ' || e.codigo,
              'A encomenda ' || e.codigo || ' fica a pagar em ' || p_n || ' prestações. Veja o calendário no estado do pedido.', 'encomendas', e.id);
  end if;
  return jsonb_build_object('codigo', e.codigo, 'n', p_n, 'versao', c.versao, 'prestacoes', prest);
end $$;
alter function public.escolher_plano_prestacoes(text, integer, text) owner to postgres;
revoke all on function public.escolher_plano_prestacoes(text, integer, text) from public, anon;
grant execute on function public.escolher_plano_prestacoes(text, integer, text) to authenticated;
