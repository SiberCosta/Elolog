-- Nota R7 do Conselho ao PR 106 (16/12/2026): o numerário de terreno declarado ('pendente') não entrava no «em falta»,
-- por isso o escritório podia registar o total por cima e o mesmo dinheiro contava duas vezes quando o pendente fosse confirmado.
--   1. private.numerario_pendente(encomenda): soma do numerário de terreno por confirmar.
--   2. registar_pagamento e registar_pagamento_terreno: o máximo passa a ser «em falta − numerário pendente», com frase clara.
--   3. numerario_terreno_pendente(encomenda) e confirmar_numerario_terreno(pagamento): o caminho do financeiro para passar o
--      numerário de pendente a pago (com INSERT fechado, a app não tinha forma de o fazer pelo servidor).
-- Só admin_empresa e financeiro (área financeira ativa), como nas outras funções de pagamento manual.

create or replace function private.numerario_pendente(p_encomenda uuid)
 returns numeric
 language sql
 stable
 security definer
 set search_path to 'public'
as $function$
  select coalesce(sum(valor), 0) from pagamentos
   where encomenda_id = p_encomenda and numerario_terreno and tipo <> 'reembolso' and estado = 'pendente'
$function$;
alter function private.numerario_pendente(uuid) owner to postgres;
revoke all on function private.numerario_pendente(uuid) from public, anon, authenticated;

create or replace function public.registar_pagamento(p_encomenda uuid, p_valor numeric, p_metodo text, p_referencia text default null, p_chave uuid default null)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare e encomendas; v_estado jsonb; v_falta numeric; v_pend numeric; v_valor numeric := round(coalesce(p_valor, 0), 2); r pagamentos;
begin
  e := private.pagamento_manual_autorizado(p_encomenda);
  if p_chave is not null then
    select * into r from pagamentos where empresa_id = e.empresa_id and chave_idempotencia = p_chave;
    if r.id is not null then return jsonb_build_object('id', r.id, 'codigo', r.codigo, 'repetido', true, 'estado', private.pagamento_estado(e.id)); end if;
  end if;
  v_estado := private.pagamento_estado(e.id);
  v_pend := private.numerario_pendente(e.id);
  v_falta := greatest(0, (v_estado ->> 'falta')::numeric - v_pend);
  if v_valor <= 0 then raise exception 'Indique o valor recebido.' using errcode = '22023'; end if;
  if v_valor > v_falta + 0.005 then
    if v_pend > 0 then
      raise exception 'Há % em numerário de terreno por confirmar. Confirme-o primeiro; pode registar até %.',
        to_char(v_pend, 'FM999999990.00'), to_char(v_falta, 'FM999999990.00') using errcode = '23514';
    end if;
    raise exception 'O valor não pode passar o que está em dívida (%).', to_char(v_falta, 'FM999999990.00') using errcode = '23514';
  end if;
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, moeda, estado, metodo, referencia, registado_por, pago_em, chave_idempotencia)
    values (e.empresa_id, e.id, e.cliente_id, case when v_valor < v_falta + v_pend - 0.005 then 'prestacao' else 'total' end::tipo_pagamento, v_valor,
            coalesce(e.moeda, 'EUR'), 'pago', nullif(trim(coalesce(p_metodo, '')), ''), nullif(trim(coalesce(p_referencia, '')), ''), auth.uid(), now(), p_chave)
    returning * into r;
  return jsonb_build_object('id', r.id, 'codigo', r.codigo, 'repetido', false, 'estado', private.pagamento_estado(e.id));
end
$function$;

create or replace function public.registar_pagamento_terreno(p_encomenda uuid, p_valor numeric default null, p_metodo text default 'Numerário',
                                                             p_referencia text default null, p_chave uuid default null)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare e encomendas; escritorio boolean; v_estado jsonb; v_falta numeric; v_pend numeric; v_valor numeric; v_metodo text := nullif(trim(coalesce(p_metodo, '')), '');
        v_ref text := nullif(trim(coalesce(p_referencia, '')), ''); r pagamentos;
begin
  select * into e from encomendas where id = p_encomenda for update;
  if e.id is null or e.empresa_id is distinct from private.minha_empresa() then
    raise exception 'Encomenda não encontrada.' using errcode = '42501';
  end if;
  escritorio := private.papel_em(array['admin_empresa', 'financeiro']) and private.area_ativa('fin');
  if not escritorio and not (private.papel_em(array['operador_terreno']) and private.tem_permissao('confirm_field_prepayment')) then
    raise exception 'Sem permissão para registar pagamentos no terreno.' using errcode = '42501';
  end if;
  if p_chave is not null then
    select * into r from pagamentos where empresa_id = e.empresa_id and chave_idempotencia = p_chave;
    if r.id is not null then return jsonb_build_object('id', r.id, 'codigo', r.codigo, 'repetido', true, 'estado', r.estado, 'valor', r.valor); end if;
  end if;
  v_estado := private.pagamento_estado(e.id);
  v_pend := private.numerario_pendente(e.id);
  v_falta := greatest(0, (v_estado ->> 'falta')::numeric - v_pend);
  v_valor := round(coalesce(p_valor, v_falta), 2);
  if v_valor <= 0 or v_valor > v_falta + 0.005 then
    if v_pend > 0 then
      raise exception 'Há % em numerário de terreno por confirmar. Pode registar até %.',
        to_char(v_pend, 'FM999999990.00'), to_char(v_falta, 'FM999999990.00') using errcode = '23514';
    end if;
    raise exception 'O valor tem de estar entre 0,01 e o que falta pagar (%).', to_char(v_falta, 'FM999999990.00') using errcode = '23514';
  end if;
  if v_metodo is null then v_metodo := 'Numerário'; end if;
  if lower(v_metodo) not like 'numer%' and v_ref is null then
    raise exception 'Indique a referência da transação.' using errcode = '22023';
  end if;
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, moeda, estado, metodo, referencia, numerario_terreno, registado_por, pago_em, chave_idempotencia)
    values (e.empresa_id, e.id, e.cliente_id, case when v_valor < v_falta + v_pend - 0.005 then 'prestacao' else 'total' end::tipo_pagamento, v_valor,
            coalesce(e.moeda, 'EUR'), case when escritorio then 'pago' else 'pendente' end::estado_pagamento, v_metodo, v_ref, true, auth.uid(),
            case when escritorio then now() end, p_chave)
    returning * into r;
  return jsonb_build_object('id', r.id, 'codigo', r.codigo, 'repetido', false, 'estado', r.estado, 'valor', r.valor);
end
$function$;

-- lista do numerário de terreno por confirmar de uma encomenda (para o ecrã «Registar recebimento»)
create or replace function public.numerario_terreno_pendente(p_encomenda uuid)
 returns table (id uuid, codigo text, valor numeric, moeda character, metodo text, referencia text, registado_por uuid, created_at timestamptz)
 language plpgsql
 stable
 security definer
 set search_path to 'public'
as $function$
begin
  if not exists (select 1 from encomendas e where e.id = p_encomenda and e.empresa_id = private.minha_empresa())
     or not private.papel_em(array['admin_empresa', 'financeiro']) or not private.area_ativa('fin') then
    raise exception 'Sem permissão.' using errcode = '42501';
  end if;
  return query select p.id, p.codigo, p.valor, p.moeda, p.metodo, p.referencia, p.registado_por, p.created_at from pagamentos p
    where p.encomenda_id = p_encomenda and p.numerario_terreno and p.tipo <> 'reembolso' and p.estado = 'pendente' order by p.created_at;
end
$function$;
alter function public.numerario_terreno_pendente(uuid) owner to postgres;
revoke all on function public.numerario_terreno_pendente(uuid) from public, anon;
grant execute on function public.numerario_terreno_pendente(uuid) to authenticated;

-- o financeiro confirma que recebeu o numerário declarado no terreno: pendente → pago (repetir não faz nada de novo)
create or replace function public.confirmar_numerario_terreno(p_pagamento uuid, p_referencia text default null)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare r pagamentos; e encomendas;
begin
  select * into r from pagamentos where id = p_pagamento;
  if r.id is null or not r.numerario_terreno or r.tipo = 'reembolso' then raise exception 'Pagamento de terreno não encontrado.' using errcode = '42501'; end if;
  e := private.pagamento_manual_autorizado(r.encomenda_id);
  select * into r from pagamentos where id = p_pagamento for update;
  if r.estado = 'pago' then return jsonb_build_object('id', r.id, 'codigo', r.codigo, 'repetido', true, 'estado', private.pagamento_estado(e.id)); end if;
  if r.estado <> 'pendente' then raise exception 'Este pagamento não está por confirmar.' using errcode = '22023'; end if;
  update pagamentos set estado = 'pago', pago_em = now(), referencia = coalesce(nullif(trim(coalesce(p_referencia, '')), ''), referencia)
   where id = r.id;
  return jsonb_build_object('id', r.id, 'codigo', r.codigo, 'repetido', false, 'estado', private.pagamento_estado(e.id));
end
$function$;
alter function public.confirmar_numerario_terreno(uuid, text) owner to postgres;
revoke all on function public.confirmar_numerario_terreno(uuid, text) from public, anon;
grant execute on function public.confirmar_numerario_terreno(uuid, text) to authenticated;
