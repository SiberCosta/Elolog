-- Auditoria 16/12: AUD-023 (parte) e nota C3 do Conselho ao PR 112. Uma encomenda cancelada não aceita pagamentos novos.
--  1. pedidos_pagamento: não se cria um pedido de pagamento online (Multibanco, MB WAY) para uma encomenda cancelada.
--  2. pagamentos: um utilizador não regista pagamentos (escritório ou terreno) numa encomenda cancelada. Os reembolsos continuam.
--  3. Se, mesmo assim, entrar dinheiro de um pedido feito antes do cancelamento (aviso da ifthenpay, sem utilizador), o
--     pagamento fica registado (o dinheiro entrou) e o servidor cria logo um reembolso pendente do mesmo valor e avisa o
--     financeiro e o administrador da empresa.

create or replace function private.pedido_encomenda_cancelada() returns trigger
  language plpgsql security definer set search_path to 'public' as $$
begin
  if exists (select 1 from encomendas e where e.id = new.encomenda_id and e.estado = 'cancelada') then
    raise exception 'A encomenda está cancelada: não aceita pagamentos.' using errcode = '22023';
  end if;
  return new;
end $$;
alter function private.pedido_encomenda_cancelada() owner to postgres;
revoke all on function private.pedido_encomenda_cancelada() from public, anon, authenticated;
drop trigger if exists pedido_encomenda_cancelada on public.pedidos_pagamento;
create trigger pedido_encomenda_cancelada before insert on public.pedidos_pagamento
  for each row execute function private.pedido_encomenda_cancelada();

create or replace function private.pagamento_encomenda_cancelada() returns trigger
  language plpgsql security definer set search_path to 'public' as $$
begin
  if new.tipo <> 'reembolso' and auth.uid() is not null
     and exists (select 1 from encomendas e where e.id = new.encomenda_id and e.estado = 'cancelada') then
    raise exception 'A encomenda está cancelada: não aceita pagamentos.' using errcode = '22023';
  end if;
  return new;
end $$;
alter function private.pagamento_encomenda_cancelada() owner to postgres;
revoke all on function private.pagamento_encomenda_cancelada() from public, anon, authenticated;
drop trigger if exists pagamento_encomenda_cancelada on public.pagamentos;
create trigger pagamento_encomenda_cancelada before insert on public.pagamentos
  for each row execute function private.pagamento_encomenda_cancelada();

create or replace function private.pagamento_depois_cancelar() returns trigger
  language plpgsql security definer set search_path to 'public' as $$
declare e encomendas;
begin
  if new.tipo = 'reembolso' or new.estado <> 'pago' then return null; end if;
  select * into e from encomendas where id = new.encomenda_id;
  if e.estado is distinct from 'cancelada' then return null; end if;
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, moeda, estado, metodo, referencia)
    values (new.empresa_id, new.encomenda_id, new.cliente_id, 'reembolso', new.valor, coalesce(new.moeda, e.moeda, 'EUR'), 'pendente', new.metodo,
            'Pago depois do cancelamento de ' || e.codigo);
  insert into notificacoes (user_id, empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
  select f.id, e.empresa_id, 'pagamento_excesso', 'Pagamento numa encomenda cancelada · ' || e.codigo,
         'Entraram ' || private.valor_pt(new.valor) || ' € depois do cancelamento. Ficou registado como reembolso pendente: conclua-o em Pagamentos.',
         'pagamentos', new.id
    from funcionarios f where f.empresa_id = e.empresa_id and f.ativo and f.papel in ('financeiro', 'admin_empresa');
  return null;
end $$;
alter function private.pagamento_depois_cancelar() owner to postgres;
revoke all on function private.pagamento_depois_cancelar() from public, anon, authenticated;
drop trigger if exists pagamento_depois_cancelar on public.pagamentos;
create trigger pagamento_depois_cancelar after insert on public.pagamentos
  for each row execute function private.pagamento_depois_cancelar();
