-- Teste 46: livro de comissões (20261209200000_comissoes; CT-COM-1). INT-28 débito único a 100 %, INT-29 estorno proporcional
-- sem segundo débito, INT-30 sem comissão congelada não há débito (COM-09) e regra congelada desligada cobra (AUD-035), INT-31 motivo obrigatório,
-- histórico só de acrescentar e desativar não estorna nem trava a comissão congelada (AUD-035), INT-32 fatura mensal única, INT-34 acessos às leituras, INT-35 moedas
-- separadas e fronteira do mês em Europe/Lisbon. Usa os dados sintéticos (empresa e cliente de teste).
-- Corre numa transação que termina com raise exception: nada fica gravado.
begin;
create temp table t46 (n serial, passo text, ok boolean, info text) on commit drop;
create function pg_temp.ok(p text, c boolean, i text default null) returns void language sql as
  $$ insert into t46 (passo, ok, info) values (p, coalesce(c, false), i) $$;
create function pg_temp.quem(u uuid) returns void language sql as
  $$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true) $$;
do $$
declare emp constant uuid := 'b0000000-0000-4000-8000-000000000001'; cli constant uuid := 'c0000000-0000-4000-8000-000000000001';
  fin constant uuid := 'e0000000-0000-4000-8000-000000000005'; op constant uuid := 'e0000000-0000-4000-8000-000000000002';
  pa constant uuid := 'a0000000-0000-4000-8000-000000000001';
  r uuid; r2 uuid; e1 uuid := gen_random_uuid(); e2 uuid := gen_random_uuid(); e3 uuid := gen_random_uuid(); e4 uuid := gen_random_uuid();
  e5 uuid := gen_random_uuid(); e6 uuid := gen_random_uuid(); deb uuid; f1 uuid; x jsonb; n int; v numeric; msg text; mes date := private.mes_lisboa(now());
  det jsonb;
begin
  if not exists (select 1 from empresas where id = emp) then raise exception 'RELATORIO sem dados de teste'; end if;
  -- regra ativa R (8 %) e regra R2 criada desligada
  insert into regras_comissao (empresa_id, escopo, evento, tipo_valor, valor, ativa, nome, apresentacao, prioridade, motivo_alteracao)
    values (emp, 'encomenda', 'pagamento_total', 'percentagem', 8, true, 'T46 8 %', 'incluida', 9, 'Teste 46: ativar') returning id into r;
  insert into regras_comissao (empresa_id, escopo, evento, tipo_valor, valor, ativa, nome, apresentacao, prioridade)
    values (emp, 'encomenda', 'pagamento_total', 'percentagem', 5, false, 'T46 desligada', 'incluida', 1) returning id into r2;
  det := jsonb_build_object('preco_prestador', 110, 'suplementos_total', 10, 'comissao', 9.6, 'moeda', 'EUR',
    'comissao_regra', jsonb_build_object('id', r, 'nome', 'T46 8 %', 'tipo_valor', 'percentagem', 'valor', 8));
  set local session_replication_role = replica;   -- encomendas de partida com o preço aceite já congelado
  insert into encomendas (id, codigo, empresa_id, cliente_id, cliente_nome, origem, destino, quantidade, preco_total, estado, moeda, preco_detalhe) values
    (e1, 'EL-T46-1', emp, cli, 'Cliente Teste', 'Lisboa', 'São Tomé', 1, 120, 'recolha', 'EUR', det),
    (e2, 'EL-T46-2', emp, cli, 'Cliente Teste', 'Lisboa', 'São Tomé', 1, 120, 'recolha', 'EUR', det || '{"comissao": 0, "comissao_regra": null}'),
    (e3, 'EL-T46-3', emp, cli, 'Cliente Teste', 'Lisboa', 'São Tomé', 1, 120, 'recolha', 'EUR',
       det || jsonb_build_object('comissao', 6, 'comissao_regra', jsonb_build_object('id', r2, 'tipo_valor', 'percentagem', 'valor', 5))),
    (e4, 'EL-T46-4', emp, cli, 'Cliente Teste', 'Lisboa', 'São Tomé', 1, 120, 'recolha', 'EUR', det),
    (e5, 'EL-T46-5', emp, cli, 'Cliente Teste', 'Lisboa', 'São Tomé', 1, 120, 'recolha', 'EUR', det),
    (e6, 'EL-T46-6', emp, cli, 'Cliente Teste', 'Lisboa', 'São Tomé', 1, 1000, 'recolha', 'STN', det);
  set local session_replication_role = origin;

  -- INT-28: 60 pagos → nada; 120 pagos → um débito de 9,60 € (base 120 = prestador + suplementos, 8 %, mês de Lisboa)
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, pago_em) values (emp, e1, cli, 'prestacao', 60, 'pago', 'transferencia', now());
  perform pg_temp.ok('INT-28a metade paga: sem débito', not exists (select 1 from comissao_lancamentos where encomenda_id = e1));
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo) values (emp, e1, cli, 'prestacao', 60, 'pendente', 'transferencia') returning id into deb;
  perform pg_temp.ok('INT-28b pagamento pendente não conta', not exists (select 1 from comissao_lancamentos where encomenda_id = e1));
  update pagamentos set estado = 'pago', pago_em = now() where id = deb;
  select count(*), max(valor) into n, v from comissao_lancamentos where encomenda_id = e1 and tipo = 'debito';
  select id into deb from comissao_lancamentos where encomenda_id = e1 and tipo = 'debito';
  perform pg_temp.ok('INT-28c 100 % pago: um débito de 9,60', n = 1 and v = 9.60 and exists (select 1 from comissao_lancamentos where id = deb
    and base = 120 and percentagem = 8 and moeda = 'EUR' and regra_id = r and mes_referencia = mes and empresa_id = emp), format('n=%s valor=%s', n, v));
  -- excesso: pagar 30 a mais e devolver esse excesso não cria débito nem estorno
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, pago_em) values (emp, e1, cli, 'prestacao', 30, 'pago', 'transferencia', now());
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, pago_em) values (emp, e1, cli, 'reembolso', 30, 'pago', 'transferencia', now());
  perform pg_temp.ok('INT-28d excesso pago e devolvido: continua um só lançamento', (select count(*) from comissao_lancamentos where encomenda_id = e1) = 1);

  -- INT-29: reembolso pendente não estorna; pago (30 de 120) → estorno de 2,40; voltar a 100 % não cria 2.º débito
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo) values (emp, e1, cli, 'reembolso', 30, 'pendente', 'transferencia') returning id into f1;
  perform pg_temp.ok('INT-29a reembolso pendente não estorna', not exists (select 1 from comissao_lancamentos where encomenda_id = e1 and tipo = 'estorno'));
  update pagamentos set estado = 'pago', pago_em = now() where id = f1;
  select count(*), sum(valor) into n, v from comissao_lancamentos where encomenda_id = e1 and tipo = 'estorno' and estorna_id = deb;
  perform pg_temp.ok('INT-29b reembolso de 30 → estorno de -2,40', n = 1 and v = -2.40, format('n=%s soma=%s', n, v));
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, pago_em) values (emp, e1, cli, 'prestacao', 30, 'pago', 'transferencia', now());
  select coalesce(sum(valor), 0) into v from comissao_lancamentos where encomenda_id = e1;
  perform pg_temp.ok('INT-29c volta a 100 %: sem segundo débito nem estorno positivo; comissão líquida continua 7,20 (COM-03)',
    (select count(*) from comissao_lancamentos where encomenda_id = e1 and tipo = 'debito') = 1
    and (select count(*) from comissao_lancamentos where encomenda_id = e1) = 2 and v = 7.20, 'líquido=' || v);
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, pago_em) values (emp, e1, cli, 'reembolso', 120, 'pago', 'transferencia', now());  -- o líquido pago (120); acima disso é recusado desde 20261216200000 (teste 58)
  select coalesce(sum(valor), 0) into v from comissao_lancamentos where encomenda_id = e1;
  perform pg_temp.ok('INT-29d reembolso total: líquido 0, nunca abaixo', v = 0, 'líquido=' || v);

  -- INT-30 / COM-09: comissão congelada 0 sem regra (com a regra R ativa) → sem débito.
  -- AUD-035 (decisão do Siber 16/12): regra congelada que está desligada → débito pela comissão congelada (sub-bloco desfeito,
  -- para não mudar os totais verificados em INT-34).
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, pago_em) values (emp, e2, cli, 'total', 120, 'pago', 'transferencia', now());
  perform pg_temp.ok('INT-30a congelada 0 com regra ativa: sem débito', not exists (select 1 from comissao_lancamentos where encomenda_id = e2));
  begin
    insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, pago_em) values (emp, e3, cli, 'total', 120, 'pago', 'transferencia', now());
    select count(*) || ':' || coalesce(sum(valor), 0) || ':' || bool_and(regra_id = r2 and tipo = 'debito') into msg from comissao_lancamentos where encomenda_id = e3;
    raise exception 'desfazer INT-30b';
  exception when raise_exception then null; end;
  perform pg_temp.ok('INT-30b regra congelada desligada: débito pela comissão congelada (6 €)', msg = '1:6.00:true', msg);
  perform pg_temp.ok('INT-30c a regra de referência de 8 % entra desligada e sem ativação no histórico',
    exists (select 1 from regras_comissao where empresa_id is null and nome like 'Comissão de referência%' and not ativa)
    and not exists (select 1 from regras_comissao_eventos ev join regras_comissao g on g.id = ev.regra_id where g.empresa_id is null and ev.acao = 'ativada'));

  -- INT-31: motivo obrigatório; histórico só de acrescentar; desativar não estorna e não trava a comissão congelada (AUD-035)
  begin update regras_comissao set valor = 9 where id = r; msg := 'aceite';
  exception when sqlstate '23514' then msg := 'recusado'; end;
  perform pg_temp.ok('INT-31a alterar sem motivo novo: recusado', msg = 'recusado', msg);
  update regras_comissao set valor = 9, motivo_alteracao = 'Teste 46: subir para 9 %' where id = r;
  begin update regras_comissao set ativa = false, motivo_alteracao = 'ok' where id = r; msg := 'aceite';
  exception when sqlstate '23514' then msg := 'recusado'; end;
  perform pg_temp.ok('INT-31b motivo com menos de 5 caracteres: recusado', msg = 'recusado', msg);
  update regras_comissao set ativa = false, motivo_alteracao = 'Teste 46: desligar a regra' where id = r;
  select string_agg(acao || ':' || coalesce(trim_scale((valores_antes ->> 'valor')::numeric)::text, '-') || '>' || trim_scale((valores_depois ->> 'valor')::numeric), ',' order by id) into msg
    from regras_comissao_eventos where regra_id = r;
  perform pg_temp.ok('INT-31c histórico ativada, alterada, desativada com motivos', msg = 'ativada:->8,alterada:8>9,desativada:9>9'
    and (select count(*) from regras_comissao_eventos where regra_id = r and length(motivo) >= 5) = 3
    and (select count(*) from regras_comissao_eventos where regra_id = r2 and acao = 'criada') = 1, msg);
  begin update regras_comissao_eventos set motivo = 'apagado' where regra_id = r; msg := 'aceite';
  exception when sqlstate '42501' then msg := 'recusado'; end;
  perform pg_temp.ok('INT-31d histórico não se altera', msg = 'recusado', msg);
  begin delete from regras_comissao_eventos where regra_id = r; msg := 'aceite';
  exception when sqlstate '42501' then msg := 'recusado'; end;
  perform pg_temp.ok('INT-31e histórico não se apaga', msg = 'recusado', msg);
  begin delete from regras_comissao where id = r2; msg := 'aceite';
  exception when sqlstate '42501' then msg := 'recusado'; end;
  perform pg_temp.ok('INT-31f regra não se apaga (desativa-se)', msg = 'recusado', msg);
  -- AUD-035 (decisão do Siber 16/12): aceite com a regra ativa e paga depois de a desligar → débito pela regra congelada.
  -- Num sub-bloco desfeito no fim, para não mudar os totais verificados em INT-34.
  begin
    insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, pago_em) values (emp, e4, cli, 'total', 120, 'pago', 'transferencia', now());
    select count(*) || ':' || coalesce(sum(valor), 0) || ':' || bool_and(regra_id = r and origem = 'pagamento' and tipo = 'debito') into msg
      from comissao_lancamentos where encomenda_id = e4;
    raise exception 'desfazer INT-31g';
  exception when raise_exception then null; end;
  perform pg_temp.ok('INT-31g desativada depois da aceitação, paga depois: débito pela regra congelada', msg = '1:9.60:true', msg);
  perform pg_temp.ok('INT-31h desativar não estorna o débito anterior', (select count(*) from comissao_lancamentos where encomenda_id = e1) = 3
    and (select count(*) from comissao_lancamentos where encomenda_id = e1 and pagamento_id is null) = 0);
  begin update comissao_lancamentos set valor = 1 where id = deb; msg := 'aceite';
  exception when sqlstate '42501' then msg := 'recusado'; end;
  perform pg_temp.ok('INT-31i lançamento não se altera', msg = 'recusado', msg);
  begin delete from comissao_lancamentos where id = deb; msg := 'aceite';
  exception when sqlstate '42501' then msg := 'recusado'; end;
  perform pg_temp.ok('INT-31j lançamento não se apaga', msg = 'recusado', msg);

  -- INT-32: uma fatura mensal de comissão por prestador, mês e moeda; o lançamento só recebe a fatura uma vez
  insert into faturas_plataforma (empresa_id, tipo, valor, moeda, origem, periodo) values (emp, 'fatura', 7.20, 'EUR', 'comissao', mes) returning id into f1;
  begin insert into faturas_plataforma (empresa_id, tipo, valor, moeda, origem, periodo) values (emp, 'fatura', 1, 'EUR', 'comissao', mes); msg := 'aceite';
  exception when unique_violation then msg := 'recusado'; end;
  perform pg_temp.ok('INT-32a segunda fatura do mesmo mês e moeda: recusada', msg = 'recusado', msg);
  begin insert into faturas_plataforma (empresa_id, tipo, valor, moeda, origem, periodo) values (emp, 'fatura', 1, 'EUR', 'comissao', mes + 3); msg := 'aceite';
  exception when check_violation then msg := 'recusado'; end;
  perform pg_temp.ok('INT-32b período fora do dia 1: recusado', msg = 'recusado', msg);
  update comissao_lancamentos set fatura_id = f1 where encomenda_id = e1;
  begin update comissao_lancamentos set fatura_id = null where id = deb; msg := 'aceite';
  exception when sqlstate '42501' then msg := 'recusado'; end;
  perform pg_temp.ok('INT-32c associar a fatura uma vez; desassociar recusado', msg = 'recusado'
    and (select count(*) from comissao_lancamentos where encomenda_id = e1 and fatura_id = f1) = 3, msg);

  -- COM-10: um erro na comissão (comissão congelada inválida) não impede o pagamento; fica na auditoria e a plataforma é avisada
  set local session_replication_role = replica;
  update encomendas set preco_detalhe = det || '{"comissao": "abc"}' where id = e5;
  set local session_replication_role = origin;
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, pago_em) values (emp, e5, cli, 'total', 120, 'pago', 'transferencia', now()) returning id into f1;
  perform pg_temp.ok('COM-10 comissão inválida: pagamento registado, sem lançamento, auditoria e aviso à plataforma',
    exists (select 1 from pagamentos where id = f1 and estado = 'pago') and not exists (select 1 from comissao_lancamentos where encomenda_id = e5)
    and exists (select 1 from auditoria where acao = 'comissao_falhou' and entidade_id = f1::text)
    and exists (select 1 from notificacoes where para_plataforma and tipo = 'comissao_falhou' and referencia_id = f1));
  select id into f1 from faturas_plataforma where empresa_id = emp and origem = 'comissao' and periodo = mes;
  -- INT-35: EUR e STN nunca se somam; fronteira do mês em Europe/Lisbon
  insert into comissao_lancamentos (empresa_id, encomenda_id, tipo, regra_id, base, percentagem, valor, moeda, mes_referencia)
    values (emp, e6, 'debito', r, 1000, 8, 80, 'STN', mes),
           (emp, e5, 'debito', r, 120, 8, 9.60, 'EUR', private.mes_lisboa('2026-06-30 23:30+00'));
  perform pg_temp.ok('INT-35a fronteira: 30/06 23:30 UTC é julho em Lisboa; 31/12 23:30 UTC é dezembro; 01/01 00:00 UTC é janeiro',
    private.mes_lisboa('2026-06-30 23:30+00') = '2026-07-01' and private.mes_lisboa('2026-12-31 23:30+00') = '2026-12-01'
    and private.mes_lisboa('2027-01-01 00:00+00') = '2027-01-01');

  -- INT-34: acessos às leituras
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (fin, emp, now() + interval '1 hour'), (op, emp, now() + interval '1 hour');
  perform pg_temp.quem(fin);
  x := minhas_comissoes_lancamentos(mes);
  perform pg_temp.ok('INT-34a financeiro vê o livro da sua empresa, por moeda (EUR líquido 0 após o reembolso total)', jsonb_array_length(x -> 'linhas') = 4
    and x -> 'totais' = jsonb_build_array(jsonb_build_object('moeda', 'EUR', 'total', 0), jsonb_build_object('moeda', 'STN', 'total', 80)),
    x ->> 'totais');
  x := minhas_comissoes_lancamentos(mes, emp);
  perform pg_temp.ok('INT-34b financeiro com o id da própria empresa: igual', jsonb_array_length(x -> 'linhas') = 4);
  begin x := minhas_comissoes_lancamentos(mes, gen_random_uuid()); msg := 'aceite';
  exception when sqlstate '42501' then msg := 'recusado'; end;
  perform pg_temp.ok('INT-34c financeiro com outra empresa: 42501', msg = 'recusado', msg);
  begin x := comissoes_resumo_mensal(mes); msg := 'aceite';
  exception when sqlstate '42501' then msg := 'recusado'; end;
  perform pg_temp.ok('INT-34d financeiro no resumo da plataforma: 42501', msg = 'recusado', msg);
  perform pg_temp.quem(op);
  begin x := minhas_comissoes_lancamentos(mes); msg := 'aceite';
  exception when sqlstate '42501' then msg := 'recusado'; end;
  perform pg_temp.ok('INT-34e operador da empresa: 42501', msg = 'recusado', msg);
  perform pg_temp.quem(cli);
  begin x := minhas_comissoes_lancamentos(mes); msg := 'aceite';
  exception when sqlstate '42501' then msg := 'recusado'; end;
  perform pg_temp.ok('INT-34f cliente: 42501', msg = 'recusado', msg);
  perform pg_temp.quem(pa);
  x := comissoes_resumo_mensal(mes);
  perform pg_temp.ok('INT-34g/35b plataforma: resumo com uma linha por prestador e moeda, fatura indicada',
    (select count(*) from jsonb_array_elements(x -> 'linhas') l where (l ->> 'empresa_id')::uuid = emp) = 2
    and exists (select 1 from jsonb_array_elements(x -> 'linhas') l where (l ->> 'empresa_id')::uuid = emp and l ->> 'moeda' = 'EUR'
                and (l ->> 'total')::numeric = 0 and (l ->> 'debitos')::numeric = 9.60 and (l ->> 'estornos')::numeric = -9.60 and (l ->> 'fatura_id')::uuid = f1)
    and exists (select 1 from jsonb_array_elements(x -> 'linhas') l where (l ->> 'empresa_id')::uuid = emp and l ->> 'moeda' = 'STN'
                and (l ->> 'total')::numeric = 80 and l ->> 'fatura_estado' = 'por_emitir'), x ->> 'linhas');
  x := minhas_comissoes_lancamentos(mes, emp);
  perform pg_temp.ok('INT-34h plataforma escolhe a empresa', jsonb_array_length(x -> 'linhas') = 4);
  x := comissoes_resumo_mensal('2026-07-15');
  perform pg_temp.ok('INT-35c o lançamento de 30/06 23:30 UTC aparece em julho', x -> 'totais' @> '[{"moeda":"EUR","total":9.60}]', x ->> 'totais');
  perform pg_temp.ok('INT-34i anon sem execução; authenticated sem acesso direto à tabela',
    not has_function_privilege('anon', 'public.minhas_comissoes_lancamentos(date, uuid)', 'execute')
    and not has_function_privilege('anon', 'public.comissoes_resumo_mensal(date)', 'execute')
    and not has_table_privilege('authenticated', 'public.comissao_lancamentos', 'select')
    and not has_table_privilege('anon', 'public.regras_comissao_eventos', 'select'));
end $$;
do $$ begin
  raise exception E'RELATORIO ok=% falhas=%\n%', (select count(*) from t46 where ok), (select count(*) from t46 where not ok),
    (select string_agg(n || '. ' || case when ok then 'OK ' else 'FALHA ' end || passo || coalesce(' → ' || info, ''), E'\n' order by n) from t46);
end $$;
rollback;
