-- Teste 44: estado de pagamento num só cálculo (20261209000000_pagamento_estado). Usa os dados sintéticos (EL-TESTE-0001, 120 €).
-- Corre numa transação que termina com raise exception: nada fica gravado. Não chama a ifthenpay.
-- Cobre INT-26 (reembolso subtraído, Expedição volta a exigir o resto), o excesso deixa de ser silencioso,
-- e cliente, equipa da empresa e portão de Expedição veem o mesmo valor; a ficha só mostra a comissão congelada; aviso de excesso.
begin;
do $$
declare en encomendas; r jsonb; f jsonb; msg text; ord text; n int; o text := ''; ok int := 0; falhas int := 0;
  cli constant uuid := 'c0000000-0000-4000-8000-000000000001'; op constant uuid := 'e0000000-0000-4000-8000-000000000002';
  plat constant uuid := 'a0000000-0000-4000-8000-000000000001';
  procedure_ok boolean;
begin
  select * into en from encomendas where codigo = 'EL-TESTE-0001';
  if en.id is null then raise exception 'RELATORIO sem encomenda de teste'; end if;
  -- 1. sem pagamentos
  r := private.pagamento_estado(en.id);
  o := o || E'\n1 vazio: ' || r::text;
  if (r->>'total')::numeric = 120 and (r->>'pago')::numeric = 0 and (r->>'falta')::numeric = 120 and (r->>'pct_pago')::numeric = 0
     and (r->>'reembolsos')::numeric = 0 and (r->>'excesso_pendente')::numeric = 0 and r->'condicao' ? 'versao'
     and jsonb_typeof(r->'calendario') = 'array' and jsonb_array_length(r->'etapas') = 1
     and r->'etapas'->0->>'etapa' = 'expedicao' and r->'etapas'->0->>'exigencia' = 'percentagem' and (r->'etapas'->0->>'cumprida')::boolean = false
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 2. 100 € pagos e 40 € reembolsados (INT-26): pago 60, falta 60, 50 %
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, pago_em)
  values (en.empresa_id, en.id, en.cliente_id, 'prestacao', 100, 'pago', 'numerario', now()),
         (en.empresa_id, en.id, en.cliente_id, 'reembolso', 40, 'pago', 'numerario', now());
  r := private.pagamento_estado(en.id);
  o := o || format(E'\n2 reembolso: pago=%s falta=%s pct=%s reembolsos=%s', r->>'pago', r->>'falta', r->>'pct_pago', r->>'reembolsos');
  if (r->>'pago')::numeric = 60 and (r->>'falta')::numeric = 60 and (r->>'pct_pago')::numeric = 50 and (r->>'reembolsos')::numeric = 40
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 3. o cliente vê o mesmo (resumo mantém os campos de sempre e acrescenta os novos)
  perform set_config('request.jwt.claims', json_build_object('sub', cli, 'role', 'authenticated')::text, true);
  f := pagamento_resumo(en.codigo);
  o := o || format(E'\n3 cliente: pago=%s falta=%s minimo=%s pagamentos=%s online=%s', f->>'pago', f->>'falta', f->>'minimo', f->>'pagamentos', f->>'online');
  if (f->>'pago')::numeric = 60 and (f->>'falta')::numeric = 60 and f ? 'minimo' and f ? 'online' and (f->>'pagamentos')::int = 1
     and f->'etapas' = r->'etapas' and f ? 'calendario' and f ? 'excesso_pendente'
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 4. o portão de Expedição usa o mesmo valor: com 60 de 120 pede o pagamento total
  select string_agg(x, ' | ') into msg from unnest(private.encomenda_falta(en, 'expedicao', null)) x;
  o := o || E'\n4 falta para expedir: ' || coalesce(msg, '(nada)');
  if msg ilike '%pago 60%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 4b. o pagamento online usa o mesmo valor: sem valor indicado, o pedido é do que falta (60), não de 20
  insert into empresa_pagamentos_config (empresa_id, mb_key, mbway_key, chave_antiphishing, ativo, sandbox)
  values (en.empresa_id, 'TESTE-MB', 'TESTE-MBW', 'chave-de-teste-123', true, true)
  on conflict (empresa_id) do update set mb_key = 'TESTE-MB', ativo = true, sandbox = true;
  f := servico_preparar_pedido(cli, en.codigo, 'multibanco', '', null);
  ord := f->'pedido'->>'order_id';
  o := o || E'\n4b pedido online do que falta: ' || (f->'pedido'->>'valor');
  if (f->'pedido'->>'valor')::numeric = 60 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 5. a equipa da empresa vê o mesmo na ficha, sem perder os campos antigos
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (op, en.empresa_id, now() + interval '1 hour');
  perform set_config('request.jwt.claims', json_build_object('sub', op, 'role', 'authenticated')::text, true);
  -- regra de comissão ativa hoje, mas a encomenda foi aceite sem comissão congelada: a ficha não a pode mostrar
  insert into regras_comissao (nome, escopo, evento, tipo_valor, valor, ativa, motivo_alteracao) values ('Regra de teste 44', 'global', 'aprovacao', 'percentagem', 8, true, 'Teste 44 (desfeito)');
  f := encomenda_ficha(en.codigo) -> 'financeiro';
  o := o || E'\n5 ficha: ' || f::text;
  if (f->>'pago')::numeric = 60 and (f->>'falta')::numeric = 60 and (f->>'em_divida')::numeric = 60 and f ? 'preco' and f ? 'comissao'
     and f ? 'pendentes' and f->'etapas' = r->'etapas'
     and f->'comissao' = 'null'::jsonb and f->>'comissao_regra' = 'aceite sem regra de comissão'
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 6. plataforma: admin vê; apoio continua a ver a ficha mas sem o estado de pagamento
  perform set_config('request.jwt.claims', json_build_object('sub', plat, 'role', 'authenticated')::text, true);
  f := encomenda_ficha(en.codigo) -> 'financeiro';
  procedure_ok := f ? 'pct_pago';
  update administradores_plataforma set papel = 'apoio' where user_id = plat;
  f := encomenda_ficha(en.codigo) -> 'financeiro';
  o := o || format(E'\n6 plataforma: admin_vê=%s apoio_vê=%s apoio_tem_preco=%s', procedure_ok, f ? 'pct_pago', f ? 'preco');
  if procedure_ok and not (f ? 'pct_pago') and f ? 'preco' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 7. pagamento acima do total: excesso pendente, falta 0, 100 %, etapa cumprida
  -- pedido de 60 preparado no passo 4b; entretanto paga-se mais 15 em numerário e o pedido online é confirmado
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, pago_em)
  values (en.empresa_id, en.id, en.cliente_id, 'prestacao', 15, 'pago', 'numerario', now());
  perform servico_confirmar_pedido(ord, null, 60, 'verificacao');
  r := private.pagamento_estado(en.id);
  o := o || format(E'\n7 excesso: pago=%s falta=%s pct=%s excesso=%s cumprida=%s', r->>'pago', r->>'falta', r->>'pct_pago', r->>'excesso_pendente', r->'etapas'->0->>'cumprida');
  if (r->>'pago')::numeric = 135 and (r->>'falta')::numeric = 0 and (r->>'pct_pago')::numeric = 100 and (r->>'excesso_pendente')::numeric = 15
     and (r->'etapas'->0->>'cumprida')::boolean
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 7b. o financeiro e o administrador da empresa são avisados do excesso
  select count(*) into n from notificacoes where tipo = 'pagamento_excesso' and empresa_id = en.empresa_id
    and user_id in ('e0000000-0000-4000-8000-000000000001', 'e0000000-0000-4000-8000-000000000005');
  o := o || E'\n7b avisos de excesso: ' || n;
  if n = 2 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 8. encomenda registada no terreno: etapa de Armazenamento (1.º pagamento) antes da de Expedição
  update encomendas set criada_no_terreno = true where id = en.id;
  r := private.pagamento_estado(en.id);
  o := o || E'\n8 terreno: ' || (r->'etapas')::text;
  if jsonb_array_length(r->'etapas') = 2 and r->'etapas'->0->>'etapa' = 'armazenamento' and (r->'etapas'->0->>'cumprida')::boolean
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 9. a função interna não é chamável diretamente por utilizadores
  if not has_function_privilege('authenticated', 'private.pagamento_estado(uuid)', 'execute')
     and not has_function_privilege('anon', 'private.pagamento_estado(uuid)', 'execute')
  then ok := ok + 1; else falhas := falhas + 1; o := o || E'\n9 FALHA: pagamento_estado executável por utilizadores'; end if;
  -- 10. outro cliente não vê o resumo
  perform set_config('request.jwt.claims', json_build_object('sub', gen_random_uuid(), 'role', 'authenticated')::text, true);
  begin perform pagamento_resumo(en.codigo); falhas := falhas + 1; o := o || E'\n10 FALHA: estranho viu';
  exception when others then ok := ok + 1; o := o || E'\n10 estranho: ' || sqlerrm; end;
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $$;
rollback;
