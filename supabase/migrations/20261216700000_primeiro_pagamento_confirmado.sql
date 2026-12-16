-- Decisão do Siber (cartão 16/12 17:41, auditoria AUD-016): numa encomenda registada no terreno, o «1.º pagamento» exigido antes de
-- Armazenamento só conta quando o dinheiro está confirmado (pagamento 'pago'). Antes contavam também linhas 'pendente'/'parcial'
-- (numerário declarado no terreno e ainda não confirmado pelo financeiro).
-- As duas funções são iguais às de 20261209000000_pagamento_estado, com essa única diferença.

CREATE OR REPLACE FUNCTION "private"."pagamento_estado"("p_encomenda_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas; v_total numeric; v_bruto numeric; v_reemb numeric; v_pago numeric; v_primeiro boolean; v_etapas jsonb := '[]'::jsonb;
begin
  select * into e from encomendas where id = p_encomenda_id;
  if e.id is null then return null; end if;
  v_total := round(coalesce(e.preco_total, 0), 2);
  select coalesce(sum(valor) filter (where tipo <> 'reembolso'), 0), coalesce(sum(valor) filter (where tipo = 'reembolso'), 0)
    into v_bruto, v_reemb from pagamentos where encomenda_id = e.id and estado = 'pago';
  v_pago := round(v_bruto - v_reemb, 2);
  if e.criada_no_terreno then
    v_primeiro := exists (select 1 from pagamentos pg where pg.encomenda_id = e.id and pg.tipo <> 'reembolso' and pg.estado = 'pago');
    v_etapas := v_etapas || jsonb_build_object('etapa', 'armazenamento', 'exigencia', 'primeiro_pagamento', 'percentagem_acumulada', null, 'cumprida', v_primeiro);
  end if;
  v_etapas := v_etapas || jsonb_build_object('etapa', 'expedicao', 'exigencia', 'percentagem', 'percentagem_acumulada', 100,
    'cumprida', v_total <= 0 or v_pago >= v_total - 0.01);
  return jsonb_build_object(
    'total', v_total,
    'pago', v_pago,
    'falta', greatest(0, round(v_total - v_pago, 2)),
    'pct_pago', case when v_total > 0 then least(100, greatest(0, round(v_pago * 100 / v_total, 2))) end,
    'reembolsos', round(v_reemb, 2),
    'excesso_pendente', greatest(0, round(v_pago - v_total, 2)),
    'moeda', coalesce(e.moeda, 'EUR'),
    'condicao', jsonb_build_object('versao', null, 'origem', 'regras_gerais'),
    'etapas', v_etapas,
    'calendario', '[]'::jsonb);
end $$;

ALTER FUNCTION "private"."pagamento_estado"("p_encomenda_id" "uuid") OWNER TO "postgres";
REVOKE ALL ON FUNCTION "private"."pagamento_estado"("p_encomenda_id" "uuid") FROM PUBLIC;
REVOKE ALL ON FUNCTION "private"."pagamento_estado"("p_encomenda_id" "uuid") FROM "anon", "authenticated";
GRANT ALL ON FUNCTION "private"."pagamento_estado"("p_encomenda_id" "uuid") TO "service_role";

CREATE OR REPLACE FUNCTION "private"."encomenda_falta"("e" "public"."encomendas", "p_para" "public"."estado_encomenda", "p_excecao" "text" DEFAULT NULL::"text") RETURNS "text"[]
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare f text[] := '{}'; r recibos_armazem; v_pago numeric;
begin
  if e.estado = 'aprovacao' and p_para = 'armazenamento' then
    if not (e.criada_no_terreno or private.meu_papel() = 'admin_empresa') then f := f || text 'fluxo autorizado direto para armazém (registo no terreno ou administrador da empresa)'; end if;
    if length(trim(coalesce(p_excecao, ''))) < 5 then f := f || text 'motivo de exceção para dispensar a aprovação'; end if;
  end if;
  if p_para = 'armazenamento' then
    if e.criada_no_terreno then
      if e.cliente_id is null and coalesce(e.cliente_nome, '') = '' then f := f || text 'cliente'; end if;
      if coalesce(e.origem, '') = '' or coalesce(e.destino, '') = '' then f := f || text 'rota'; end if;
      if not exists (select 1 from pagamentos pg where pg.encomenda_id = e.id and pg.tipo <> 'reembolso' and pg.estado = 'pago') then f := f || text 'primeiro pagamento'; end if;
      if e.assinatura_documento_id is null and e.pin_validacao_hash is null then f := f || text 'assinatura ou PIN do cliente'; end if;
    end if;
    select * into r from recibos_armazem where encomenda_id = e.id;
    if r.encomenda_id is null or not r.confirmado or r.quantidade_recebida is null then f := f || text 'receção no armazém com quantidade confirmada';
    elsif e.quantidade is not null and r.quantidade_recebida <> e.quantidade and coalesce(trim(r.ocorrencias), '') = '' then
      f := f || ('ocorrência a explicar a diferença de quantidade (' || r.quantidade_recebida || ' de ' || e.quantidade || ')'); end if;
  end if;
  if p_para = 'expedicao' and not exists (select 1 from recibos_armazem ra where ra.encomenda_id = e.id and ra.confirmado and ra.carga_conferida) then
    f := f || text 'receção confirmada e carga conferida pelo armazém'; end if;
  if p_para = 'expedicao' and coalesce(e.preco_total, 0) > 0 then
    -- Mesmo cálculo que o cliente e a operação veem (private.pagamento_estado): reembolsos subtraídos.
    v_pago := (private.pagamento_estado(e.id) ->> 'pago')::numeric;
    if v_pago < e.preco_total - 0.01 and not (private.meu_papel() = 'admin_empresa' and length(trim(coalesce(p_excecao, ''))) >= 5) then
      f := f || ('pagamento total do cliente (pago ' || private.valor_pt(v_pago) || ' de ' || private.valor_pt(e.preco_total) || ' ' || coalesce(e.moeda, 'EUR') ||
                 '; só o administrador da empresa pode expedir sem pagamento, indicando o motivo)'); end if;
  end if;
  if p_para = 'em_transito' and not (coalesce(e.navio, '') <> '' and coalesce(e.viagem, '') <> '' and e.partida_prevista is not null)
     and not exists (select 1 from manifesto_encomendas me join manifestos m on m.id = me.manifesto_id where me.encomenda_id = e.id
                      and coalesce(m.transportador, '') <> '' and coalesce(m.numero_viagem, '') <> '' and m.partida is not null) then
    f := f || text 'navio, viagem e data prevista de partida'; end if;
  if p_para = 'disponivel' and not exists (select 1 from trabalhos_terreno t where t.encomenda_id = e.id and t.tipo = 'processamento_destino' and t.estado = 'concluida') then
    f := f || text 'processamento no destino concluído'; end if;
  if p_para = 'entregue' then
    if e.estado <> 'disponivel' then f := f || text 'passar por Destino e Disponível (chegada e aviso ao cliente)'; end if;
    if not private.entrega_confirmada(e.id) then f := f || text 'confirmação do levantamento (identificação e assinatura/PIN)'; end if;
  end if;
  return f;
end $$;
