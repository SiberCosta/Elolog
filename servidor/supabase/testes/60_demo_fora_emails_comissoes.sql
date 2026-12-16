-- Teste 60: encomendas ELO_DEMO-… não entram na fila de e-mails, na fila de webhooks nem no livro de comissões
-- (migração 20261216400000, auditoria AUD-021). As encomendas reais continuam a entrar.
-- Usa os dados sintéticos (EL-TESTE-0001). Corre numa transação que termina com raise exception: nada fica gravado.
begin;
do $teste$
declare
  emp constant uuid := 'b0000000-0000-4000-8000-000000000001';
  en encomendas; dm uuid := gen_random_uuid(); pg uuid; nr uuid; nd uuid; np uuid; o text := ''; ok int := 0; falhas int := 0; n int;
begin
  select * into en from encomendas where codigo = 'EL-TESTE-0001';
  if en.id is null then raise exception 'RELATORIO sem encomenda de teste'; end if;
  insert into encomendas (id, codigo, empresa_id, origem, destino, quantidade, preco_total, estado)
    values (dm, 'ELO_DEMO-T60001', emp, 'Lisboa', 'São Tomé', 1, 100, 'recolha');
  insert into pagamentos (empresa_id, encomenda_id, tipo, valor, estado, metodo) values (emp, dm, 'total', 100, 'pendente', 'numerario') returning id into pg;
  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (emp, 'teste_60', 'Aviso real', 'Texto', 'encomendas', en.id) returning id into nr;
  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (emp, 'teste_60', 'Aviso de demonstração', 'Texto', 'encomendas', dm) returning id into nd;
  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (emp, 'teste_60', 'Pagamento de demonstração', 'Texto', 'pagamentos', pg) returning id into np;

  -- 1–4: fila de e-mails
  insert into emails_fila (notificacao_id, destinatario, destino, tipo, titulo, corpo) values (nr, 'real@teste.invalid', 'empresa', 'teste_60', 'Aviso real', 'Texto');
  insert into emails_fila (notificacao_id, destinatario, destino, tipo, titulo, corpo) values (nd, 'demo@teste.invalid', 'empresa', 'teste_60', 'Aviso', 'Texto');
  insert into emails_fila (notificacao_id, destinatario, destino, tipo, titulo, corpo) values (np, 'demo2@teste.invalid', 'empresa', 'teste_60', 'Pagamento', 'Texto');
  insert into emails_fila (notificacao_id, destinatario, destino, tipo, titulo, corpo) values (nr, 'demo3@teste.invalid', 'empresa', 'teste_60', 'Encomenda ELO_DEMO-000001', 'Texto');
  select count(*) into n from emails_fila where destinatario = 'real@teste.invalid';
  o := o || E'\n1 e-mail de encomenda real entra: ' || n; if n = 1 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  select count(*) into n from emails_fila where destinatario = 'demo@teste.invalid';
  o := o || E'\n2 e-mail de encomenda DEMO descartado: ' || n; if n = 0 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  select count(*) into n from emails_fila where destinatario = 'demo2@teste.invalid';
  o := o || E'\n3 e-mail de pagamento de encomenda DEMO descartado: ' || n; if n = 0 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  select count(*) into n from emails_fila where destinatario = 'demo3@teste.invalid';
  o := o || E'\n4 e-mail com código ELO_DEMO no título descartado: ' || n; if n = 0 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 5–6: fila de webhooks
  insert into eventos_saida (empresa_id, tipo, encomenda_codigo) values (emp, 'teste_60', 'EL-TESTE-0001'), (emp, 'teste_60', 'ELO_DEMO-T60001');
  select count(*) into n from eventos_saida where tipo = 'teste_60' and encomenda_codigo = 'EL-TESTE-0001';
  o := o || E'\n5 webhook de encomenda real entra: ' || n; if n = 1 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  select count(*) into n from eventos_saida where tipo = 'teste_60' and encomenda_codigo like 'ELO_DEMO-%';
  o := o || E'\n6 webhook de encomenda DEMO descartado: ' || n; if n = 0 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 7–8: livro de comissões
  insert into comissao_lancamentos (empresa_id, encomenda_id, tipo, valor, moeda, mes_referencia)
    values (emp, en.id, 'debito', 1, 'EUR', date_trunc('month', now())::date), (emp, dm, 'debito', 1, 'EUR', date_trunc('month', now())::date);
  select count(*) into n from comissao_lancamentos where encomenda_id = en.id;
  o := o || E'\n7 comissão de encomenda real entra: ' || n; if n = 1 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  select count(*) into n from comissao_lancamentos where encomenda_id = dm;
  o := o || E'\n8 comissão de encomenda DEMO descartada: ' || n; if n = 0 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 9: o aviso dentro da aplicação continua a existir para a DEMO
  o := o || E'\n9 aviso na aplicação da DEMO existe: ' || exists (select 1 from notificacoes where id = nd);
  if exists (select 1 from notificacoes where id = nd) then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $teste$;
rollback;
