-- Notas R9 e R8 do Conselho ao PR 107 (16/12/2026).
-- R9: o numerário declarado no terreno que nunca chegou ao escritório pode ser ANULADO pelo financeiro, com motivo
--     (pendente → anulado). Sem isto, um pendente esquecido bloqueava para sempre o «em falta» e o 1.º pagamento.
-- R8: com o caminho anterior, todas as escritas de utilizadores em pagamentos passam a ser feitas por funções do servidor
--     (registar_pagamento, registar_reembolso, concluir_reembolso, registar_pagamento_terreno, confirmar_numerario_terreno,
--     anular_numerario_terreno). Sai a política pag_financeiro_editar e o UPDATE de anon/authenticated.
--     A app não fazia UPDATE direto em pagamentos (verificado no código a 16/12). Correções de referência e reconciliação
--     deixam de poder ser feitas pela API; se forem precisas, terão função própria.

create or replace function public.anular_numerario_terreno(p_pagamento uuid, p_motivo text)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare r pagamentos; e encomendas; v_motivo text := trim(coalesce(p_motivo, ''));
begin
  select * into r from pagamentos where id = p_pagamento;
  if r.id is null or not r.numerario_terreno or r.tipo = 'reembolso' then raise exception 'Pagamento de terreno não encontrado.' using errcode = '42501'; end if;
  e := private.pagamento_manual_autorizado(r.encomenda_id);
  select * into r from pagamentos where id = p_pagamento for update;
  if r.estado = 'anulado' then return jsonb_build_object('id', r.id, 'codigo', r.codigo, 'repetido', true, 'estado', private.pagamento_estado(e.id)); end if;
  if r.estado <> 'pendente' then raise exception 'Só se anula numerário do terreno ainda por confirmar.' using errcode = '22023'; end if;
  if length(v_motivo) < 8 then raise exception 'Indique o motivo da anulação (mínimo 8 caracteres).' using errcode = '22023'; end if;
  update pagamentos set estado = 'anulado', motivo_anulacao = left(v_motivo, 300) where id = r.id;
  return jsonb_build_object('id', r.id, 'codigo', r.codigo, 'repetido', false, 'estado', private.pagamento_estado(e.id));
end
$function$;
alter function public.anular_numerario_terreno(uuid, text) owner to postgres;
revoke all on function public.anular_numerario_terreno(uuid, text) from public, anon;
grant execute on function public.anular_numerario_terreno(uuid, text) to authenticated;

drop policy if exists pag_financeiro_editar on public.pagamentos;
revoke update on table public.pagamentos from anon, authenticated;
