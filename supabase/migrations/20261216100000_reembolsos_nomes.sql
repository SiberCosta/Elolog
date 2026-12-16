-- Auditoria de 16/12/2026 (fase 1, P0). Duas correções no servidor, sem mudar regras de negócio aprovadas.
--
-- AUD-002 · Reembolsos: o ecrã «Registar reembolso» gravava estado 'reembolsado', mas o contrato de pagamentos
--   (20261209000000_pagamento_estado) só conta linhas com estado 'pago' (reembolso concluído = tipo 'reembolso' + estado 'pago').
--   O reembolso ficava fora do total pago, do portão de Expedição e do estorno da comissão.
--   O ecrã passa a gravar 'pago'; este gatilho garante o mesmo para versões antigas da aplicação ainda em cache.
--   Na produção (16/12) não há nenhuma linha afetada: 0 pagamentos com estado 'reembolsado'.
--
-- AUD-001 · Nomes: clientes, funcionários e empresas recusam '<', '>', '`' e caracteres de controlo, e mais de 200 caracteres.
--   Plicas e aspas continuam permitidas (D'Almeida). Defesa no servidor; a correção principal é no ecrã (jsArg).
--   Na produção (16/12) nenhum nome viola esta regra (máximo 19 caracteres).

create or replace function private.pagamento_reembolso_estado()
 returns trigger
 language plpgsql
 set search_path to 'public'
as $function$
begin
  if new.tipo = 'reembolso' and new.estado = 'reembolsado' then new.estado := 'pago'; end if;
  return new;
end
$function$;

drop trigger if exists pagamento_reembolso_estado on public.pagamentos;
create trigger pagamento_reembolso_estado before insert or update of estado, tipo on public.pagamentos
  for each row execute function private.pagamento_reembolso_estado();

alter table public.clientes drop constraint if exists clientes_nome_seguro;
alter table public.clientes add constraint clientes_nome_seguro
  check (char_length(nome) <= 200 and nome !~ '[<>`[:cntrl:]]') not valid;
alter table public.clientes validate constraint clientes_nome_seguro;

alter table public.funcionarios drop constraint if exists funcionarios_nome_seguro;
alter table public.funcionarios add constraint funcionarios_nome_seguro
  check (char_length(nome) <= 200 and nome !~ '[<>`[:cntrl:]]') not valid;
alter table public.funcionarios validate constraint funcionarios_nome_seguro;

alter table public.empresas drop constraint if exists empresas_nome_seguro;
alter table public.empresas add constraint empresas_nome_seguro
  check (char_length(nome) <= 200 and nome !~ '[<>`[:cntrl:]]') not valid;
alter table public.empresas validate constraint empresas_nome_seguro;
