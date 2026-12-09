-- Comissão recalculada quando o prestador aceita sem mudar o preço (decisão do Siber, 09/12/2026 10:33, opção (a) do Conselho).
-- Antes, aceitar_simulacao reutilizava a comissão calculada na SIMULAÇÃO: simulado antes de ativar a regra e aceite depois ficava
-- sem comissão; simulado com a regra ativa e aceite depois de a desativar ficava com ela.
-- private.comissao_na_aceitacao(preco_detalhe, empresa, origem, destino): escolhe a regra ativa agora (mesmo método da tarifa; viaturas
-- e cotações sem método), aplica-a à base congelada (comissao_base) e grava comissao, comissao_regra e comissao_base. O preço ao
-- cliente (preco_final) fica igual; o líquido do prestador acerta a diferença: líquido novo = líquido + comissão antiga − comissão nova.
-- Guarda a comissão da simulação em comissao_simulacao. Sem regra ativa na aceitação: comissão 0 e sem regra.
-- Usada nos dois momentos de aceitação que criam encomendas a partir de um preço:
--   aceitar_simulacao (o prestador aceita sem mudar o preço) e aceitar_proposta (o cliente aceita a proposta; Conselho 09/12).
--   Proposta sem preco_detalhe: a base é o preço da proposta (preco_prestador = preço, suplementos 0), como numa cotação.
-- criar_encomenda_prestador (encomenda criada pelo prestador ou no terreno) não é tratada aqui: o Siber decidiu a 09/12 10:40 que estas
--   encomendas pagam comissão, calculada na criação (ver 20261209500000_comissao_encomenda_prestador).

CREATE OR REPLACE FUNCTION "private"."comissao_na_aceitacao"("p_det" "jsonb", "p_empresa" "uuid", "p_origem" "text", "p_destino" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare c regras_comissao; met metodo_cobranca; cb numeric; antiga numeric; nova numeric; r jsonb;
begin
  if p_det is null or jsonb_typeof(p_det) <> 'object' then return p_det; end if;
  if p_det ->> 'origem_tarifa' in ('prestador', 'geral') then met := nullif(p_det -> 'tarifa' ->> 'metodo', '')::metodo_cobranca; end if;
  c := private.comissao_escolhida(p_empresa, met, p_origem, p_destino);
  cb := coalesce(nullif(p_det ->> 'comissao_base', '')::numeric, private.comissao_base(p_det));
  antiga := coalesce(nullif(p_det ->> 'comissao', '')::numeric, 0);
  nova := private.comissao_valor(c, cb);
  r := p_det || jsonb_build_object('comissao', nova, 'comissao_base', cb, 'comissao_simulacao', antiga, 'comissao_calculada_em', now(),
    'comissao_regra', case when c.id is null then null else jsonb_build_object('id', c.id, 'nome', c.nome, 'tipo_valor', c.tipo_valor, 'valor', c.valor, 'promocional', c.promocional) end);
  if p_det ? 'liquido_prestador' then r := r || jsonb_build_object('liquido_prestador', (p_det ->> 'liquido_prestador')::numeric + antiga - nova); end if;
  if p_det ? 'valor_liquidar' then r := r || jsonb_build_object('valor_liquidar', (p_det ->> 'valor_liquidar')::numeric + antiga - nova); end if;
  return r;
end $$;
ALTER FUNCTION "private"."comissao_na_aceitacao"("jsonb", "uuid", "text", "text") OWNER TO "postgres";
REVOKE ALL ON FUNCTION "private"."comissao_na_aceitacao"("jsonb", "uuid", "text", "text") FROM PUBLIC;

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
  if p_preco is null or v_sim.preco_estimado is not distinct from v_preco then
    -- Sem mudar o preço: a comissão é a da regra ativa NA ACEITAÇÃO (decisão do Siber, 09/12 10:33); o preço ao cliente não muda.
    v_det := private.comissao_na_aceitacao(v_sim.preco_detalhe, v_sim.empresa_destinatario_id, v_sim.origem, v_sim.destino);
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

CREATE OR REPLACE FUNCTION "public"."aceitar_proposta"("p_proposta" "uuid") RETURNS "public"."encomendas"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_prop propostas; v_sim simulacoes; v_enc encomendas; v_det jsonb;
begin
  select * into v_prop from propostas where id = p_proposta for update;
  if not found then raise exception 'Proposta inexistente.'; end if;
  select * into v_sim from simulacoes where id = v_prop.simulacao_id for update;
  if v_sim.cliente_id is distinct from auth.uid() then raise exception 'Sem permissão.'; end if;
  if v_prop.estado <> 'enviada' then raise exception 'A proposta já não está disponível (%).', v_prop.estado; end if;
  if v_prop.validade is not null and v_prop.validade < current_date then raise exception 'A proposta expirou.'; end if;
  v_det := coalesce(v_prop.preco_detalhe, case when v_sim.preco_estimado = v_prop.preco then v_sim.preco_detalhe end,
    -- proposta sem detalhe: a base é o preço da proposta, como numa cotação
    jsonb_build_object('disponivel', true, 'origem_tarifa', 'cotacao', 'moeda', coalesce(v_prop.moeda, 'EUR'), 'preco_prestador', v_prop.preco,
      'suplementos', '[]'::jsonb, 'suplementos_total', 0, 'comissao', 0, 'comissao_regra', null, 'apresentacao', 'incluida',
      'preco_final', v_prop.preco, 'liquido_prestador', v_prop.preco));
  -- A comissão é a da regra ativa quando o cliente aceita (decisão do Siber, 09/12 10:33); o preço da proposta não muda.
  v_det := private.comissao_na_aceitacao(v_det, v_prop.empresa_id, v_sim.origem, v_sim.destino);
  v_det := private.preco_congelado(v_det, v_prop.preco, v_prop.moeda, v_prop.tarifa_id);
  update propostas set estado = 'aceite', respondida_em = now(), preco_detalhe = v_det where id = v_prop.id;
  update propostas set estado = 'recusada', respondida_em = now() where simulacao_id = v_prop.simulacao_id and id <> v_prop.id and estado = 'enviada';
  update simulacoes set estado = 'convertida' where id = v_sim.id;
  insert into encomendas (empresa_id, cliente_id, simulacao_id, proposta_id, origem, destino, tipo_carga, descricao, quantidade, peso_kg, volume_m3, volumes, preco_total, moeda, estado, criado_por, preco_detalhe)
  values (v_prop.empresa_id, v_sim.cliente_id, v_sim.id, v_prop.id, v_sim.origem, v_sim.destino, v_sim.tipo_carga, v_sim.descricao, v_sim.quantidade, v_sim.peso_kg, v_sim.volume_m3, v_sim.volumes,
          v_prop.preco, v_prop.moeda, 'aprovacao', auth.uid(), v_det) returning * into v_enc;
  insert into encomenda_historico (encomenda_id, empresa_id, de, para, nota, user_id) values (v_enc.id, v_enc.empresa_id, null, 'aprovacao', 'Proposta aceite pelo cliente', auth.uid());
  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (v_enc.empresa_id, 'proposta_aceite', 'O cliente aceitou o preço: nova encomenda ' || v_enc.codigo,
            v_enc.origem || ' → ' || v_enc.destino || ' · ' || private.valor_pt(v_prop.preco) || ' ' || coalesce(v_prop.moeda, 'EUR') || '. Aprove em «Aprovar pedidos».', 'encomendas', v_enc.id);
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, depois)
    values (v_enc.empresa_id, auth.uid(), 'cliente', 'aceitar_proposta', 'propostas', v_prop.id::text, jsonb_build_object('encomenda', v_enc.codigo));
  return v_enc;
end $$;
ALTER FUNCTION "public"."aceitar_proposta"("p_proposta" "uuid") OWNER TO "postgres";
