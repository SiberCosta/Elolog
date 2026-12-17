-- Teste 74: migração 20261217500000. Pagamento online (aviso da ifthenpay) que chega a uma encomenda já cancelada: o cliente
-- não lê «A encomenda está paga», lê que o valor vai ser devolvido; um só reembolso pendente (o do gatilho), sem reembolso de
-- excesso nem aviso de pedido expirado. Usa EL-TESTE-0001. Corre numa transação que termina com raise exception.
begin;
do $$
declare en encomendas; r jsonb; o text := ''; ok int := 0; falhas int := 0; msg text; ord text; v numeric; pag uuid;
  cli constant uuid := 'c0000000-0000-4000-8000-000000000001';
begin
  select * into en from encomendas where codigo = 'EL-TESTE-0001';
  if en.id is null then raise exception 'RELATORIO sem encomenda de teste'; end if;
  insert into empresa_pagamentos_config (empresa_id, mb_key, mbway_key, chave_antiphishing, ativo, sandbox)
  values (en.empresa_id, 'TESTE-MB', 'TESTE-MBW', 'chave-de-teste-123', true, true)
  on conflict (empresa_id) do update set mb_key = 'TESTE-MB', mbway_key = 'TESTE-MBW', ativo = true, sandbox = true;
  -- Pedido Multibanco feito antes do cancelamento; depois a encomenda é cancelada e o pedido fica expirado.
  r := servico_preparar_pedido(cli, en.codigo, 'multibanco', '', null); ord := r->'pedido'->>'order_id';
  select valor into v from pedidos_pagamento where order_id = ord;
  set local session_replication_role = replica;
  update encomendas set estado = 'cancelada' where id = en.id;
  update pedidos_pagamento set estado = 'expirado' where order_id = ord;
  set local session_replication_role = origin;

  msg := servico_confirmar_pedido(ord, 'chave-de-teste-123', v, 'aviso');
  select pagamento_id into pag from pedidos_pagamento where order_id = ord;
  if msg = 'pago' and pag is not null then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n1 FALHA: ' || coalesce(msg, 'null'); end if;

  if exists (select 1 from notificacoes where user_id = cli and referencia_id = pag and titulo = 'Pagamento recebido numa encomenda cancelada'
               and corpo like '%que está cancelada. Este valor vai ser-lhe devolvido.%')
     and not exists (select 1 from notificacoes where referencia_id = pag and corpo like '%está paga%')
  then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n2 FALHA: aviso ao cliente'; end if;

  if (select count(*) from pagamentos where encomenda_id = en.id and tipo = 'reembolso' and estado = 'pendente') = 1
     and exists (select 1 from pagamentos where encomenda_id = en.id and tipo = 'reembolso' and valor = v and referencia like 'Pago depois do cancelamento%')
  then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n3 FALHA: reembolsos ' ||
    (select string_agg(valor || ':' || coalesce(referencia, ''), ', ') from pagamentos where encomenda_id = en.id and tipo = 'reembolso'); end if;

  if not exists (select 1 from notificacoes where referencia_id = pag and titulo like 'Pagamento de pedido expirado%')
     and not exists (select 1 from notificacoes where referencia_id = pag and titulo like 'Pagamento recebido · %')
     and exists (select 1 from notificacoes where referencia_id = pag and titulo like 'Pagamento numa encomenda cancelada%')
  then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n4 FALHA: avisos à empresa'; end if;

  if exists (select 1 from auditoria where acao = 'pagamento_online' and entidade_id = pag::text and (depois ->> 'encomenda_cancelada')::boolean)
  then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n5 FALHA: auditoria'; end if;

  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $$;
rollback;
