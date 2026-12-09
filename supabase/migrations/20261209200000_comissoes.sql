-- Livro de comissões da ELOLog (CT-COM-1; decisões do Siber C1–C6, 04–05/12/2026; contrato do Arquiteto de 09/12).
-- Substitui a 00217 (que nunca foi aplicada): a regra de referência de 8 % entra DESLIGADA. Sem regra ativa não há lançamentos.
--  1. regras_comissao_eventos: histórico só de acrescentar das regras (criada/ativada/desativada/alterada), com motivo obrigatório
--     para ativar, desativar ou alterar valores. Escrito por gatilho em regras_comissao (só a plataforma escreve nessa tabela, pela RLS).
--  2. comissao_lancamentos: só de acrescentar. Débito único por encomenda quando o total pago, com reembolsos subtraídos, chega a 100 %,
--     com o valor CONGELADO no preço aceite (preco_detalhe.comissao) e só se a regra congelada continuar ativa (desativar trava
--     lançamentos novos e não estorna nada). Reembolso pago depois do débito → estorno até a comissão líquida ser débito × pago/total (valor
--     negativo, estorna_id); devolver um excesso acima do total não estorna.
--     Voltar a 100 % não cria segundo débito. Mês de referência = mês civil em Europe/Lisbon do created_at.
--  3. faturas_plataforma: origem (subscricao|comissao) e periodo (1.º dia do mês) + índice único da fatura mensal de comissão.
--     tipo continua a ser o tipo fiscal (fatura|recibo|nota_credito). A emissão fiscal continua pela ADR-013 (fora deste ficheiro).
--  4. Leituras: minhas_comissoes_lancamentos(p_mes, p_empresa_id) e comissoes_resumo_mensal(p_mes).
--  Histórico oficial das regras de comissão = regras_comissao_eventos (ação, motivo, valores antes/depois, autor). O registo genérico
--     regras_comissao_registo (private.tarifa_registo, ecrã de histórico dos tarifários) mantém-se só como vista geral de alterações.

-- 1. Histórico das regras ------------------------------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS "public"."regras_comissao_eventos" (
    "id" bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    "regra_id" "uuid" NOT NULL REFERENCES "public"."regras_comissao"("id") ON DELETE RESTRICT,
    "acao" "text" NOT NULL CHECK ("acao" = ANY (ARRAY['criada', 'ativada', 'desativada', 'alterada'])),
    "motivo" "text" NOT NULL CHECK (length(trim("motivo")) >= 5),
    "valores_antes" "jsonb",
    "valores_depois" "jsonb" NOT NULL,
    "autor_id" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);
ALTER TABLE "public"."regras_comissao_eventos" OWNER TO "postgres";
CREATE INDEX IF NOT EXISTS "regras_comissao_eventos_regra" ON "public"."regras_comissao_eventos" ("regra_id", "created_at");
ALTER TABLE "public"."regras_comissao_eventos" ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE "public"."regras_comissao_eventos" FROM "anon", "authenticated";
GRANT SELECT ON TABLE "public"."regras_comissao_eventos" TO "authenticated";
GRANT ALL ON TABLE "public"."regras_comissao_eventos" TO "service_role";
CREATE POLICY "regras_comissao_eventos_plataforma_le" ON "public"."regras_comissao_eventos" FOR SELECT TO "authenticated"
  USING ("private"."e_admin_plataforma"());

CREATE OR REPLACE FUNCTION "private"."so_acrescentar"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$
begin
  -- comissao_lancamentos: só se pode preencher fatura_id uma vez (faturação); tudo o resto é imutável.
  -- (por jsonb: o PL/pgSQL não garante curto-circuito e regras_comissao_eventos não tem fatura_id)
  if tg_op = 'UPDATE' and tg_table_name = 'comissao_lancamentos' and to_jsonb(old) ->> 'fatura_id' is null and to_jsonb(new) ->> 'fatura_id' is not null
     and (to_jsonb(new) - 'fatura_id') = (to_jsonb(old) - 'fatura_id') then
    return new;
  end if;
  raise exception 'Registo só de acrescentar (%): não se altera nem apaga.', tg_table_name using errcode = '42501';
end $$;
ALTER FUNCTION "private"."so_acrescentar"() OWNER TO "postgres";

CREATE OR REPLACE TRIGGER "so_acrescentar" BEFORE UPDATE OR DELETE ON "public"."regras_comissao_eventos"
  FOR EACH ROW EXECUTE FUNCTION "private"."so_acrescentar"();

CREATE OR REPLACE FUNCTION "private"."regra_comissao_evento"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare campos text[] := array['valor','tipo_valor','empresa_id','metodo','rota_origem','rota_destino','inicio','fim','prioridade','promocional','apresentacao','ativa'];
  a jsonb; d jsonb; acao text; motivo text; k text; mudou boolean := false;
begin
  d := (select jsonb_object_agg(x.key, x.value) from jsonb_each(to_jsonb(new)) x where x.key = any (campos));
  if tg_op = 'UPDATE' then
    a := (select jsonb_object_agg(x.key, x.value) from jsonb_each(to_jsonb(old)) x where x.key = any (campos));
    if a = d then return new; end if;
  end if;
  acao := case when tg_op = 'INSERT' and new.ativa then 'ativada'
               when tg_op = 'INSERT' then 'criada'
               when not old.ativa and new.ativa then 'ativada'
               when old.ativa and not new.ativa then 'desativada'
               else 'alterada' end;
  -- Motivo: o motivo_alteracao novo desta gravação, ou elolog.motivo da sessão. Nunca um motivo antigo reaproveitado.
  motivo := nullif(trim(coalesce(
    case when tg_op = 'INSERT' or new.motivo_alteracao is distinct from old.motivo_alteracao then new.motivo_alteracao end,
    current_setting('elolog.motivo', true))), '');
  if acao = 'criada' and motivo is null then motivo := 'Regra criada desligada'; end if;
  if motivo is null or length(motivo) < 5 then
    raise exception 'Indique o motivo (pelo menos 5 caracteres) para % a regra de comissão.',
      case acao when 'ativada' then 'ativar' when 'desativada' then 'desativar' else 'alterar' end using errcode = '23514';
  end if;
  insert into regras_comissao_eventos (regra_id, acao, motivo, valores_antes, valores_depois, autor_id)
  values (new.id, acao, motivo, a, d, auth.uid());
  return new;
end $$;
ALTER FUNCTION "private"."regra_comissao_evento"() OWNER TO "postgres";
REVOKE ALL ON FUNCTION "private"."regra_comissao_evento"() FROM PUBLIC;

CREATE OR REPLACE TRIGGER "regra_comissao_evento" AFTER INSERT OR UPDATE ON "public"."regras_comissao"
  FOR EACH ROW EXECUTE FUNCTION "private"."regra_comissao_evento"();

-- As regras deixam de se apagar: o histórico e os lançamentos apontam para elas. Desativar em vez de apagar.
CREATE OR REPLACE FUNCTION "private"."regra_comissao_nao_apagar"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$
begin
  raise exception 'As regras de comissão não se apagam: desative-a e indique o motivo.' using errcode = '42501';
end $$;
ALTER FUNCTION "private"."regra_comissao_nao_apagar"() OWNER TO "postgres";
CREATE OR REPLACE TRIGGER "regra_comissao_nao_apagar" BEFORE DELETE ON "public"."regras_comissao"
  FOR EACH ROW EXECUTE FUNCTION "private"."regra_comissao_nao_apagar"();

-- 2. Livro de lançamentos ------------------------------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS "public"."comissao_lancamentos" (
    "id" "uuid" DEFAULT "gen_random_uuid"() PRIMARY KEY,
    "empresa_id" "uuid" NOT NULL REFERENCES "public"."empresas"("id") ON DELETE RESTRICT,
    "encomenda_id" "uuid" NOT NULL REFERENCES "public"."encomendas"("id") ON DELETE RESTRICT,
    "tipo" "text" NOT NULL CHECK ("tipo" = ANY (ARRAY['debito', 'estorno'])),
    "estorna_id" "uuid" REFERENCES "public"."comissao_lancamentos"("id"),
    "pagamento_id" "uuid" REFERENCES "public"."pagamentos"("id"),
    "regra_id" "uuid" REFERENCES "public"."regras_comissao"("id"),
    "base" numeric(14,2),
    "percentagem" numeric(12,4),
    "valor" numeric(14,2) NOT NULL,
    "moeda" character(3) NOT NULL,
    "mes_referencia" "date" NOT NULL,
    "fatura_id" "uuid" REFERENCES "public"."faturas_plataforma"("id"),
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "comissao_lancamento_sinal" CHECK (("tipo" = 'debito' AND "valor" > 0 AND "estorna_id" IS NULL)
                                             OR ("tipo" = 'estorno' AND "valor" < 0 AND "estorna_id" IS NOT NULL)),
    CONSTRAINT "comissao_lancamento_mes" CHECK ("mes_referencia" = date_trunc('month', "mes_referencia")::date)
);
ALTER TABLE "public"."comissao_lancamentos" OWNER TO "postgres";
-- No máximo um débito por encomenda (voltar a 100 % depois de um reembolso não cria outro).
CREATE UNIQUE INDEX IF NOT EXISTS "comissao_um_debito_por_encomenda" ON "public"."comissao_lancamentos" ("encomenda_id") WHERE "tipo" = 'debito';
CREATE INDEX IF NOT EXISTS "comissao_lancamentos_empresa_mes" ON "public"."comissao_lancamentos" ("empresa_id", "mes_referencia");
CREATE INDEX IF NOT EXISTS "comissao_lancamentos_estorna" ON "public"."comissao_lancamentos" ("estorna_id");
CREATE INDEX IF NOT EXISTS "comissao_lancamentos_fatura" ON "public"."comissao_lancamentos" ("fatura_id");
ALTER TABLE "public"."comissao_lancamentos" ENABLE ROW LEVEL SECURITY;   -- sem políticas: lê-se pelas funções abaixo
REVOKE ALL ON TABLE "public"."comissao_lancamentos" FROM "anon", "authenticated";
GRANT ALL ON TABLE "public"."comissao_lancamentos" TO "service_role";
CREATE OR REPLACE TRIGGER "so_acrescentar" BEFORE UPDATE OR DELETE ON "public"."comissao_lancamentos"
  FOR EACH ROW EXECUTE FUNCTION "private"."so_acrescentar"();

CREATE OR REPLACE FUNCTION "private"."mes_lisboa"("p" timestamp with time zone) RETURNS "date"
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO ''
    AS $$ select date_trunc('month', p at time zone 'Europe/Lisbon')::date $$;
ALTER FUNCTION "private"."mes_lisboa"(timestamp with time zone) OWNER TO "postgres";

-- Débito e estornos de uma encomenda, chamado depois de cada pagamento ou reembolso que passa a «pago».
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
    round(coalesce((e.preco_detalhe ->> 'preco_prestador')::numeric, 0) + coalesce((e.preco_detalhe ->> 'suplementos_total')::numeric, 0), 2),
    case when regra ->> 'tipo_valor' = 'percentagem' then (regra ->> 'valor')::numeric end,
    round(com, 2), coalesce(e.preco_detalhe ->> 'moeda', e.moeda, 'EUR'), private.mes_lisboa(now()));
end $$;
ALTER FUNCTION "private"."comissao_lancar"("uuid", "uuid") OWNER TO "postgres";
REVOKE ALL ON FUNCTION "private"."comissao_lancar"("uuid", "uuid") FROM PUBLIC;

CREATE OR REPLACE FUNCTION "private"."comissao_pagamento"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if new.estado = 'pago' and (tg_op = 'INSERT' or old.estado is distinct from 'pago') then
    -- Um erro na comissão nunca impede o registo do pagamento (o dinheiro já entrou): fica na auditoria e avisa a plataforma.
    begin
      perform private.comissao_lancar(new.encomenda_id, new.id);
    exception when others then
      insert into auditoria (empresa_id, acao, entidade, entidade_id, depois, motivo)
      values (new.empresa_id, 'comissao_falhou', 'pagamentos', new.id::text,
              jsonb_build_object('encomenda_id', new.encomenda_id, 'sqlstate', sqlstate, 'erro', sqlerrm), left(sqlerrm, 500));
      insert into notificacoes (para_plataforma, tipo, titulo, corpo, referencia_tabela, referencia_id)
      values (true, 'comissao_falhou', 'Comissão não lançada',
              'O pagamento ' || coalesce(new.codigo, new.id::text) || ' ficou registado, mas a comissão da encomenda não foi lançada: ' || left(sqlerrm, 300),
              'pagamentos', new.id);
    end;
  end if;
  return new;
end $$;
ALTER FUNCTION "private"."comissao_pagamento"() OWNER TO "postgres";
REVOKE ALL ON FUNCTION "private"."comissao_pagamento"() FROM PUBLIC;

CREATE OR REPLACE TRIGGER "comissao_pagamento" AFTER INSERT OR UPDATE OF "estado" ON "public"."pagamentos"
  FOR EACH ROW EXECUTE FUNCTION "private"."comissao_pagamento"();

-- 3. Fatura mensal de comissão ------------------------------------------------------------------------------------------------
ALTER TABLE "public"."faturas_plataforma" ADD COLUMN IF NOT EXISTS "origem" "text" DEFAULT 'subscricao' NOT NULL;
ALTER TABLE "public"."faturas_plataforma" ADD COLUMN IF NOT EXISTS "periodo" "date";
ALTER TABLE "public"."faturas_plataforma" DROP CONSTRAINT IF EXISTS "faturas_plataforma_origem_check";
ALTER TABLE "public"."faturas_plataforma" ADD CONSTRAINT "faturas_plataforma_origem_check"
  CHECK ("origem" = ANY (ARRAY['subscricao', 'comissao']));
ALTER TABLE "public"."faturas_plataforma" DROP CONSTRAINT IF EXISTS "faturas_plataforma_periodo_check";
ALTER TABLE "public"."faturas_plataforma" ADD CONSTRAINT "faturas_plataforma_periodo_check"
  CHECK (("origem" <> 'comissao' OR "periodo" IS NOT NULL) AND ("periodo" IS NULL OR "periodo" = date_trunc('month', "periodo")::date));
CREATE UNIQUE INDEX IF NOT EXISTS "faturas_comissao_mensal_unica" ON "public"."faturas_plataforma" ("empresa_id", "origem", "periodo", "moeda")
  WHERE "tipo" = 'fatura' AND "estado" <> 'anulada';

-- 4. Leituras ------------------------------------------------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION "private"."plataforma_admin_operador"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select private.e_admin_plataforma()
     and exists (select 1 from administradores_plataforma a where a.user_id = auth.uid() and a.ativo and a.papel in ('admin', 'operador')) $$;
ALTER FUNCTION "private"."plataforma_admin_operador"() OWNER TO "postgres";
REVOKE ALL ON FUNCTION "private"."plataforma_admin_operador"() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION "private"."plataforma_admin_operador"() TO "authenticated";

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
                 'lancamento_id', l.id, 'encomenda_id', l.encomenda_id, 'encomenda_codigo', e.codigo, 'tipo', l.tipo, 'estorna_id', l.estorna_id,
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
REVOKE ALL ON FUNCTION "public"."minhas_comissoes_lancamentos"("date", "uuid") FROM PUBLIC, "anon";
GRANT EXECUTE ON FUNCTION "public"."minhas_comissoes_lancamentos"("date", "uuid") TO "authenticated", "service_role";

CREATE OR REPLACE FUNCTION "public"."comissoes_resumo_mensal"("p_mes" "date") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare mes date := date_trunc('month', coalesce(p_mes, current_date))::date;
begin
  if not private.plataforma_admin_operador() then raise exception 'Sem permissão para ver comissões.' using errcode = '42501'; end if;
  return jsonb_build_object('mes', mes,
    'totais', (select coalesce(jsonb_agg(jsonb_build_object('moeda', t.moeda, 'total', t.total) order by t.moeda), '[]'::jsonb)
                 from (select l.moeda, sum(l.valor) total from comissao_lancamentos l where l.mes_referencia = mes group by l.moeda) t),
    'linhas', (select coalesce(jsonb_agg(jsonb_build_object(
                 'empresa_id', r.empresa_id, 'empresa_nome', coalesce(em.nome_comercial, em.nome), 'moeda', r.moeda, 'n_encomendas', r.n_encomendas,
                 'debitos', r.debitos, 'estornos', r.estornos, 'total', r.total,
                 'fatura_id', f.id, 'fatura_numero', f.numero_fiscal, 'fatura_estado', coalesce(f.estado, 'por_emitir'))
                 order by coalesce(em.nome_comercial, em.nome), r.moeda), '[]'::jsonb)
                 from (select l.empresa_id, l.moeda, count(distinct l.encomenda_id) n_encomendas,
                              coalesce(sum(l.valor) filter (where l.tipo = 'debito'), 0) debitos,
                              coalesce(sum(l.valor) filter (where l.tipo = 'estorno'), 0) estornos, sum(l.valor) total
                         from comissao_lancamentos l where l.mes_referencia = mes group by l.empresa_id, l.moeda) r
                 join empresas em on em.id = r.empresa_id
                 left join faturas_plataforma f on f.empresa_id = r.empresa_id and f.origem = 'comissao' and f.periodo = mes
                       and f.moeda = r.moeda and f.tipo = 'fatura' and f.estado <> 'anulada'));
end $$;
ALTER FUNCTION "public"."comissoes_resumo_mensal"("date") OWNER TO "postgres";
REVOKE ALL ON FUNCTION "public"."comissoes_resumo_mensal"("date") FROM PUBLIC, "anon";
GRANT EXECUTE ON FUNCTION "public"."comissoes_resumo_mensal"("date") TO "authenticated", "service_role";

-- 5. Regra de referência de 8 % (antiga 00217), DESLIGADA: só conta depois de o administrador a ativar com motivo. --------------
insert into public.regras_comissao (empresa_id, escopo, evento, tipo_valor, valor, ativa, nome, apresentacao, prioridade, motivo_alteracao)
select null, 'encomenda', 'pagamento_total', 'percentagem', 8, false, 'Comissão de referência ELOLog (8 %)', 'incluida', 0,
       'Regra de referência criada desligada (decisões C1–C6 do Siber, 04–05/12/2026).'
 where not exists (select 1 from public.regras_comissao where empresa_id is null);
