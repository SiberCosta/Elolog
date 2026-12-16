-- Teste 58: auditoria de 16/12/2026, fase 2 (migração 20261216200000_seguranca_fase2).
-- R2 frase clara para nomes inválidos · R3 limite e repetição de reembolsos · AUD-007 encomenda de outra empresa
-- AUD-011 só o admin da plataforma altera regras de comissão · AUD-012 sem INSERT direto de encomendas.
-- Usa os dados sintéticos (EL-TESTE-0001, 120 €). Corre numa transação que termina com raise exception: nada fica gravado.
begin;
do $teste$
declare
  ea  constant uuid := 'b0000000-0000-4000-8000-000000000001'; eb constant uuid := 'b0000000-0000-4000-8000-000000000009';
  fa  constant uuid := 'e0000000-0000-4000-8000-000000000005';  -- financeiro da empresa de teste (A)
  aa  constant uuid := 'e0000000-0000-4000-8000-000000000001';  -- administrador da empresa A
  fb  constant uuid := 'e0000000-0000-4000-8000-000000000091';  -- financeiro da empresa B
  pa  constant uuid := 'a0000000-0000-4000-8000-000000000001';  -- admin da plataforma
  po  constant uuid := 'a0000000-0000-4000-8000-000000000058';  -- operador da plataforma
  en encomendas; v_plano uuid; o text := ''; ok int := 0; falhas int := 0; r record; n int; msg text; v_regra uuid;
begin
  execute $f$ create function pg_temp.t(p_nome text, p_user uuid, p_sql text, p_esperado text, p_papel text default 'authenticated')
  returns text language plpgsql as $b$ declare v_n bigint; v_ok boolean := false; v_det text := ''; begin
    perform set_config('request.jwt.claims', case when p_user is null then '{}' else json_build_object('sub', p_user, 'role', p_papel, 'aal', 'aal2')::text end, true);
    execute format('set local role %I', p_papel);
    begin
      if p_esperado like 'erro%' then execute p_sql; v_det := 'devia ter falhado';
      elsif p_esperado like 'linhas=%' then execute 'select count(*) from (' || p_sql || ') q' into v_n; v_ok := v_n = substr(p_esperado, 8)::bigint; v_det := 'linhas=' || v_n;
      else execute p_sql; v_ok := true; end if;
    exception when others then
      v_ok := p_esperado = 'erro' or (p_esperado like 'erro:%' and sqlerrm ilike '%' || substr(p_esperado, 6) || '%'); v_det := left(sqlerrm, 140); end;
    reset role; perform set_config('request.jwt.claims', '', true);
    return case when v_ok then 'OK' else 'FALHA' end || '|' || p_nome || ' (' || v_det || ')'; end $b$ $f$;

  select * into en from encomendas where codigo = 'EL-TESTE-0001';
  if en.id is null then raise exception 'RELATORIO sem encomenda de teste'; end if;
  -- preparação (como administrador da base de dados): empresa B, operador da plataforma, 120 € pagos na EL-TESTE-0001
  insert into auth.users (id, email) values (fb, 'financeiro@b58-teste.invalid'), (po, 'operador58@teste.invalid');
  insert into empresas (id, nome, nif, email, estado, aprovada_em) values (eb, 'Empresa B (teste 58)', '999999998', 'b@b58-teste.invalid', 'aprovada', now());
  select id into v_plano from planos where nome = 'Básico';
  insert into subscricoes (empresa_id, plano_id, estado, valor) values (eb, v_plano, 'ativa', 0);
  insert into funcionarios (id, empresa_id, nome, email, papel) values (fb, eb, 'Financeiro B', 'financeiro@b58-teste.invalid', 'financeiro');
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (fa, ea, now() + interval '1 hour'), (fb, eb, now() + interval '1 hour'),
    (aa, ea, now() + interval '1 hour');
  insert into administradores_plataforma (user_id, nome, email, papel, ativo) values (po, 'Operador (teste 58)', 'operador58@teste.invalid', 'operador', true);
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, pago_em, referencia)
    values (ea, en.id, en.cliente_id, 'total', 120, 'pago', 'numerario', now(), 'REF-58');
  select id into v_regra from regras_comissao where empresa_id is null order by created_at limit 1;

  for r in select x from (values
    -- R2
    (pg_temp.t('1 nome com < é recusado com frase clara', null, $$update clientes set nome = 'Ana <b>' where id = 'c0000000-0000-4000-8000-000000000001'$$,
       'erro:O nome não pode ter os caracteres', 'postgres')),
    (pg_temp.t('2 nome com 201 caracteres é recusado com frase clara', null, format('update funcionarios set nome = %L where id = %L', repeat('a', 201), fa),
       'erro:mais de 200 caracteres', 'postgres')),
    (pg_temp.t('3 nome com plica continua aceite', null, $$update clientes set nome = 'Ana D''Almeida' where id = 'c0000000-0000-4000-8000-000000000001'$$, 'ok', 'postgres')),
    -- R3 (pela base de dados: desde 20261216900000 os utilizadores já não inserem em pagamentos; o gatilho vale para todos os caminhos)
    (pg_temp.t('4 reembolso acima do pago líquido (121 de 120) é recusado', null,
       format($$insert into pagamentos (empresa_id, encomenda_id, tipo, valor, estado, metodo, motivo_anulacao, registado_por) values (%L, %L, 'reembolso', 121, 'pago', 'numerario', 'Teste 58 acima', %L)$$, ea, en.id, fa),
       'erro:valor pago líquido', 'postgres')),
    (pg_temp.t('5 reembolso de 50 é aceite', null,
       format($$insert into pagamentos (empresa_id, encomenda_id, tipo, valor, estado, metodo, motivo_anulacao, registado_por) values (%L, %L, 'reembolso', 50, 'pago', 'numerario', 'Teste 58 parcial', %L)$$, ea, en.id, fa), 'ok', 'postgres')),
    (pg_temp.t('6 o mesmo reembolso repetido de seguida é recusado', null,
       format($$insert into pagamentos (empresa_id, encomenda_id, tipo, valor, estado, metodo, motivo_anulacao, registado_por) values (%L, %L, 'reembolso', 50, 'pago', 'numerario', 'Teste 58 parcial', %L)$$, ea, en.id, fa),
       'erro:já foi registado', 'postgres')),
    (pg_temp.t('7 novo reembolso de 71 (líquido agora 70) é recusado', null,
       format($$insert into pagamentos (empresa_id, encomenda_id, tipo, valor, estado, metodo, motivo_anulacao, registado_por) values (%L, %L, 'reembolso', 71, 'pago', 'numerario', 'Teste 58 segundo', %L)$$, ea, en.id, fa),
       'erro:valor pago líquido', 'postgres')),
    (pg_temp.t('8 reembolso pendente acima do pago continua possível (só o concluído conta)', null,
       format($$insert into pagamentos (empresa_id, encomenda_id, tipo, valor, estado, metodo) values (%L, %L, 'reembolso', 500, 'pendente', 'numerario')$$, ea, en.id), 'ok', 'postgres')),
    (pg_temp.t('9 ... mas não pode passar a concluído', null,
       $$update pagamentos set estado = 'pago' where tipo = 'reembolso' and valor = 500$$, 'erro:valor pago líquido', 'postgres')),
    -- AUD-007
    (pg_temp.t('10 financeiro B não regista pagamento da sua empresa numa encomenda da empresa A', fb,
       format($$insert into pagamentos (empresa_id, encomenda_id, tipo, valor, estado, metodo, registado_por) values (%L, %L, 'prestacao', 1, 'pago', 'numerario', %L)$$, eb, en.id, fb),
       'erro:permission denied')),  -- desde 20261216900000 nenhum utilizador insere em pagamentos; o gatilho é testado em 11
    (pg_temp.t('11 nem mesmo pela base de dados (pagamento da empresa B na encomenda A)', null,
       format($$insert into pagamentos (empresa_id, encomenda_id, tipo, valor, estado, metodo) values (%L, %L, 'prestacao', 1, 'pago', 'numerario')$$, eb, en.id),
       'erro:não pertence a esta empresa', 'postgres')),
    (pg_temp.t('12 pagamento não muda de empresa depois de criado', null,
       format($$update pagamentos set empresa_id = %L where referencia = 'REF-58'$$, eb), 'erro:não pertence a esta empresa', 'postgres')),
    -- AUD-011
    (pg_temp.t('13 operador da plataforma não altera regras de comissão', po,
       format($$update regras_comissao set motivo_alteracao = 'OPERADOR-58 tentativa' where id = %L$$, v_regra), 'ok')),
    (pg_temp.t('14 operador da plataforma não cria regras de comissão', po,
       $$insert into regras_comissao (escopo, evento, tipo_valor, valor, ativa, nome, motivo_alteracao) values ('encomenda','pagamento_total','percentagem',1,false,'Operador 58','Teste 58 operador')$$, 'erro')),
    (pg_temp.t('15 operador da plataforma continua a ler as regras', po, format('select * from regras_comissao where id = %L', v_regra), 'linhas=1')),
    (pg_temp.t('16 admin da plataforma altera a regra', pa,
       format($$update regras_comissao set motivo_alteracao = 'ADMIN-58 teste de permissão' where id = %L$$, v_regra), 'ok')),
    -- AUD-012
    (pg_temp.t('17 admin da empresa não cria encomenda por INSERT direto', aa,
       format($$insert into encomendas (empresa_id, origem, destino, estado, criado_por) values (%L, 'Lisboa', 'Porto', 'aprovacao', %L)$$, ea, aa), 'erro'))
  ) v(x) loop
    o := o || E'\n' || r.x; if r.x like 'OK|%' then ok := ok + 1; else falhas := falhas + 1; end if;
  end loop;

  -- 13b/16b: só a gravação do admin ficou
  select count(*) into n from regras_comissao where id = v_regra and motivo_alteracao like 'OPERADOR-58%';
  o := o || E'\n13b regra intacta depois do operador: alteradas=' || n;
  if n = 0 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  select count(*) into n from regras_comissao where id = v_regra and motivo_alteracao like 'ADMIN-58%';
  o := o || E'\n16b gravação do admin: alteradas=' || n;
  if n = 1 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 18: o papel authenticated deixou de ter INSERT na tabela encomendas
  o := o || E'\n18 authenticated com INSERT em encomendas: ' || has_table_privilege('authenticated', 'public.encomendas', 'INSERT');
  if not has_table_privilege('authenticated', 'public.encomendas', 'INSERT') then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 19: o limite bloqueia a encomenda (FOR UPDATE) e os 3 gatilhos de coerência existem
  select count(*) into n from pg_trigger where tgname = 'coerencia_empresa' and not tgisinternal;
  o := o || E'\n19 gatilhos de coerência=' || n || ' bloqueio=' || (select prosrc ~* 'for update' from pg_proc where proname = 'pagamento_reembolso_limite');
  if n = 3 and (select prosrc ~* 'for update' from pg_proc where proname = 'pagamento_reembolso_limite') then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 20: o reembolso aceite entra no cálculo único (pago 70)
  msg := private.pagamento_estado(en.id)->>'pago';
  o := o || E'\n20 pago líquido depois dos reembolsos: ' || msg;
  if msg::numeric = 70 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $teste$;
rollback;
