-- Referência (nota M1 do Conselho, 16/12/2026): corpo final das 13 funções de administração depois da migração
-- 20261216910000_rpcs_admin_papeis, que trocou private.e_admin_plataforma() por private.e_admin_plataforma_papel(...) por
-- substituição dinâmica. NÃO é uma migração e não se corre: serve para ler e comparar. Gerado a partir da linha de base com a
-- mesma substituição; o md5(prosrc) de cada corpo foi comparado com a produção a 16/12/2026 20:55 e é igual nas 13 (lista no fim).
-- As funções que já vinham com CRLF na linha de base mantêm-no (como na produção).

CREATE OR REPLACE FUNCTION "public"."admin_comprovativo_visto"("p_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if not private.e_admin_plataforma_papel(array['admin','operador']) then raise exception 'Apenas a administração da plataforma.'; end if;
  update encomendas_diretas set comprovativo_visto_em = coalesce(comprovativo_visto_em, now()) where id = p_id;
end $$;

CREATE OR REPLACE FUNCTION "public"."admin_corrigir_encomenda_direta"("p_id" "uuid", "p_dados" "jsonb", "p_nota" "text" DEFAULT NULL::"text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas_diretas; n encomendas_diretas; dif text := '';
begin
  if not private.e_admin_plataforma_papel(array['admin','operador']) then raise exception 'Apenas a administração da plataforma.'; end if;
  select * into e from encomendas_diretas where id = p_id for update;
  if not found then raise exception 'Encomenda direta não encontrada.'; end if;
  if e.estado not in ('pendente_validacao', 'em_analise_admin', 'validada') then raise exception 'Só pode corrigir antes de encaminhar ao prestador.'; end if;
  update encomendas_diretas set
    origem = coalesce(nullif(trim(p_dados->>'origem'), ''), origem), destino = coalesce(nullif(trim(p_dados->>'destino'), ''), destino),
    mercadoria = coalesce(nullif(trim(p_dados->>'mercadoria'), ''), mercadoria), volumes = coalesce((p_dados->>'volumes')::int, volumes),
    peso_kg = case when p_dados ? 'peso_kg' then (p_dados->>'peso_kg')::numeric else peso_kg end,
    volume_m3 = case when p_dados ? 'volume_m3' then (p_dados->>'volume_m3')::numeric else volume_m3 end,
    valor_acordado = coalesce((p_dados->>'valor_acordado')::numeric, valor_acordado),
    data_prevista = case when p_dados ? 'data_prevista' then (p_dados->>'data_prevista')::date else data_prevista end,
    observacoes = case when p_dados ? 'observacoes' then nullif(trim(p_dados->>'observacoes'), '') else observacoes end
   where id = p_id returning * into n;
  if not exists (select 1 from public.prestadores_encomenda_direta(n.origem, n.destino) x where x.id = n.empresa_id) then
    raise exception 'Com esta rota, o prestador escolhido pelo cliente deixa de ser elegível. Contacte o cliente.'; end if;
  if n.data_prevista is distinct from e.data_prevista and n.data_prevista < current_date then raise exception 'A data prevista não pode ser no passado.'; end if;
  dif := concat_ws('; ',
    case when n.origem is distinct from e.origem then 'origem: ' || e.origem || ' → ' || n.origem end,
    case when n.destino is distinct from e.destino then 'destino: ' || e.destino || ' → ' || n.destino end,
    case when n.mercadoria is distinct from e.mercadoria then 'mercadoria: ' || n.mercadoria end,
    case when n.volumes is distinct from e.volumes then 'volumes: ' || e.volumes || ' → ' || n.volumes end,
    case when n.peso_kg is distinct from e.peso_kg then 'peso: ' || coalesce(e.peso_kg::text, '—') || ' → ' || coalesce(n.peso_kg::text, '—') || ' kg' end,
    case when n.volume_m3 is distinct from e.volume_m3 then 'volume: ' || coalesce(e.volume_m3::text, '—') || ' → ' || coalesce(n.volume_m3::text, '—') || ' m³' end,
    case when n.valor_acordado is distinct from e.valor_acordado then 'valor: ' || e.valor_acordado || ' → ' || n.valor_acordado || ' €' end,
    case when n.data_prevista is distinct from e.data_prevista then 'data: ' || coalesce(to_char(e.data_prevista, 'DD/MM/YYYY'), '—') || ' → ' || coalesce(to_char(n.data_prevista, 'DD/MM/YYYY'), '—') end,
    case when n.observacoes is distinct from e.observacoes then 'observações atualizadas' end);
  if dif = '' then raise exception 'Não há alterações.'; end if;
  perform private.ed_registar(p_id, n.estado, 'administracao', 'Dados corrigidos — ' || dif || coalesce('. ' || nullif(trim(p_nota), ''), ''));
end $$;

CREATE OR REPLACE FUNCTION "public"."admin_encomenda_direta"("p_id" "uuid", "p_acao" "text", "p_nota" "text" DEFAULT NULL::"text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas_diretas; novo text;
begin
  if not private.e_admin_plataforma_papel(array['admin','operador']) then raise exception 'Apenas a administração da plataforma.'; end if;
  select * into e from encomendas_diretas where id = p_id for update;
  if not found then raise exception 'Encomenda direta não encontrada.'; end if;
  novo := case
    when p_acao = 'analisar'         and e.estado = 'pendente_validacao' then 'em_analise_admin'
    when p_acao = 'pedir_documentos' and e.estado in ('pendente_validacao', 'em_analise_admin', 'validada') then 'em_analise_admin'
    when p_acao in ('validar', 'validar_enviar') and e.estado in ('pendente_validacao', 'em_analise_admin') then 'validada'
    when p_acao = 'nao_validar'      and e.estado in ('pendente_validacao', 'em_analise_admin') then 'nao_validada'
    when p_acao = 'enviar'           and e.estado = 'validada' then 'enviada_prestador' end;
  if novo is null then raise exception 'Esta ação não é possível no estado atual (%).', e.estado; end if;
  if p_acao = 'pedir_documentos' then
    if length(trim(coalesce(p_nota, ''))) < 5 then raise exception 'Indique ao cliente que documentos são precisos.'; end if;
    update encomendas_diretas set pedido_documentos = trim(p_nota), pedido_documentos_em = now() where id = p_id;
    perform private.ed_registar(p_id, novo, 'administracao', 'Documentos pedidos: ' || trim(p_nota)); return; end if;
  if p_acao in ('validar', 'validar_enviar') then
    if e.comprovativo_visto_em is null then raise exception 'Abra e analise o comprovativo antes de validar.'; end if;
    if e.pedido_documentos is not null then raise exception 'Há documentos pedidos ao cliente ainda por receber.'; end if; end if;
  if novo = 'nao_validada' then
    if length(trim(coalesce(p_nota, ''))) < 5 then raise exception 'Indique ao cliente o motivo da não validação.'; end if;
    update encomendas_diretas set motivo = trim(p_nota), motivo_tipo = null, pedido_documentos = null where id = p_id; end if;
  if (novo = 'enviada_prestador' or p_acao = 'validar_enviar') and not exists (select 1 from empresas_disponiveis d where d.id = e.empresa_id) then
    raise exception 'O prestador escolhido já não está ativo. Contacte o cliente para escolher outro.'; end if;
  perform private.ed_registar(p_id, novo, 'administracao', p_nota);
  if p_acao = 'validar_enviar' then perform private.ed_registar(p_id, 'enviada_prestador', 'administracao', null); end if;
end $$;

CREATE OR REPLACE FUNCTION "public"."admin_registar_pedido"("p_dados" "jsonb", "p_empresa" "uuid", "p_preco" numeric DEFAULT NULL::numeric) RETURNS "public"."simulacoes"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_sim simulacoes; v_t tarifas; v_preco numeric; v_cli uuid; v_rem jsonb;
begin
  if not private.e_admin_plataforma_papel(array['admin','operador']) then raise exception 'Sem permissão.'; end if;
  if coalesce(trim(p_dados->>'origem'),'') = '' or coalesce(trim(p_dados->>'destino'),'') = '' then raise exception 'Indique a origem e o destino.'; end if;
  if not exists (select 1 from empresas_disponiveis e where e.id = p_empresa) then raise exception 'Este prestador não está disponível.'; end if;
  if p_preco is not null and (p_preco <= 0 or p_preco > 10000000) then raise exception 'Preço inválido.'; end if;
  v_cli := nullif(p_dados->>'cliente_id','')::uuid;
  if v_cli is not null and not exists (select 1 from clientes where id = v_cli) then raise exception 'Cliente inexistente.'; end if;
  v_rem := coalesce(p_dados->'remetente', '{}'::jsonb);
  if v_cli is null and coalesce(trim(v_rem->>'nome'),'') = '' then raise exception 'Indique o cliente (nome e contacto).'; end if;
  if v_cli is null and coalesce(trim(v_rem->>'telefone'),'') = '' and coalesce(trim(v_rem->>'email'),'') = '' then raise exception 'Indique o telefone ou o email do cliente.'; end if;

  insert into simulacoes (cliente_id, origem, destino, tipo_carga, descricao, quantidade, peso_kg, volume_m3, volumes, recolha_na_morada,
                          recolha_distancia_km, data_prevista, morada_recolha, remetente, destinatario, valor_declarado, observacoes, registado_por, canal)
  values (v_cli, left(trim(p_dados->>'origem'),120), left(trim(p_dados->>'destino'),120), nullif(p_dados->>'tipo_carga',''), left(p_dados->>'descricao',500),
          coalesce((p_dados->>'quantidade')::int, 1), coalesce((p_dados->>'peso_kg')::numeric, 0), coalesce((p_dados->>'volume_m3')::numeric, 0),
          coalesce(p_dados->'volumes', '[]'::jsonb), coalesce((p_dados->>'recolha')::boolean, false), nullif(p_dados->>'km','')::numeric,
          nullif(p_dados->>'data_prevista','')::date, nullif(p_dados->>'morada_recolha',''), v_rem, coalesce(p_dados->'destinatario','{}'::jsonb),
          nullif(p_dados->>'valor_declarado','')::numeric, left(p_dados->>'observacoes',1000), auth.uid(), coalesce(nullif(p_dados->>'canal',''),'telefone'))
  returning * into v_sim;

  v_t := private.tarifa_aplicavel(p_empresa, v_sim.origem, v_sim.destino, v_sim.tipo_carga);
  if v_t.id is not null then
    v_preco := private.preco_com_tarifa(v_t, v_sim.quantidade, v_sim.peso_kg, v_sim.volume_m3)
               + case when v_sim.recolha_na_morada then round(coalesce(v_sim.recolha_distancia_km, 0) * private.custo_recolha_por_km(), 2) else 0 end;
  end if;
  v_preco := coalesce(round(p_preco, 2), v_preco);

  update simulacoes set estado = 'enviada', empresa_destinatario_id = p_empresa, enviada_em = now(), preco_estimado = v_preco,
         moeda_estimada = coalesce(v_t.moeda, 'EUR'), tarifa_estimada_id = v_t.id where id = v_sim.id returning * into v_sim;
  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (p_empresa, 'nova_simulacao', case when v_preco is null then 'Novo pedido de cotação (Elolog)' else 'Novo pedido registado pela Elolog' end,
            v_sim.origem || ' → ' || v_sim.destino || coalesce(' · ' || (v_rem->>'nome'), ''), 'simulacoes', v_sim.id);
  if v_cli is not null then
    insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
      values (v_cli, 'pedido_registado', 'A Elolog registou o seu pedido', v_sim.codigo || ' · ' || v_sim.origem || ' → ' || v_sim.destino, 'simulacoes', v_sim.id);
  end if;
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, depois)
    values (p_empresa, auth.uid(), 'admin_plataforma', 'admin_registar_pedido', 'simulacoes', v_sim.id::text,
            jsonb_build_object('preco', v_preco, 'preco_combinado', p_preco is not null, 'canal', v_sim.canal, 'cliente', v_cli));
  return v_sim;
end $$;

CREATE OR REPLACE FUNCTION "public"."autorizar_preco_abaixo_custo"("p_simulacao" "uuid", "p_preco_minimo" numeric, "p_motivo" "text") RETURNS "public"."precos_autorizacoes"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare s simulacoes; a precos_autorizacoes;
begin
  select * into s from simulacoes where id = p_simulacao;
  if not found then raise exception 'Simulação inexistente.'; end if;
  if not (private.e_admin_plataforma_papel(array['admin']) or (s.empresa_destinatario_id = private.minha_empresa() and private.papel_em(array['admin_empresa']))) then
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

CREATE OR REPLACE FUNCTION "public"."confirmar_pagamento_subscricao"("p_subscricao" "uuid", "p_nota" "text" DEFAULT NULL::"text") RETURNS "public"."subscricoes"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_sub  subscricoes;
  v_emp  empresas;
begin
  if not private.e_admin_plataforma_papel(array['admin']) then raise exception 'Apenas a administração da plataforma.'; end if;

  select * into v_sub from subscricoes where id = p_subscricao for update;
  if not found then raise exception 'Subscrição inexistente.'; end if;
  if v_sub.pago_em is not null then raise exception 'O pagamento desta subscrição já foi confirmado.'; end if;
  if v_sub.estado = 'cancelada' then raise exception 'A subscrição está cancelada.'; end if;

  select * into v_emp from empresas where id = v_sub.empresa_id for update;

  if v_emp.estado = 'aprovada' and v_sub.estado in ('pendente', 'suspensa') then
    -- só pode haver uma ativa: a anterior (mudança de plano) é encerrada
    update subscricoes set estado = 'cancelada' where empresa_id = v_sub.empresa_id and estado = 'ativa' and id <> v_sub.id;
    update subscricoes set pago_em = now(), confirmado_por = auth.uid(), estado = 'ativa'
     where id = v_sub.id returning * into v_sub;
  else
    update subscricoes set pago_em = now(), confirmado_por = auth.uid()
     where id = v_sub.id returning * into v_sub;
  end if;

  insert into faturas_plataforma (empresa_id, tipo, valor, moeda, estado, criado_por)
    values (v_sub.empresa_id, 'recibo', v_sub.valor, 'EUR', 'paga', auth.uid());

  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (v_sub.empresa_id, 'pagamento_confirmado', 'O pagamento da subscrição foi confirmado',
            nullif(trim(coalesce(p_nota, '')), ''), 'subscricoes', v_sub.id);

  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, depois, motivo)
    values (v_sub.empresa_id, auth.uid(), 'admin_plataforma', 'confirmar_pagamento_subscricao', 'subscricoes',
            v_sub.id::text,
            jsonb_build_object('valor', v_sub.valor, 'metodo', v_sub.metodo_pagamento, 'referencia', v_sub.referencia,
                               'estado', v_sub.estado),
            nullif(trim(coalesce(p_nota, '')), ''));
  return v_sub;
end $$;

CREATE OR REPLACE FUNCTION "public"."decidir_empresa"("p_empresa" "uuid", "p_aprovar" boolean, "p_motivo" "text" DEFAULT NULL::"text") RETURNS "public"."empresas"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_emp   empresas;
  v_antes estado_empresa;
  v_sub   uuid;
begin
  if not private.e_admin_plataforma_papel(array['admin']) then raise exception 'Apenas a administração da plataforma.'; end if;
  select estado into v_antes from empresas where id = p_empresa for update;
  if not found then raise exception 'Empresa inexistente.'; end if;

  if p_aprovar then
    if v_antes = 'aprovada' then raise exception 'A empresa já está aprovada.'; end if;
    if exists (select 1 from subscricoes s join planos pl on pl.id = s.plano_id
                where s.empresa_id = p_empresa and s.estado = 'pendente'
                  and pl.preco_mensal > 0 and s.pago_em is null) then
      raise exception 'O pagamento da subscrição ainda não foi confirmado.';
    end if;

    update empresas set estado = 'aprovada', aprovada_por = auth.uid(), aprovada_em = now()
     where id = p_empresa returning * into v_emp;

    select s.id into v_sub from subscricoes s
     where s.empresa_id = p_empresa and (s.estado = 'pendente' or (s.estado = 'suspensa' and s.pago_em is not null))
     order by (s.estado = 'pendente') desc, s.created_at desc limit 1;
    if v_sub is not null then
      update subscricoes set estado = 'ativa', confirmado_por = coalesce(confirmado_por, auth.uid()) where id = v_sub;
    end if;
  else
    if v_antes in ('rejeitada', 'suspensa') then raise exception 'A empresa já está %.', v_antes; end if;
    if length(trim(coalesce(p_motivo, ''))) < 3 then raise exception 'Indique o motivo da decisão.'; end if;

    update empresas set estado = case when v_antes = 'pendente' then 'rejeitada'::estado_empresa
                                      else 'suspensa'::estado_empresa end
     where id = p_empresa returning * into v_emp;
    update subscricoes set estado = 'suspensa' where empresa_id = p_empresa and estado in ('pendente', 'ativa');
    delete from sessoes_empresa where empresa_id = p_empresa;
  end if;

  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (p_empresa, case when p_aprovar then 'empresa_aprovada' else 'empresa_recusada' end,
            case when p_aprovar then 'A sua empresa foi autorizada na plataforma'
                 when v_antes = 'pendente' then 'O pedido de registo da empresa foi recusado'
                 else 'A empresa foi suspensa na plataforma' end,
            nullif(trim(coalesce(p_motivo, '')), ''), 'empresas', p_empresa);

  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, antes, depois, motivo)
    values (p_empresa, auth.uid(), 'admin_plataforma',
            case when p_aprovar then 'aprovar_empresa'
                 when v_antes = 'pendente' then 'recusar_empresa' else 'suspender_empresa' end,
            'empresas', p_empresa::text,
            jsonb_build_object('estado', v_antes), jsonb_build_object('estado', v_emp.estado), p_motivo);
  return v_emp;
end $$;

CREATE OR REPLACE FUNCTION "public"."espaco_definir_acordado"("p_empresa" "uuid", "p_gb" numeric) RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if not private.e_admin_plataforma_papel(array['admin']) then raise exception 'Sem permissão.'; end if;
  if p_gb is not null and (p_gb <= 0 or p_gb > 10000) then raise exception 'Indique um valor entre 0,1 e 10 000 GB.'; end if;
  update empresas set armazenamento_gb_acordado = p_gb where id = p_empresa;
end $$;

CREATE OR REPLACE FUNCTION "public"."guardar_recomendacao_pesos"("p" "jsonb", "p_motivo" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $_$
declare k text; n jsonb := '{}'; soma int := 0; antes jsonb := public.recomendacao_pesos();
begin
  if not private.e_admin_plataforma_papel(array['admin']) then raise exception 'Só a administração Elolog define os pesos da recomendação.' using errcode = '42501'; end if;
  if length(trim(coalesce(p_motivo, ''))) < 5 then raise exception 'Explique o motivo da alteração (fica registado).'; end if;
  foreach k in array array['preco','fiabilidade','prazo','servicos'] loop
    if coalesce(p ->> k, '') !~ '^\d{1,3}$' or (p ->> k)::int > 100 then raise exception 'O peso «%» tem de ser um número inteiro de 0 a 100.', k; end if;
    n := n || jsonb_build_object(k, (p ->> k)::int); soma := soma + (p ->> k)::int;
  end loop;
  if soma <> 100 then raise exception 'Os pesos têm de somar 100 (somam %).', soma; end if;
  insert into private.plataforma_config (chave, valor) values ('recomendacao_pesos', n::text)
  on conflict (chave) do update set valor = excluded.valor;
  insert into auditoria (user_id, papel, acao, entidade, antes, depois, motivo)
  values (auth.uid(), 'admin_plataforma', 'pesos_recomendacao', 'plataforma_config', antes, n, trim(p_motivo));
  return n;
end $_$;

CREATE OR REPLACE FUNCTION "public"."suplemento_decidir"("p_suplemento" "uuid", "p_decisao" "text", "p_motivo" "text" DEFAULT NULL::"text") RETURNS "public"."tarifa_suplementos"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v tarifa_suplementos; v_para text := case p_decisao when 'aprovar' then 'aprovado' when 'rejeitar' then 'rejeitado' when 'suspender' then 'suspenso' when 'reativar' then 'aprovado' end;
begin
  if not private.e_admin_plataforma_papel(array['admin']) then raise exception 'Só a administração Elolog decide sobre suplementos.' using errcode = '42501'; end if;
  if v_para is null then raise exception 'Decisão desconhecida.'; end if;
  if p_decisao in ('rejeitar', 'suspender') and coalesce(trim(p_motivo), '') = '' then raise exception 'Indique o motivo: o prestador vai lê-lo.'; end if;
  perform set_config('elolog.motivo', coalesce(nullif(trim(p_motivo), ''), initcap(p_decisao)), true);
  update tarifa_suplementos set estado = v_para, motivo_decisao = nullif(trim(p_motivo), '') where id = p_suplemento returning * into v;
  if not found then raise exception 'Suplemento inexistente.'; end if;
  if v.empresa_id is not null then
    insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (v.empresa_id, 'suplemento_decisao', 'Suplemento ' || v_para, '«' || v.nome || '»' || coalesce('. ' || nullif(trim(p_motivo), ''), '.'), 'tarifa_suplementos', v.id);
  end if;
  perform set_config('elolog.motivo', '', true);
  return v;
end $$;

CREATE OR REPLACE FUNCTION "public"."tarifa_decidir"("p_tarifa" "uuid", "p_decisao" "text", "p_motivo" "text" DEFAULT NULL::"text") RETURNS "public"."tarifas"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v tarifas; v_para text; v_tit text;
begin
  if not private.e_admin_plataforma_papel(array['admin']) then raise exception 'Só a administração Elolog decide sobre tarifas.' using errcode = '42501'; end if;
  select * into v from tarifas where id = p_tarifa for update;
  if not found then raise exception 'Tarifa inexistente.'; end if;
  v_para := case p_decisao when 'aprovar' then 'aprovada' when 'rejeitar' then 'rejeitada' when 'pedir_alteracoes' then 'alteracoes_pedidas'
                           when 'suspender' then 'suspensa' when 'reativar' then 'aprovada' end;
  if v_para is null then raise exception 'Decisão desconhecida.'; end if;
  if p_decisao in ('aprovar', 'rejeitar', 'pedir_alteracoes') and v.estado <> 'pendente' then raise exception 'Só uma tarifa submetida pode ser %.', replace(p_decisao, '_', ' '); end if;
  if p_decisao = 'suspender' and v.estado <> 'aprovada' then raise exception 'Só uma tarifa aprovada pode ser suspensa.'; end if;
  if p_decisao = 'reativar' and v.estado <> 'suspensa' then raise exception 'Só uma tarifa suspensa pode ser reativada.'; end if;
  if p_decisao <> 'aprovar' and p_decisao <> 'reativar' and coalesce(trim(p_motivo), '') = '' then raise exception 'Indique o motivo: o prestador vai lê-lo.'; end if;
  if v_para = 'aprovada' and v.validade_fim is not null and v.validade_fim < current_date then raise exception 'Esta tarifa já expirou a %.', to_char(v.validade_fim, 'DD/MM/YYYY'); end if;
  perform set_config('elolog.motivo', coalesce(nullif(trim(p_motivo), ''), initcap(replace(p_decisao, '_', ' '))), true);
  update tarifas set estado = v_para, decidida_em = now(), decidida_por = auth.uid(), motivo_decisao = nullif(trim(p_motivo), '') where id = v.id returning * into v;
  if p_decisao = 'aprovar' and v.tarifa_pai_id is not null then
    perform set_config('elolog.motivo', 'Substituída pela versão ' || v.versao, true);
    update tarifas set estado = 'substituida' where id = v.tarifa_pai_id and estado in ('aprovada', 'suspensa', 'inativa', 'pendente', 'alteracoes_pedidas', 'rejeitada');
  end if;
  v_tit := case p_decisao when 'aprovar' then 'Tarifa aprovada: já entra nas simulações' when 'rejeitar' then 'Tarifa rejeitada'
           when 'pedir_alteracoes' then 'A Elolog pediu alterações a uma tarifa' when 'suspender' then 'Tarifa suspensa' else 'Tarifa reativada' end;
  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
  values (v.empresa_id, 'tarifa_decisao', v_tit, '«' || v.nome || '» (versão ' || v.versao || ')' || coalesce('. ' || nullif(trim(p_motivo), ''), '.'), 'tarifas', v.id);
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, depois, motivo)
  values (v.empresa_id, auth.uid(), 'admin_plataforma', 'tarifa_' || p_decisao, 'tarifas', v.id::text, jsonb_build_object('estado', v.estado, 'versao', v.versao), nullif(trim(p_motivo), ''));
  perform set_config('elolog.motivo', '', true);
  return v;
end $$;

CREATE OR REPLACE FUNCTION "public"."veiculo_decidir"("p_veiculo" "uuid", "p_decisao" "text", "p_motivo" "text" DEFAULT NULL::"text") RETURNS "public"."tarifas_veiculos"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v tarifas_veiculos; v_para text := case p_decisao when 'aprovar' then 'aprovado' when 'rejeitar' then 'rejeitado' when 'suspender' then 'suspenso' when 'reativar' then 'aprovado' end;
begin
  if not private.e_admin_plataforma_papel(array['admin']) then raise exception 'Só a administração Elolog decide sobre tarifas de veículos.' using errcode = '42501'; end if;
  if v_para is null then raise exception 'Decisão desconhecida.'; end if;
  if p_decisao in ('rejeitar', 'suspender') and coalesce(trim(p_motivo), '') = '' then raise exception 'Indique o motivo: o prestador vai lê-lo.'; end if;
  perform set_config('elolog.motivo', coalesce(nullif(trim(p_motivo), ''), initcap(p_decisao)), true);
  update tarifas_veiculos set estado = v_para, motivo_decisao = nullif(trim(p_motivo), '') where id = p_veiculo returning * into v;
  if not found then raise exception 'Tarifa de veículo inexistente.'; end if;
  if v.empresa_id is not null then
    insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (v.empresa_id, 'veiculo_decisao', 'Tarifa de veículo ' || v_para, '«' || v.nome || '»' || coalesce('. ' || nullif(trim(p_motivo), ''), '.'), 'tarifas_veiculos', v.id);
  end if;
  perform set_config('elolog.motivo', '', true);
  return v;
end $$;

CREATE OR REPLACE FUNCTION "public"."viatura_nova_versao"("p_base" "uuid", "p_dados" "jsonb", "p_motivo" "text") RETURNS "public"."tarifas_viaturas"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare a tarifas_viaturas; n tarifas_viaturas;
begin
  select * into a from tarifas_viaturas where id = p_base for update;
  if not found then raise exception 'Tarifa inexistente.'; end if;
  if not (auth.uid() is null or private.e_admin_plataforma_papel(array['admin']) or (a.empresa_id = private.minha_empresa() and private.papel_em(array['admin_empresa','financeiro']))) then
    raise exception 'Sem permissão para alterar esta tarifa.' using errcode = '42501'; end if;
  if a.estado = 'suspensa' and not private.e_admin_plataforma_papel(array['admin']) then raise exception 'Esta tarifa foi suspensa pela Elolog.' using errcode = '42501'; end if;
  if coalesce(trim(p_motivo), '') = '' then raise exception 'Indique o motivo da alteração: fica no histórico.'; end if;
  n := jsonb_populate_record(a, (to_jsonb(a) || coalesce(p_dados, '{}') ||
       jsonb_build_object('id', gen_random_uuid(), 'tarifa_pai_id', coalesce(a.tarifa_pai_id, a.id), 'versao', a.versao + 1, 'estado', 'aprovada',
                          'motivo_alteracao', trim(p_motivo), 'criado_por', auth.uid(), 'created_at', now(), 'empresa_id', a.empresa_id)));
  update tarifas_viaturas set estado = 'substituida', motivo_alteracao = trim(p_motivo) where id = a.id;
  insert into tarifas_viaturas select n.* returning * into n;
  return n;
end $$;

-- md5(prosrc) na produção a 16/12/2026 (igual ao corpo acima):
--   admin_comprovativo_visto: 7df736aa7d809dfece8fdb72bfb06fa1
--   admin_corrigir_encomenda_direta: 82e1853114ed977fd27b49598cbdac36
--   admin_encomenda_direta: 8ab6f64e9c6e2250c25a62f55a895b0c
--   admin_registar_pedido: df7d3072a3317e51a5c3dab421f2661f
--   autorizar_preco_abaixo_custo: a1a6433656eb47741c92a23b2147ce7e
--   confirmar_pagamento_subscricao: a1638c3ab4badcabad28e776f834bec2
--   decidir_empresa: 9d3825f337c7672c9a3fae87676227ee
--   espaco_definir_acordado: 6904e789b44c62241df0c3331b29ecac
--   guardar_recomendacao_pesos: c797193685d53c43af7fb89384353679
--   suplemento_decidir: 442b061266549b532b2e0fc961d744a4
--   tarifa_decidir: 9f8d31eb46fd4007399476372389f286
--   veiculo_decidir: 9fcefdff561ecde611e9b645036ad23f
--   viatura_nova_versao: 4ea2bd2c788922d5acf55a267d4a3f30
