-- Anular a fatura mensal da comissão (recomendação 4 do Conselho ao PR 118; D3 / AUD-014).
-- A fatura é emitida à mão no programa de faturação. Se tiver um erro, anula-se lá (nota de crédito) e aqui:
--  anular_fatura_comissao(fatura, motivo): só administradores da ELOLog (papel admin), motivo obrigatório (≥ 5 caracteres),
--  só faturas de comissão 'emitida' (uma fatura já 'paga' não se anula aqui). Passa a fatura a 'anulada' e desliga-lhe os
--  lançamentos (fatura_id a null), que voltam a «Por emitir» e entram na fatura seguinte que for registada. O número anulado
--  continua guardado e não se reutiliza. Auditoria com o motivo e aviso ao administrador e ao financeiro da empresa.
--  private.so_acrescentar: além de preencher fatura_id uma vez, permite limpá-lo só quando a fatura ligada já está 'anulada'.
--  Faturas de comissão deixam de poder ser criadas, alteradas ou apagadas diretamente pela API (só pelas duas funções).

create or replace function private.so_acrescentar() returns trigger language plpgsql set search_path to '' as $$
begin
  -- comissao_lancamentos: fatura_id preenche-se uma vez (faturação) e só se limpa se essa fatura foi anulada; tudo o resto é imutável.
  -- (por jsonb: o PL/pgSQL não garante curto-circuito e regras_comissao_eventos/condicoes_pagamento não têm fatura_id)
  if tg_op = 'UPDATE' and tg_table_name = 'comissao_lancamentos' and (to_jsonb(new) - 'fatura_id') = (to_jsonb(old) - 'fatura_id') then
    if to_jsonb(old) ->> 'fatura_id' is null and to_jsonb(new) ->> 'fatura_id' is not null then
      return new;
    end if;
    if to_jsonb(old) ->> 'fatura_id' is not null and to_jsonb(new) ->> 'fatura_id' is null
       and exists (select 1 from public.faturas_plataforma f where f.id = (to_jsonb(old) ->> 'fatura_id')::uuid and f.estado = 'anulada') then
      return new;
    end if;
  end if;
  raise exception 'Registo só de acrescentar (%): não se altera nem apaga.', tg_table_name using errcode = '42501';
end $$;
alter function private.so_acrescentar() owner to postgres;

-- Faturas de comissão só pelas funções (que correm como dono e não passam pelas políticas).
drop policy if exists faturas_admin_inserir on public.faturas_plataforma;
create policy faturas_admin_inserir on public.faturas_plataforma for insert to authenticated
  with check (private.e_admin_plataforma_papel(array['admin']) and origem is distinct from 'comissao');
drop policy if exists faturas_admin_alterar on public.faturas_plataforma;
create policy faturas_admin_alterar on public.faturas_plataforma for update to authenticated
  using (private.e_admin_plataforma_papel(array['admin']) and origem is distinct from 'comissao')
  with check (private.e_admin_plataforma_papel(array['admin']) and origem is distinct from 'comissao');
drop policy if exists faturas_admin_apagar on public.faturas_plataforma;
create policy faturas_admin_apagar on public.faturas_plataforma for delete to authenticated
  using (private.e_admin_plataforma_papel(array['admin']) and origem is distinct from 'comissao');

create or replace function public.anular_fatura_comissao(p_fatura uuid, p_motivo text) returns jsonb
  language plpgsql security definer set search_path to 'public' as $$
declare v_mot text := trim(coalesce(p_motivo, '')); f faturas_plataforma; v_n int;
begin
  if not private.e_admin_plataforma_papel(array['admin']) then
    raise exception 'Só os administradores da ELOLog anulam faturas de comissão.' using errcode = '42501'; end if;
  if length(v_mot) < 5 then raise exception 'Indique o motivo da anulação (pelo menos 5 caracteres).' using errcode = '22023'; end if;
  select * into f from faturas_plataforma x where x.id = p_fatura for update;
  if f.id is null or f.origem is distinct from 'comissao' or f.tipo <> 'fatura' then
    raise exception 'Fatura de comissão não encontrada.' using errcode = 'P0002'; end if;
  if f.estado = 'anulada' then raise exception 'Esta fatura já está anulada.' using errcode = '22023'; end if;
  if f.estado <> 'emitida' then
    raise exception 'A fatura já está paga: corrija com uma nota de crédito no programa de faturação.' using errcode = '22023'; end if;
  update faturas_plataforma set estado = 'anulada' where id = f.id;
  update comissao_lancamentos l set fatura_id = null where l.fatura_id = f.id;
  get diagnostics v_n = row_count;
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, antes, depois, motivo)
    values (f.empresa_id, auth.uid(), 'plataforma', 'anular_fatura_comissao', 'faturas_plataforma', f.id::text,
            jsonb_build_object('numero', f.numero_fiscal, 'estado', f.estado, 'valor', f.valor, 'moeda', f.moeda, 'mes', f.periodo),
            jsonb_build_object('estado', 'anulada', 'lancamentos_libertados', v_n), v_mot);
  insert into notificacoes (user_id, empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
  select u.id, f.empresa_id, 'fatura_comissao', 'Fatura da comissão anulada · ' || to_char(f.periodo, 'MM/YYYY'),
         'A fatura ' || f.numero_fiscal || ' de ' || private.valor_pt(f.valor) || ' ' || f.moeda || ' foi anulada: ' || v_mot
           || '. A comissão volta a ser faturada numa fatura nova.', 'faturas_plataforma', f.id
    from funcionarios u where u.empresa_id = f.empresa_id and u.ativo and u.papel in ('financeiro', 'admin_empresa');
  return jsonb_build_object('fatura_id', f.id, 'numero', f.numero_fiscal, 'lancamentos', v_n);
end $$;
alter function public.anular_fatura_comissao(uuid, text) owner to postgres;
revoke all on function public.anular_fatura_comissao(uuid, text) from public, anon;
grant execute on function public.anular_fatura_comissao(uuid, text) to authenticated;
