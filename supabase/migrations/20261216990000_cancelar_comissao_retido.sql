-- Decisão do Siber (16/12, 22:46; nota C4 do Conselho ao PR 112): num cancelamento, a ELOLog cobra 3 % do valor que o prestador retém.
--  1. comissao_lancamentos: nova origem 'cancelamento' (débito único, complemento ou estorno ligados ao débito da encomenda).
--  2. private.comissao_cancelamento: acerta o líquido da comissão da encomenda para round(retido × 3 %, 2).
--     · Só encomendas aceites com comissão congelada (COM-09) ou que já têm débito; aceites sem regra não pagam nada.
--     · Sem débito (ainda não paga a 100 %): débito de 3 % do retido (nada se o retido for 0).
--     · Com débito (paga a 100 %): estorno (ou complemento) da diferença entre o líquido lançado e os 3 % do retido.
--     · Substitui também uma comissão alterada à mão («Alterar comissão»): no cancelamento vale a regra dos 3 %.
--     · A percentagem é uma constante desta função (c_pct). Mudá-la exige nova migração.
--  3. comissao_lancar: numa encomenda cancelada não lança nem estorna (o reembolso do cancelamento, concluído depois, não
--     volta a estornar; um pagamento tardio não gera débito — já fica como reembolso pendente desde 20261216970000).
--  4. cancelar_encomenda = corpo da 20261216980000 + chamada ao ponto 2 + 'comissao' na resposta e na auditoria.

ALTER TABLE "public"."comissao_lancamentos" DROP CONSTRAINT IF EXISTS "comissao_lancamento_sinal";
ALTER TABLE "public"."comissao_lancamentos" ADD CONSTRAINT "comissao_lancamento_sinal" CHECK (
     ("tipo" = 'debito'  AND "valor" > 0 AND "estorna_id" IS NULL     AND "origem" IN ('pagamento', 'cancelamento'))
  OR ("tipo" = 'debito'  AND "valor" > 0 AND "estorna_id" IS NOT NULL AND "origem" IN ('preco', 'comissao', 'cancelamento'))
  OR ("tipo" = 'estorno' AND "valor" < 0 AND "estorna_id" IS NOT NULL AND "origem" IN ('reembolso', 'preco', 'comissao', 'cancelamento')));

create or replace function private.comissao_cancelamento(p_encomenda uuid, p_retido numeric) returns numeric
  language plpgsql security definer set search_path to 'public' as $$
declare e encomendas; deb comissao_lancamentos; regra jsonb; regra_id uuid; com numeric; alvo numeric; liquida numeric; d numeric;
        c_pct constant numeric := 3;                                      -- decisão do Siber 16/12 22:46
begin
  select * into e from encomendas where id = p_encomenda for update;
  if e.id is null then return 0; end if;
  select * into deb from comissao_lancamentos where encomenda_id = e.id and tipo = 'debito' and estorna_id is null;
  com := nullif(e.preco_detalhe ->> 'comissao', '')::numeric;
  regra := case when jsonb_typeof(e.preco_detalhe -> 'comissao_regra') = 'object' then e.preco_detalhe -> 'comissao_regra' end;
  regra_id := nullif(regra ->> 'id', '')::uuid;
  if deb.id is null and (com is null or com <= 0 or regra_id is null) then return 0; end if;   -- aceite sem comissão (COM-09)
  alvo := round(greatest(coalesce(p_retido, 0), 0) * c_pct / 100, 2);
  if deb.id is null then
    if alvo > 0 then
      insert into comissao_lancamentos (empresa_id, encomenda_id, tipo, regra_id, base, percentagem, valor, moeda, mes_referencia, origem)
      values (e.empresa_id, e.id, 'debito', regra_id, round(p_retido, 2), c_pct, alvo,
              coalesce(nullif(trim(e.moeda), ''), e.preco_detalhe ->> 'moeda', 'EUR'), private.mes_lisboa(now()), 'cancelamento');
    end if;
    return alvo;
  end if;
  select coalesce(sum(valor), 0) into liquida from comissao_lancamentos where encomenda_id = e.id;
  d := round(alvo - liquida, 2);
  if d <> 0 then
    insert into comissao_lancamentos (empresa_id, encomenda_id, tipo, estorna_id, regra_id, base, percentagem, valor, moeda, mes_referencia, origem)
    values (deb.empresa_id, e.id, case when d > 0 then 'debito' else 'estorno' end, deb.id, deb.regra_id, round(p_retido, 2), c_pct, d,
            deb.moeda, private.mes_lisboa(now()), 'cancelamento');
  end if;
  return alvo;
end $$;
alter function private.comissao_cancelamento(uuid, numeric) owner to postgres;
revoke all on function private.comissao_cancelamento(uuid, numeric) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION "private"."comissao_lancar"("p_encomenda_id" "uuid", "p_pagamento_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas; pg pagamentos; est jsonb; com numeric; regra jsonb; regra_id uuid; deb comissao_lancamentos; ja numeric; v numeric;
        devida numeric; liquida numeric; moeda text; base numeric; cheio boolean;
begin
  select * into e from encomendas where id = p_encomenda_id for update;   -- em série com os pagamentos da mesma encomenda
  if e.id is null then return; end if;
  -- Decisão do Siber 16/12 22:46 (C4): numa encomenda cancelada a comissão fica acertada por cancelar_encomenda
  -- (3 % do valor retido); reembolsos e pagamentos tardios depois do cancelamento já não mexem no livro.
  if e.estado = 'cancelada' then return; end if;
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
  -- Só a comissão congelada (COM-09). Decisão do Siber 16/12 (AUD-035): cobra pela regra congelada mesmo que a regra
  -- tenha sido desligada depois da aceitação; desligar só afeta encomendas aceites a seguir.
  com := nullif(e.preco_detalhe ->> 'comissao', '')::numeric;
  regra := case when jsonb_typeof(e.preco_detalhe -> 'comissao_regra') = 'object' then e.preco_detalhe -> 'comissao_regra' end;
  regra_id := nullif(regra ->> 'id', '')::uuid;
  if com is null or com <= 0 or regra_id is null then return; end if;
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

create or replace function public.cancelar_encomenda(p_encomenda uuid, p_motivo text, p_retido numeric default 0, p_documentos uuid[] default null)
  returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare e encomendas; v_pago numeric; v_pend numeric; v_devolver numeric; v_retido numeric := round(coalesce(p_retido, 0), 2);
        v_reemb uuid; v_metodo text; v_txt text; v_com numeric;
begin
  select * into e from encomendas where id = p_encomenda for update;
  if e.id is null then raise exception 'Encomenda inexistente.'; end if;
  if private.minha_empresa() is distinct from e.empresa_id then raise exception 'Sem permissão para esta encomenda (inicie a sessão da empresa).' using errcode = '42501'; end if;
  if e.estado = 'cancelada' then raise exception 'A encomenda já está cancelada.' using errcode = '22023'; end if;
  if length(trim(coalesce(p_motivo, ''))) < 5 then raise exception 'Indique o motivo do cancelamento (o cliente vê esta observação).' using errcode = '22023'; end if;
  if private.numerario_pendente(e.id) > 0 then
    raise exception 'Há % € em numerário de terreno por confirmar. Confirme-o ou anule-o antes de cancelar.', private.valor_pt(private.numerario_pendente(e.id)) using errcode = '22023'; end if;
  select coalesce(sum(case when tipo = 'reembolso' then -valor else valor end), 0) into v_pago from pagamentos where encomenda_id = e.id and estado = 'pago';
  select coalesce(sum(valor), 0) into v_pend from pagamentos where encomenda_id = e.id and tipo = 'reembolso' and estado in ('pendente', 'parcial');
  v_pago := greatest(round(v_pago - v_pend, 2), 0);                       -- o que ainda está com o prestador e não tem devolução marcada
  if v_retido < 0 then raise exception 'O valor retido não pode ser negativo.' using errcode = '22023'; end if;
  if v_retido > 0 and not private.papel_em(array['admin_empresa', 'financeiro']) then
    raise exception 'Só o administrador da empresa ou o financeiro podem reter parte do valor pago. Cancele com devolução total ou peça-lhes.' using errcode = '42501'; end if;
  if v_retido > v_pago + 0.005 then
    raise exception 'O valor retido (% €) não pode passar o que o cliente pagou (% €).', private.valor_pt(v_retido), private.valor_pt(v_pago) using errcode = '22023'; end if;
  v_devolver := round(v_pago - v_retido, 2);

  v_txt := trim(p_motivo) || case when v_pago > 0 then ' · Pago: ' || private.valor_pt(v_pago) || ' €; retido: ' || private.valor_pt(v_retido)
             || ' €; a devolver: ' || private.valor_pt(v_devolver) || ' €.' else '' end;
  perform set_config('elolog.cancelar', 'sim', true);
  perform public.avancar_encomenda(e.id, 'cancelada', v_txt, p_documentos, null);
  perform set_config('elolog.cancelar', '', true);
  v_com := private.comissao_cancelamento(e.id, v_retido);               -- C4: 3 % do valor retido (só com comissão congelada)

  if v_devolver > 0.009 then
    select pg.metodo into v_metodo from pagamentos pg where pg.encomenda_id = e.id and pg.estado = 'pago' and pg.tipo <> 'reembolso' order by pg.pago_em desc nulls last limit 1;
    insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, moeda, estado, metodo, referencia)
      values (e.empresa_id, e.id, e.cliente_id, 'reembolso', v_devolver, coalesce(e.moeda, 'EUR'), 'pendente', v_metodo, 'Cancelamento de ' || e.codigo)
      returning id into v_reemb;
  end if;
  update trabalhos_terreno set estado = 'cancelada', notas = coalesce(notas || ' · ', '') || 'Encomenda cancelada', updated_at = now()
   where encomenda_id = e.id and estado in ('planeada', 'em_curso');
  update pedidos_pagamento set estado = 'expirado', updated_at = now() where encomenda_id = e.id and estado = 'pendente';

  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, antes, depois, motivo)
    values (e.empresa_id, auth.uid(), private.meu_papel()::text, 'cancelar_encomenda', 'encomendas', e.id::text,
            jsonb_build_object('estado', e.estado, 'pago', v_pago),
            jsonb_build_object('estado', 'cancelada', 'retido', v_retido, 'a_devolver', v_devolver, 'reembolso_id', v_reemb, 'comissao', v_com), trim(p_motivo));
  if v_pago > 0 then
    insert into notificacoes (user_id, empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    select f.id, e.empresa_id, 'encomenda_cancelada', 'Encomenda cancelada · ' || e.codigo,
           'O cliente pagou ' || private.valor_pt(v_pago) || ' €. Retido: ' || private.valor_pt(v_retido) || ' €.'
             || case when v_devolver > 0.009 then ' Ficou ' || private.valor_pt(v_devolver) || ' € como reembolso pendente: conclua-o em Pagamentos.' else '' end,
           'encomendas', e.id
      from funcionarios f where f.empresa_id = e.empresa_id and f.ativo and f.papel in ('financeiro', 'admin_empresa');
  end if;
  if e.cliente_id is not null and v_pago > 0 then
    insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
      values (e.cliente_id, 'encomenda_cancelada', 'A encomenda ' || e.codigo || ' foi cancelada',
              case when v_devolver > 0.009 then 'Vai ser devolvido ' || private.valor_pt(v_devolver) || ' €' || case when v_retido > 0 then ' (o prestador reteve ' || private.valor_pt(v_retido) || ' €)' else '' end || '.'
                   else 'O prestador reteve o valor pago (' || private.valor_pt(v_retido) || ' €).' end || ' Motivo: ' || left(trim(p_motivo), 200),
              'encomendas', e.id);
  end if;
  return jsonb_build_object('codigo', e.codigo, 'pago', v_pago, 'retido', v_retido, 'a_devolver', v_devolver, 'reembolso_id', v_reemb, 'comissao', v_com);
end $$;
alter function public.cancelar_encomenda(uuid, text, numeric, uuid[]) owner to postgres;
revoke all on function public.cancelar_encomenda(uuid, text, numeric, uuid[]) from public, anon;
grant execute on function public.cancelar_encomenda(uuid, text, numeric, uuid[]) to authenticated;
