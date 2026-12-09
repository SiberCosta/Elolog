-- Alteração do preço de uma encomenda e comissão (contrato CT-COM-2 do Arquiteto; decisão do Siber 09/12/2026 15:05:
-- «Prestador sobe, só plataforma desce»).
--  1. public.alterar_preco_encomenda(encomenda, preço, motivo): o ÚNICO caminho para mudar encomendas.preco_total.
--     - Motivo obrigatório (5 caracteres ou mais), sempre.
--     - Antes de qualquer pagamento pago: administrador ou financeiro da empresa sobem ou descem.
--     - Depois do 1.º pagamento pago: a empresa só sobe (o cliente é avisado, notificação preco_alterado);
--       descer passa a ser só da plataforma (administrador/operador). A empresa que tenta descer recebe 42501.
--     - Cada mudança fica em preco_detalhe.ajustes[] = {valor, preco_antes, preco_depois, motivo, autor_id, papel, em} e na auditoria
--       (antes/depois/motivo). preco_total não tem IVA separado no modelo atual: o ajuste é a diferença de preço (sem IVA).
--  2. private.comissao_base soma os ajustes. A base congelada na aceitação/criação fica em comissao_base_inicial e
--     comissao_base = inicial + soma dos ajustes. A comissão recalcula-se com a regra JÁ congelada (comissao_regra: percentagem ou
--     valor fixo), nunca com a ativa; sem comissão congelada continua sem comissão. Líquido = líquido + diferença + comissão antiga − nova.
--  3. Livro: depois do débito, uma correção é sempre um lançamento novo (nunca update), com estorna_id = débito original e origem 'preco':
--     - comissão desce → estorno imediato da diferença (até ao líquido já lançado);
--     - comissão sobe → débito complementar quando o pago chega a 100 % do preço novo (C3), e só com a regra congelada ainda ativa.
--     Estornos por reembolso passam a ter origem 'reembolso' e calculam-se sobre a comissão devida a 100 % (débitos − estornos de preço).
--     Voltar a 100 % depois de um reembolso continua a não gerar débito novo (COM-03).
--  4. Moeda: criar_encomenda_prestador deixa de fixar EUR (moeda do pedido, senão STN para empresas de São Tomé e Príncipe, senão EUR);
--     os lançamentos usam sempre a moeda da encomenda.
--     Preço abaixo do já pago (só a plataforma): reembolso pendente pelo excesso não coberto + aviso pagamento_excesso (Conselho 09/12).
--  5. Mudar preco_total diretamente (UPDATE) deixa de ser possível: sem permissão de coluna e o gatilho exige a função.

-- 1. Livro ------------------------------------------------------------------------------------------------------------------------
ALTER TABLE "public"."comissao_lancamentos" ADD COLUMN IF NOT EXISTS "origem" "text" DEFAULT 'pagamento' NOT NULL;
UPDATE "public"."comissao_lancamentos" SET "origem" = 'reembolso' WHERE "tipo" = 'estorno' AND "origem" = 'pagamento';
ALTER TABLE "public"."comissao_lancamentos" DROP CONSTRAINT IF EXISTS "comissao_lancamento_sinal";
ALTER TABLE "public"."comissao_lancamentos" ADD CONSTRAINT "comissao_lancamento_sinal" CHECK (
     ("tipo" = 'debito'  AND "valor" > 0 AND "estorna_id" IS NULL     AND "origem" = 'pagamento')
  OR ("tipo" = 'debito'  AND "valor" > 0 AND "estorna_id" IS NOT NULL AND "origem" = 'preco')
  OR ("tipo" = 'estorno' AND "valor" < 0 AND "estorna_id" IS NOT NULL AND "origem" IN ('reembolso', 'preco')));
DROP INDEX IF EXISTS "public"."comissao_um_debito_por_encomenda";
CREATE UNIQUE INDEX IF NOT EXISTS "comissao_um_debito_por_encomenda" ON "public"."comissao_lancamentos" ("encomenda_id")
  WHERE "tipo" = 'debito' AND "estorna_id" IS NULL;

-- 2. Base ------------------------------------------------------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "private"."comissao_base"("p_det" "jsonb") RETURNS numeric
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO ''
    AS $$ select round(coalesce(nullif(p_det ->> 'preco_prestador', '')::numeric, 0) + coalesce(nullif(p_det ->> 'suplementos_total', '')::numeric, 0)
  + coalesce((select sum(nullif(a ->> 'valor', '')::numeric) from jsonb_array_elements(case when jsonb_typeof(p_det -> 'ajustes') = 'array' then p_det -> 'ajustes' else '[]'::jsonb end) a), 0), 2) $$;
ALTER FUNCTION "private"."comissao_base"("jsonb") OWNER TO "postgres";
REVOKE ALL ON FUNCTION "private"."comissao_base"("jsonb") FROM PUBLIC;

-- 3. Lançamentos ------------------------------------------------------------------------------------------------------------------
-- Comissão devida a 100 % já lançada = débitos (original + complementos) + estornos de preço.
CREATE OR REPLACE FUNCTION "private"."comissao_devida_lancada"("p_encomenda_id" "uuid") RETURNS numeric
    LANGUAGE "sql" STABLE
    SET "search_path" TO 'public'
    AS $$ select coalesce(sum(valor) filter (where tipo = 'debito' or origem = 'preco'), 0) from comissao_lancamentos where encomenda_id = p_encomenda_id $$;
ALTER FUNCTION "private"."comissao_devida_lancada"("uuid") OWNER TO "postgres";
REVOKE ALL ON FUNCTION "private"."comissao_devida_lancada"("uuid") FROM PUBLIC;

CREATE OR REPLACE FUNCTION "private"."comissao_lancar"("p_encomenda_id" "uuid", "p_pagamento_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas; pg pagamentos; est jsonb; com numeric; regra jsonb; regra_id uuid; deb comissao_lancamentos; ja numeric; v numeric;
        devida numeric; liquida numeric; moeda text; base numeric; cheio boolean;
begin
  select * into e from encomendas where id = p_encomenda_id for update;   -- em série com os pagamentos da mesma encomenda
  if e.id is null then return; end if;
  if p_pagamento_id is not null then select * into pg from pagamentos where id = p_pagamento_id; end if;
  select * into deb from comissao_lancamentos where encomenda_id = e.id and tipo = 'debito' and estorna_id is null;
  moeda := coalesce(nullif(trim(e.moeda), ''), e.preco_detalhe ->> 'moeda', 'EUR');
  est := private.pagamento_estado(e.id);
  if pg.tipo = 'reembolso' then
    -- Estorno proporcional ao que deixou de estar pago: comissão líquida = devida × min(1, pago/total).
    -- Devolver um excesso não estorna nada; nunca estorna mais do que o líquido lançado.
    if deb.id is null or coalesce((est ->> 'total')::numeric, 0) <= 0 then return; end if;
    devida := private.comissao_devida_lancada(e.id);
    select coalesce(-sum(valor), 0) into ja from comissao_lancamentos where encomenda_id = e.id and origem = 'reembolso';
    select coalesce(sum(valor), 0) into liquida from comissao_lancamentos where encomenda_id = e.id;
    v := least(liquida, (devida - ja) - round(devida * least(1, greatest(0, (est ->> 'pago')::numeric) / (est ->> 'total')::numeric), 2));
    if v > 0 then
      insert into comissao_lancamentos (empresa_id, encomenda_id, tipo, estorna_id, pagamento_id, regra_id, base, percentagem, valor, moeda, mes_referencia, origem)
      values (deb.empresa_id, e.id, 'estorno', deb.id, pg.id, deb.regra_id, deb.base, deb.percentagem, -v, deb.moeda, private.mes_lisboa(now()), 'reembolso');
    end if;
    return;
  end if;
  cheio := coalesce((est ->> 'total')::numeric, 0) > 0 and (est ->> 'pago')::numeric >= (est ->> 'total')::numeric - 0.01;
  if not cheio then return; end if;
  -- Só a comissão congelada (COM-09), e só se a regra congelada continuar ativa (desativar trava lançamentos novos).
  com := nullif(e.preco_detalhe ->> 'comissao', '')::numeric;
  regra := case when jsonb_typeof(e.preco_detalhe -> 'comissao_regra') = 'object' then e.preco_detalhe -> 'comissao_regra' end;
  regra_id := nullif(regra ->> 'id', '')::uuid;
  if com is null or com <= 0 or regra_id is null then return; end if;
  if not exists (select 1 from regras_comissao r where r.id = regra_id and r.ativa) then return; end if;
  base := coalesce(nullif(e.preco_detalhe ->> 'comissao_base', '')::numeric, private.comissao_base(e.preco_detalhe));
  if deb.id is null then                                                   -- débito único quando chega a 100 %
    insert into comissao_lancamentos (empresa_id, encomenda_id, tipo, pagamento_id, regra_id, base, percentagem, valor, moeda, mes_referencia, origem)
    values (e.empresa_id, e.id, 'debito', pg.id, regra_id, base, case when regra ->> 'tipo_valor' = 'percentagem' then (regra ->> 'valor')::numeric end,
            round(com, 2), moeda, private.mes_lisboa(now()), 'pagamento');
    return;
  end if;
  -- Já debitada: complemento só se o preço subiu (comissão congelada acima da devida lançada) e o preço novo está pago a 100 %.
  devida := private.comissao_devida_lancada(e.id);
  if round(com - devida, 2) > 0 then
    insert into comissao_lancamentos (empresa_id, encomenda_id, tipo, estorna_id, pagamento_id, regra_id, base, percentagem, valor, moeda, mes_referencia, origem)
    values (e.empresa_id, e.id, 'debito', deb.id, pg.id, regra_id, base, case when regra ->> 'tipo_valor' = 'percentagem' then (regra ->> 'valor')::numeric end,
            round(com - devida, 2), deb.moeda, private.mes_lisboa(now()), 'preco');
  end if;
end $$;
ALTER FUNCTION "private"."comissao_lancar"("uuid", "uuid") OWNER TO "postgres";
REVOKE ALL ON FUNCTION "private"."comissao_lancar"("uuid", "uuid") FROM PUBLIC;

-- 4. Proteções: preco_total só muda pela função; preco_detalhe só pela plataforma ou pela função -----------------------------------
CREATE OR REPLACE FUNCTION "private"."proteger_preco_encomenda"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public'
    AS $$ begin
  if new.preco_total is distinct from old.preco_total and current_setting('elolog.alterar_preco', true) is distinct from 'sim' then
    raise exception 'O preço muda-se só em «Alterar preço», com motivo (alterar_preco_encomenda).' using errcode = '42501'; end if;
  return new; end $$;
ALTER FUNCTION "private"."proteger_preco_encomenda"() OWNER TO "postgres";

CREATE OR REPLACE FUNCTION "private"."proteger_preco_detalhe"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public'
    AS $$
begin
  if old.preco_detalhe is not null and new.preco_detalhe is distinct from old.preco_detalhe and not private.e_admin_plataforma()
     and current_setting('elolog.alterar_preco', true) is distinct from 'sim' then
    raise exception 'O preço acordado não muda depois de aprovado.'; end if;
  return new;
end $$;
ALTER FUNCTION "private"."proteger_preco_detalhe"() OWNER TO "postgres";

REVOKE UPDATE ("preco_total") ON TABLE "public"."encomendas" FROM "authenticated";

-- 5. Alterar o preço ---------------------------------------------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "public"."alterar_preco_encomenda"("p_encomenda" "uuid", "p_preco" numeric, "p_motivo" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas; plat boolean := private.plataforma_admin_operador(); staff boolean; papel text; motivo text := trim(coalesce(p_motivo, ''));
        antigo numeric; novo numeric; dif numeric; det jsonb; aj jsonb; base0 numeric; base1 numeric; com0 numeric; com1 numeric; regra jsonb;
        deb comissao_lancamentos; devida numeric; liquida numeric; v numeric; v_exc numeric; v_rp numeric; v_pag uuid;
begin
  if length(motivo) < 5 then raise exception 'Indique o motivo da alteração do preço (5 caracteres ou mais).'; end if;
  novo := round(p_preco, 2);
  if novo is null or novo < 0 or novo > 10000000 then raise exception 'Preço inválido.'; end if;
  select * into e from encomendas where id = p_encomenda for update;
  if not found then raise exception 'Encomenda inexistente.'; end if;
  staff := e.empresa_id = private.minha_empresa() and private.papel_em(array['admin_empresa', 'financeiro']);
  if not (plat or staff) then
    raise exception 'Só o administrador ou o financeiro da empresa, ou a ELOLog, podem alterar o preço.' using errcode = '42501'; end if;
  if e.estado = 'cancelada' then raise exception 'A encomenda está cancelada.'; end if;
  antigo := e.preco_total; dif := novo - antigo;
  if dif = 0 then raise exception 'O preço indicado é igual ao atual.'; end if;
  if dif < 0 and not plat and exists (select 1 from pagamentos where encomenda_id = e.id and estado = 'pago' and tipo <> 'reembolso') then
    raise exception 'Depois do primeiro pagamento, só a ELOLog pode baixar o preço. Peça a alteração à ELOLog, com o motivo.' using errcode = '42501'; end if;
  papel := case when staff then private.meu_papel()::text else 'plataforma' end;

  -- preco_detalhe: ajuste registado; base = inicial + ajustes; comissão com a regra congelada
  det := coalesce(e.preco_detalhe, '{}'::jsonb);
  base0 := coalesce(nullif(det ->> 'comissao_base_inicial', '')::numeric, nullif(det ->> 'comissao_base', '')::numeric, private.comissao_base(det - 'ajustes'));
  aj := jsonb_build_object('valor', dif, 'preco_antes', antigo, 'preco_depois', novo, 'motivo', motivo, 'autor_id', auth.uid(), 'papel', papel, 'em', now());
  det := det || jsonb_build_object('ajustes', (case when jsonb_typeof(det -> 'ajustes') = 'array' then det -> 'ajustes' else '[]'::jsonb end) || jsonb_build_array(aj),
                                   'comissao_base_inicial', base0);
  base1 := greatest(0, round(base0 + (select coalesce(sum((a ->> 'valor')::numeric), 0) from jsonb_array_elements(det -> 'ajustes') a), 2));
  com0 := coalesce(nullif(det ->> 'comissao', '')::numeric, 0);
  regra := case when jsonb_typeof(det -> 'comissao_regra') = 'object' then det -> 'comissao_regra' end;
  com1 := case when regra is null then 0
               when regra ->> 'tipo_valor' = 'percentagem' then round(base1 * (regra ->> 'valor')::numeric / 100, 2)
               else least(round((regra ->> 'valor')::numeric, 2), novo) end;
  det := det || jsonb_build_object('comissao', com1, 'comissao_base', base1, 'comissao_ajustada_em', now());
  if det ? 'liquido_prestador' then det := det || jsonb_build_object('liquido_prestador', (det ->> 'liquido_prestador')::numeric + dif + com0 - com1); end if;
  if det ? 'valor_liquidar' then det := det || jsonb_build_object('valor_liquidar', (det ->> 'valor_liquidar')::numeric + dif + com0 - com1); end if;
  if det ? 'preco_final' then det := det || jsonb_build_object('preco_final', novo); end if;

  perform set_config('elolog.alterar_preco', 'sim', true);
  update encomendas set preco_total = novo, preco_detalhe = det where id = e.id;
  perform set_config('elolog.alterar_preco', '', true);

  -- Livro: depois do débito, correções por lançamento novo
  select * into deb from comissao_lancamentos where encomenda_id = e.id and tipo = 'debito' and estorna_id is null;
  if deb.id is not null and com1 <> com0 then
    devida := private.comissao_devida_lancada(e.id);
    if com1 < devida then
      select coalesce(sum(valor), 0) into liquida from comissao_lancamentos where encomenda_id = e.id;
      v := least(devida - com1, liquida);
      if v > 0 then
        insert into comissao_lancamentos (empresa_id, encomenda_id, tipo, estorna_id, regra_id, base, percentagem, valor, moeda, mes_referencia, origem)
        values (deb.empresa_id, e.id, 'estorno', deb.id, deb.regra_id, base1, deb.percentagem, -v, deb.moeda, private.mes_lisboa(now()), 'preco');
      end if;
    else
      perform private.comissao_lancar(e.id, null);                       -- complemento só se o preço novo já estiver pago a 100 %
    end if;
  end if;

  -- Preço abaixo do já pago (só a plataforma o pode fazer): reembolso pendente pelo excesso ainda não coberto e aviso ao financeiro
  -- e ao administrador da empresa (como servico_confirmar_pedido, 20261209100000; Conselho 09/12).
  v_exc := coalesce((private.pagamento_estado(e.id) ->> 'excesso_pendente')::numeric, 0);
  select coalesce(sum(valor), 0) into v_rp from pagamentos where encomenda_id = e.id and tipo = 'reembolso' and estado in ('pendente', 'parcial');
  if v_exc - v_rp > 0.009 then
    insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, referencia)
    values (e.empresa_id, e.id, e.cliente_id, 'reembolso', round(v_exc - v_rp, 2), 'pendente',
      (select pg.metodo from pagamentos pg where pg.encomenda_id = e.id and pg.estado = 'pago' and pg.tipo <> 'reembolso' order by pg.pago_em desc nulls last limit 1),
      'Excesso após alteração do preço') returning id into v_pag;
    insert into notificacoes (user_id, empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    select f.id, e.empresa_id, 'pagamento_excesso', 'Preço abaixo do pago · ' || coalesce(e.codigo, ''),
      'O preço da encomenda ' || coalesce(e.codigo, '') || ' passou para ' || private.valor_pt(novo) || ' ' || coalesce(e.moeda, 'EUR') || '. Ficou '
        || private.valor_pt(v_exc) || ' ' || coalesce(e.moeda, 'EUR') || ' pago a mais, registado como reembolso pendente.', 'pagamentos', v_pag
      from funcionarios f where f.empresa_id = e.empresa_id and f.ativo and f.papel in ('financeiro', 'admin_empresa');
    if not found then
      insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
      values (e.empresa_id, 'pagamento_excesso', 'Preço abaixo do pago · ' || coalesce(e.codigo, ''),
        'Ficou ' || private.valor_pt(v_exc) || ' ' || coalesce(e.moeda, 'EUR') || ' pago a mais, registado como reembolso pendente.', 'pagamentos', v_pag);
    end if;
  end if;

  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, antes, depois, motivo)
  values (e.empresa_id, auth.uid(), papel, 'alterar_preco', 'encomendas', e.id::text,
          jsonb_build_object('preco', antigo, 'comissao', com0, 'comissao_base', coalesce(nullif(e.preco_detalhe ->> 'comissao_base', '')::numeric, base0)),
          jsonb_build_object('preco', novo, 'comissao', com1, 'comissao_base', base1), motivo);
  if e.cliente_id is not null then
    insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (e.cliente_id, 'preco_alterado', 'O preço da encomenda ' || coalesce(e.codigo, '') || ' mudou',
            private.valor_pt(antigo) || ' → ' || private.valor_pt(novo) || ' ' || coalesce(e.moeda, 'EUR') || '. Motivo: ' || left(motivo, 300), 'encomendas', e.id);
  end if;
  if not staff then
    insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (e.empresa_id, 'preco_alterado', 'A ELOLog alterou o preço da encomenda ' || coalesce(e.codigo, ''),
            private.valor_pt(antigo) || ' → ' || private.valor_pt(novo) || ' ' || coalesce(e.moeda, 'EUR') || '. Motivo: ' || left(motivo, 300), 'encomendas', e.id);
  end if;
  return jsonb_build_object('encomenda', e.id, 'preco_antes', antigo, 'preco', novo, 'comissao', com1, 'comissao_base', base1,
                            'liquido_prestador', det -> 'liquido_prestador', 'moeda', e.moeda, 'reembolso_pendente', v_pag);
end $$;
ALTER FUNCTION "public"."alterar_preco_encomenda"("uuid", numeric, "text") OWNER TO "postgres";
REVOKE ALL ON FUNCTION "public"."alterar_preco_encomenda"("uuid", numeric, "text") FROM PUBLIC;
GRANT EXECUTE ON FUNCTION "public"."alterar_preco_encomenda"("uuid", numeric, "text") TO "authenticated";
GRANT EXECUTE ON FUNCTION "public"."alterar_preco_encomenda"("uuid", numeric, "text") TO "service_role";

-- 6. Moeda nas encomendas criadas pelo prestador ---------------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "public"."criar_encomenda_prestador"("p" "jsonb") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_emp uuid := private.minha_empresa(); v_papel text := private.meu_papel()::text; v_id text := trim(coalesce(p ->> 'id_local', '')); e encomendas; v_existe uuid;
        rem jsonb; dest jsonb; vols jsonb := '[]'::jsonb; v jsonb; preco numeric := nullif(p ->> 'preco_total', '')::numeric; km numeric := nullif(p ->> 'km_recolha', '')::numeric;
        t text := ''; c regras_comissao; com numeric := 0; v_det jsonb; v_moeda text;
begin
  if v_emp is null or v_papel not in ('admin_empresa', 'operador', 'operador_terreno') then raise exception 'Só funcionários da empresa (administração, operação ou terreno) criam encomendas.' using errcode = '42501'; end if;
  if length(v_id) < 4 then raise exception 'Encomenda sem código local.'; end if;
  select encomenda_id into v_existe from encomendas_origem_local where id_local = v_id and empresa_id = v_emp;
  if v_existe is not null then select * into e from encomendas where id = v_existe; return jsonb_build_object('id', e.id, 'codigo', e.codigo, 'repetido', true); end if;
  if coalesce(trim(p ->> 'origem'), '') = '' or coalesce(trim(p ->> 'destino'), '') = '' then raise exception 'Indique a origem e o destino.'; end if;
  if coalesce(trim(p ->> 'cliente_nome'), '') = '' then raise exception 'Indique o cliente ou remetente.'; end if;
  if preco is not null and (preco < 0 or preco > 10000000) then raise exception 'Valor da encomenda inválido.'; end if;
  if km is not null and (km < 0 or km > 5000) then raise exception 'Distância de recolha inválida.'; end if;
  if jsonb_typeof(coalesce(p -> 'volumes', '[]')) <> 'array' or jsonb_array_length(coalesce(p -> 'volumes', '[]')) > 200 then raise exception 'Lista de volumes inválida.'; end if;
  for v in select * from jsonb_array_elements(coalesce(p -> 'volumes', '[]')) loop
    vols := vols || jsonb_strip_nulls(jsonb_build_object('descricao', left(v ->> 'descricao', 200), 'quantidade', nullif(v ->> 'quantidade', '')::numeric, 'peso', nullif(v ->> 'peso', '')::numeric,
      'comprimento', nullif(v ->> 'comprimento', '')::numeric, 'largura', nullif(v ->> 'largura', '')::numeric, 'altura', nullif(v ->> 'altura', '')::numeric, 'valor', nullif(v ->> 'valor', '')::numeric));
  end loop;
  rem := jsonb_strip_nulls(jsonb_build_object('nome', left(nullif(trim(p -> 'remetente' ->> 'nome'), ''), 120), 'telefone', left(nullif(trim(p -> 'remetente' ->> 'telefone'), ''), 40),
    'email', left(nullif(trim(p -> 'remetente' ->> 'email'), ''), 160), 'morada', left(nullif(trim(p -> 'remetente' ->> 'morada'), ''), 300)));
  dest := jsonb_strip_nulls(jsonb_build_object('nome', left(nullif(trim(p -> 'destinatario' ->> 'nome'), ''), 120), 'telefone', left(nullif(trim(p -> 'destinatario' ->> 'telefone'), ''), 40),
    'email', left(nullif(trim(p -> 'destinatario' ->> 'email'), ''), 160), 'nif', left(nullif(trim(p -> 'destinatario' ->> 'nif'), ''), 20), 'morada', left(nullif(trim(p -> 'destinatario' ->> 'morada'), ''), 300)));
  -- Moeda (CT-COM-2): a do pedido; senão STN para empresas de São Tomé e Príncipe; senão EUR.
  v_moeda := upper(nullif(trim(p ->> 'moeda'), ''));
  if v_moeda is not null and v_moeda !~ '^[A-Z]{3}$' then raise exception 'Moeda inválida.'; end if;
  v_moeda := coalesce(v_moeda, (select case when pais ilike 's%o tom%' then 'STN' end from empresas where id = v_emp), 'EUR');
  -- Comissão (Siber 09/12 10:40): regra ativa na criação, sem método; base = preço indicado; incluída no preço.
  if coalesce(preco, 0) > 0 then
    c := private.comissao_escolhida(v_emp, null, left(trim(p ->> 'origem'), 200), left(trim(p ->> 'destino'), 200));
    com := private.comissao_valor(c, round(preco, 2));
  end if;
  v_det := jsonb_strip_nulls(jsonb_build_object('origem', 'prestador', 'recolha_km', km, 'recolha_valor', nullif(p ->> 'recolha_valor', '')::numeric, 'recolha_tarifa', left(p ->> 'recolha_tarifa', 120),
            'carga_valor', nullif(p ->> 'carga_valor', '')::numeric, 'moeda', v_moeda, 'comissao_base', round(preco, 2), 'liquido_prestador', round(preco, 2) - com))
    || jsonb_build_object('comissao', com, 'comissao_calculada_em', now(), 'apresentacao', 'incluida',
         'comissao_regra', case when c.id is null then null else jsonb_build_object('id', c.id, 'nome', c.nome, 'tipo_valor', c.tipo_valor, 'valor', c.valor, 'promocional', c.promocional) end);
  insert into encomendas (empresa_id, cliente_nome, cliente_nif, cliente_telefone, origem, destino, tipo_carga, descricao, quantidade, peso_kg, volume_m3, volumes, estado, criada_no_terreno,
                          preco_total, data_prevista, criado_por, morada_recolha, remetente, destinatario, valor_declarado, observacoes, preco_detalhe, moeda)
  values (v_emp, left(trim(p ->> 'cliente_nome'), 160), left(nullif(trim(p ->> 'cliente_nif'), ''), 20), left(nullif(trim(p -> 'remetente' ->> 'telefone'), ''), 40),
          left(trim(p ->> 'origem'), 200), left(trim(p ->> 'destino'), 200), left(nullif(trim(p ->> 'tipo_carga'), ''), 120), left(nullif(trim(p ->> 'descricao'), ''), 1000),
          nullif(p ->> 'quantidade', '')::numeric::int, nullif(p ->> 'peso_kg', '')::numeric, nullif(p ->> 'volume_m3', '')::numeric, vols, 'aprovacao', v_papel = 'operador_terreno',
          preco, nullif(p ->> 'data_prevista', '')::date, auth.uid(), case when coalesce((p ->> 'recolha')::boolean, false) then left(nullif(trim(p ->> 'morada_recolha'), ''), 300) end,
          rem, dest, nullif(p ->> 'valor_declarado', '')::numeric, left(nullif(trim(p ->> 'observacoes'), ''), 1000),
          v_det, v_moeda)
  returning * into e;
  insert into encomendas_origem_local (id_local, encomenda_id, empresa_id) values (v_id, e.id, v_emp);
  select coalesce(nome, '') into t from funcionarios where id = auth.uid();
  insert into encomenda_historico (encomenda_id, empresa_id, de, para, nota, user_id, codigo, responsavel, prestador)
  values (e.id, v_emp, null, 'aprovacao', 'Encomenda criada pelo prestador', auth.uid(), e.codigo, t, (select coalesce(nome_comercial, nome) from empresas where id = v_emp));
  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
  values (v_emp, 'encomenda_nova', 'Nova encomenda para aprovar: ' || e.codigo, t || ' criou a encomenda ' || e.origem || ' → ' || e.destino || '.', 'encomendas', e.id);
  return jsonb_build_object('id', e.id, 'codigo', e.codigo, 'repetido', false);
end $$;


ALTER FUNCTION "public"."criar_encomenda_prestador"("p" "jsonb") OWNER TO "postgres";

REVOKE ALL ON FUNCTION "public"."criar_encomenda_prestador"("p" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."criar_encomenda_prestador"("p" "jsonb") TO "authenticated";
GRANT ALL ON FUNCTION "public"."criar_encomenda_prestador"("p" "jsonb") TO "service_role";
