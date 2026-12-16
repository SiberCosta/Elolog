-- Auditoria de 16/12/2026, fase 3a/3b/3c (AUD-005, AUD-009, AUD-008 em parte) e recomendação R5 do Conselho.
-- Pagamentos e reembolsos manuais do prestador passam a ter funções próprias no servidor, com chave de idempotência
-- (o mesmo pedido repetido — duplo clique, rede lenta — devolve a mesma linha em vez de criar outra):
--   registar_pagamento(encomenda, valor, método, referência, chave)  → valor > 0 e ≤ em falta (pago líquido); moeda da encomenda
--   registar_reembolso(encomenda, valor, método, referência, motivo, chave) → ≤ pago líquido (gatilho pagamento_reembolso_limite)
--   concluir_reembolso(pagamento, método, referência) → reembolso 'pendente' criado pelo servidor (excesso, descida de preço) passa a 'pago'
-- Só admin_empresa e financeiro da empresa da encomenda (as mesmas regras da política pag_financeiro_criar).
-- Bloqueiam a encomenda (FOR UPDATE). Nenhuma regra de negócio muda: o ecrã já impunha estes limites.
-- Os INSERT diretos continuam permitidos por agora (numerário de terreno); retirá-los é o passo seguinte.

alter table public.pagamentos add column if not exists chave_idempotencia uuid;
create unique index if not exists pagamentos_chave_idempotencia on public.pagamentos (empresa_id, chave_idempotencia) where chave_idempotencia is not null;

create or replace function private.pagamento_manual_autorizado(p_encomenda uuid)
 returns encomendas
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare e encomendas;
begin
  select * into e from encomendas where id = p_encomenda for update;
  if e.id is null or e.empresa_id is distinct from private.minha_empresa() then
    raise exception 'Encomenda não encontrada.' using errcode = '42501';
  end if;
  if not private.papel_em(array['admin_empresa', 'financeiro']) or not private.area_ativa('fin') then
    raise exception 'Só o administrador da empresa ou o financeiro registam pagamentos e reembolsos.' using errcode = '42501';
  end if;
  return e;
end
$function$;
alter function private.pagamento_manual_autorizado(uuid) owner to postgres;
revoke all on function private.pagamento_manual_autorizado(uuid) from public, anon, authenticated;

create or replace function public.registar_pagamento(p_encomenda uuid, p_valor numeric, p_metodo text, p_referencia text default null, p_chave uuid default null)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare e encomendas; v_estado jsonb; v_falta numeric; v_valor numeric := round(coalesce(p_valor, 0), 2); r pagamentos;
begin
  e := private.pagamento_manual_autorizado(p_encomenda);
  if p_chave is not null then
    select * into r from pagamentos where empresa_id = e.empresa_id and chave_idempotencia = p_chave;
    if r.id is not null then return jsonb_build_object('id', r.id, 'codigo', r.codigo, 'repetido', true, 'estado', private.pagamento_estado(e.id)); end if;
  end if;
  v_estado := private.pagamento_estado(e.id);
  v_falta := (v_estado ->> 'falta')::numeric;
  if v_valor <= 0 then raise exception 'Indique o valor recebido.' using errcode = '22023'; end if;
  if v_valor > v_falta + 0.005 then
    raise exception 'O valor não pode passar o que está em dívida (%).', to_char(v_falta, 'FM999999990.00') using errcode = '23514';
  end if;
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, moeda, estado, metodo, referencia, registado_por, pago_em, chave_idempotencia)
    values (e.empresa_id, e.id, e.cliente_id, case when v_valor < v_falta - 0.005 then 'prestacao' else 'total' end::tipo_pagamento, v_valor,
            coalesce(e.moeda, 'EUR'), 'pago', nullif(trim(coalesce(p_metodo, '')), ''), nullif(trim(coalesce(p_referencia, '')), ''), auth.uid(), now(), p_chave)
    returning * into r;
  return jsonb_build_object('id', r.id, 'codigo', r.codigo, 'repetido', false, 'estado', private.pagamento_estado(e.id));
end
$function$;
alter function public.registar_pagamento(uuid, numeric, text, text, uuid) owner to postgres;
revoke all on function public.registar_pagamento(uuid, numeric, text, text, uuid) from public, anon;
grant execute on function public.registar_pagamento(uuid, numeric, text, text, uuid) to authenticated;

create or replace function public.registar_reembolso(p_encomenda uuid, p_valor numeric, p_metodo text, p_referencia text, p_motivo text, p_chave uuid default null)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare e encomendas; v_valor numeric := round(coalesce(p_valor, 0), 2); r pagamentos;
begin
  e := private.pagamento_manual_autorizado(p_encomenda);
  if p_chave is not null then
    select * into r from pagamentos where empresa_id = e.empresa_id and chave_idempotencia = p_chave;
    if r.id is not null then return jsonb_build_object('id', r.id, 'codigo', r.codigo, 'repetido', true, 'estado', private.pagamento_estado(e.id)); end if;
  end if;
  if v_valor <= 0 then raise exception 'Indique o valor a devolver.' using errcode = '22023'; end if;
  if char_length(trim(coalesce(p_motivo, ''))) < 8 then raise exception 'Indique o motivo (mínimo 8 caracteres).' using errcode = '22023'; end if;
  -- o limite (≤ pago líquido) e a recusa de repetição sem chave estão no gatilho pagamento_reembolso_limite
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, moeda, estado, metodo, referencia, motivo_anulacao, registado_por, pago_em, chave_idempotencia)
    values (e.empresa_id, e.id, e.cliente_id, 'reembolso', v_valor, coalesce(e.moeda, 'EUR'), 'pago', nullif(trim(coalesce(p_metodo, '')), ''),
            nullif(trim(coalesce(p_referencia, '')), ''), trim(p_motivo), auth.uid(), now(), p_chave)
    returning * into r;
  return jsonb_build_object('id', r.id, 'codigo', r.codigo, 'repetido', false, 'estado', private.pagamento_estado(e.id));
end
$function$;
alter function public.registar_reembolso(uuid, numeric, text, text, text, uuid) owner to postgres;
revoke all on function public.registar_reembolso(uuid, numeric, text, text, text, uuid) from public, anon;
grant execute on function public.registar_reembolso(uuid, numeric, text, text, text, uuid) to authenticated;

create or replace function public.concluir_reembolso(p_pagamento uuid, p_metodo text, p_referencia text default null)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare r pagamentos; e encomendas;
begin
  select * into r from pagamentos where id = p_pagamento;
  if r.id is null or r.tipo <> 'reembolso' then raise exception 'Reembolso não encontrado.' using errcode = '42501'; end if;
  e := private.pagamento_manual_autorizado(r.encomenda_id);
  select * into r from pagamentos where id = p_pagamento for update;
  if r.estado = 'pago' then return jsonb_build_object('id', r.id, 'codigo', r.codigo, 'repetido', true, 'estado', private.pagamento_estado(e.id)); end if;
  if r.estado not in ('pendente', 'parcial') then raise exception 'Este reembolso não está pendente.' using errcode = '22023'; end if;
  update pagamentos set estado = 'pago', pago_em = now(), metodo = coalesce(nullif(trim(coalesce(p_metodo, '')), ''), metodo),
         referencia = coalesce(nullif(trim(coalesce(p_referencia, '')), ''), referencia), registado_por = auth.uid()
   where id = r.id;
  return jsonb_build_object('id', r.id, 'codigo', r.codigo, 'repetido', false, 'estado', private.pagamento_estado(e.id));
end
$function$;
alter function public.concluir_reembolso(uuid, text, text) owner to postgres;
revoke all on function public.concluir_reembolso(uuid, text, text) from public, anon;
grant execute on function public.concluir_reembolso(uuid, text, text) to authenticated;

-- lista dos reembolsos pendentes de uma encomenda (para o ecrã «Concluir reembolso»)
create or replace function public.reembolsos_pendentes(p_encomenda uuid)
 returns table (id uuid, codigo text, valor numeric, moeda character, created_at timestamptz, motivo text)
 language plpgsql
 stable
 security definer
 set search_path to 'public'
as $function$
begin
  if not exists (select 1 from encomendas e where e.id = p_encomenda and e.empresa_id = private.minha_empresa())
     or not private.papel_em(array['admin_empresa', 'financeiro']) then
    raise exception 'Sem permissão.' using errcode = '42501';
  end if;
  return query select p.id, p.codigo, p.valor, p.moeda, p.created_at, p.motivo_anulacao from pagamentos p
    where p.encomenda_id = p_encomenda and p.tipo = 'reembolso' and p.estado in ('pendente', 'parcial') order by p.created_at;
end
$function$;
alter function public.reembolsos_pendentes(uuid) owner to postgres;
revoke all on function public.reembolsos_pendentes(uuid) from public, anon;
grant execute on function public.reembolsos_pendentes(uuid) to authenticated;

-- Decisão do Siber (cartão 16/12 17:40, AUD-008): pagamentos online (Multibanco, MB WAY pela ifthenpay) só em euros.
-- Encomendas noutra moeda (ex.: dobras, STN) pagam-se por registo manual do prestador. A recusa acontece antes de qualquer pedido à ifthenpay.
create or replace function private.pedido_pagamento_so_euros()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if exists (select 1 from encomendas e where e.id = new.encomenda_id and coalesce(e.moeda, 'EUR') <> 'EUR') then
    raise exception 'O pagamento online só está disponível em euros. Combine o pagamento diretamente com o prestador.' using errcode = '22023';
  end if;
  return new;
end
$function$;
alter function private.pedido_pagamento_so_euros() owner to postgres;
revoke all on function private.pedido_pagamento_so_euros() from public, anon, authenticated;
drop trigger if exists so_euros on public.pedidos_pagamento;
create trigger so_euros before insert on public.pedidos_pagamento for each row execute function private.pedido_pagamento_so_euros();
