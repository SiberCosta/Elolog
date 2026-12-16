-- Auditoria de 16/12/2026, recomendação R6 do Conselho ao PR 103 (resto do AUD-005).
-- Um pagamento concluído (estado 'pago') já não muda de estado, valor, tipo, moeda, empresa nem encomenda.
-- Antes, um UPDATE direto podia passar uma linha 'pago' a 'anulado' ou 'pendente' sem estorno da comissão
-- (o gatilho de comissão só reage à passagem para 'pago'). A forma de desfazer um pagamento é registar um reembolso,
-- que já estorna a comissão (20261209600000) e tem limite e bloqueio (20261216200000).
-- Continua possível alterar referência, reconciliação, cliente_id (sincronização com a encomenda) e notas.
-- A aplicação não faz UPDATE em pagamentos; nenhuma função do servidor muda uma linha 'pago' nestes campos.

create or replace function private.pagamento_pago_imutavel()
 returns trigger
 language plpgsql
 set search_path to 'public'
as $function$
begin
  if old.estado = 'pago' and (new.estado, new.valor, new.tipo, new.moeda, new.empresa_id, new.encomenda_id)
       is distinct from (old.estado, old.valor, old.tipo, old.moeda, old.empresa_id, old.encomenda_id) then
    raise exception 'Um pagamento concluído não se altera nem se anula. Para devolver dinheiro, registe um reembolso.'
      using errcode = '42501';
  end if;
  return new;
end
$function$;
revoke all on function private.pagamento_pago_imutavel() from public;

drop trigger if exists pagamento_pago_imutavel on public.pagamentos;
create trigger pagamento_pago_imutavel before update of estado, valor, tipo, moeda, empresa_id, encomenda_id on public.pagamentos
  for each row execute function private.pagamento_pago_imutavel();
