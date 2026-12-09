-- Estado de pagamento num só cálculo (contrato do Arquiteto, 05/12/2026).
-- private.pagamento_estado(p_encomenda_id) é a única fonte de: total, pago, falta, pct_pago, reembolsos, excesso_pendente,
-- condicao {versao}, etapas [{etapa, exigencia, percentagem_acumulada, cumprida}] e calendario [{numero, valor, vencimento, valor_pago, estado}].
-- Usam-na: public.pagamento_resumo (cliente), public.encomenda_ficha (financeiro, equipa da empresa e plataforma admin/operador)
-- private.encomenda_falta (portão de Expedição) e os pagamentos online (servico_preparar_pedido, servico_confirmar_pedido),
-- para que cliente, operação, portão e pedido de pagamento usem o mesmo valor.
-- Regras de cálculo:
--   pago = pagamentos pagos (total/prestação) menos reembolsos pagos (antes, o resumo do cliente e o portão ignoravam os reembolsos).
--   excesso_pendente = o que foi pago acima do total (antes ficava silencioso).
--   condicao.versao e calendario: ainda não existem condições de pagamento versionadas nem plano de prestações guardado;
--   devolvem versao null (origem «regras_gerais») e calendario vazio até essas tabelas existirem. As etapas refletem as regras atuais:
--   1.º pagamento antes de Armazenamento só para encomendas registadas no terreno; 100% antes de Expedição.
-- A ficha só mostra a comissão congelada no preço aceite (preco_detalhe.comissao); sem ela, «aceite sem regra de comissão».
-- Ao confirmar um pagamento online que passe o total, o financeiro e o administrador da empresa recebem um aviso (pagamento_excesso).
-- Não muda permissões: o resumo continua só para o próprio cliente; a ficha mantém o acesso e os campos que já tinha.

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
    v_primeiro := exists (select 1 from pagamentos pg where pg.encomenda_id = e.id and pg.tipo <> 'reembolso' and pg.estado in ('pendente','parcial','pago'));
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


CREATE OR REPLACE FUNCTION "public"."pagamento_resumo"("p_encomenda" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare en encomendas; v_estado jsonb; v_n int;
begin
  select * into en from encomendas where codigo = p_encomenda and cliente_id = auth.uid();
  if en.id is null then raise exception 'Encomenda não encontrada.'; end if;
  v_estado := private.pagamento_estado(en.id);
  select count(*) into v_n from pagamentos where encomenda_id = en.id and estado = 'pago' and tipo <> 'reembolso';
  -- Campos de sempre (total, pago, falta, pagamentos, minimo, online) + os do estado de pagamento.
  return v_estado || jsonb_build_object('pagamentos', v_n,
    'minimo', private.prestacao_minima((v_estado ->> 'total')::numeric, (v_estado ->> 'falta')::numeric),
    'online', exists (select 1 from empresa_pagamentos_config where empresa_id = en.empresa_id and ativo));
end $$;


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
      if not exists (select 1 from pagamentos pg where pg.encomenda_id = e.id and pg.tipo <> 'reembolso' and pg.estado in ('pendente','parcial','pago')) then f := f || text 'primeiro pagamento'; end if;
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


CREATE OR REPLACE FUNCTION "public"."encomenda_ficha"("p_codigo" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas; adm boolean := private.e_admin_plataforma(); papel papel_funcionario := private.meu_papel(); r jsonb;
  pago numeric; comissao numeric; ve_estado boolean; regra regras_comissao; ordem text[] := array['aprovacao','agendamento','recolha','armazenamento','expedicao','em_transito','destino','disponivel','entregue'];
begin
  select * into e from encomendas where codigo = upper(trim(p_codigo)) or id::text = trim(p_codigo);
  if not found then raise exception 'Encomenda não encontrada.'; end if;
  if not adm and private.minha_empresa() is distinct from e.empresa_id then raise exception 'Sem permissão para esta encomenda.'; end if;
  -- Estado de pagamento (private.pagamento_estado): funcionários da empresa da encomenda e plataforma com papel admin ou operador.
  ve_estado := private.minha_empresa() is not distinct from e.empresa_id
    or (adm and exists (select 1 from administradores_plataforma a where a.user_id = auth.uid() and a.ativo and a.papel in ('admin','operador')));
  select coalesce(sum(case when tipo = 'reembolso' then -valor else valor end), 0) into pago from pagamentos where encomenda_id = e.id and estado = 'pago';
  select * into regra from regras_comissao c where c.ativa and (c.empresa_id = e.empresa_id or c.empresa_id is null) order by (c.empresa_id is null), c.updated_at desc limit 1;
  -- Só a comissão congelada no preço aceite (decisão do Siber, 05/12 04:42): sem ela, não há comissão, mesmo com uma regra ativa hoje.
  comissao := (e.preco_detalhe ->> 'comissao')::numeric;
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
                     'comissao_regra', case when comissao is null then 'aceite sem regra de comissão' when regra.id is null then null when regra.tipo_valor = 'percentagem' then regra.valor || ' %' else regra.valor || ' € fixo' end,
                     'pendentes', (select count(*) from pagamentos pg where pg.encomenda_id = e.id and pg.estado in ('pendente','parcial'))),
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


CREATE OR REPLACE FUNCTION "public"."servico_preparar_pedido"("p_cliente" "uuid", "p_encomenda" "text", "p_metodo" "text", "p_telemovel" "text", "p_valor" numeric DEFAULT NULL::numeric) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $_$
declare en encomendas; c empresa_pagamentos_config; v_pago numeric; v_falta numeric; v_min numeric; v_valor numeric; p pedidos_pagamento;
begin
  select * into en from encomendas where codigo = p_encomenda and cliente_id = p_cliente;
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
  update pedidos_pagamento set estado = 'expirado', updated_at = now() where encomenda_id = en.id and estado = 'pendente' and metodo = p_metodo;
  insert into pedidos_pagamento (order_id, empresa_id, encomenda_id, cliente_id, metodo, valor, telemovel)
  values ('EL' || upper(substr(md5(gen_random_uuid()::text), 1, 12)), en.empresa_id, en.id, p_cliente, p_metodo, v_valor, nullif(p_telemovel, ''))
  returning * into p;
  return jsonb_build_object('reutilizar', false, 'pedido', to_jsonb(p), 'sandbox', c.sandbox,
    'chave', case when p_metodo = 'multibanco' then c.mb_key else c.mbway_key end,
    'descricao', 'Encomenda ' || en.codigo || case when v_valor < v_falta then ' (prestação)' else '' end);
end $_$;


CREATE OR REPLACE FUNCTION "public"."servico_confirmar_pedido"("p_order_id" "text", "p_chave" "text", "p_valor" numeric, "p_origem" "text") RETURNS "text"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare p pedidos_pagamento; c empresa_pagamentos_config; v_pag uuid; en encomendas; v_pago numeric; v_resta numeric; v_excesso numeric;
begin
  select * into p from pedidos_pagamento where order_id = p_order_id for update;
  if p.id is null then return 'desconhecido'; end if;
  select * into c from empresa_pagamentos_config where empresa_id = p.empresa_id;
  if p_origem = 'aviso' and (c.chave_antiphishing is null or p_chave is distinct from c.chave_antiphishing) then return 'chave_invalida'; end if;
  if p.estado = 'pago' then return 'ja_pago'; end if;
  if abs(coalesce(p_valor, -1) - p.valor) > 0.009 then return 'valor_diferente'; end if;
  select * into en from encomendas where id = p.encomenda_id;
  v_pago := (private.pagamento_estado(p.encomenda_id) ->> 'pago')::numeric;  -- reembolsos subtraídos (private.pagamento_estado)
  v_resta := greatest(0, round(coalesce(en.preco_total, 0) - v_pago - p.valor, 2));
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, referencia, pago_em)
  values (p.empresa_id, p.encomenda_id, p.cliente_id, case when v_resta > 0 then 'prestacao' else 'total' end::tipo_pagamento, p.valor, 'pago',
    case when p.metodo = 'mbway' then 'MB WAY' else 'Multibanco' end, coalesce(p.referencia, p.request_id, p.order_id), now())
  returning id into v_pag;
  update pedidos_pagamento set estado = 'pago', pago_em = now(), pagamento_id = v_pag, updated_at = now() where id = p.id;
  insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
  values (p.cliente_id, 'pagamento_recebido', case when v_resta > 0 then 'Prestação recebida' else 'Pagamento recebido' end,
    'Recebemos ' || private.valor_pt(p.valor) || ' € da encomenda ' || en.codigo || '.'
      || case when v_resta > 0 then ' Falta pagar ' || private.valor_pt(v_resta) || ' € antes da expedição.' else ' A encomenda está paga.' end,
    'pagamentos', v_pag);
  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
  values (p.empresa_id, 'pagamento_recebido', case when v_resta > 0 then 'Prestação recebida · ' else 'Pagamento recebido · ' end || en.codigo,
    private.valor_pt(p.valor) || ' € por ' || case when p.metodo = 'mbway' then 'MB WAY' else 'Multibanco' end || '.'
      || case when v_resta > 0 then ' Em dívida: ' || private.valor_pt(v_resta) || ' €.' else '' end,
    'pagamentos', v_pag);
  -- Pagamento acima do total: avisar o financeiro (e o administrador) da empresa; o reembolso continua a ser manual.
  v_excesso := (private.pagamento_estado(p.encomenda_id) ->> 'excesso_pendente')::numeric;
  if v_excesso > 0 then
    insert into notificacoes (user_id, empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    select f.id, p.empresa_id, 'pagamento_excesso', 'Pagamento acima do total · ' || en.codigo,
      'A encomenda ' || en.codigo || ' recebeu ' || private.valor_pt(v_excesso) || ' € acima do total. Há um reembolso a tratar.', 'pagamentos', v_pag
      from funcionarios f where f.empresa_id = p.empresa_id and f.ativo and f.papel in ('financeiro', 'admin_empresa');
    if not found then
      insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
      values (p.empresa_id, 'pagamento_excesso', 'Pagamento acima do total · ' || en.codigo,
        'A encomenda ' || en.codigo || ' recebeu ' || private.valor_pt(v_excesso) || ' € acima do total. Há um reembolso a tratar.', 'pagamentos', v_pag);
    end if;
  end if;
  insert into auditoria (empresa_id, acao, entidade, entidade_id, depois)
  values (p.empresa_id, 'pagamento_online', 'pagamentos', v_pag::text,
    jsonb_build_object('metodo', p.metodo, 'valor', p.valor, 'origem', p_origem, 'resta', v_resta));
  return 'pago';
end $$;
