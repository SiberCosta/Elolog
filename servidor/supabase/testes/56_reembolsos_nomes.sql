-- Teste 56: auditoria de 16/12/2026, fase 1 (20261216100000_reembolsos_nomes). Usa os dados sintéticos (EL-TESTE-0001, 120 €).
-- Corre numa transação que termina com raise exception: nada fica gravado.
-- AUD-002: um reembolso gravado como o ecrã antigo gravava (estado 'reembolsado') conta como reembolso concluído:
--          desce o total pago e a Expedição volta a pedir o resto. Um reembolso pendente continua a não contar.
-- AUD-001: nomes de clientes, funcionários e empresas recusam '<', '>', '`', controlo e mais de 200 caracteres; aceitam plicas.
begin;
do $$
declare en encomendas; r jsonb; msg text; o text := ''; ok int := 0; falhas int := 0; est text; fid uuid; recusado boolean;
  cli constant uuid := 'c0000000-0000-4000-8000-000000000001';
begin
  select * into en from encomendas where codigo = 'EL-TESTE-0001';
  if en.id is null then raise exception 'RELATORIO sem encomenda de teste'; end if;
  -- 1. 120 pagos + reembolso de 40 gravado com estado 'reembolsado' (como o ecrã antigo): fica 'pago'
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, pago_em)
  values (en.empresa_id, en.id, en.cliente_id, 'total', 120, 'pago', 'numerario', now());
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, pago_em)
  values (en.empresa_id, en.id, en.cliente_id, 'reembolso', 40, 'reembolsado', 'numerario', now()) returning estado into est;
  o := o || E'\n1 estado gravado: ' || est;
  if est = 'pago' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 2. o reembolso entra no cálculo único: pago 80, falta 40, reembolsos 40
  r := private.pagamento_estado(en.id);
  o := o || format(E'\n2 estado: pago=%s falta=%s reembolsos=%s', r->>'pago', r->>'falta', r->>'reembolsos');
  if (r->>'pago')::numeric = 80 and (r->>'falta')::numeric = 40 and (r->>'reembolsos')::numeric = 40
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 3. o portão de Expedição volta a pedir o resto
  select string_agg(x, ' | ') into msg from unnest(private.encomenda_falta(en, 'expedicao', null)) x;
  o := o || E'\n3 falta para expedir: ' || coalesce(msg, '(nada)');
  if msg ilike '%pago 80%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 4. um reembolso pendente não conta (só o concluído)
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo)
  values (en.empresa_id, en.id, en.cliente_id, 'reembolso', 10, 'pendente', 'numerario');
  r := private.pagamento_estado(en.id);
  o := o || format(E'\n4 com reembolso pendente: pago=%s', r->>'pago');
  if (r->>'pago')::numeric = 80 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 5. pagamento normal com estado 'reembolsado' não é alterado (o gatilho só trata tipo 'reembolso')
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo)
  values (en.empresa_id, en.id, en.cliente_id, 'prestacao', 5, 'reembolsado', 'numerario') returning estado into est;
  o := o || E'\n5 prestação reembolsada: ' || est;
  if est = 'reembolsado' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 6–9. nomes
  begin update clientes set nome = '<img src=x onerror=alert(1)>' where id = cli; recusado := false;
  exception when check_violation then recusado := true; end;
  o := o || E'\n6 cliente com <: recusado=' || recusado;
  if recusado then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  begin update clientes set nome = 'Ana D''Almeida "Zé"' where id = cli; recusado := false;
  exception when check_violation then recusado := true; end;
  o := o || E'\n7 cliente com plica e aspas: recusado=' || recusado;
  if not recusado then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  select id into fid from funcionarios where empresa_id = en.empresa_id limit 1;
  begin update funcionarios set nome = repeat('a', 201) where id = fid; recusado := false;
  exception when check_violation then recusado := true; end;
  o := o || E'\n8 funcionário com 201 caracteres: recusado=' || recusado;
  if recusado and fid is not null then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  begin update empresas set nome = 'Empresa `x`' where id = en.empresa_id; recusado := false;
  exception when check_violation then recusado := true; end;
  o := o || E'\n9 empresa com acento grave: recusado=' || recusado;
  if recusado then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $$;
rollback;
