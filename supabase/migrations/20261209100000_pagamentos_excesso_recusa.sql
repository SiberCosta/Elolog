-- Pagamentos online: pedidos expirados e excesso; rótulo da comissão congelada; recusa de propostas (09/12/2026).
-- Pedidos pelo Conselho Técnico na auditoria do PR #35 e da Interface (PR #38); aprovados para seguir pelo Siber a 09/12.
-- 1. servico_confirmar_pedido: um pedido expirado que é pago na ifthenpay continua a ser registado (o dinheiro entrou),
--    mas fica assinalado na auditoria e no aviso ao financeiro. Se o total pago passar o preço, cria um reembolso pendente
--    pelo excesso ainda não coberto por outros reembolsos pendentes (P7, INT-24, INT-25). O reembolso continua a ser feito à mão.
-- 2. servico_preparar_pedido: ao criar um pedido novo, expira os pedidos pendentes de qualquer método, não só do mesmo (PG-10).
-- 3. encomenda_ficha: o rótulo da comissão vem só da regra congelada em preco_detalhe.comissao_regra; sem ela,
--    «aceite sem regra de comissão», mesmo com comissão 0 e uma regra ativa hoje (COM-09).
--    Na ficha, «pendentes» deixa de contar reembolsos; estes vêm em «reembolsos_pendentes».
-- Concorrência: servico_confirmar_pedido e servico_preparar_pedido bloqueiam a encomenda (FOR UPDATE) antes do pedido,
--    na mesma ordem, para que dois avisos ou dois pedidos simultâneos fiquem em série.
-- 4. recusar_proposta: a simulação só volta a «enviada» quando não fica nenhuma outra proposta por decidir.

CREATE OR REPLACE FUNCTION "public"."servico_confirmar_pedido"("p_order_id" "text", "p_chave" "text", "p_valor" numeric, "p_origem" "text") RETURNS "text"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare p pedidos_pagamento; c empresa_pagamentos_config; v_pag uuid; en encomendas; v_pago numeric; v_resta numeric; v_excesso numeric; v_reemb_pend numeric; v_expirado boolean;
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
  -- O dinheiro já foi pago na ifthenpay: um pedido expirado também se regista, mas fica assinalado (P7, INT-24).
  v_expirado := p.estado = 'expirado' or (p.expira_em is not null and p.expira_em < now());
  v_pago := (private.pagamento_estado(p.encomenda_id) ->> 'pago')::numeric;  -- reembolsos subtraídos (private.pagamento_estado)
  v_resta := greatest(0, round(coalesce(en.preco_total, 0) - v_pago - p.valor, 2));
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, referencia, pago_em)
  values (p.empresa_id, p.encomenda_id, p.cliente_id, case when v_resta > 0 then 'prestacao' else 'total' end::tipo_pagamento, p.valor, 'pago',
    case when p.metodo = 'mbway' then 'MB WAY' else 'Multibanco' end, coalesce(p.referencia, p.request_id, p.order_id), now())
  returning id into v_pag;
  update pedidos_pagamento set estado = 'pago', pago_em = now(), pagamento_id = v_pag, updated_at = now() where id = p.id;
  v_excesso := (private.pagamento_estado(p.encomenda_id) ->> 'excesso_pendente')::numeric;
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
  -- Pagamento acima do total: reembolso pendente pelo excesso ainda não coberto e aviso ao financeiro e ao administrador (INT-24, INT-25).
  select coalesce(sum(valor), 0) into v_reemb_pend from pagamentos
   where encomenda_id = p.encomenda_id and tipo = 'reembolso' and estado in ('pendente', 'parcial');
  if v_excesso - v_reemb_pend > 0.009 then
    insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, referencia)
    values (p.empresa_id, p.encomenda_id, p.cliente_id, 'reembolso', round(v_excesso - v_reemb_pend, 2), 'pendente',
      case when p.metodo = 'mbway' then 'MB WAY' else 'Multibanco' end, 'Excesso de ' || coalesce(p.referencia, p.request_id, p.order_id));
  end if;
  if v_excesso > 0 or v_expirado then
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
    jsonb_build_object('metodo', p.metodo, 'valor', p.valor, 'origem', p_origem, 'resta', v_resta, 'pedido_expirado', v_expirado, 'excesso', v_excesso));
  return 'pago';
end $$;


CREATE OR REPLACE FUNCTION "public"."servico_preparar_pedido"("p_cliente" "uuid", "p_encomenda" "text", "p_metodo" "text", "p_telemovel" "text", "p_valor" numeric DEFAULT NULL::numeric) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $_$
declare en encomendas; c empresa_pagamentos_config; v_pago numeric; v_falta numeric; v_min numeric; v_valor numeric; p pedidos_pagamento;
begin
  -- Bloqueia a encomenda (mesma ordem que servico_confirmar_pedido): dois pedidos simultâneos não deixam dois pendentes (PG-10).
  select * into en from encomendas where codigo = p_encomenda and cliente_id = p_cliente for update;
  if en.id is null then raise exception 'Encomenda não encontrada.'; end if;
  select * into c from empresa_pagamentos_config where empresa_id = en.empresa_id and ativo;
  if c.empresa_id is null then raise exception 'Esta empresa ainda não aceita pagamentos online.'; end if;
  if p_metodo = 'multibanco' and c.mb_key is null or p_metodo = 'mbway' and c.mbway_key is null then
    raise exception 'Método não disponível para esta empresa.'; end if;
  if p_metodo = 'mbway' and coalesce(p_telemovel, '') !~ '^9[1236][0-9]{7}$' then
    raise exception 'Indique um telemóvel português válido (9 dígitos).'; end if;
  if (select count(*) from pedidos_pagamento where encomenda_id = en.id and created_at > now() - interval '1 hour') >= 6 then
    raise exception 'Demasiados pedidos de pagamento seguidos. Tente daqui a pouco.'; end if;
  v_pago := (private.pagamento_estado(en.id) ->> 'pago')::numeric;  -- reembolsos subtraídos (private.pagamento_estado)
  v_falta := round(coalesce(en.preco_total, 0) - v_pago, 2);
  if v_falta <= 0 then raise exception 'Esta encomenda já está paga.'; end if;
  if p_valor is null then v_valor := v_falta;
  else
    v_valor := round(p_valor, 2);
    v_min := private.prestacao_minima(en.preco_total, v_falta);
    if v_valor > v_falta then raise exception 'O valor não pode passar o que falta pagar (% €).', private.valor_pt(v_falta); end if;
    if v_valor < v_min then raise exception 'Cada prestação tem de ser de pelo menos % €.', private.valor_pt(v_min); end if;
  end if;
  select * into p from pedidos_pagamento where encomenda_id = en.id and metodo = 'multibanco' and p_metodo = 'multibanco'
    and estado = 'pendente' and valor = v_valor and referencia is not null and (expira_em is null or expira_em > now()) limit 1;
  if p.id is not null then return jsonb_build_object('reutilizar', true, 'pedido', to_jsonb(p)); end if;
  -- Um só pedido pendente por encomenda: expira os pendentes de qualquer método (PG-10).
  update pedidos_pagamento set estado = 'expirado', updated_at = now() where encomenda_id = en.id and estado = 'pendente';
  insert into pedidos_pagamento (order_id, empresa_id, encomenda_id, cliente_id, metodo, valor, telemovel)
  values ('EL' || upper(substr(md5(gen_random_uuid()::text), 1, 12)), en.empresa_id, en.id, p_cliente, p_metodo, v_valor, nullif(p_telemovel, ''))
  returning * into p;
  return jsonb_build_object('reutilizar', false, 'pedido', to_jsonb(p), 'sandbox', c.sandbox,
    'chave', case when p_metodo = 'multibanco' then c.mb_key else c.mbway_key end,
    'descricao', 'Encomenda ' || en.codigo || case when v_valor < v_falta then ' (prestação)' else '' end);
end $_$;


CREATE OR REPLACE FUNCTION "public"."encomenda_ficha"("p_codigo" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas; adm boolean := private.e_admin_plataforma(); papel papel_funcionario := private.meu_papel(); r jsonb;
  pago numeric; comissao numeric; ve_estado boolean; regra jsonb; ordem text[] := array['aprovacao','agendamento','recolha','armazenamento','expedicao','em_transito','destino','disponivel','entregue'];
begin
  select * into e from encomendas where codigo = upper(trim(p_codigo)) or id::text = trim(p_codigo);
  if not found then raise exception 'Encomenda não encontrada.'; end if;
  if not adm and private.minha_empresa() is distinct from e.empresa_id then raise exception 'Sem permissão para esta encomenda.'; end if;
  -- Estado de pagamento (private.pagamento_estado): funcionários da empresa da encomenda e plataforma com papel admin ou operador.
  ve_estado := private.minha_empresa() is not distinct from e.empresa_id
    or (adm and exists (select 1 from administradores_plataforma a where a.user_id = auth.uid() and a.ativo and a.papel in ('admin','operador')));
  select coalesce(sum(case when tipo = 'reembolso' then -valor else valor end), 0) into pago from pagamentos where encomenda_id = e.id and estado = 'pago';
  -- Só a comissão congelada no preço aceite (decisão do Siber, 05/12 04:42): sem ela, não há comissão, mesmo com uma regra ativa hoje.
  comissao := (e.preco_detalhe ->> 'comissao')::numeric;
  -- O rótulo vem só da regra congelada no preço (preco_detalhe.comissao_regra), nunca da regra ativa hoje.
  regra := case when jsonb_typeof(e.preco_detalhe -> 'comissao_regra') = 'object' then e.preco_detalhe -> 'comissao_regra' end;
  r := jsonb_build_object(
    'encomenda', to_jsonb(e) - 'pin_validacao_hash',
    'prestador', (select coalesce(nome_comercial, nome) from empresas where id = e.empresa_id),
    'cliente', (select jsonb_build_object('nome', coalesce(c.nome, e.cliente_nome), 'email', c.email, 'telefone', coalesce(c.telefone, e.cliente_telefone), 'nif', coalesce(c.nif, e.cliente_nif))
                  from (select 1) x left join clientes c on c.id = e.cliente_id),
    'simulacao', (select jsonb_build_object('codigo', s.codigo, 'em', s.created_at) from simulacoes s where s.id = e.simulacao_id),
    'proposta', (select jsonb_build_object('preco', p.preco, 'estado', p.estado, 'em', p.respondida_em) from propostas p where p.id = e.proposta_id),
    'chegou_em', (select jsonb_object_agg(para, em) from (select h.para::text para, min(h.created_at) em from encomenda_historico h where h.encomenda_id = e.id group by h.para) t),
    'armazem', (select to_jsonb(ra) || jsonb_build_object('armazem', a.nome) from recibos_armazem ra left join armazens a on a.id = ra.armazem_id where ra.encomenda_id = e.id),
    'entrega', (select to_jsonb(en) from entregas en where en.encomenda_id = e.id),
    'tarefa_destino', (select jsonb_build_object('estado', t.estado, 'notas', t.notas, 'data', t.data) from trabalhos_terreno t where t.encomenda_id = e.id and t.tipo = 'processamento_destino' order by t.created_at desc limit 1),
    'documentos', (select coalesce(jsonb_agg(jsonb_build_object('id', d.id, 'nome', d.nome, 'categoria', d.categoria, 'mime', d.mime, 'caminho', d.storage_path, 'em', d.created_at) order by d.created_at), '[]'::jsonb)
                     from documentos d where d.encomenda_id = e.id and d.verificado),
    'pagamentos', (select coalesce(jsonb_agg(jsonb_build_object('codigo', pg.codigo, 'tipo', pg.tipo, 'valor', pg.valor, 'estado', pg.estado, 'metodo', pg.metodo, 'pago_em', pg.pago_em, 'em', pg.created_at) order by pg.created_at), '[]'::jsonb)
                     from pagamentos pg where pg.encomenda_id = e.id),
    'financeiro', case when ve_estado then private.pagamento_estado(e.id) else '{}'::jsonb end || jsonb_build_object('preco', e.preco_total, 'pago', pago, 'em_divida', greatest(e.preco_total - pago, 0), 'comissao', comissao,
                     'comissao_regra', case when regra is null and coalesce(comissao, 0) = 0 then 'aceite sem regra de comissão'
                       when regra is null then 'regra não registada no preço aceite'
                       when regra ->> 'tipo_valor' = 'percentagem' then (regra ->> 'valor')::numeric || ' %' else (regra ->> 'valor')::numeric || ' € fixo' end,
                     'pendentes', (select count(*) from pagamentos pg where pg.encomenda_id = e.id and pg.tipo <> 'reembolso' and pg.estado in ('pendente','parcial')),
                     'reembolsos_pendentes', (select count(*) from pagamentos pg where pg.encomenda_id = e.id and pg.tipo = 'reembolso' and pg.estado in ('pendente','parcial'))),
    'historico', (select coalesce(jsonb_agg(jsonb_build_object('de', h.de, 'para', h.para, 'em', h.created_at, 'responsavel', coalesce(h.responsavel, f.nome), 'prestador', h.prestador,
                     'nota', h.nota, 'motivo_excecao', h.motivo_excecao, 'documentos', (select jsonb_agg(d.nome) from documentos d where d.id = any (h.documentos))) order by h.id), '[]'::jsonb)
                     from encomenda_historico h left join funcionarios f on f.id = h.user_id where h.encomenda_id = e.id),
    'ocorrencias', (select coalesce(jsonb_agg(jsonb_build_object('codigo', o.codigo, 'tipo', o.tipo, 'gravidade', o.gravidade, 'estado', o.estado, 'descricao', o.descricao, 'resolucao', o.resolucao, 'em', o.created_at) order by o.created_at), '[]'::jsonb)
                     from ocorrencias o where o.encomenda_id = e.id),
    'proximos', (select coalesce(jsonb_agg(jsonb_build_object('para', t.para, 'permitido', papel is not null and papel = any (t.papeis) and not adm,
                     'excecao', t.de = 'aprovacao' and t.para = 'armazenamento', 'falta', to_jsonb(private.encomenda_falta(e, t.para, case when t.de = 'aprovacao' and t.para = 'armazenamento' then 'motivo a indicar' end)))
                     order by array_position(ordem, t.para::text) nulls last), '[]'::jsonb)
                     from encomenda_transicoes t where t.de = e.estado and t.para <> 'cancelada' and not (t.de = 'destino' and t.para = 'entregue')),
    'pode_cancelar', exists (select 1 from encomenda_transicoes t where t.de = e.estado and t.para = 'cancelada' and papel = any (t.papeis)),
    'papel', coalesce(papel::text, case when adm then 'administracao' end));
  return r;
end $$;


CREATE OR REPLACE FUNCTION "public"."recusar_proposta"("p_proposta" "uuid", "p_motivo" "text" DEFAULT NULL::"text") RETURNS "public"."propostas"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_prop propostas; v_sim simulacoes;
begin
  select * into v_prop from propostas where id = p_proposta for update;
  if not found then raise exception 'Proposta inexistente.'; end if;
  select * into v_sim from simulacoes where id = v_prop.simulacao_id for update;
  if v_sim.cliente_id is distinct from auth.uid() then raise exception 'Sem permissão.'; end if;
  if v_prop.estado <> 'enviada' then raise exception 'A proposta já não está disponível (%).', v_prop.estado; end if;
  update propostas set estado = 'recusada', respondida_em = now(), mensagem = coalesce(mensagem || ' · ', '') || 'Recusada pelo cliente' || coalesce(': ' || nullif(left(trim(p_motivo), 300), ''), '')
   where id = v_prop.id returning * into v_prop;
  -- Só volta a «enviada» quando já não há outra proposta por decidir.
  update simulacoes set estado = 'enviada' where id = v_sim.id and estado = 'respondida'
     and not exists (select 1 from propostas o where o.simulacao_id = v_sim.id and o.estado = 'enviada' and o.id <> v_prop.id);
  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (v_prop.empresa_id, 'proposta_recusada', 'O cliente recusou o preço proposto', coalesce(v_sim.codigo || ' · ', '') || v_sim.origem || ' → ' || v_sim.destino ||
            coalesce(' · ' || nullif(left(trim(p_motivo), 200), ''), '') || '. Pode indicar outro preço.', 'simulacoes', v_sim.id);
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, motivo)
    values (v_prop.empresa_id, auth.uid(), 'cliente', 'recusar_proposta', 'propostas', v_prop.id::text, nullif(trim(p_motivo), ''));
  return v_prop;
end $$;
