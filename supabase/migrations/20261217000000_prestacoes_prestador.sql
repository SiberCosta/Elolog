-- Decisão do Siber (16/12, 23:09; D2 / AUD-013): prestações 2, 3, 4 ou 6 com percentagens e prazos definidos por cada prestador,
-- congelados na encomenda. Proposta em auditoria-2026-12-16/PROPOSTA_D2_prestacoes.md; parecer do Conselho 8,0 com correções.
--  1. condicoes_pagamento: versões da condição do prestador, só de acrescentar; índice único (empresa_id, versao).
--     planos = {"2": [{"pct": 50, "dias": 0}, {"pct": 50, "dias": 30}], "3": [...], ...}. Só N em {2,3,4,6}; N linhas; pct entre 1 e 100
--     com 2 casas, soma 100, 1.ª ≥ 25; dias inteiros, 1.º = 0, estritamente crescentes, último ≤ 365. Lê-a só a própria empresa.
--  2. encomenda_planos: um plano congelado por encomenda (condicao_id + versao, n, ancora, prestacoes [{numero, pct, valor, vencimento}],
--     ajustes[] com o histórico). Leitura: empresa da encomenda e cliente da encomenda. Escrita só pelas funções.
--     Sem condição registada vale a condição geral: partes iguais, 30 dias entre prestações (condicao_id null, origem 'geral').
--     Âncora dos dias = preco_detalhe.comissao_calculada_em (aceitação ou criação pelo prestador) ou created_at, fixada na escolha.
--  3. opcoes_prestacoes(encomenda) e escolher_plano_prestacoes(encomenda, n, motivo). Quem escolhe (decisão do Siber 16/12 23:13, recomendação
--     do Conselho): cliente da encomenda ou equipa (admin_empresa, operador, financeiro) antes do 1.º pagamento 'pago', com aviso à
--     outra parte; depois, só admin_empresa ou financeiro, com motivo. Recusa N fora de {2,3,4,6}, N não oferecido e encomendas canceladas.
--  4. guardar_condicao_pagamento(planos, motivo): só admin_empresa ou financeiro; cria nova versão. Planos já congelados não mudam.
--  5. Mudança de preco_total (gatilho): reparte o que falta (novo total − pago líquido) pelas prestações em aberto, na proporção das %,
--     cêntimos na última; abaixo do pago não mexe (P7 já cria o reembolso pendente). Histórico em ajustes[] + auditoria.
--  6. pagamento_estado: condicao {versao, origem, n} e calendario [{numero, valor, vencimento, valor_pago, estado}] com os pagamentos
--     líquidos aplicados pela ordem das prestações; estados paga | parcial | vencida | por_pagar. O calendário não desbloqueia etapas:
--     as exigências de Armazenamento (1.º pagamento) e Expedição (100 %) e o mínimo de cada pagamento ficam como estão.
--     Comissão inalterada. Avisos de atraso e penalizações ficam fora desta fase.

-- 1. Condições do prestador -------------------------------------------------------------------------------------------------------
create table if not exists public.condicoes_pagamento (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null references public.empresas(id) on delete restrict,
  versao integer not null check (versao >= 1),
  planos jsonb not null,
  motivo text not null check (length(trim(motivo)) >= 5),
  autor_id uuid,
  created_at timestamptz not null default now(),
  unique (empresa_id, versao));
alter table public.condicoes_pagamento owner to postgres;
alter table public.condicoes_pagamento enable row level security;
revoke all on table public.condicoes_pagamento from anon, authenticated;
grant select on table public.condicoes_pagamento to authenticated;
grant all on table public.condicoes_pagamento to service_role;
drop policy if exists condicoes_pagamento_empresa on public.condicoes_pagamento;
create policy condicoes_pagamento_empresa on public.condicoes_pagamento for select to authenticated using (empresa_id = private.minha_empresa());
create or replace trigger so_acrescentar before update or delete on public.condicoes_pagamento for each row execute function private.so_acrescentar();

create or replace function private.planos_erro(p jsonb) returns text language plpgsql immutable set search_path to '' as $$
declare k text; arr jsonb; n int; i int; pct numeric; dias numeric; ant numeric; soma numeric;
begin
  if p is null or jsonb_typeof(p) <> 'object' or p = '{}'::jsonb then return 'Indique pelo menos um plano de prestações.'; end if;
  for k, arr in select * from jsonb_each(p) loop
    if k not in ('2', '3', '4', '6') then return 'Só são permitidas 2, 3, 4 ou 6 prestações (recebido: ' || k || ').'; end if;
    n := k::int;
    if jsonb_typeof(arr) <> 'array' or jsonb_array_length(arr) <> n then return 'O plano de ' || k || ' prestações tem de ter ' || k || ' linhas.'; end if;
    soma := 0; ant := null;
    for i in 0 .. n - 1 loop
      if coalesce(jsonb_typeof(arr -> i -> 'pct'), '') <> 'number' or coalesce(jsonb_typeof(arr -> i -> 'dias'), '') <> 'number' then
        return 'Plano de ' || k || ': cada prestação precisa de percentagem e dias.'; end if;
      pct := (arr -> i ->> 'pct')::numeric; dias := (arr -> i ->> 'dias')::numeric;
      if pct < 1 or pct > 100 or pct <> round(pct, 2) then return 'Plano de ' || k || ': cada percentagem fica entre 1 e 100, com 2 casas decimais.'; end if;
      if i = 0 and pct < 25 then return 'Plano de ' || k || ': a 1.ª prestação tem de ser pelo menos 25 %.'; end if;
      if dias <> trunc(dias) or (i = 0 and dias <> 0) or (ant is not null and dias <= ant) or dias > 365 then
        return 'Plano de ' || k || ': os dias começam em 0, sobem de prestação para prestação e não passam de 365.'; end if;
      soma := soma + pct; ant := dias;
    end loop;
    if soma <> 100 then return 'Plano de ' || k || ': as percentagens têm de somar 100 (somam ' || soma || ').'; end if;
  end loop;
  return null;
end $$;
alter function private.planos_erro(jsonb) owner to postgres;
revoke all on function private.planos_erro(jsonb) from public;
alter table public.condicoes_pagamento drop constraint if exists condicoes_pagamento_planos_validos;
alter table public.condicoes_pagamento add constraint condicoes_pagamento_planos_validos check (private.planos_erro(planos) is null);

-- Condição geral (sem condição registada): 1.ª = máx(25 %, 100/N), resto em partes iguais, cêntimos na última; 30 dias entre prestações.
create or replace function private.planos_gerais() returns jsonb language plpgsql immutable set search_path to '' as $$
declare r jsonb := '{}'::jsonb; n int; i int; p1 numeric; pr numeric; arr jsonb;
begin
  foreach n in array array[2, 3, 4, 6] loop
    p1 := greatest(25, trunc(100::numeric / n, 2)); pr := trunc((100 - p1) / (n - 1), 2); arr := '[]'::jsonb;
    for i in 0 .. n - 1 loop
      arr := arr || jsonb_build_object('pct', case when i = 0 then p1 when i < n - 1 then pr else 100 - p1 - pr * (n - 2) end, 'dias', i * 30);
    end loop;
    r := r || jsonb_build_object(n::text, arr);
  end loop;
  return r;
end $$;
alter function private.planos_gerais() owner to postgres;
revoke all on function private.planos_gerais() from public;

-- 2. Plano congelado da encomenda ------------------------------------------------------------------------------------------------
create table if not exists public.encomenda_planos (
  id uuid primary key default gen_random_uuid(),
  encomenda_id uuid not null unique references public.encomendas(id) on delete restrict,
  empresa_id uuid not null references public.empresas(id) on delete restrict,
  condicao_id uuid references public.condicoes_pagamento(id),
  versao integer,
  n integer not null check (n in (2, 3, 4, 6)),
  ancora timestamptz not null,
  prestacoes jsonb not null,
  ajustes jsonb not null default '[]'::jsonb,
  escolhido_por uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check ((condicao_id is null) = (versao is null)));
alter table public.encomenda_planos owner to postgres;
alter table public.encomenda_planos enable row level security;
revoke all on table public.encomenda_planos from anon, authenticated;
grant select on table public.encomenda_planos to authenticated;
grant all on table public.encomenda_planos to service_role;
drop policy if exists encomenda_planos_ler on public.encomenda_planos;
create policy encomenda_planos_ler on public.encomenda_planos for select to authenticated using (
  empresa_id = private.minha_empresa() or exists (select 1 from public.encomendas e where e.id = encomenda_id and e.cliente_id = auth.uid()));

-- Valores do plano sobre um total: round(total × pct, 2), cêntimos na última.
create or replace function private.plano_prestacoes(p_linhas jsonb, p_total numeric, p_ancora timestamptz) returns jsonb
  language sql stable set search_path to '' as $$
  with l as (select (x.ord - 1)::int i, (x.v ->> 'pct')::numeric pct, (x.v ->> 'dias')::int dias, count(*) over () n
               from jsonb_array_elements(p_linhas) with ordinality x(v, ord)),
       v as (select l.*, round(coalesce(p_total, 0) * pct / 100, 2) val from l)
  select jsonb_agg(jsonb_build_object('numero', i + 1, 'pct', pct, 'dias', dias,
           'valor', case when i = n - 1 then round(coalesce(p_total, 0), 2) - coalesce((select sum(w.val) from v w where w.i < v.i), 0) else val end,
           'vencimento', ((p_ancora at time zone 'Europe/Lisbon')::date + dias)) order by i) from v $$;
alter function private.plano_prestacoes(jsonb, numeric, timestamptz) owner to postgres;
revoke all on function private.plano_prestacoes(jsonb, numeric, timestamptz) from public;

create or replace function private.pago_liquido(p_encomenda uuid) returns numeric language sql stable set search_path to 'public' as $$
  select round(coalesce(sum(case when tipo = 'reembolso' then -valor else valor end), 0), 2) from pagamentos where encomenda_id = p_encomenda and estado = 'pago' $$;
alter function private.pago_liquido(uuid) owner to postgres;
revoke all on function private.pago_liquido(uuid) from public;

-- Encomenda a partir do id ou do código, com o papel de quem pede: 'cliente' | 'equipa' | null.
create or replace function private.plano_acesso(p_encomenda text, out e public.encomendas, out quem text) language plpgsql stable security definer
  set search_path to 'public' as $$
begin
  select * into e from encomendas x where x.id::text = p_encomenda or x.codigo = p_encomenda limit 1;
  if e.id is null then raise exception 'Encomenda não encontrada.'; end if;
  if e.cliente_id is not null and e.cliente_id = auth.uid() then quem := 'cliente';
  elsif private.minha_empresa() = e.empresa_id and private.papel_em(array['admin_empresa', 'operador', 'financeiro']) then quem := 'equipa';
  else raise exception 'Encomenda não encontrada.' using errcode = '42501'; end if;
end $$;
alter function private.plano_acesso(text) owner to postgres;
revoke all on function private.plano_acesso(text) from public;

create or replace function private.condicao_atual(p_empresa uuid) returns public.condicoes_pagamento language sql stable set search_path to 'public' as $$
  select * from condicoes_pagamento where empresa_id = p_empresa order by versao desc limit 1 $$;
alter function private.condicao_atual(uuid) owner to postgres;
revoke all on function private.condicao_atual(uuid) from public;

-- 3. Opções e escolha --------------------------------------------------------------------------------------------------------------
create or replace function public.opcoes_prestacoes(p_encomenda text) returns jsonb language plpgsql stable security definer
  set search_path to 'public' as $$
declare a record; c condicoes_pagamento; planos jsonb; ancora timestamptz; atual encomenda_planos; pago numeric;
begin
  select * into a from private.plano_acesso(p_encomenda);
  c := private.condicao_atual((a.e).empresa_id);
  planos := coalesce(c.planos, private.planos_gerais());
  select * into atual from encomenda_planos where encomenda_id = (a.e).id;
  ancora := coalesce(atual.ancora, nullif((a.e).preco_detalhe ->> 'comissao_calculada_em', '')::timestamptz, (a.e).created_at);
  pago := private.pago_liquido((a.e).id);
  return jsonb_build_object('origem', case when c.id is null then 'geral' else 'prestador' end, 'versao', c.versao,
    'moeda', coalesce((a.e).moeda, 'EUR'), 'total', round(coalesce((a.e).preco_total, 0), 2), 'escolhido', atual.n,
    'pode_mudar', (a.e).estado <> 'cancelada' and (not exists (select 1 from pagamentos pg where pg.encomenda_id = (a.e).id and pg.tipo <> 'reembolso' and pg.estado = 'pago')
                   or (a.quem = 'equipa' and private.papel_em(array['admin_empresa', 'financeiro']))),
    'opcoes', (select jsonb_agg(jsonb_build_object('n', k::int, 'prestacoes', private.plano_prestacoes(v, (a.e).preco_total, ancora)) order by k::int)
                 from jsonb_each(planos) x(k, v)));
end $$;
alter function public.opcoes_prestacoes(text) owner to postgres;
revoke all on function public.opcoes_prestacoes(text) from public, anon;
grant execute on function public.opcoes_prestacoes(text) to authenticated;

create or replace function public.escolher_plano_prestacoes(p_encomenda text, p_n integer, p_motivo text default null) returns jsonb
  language plpgsql security definer set search_path to 'public' as $$
declare a record; e encomendas; c condicoes_pagamento; planos jsonb; atual encomenda_planos; pago_um boolean; ancora timestamptz; linhas jsonb;
        prest jsonb; reg jsonb;
begin
  select * into a from private.plano_acesso(p_encomenda);
  select * into e from encomendas where id = (a.e).id for update;
  if e.estado = 'cancelada' then raise exception 'A encomenda está cancelada.' using errcode = '22023'; end if;
  if p_n is null or p_n not in (2, 3, 4, 6) then raise exception 'Só são permitidas 2, 3, 4 ou 6 prestações.' using errcode = '22023'; end if;
  c := private.condicao_atual(e.empresa_id);
  planos := coalesce(c.planos, private.planos_gerais());
  linhas := planos -> p_n::text;
  if linhas is null then raise exception 'O prestador não oferece o pagamento em % prestações.', p_n using errcode = '22023'; end if;
  pago_um := exists (select 1 from pagamentos pg where pg.encomenda_id = e.id and pg.tipo <> 'reembolso' and pg.estado = 'pago');
  select * into atual from encomenda_planos where encomenda_id = e.id for update;
  if pago_um and atual.id is not null then
    if not (a.quem = 'equipa' and private.papel_em(array['admin_empresa', 'financeiro'])) then
      raise exception 'Depois do 1.º pagamento, só o administrador da empresa ou o financeiro podem mudar o plano.' using errcode = '42501'; end if;
    if length(trim(coalesce(p_motivo, ''))) < 5 then raise exception 'Indique o motivo da mudança do plano.' using errcode = '22023'; end if;
  end if;
  ancora := coalesce(atual.ancora, nullif(e.preco_detalhe ->> 'comissao_calculada_em', '')::timestamptz, e.created_at);
  prest := private.plano_prestacoes(linhas, e.preco_total, ancora);
  reg := jsonb_build_object('em', now(), 'tipo', 'plano', 'por', auth.uid(), 'quem', a.quem, 'de_n', atual.n, 'para_n', p_n,
                            'versao', c.versao, 'motivo', nullif(trim(coalesce(p_motivo, '')), ''));
  if atual.id is null then
    insert into encomenda_planos (encomenda_id, empresa_id, condicao_id, versao, n, ancora, prestacoes, ajustes, escolhido_por)
      values (e.id, e.empresa_id, c.id, c.versao, p_n, ancora, prest, jsonb_build_array(reg), auth.uid());
  else
    update encomenda_planos set condicao_id = c.id, versao = c.versao, n = p_n, prestacoes = prest, ajustes = ajustes || reg,
           escolhido_por = auth.uid(), updated_at = now() where id = atual.id;
  end if;
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, antes, depois, motivo)
    values (e.empresa_id, auth.uid(), coalesce(private.meu_papel()::text, a.quem), 'escolher_plano_prestacoes', 'encomendas', e.id::text,
            jsonb_build_object('n', atual.n, 'versao', atual.versao), jsonb_build_object('n', p_n, 'versao', c.versao, 'prestacoes', prest),
            nullif(trim(coalesce(p_motivo, '')), ''));
  -- Aviso à outra parte.
  if a.quem = 'cliente' then
    insert into notificacoes (user_id, empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    select f.id, e.empresa_id, 'plano_prestacoes', 'Plano de prestações · ' || e.codigo, 'O cliente escolheu pagar em ' || p_n || ' prestações.', 'encomendas', e.id
      from funcionarios f where f.empresa_id = e.empresa_id and f.ativo and f.papel in ('financeiro', 'admin_empresa');
  elsif e.cliente_id is not null then
    insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
      values (e.cliente_id, 'plano_prestacoes', 'Plano de prestações · ' || e.codigo,
              'A encomenda ' || e.codigo || ' fica a pagar em ' || p_n || ' prestações. Veja o calendário no estado do pedido.', 'encomendas', e.id);
  end if;
  return jsonb_build_object('codigo', e.codigo, 'n', p_n, 'versao', c.versao, 'prestacoes', prest);
end $$;
alter function public.escolher_plano_prestacoes(text, integer, text) owner to postgres;
revoke all on function public.escolher_plano_prestacoes(text, integer, text) from public, anon;
grant execute on function public.escolher_plano_prestacoes(text, integer, text) to authenticated;

-- 4. Guardar a condição do prestador ---------------------------------------------------------------------------------------------
create or replace function public.guardar_condicao_pagamento(p_planos jsonb, p_motivo text) returns jsonb
  language plpgsql security definer set search_path to 'public' as $$
declare emp uuid := private.minha_empresa(); erro text; v int; novo condicoes_pagamento;
begin
  if emp is null or not private.papel_em(array['admin_empresa', 'financeiro']) then
    raise exception 'Só o administrador da empresa ou o financeiro podem definir as condições de pagamento.' using errcode = '42501'; end if;
  if length(trim(coalesce(p_motivo, ''))) < 5 then raise exception 'Indique o motivo da alteração.' using errcode = '22023'; end if;
  erro := private.planos_erro(p_planos);
  if erro is not null then raise exception '%', erro using errcode = '22023'; end if;
  perform pg_advisory_xact_lock(hashtext('condicoes_pagamento:' || emp::text));
  select coalesce(max(versao), 0) + 1 into v from condicoes_pagamento where empresa_id = emp;
  insert into condicoes_pagamento (empresa_id, versao, planos, motivo, autor_id) values (emp, v, p_planos, trim(p_motivo), auth.uid()) returning * into novo;
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, antes, depois, motivo)
    values (emp, auth.uid(), private.meu_papel()::text, 'guardar_condicao_pagamento', 'condicoes_pagamento', novo.id::text, null,
            jsonb_build_object('versao', v, 'planos', p_planos), trim(p_motivo));
  return jsonb_build_object('id', novo.id, 'versao', v);
end $$;
alter function public.guardar_condicao_pagamento(jsonb, text) owner to postgres;
revoke all on function public.guardar_condicao_pagamento(jsonb, text) from public, anon;
grant execute on function public.guardar_condicao_pagamento(jsonb, text) to authenticated;

-- 5. Mudança de preço: reparte o que falta pelas prestações em aberto ----------------------------------------------------------
create or replace function private.plano_preco_mudou() returns trigger language plpgsql security definer set search_path to 'public' as $$
declare pl encomenda_planos; pago numeric; total numeric := round(coalesce(new.preco_total, 0), 2); x jsonb; acum numeric := 0;
        fechadas jsonb := '[]'::jsonb; abertas jsonb := '[]'::jsonb; resto numeric; soma_pct numeric; nova jsonb := '[]'::jsonb; i int; n int; val numeric; usado numeric := 0;
begin
  select * into pl from encomenda_planos where encomenda_id = new.id for update;
  if pl.id is null then return null; end if;
  pago := private.pago_liquido(new.id);
  if total < pago then return null; end if;                                    -- abaixo do pago: P7 (reembolso pendente), plano igual
  for x in select v from jsonb_array_elements(pl.prestacoes) v loop
    if abertas = '[]'::jsonb and acum + (x ->> 'valor')::numeric <= pago + 0.005 then fechadas := fechadas || x; acum := acum + (x ->> 'valor')::numeric;
    else abertas := abertas || x; end if;                                       -- a partir da 1.ª em aberto, todas em aberto
  end loop;
  resto := round(total - acum, 2);
  if abertas = '[]'::jsonb then                                                -- todas pagas: o aumento fica na última (volta a ficar em aberto)
    n := jsonb_array_length(fechadas);
    abertas := jsonb_build_array(fechadas -> (n - 1)); fechadas := fechadas - (n - 1);
    resto := round(resto + (abertas -> 0 ->> 'valor')::numeric, 2);
  end if;
  select coalesce(sum((v ->> 'pct')::numeric), 0) into soma_pct from jsonb_array_elements(abertas) v;
  n := jsonb_array_length(abertas);
  for i in 0 .. n - 1 loop
    val := case when i = n - 1 then round(resto - usado, 2)
                else round(resto * (abertas -> i ->> 'pct')::numeric / nullif(soma_pct, 0), 2) end;
    usado := usado + val;
    nova := nova || jsonb_set(abertas -> i, '{valor}', to_jsonb(val));
  end loop;
  update encomenda_planos set prestacoes = fechadas || nova, updated_at = now(),
         ajustes = ajustes || jsonb_build_object('em', now(), 'tipo', 'preco', 'por', auth.uid(), 'de', round(coalesce(old.preco_total, 0), 2), 'para', total, 'pago', pago)
   where id = pl.id;
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, antes, depois, motivo)
    values (new.empresa_id, auth.uid(), private.meu_papel()::text, 'plano_preco_mudou', 'encomendas', new.id::text,
            jsonb_build_object('prestacoes', pl.prestacoes), jsonb_build_object('prestacoes', fechadas || nova), 'Preço da encomenda alterado');
  return null;
end $$;
alter function private.plano_preco_mudou() owner to postgres;
revoke all on function private.plano_preco_mudou() from public;
drop trigger if exists plano_preco_mudou on public.encomendas;
create trigger plano_preco_mudou after update of preco_total on public.encomendas for each row
  when (new.preco_total is distinct from old.preco_total) execute function private.plano_preco_mudou();

-- 6. pagamento_estado: corpo da 20261216700000 + condição e calendário do plano ---------------------------------------------
CREATE OR REPLACE FUNCTION "private"."pagamento_estado"("p_encomenda_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas; v_total numeric; v_bruto numeric; v_reemb numeric; v_pago numeric; v_primeiro boolean; v_etapas jsonb := '[]'::jsonb;
        pl encomenda_planos; v_cal jsonb := '[]'::jsonb; v_resta numeric; x jsonb; v_val numeric; v_ap numeric;
begin
  select * into e from encomendas where id = p_encomenda_id;
  if e.id is null then return null; end if;
  v_total := round(coalesce(e.preco_total, 0), 2);
  select coalesce(sum(valor) filter (where tipo <> 'reembolso'), 0), coalesce(sum(valor) filter (where tipo = 'reembolso'), 0)
    into v_bruto, v_reemb from pagamentos where encomenda_id = e.id and estado = 'pago';
  v_pago := round(v_bruto - v_reemb, 2);
  if e.criada_no_terreno then
    v_primeiro := exists (select 1 from pagamentos pg where pg.encomenda_id = e.id and pg.tipo <> 'reembolso' and pg.estado = 'pago');
    v_etapas := v_etapas || jsonb_build_object('etapa', 'armazenamento', 'exigencia', 'primeiro_pagamento', 'percentagem_acumulada', null, 'cumprida', v_primeiro);
  end if;
  v_etapas := v_etapas || jsonb_build_object('etapa', 'expedicao', 'exigencia', 'percentagem', 'percentagem_acumulada', 100,
    'cumprida', v_total <= 0 or v_pago >= v_total - 0.01);
  -- Calendário do plano congelado (só informa; não desbloqueia etapas): pagamentos líquidos aplicados pela ordem das prestações.
  select * into pl from encomenda_planos where encomenda_id = e.id;
  if pl.id is not null then
    v_resta := greatest(v_pago, 0);
    for x in select v from jsonb_array_elements(pl.prestacoes) v loop
      v_val := (x ->> 'valor')::numeric; v_ap := least(v_val, v_resta); v_resta := v_resta - v_ap;
      v_cal := v_cal || jsonb_build_object('numero', (x ->> 'numero')::int, 'pct', (x ->> 'pct')::numeric, 'valor', v_val,
        'vencimento', x ->> 'vencimento', 'valor_pago', v_ap,
        'estado', case when v_ap >= v_val - 0.005 then 'paga' when (x ->> 'vencimento')::date < (now() at time zone 'Europe/Lisbon')::date then 'vencida'
                       when v_ap > 0 then 'parcial' else 'por_pagar' end);
    end loop;
  end if;
  return jsonb_build_object(
    'total', v_total,
    'pago', v_pago,
    'falta', greatest(0, round(v_total - v_pago, 2)),
    'pct_pago', case when v_total > 0 then least(100, greatest(0, round(v_pago * 100 / v_total, 2))) end,
    'reembolsos', round(v_reemb, 2),
    'excesso_pendente', greatest(0, round(v_pago - v_total, 2)),
    'moeda', coalesce(e.moeda, 'EUR'),
    'condicao', case when pl.id is null then jsonb_build_object('versao', null, 'origem', 'regras_gerais')
                     else jsonb_build_object('versao', pl.versao, 'origem', case when pl.condicao_id is null then 'geral' else 'prestador' end, 'n', pl.n) end,
    'etapas', v_etapas,
    'calendario', v_cal);
end $$;

ALTER FUNCTION "private"."pagamento_estado"("p_encomenda_id" "uuid") OWNER TO "postgres";
REVOKE ALL ON FUNCTION "private"."pagamento_estado"("p_encomenda_id" "uuid") FROM PUBLIC;
REVOKE ALL ON FUNCTION "private"."pagamento_estado"("p_encomenda_id" "uuid") FROM "anon", "authenticated";
GRANT ALL ON FUNCTION "private"."pagamento_estado"("p_encomenda_id" "uuid") TO "service_role";
