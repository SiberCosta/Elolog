-- Alterar a comissão de uma encomenda aceite (contrato CT-COM-3 do Arquiteto; pedido do Siber 09/12/2026 15:15:
-- «Criar o botão para alterar a comissão aprovada»). Ficha com ajustes e moeda; origem no extrato (pedidos do Frontend).
--  1. public.alterar_comissao_encomenda(encomenda, comissão, motivo): só administradores da ELOLog (papel 'admin'; operador → 42501,
--     Siber 09/12 15:27); motivo ≥ 5 caracteres;
--     0 ≤ comissão ≤ base; o preço ao cliente não muda, o líquido do prestador acerta a diferença; preco_detalhe.comissao_ajustes[] e
--     comissao_manual = true; auditoria (alterar_comissao) e aviso à empresa (comissao_alterada).
--     Livro (origem 'comissao'): desce com débito → estorno imediato; sobe com 100 % pago → débito complementar imediato;
--     sobe antes de 100 % → só muda o valor congelado (o débito normal sai a 100 %).
--     Encomenda sem comissão congelada: recusada («Encomenda sem comissão») até o Siber decidir.
--  2. alterar_preco_encomenda: com comissão manual, o montante mantém-se num ajuste de preço; se a base nova ficar abaixo,
--     fica limitado à base, com linha «limitado pela base» em comissao_ajustes e aviso à plataforma.
--  3. comissao_lancar: o complemento de uma comissão manual tem origem 'comissao'. comissao_devida_lancada conta também a origem 'comissao'.
--  4. encomenda_ficha: + pode_alterar_comissao (mesmas condições do ponto 1; pedido do Frontend);
--     financeiro: + moeda, ajustes, comissao_ajustes, comissao_manual, comissao_base (só com comissão congelada). minhas_comissoes_lancamentos: + origem.

ALTER TABLE "public"."comissao_lancamentos" DROP CONSTRAINT IF EXISTS "comissao_lancamento_sinal";
ALTER TABLE "public"."comissao_lancamentos" ADD CONSTRAINT "comissao_lancamento_sinal" CHECK (
     ("tipo" = 'debito'  AND "valor" > 0 AND "estorna_id" IS NULL     AND "origem" = 'pagamento')
  OR ("tipo" = 'debito'  AND "valor" > 0 AND "estorna_id" IS NOT NULL AND "origem" IN ('preco', 'comissao'))
  OR ("tipo" = 'estorno' AND "valor" < 0 AND "estorna_id" IS NOT NULL AND "origem" IN ('reembolso', 'preco', 'comissao')));

CREATE OR REPLACE FUNCTION "private"."comissao_devida_lancada"("p_encomenda_id" "uuid") RETURNS numeric
    LANGUAGE "sql" STABLE
    SET "search_path" TO 'public'
    AS $$ select coalesce(sum(valor) filter (where tipo = 'debito' or origem in ('preco', 'comissao')), 0) from comissao_lancamentos where encomenda_id = p_encomenda_id $$;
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
            round(com - devida, 2), deb.moeda, private.mes_lisboa(now()),
            case when coalesce((e.preco_detalhe ->> 'comissao_manual')::boolean, false) then 'comissao' else 'preco' end);
  end if;
end $$;
ALTER FUNCTION "private"."comissao_lancar"("uuid", "uuid") OWNER TO "postgres";
REVOKE ALL ON FUNCTION "private"."comissao_lancar"("uuid", "uuid") FROM PUBLIC;

CREATE OR REPLACE FUNCTION "public"."alterar_preco_encomenda"("p_encomenda" "uuid", "p_preco" numeric, "p_motivo" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas; plat boolean := private.plataforma_admin_operador(); staff boolean; papel text; motivo text := trim(coalesce(p_motivo, ''));
        antigo numeric; novo numeric; dif numeric; det jsonb; aj jsonb; base0 numeric; base1 numeric; com0 numeric; com1 numeric; regra jsonb;
        deb comissao_lancamentos; devida numeric; liquida numeric; v numeric; v_exc numeric; v_rp numeric; v_pag uuid; limitada boolean;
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
               when coalesce((det ->> 'comissao_manual')::boolean, false) then least(com0, base1)      -- comissão manual (CT-COM-3): o montante mantém-se
               when regra ->> 'tipo_valor' = 'percentagem' then round(base1 * (regra ->> 'valor')::numeric / 100, 2)
               else least(round((regra ->> 'valor')::numeric, 2), novo) end;
  limitada := coalesce((det ->> 'comissao_manual')::boolean, false) and com1 < com0;
  if limitada then
    det := det || jsonb_build_object('comissao_ajustes', (case when jsonb_typeof(det -> 'comissao_ajustes') = 'array' then det -> 'comissao_ajustes' else '[]'::jsonb end)
      || jsonb_build_array(jsonb_build_object('antes', com0, 'depois', com1, 'motivo', 'limitado pela base', 'autor_id', auth.uid(), 'papel', papel, 'em', now())));
  end if;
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
  if limitada then
    insert into notificacoes (para_plataforma, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (true, 'comissao_alterada', 'Comissão manual limitada pela base · ' || coalesce(e.codigo, ''),
            'O preço da encomenda ' || coalesce(e.codigo, '') || ' desceu e a comissão manual passou de ' || private.valor_pt(com0) || ' para ' || private.valor_pt(com1)
            || ' ' || coalesce(e.moeda, 'EUR') || ' (limitada pela base).', 'encomendas', e.id);
  end if;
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

CREATE OR REPLACE FUNCTION "public"."alterar_comissao_encomenda"("p_encomenda" "uuid", "p_comissao" numeric, "p_motivo" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas; motivo text := trim(coalesce(p_motivo, '')); det jsonb; base numeric; com0 numeric; com1 numeric; dif numeric;
        deb comissao_lancamentos; devida numeric; liquida numeric; v numeric; est jsonb; cheio boolean; regra jsonb;
begin
  if not (private.e_admin_plataforma()
          and exists (select 1 from administradores_plataforma a where a.user_id = auth.uid() and a.ativo and a.papel = 'admin')) then
    raise exception 'Só um administrador da ELOLog altera a comissão.' using errcode = '42501'; end if;
  if length(motivo) < 5 then raise exception 'Indique o motivo da alteração da comissão (5 caracteres ou mais).'; end if;
  select * into e from encomendas where id = p_encomenda for update;
  if not found then raise exception 'Encomenda inexistente.'; end if;
  if e.estado = 'cancelada' then raise exception 'A encomenda está cancelada.'; end if;
  det := coalesce(e.preco_detalhe, '{}'::jsonb);
  regra := case when jsonb_typeof(det -> 'comissao_regra') = 'object' then det -> 'comissao_regra' end;
  com0 := coalesce(nullif(det ->> 'comissao', '')::numeric, 0);
  -- Sem comissão congelada: recusada até o Siber decidir (CT-COM-3, ponto 3).
  if regra is null or com0 <= 0 and not coalesce((det ->> 'comissao_manual')::boolean, false) then
    raise exception 'Encomenda sem comissão: só se altera uma comissão que já existe.'; end if;
  base := coalesce(nullif(det ->> 'comissao_base', '')::numeric, private.comissao_base(det));
  com1 := round(p_comissao, 2);
  if com1 is null or com1 < 0 or com1 > base then
    raise exception 'A comissão tem de estar entre 0 e a base (% %).', private.valor_pt(base), coalesce(e.moeda, 'EUR'); end if;
  dif := com1 - com0;
  if dif = 0 then raise exception 'A comissão indicada é igual à atual.'; end if;
  det := det || jsonb_build_object('comissao', com1, 'comissao_manual', true, 'comissao_ajustada_em', now(),
    'comissao_ajustes', (case when jsonb_typeof(det -> 'comissao_ajustes') = 'array' then det -> 'comissao_ajustes' else '[]'::jsonb end)
      || jsonb_build_array(jsonb_build_object('antes', com0, 'depois', com1, 'motivo', motivo, 'autor_id', auth.uid(), 'papel', 'plataforma', 'em', now())));
  if det ? 'liquido_prestador' then det := det || jsonb_build_object('liquido_prestador', (det ->> 'liquido_prestador')::numeric - dif); end if;
  if det ? 'valor_liquidar' then det := det || jsonb_build_object('valor_liquidar', (det ->> 'valor_liquidar')::numeric - dif); end if;
  perform set_config('elolog.alterar_preco', 'sim', true);
  update encomendas set preco_detalhe = det where id = e.id;
  perform set_config('elolog.alterar_preco', '', true);

  -- Livro (CT-COM-3): desce com débito → estorno imediato; sobe com 100 % pago → complemento imediato; antes de 100 % só muda o congelado.
  select * into deb from comissao_lancamentos where encomenda_id = e.id and tipo = 'debito' and estorna_id is null;
  if deb.id is not null then
    devida := private.comissao_devida_lancada(e.id);
    if com1 < devida then
      select coalesce(sum(valor), 0) into liquida from comissao_lancamentos where encomenda_id = e.id;
      v := least(devida - com1, liquida);
      if v > 0 then
        insert into comissao_lancamentos (empresa_id, encomenda_id, tipo, estorna_id, regra_id, base, percentagem, valor, moeda, mes_referencia, origem)
        values (deb.empresa_id, e.id, 'estorno', deb.id, deb.regra_id, base, null, -v, deb.moeda, private.mes_lisboa(now()), 'comissao');
      end if;
    elsif com1 > devida then
      est := private.pagamento_estado(e.id);
      cheio := coalesce((est ->> 'total')::numeric, 0) > 0 and (est ->> 'pago')::numeric >= (est ->> 'total')::numeric - 0.01;
      if cheio then
        insert into comissao_lancamentos (empresa_id, encomenda_id, tipo, estorna_id, regra_id, base, percentagem, valor, moeda, mes_referencia, origem)
        values (deb.empresa_id, e.id, 'debito', deb.id, deb.regra_id, base, null, round(com1 - devida, 2), deb.moeda, private.mes_lisboa(now()), 'comissao');
      end if;
    end if;
  end if;

  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, antes, depois, motivo)
  values (e.empresa_id, auth.uid(), 'plataforma', 'alterar_comissao', 'encomendas', e.id::text,
          jsonb_build_object('comissao', com0, 'liquido_prestador', e.preco_detalhe -> 'liquido_prestador'),
          jsonb_build_object('comissao', com1, 'liquido_prestador', det -> 'liquido_prestador'), motivo);
  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
  values (e.empresa_id, 'comissao_alterada', 'A ELOLog alterou a comissão da encomenda ' || coalesce(e.codigo, ''),
          private.valor_pt(com0) || ' → ' || private.valor_pt(com1) || ' ' || coalesce(e.moeda, 'EUR') || '. Motivo: ' || left(motivo, 300), 'encomendas', e.id);
  return jsonb_build_object('encomenda', e.id, 'comissao_antes', com0, 'comissao', com1, 'base', base, 'liquido_prestador', det -> 'liquido_prestador',
                            'moeda', e.moeda);
end $$;
ALTER FUNCTION "public"."alterar_comissao_encomenda"("uuid", numeric, "text") OWNER TO "postgres";
REVOKE ALL ON FUNCTION "public"."alterar_comissao_encomenda"("uuid", numeric, "text") FROM PUBLIC;
GRANT EXECUTE ON FUNCTION "public"."alterar_comissao_encomenda"("uuid", numeric, "text") TO "authenticated";
GRANT EXECUTE ON FUNCTION "public"."alterar_comissao_encomenda"("uuid", numeric, "text") TO "service_role";

CREATE OR REPLACE FUNCTION "public"."encomenda_ficha"("p_codigo" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas; adm boolean := private.e_admin_plataforma(); papel papel_funcionario := private.meu_papel(); r jsonb;
  pago numeric; comissao numeric; ve_estado boolean; regra jsonb; manual boolean; base numeric; pode_com boolean; ordem text[] := array['aprovacao','agendamento','recolha','armazenamento','expedicao','em_transito','destino','disponivel','entregue'];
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
  manual := coalesce((e.preco_detalhe ->> 'comissao_manual')::boolean, false);
  base := case when regra is not null or manual then coalesce(nullif(e.preco_detalhe ->> 'comissao_base', '')::numeric, private.comissao_base(coalesce(e.preco_detalhe, '{}'::jsonb))) end;
  -- Mesmas condições de alterar_comissao_encomenda: administrador da ELOLog, encomenda ativa, comissão congelada que exista.
  pode_com := adm and e.estado <> 'cancelada'
    and exists (select 1 from administradores_plataforma a where a.user_id = auth.uid() and a.ativo and a.papel = 'admin')
    and not (regra is null or coalesce(comissao, 0) <= 0 and not manual);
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
    'financeiro', case when ve_estado then private.pagamento_estado(e.id) else '{}'::jsonb end || jsonb_build_object('preco', e.preco_total, 'pago', pago, 'em_divida', greatest(e.preco_total - pago, 0), 'comissao', comissao, 'comissao_base', base, 'moeda', e.moeda, 'comissao_manual', manual,
                     'ajustes', coalesce(e.preco_detalhe -> 'ajustes', '[]'::jsonb), 'comissao_ajustes', coalesce(e.preco_detalhe -> 'comissao_ajustes', '[]'::jsonb),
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
    'pode_alterar_comissao', pode_com,
    'papel', coalesce(papel::text, case when adm then 'administracao' end));
  return r;
end $$;
ALTER FUNCTION "public"."encomenda_ficha"("text") OWNER TO "postgres";

CREATE OR REPLACE FUNCTION "public"."minhas_comissoes_lancamentos"("p_mes" "date", "p_empresa_id" "uuid" DEFAULT NULL::"uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare mes date := date_trunc('month', coalesce(p_mes, current_date))::date; emp uuid; minha uuid := private.minha_empresa();
begin
  if p_empresa_id is null then
    if minha is null or not private.papel_em(array['admin_empresa', 'financeiro']) then
      raise exception 'Sem permissão para ver comissões.' using errcode = '42501'; end if;
    emp := minha;
  elsif minha is not null then
    if p_empresa_id is distinct from minha or not private.papel_em(array['admin_empresa', 'financeiro']) then
      raise exception 'Sem permissão para ver comissões de outra empresa.' using errcode = '42501'; end if;
    emp := minha;
  else
    if not private.plataforma_admin_operador() then raise exception 'Sem permissão para ver comissões.' using errcode = '42501'; end if;
    emp := p_empresa_id;
  end if;
  return jsonb_build_object('mes', mes, 'empresa_id', emp,
    'totais', (select coalesce(jsonb_agg(jsonb_build_object('moeda', t.moeda, 'total', t.total) order by t.moeda), '[]'::jsonb)
                 from (select l.moeda, sum(l.valor) total from comissao_lancamentos l where l.empresa_id = emp and l.mes_referencia = mes group by l.moeda) t),
    'linhas', (select coalesce(jsonb_agg(jsonb_build_object(
                 'lancamento_id', l.id, 'encomenda_id', l.encomenda_id, 'encomenda_codigo', e.codigo, 'tipo', l.tipo, 'origem', l.origem, 'estorna_id', l.estorna_id,
                 'aceite_em', coalesce(pr.respondida_em, e.created_at),
                 'pago_total_em', case when l.tipo = 'debito' then l.created_at else coalesce(pg.pago_em, pg.updated_at, l.created_at) end,
                 'lancado_em', l.created_at, 'base', l.base, 'percentagem', l.percentagem, 'valor', l.valor, 'moeda', l.moeda,
                 'fatura_id', l.fatura_id, 'fatura_numero', f.numero_fiscal, 'fatura_estado', f.estado) order by l.created_at, l.id), '[]'::jsonb)
                 from comissao_lancamentos l join encomendas e on e.id = l.encomenda_id
                 left join propostas pr on pr.id = e.proposta_id left join pagamentos pg on pg.id = l.pagamento_id
                 left join faturas_plataforma f on f.id = l.fatura_id
                where l.empresa_id = emp and l.mes_referencia = mes));
end $$;
ALTER FUNCTION "public"."minhas_comissoes_lancamentos"("date", "uuid") OWNER TO "postgres";
