-- Auditoria 16/12: AUD-034 e AUD-036.
--  1. encomenda_rececao_armazem: quando a empresa tem armazéns ativos, a receção diz em que armazém fica a carga, e o armazém
--     tem de ser da empresa da encomenda e estar ativo (antes aceitava nulo ou um armazém de outra empresa).
--     Sem armazéns ativos continua a aceitar nulo (empresas que ainda não registaram armazéns).
--  2. comissao_lancar (AUD-035, decisão do Siber 16/12 21:18): a comissão congelada é lançada no pagamento total mesmo que a
--     regra tenha sido desligada depois da aceitação. Exceções por encomenda: «Alterar comissão» (só administradores).
--  3. regras_comissao.apresentacao só 'incluida' (decisão do Siber 04/12: comissão incluída no preço do prestador).
--     Na produção, a 16/12, a única regra é 'incluida'.

create or replace function public.encomenda_rececao_armazem(p_encomenda uuid, p_quantidade integer, p_conferida boolean,
  p_ocorrencias text default null, p_localizacao text default null, p_armazem uuid default null) returns void
  language plpgsql security definer set search_path to 'public' as $$
declare e encomendas;
begin
  e := private.encomenda_da_empresa(p_encomenda, array['admin_empresa','operador','armazem']);
  if p_quantidade is null or p_quantidade < 0 then raise exception 'Indique a quantidade recebida.'; end if;
  if e.quantidade is not null and p_quantidade <> e.quantidade and length(trim(coalesce(p_ocorrencias, ''))) < 5 then
    raise exception 'A quantidade recebida (%) é diferente da prevista (%). Descreva a ocorrência.', p_quantidade, e.quantidade; end if;
  if p_armazem is not null then
    if not exists (select 1 from armazens a where a.id = p_armazem and a.empresa_id = e.empresa_id and a.ativo) then
      raise exception 'O armazém escolhido não é um armazém ativo desta empresa.' using errcode = '22023'; end if;
  elsif exists (select 1 from armazens a where a.empresa_id = e.empresa_id and a.ativo) then
    raise exception 'Escolha o armazém onde fica a carga.' using errcode = '22023';
  end if;
  insert into recibos_armazem (encomenda_id, armazem_id, confirmado, carga_conferida, localizacao, ocorrencias, confirmado_por, confirmado_em, quantidade_recebida)
    values (e.id, p_armazem, true, coalesce(p_conferida, false), nullif(trim(p_localizacao), ''), nullif(trim(p_ocorrencias), ''), auth.uid(), now(), p_quantidade)
  on conflict (encomenda_id) do update set armazem_id = coalesce(excluded.armazem_id, recibos_armazem.armazem_id), confirmado = true, carga_conferida = excluded.carga_conferida,
    localizacao = coalesce(excluded.localizacao, recibos_armazem.localizacao), ocorrencias = excluded.ocorrencias, confirmado_por = auth.uid(), confirmado_em = now(),
    quantidade_recebida = excluded.quantidade_recebida, updated_at = now();
  perform private.encomenda_nota(e, 'Receção no armazém: ' || p_quantidade || ' volume(s)' || case when p_conferida then ', carga conferida' else '' end ||
    coalesce('. Ocorrências: ' || nullif(trim(p_ocorrencias), ''), ''));
end $$;
alter function public.encomenda_rececao_armazem(uuid, integer, boolean, text, text, uuid) owner to postgres;
revoke all on function public.encomenda_rececao_armazem(uuid, integer, boolean, text, text, uuid) from public, anon;
grant execute on function public.encomenda_rececao_armazem(uuid, integer, boolean, text, text, uuid) to authenticated;

alter table public.regras_comissao drop constraint if exists regras_comissao_apresentacao;
alter table public.regras_comissao add constraint regras_comissao_apresentacao
  check (apresentacao = 'incluida' and (fim is null or inicio is null or fim >= inicio));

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
