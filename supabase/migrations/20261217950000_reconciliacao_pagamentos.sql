-- AUD-082 (auditoria 17/12): reconciliação de pagamentos dentro da plataforma.
-- Antes: as colunas pagamentos.reconciliado* existiam mas nenhuma função as preenchia (e, desde 16/12, os utilizadores
-- não fazem UPDATE em pagamentos). Não havia prova de conferência nem relatório recebido × comissão × faturado.
-- Agora:
--  1. pagamentos ganha extrato_referencia e extrato_data (a linha do extrato do banco/ifthenpay que confirma o movimento)
--     e um CHECK: reconciliado = true exige quem, quando, referência e data do extrato.
--  2. reconciliar_pagamento(pagamento, referência do extrato, data do extrato): só admin da empresa ou financeiro
--     (área financeira ativa), só movimentos concluídos ('pago', incluindo reembolsos pagos), uma só vez, data do extrato
--     não futura e não anterior ao dia do pagamento (−1 dia de tolerância para fusos). Fica registado em auditoria.
--     Não altera valor, estado, método nem a referência original do pagamento.
--  3. reconciliacao_mensal(mês, empresa): por moeda, o recebido, o reembolsado, o líquido, quantos movimentos estão
--     reconciliados, e a comissão da ELOLog do mês (devida, faturada, paga). A empresa vê a sua; a administração da
--     ELOLog (admin/operador) indica a empresa.
-- Sem ecrã nesta migração (fica para o PR seguinte); sem mudança nos cálculos de pagamentos nem de comissões.

alter table public.pagamentos add column if not exists extrato_referencia text, add column if not exists extrato_data date;
alter table public.pagamentos add constraint pagamentos_reconciliado_dados check (
  not reconciliado or (reconciliado_por is not null and reconciliado_em is not null
                       and length(trim(coalesce(extrato_referencia, ''))) between 3 and 120 and extrato_data is not null));

create function public.reconciliar_pagamento(p_pagamento uuid, p_referencia text, p_data date)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare p pagamentos; v_ref text := trim(coalesce(p_referencia, '')); v_hoje date := (now() at time zone 'Europe/Lisbon')::date;
begin
  select * into p from pagamentos where id = p_pagamento for update;
  if p.id is null or p.empresa_id is distinct from private.minha_empresa() then
    raise exception 'Pagamento não encontrado.' using errcode = '42501'; end if;
  if not private.papel_em(array['admin_empresa', 'financeiro']) or not private.area_ativa('fin') then
    raise exception 'Só o administrador da empresa ou o financeiro reconciliam pagamentos.' using errcode = '42501'; end if;
  if p.estado <> 'pago' then raise exception 'Só se reconciliam movimentos concluídos.' using errcode = '22023'; end if;
  if p.reconciliado then raise exception 'Este movimento já está reconciliado.' using errcode = '22023'; end if;
  if length(v_ref) < 3 then raise exception 'Indique a referência do extrato (pelo menos 3 caracteres).' using errcode = '22023'; end if;
  if length(v_ref) > 120 then raise exception 'A referência do extrato é demasiado longa (máximo 120 caracteres).' using errcode = '22023'; end if;
  if p_data is null then raise exception 'Indique a data do extrato.' using errcode = '22023'; end if;
  if p_data > v_hoje then raise exception 'A data do extrato não pode ser futura.' using errcode = '22023'; end if;
  if p_data < (coalesce(p.pago_em, p.created_at) at time zone 'Europe/Lisbon')::date - 1 then
    raise exception 'A data do extrato não pode ser anterior ao pagamento (%).',
      to_char((coalesce(p.pago_em, p.created_at) at time zone 'Europe/Lisbon')::date, 'DD/MM/YYYY') using errcode = '22023'; end if;
  update pagamentos set reconciliado = true, reconciliado_por = auth.uid(), reconciliado_em = now(),
         extrato_referencia = v_ref, extrato_data = p_data
   where id = p.id;
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, antes, depois, motivo)
    values (p.empresa_id, auth.uid(), private.meu_papel()::text, 'reconciliar_pagamento', 'pagamentos', p.id::text,
            jsonb_build_object('codigo', p.codigo, 'tipo', p.tipo, 'valor', p.valor, 'moeda', p.moeda, 'referencia', p.referencia, 'reconciliado', false),
            jsonb_build_object('reconciliado', true, 'extrato_referencia', v_ref, 'extrato_data', p_data),
            'Conferido com o extrato: ' || v_ref);
  return jsonb_build_object('id', p.id, 'codigo', p.codigo, 'reconciliado', true, 'extrato_referencia', v_ref, 'extrato_data', p_data);
end $function$;
alter function public.reconciliar_pagamento(uuid, text, date) owner to postgres;
revoke all on function public.reconciliar_pagamento(uuid, text, date) from public, anon;
grant execute on function public.reconciliar_pagamento(uuid, text, date) to authenticated, service_role;

create function public.reconciliacao_mensal(p_mes date, p_empresa uuid default null)
 returns jsonb
 language plpgsql
 stable
 security definer
 set search_path to 'public'
as $function$
declare mes date := date_trunc('month', coalesce(p_mes, current_date))::date; v_emp uuid;
  ini timestamptz; fim timestamptz;
begin
  if p_empresa is null then
    v_emp := private.minha_empresa();
    if v_emp is null or not private.papel_em(array['admin_empresa', 'financeiro']) or not private.area_ativa('fin') then
      raise exception 'Só o administrador da empresa ou o financeiro veem a reconciliação.' using errcode = '42501'; end if;
  else
    if not private.plataforma_admin_operador() then raise exception 'Sem permissão para ver a reconciliação de outra empresa.' using errcode = '42501'; end if;
    v_emp := p_empresa;
  end if;
  ini := mes::timestamp at time zone 'Europe/Lisbon';
  fim := (mes + interval '1 month')::timestamp at time zone 'Europe/Lisbon';
  return jsonb_build_object('mes', mes, 'empresa_id', v_emp,
    'moedas', (select coalesce(jsonb_agg(jsonb_build_object(
        'moeda', m.moeda,
        'recebido', coalesce(pg.recebido, 0), 'reembolsado', coalesce(pg.reembolsado, 0),
        'liquido', coalesce(pg.recebido, 0) - coalesce(pg.reembolsado, 0),
        'movimentos', coalesce(pg.n, 0), 'reconciliados', coalesce(pg.n_rec, 0), 'por_reconciliar', coalesce(pg.n, 0) - coalesce(pg.n_rec, 0),
        'valor_por_reconciliar', coalesce(pg.v_por_rec, 0),
        'comissao_devida', coalesce(cl.devida, 0), 'comissao_faturada', coalesce(cl.faturada, 0), 'comissao_paga', coalesce(cl.paga, 0),
        'comissao_por_faturar', coalesce(cl.devida, 0) - coalesce(cl.faturada, 0)) order by m.moeda), '[]'::jsonb)
      from (select distinct moeda::text moeda from pagamentos where empresa_id = v_emp and estado = 'pago' and coalesce(pago_em, created_at) >= ini and coalesce(pago_em, created_at) < fim
            union select distinct moeda::text from comissao_lancamentos where empresa_id = v_emp and mes_referencia = mes) m
      left join (select moeda::text moeda,
                        sum(valor) filter (where tipo <> 'reembolso') recebido, sum(valor) filter (where tipo = 'reembolso') reembolsado,
                        count(*) n, count(*) filter (where reconciliado) n_rec, sum(valor) filter (where not reconciliado) v_por_rec
                   from pagamentos where empresa_id = v_emp and estado = 'pago' and coalesce(pago_em, created_at) >= ini and coalesce(pago_em, created_at) < fim
                  group by 1) pg on pg.moeda = m.moeda
      left join (select l.moeda::text moeda, sum(l.valor) devida,
                        sum(l.valor) filter (where f.estado in ('emitida', 'paga')) faturada, sum(l.valor) filter (where f.estado = 'paga') paga
                   from comissao_lancamentos l left join faturas_plataforma f on f.id = l.fatura_id
                  where l.empresa_id = v_emp and l.mes_referencia = mes group by 1) cl on cl.moeda = m.moeda));
end $function$;
alter function public.reconciliacao_mensal(date, uuid) owner to postgres;
revoke all on function public.reconciliacao_mensal(date, uuid) from public, anon;
grant execute on function public.reconciliacao_mensal(date, uuid) to authenticated, service_role;
