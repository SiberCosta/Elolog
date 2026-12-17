-- Teste 80: migração 20261217910000 (AUD-023, AUD-071, AUD-024): estados finais e dados da encomenda protegidos.
-- Transação desfeita no fim.
begin;
set local session_replication_role = replica;   -- preparação sem gatilhos
do $prep$
declare ea constant uuid := 'b0000000-0000-4000-8000-000000000001';
begin
  insert into encomendas (id, codigo, empresa_id, cliente_nome, origem, destino, quantidade, preco_total, estado, moeda, criada_no_terreno) values
    ('f8000000-0000-4000-8000-000000000001', 'EL-T80-ENT', ea, 'Cliente T80', 'Lisboa', 'São Tomé', 1, 100, 'entregue', 'EUR', false),
    ('f8000000-0000-4000-8000-000000000002', 'EL-T80-TRA', ea, 'Cliente T80', 'Lisboa', 'São Tomé', 1, 100, 'em_transito', 'EUR', false),
    ('f8000000-0000-4000-8000-000000000003', 'EL-T80-REC', ea, 'Cliente T80', 'Lisboa', 'São Tomé', 1, 100, 'recolha', 'EUR', false),
    ('f8000000-0000-4000-8000-000000000004', 'EL-T80-TER', ea, 'Cliente T80', 'Lisboa', 'São Tomé', 1, 100, 'recolha', 'EUR', true),
    ('f8000000-0000-4000-8000-000000000005', 'EL-T80-TE2', ea, 'Cliente T80', 'Lisboa', 'São Tomé', 1, 100, 'recolha', 'EUR', true);
  insert into trabalhos_terreno (id, empresa_id, encomenda_id, tipo, estado) values
    ('f8000000-0000-4000-8000-000000000014', ea, 'f8000000-0000-4000-8000-000000000004', 'recolha', 'concluida');
  insert into comprovativos_terreno (id_local, trabalho_id, encomenda_id, empresa_id, tipo, resultado, recebido_por, assinatura, feito_em, criado_por)
    values (gen_random_uuid(), 'f8000000-0000-4000-8000-000000000014', 'f8000000-0000-4000-8000-000000000004', ea, 'recolha', 'recolhido',
            'Cliente T80', 'data:image/png;base64,AAAA', now(), 'e0000000-0000-4000-8000-000000000002');
  insert into sessoes_empresa (user_id, empresa_id, valida_ate)
    values ('e0000000-0000-4000-8000-000000000002', ea, now() + interval '1 hour') on conflict do nothing;
end $prep$;
set local session_replication_role = origin;

do $teste$
declare
  op constant uuid := 'e0000000-0000-4000-8000-000000000002';
  r text; o text := ''; ok int := 0; falhas int := 0; e encomendas; f text[];
begin
  -- t(nome, utilizador ou null = postgres, sql, esperado): 'erro:texto' | 'alteradas=N'
  execute $f$ create function pg_temp.t(p_nome text, p_user uuid, p_sql text, p_esperado text)
  returns text language plpgsql as $b$ declare v_n bigint; v_ok boolean := false; v_det text := ''; begin
    if p_user is not null then
      perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
      set local role authenticated;
    end if;
    begin
      execute p_sql; get diagnostics v_n = row_count;
      v_ok := p_esperado = 'alteradas=' || v_n; v_det := 'alteradas=' || v_n;
    exception when others then
      v_ok := p_esperado like 'erro:%' and sqlerrm ilike '%' || substr(p_esperado, 6) || '%'; v_det := left(sqlerrm, 120);
    end;
    if p_user is not null then reset role; perform set_config('request.jwt.claims', '', true); end if;
    return case when v_ok then 'OK' else 'FALHA' end || '|' || p_nome || ' (' || v_det || ')'; end $b$ $f$;

  foreach r in array array[
    pg_temp.t('1 levantada: preço não muda nem pelo servidor', null, 'update encomendas set preco_total = 90 where codigo = ''EL-T80-ENT''', 'erro:levantada'),
    pg_temp.t('2 levantada: destino não muda nem pelo servidor', null, 'update encomendas set destino = ''Neves'' where codigo = ''EL-T80-ENT''', 'erro:já não podem mudar'),
    pg_temp.t('3 levantada: observações continuam editáveis', null, 'update encomendas set observacoes = ''nota final'' where codigo = ''EL-T80-ENT''', 'alteradas=1'),
    pg_temp.t('4 em trânsito: operador não muda o destino pela API', op, 'update encomendas set destino = ''Neves'' where codigo = ''EL-T80-TRA''', 'erro:já foi expedida'),
    pg_temp.t('5 em trânsito: operador não muda o valor declarado pela API', op, 'update encomendas set valor_declarado = 1 where codigo = ''EL-T80-TRA''', 'erro:já foi expedida'),
    pg_temp.t('6 em trânsito: o servidor ainda pode (regras próprias)', null, 'update encomendas set destino = ''Neves'' where codigo = ''EL-T80-TRA''', 'alteradas=1'),
    pg_temp.t('7 em recolha: operador muda o destino', op, 'update encomendas set destino = ''Neves'' where codigo = ''EL-T80-REC''', 'alteradas=1'),
    pg_temp.t('8 operador não escreve o hash do PIN', op, 'update encomendas set pin_validacao_hash = ''x'' where codigo = ''EL-T80-REC''', 'erro:permission denied'),
    pg_temp.t('9 operador não escreve a assinatura', op, 'update encomendas set assinatura_documento_id = null where codigo = ''EL-T80-REC''', 'erro:permission denied'),
    pg_temp.t('10 receção recusada depois de expedida', null, 'insert into recibos_armazem (encomenda_id, confirmado, quantidade_recebida) values (''f8000000-0000-4000-8000-000000000002'', true, 1)', 'erro:já saiu do armazém'),
    pg_temp.t('11 receção aceite em recolha', null, 'insert into recibos_armazem (encomenda_id, confirmado, quantidade_recebida) values (''f8000000-0000-4000-8000-000000000003'', true, 1)', 'alteradas=1')
  ] loop
    if r like 'OK|%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' ' || r || ';'; end if;
  end loop;

  -- 12: auditoria regista a mudança de destino (antes não registava)
  if exists (select 1 from auditoria where entidade = 'encomendas' and entidade_id = 'f8000000-0000-4000-8000-000000000003'
             and antes->>'destino' = 'São Tomé' and depois->>'destino' = 'Neves' and user_id = op) then ok := ok + 1;
  else falhas := falhas + 1; o := o || ' 12 destino sem auditoria;'; end if;
  -- 13: o hash do PIN não vai para a auditoria
  if not exists (select 1 from auditoria where entidade = 'encomendas' and (antes ? 'pin_validacao_hash' or depois ? 'pin_validacao_hash')) then ok := ok + 1;
  else falhas := falhas + 1; o := o || ' 13 hash do PIN na auditoria;'; end if;
  -- 14–15: portão do terreno aceita o comprovativo de recolha assinado
  select * into e from encomendas where codigo = 'EL-T80-TER';
  f := private.encomenda_falta(e, 'armazenamento');
  if not ('assinatura ou PIN do cliente' = any(f)) then ok := ok + 1; else falhas := falhas + 1; o := o || ' 14 comprovativo não conta;'; end if;
  select * into e from encomendas where codigo = 'EL-T80-TE2';
  f := private.encomenda_falta(e, 'armazenamento');
  if 'assinatura ou PIN do cliente' = any(f) then ok := ok + 1; else falhas := falhas + 1; o := o || ' 15 sem assinatura passou;'; end if;
  raise notice '%', coalesce(nullif(o, ''), ' sem falhas');
  raise exception 'RELATORIO ok=% falhas=%', ok, falhas;
end $teste$;
rollback;
