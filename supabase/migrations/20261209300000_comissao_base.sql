-- Base da comissão igual nos três cálculos de preço (INT-27; decisão C1 do Siber, 04/12/2026; autorizado a 09/12 10:28).
-- C1: a comissão incide sobre o serviço do prestador = preço base + taxas + suplementos, sem seguro nem IVA.
--  1. private.comissao_base(preco_detalhe): a única fórmula = preco_prestador + suplementos_total. preco_prestador já inclui as
--     taxas e o suplemento de viatura não operacional (motor_preco_v); seguro e custos operacionais ficam de fora (custos
--     operacionais = valores repassados, como o seguro: decisão do Siber, 09/12 10:28). Os preços das tarifas não incluem IVA.
--  2. motor_preco_d, motor_preco_v e aceitar_simulacao (cotação com preço do prestador) usam-na e congelam «comissao_base» no
--     preco_detalhe; comissao_lancar debita sobre a base congelada (encomendas antigas: recalculada pela mesma fórmula).
--  3. comissao_escolhida: sem método (viaturas e cotações), só servem regras sem método. Antes, uma regra feita só para um método
--     (ex.: «peso») aplicava-se a viaturas e cotações, e até ganhava prioridade à regra geral.
-- Não altera nenhum preco_detalhe já congelado. A regra de comissão continua desligada.

CREATE OR REPLACE FUNCTION "private"."comissao_base"("p_det" "jsonb") RETURNS numeric
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO ''
    AS $$ select round(coalesce(nullif(p_det ->> 'preco_prestador', '')::numeric, 0) + coalesce(nullif(p_det ->> 'suplementos_total', '')::numeric, 0), 2) $$;
ALTER FUNCTION "private"."comissao_base"("jsonb") OWNER TO "postgres";
REVOKE ALL ON FUNCTION "private"."comissao_base"("jsonb") FROM PUBLIC;

CREATE OR REPLACE FUNCTION "private"."comissao_escolhida"("p_empresa" "uuid", "p_metodo" "public"."metodo_cobranca", "p_origem" "text", "p_destino" "text") RETURNS "public"."regras_comissao"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
  select c.* from regras_comissao c
   where c.ativa and (c.inicio is null or c.inicio <= current_date) and (c.fim is null or c.fim >= current_date)
     and (c.empresa_id is null or c.empresa_id = p_empresa) and (c.metodo is null or c.metodo = p_metodo)
     and private.rota_bate(c.rota_origem, p_origem) and private.rota_bate(c.rota_destino, p_destino)
   order by ((c.empresa_id is not null)::int + (c.metodo is not null)::int + (coalesce(c.rota_origem, '') <> '')::int + (coalesce(c.rota_destino, '') <> '')::int) desc,
            c.promocional desc, c.prioridade desc, c.updated_at desc limit 1 $$;
ALTER FUNCTION "private"."comissao_escolhida"("p_empresa" "uuid", "p_metodo" "public"."metodo_cobranca", "p_origem" "text", "p_destino" "text") OWNER TO "postgres";

CREATE OR REPLACE FUNCTION "private"."motor_preco_d"("p_empresa" "uuid", "p_servico" "text", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "q" integer, "peso" numeric, "vol" numeric, "km" numeric, "p_descricao" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
declare t tarifas; g tarifas_gerais; c regras_comissao; cb numeric; base numeric; sup jsonb; com numeric; ap text; met metodo_cobranca; tj jsonb; orig text; moeda text; achou boolean := false;
begin
  t := private.tarifa_escolhida_d(p_empresa, p_servico, p_origem, p_destino, p_tipo_carga, q, peso, vol, p_descricao);
  if t.id is not null then
    met := t.metodo; orig := 'prestador'; moeda := t.moeda; achou := private.descricao_bate(p_descricao, t.nome, t.regras);
    base := private.tarifa_preco(t.metodo, t.valor, t.preco_minimo, t.preco_maximo, t.regras, q, peso, vol);
    tj := jsonb_build_object('id', t.id, 'nome', t.nome, 'versao', t.versao, 'metodo', t.metodo, 'valor', t.valor, 'moeda', t.moeda, 'preco_minimo', t.preco_minimo,
          'preco_maximo', t.preco_maximo, 'limite_min', t.limite_min, 'limite_max', t.limite_max, 'regras', t.regras, 'validade_inicio', t.validade_inicio, 'validade_fim', t.validade_fim, 'notas', t.notas);
  else
    g := private.tarifa_geral_escolhida_d(p_empresa, p_servico, p_origem, p_destino, p_tipo_carga, q, peso, vol, p_descricao);
    if g.id is null then
      return jsonb_build_object('disponivel', false, 'mensagem', 'Não existe uma tarifa automática disponível. Solicite uma cotação personalizada.');
    end if;
    met := g.metodo; orig := 'geral'; moeda := g.moeda; achou := private.descricao_bate(p_descricao, g.nome, g.regras);
    base := private.tarifa_preco(g.metodo, g.valor, g.preco_minimo, g.preco_maximo, g.regras, q, peso, vol);
    tj := jsonb_build_object('id', g.id, 'codigo', g.codigo, 'nome', g.nome, 'versao', g.versao, 'metodo', g.metodo, 'valor', g.valor, 'moeda', g.moeda, 'preco_minimo', g.preco_minimo,
          'preco_maximo', g.preco_maximo, 'limite_min', g.limite_min, 'limite_max', g.limite_max, 'regras', g.regras, 'validade_inicio', g.validade_inicio, 'validade_fim', g.validade_fim, 'condicoes', g.condicoes);
  end if;
  sup := private.suplementos_calc_d(p_empresa, p_servico, p_tipo_carga, km, base, peso, vol);
  c := private.comissao_escolhida(p_empresa, met, p_origem, p_destino);
  cb := private.comissao_base(jsonb_build_object('preco_prestador', base, 'suplementos_total', (sup ->> 'total')::numeric));
  com := private.comissao_valor(c, cb); ap := coalesce(c.apresentacao, 'incluida');
  return jsonb_build_object('disponivel', true, 'origem_tarifa', orig, 'tarifa_id', case when orig = 'prestador' then t.id end, 'tarifa', tj, 'moeda', moeda,
    'pela_descricao', achou,
    'pedido', jsonb_build_object('servico', p_servico, 'origem', p_origem, 'destino', p_destino, 'tipo_carga', p_tipo_carga, 'descricao', p_descricao, 'quantidade', q, 'peso_kg', peso,
                                 'volume_m3', vol, 'recolha_km', km, 'medida', private.tarifa_medida(met, tj -> 'regras', q, peso, vol)),
    'preco_prestador', base, 'suplementos', sup -> 'itens', 'suplementos_total', (sup ->> 'total')::numeric,
    'comissao', com, 'comissao_base', cb, 'apresentacao', ap,
    'comissao_regra', case when c.id is null then null else jsonb_build_object('id', c.id, 'nome', c.nome, 'tipo_valor', c.tipo_valor, 'valor', c.valor, 'promocional', c.promocional) end,
    'preco_final', base + (sup ->> 'total')::numeric + case when ap = 'separada' then com else 0 end,
    'liquido_prestador', base + (sup ->> 'total')::numeric - case when ap = 'incluida' then com else 0 end, 'calculado_em', now());
end $$;
ALTER FUNCTION "private"."motor_preco_d"("p_empresa" "uuid", "p_servico" "text", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "q" integer, "peso" numeric, "vol" numeric, "km" numeric, "p_descricao" "text") OWNER TO "postgres";

CREATE OR REPLACE FUNCTION "private"."motor_preco_v"("p_empresa" "uuid", "p_servico" "text", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "q" integer, "peso" numeric, "vol" numeric, "km" numeric, "p_descricao" "text", "p_viatura" "jsonb", "p_valor" numeric) RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
declare t tarifas_viaturas; r jsonb; m jsonb; sup jsonb; c regras_comissao; com numeric; cb numeric; ap text; custo numeric; seg numeric; op numeric;
begin
  if p_viatura is not null then t := private.tarifa_viatura_escolhida(p_empresa, p_origem, p_destino, p_viatura); end if;
  if t.id is null then
    m := private.motor_preco_d(p_empresa, p_servico, p_origem, p_destino, p_tipo_carga, q, peso, vol, km, p_descricao);
    if not coalesce((m ->> 'disponivel')::boolean, false) then return m; end if;
    custo := (m ->> 'preco_prestador')::numeric + (m ->> 'suplementos_total')::numeric;
    return m || jsonb_build_object('custo_prestador', custo, 'seguro', 0, 'custos_operacionais', 0, 'custo_total', custo,
      'valor_liquidar', (m ->> 'liquido_prestador')::numeric, 'confirmada', true);
  end if;
  r := private.viatura_preco(t, p_viatura, p_valor);
  if not (r ->> 'disponivel')::boolean then
    return private.viatura_info(t) || jsonb_build_object('disponivel', false, 'origem_tarifa', 'viatura', 'moeda', t.moeda,
      'mensagem', (r ->> 'mensagem') || ' Peça uma cotação: o prestador responde com o preço.');
  end if;
  sup := private.suplementos_calc_d(p_empresa, p_servico, p_tipo_carga, km, (r ->> 'base')::numeric, peso, coalesce(vol, (r ->> 'volume_m3')::numeric));
  custo := (r ->> 'base')::numeric + (r ->> 'taxas_total')::numeric + (r ->> 'inoperacional')::numeric + (sup ->> 'total')::numeric;
  seg := (r ->> 'seguro')::numeric; op := (r ->> 'custo_operacional')::numeric;
  c := private.comissao_escolhida(p_empresa, null, p_origem, p_destino);
  cb := private.comissao_base(jsonb_build_object('preco_prestador', (r ->> 'base')::numeric + (r ->> 'taxas_total')::numeric + (r ->> 'inoperacional')::numeric,
                                                  'suplementos_total', (sup ->> 'total')::numeric));
  com := private.comissao_valor(c, cb); ap := coalesce(c.apresentacao, 'incluida');
  return private.viatura_info(t) || jsonb_build_object('disponivel', true, 'confirmada', true, 'origem_tarifa', 'viatura', 'tarifa_id', null, 'moeda', t.moeda,
    'pedido', jsonb_build_object('servico', p_servico, 'origem', p_origem, 'destino', p_destino, 'tipo_carga', p_tipo_carga, 'descricao', p_descricao,
                                 'viatura', p_viatura, 'valor_declarado', p_valor, 'recolha_km', km),
    'preco_base', (r ->> 'base')::numeric, 'taxas', r -> 'taxas', 'taxas_total', (r ->> 'taxas_total')::numeric, 'inoperacional', (r ->> 'inoperacional')::numeric,
    'preco_prestador', (r ->> 'base')::numeric + (r ->> 'taxas_total')::numeric + (r ->> 'inoperacional')::numeric,
    'suplementos', sup -> 'itens', 'suplementos_total', (sup ->> 'total')::numeric,
    'custo_prestador', custo, 'seguro', seg, 'custos_operacionais', op, 'custo_total', custo + op,
    'comissao', com, 'comissao_base', cb, 'apresentacao', ap,
    'comissao_regra', case when c.id is null then null else jsonb_build_object('id', c.id, 'nome', c.nome, 'tipo_valor', c.tipo_valor, 'valor', c.valor, 'promocional', c.promocional) end,
    'preco_final', custo + seg + op + case when ap = 'separada' then com else 0 end,
    'valor_liquidar', custo + seg + op - case when ap = 'incluida' then com else 0 end,
    'liquido_prestador', custo + seg + op - case when ap = 'incluida' then com else 0 end, 'calculado_em', now());
end $$;
ALTER FUNCTION "private"."motor_preco_v"("p_empresa" "uuid", "p_servico" "text", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "q" integer, "peso" numeric, "vol" numeric, "km" numeric, "p_descricao" "text", "p_viatura" "jsonb", "p_valor" numeric) OWNER TO "postgres";

CREATE OR REPLACE FUNCTION "public"."aceitar_simulacao"("p_simulacao" "uuid", "p_preco" numeric DEFAULT NULL::numeric) RETURNS "public"."encomendas"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_sim simulacoes; v_enc encomendas; v_prop uuid; v_preco numeric; v_det jsonb; c regras_comissao; com numeric; cb numeric;
begin
  if private.minha_empresa() is null or not private.papel_em(array['admin_empresa','operador']) then raise exception 'Sem permissão para aceitar simulações.'; end if;
  select * into v_sim from simulacoes where id = p_simulacao for update;
  if not found or v_sim.empresa_destinatario_id is distinct from private.minha_empresa() then raise exception 'Simulação inexistente.'; end if;
  if v_sim.estado not in ('enviada', 'respondida') then raise exception 'A simulação já não está disponível (%).', v_sim.estado; end if;
  v_preco := coalesce(p_preco, v_sim.preco_estimado);
  if v_preco is null or v_preco <= 0 then raise exception 'Indique o preço para este pedido de cotação.'; end if;
  if v_preco > 10000000 then raise exception 'Preço inválido.'; end if;
  v_preco := round(v_preco, 2);
  if p_preco is null or v_sim.preco_estimado is not distinct from v_preco then v_det := v_sim.preco_detalhe;
  else
    c := private.comissao_escolhida(v_sim.empresa_destinatario_id, null, v_sim.origem, v_sim.destino); cb := private.comissao_base(jsonb_build_object('preco_prestador', v_preco, 'suplementos_total', 0));
    com := private.comissao_valor(c, cb);
    v_det := jsonb_build_object('disponivel', true, 'origem_tarifa', 'cotacao', 'moeda', coalesce(v_sim.moeda_estimada, 'EUR'), 'preco_prestador', v_preco, 'suplementos', '[]'::jsonb,
      'suplementos_total', 0, 'comissao', com, 'comissao_base', cb, 'apresentacao', coalesce(c.apresentacao, 'incluida'),
      'comissao_regra', case when c.id is null then null else jsonb_build_object('id', c.id, 'nome', c.nome, 'tipo_valor', c.tipo_valor, 'valor', c.valor) end,
      'preco_final', v_preco + case when c.apresentacao = 'separada' then com else 0 end,
      'liquido_prestador', v_preco - case when coalesce(c.apresentacao, 'incluida') = 'incluida' then com else 0 end);
    v_preco := (v_det ->> 'preco_final')::numeric;
  end if;
  v_det := private.preco_congelado(v_det, v_preco, coalesce(v_sim.moeda_estimada, 'EUR'), v_sim.tarifa_estimada_id);
  update propostas set estado = 'cancelada', respondida_em = now() where simulacao_id = v_sim.id and empresa_id = v_sim.empresa_destinatario_id and estado = 'enviada';
  if v_sim.cliente_id is not null and (v_sim.preco_estimado is null or v_preco > v_sim.preco_estimado) then
    insert into propostas (simulacao_id, empresa_id, tarifa_id, preco, moeda, estado, mensagem, criado_por, validade, preco_detalhe)
    values (v_sim.id, v_sim.empresa_destinatario_id, v_sim.tarifa_estimada_id, v_preco, coalesce(v_sim.moeda_estimada, 'EUR'), 'enviada',
            case when v_sim.preco_estimado is null then 'Preço indicado pelo prestador para o seu pedido de cotação.' else 'O prestador indicou um preço diferente do calculado.' end,
            auth.uid(), current_date + 7, v_det) returning id into v_prop;
    update simulacoes set estado = 'respondida' where id = v_sim.id;
    insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
      values (v_sim.cliente_id, 'proposta_recebida', 'Tem um preço para aceitar', coalesce(v_sim.codigo || ' · ', '') || v_sim.origem || ' → ' || v_sim.destino || ': ' ||
              private.valor_pt(v_preco) || ' ' || coalesce(v_sim.moeda_estimada, 'EUR') || '. Aceite ou recuse na sua área, em Propostas.', 'propostas', v_prop);
    insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, depois)
      values (v_sim.empresa_destinatario_id, auth.uid(), private.meu_papel()::text, 'propor_preco', 'simulacoes', v_sim.id::text,
              jsonb_build_object('proposta', v_prop, 'preco', v_preco, 'preco_calculado', v_sim.preco_estimado));
    return null;
  end if;
  insert into propostas (simulacao_id, empresa_id, tarifa_id, preco, moeda, estado, mensagem, criado_por, respondida_em, preco_detalhe)
  values (v_sim.id, v_sim.empresa_destinatario_id, v_sim.tarifa_estimada_id, v_preco, coalesce(v_sim.moeda_estimada, 'EUR'), 'aceite',
          case when p_preco is not null and v_sim.preco_estimado is distinct from round(p_preco, 2) then 'Aceite com preço indicado pelo prestador.' else 'Aceite ao preço calculado pelas tarifas do prestador.' end,
          auth.uid(), now(), v_det) returning id into v_prop;
  update simulacoes set estado = 'convertida', preco_estimado = v_preco where id = v_sim.id;
  insert into encomendas (empresa_id, cliente_id, simulacao_id, proposta_id, origem, destino, tipo_carga, descricao, quantidade, peso_kg, volume_m3, volumes, preco_total, moeda, estado,
                          data_prevista, morada_recolha, remetente, destinatario, valor_declarado, observacoes, criado_por, preco_detalhe)
  values (v_sim.empresa_destinatario_id, v_sim.cliente_id, v_sim.id, v_prop, v_sim.origem, v_sim.destino, v_sim.tipo_carga, v_sim.descricao, v_sim.quantidade, v_sim.peso_kg, v_sim.volume_m3,
          v_sim.volumes, v_preco, coalesce(v_sim.moeda_estimada, 'EUR'), 'aprovacao', v_sim.data_prevista, v_sim.morada_recolha, v_sim.remetente, v_sim.destinatario, v_sim.valor_declarado,
          v_sim.observacoes, auth.uid(), v_det) returning * into v_enc;
  insert into encomenda_historico (encomenda_id, empresa_id, de, para, nota, user_id) values (v_enc.id, v_enc.empresa_id, null, 'aprovacao', 'Simulação aceite pelo prestador', auth.uid());
  insert into notificacoes (user_id, para_plataforma, tipo, titulo, corpo, referencia_tabela, referencia_id)
  values (v_sim.cliente_id, v_sim.cliente_id is null, 'simulacao_aceite',
          case when v_sim.cliente_id is null then 'Prestador aceitou um pedido registado pela Elolog' else 'O prestador aceitou o seu pedido' end,
          'Encomenda ' || v_enc.codigo || ' criada' || case when v_sim.cliente_id is null then '. Informe o cliente: ' || coalesce(v_sim.remetente->>'nome','') || ' ' || coalesce(v_sim.remetente->>'telefone','') else ' e a aguardar aprovação operacional.' end,
          'encomendas', v_enc.id);
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, depois)
  values (v_enc.empresa_id, auth.uid(), private.meu_papel()::text, 'aceitar_simulacao', 'simulacoes', v_sim.id::text, jsonb_build_object('encomenda', v_enc.codigo, 'preco', v_preco));
  return v_enc;
end $$;
ALTER FUNCTION "public"."aceitar_simulacao"("p_simulacao" "uuid", "p_preco" numeric) OWNER TO "postgres";

CREATE OR REPLACE FUNCTION "private"."comissao_lancar"("p_encomenda_id" "uuid", "p_pagamento_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas; pg pagamentos; est jsonb; com numeric; regra jsonb; regra_id uuid; deb comissao_lancamentos; ja numeric; v numeric;
begin
  select * into e from encomendas where id = p_encomenda_id for update;   -- em série com os pagamentos da mesma encomenda
  if e.id is null then return; end if;
  select * into pg from pagamentos where id = p_pagamento_id;
  select * into deb from comissao_lancamentos where encomenda_id = e.id and tipo = 'debito';
  if pg.tipo = 'reembolso' then
    -- Estorno proporcional ao que deixou de estar pago: a comissão líquida passa a ser débito × min(1, pago/total).
    -- Devolver um excesso (pago acima do total) não estorna nada; nunca estorna mais do que o débito.
    if deb.id is null then return; end if;
    est := private.pagamento_estado(e.id);
    if coalesce((est ->> 'total')::numeric, 0) <= 0 then return; end if;
    select coalesce(-sum(valor), 0) into ja from comissao_lancamentos where estorna_id = deb.id;
    v := (deb.valor - ja) - round(deb.valor * least(1, greatest(0, (est ->> 'pago')::numeric) / (est ->> 'total')::numeric), 2);
    if v > 0 then
      insert into comissao_lancamentos (empresa_id, encomenda_id, tipo, estorna_id, pagamento_id, regra_id, base, percentagem, valor, moeda, mes_referencia)
      values (deb.empresa_id, e.id, 'estorno', deb.id, pg.id, deb.regra_id, deb.base, deb.percentagem, -v, deb.moeda, private.mes_lisboa(now()));
    end if;
    return;
  end if;
  if deb.id is not null then return; end if;                             -- um só débito por encomenda
  est := private.pagamento_estado(e.id);
  if coalesce((est ->> 'total')::numeric, 0) <= 0 or (est ->> 'pago')::numeric < (est ->> 'total')::numeric - 0.01 then return; end if;
  -- Só a comissão congelada no preço aceite (COM-09), e só se a regra congelada continuar ativa (desativar trava lançamentos novos).
  com := nullif(e.preco_detalhe ->> 'comissao', '')::numeric;
  regra := case when jsonb_typeof(e.preco_detalhe -> 'comissao_regra') = 'object' then e.preco_detalhe -> 'comissao_regra' end;
  regra_id := nullif(regra ->> 'id', '')::uuid;
  if com is null or com <= 0 or regra_id is null then return; end if;
  if not exists (select 1 from regras_comissao r where r.id = regra_id and r.ativa) then return; end if;
  insert into comissao_lancamentos (empresa_id, encomenda_id, tipo, pagamento_id, regra_id, base, percentagem, valor, moeda, mes_referencia)
  values (e.empresa_id, e.id, 'debito', pg.id, regra_id,
    coalesce(nullif(e.preco_detalhe ->> 'comissao_base', '')::numeric, private.comissao_base(e.preco_detalhe)),
    case when regra ->> 'tipo_valor' = 'percentagem' then (regra ->> 'valor')::numeric end,
    round(com, 2), coalesce(e.preco_detalhe ->> 'moeda', e.moeda, 'EUR'), private.mes_lisboa(now()));
end $$;
ALTER FUNCTION "private"."comissao_lancar"("uuid", "uuid") OWNER TO "postgres";
