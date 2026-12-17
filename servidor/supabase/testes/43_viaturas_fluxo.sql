-- 43: modelo híbrido C de ponta a ponta (00213–00217): comparação e recomendação, envio, preço abaixo do custo, proposta → encomenda,
-- pesos e permissões. Tudo dentro de uma transação desfeita no fim; um 2.º prestador e as tarifas só existem durante o teste.
-- Resultado em 2026-12-02: ok=14 falhas=2 — as 2 falhas eram do teste (o «cliente» escolhido também era administrador da plataforma);
-- corrigido para escolher um cliente que não é administrador e repetido 3a/8a: recusados (ver relatório no fim de AUDITORIA_INTEGRAL.md).
create temp table t43 (n serial, passo text, ok boolean, info text) on commit drop;
create temp table t43a on commit drop as select e.id p1,
  (select id from funcionarios f where f.empresa_id = e.id and papel = 'admin_empresa' and ativo limit 1) adm,
  (select id from funcionarios f where f.empresa_id = e.id and papel = 'operador' and ativo limit 1) op,
  (select c.id from clientes c where not exists (select 1 from funcionarios f where f.id = c.id)
     and not exists (select 1 from administradores_plataforma ap where ap.user_id = c.id) limit 1) cli,
  (select user_id from administradores_plataforma where ativo limit 1) pa, gen_random_uuid() p2 from empresas_disponiveis e limit 1;
grant all on t43, t43a to authenticated; grant usage on sequence t43_n_seq to authenticated;
create function pg_temp.ok(p text, c boolean, i text) returns void language sql as $f$ insert into t43(passo, ok, info) values (p, coalesce(c, false), i) $f$;
grant execute on function pg_temp.ok(text, boolean, text) to authenticated, anon;   -- funções novas já não são executáveis por PUBLIC (20261217920000)
create function pg_temp.quem(u uuid) returns void language sql as $f$ select set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated', 'aal', 'aal2')::text, true) $f$;
grant execute on function pg_temp.quem(uuid) to authenticated, anon;   -- funções novas já não são executáveis por PUBLIC (20261217920000)
-- 2.º prestador ativo (só nesta transação) e tarifas de teste
insert into empresas (id, nome, nif, email, estado) select p2, 'T43 Prestador B', '999999990', 't43@exemplo.invalid', 'aprovada' from t43a;
insert into subscricoes (empresa_id, plano_id, estado, valor) select p2, (select id from planos limit 1), 'ativa', 0 from t43a;
insert into tarifas_viaturas (empresa_id, nome, metodo, categoria, preco, taxas, seguro_pct, seguro_minimo, inoperacional_valor, custo_operacional, prazo_dias, modalidade, servicos_incluidos)
select p1, 'T43 Ligeiro A', 'categoria', 'ligeiro', 900, '[{"nome":"Porto","tipo":"fixo","valor":50},{"nome":"Documentação","tipo":"percentual","valor":5}]', 1.5, 30, 150, 40, 21, 'Ro-Ro', '{Ro-Ro,Desalfandegamento}' from t43a;
insert into tarifas_viaturas (empresa_id, nome, metodo, categoria, preco, prazo_dias, modalidade, servicos_incluidos) select p2, 'T43 Ligeiro B', 'categoria', 'ligeiro', 800, 30, 'Contentor', '{Ro-Ro}' from t43a;
insert into tarifas_viaturas (empresa_id, nome, metodo, categoria, prazo_dias) select p1, 'T43 Pesado A', 'cotacao', 'pesado', 35 from t43a;
delete from sessoes_empresa where user_id in (select adm from t43a union select op from t43a);
insert into sessoes_empresa (user_id, empresa_id, valida_ate) select x, (select p1 from t43a), now() + interval '1 hour' from (select adm x from t43a union all select op from t43a) s;
set local role authenticated;
do $t$
declare a t43a; r record; pc jsonb := '{"origem":"Lisboa","destino":"São Tomé","tipo_carga":"Veículo","valor_declarado":10000,"viatura":{"categoria":"ligeiro","operacional":true}}';
        s simulacoes; enc encomendas; x text; t1 numeric; t2 numeric; rec uuid;
begin
  select * into a from t43a;
  -- 1. comparação: as duas propostas aparecem; A (mais cara, mais serviços e mais rápida) é a recomendada com os pesos de origem
  perform pg_temp.quem(a.cli);
  select string_agg(prestador_nome || '=' || preco_final || ' pts ' || pontuacao || case when recomendado then ' ★' else '' end, '; ' order by prestador_nome), count(*),
         max(prestador_id::text) filter (where recomendado) into x, t1, rec from public.precos_comparar(pc);
  perform pg_temp.ok('1 comparação mostra todas e recomenda pela pontuação', t1 = 2 and rec = a.p1::text::uuid, x);
  select pontuacao into t1 from public.precos_comparar(pc) where prestador_id = a.p1;
  -- 2. a comissão não mexe na recomendação: comissão de 30 % só para A (incluída) → mesma pontuação
  perform pg_temp.quem(a.pa);
  insert into regras_comissao (empresa_id, escopo, evento, tipo_valor, valor, nome, apresentacao, prioridade, motivo_alteracao) values (a.p1, 'encomenda', 'aprovacao', 'percentagem', 30, 'T43', 'incluida', 5, 'Teste 43 (desfeito)');
  perform pg_temp.quem(a.cli);
  select pontuacao into t2 from public.precos_comparar(pc) where prestador_id = a.p1;
  perform pg_temp.ok('2 comissão diferente não muda a pontuação', t1 = t2, t1 || ' / ' || t2);
  perform pg_temp.quem(a.pa); update regras_comissao set ativa = false, motivo_alteracao = 'Teste 43: desligar' where nome = 'T43';  -- as regras já não se apagam
  -- 3. pesos: só a Elolog, inteiros que somam 100; com preço 70 a mais barata (B) passa a recomendada
  perform pg_temp.quem(a.cli);
  begin perform public.guardar_recomendacao_pesos('{"preco":70,"fiabilidade":10,"prazo":10,"servicos":10}', 'teste'); perform pg_temp.ok('3a cliente muda pesos', false, 'aceitou');
  exception when others then perform pg_temp.ok('3a cliente não muda pesos', true, sqlerrm); end;
  perform pg_temp.quem(a.pa);
  begin perform public.guardar_recomendacao_pesos('{"preco":70,"fiabilidade":10,"prazo":10,"servicos":9}', 'teste 43'); perform pg_temp.ok('3b soma 99 recusada', false, 'aceitou');
  exception when others then perform pg_temp.ok('3b soma 99 recusada', true, sqlerrm); end;
  perform public.guardar_recomendacao_pesos('{"preco":70,"fiabilidade":10,"prazo":10,"servicos":10}', 'teste 43');
  perform pg_temp.quem(a.cli);
  select prestador_id into rec from public.precos_comparar(pc) where recomendado;
  perform pg_temp.ok('3c com preço a 70 % recomenda a mais barata', rec = a.p2, rec::text);
  -- 4. só cotações (pesado): ninguém é recomendado e todas ficam «pendentes»
  select count(*) filter (where recomendado), count(*) filter (where not disponivel) into t1, t2
    from public.precos_comparar(pc || '{"viatura":{"categoria":"pesado","operacional":true}}');
  perform pg_temp.ok('4 sem preço confirmado não há recomendada', t1 = 0 and t2 = 2, 'recomendadas=' || t1 || ' pendentes=' || t2);
  -- 5. envio com viatura: preço = comparação; custo total guardado
  insert into simulacoes (cliente_id, origem, destino, tipo_carga, descricao, quantidade, peso_kg, volume_m3, valor_declarado, viatura)
  values (a.cli, 'Lisboa', 'São Tomé', 'Veículo', 'T43 (desfeito)', 1, 1100, 0, 10000, '{"categoria":"ligeiro","operacional":true}') returning * into s;
  s := public.enviar_simulacao(s.id, a.p1);
  perform pg_temp.ok('5 envio com viatura', s.preco_estimado = 1185 and (s.preco_detalhe ->> 'custo_total')::numeric = 1035, s.preco_estimado || ' custo=' || (s.preco_detalhe ->> 'custo_total'));
  -- 6. operador abaixo do custo: recusado; com autorização do administrador: aceite e a encomenda leva a viatura
  perform pg_temp.quem(a.op);
  begin perform public.aceitar_simulacao(s.id, 900); perform pg_temp.ok('6a operador abaixo do custo sem autorização', false, 'aceitou');
  exception when others then perform pg_temp.ok('6a operador abaixo do custo sem autorização', true, sqlerrm); end;
  begin perform public.autorizar_preco_abaixo_custo(s.id, 900, 'operador tenta'); perform pg_temp.ok('6b operador não autoriza', false, 'aceitou');
  exception when others then perform pg_temp.ok('6b operador não autoriza', true, sqlerrm); end;
  perform pg_temp.quem(a.adm); perform public.autorizar_preco_abaixo_custo(s.id, 900, 'Cliente frequente: campanha T43');
  perform pg_temp.quem(a.op); enc := public.aceitar_simulacao(s.id, 900);
  perform pg_temp.ok('6c com autorização: encomenda com viatura', enc.preco_total = 900 and enc.viatura ->> 'categoria' = 'ligeiro', enc.codigo || ' ' || enc.preco_total);
  perform pg_temp.ok('6d aceite sem regra ativa: sem comissão', (enc.preco_detalhe ->> 'comissao')::numeric = 0, enc.codigo || ' com=' || (enc.preco_detalhe ->> 'comissao'));
  -- o administrador da plataforma configura a comissão de 8 % (decisão do Siber: só cobra a partir daí; desfeito no fim)
  perform pg_temp.quem(a.pa);
  insert into regras_comissao (empresa_id, escopo, evento, tipo_valor, valor, nome, apresentacao, prioridade, motivo_alteracao) values (null, 'encomenda', 'aprovacao', 'percentagem', 8, 'T43 8 %', 'incluida', 0, 'Teste 43 (desfeito)');
  -- 7. preço acima → proposta com prazo/serviços; o cliente aceita; detalhe congelado e comissão contada uma vez
  perform pg_temp.quem(a.cli);
  insert into simulacoes (cliente_id, origem, destino, tipo_carga, descricao, quantidade, valor_declarado, viatura)
  values (a.cli, 'Lisboa', 'São Tomé', 'Veículo', 'T43b (desfeito)', 1, 10000, '{"categoria":"ligeiro","operacional":true}') returning * into s;
  s := public.enviar_simulacao(s.id, a.p1);
  perform pg_temp.quem(a.op); perform public.aceitar_simulacao(s.id, 1300);
  perform pg_temp.quem(a.cli);
  select * into r from propostas where simulacao_id = s.id and estado = 'enviada';
  perform pg_temp.ok('7a proposta com prazo e serviços', (r.prazo_detalhe ->> 'prazo_dias')::int = 21 and r.prazo_dias = 21, coalesce(r.prazo_detalhe::text, 'sem'));
  enc := public.aceitar_proposta(r.id);
  perform pg_temp.ok('7b encomenda: viatura, preço congelado, comissão 8 % uma vez', enc.viatura is not null and enc.preco_detalhe ? 'congelado_em'
          and (enc.preco_detalhe ->> 'comissao')::numeric = 104, enc.codigo || ' com=' || (enc.preco_detalhe ->> 'comissao'));
  -- 8. permissões nas tarifas de viaturas
  perform pg_temp.quem(a.cli);
  begin insert into tarifas_viaturas (empresa_id, nome, metodo, categoria, preco) values (a.p1, 'X', 'categoria', 'mota', 1); perform pg_temp.ok('8a cliente cria tarifa', false, 'aceitou');
  exception when others then perform pg_temp.ok('8a cliente não cria tarifa', true, sqlerrm); end;
  perform pg_temp.quem(a.op);
  begin insert into tarifas_viaturas (empresa_id, nome, metodo, categoria, preco) values (a.p1, 'X', 'categoria', 'mota', 1); perform pg_temp.ok('8b operador cria tarifa', false, 'aceitou');
  exception when others then perform pg_temp.ok('8b operador não cria tarifa', true, sqlerrm); end;
  perform pg_temp.quem(a.adm);
  insert into tarifas_viaturas (empresa_id, nome, metodo, categoria, preco) values (a.p1, 'T43 Mota', 'categoria', 'mota', 300);
  perform pg_temp.ok('8c administrador da empresa cria tarifa', exists (select 1 from tarifas_viaturas where nome = 'T43 Mota' and estado = 'aprovada'), 'ok');
  begin insert into tarifas_viaturas (empresa_id, nome, metodo, categoria, preco) values (a.p2, 'X', 'categoria', 'mota', 1); perform pg_temp.ok('8d cria tarifa de outra empresa', false, 'aceitou');
  exception when others then perform pg_temp.ok('8d não cria tarifa de outra empresa', true, sqlerrm); end;
  raise exception E'RELATORIO ok=% falhas=%\n%', (select count(*) from t43 where ok), (select count(*) from t43 where not ok),
    (select string_agg(n || '. ' || case when ok then 'OK ' else 'FALHA ' end || passo || ' → ' || coalesce(info, ''), E'\n' order by n) from t43);
end $t$;
