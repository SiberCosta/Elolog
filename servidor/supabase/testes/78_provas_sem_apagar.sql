-- Teste 78: migração 20261217800000 (AUD-070): provas operacionais não se apagam pela API e ficam com rasto.
-- Entregas, recibos de armazém, declarações de carga, manifestos e trabalhos de terreno: sem DELETE para authenticated;
-- manifesto_encomendas só se retira com o manifesto em rascunho; alterações e remoções ficam em auditoria.
-- Transação desfeita no fim.
begin;
set local session_replication_role = replica;   -- preparação sem gatilhos (notificações, documentos automáticos)
do $prep$
declare ea constant uuid := 'b0000000-0000-4000-8000-000000000001'; k uuid;
begin
  select id into k from encomendas where codigo = 'EL-TESTE-0001';
  if k is null then raise exception 'RELATORIO sem a encomenda de teste'; end if;
  insert into entregas (encomenda_id, identificacao) values (k, 'BI teste 78');
  insert into recibos_armazem (encomenda_id, localizacao, confirmado) values (k, 'A1', true);
  insert into declaracoes_carga (id, empresa_id, encomenda_id) values ('f7800000-0000-4000-8000-000000000001', ea, k);
  insert into manifestos (id, empresa_id, numero, estado) values
    ('f7800000-0000-4000-8000-000000000002', ea, 'MAN-T78-R', 'rascunho'),
    ('f7800000-0000-4000-8000-000000000003', ea, 'MAN-T78-C', 'confirmado');
  insert into manifesto_encomendas (manifesto_id, encomenda_id) values
    ('f7800000-0000-4000-8000-000000000002', k), ('f7800000-0000-4000-8000-000000000003', k);
  insert into trabalhos_terreno (id, empresa_id, encomenda_id, tipo) values ('f7800000-0000-4000-8000-000000000004', ea, k, 'recolha');
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values
    ('e0000000-0000-4000-8000-000000000002', ea, now() + interval '1 hour'),
    ('e0000000-0000-4000-8000-000000000003', ea, now() + interval '1 hour') on conflict do nothing;
end $prep$;
set local session_replication_role = origin;

do $teste$
declare
  op  constant uuid := 'e0000000-0000-4000-8000-000000000002';   -- operador da empresa A
  arm constant uuid := 'e0000000-0000-4000-8000-000000000003';   -- armazém da empresa A
  k uuid; r text; o text := ''; ok int := 0; falhas int := 0; n bigint;
begin
  select id into k from encomendas where codigo = 'EL-TESTE-0001';
  -- t(nome, utilizador, sql, esperado): 'sem_efeito' (0 linhas alteradas ou erro; desfaz sempre) ou 'alteradas=N' (mantém).
  execute $f$ create function pg_temp.t(p_nome text, p_user uuid, p_sql text, p_esperado text)
  returns text language plpgsql as $b$ declare v_n bigint; v_ok boolean := false; v_det text := ''; begin
    perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
    set local role authenticated;
    begin
      if p_esperado = 'sem_efeito' then execute p_sql; get diagnostics v_n = row_count; raise exception 'SEM_EFEITO:%', v_n;
      else execute p_sql; get diagnostics v_n = row_count; v_ok := p_esperado = 'alteradas=' || v_n; v_det := 'alteradas=' || v_n; end if;
    exception when others then
      if sqlerrm like 'SEM_EFEITO:%' then v_ok := sqlerrm = 'SEM_EFEITO:0'; v_det := 'alteradas=' || substr(sqlerrm, 12);
      else v_ok := p_esperado = 'sem_efeito'; v_det := left(sqlerrm, 100); end if;
    end;
    reset role; perform set_config('request.jwt.claims', '', true);
    return case when v_ok then 'OK' else 'FALHA' end || '|' || p_nome || ' (' || v_det || ')'; end $b$ $f$;

  foreach r in array array[
    pg_temp.t('1 operador não apaga a prova de entrega', op, format('delete from entregas where encomenda_id = %L', k), 'sem_efeito'),
    pg_temp.t('2 armazém não apaga o recibo de armazém', arm, format('delete from recibos_armazem where encomenda_id = %L', k), 'sem_efeito'),
    pg_temp.t('3 operador não apaga a declaração de carga', op, 'delete from declaracoes_carga where id = ''f7800000-0000-4000-8000-000000000001''', 'sem_efeito'),
    pg_temp.t('4 operador não apaga um manifesto (nem em rascunho)', op, 'delete from manifestos where id = ''f7800000-0000-4000-8000-000000000002''', 'sem_efeito'),
    pg_temp.t('5 operador não apaga o trabalho de terreno', op, 'delete from trabalhos_terreno where id = ''f7800000-0000-4000-8000-000000000004''', 'sem_efeito'),
    pg_temp.t('6 armazém não retira encomenda de manifesto confirmado', arm, 'delete from manifesto_encomendas where manifesto_id = ''f7800000-0000-4000-8000-000000000003''', 'sem_efeito'),
    pg_temp.t('7 armazém retira encomenda de manifesto em rascunho', arm, 'delete from manifesto_encomendas where manifesto_id = ''f7800000-0000-4000-8000-000000000002''', 'alteradas=1'),
    pg_temp.t('8 armazém continua a alterar o recibo', arm, format('update recibos_armazem set localizacao = ''B2'' where encomenda_id = %L', k), 'alteradas=1'),
    pg_temp.t('9 operador continua a criar trabalho de terreno', op, format('insert into trabalhos_terreno (empresa_id, encomenda_id, tipo) values (%L, %L, ''entrega'')', 'b0000000-0000-4000-8000-000000000001', k), 'alteradas=1')
  ] loop
    if r like 'OK|%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' ' || r || ';'; end if;
  end loop;

  -- 10: nenhuma política DELETE nas 5 tabelas de prova
  select count(*) into n from pg_policies where schemaname = 'public' and cmd in ('DELETE', 'ALL')
    and tablename in ('entregas', 'recibos_armazem', 'declaracoes_carga', 'manifestos', 'trabalhos_terreno');
  if n = 0 then ok := ok + 1; else falhas := falhas + 1; o := o || ' 10 políticas DELETE/ALL=' || n || ';'; end if;
  -- 11: rasto da remoção do manifesto em rascunho, com empresa e utilizador
  if exists (select 1 from auditoria where entidade = 'manifesto_encomendas' and acao = 'delete' and user_id = arm
             and empresa_id = 'b0000000-0000-4000-8000-000000000001' and entidade_id = 'f7800000-0000-4000-8000-000000000002:' || k) then ok := ok + 1;
  else falhas := falhas + 1; o := o || ' 11 sem auditoria da remoção;'; end if;
  -- 12: rasto da alteração do recibo, com antes/depois
  if exists (select 1 from auditoria where entidade = 'recibos_armazem' and acao = 'update' and user_id = arm
             and antes->>'localizacao' = 'A1' and depois->>'localizacao' = 'B2' and empresa_id = 'b0000000-0000-4000-8000-000000000001') then ok := ok + 1;
  else falhas := falhas + 1; o := o || ' 12 sem auditoria da alteração;'; end if;
  -- 13: a função do gatilho não é executável pela API
  if not has_function_privilege('authenticated', 'private.auditar_prova()', 'EXECUTE') then ok := ok + 1;
  else falhas := falhas + 1; o := o || ' 13 auditar_prova executável;'; end if;
  -- 14: as provas continuam lá
  if (select count(*) from entregas where encomenda_id = k) = 1 and (select count(*) from manifestos where numero like 'MAN-T78-%') = 2 then ok := ok + 1;
  else falhas := falhas + 1; o := o || ' 14 provas desapareceram;'; end if;
  raise notice '%', coalesce(nullif(o, ''), ' sem falhas');
  raise exception 'RELATORIO ok=% falhas=%', ok, falhas;
end $teste$;
rollback;
