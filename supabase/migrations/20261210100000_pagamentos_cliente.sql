-- O cliente de um pagamento é sempre o cliente da encomenda (Conselho 10/12/2026: APROVADO COM CORREÇÕES 7,8, correções 1–3).
-- Antes: os pagamentos registados pelo prestador (ecrã) não preenchiam cliente_id, e a política pag_cliente_ver nunca os devolvia;
-- e um prestador podia gravar o cliente_id de outra pessoa, que passava a ver a linha.
--  1. private.pagamento_cliente (BEFORE INSERT OR UPDATE OF encomenda_id, cliente_id): IMPÕE cliente_id := encomendas.cliente_id,
--     seja qual for o valor enviado.
--  2. private.encomenda_cliente_pagamentos (AFTER UPDATE OF cliente_id em encomendas): quando a encomenda ganha (ou muda de) cliente,
--     os pagamentos dela acompanham. SECURITY DEFINER porque quem liga a encomenda a uma conta pode não poder escrever em pagamentos.
--  3. Acerto das linhas existentes (em 10/12 na produção: 0 linhas, as 2 encomendas com pagamentos ainda não têm cliente).
-- Contrato do cliente: continua a ser public.pagamento_resumo. A política pag_cliente_ver dá acesso à linha inteira (inclui registado_por,
-- reconciliado, reconciliado_por, motivo_anulacao, numerario_terreno), por isso serve a integridade e não é um contrato de ecrã.
create or replace function private.pagamento_cliente() returns trigger language plpgsql security definer set search_path = public as $$
begin
  new.cliente_id := (select e.cliente_id from encomendas e where e.id = new.encomenda_id);
  return new;
end $$;
revoke all on function private.pagamento_cliente() from public;
drop trigger if exists pagamento_cliente on public.pagamentos;
create trigger pagamento_cliente before insert or update of encomenda_id, cliente_id on public.pagamentos
  for each row execute function private.pagamento_cliente();

create or replace function private.encomenda_cliente_pagamentos() returns trigger language plpgsql security definer set search_path = public as $$
begin
  update pagamentos set cliente_id = new.cliente_id where encomenda_id = new.id and cliente_id is distinct from new.cliente_id;
  return null;
end $$;
revoke all on function private.encomenda_cliente_pagamentos() from public;
drop trigger if exists encomenda_cliente_pagamentos on public.encomendas;
create trigger encomenda_cliente_pagamentos after update of cliente_id on public.encomendas
  for each row when (old.cliente_id is distinct from new.cliente_id) execute function private.encomenda_cliente_pagamentos();

update public.pagamentos p set cliente_id = e.cliente_id from public.encomendas e
 where e.id = p.encomenda_id and p.cliente_id is distinct from e.cliente_id;
