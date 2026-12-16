-- Auditoria de 16/12/2026, nota N3 do Conselho ao PR 105: os pagamentos deixam de poder ser criados por INSERT direto.
-- O último caminho que ainda escrevia direto na tabela era o numerário de terreno (app/prestador/extras-servidor.js).
-- Passa a ter função própria, com as MESMAS regras das duas políticas que saem (pag_financeiro_criar e pag_terreno_criar):
--   admin_empresa / financeiro (área financeira ativa) → fica 'pago' (o escritório recebeu o dinheiro);
--   operador_terreno com a permissão confirm_field_prepayment → fica 'pendente' até o financeiro confirmar
--   (só conta como 1.º pagamento depois de confirmado — decisão do Siber de 16/12 17:41).
-- Acrescenta o que o ecrã já fazia e o servidor não verificava: valor > 0 e ≤ em falta, moeda da encomenda,
-- referência obrigatória quando o método não é numerário, bloqueio da encomenda (FOR UPDATE) e chave de idempotência.
-- Pagamentos online continuam a entrar pelo serviço de pagamentos (service_role), que não depende destas políticas.

create or replace function public.registar_pagamento_terreno(p_encomenda uuid, p_valor numeric default null, p_metodo text default 'Numerário',
                                                             p_referencia text default null, p_chave uuid default null)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare e encomendas; escritorio boolean; v_estado jsonb; v_falta numeric; v_valor numeric; v_metodo text := nullif(trim(coalesce(p_metodo, '')), '');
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
  v_falta := (v_estado ->> 'falta')::numeric;
  v_valor := round(coalesce(p_valor, v_falta), 2);
  if v_valor <= 0 or v_valor > v_falta + 0.005 then
    raise exception 'O valor tem de estar entre 0,01 e o que falta pagar (%).', to_char(v_falta, 'FM999999990.00') using errcode = '23514';
  end if;
  if v_metodo is null then v_metodo := 'Numerário'; end if;
  if lower(v_metodo) not like 'numer%' and v_ref is null then
    raise exception 'Indique a referência da transação.' using errcode = '22023';
  end if;
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, moeda, estado, metodo, referencia, numerario_terreno, registado_por, pago_em, chave_idempotencia)
    values (e.empresa_id, e.id, e.cliente_id, case when v_valor < v_falta - 0.005 then 'prestacao' else 'total' end::tipo_pagamento, v_valor,
            coalesce(e.moeda, 'EUR'), case when escritorio then 'pago' else 'pendente' end::estado_pagamento, v_metodo, v_ref, true, auth.uid(),
            case when escritorio then now() end, p_chave)
    returning * into r;
  return jsonb_build_object('id', r.id, 'codigo', r.codigo, 'repetido', false, 'estado', r.estado, 'valor', r.valor);
end
$function$;
alter function public.registar_pagamento_terreno(uuid, numeric, text, text, uuid) owner to postgres;
revoke all on function public.registar_pagamento_terreno(uuid, numeric, text, text, uuid) from public, anon;
grant execute on function public.registar_pagamento_terreno(uuid, numeric, text, text, uuid) to authenticated;

drop policy if exists pag_financeiro_criar on public.pagamentos;
drop policy if exists pag_terreno_criar on public.pagamentos;
revoke insert on table public.pagamentos from anon, authenticated;
