-- Marcar a fatura mensal da comissão como paga (D3 / AUD-014; nota do Conselho ao PR 120).
-- A fatura é emitida à mão no programa de faturação e registada com registar_fatura_comissao. Quando o prestador paga:
--  marcar_fatura_comissao_paga(fatura, data, referência): só administradores da ELOLog (papel admin); só faturas de comissão
--  'emitida'; a data é obrigatória, não pode ser futura nem anterior ao 1.º dia do mês seguinte ao da comissão (o prestador
--  pode pagar antes de a fatura ser registada aqui); a referência do pagamento (ex.: transferência)
--  é obrigatória (≥ 3 caracteres). Passa a fatura a 'paga' e guarda paga_em e referencia_pagamento. Uma fatura paga já não se
--  anula aqui (anular_fatura_comissao recusa) e corrige-se com nota de crédito no programa de faturação.
--  Auditoria com a referência e aviso ao administrador e ao financeiro da empresa.
--  As faturas de subscrição não mudam (as colunas novas ficam vazias).

alter table public.faturas_plataforma add column if not exists paga_em date;
alter table public.faturas_plataforma add column if not exists referencia_pagamento text;
-- Coerência: uma fatura de comissão paga tem sempre data e referência do pagamento.
alter table public.faturas_plataforma drop constraint if exists faturas_comissao_paga_dados;
alter table public.faturas_plataforma add constraint faturas_comissao_paga_dados
  check (estado <> 'paga' or origem is distinct from 'comissao' or (paga_em is not null and referencia_pagamento is not null));

create or replace function public.marcar_fatura_comissao_paga(p_fatura uuid, p_data date, p_referencia text) returns jsonb
  language plpgsql security definer set search_path to 'public' as $$
declare v_ref text := trim(coalesce(p_referencia, '')); v_hoje date := (now() at time zone 'Europe/Lisbon')::date; f faturas_plataforma;
begin
  if not private.e_admin_plataforma_papel(array['admin']) then
    raise exception 'Só os administradores da ELOLog marcam faturas de comissão como pagas.' using errcode = '42501'; end if;
  if p_data is null then raise exception 'Indique a data do pagamento.' using errcode = '22023'; end if;
  if length(v_ref) < 3 then raise exception 'Indique a referência do pagamento (pelo menos 3 caracteres).' using errcode = '22023'; end if;
  if length(v_ref) > 120 then raise exception 'A referência do pagamento é demasiado longa (máximo 120 caracteres).' using errcode = '22023'; end if;
  select * into f from faturas_plataforma x where x.id = p_fatura for update;
  if f.id is null or f.origem is distinct from 'comissao' or f.tipo <> 'fatura' then
    raise exception 'Fatura de comissão não encontrada.' using errcode = 'P0002'; end if;
  if f.estado = 'paga' then raise exception 'Esta fatura já está paga.' using errcode = '22023'; end if;
  if f.estado <> 'emitida' then raise exception 'Uma fatura anulada não pode ser marcada como paga.' using errcode = '22023'; end if;
  if p_data > v_hoje then raise exception 'A data do pagamento não pode ser futura.' using errcode = '22023'; end if;
  if p_data < (date_trunc('month', f.periodo) + interval '1 month')::date then
    raise exception 'A data do pagamento não pode ser anterior a %, fim do mês da comissão.',
      to_char((date_trunc('month', f.periodo) + interval '1 month')::date, 'DD/MM/YYYY') using errcode = '22023'; end if;
  update faturas_plataforma set estado = 'paga', paga_em = p_data, referencia_pagamento = v_ref where id = f.id;
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, antes, depois, motivo)
    values (f.empresa_id, auth.uid(), 'plataforma', 'marcar_fatura_comissao_paga', 'faturas_plataforma', f.id::text,
            jsonb_build_object('numero', f.numero_fiscal, 'estado', f.estado, 'valor', f.valor, 'moeda', f.moeda, 'mes', f.periodo),
            jsonb_build_object('estado', 'paga', 'paga_em', p_data, 'referencia', v_ref), 'Pagamento recebido: ' || v_ref);
  insert into notificacoes (user_id, empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
  select u.id, f.empresa_id, 'fatura_comissao', 'Fatura da comissão paga · ' || to_char(f.periodo, 'MM/YYYY'),
         'Recebemos o pagamento da fatura ' || f.numero_fiscal || ' de ' || private.valor_pt(f.valor) || ' ' || f.moeda
           || ' em ' || to_char(p_data, 'DD/MM/YYYY') || '. Obrigado.', 'faturas_plataforma', f.id
    from funcionarios u where u.empresa_id = f.empresa_id and u.ativo and u.papel in ('financeiro', 'admin_empresa');
  return jsonb_build_object('fatura_id', f.id, 'numero', f.numero_fiscal, 'paga_em', p_data, 'valor', f.valor, 'moeda', f.moeda);
end $$;
alter function public.marcar_fatura_comissao_paga(uuid, date, text) owner to postgres;
revoke all on function public.marcar_fatura_comissao_paga(uuid, date, text) from public, anon;
grant execute on function public.marcar_fatura_comissao_paga(uuid, date, text) to authenticated;
