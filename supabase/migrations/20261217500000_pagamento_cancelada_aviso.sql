-- Auditoria 16/12 (nota de seguimento do PR 113): quando um pagamento online (aviso da ifthenpay) chega a uma encomenda já
-- cancelada, o cliente recebia «… A encomenda está paga.». Agora recebe «… que está cancelada. Este valor vai ser-lhe devolvido.».
-- servico_confirmar_pedido = corpo da 20261209100000 com:
--  · v_canc: encomenda cancelada → aviso próprio ao cliente; sem o aviso «Pagamento recebido» à empresa (o gatilho
--    pagamento_depois_cancelar, 20261216970000, já cria o reembolso pendente do valor todo e avisa o financeiro e o administrador);
--  · sem o cálculo de excesso nem o reembolso de excesso nesse caso (evita um segundo reembolso do mesmo dinheiro);
--  · 'encomenda_cancelada' na auditoria. Nada muda para encomendas não canceladas. Permissões mantêm-se (só service_role).

CREATE OR REPLACE FUNCTION "public"."servico_confirmar_pedido"("p_order_id" "text", "p_chave" "text", "p_valor" numeric, "p_origem" "text") RETURNS "text"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare p pedidos_pagamento; c empresa_pagamentos_config; v_pag uuid; en encomendas; v_pago numeric; v_resta numeric; v_excesso numeric; v_reemb_pend numeric; v_expirado boolean;
        v_canc boolean;
begin
  -- Ordem de bloqueio igual em servico_preparar_pedido: encomenda e depois pedido. Dois avisos simultâneos da mesma
  -- encomenda (ex.: Multibanco expirado e MB WAY) ficam em série e o segundo vê o pagamento do primeiro (excesso).
  select * into p from pedidos_pagamento where order_id = p_order_id;
  if p.id is null then return 'desconhecido'; end if;
  perform 1 from encomendas where id = p.encomenda_id for update;
  select * into p from pedidos_pagamento where id = p.id for update;
  select * into c from empresa_pagamentos_config where empresa_id = p.empresa_id;
  if p_origem = 'aviso' and (c.chave_antiphishing is null or p_chave is distinct from c.chave_antiphishing) then return 'chave_invalida'; end if;
  if p.estado = 'pago' then return 'ja_pago'; end if;
  if abs(coalesce(p_valor, -1) - p.valor) > 0.009 then return 'valor_diferente'; end if;
  select * into en from encomendas where id = p.encomenda_id;
  v_canc := en.estado = 'cancelada';   -- pedido feito antes do cancelamento: o gatilho pagamento_depois_cancelar cria o reembolso (20261216970000)
  -- O dinheiro já foi pago na ifthenpay: um pedido expirado também se regista, mas fica assinalado (P7, INT-24).
  v_expirado := p.estado = 'expirado' or (p.expira_em is not null and p.expira_em < now());
  v_pago := (private.pagamento_estado(p.encomenda_id) ->> 'pago')::numeric;  -- reembolsos subtraídos (private.pagamento_estado)
  v_resta := greatest(0, round(coalesce(en.preco_total, 0) - v_pago - p.valor, 2));
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, referencia, pago_em)
  values (p.empresa_id, p.encomenda_id, p.cliente_id, case when v_resta > 0 then 'prestacao' else 'total' end::tipo_pagamento, p.valor, 'pago',
    case when p.metodo = 'mbway' then 'MB WAY' else 'Multibanco' end, coalesce(p.referencia, p.request_id, p.order_id), now())
  returning id into v_pag;
  update pedidos_pagamento set estado = 'pago', pago_em = now(), pagamento_id = v_pag, updated_at = now() where id = p.id;
  v_excesso := case when v_canc then 0 else (private.pagamento_estado(p.encomenda_id) ->> 'excesso_pendente')::numeric end;
  if v_canc then
    -- Encomenda cancelada: o cliente não lê «A encomenda está paga»; o valor todo é devolvido (reembolso pendente pelo gatilho,
    -- que também avisa o financeiro e o administrador da empresa).
    insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (p.cliente_id, 'pagamento_recebido', 'Pagamento recebido numa encomenda cancelada',
      'Recebemos ' || private.valor_pt(p.valor) || ' € da encomenda ' || en.codigo || ', que está cancelada. Este valor vai ser-lhe devolvido.',
      'pagamentos', v_pag);
  else
  insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
  values (p.cliente_id, 'pagamento_recebido', case when v_resta > 0 then 'Prestação recebida' else 'Pagamento recebido' end,
    'Recebemos ' || private.valor_pt(p.valor) || ' € da encomenda ' || en.codigo || '.'
      || case when v_resta > 0 then ' Falta pagar ' || private.valor_pt(v_resta) || ' € antes da expedição.' else ' A encomenda está paga.' end
      || case when v_excesso > 0 then ' O valor pago a mais (' || private.valor_pt(v_excesso) || ' €) vai ser devolvido.' else '' end,
    'pagamentos', v_pag);
  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
  values (p.empresa_id, 'pagamento_recebido', case when v_resta > 0 then 'Prestação recebida · ' else 'Pagamento recebido · ' end || en.codigo,
    private.valor_pt(p.valor) || ' € por ' || case when p.metodo = 'mbway' then 'MB WAY' else 'Multibanco' end || '.'
      || case when v_resta > 0 then ' Em dívida: ' || private.valor_pt(v_resta) || ' €.' else '' end,
    'pagamentos', v_pag);
  end if;
  -- Pagamento acima do total: reembolso pendente pelo excesso ainda não coberto e aviso ao financeiro e ao administrador (INT-24, INT-25).
  select coalesce(sum(valor), 0) into v_reemb_pend from pagamentos
   where encomenda_id = p.encomenda_id and tipo = 'reembolso' and estado in ('pendente', 'parcial');
  if not v_canc and v_excesso - v_reemb_pend > 0.009 then
    insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, referencia)
    values (p.empresa_id, p.encomenda_id, p.cliente_id, 'reembolso', round(v_excesso - v_reemb_pend, 2), 'pendente',
      case when p.metodo = 'mbway' then 'MB WAY' else 'Multibanco' end, 'Excesso de ' || coalesce(p.referencia, p.request_id, p.order_id));
  end if;
  if not v_canc and (v_excesso > 0 or v_expirado) then
    insert into notificacoes (user_id, empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    select f.id, p.empresa_id, 'pagamento_excesso',
      case when v_excesso > 0 then 'Pagamento acima do total · ' else 'Pagamento de pedido expirado · ' end || en.codigo,
      'A encomenda ' || en.codigo || ' recebeu ' || private.valor_pt(p.valor) || ' € por ' || case when p.metodo = 'mbway' then 'MB WAY' else 'Multibanco' end
        || case when v_expirado then ' num pedido já expirado' else '' end || '.'
        || case when v_excesso > 0 then ' Ficou ' || private.valor_pt(v_excesso) || ' € acima do total, registado como reembolso pendente.' else '' end,
      'pagamentos', v_pag
      from funcionarios f where f.empresa_id = p.empresa_id and f.ativo and f.papel in ('financeiro', 'admin_empresa');
    if not found then
      insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
      values (p.empresa_id, 'pagamento_excesso',
        case when v_excesso > 0 then 'Pagamento acima do total · ' else 'Pagamento de pedido expirado · ' end || en.codigo,
        'A encomenda ' || en.codigo || ' recebeu ' || private.valor_pt(p.valor) || ' €'
          || case when v_expirado then ' num pedido já expirado' else '' end || '.'
          || case when v_excesso > 0 then ' Ficou ' || private.valor_pt(v_excesso) || ' € acima do total, registado como reembolso pendente.' else '' end,
        'pagamentos', v_pag);
    end if;
  end if;
  insert into auditoria (empresa_id, acao, entidade, entidade_id, depois)
  values (p.empresa_id, 'pagamento_online', 'pagamentos', v_pag::text,
    jsonb_build_object('metodo', p.metodo, 'valor', p.valor, 'origem', p_origem, 'resta', v_resta, 'pedido_expirado', v_expirado, 'excesso', v_excesso,
                       'encomenda_cancelada', v_canc));
  return 'pago';
end $$;
