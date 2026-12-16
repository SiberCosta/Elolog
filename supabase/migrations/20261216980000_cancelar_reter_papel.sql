-- Decisão do Siber (16/12, 22:22; nota C2 do Conselho ao PR 112): reter mais de 0 € ao cancelar exige o papel administrador da
-- empresa ou financeiro. Os outros papéis com a transição para 'cancelada' (operador) cancelam só com devolução total.
-- cancelar_encomenda = corpo da 20261216960000 com essa verificação a mais.

create or replace function public.cancelar_encomenda(p_encomenda uuid, p_motivo text, p_retido numeric default 0, p_documentos uuid[] default null)
  returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare e encomendas; v_pago numeric; v_pend numeric; v_devolver numeric; v_retido numeric := round(coalesce(p_retido, 0), 2);
        v_reemb uuid; v_metodo text; v_txt text;
begin
  select * into e from encomendas where id = p_encomenda for update;
  if e.id is null then raise exception 'Encomenda inexistente.'; end if;
  if private.minha_empresa() is distinct from e.empresa_id then raise exception 'Sem permissão para esta encomenda (inicie a sessão da empresa).' using errcode = '42501'; end if;
  if e.estado = 'cancelada' then raise exception 'A encomenda já está cancelada.' using errcode = '22023'; end if;
  if length(trim(coalesce(p_motivo, ''))) < 5 then raise exception 'Indique o motivo do cancelamento (o cliente vê esta observação).' using errcode = '22023'; end if;
  if private.numerario_pendente(e.id) > 0 then
    raise exception 'Há % € em numerário de terreno por confirmar. Confirme-o ou anule-o antes de cancelar.', private.valor_pt(private.numerario_pendente(e.id)) using errcode = '22023'; end if;
  select coalesce(sum(case when tipo = 'reembolso' then -valor else valor end), 0) into v_pago from pagamentos where encomenda_id = e.id and estado = 'pago';
  select coalesce(sum(valor), 0) into v_pend from pagamentos where encomenda_id = e.id and tipo = 'reembolso' and estado in ('pendente', 'parcial');
  v_pago := greatest(round(v_pago - v_pend, 2), 0);                       -- o que ainda está com o prestador e não tem devolução marcada
  if v_retido < 0 then raise exception 'O valor retido não pode ser negativo.' using errcode = '22023'; end if;
  if v_retido > 0 and not private.papel_em(array['admin_empresa', 'financeiro']) then
    raise exception 'Só o administrador da empresa ou o financeiro podem reter parte do valor pago. Cancele com devolução total ou peça-lhes.' using errcode = '42501'; end if;
  if v_retido > v_pago + 0.005 then
    raise exception 'O valor retido (% €) não pode passar o que o cliente pagou (% €).', private.valor_pt(v_retido), private.valor_pt(v_pago) using errcode = '22023'; end if;
  v_devolver := round(v_pago - v_retido, 2);

  v_txt := trim(p_motivo) || case when v_pago > 0 then ' · Pago: ' || private.valor_pt(v_pago) || ' €; retido: ' || private.valor_pt(v_retido)
             || ' €; a devolver: ' || private.valor_pt(v_devolver) || ' €.' else '' end;
  perform set_config('elolog.cancelar', 'sim', true);
  perform public.avancar_encomenda(e.id, 'cancelada', v_txt, p_documentos, null);
  perform set_config('elolog.cancelar', '', true);

  if v_devolver > 0.009 then
    select pg.metodo into v_metodo from pagamentos pg where pg.encomenda_id = e.id and pg.estado = 'pago' and pg.tipo <> 'reembolso' order by pg.pago_em desc nulls last limit 1;
    insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, moeda, estado, metodo, referencia)
      values (e.empresa_id, e.id, e.cliente_id, 'reembolso', v_devolver, coalesce(e.moeda, 'EUR'), 'pendente', v_metodo, 'Cancelamento de ' || e.codigo)
      returning id into v_reemb;
  end if;
  update trabalhos_terreno set estado = 'cancelada', notas = coalesce(notas || ' · ', '') || 'Encomenda cancelada', updated_at = now()
   where encomenda_id = e.id and estado in ('planeada', 'em_curso');
  update pedidos_pagamento set estado = 'expirado', updated_at = now() where encomenda_id = e.id and estado = 'pendente';

  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, antes, depois, motivo)
    values (e.empresa_id, auth.uid(), private.meu_papel()::text, 'cancelar_encomenda', 'encomendas', e.id::text,
            jsonb_build_object('estado', e.estado, 'pago', v_pago),
            jsonb_build_object('estado', 'cancelada', 'retido', v_retido, 'a_devolver', v_devolver, 'reembolso_id', v_reemb), trim(p_motivo));
  if v_pago > 0 then
    insert into notificacoes (user_id, empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    select f.id, e.empresa_id, 'encomenda_cancelada', 'Encomenda cancelada · ' || e.codigo,
           'O cliente pagou ' || private.valor_pt(v_pago) || ' €. Retido: ' || private.valor_pt(v_retido) || ' €.'
             || case when v_devolver > 0.009 then ' Ficou ' || private.valor_pt(v_devolver) || ' € como reembolso pendente: conclua-o em Pagamentos.' else '' end,
           'encomendas', e.id
      from funcionarios f where f.empresa_id = e.empresa_id and f.ativo and f.papel in ('financeiro', 'admin_empresa');
  end if;
  if e.cliente_id is not null and v_pago > 0 then
    insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
      values (e.cliente_id, 'encomenda_cancelada', 'A encomenda ' || e.codigo || ' foi cancelada',
              case when v_devolver > 0.009 then 'Vai ser devolvido ' || private.valor_pt(v_devolver) || ' €' || case when v_retido > 0 then ' (o prestador reteve ' || private.valor_pt(v_retido) || ' €)' else '' end || '.'
                   else 'O prestador reteve o valor pago (' || private.valor_pt(v_retido) || ' €).' end || ' Motivo: ' || left(trim(p_motivo), 200),
              'encomendas', e.id);
  end if;
  return jsonb_build_object('codigo', e.codigo, 'pago', v_pago, 'retido', v_retido, 'a_devolver', v_devolver, 'reembolso_id', v_reemb);
end $$;
alter function public.cancelar_encomenda(uuid, text, numeric, uuid[]) owner to postgres;
revoke all on function public.cancelar_encomenda(uuid, text, numeric, uuid[]) from public, anon;
grant execute on function public.cancelar_encomenda(uuid, text, numeric, uuid[]) to authenticated;
