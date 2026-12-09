-- 42: motor de preço de viaturas e separação financeira (00213–00217). Corre depois das migrações, numa transação desfeita no fim.
-- Tarifas e regra de comissão de teste criadas só dentro da transação, na empresa aprovada (dados sintéticos no CI). Relatório na exceção final.
-- Resultado em 2026-12-02 (com 00213–00217 aplicadas na mesma transação): ok=15 falhas=0 (o 5 falhava só por comparar texto «1200.00»).
create temp table t42 (n serial, passo text, ok boolean, info text) on commit drop;
create function pg_temp.ok(p text, c boolean, i text) returns void language sql as $f$ insert into t42(passo, ok, info) values (p, coalesce(c, false), i) $f$;
do $t$
declare e uuid := (select id from empresas_disponiveis limit 1); v jsonb; m jsonb; d jsonb; tv tarifas_viaturas; nv tarifas_viaturas; x text; com_antes int;
begin
  -- decisão do Siber (05/12/2026): sem comissão enquanto o administrador não a configurar na plataforma (a 00217 não é aplicada)
  select count(*) into com_antes from regras_comissao where ativa;
  perform pg_temp.ok('0a sem regra de comissão configurada', com_antes = 0, com_antes::text);
  -- tarifas de teste
  insert into tarifas_viaturas (empresa_id, nome, metodo, categoria, preco, taxas, seguro_pct, seguro_minimo, inoperacional_tipo, inoperacional_valor,
                                custo_operacional, prazo_dias, modalidade, servicos_incluidos, exclusoes, destino)
  values (e, 'T42 Ligeiro', 'categoria', 'ligeiro', 900, '[{"nome":"Porto","tipo":"fixo","valor":50},{"nome":"Documentação","tipo":"percentual","valor":5}]',
          1.5, 30, 'fixo', 150, 40, 21, 'Ro-Ro', '{Ro-Ro,Desalfandegamento}', '{Seguro de conteúdo}', 'São Tomé') returning * into tv;
  insert into tarifas_viaturas (empresa_id, nome, metodo, marca, modelo, preco) values (e, 'T42 Hilux', 'marca_modelo', 'Toyota', 'Hilux', 1200);
  insert into tarifas_viaturas (empresa_id, nome, metodo, marca, preco) values (e, 'T42 Toyota', 'marca_modelo', 'Toyota', 1100);
  insert into tarifas_viaturas (empresa_id, nome, metodo, preco_m3, comprimento_max, largura_max, altura_max, destino) values (e, 'T42 Medidas', 'dimensoes', 60, 5.5, 2.2, 2.2, 'Luanda');
  insert into tarifas_viaturas (empresa_id, nome, metodo, preco_m3, preco_minimo, destino) values (e, 'T42 Volume', 'volume_m3', 55, 600, 'Praia');
  insert into tarifas_viaturas (empresa_id, nome, metodo, contentor, preco, destino, prazo_dias) values (e, 'T42 Contentor 40', 'contentor', '40', 2500, 'Bissau', 30);
  insert into tarifas_viaturas (empresa_id, nome, metodo, categoria, prazo_dias, modalidade) values (e, 'T42 Pesados', 'cotacao', 'pesado', 35, 'Contentor');

  -- 0b. sem regra: comissão 0 e o prestador recebe o preço todo
  m := private.motor_preco_v(e, null, 'Lisboa', 'São Tomé', 'Veículo', 1, 1100, 0, 0, null, '{"categoria":"ligeiro","marca":"Renault","modelo":"Clio","operacional":true}', 10000);
  perform pg_temp.ok('0b sem regra: comissão 0', (m ->> 'comissao')::numeric = 0 and (m ->> 'preco_final')::numeric = 1185 and (m ->> 'valor_liquidar')::numeric = 1185,
          format('com=%s final=%s liq=%s', m ->> 'comissao', m ->> 'preco_final', m ->> 'valor_liquidar'));
  -- o administrador da plataforma configura a regra de 8 % (só nesta transação); daqui em diante os valores contam com ela
  insert into regras_comissao (empresa_id, escopo, evento, tipo_valor, valor, ativa, nome, apresentacao, prioridade, motivo_alteracao)
  values (null, 'encomenda', 'aprovacao', 'percentagem', 8, true, 'Comissão de referência Elolog (8 %)', 'incluida', 0, 'Teste 42: o administrador ativa a regra (desfeito)');
  -- 1. sem dados de viatura: igual ao motor antigo
  m := private.motor_preco_v(e, null, 'Lisboa', 'São Tomé', 'Comercial', 2, 120, 0.4, 0, 'teste', null, null);
  d := private.motor_preco_d(e, null, 'Lisboa', 'São Tomé', 'Comercial', 2, 120, 0.4, 0, 'teste');
  perform pg_temp.ok('1 sem viatura = motor antigo', (m ->> 'preco_final') is not distinct from (d ->> 'preco_final') and (m ->> 'disponivel') = (d ->> 'disponivel'),
          coalesce(m ->> 'preco_final', m ->> 'mensagem'));
  -- 2. categoria, operacional: 900 + 50 + 45 = 995; seguro 150; op 40; comissão 8 % de 995 = 79,60; final 1185; liquidar 1105,40
  v := '{"categoria":"ligeiro","marca":"Renault","modelo":"Clio","operacional":true}';
  m := private.motor_preco_v(e, null, 'Lisboa', 'São Tomé', 'Veículo', 1, 1100, 0, 0, null, v, 10000);
  perform pg_temp.ok('2 ligeiro operacional', (m ->> 'custo_prestador')::numeric = 995 and (m ->> 'seguro')::numeric = 150 and (m ->> 'comissao')::numeric = 79.60
          and (m ->> 'preco_final')::numeric = 1185 and (m ->> 'valor_liquidar')::numeric = 1105.40 and (m ->> 'prazo_dias')::int = 21,
          format('custo=%s seg=%s com=%s final=%s liq=%s', m ->> 'custo_prestador', m ->> 'seguro', m ->> 'comissao', m ->> 'preco_final', m ->> 'valor_liquidar'));
  -- 3. inoperacional: +150 no custo; comissão sobre 1145 = 91,60
  m := private.motor_preco_v(e, null, 'Lisboa', 'São Tomé', 'Veículo', 1, 1100, 0, 0, null, v || '{"operacional":false}', 10000);
  perform pg_temp.ok('3 inoperacional', (m ->> 'custo_prestador')::numeric = 1145 and (m ->> 'comissao')::numeric = 91.60 and (m ->> 'preco_final')::numeric = 1335,
          format('custo=%s com=%s final=%s', m ->> 'custo_prestador', m ->> 'comissao', m ->> 'preco_final'));
  -- 4. falta «anda?» e falta valor declarado → cotação, sem preço
  m := private.motor_preco_v(e, null, 'Lisboa', 'São Tomé', 'Veículo', 1, 0, 0, 0, null, '{"categoria":"ligeiro"}', 10000);
  perform pg_temp.ok('4a falta operacional → cotação', (m ->> 'disponivel') = 'false' and m ->> 'preco_final' is null, m ->> 'mensagem');
  m := private.motor_preco_v(e, null, 'Lisboa', 'São Tomé', 'Veículo', 1, 0, 0, 0, null, v, null);
  perform pg_temp.ok('4b falta valor declarado → cotação', (m ->> 'disponivel') = 'false', m ->> 'mensagem');
  -- 5. marca/modelo tem prioridade: Hilux 1200; Corolla → Toyota 1100
  m := private.motor_preco_v(e, null, 'Lisboa', 'Lisboa', 'Veículo', 1, 0, 0, 0, null, '{"categoria":"ligeiro","marca":"toyota","modelo":"HILUX"}', null);
  x := m ->> 'preco_base';
  m := private.motor_preco_v(e, null, 'Lisboa', 'Lisboa', 'Veículo', 1, 0, 0, 0, null, '{"categoria":"ligeiro","marca":"Toyota","modelo":"Corolla"}', null);
  perform pg_temp.ok('5 marca/modelo antes da categoria', x::numeric = 1200 and (m ->> 'preco_base')::numeric = 1100, x || ' / ' || coalesce(m ->> 'preco_base', m ->> 'mensagem'));
  -- 6. dimensões: 4,5 × 1,8 × 1,5 = 12,15 m³ × 60 = 729; demasiado alta → cotação; sem medidas → cotação
  m := private.motor_preco_v(e, null, 'Lisboa', 'Luanda', 'Veículo', 1, 0, 0, 0, null, '{"comprimento_m":4.5,"largura_m":1.8,"altura_m":1.5}', null);
  d := private.motor_preco_v(e, null, 'Lisboa', 'Luanda', 'Veículo', 1, 0, 0, 0, null, '{"comprimento_m":4.5,"largura_m":1.8,"altura_m":2.5}', null);
  x := private.motor_preco_v(e, null, 'Lisboa', 'Luanda', 'Veículo', 1, 0, 0, 0, null, '{"categoria":"suv"}', null) ->> 'disponivel';
  perform pg_temp.ok('6 dimensões', (m ->> 'preco_base')::numeric = 729 and (d ->> 'disponivel') = 'false' and x = 'false', m ->> 'preco_base' || ' / ' || (d ->> 'mensagem'));
  -- 7. volume com mínimo: 10 m³ × 55 = 550 → mínimo 600
  m := private.motor_preco_v(e, null, 'Lisboa', 'Praia', 'Veículo', 1, 0, 0, 0, null, '{"volume_m3":10}', null);
  perform pg_temp.ok('7 volume com mínimo', (m ->> 'preco_base')::numeric = 600, m ->> 'preco_base');
  -- 8. contentor 40'
  m := private.motor_preco_v(e, null, 'Lisboa', 'Bissau', 'Veículo', 1, 0, 0, 0, null, '{"contentor":"40"}', null);
  perform pg_temp.ok('8 contentor', (m ->> 'preco_base')::numeric = 2500 and (m ->> 'prazo_dias')::int = 30, m ->> 'preco_base');
  -- 9. pesado → cotação manual, com prazo e modalidade da tarifa
  m := private.motor_preco_v(e, null, 'Lisboa', 'São Tomé', 'Veículo', 1, 0, 0, 0, null, '{"categoria":"pesado","operacional":true}', 50000);
  perform pg_temp.ok('9 cotação manual (pesado)', (m ->> 'disponivel') = 'false' and (m ->> 'prazo_dias')::int = 35 and m ->> 'preco_final' is null, m ->> 'mensagem');
  -- 10. tarifa em vigor não muda de preço; nova versão guarda histórico e substitui
  begin update tarifas_viaturas set preco = 1 where id = tv.id; perform pg_temp.ok('10a mudar preço em vigor é recusado', false, 'aceitou');
  exception when others then perform pg_temp.ok('10a mudar preço em vigor é recusado', true, sqlerrm); end;
  nv := public.viatura_nova_versao(tv.id, '{"preco":950}', 'Teste 42: nova versão');
  perform pg_temp.ok('10b nova versão', nv.versao = 2 and nv.preco = 950 and (select estado from tarifas_viaturas where id = tv.id) = 'substituida'
          and (select count(*) from tarifas_historico where registo_id in (tv.id, nv.id)) >= 3, 'v' || nv.versao);
  m := private.motor_preco_v(e, null, 'Lisboa', 'São Tomé', 'Veículo', 1, 0, 0, 0, null, v, 10000);
  perform pg_temp.ok('10c preço novo só na nova versão', (m ->> 'preco_base')::numeric = 950, m ->> 'preco_base');
  -- 11. comissão separada: soma ao preço, não ao líquido, e continua a ser cobrada uma só vez
  update regras_comissao set apresentacao = 'separada', motivo_alteracao = 'Teste 42: comissão separada' where empresa_id is null and ativa and valor = 8;
  m := private.motor_preco_v(e, null, 'Lisboa', 'São Tomé', 'Veículo', 1, 0, 0, 0, null, v, 10000);
  perform pg_temp.ok('11 comissão separada', (m ->> 'preco_final')::numeric = (m ->> 'custo_prestador')::numeric + 150 + 40 + (m ->> 'comissao')::numeric
          and (m ->> 'valor_liquidar')::numeric = (m ->> 'custo_prestador')::numeric + 190, format('final=%s liq=%s com=%s', m ->> 'preco_final', m ->> 'valor_liquidar', m ->> 'comissao'));
  raise exception E'RELATORIO ok=% falhas=%\n%', (select count(*) from t42 where ok), (select count(*) from t42 where not ok),
    (select string_agg(n || '. ' || case when ok then 'OK ' else 'FALHA ' end || passo || ' → ' || coalesce(info, ''), E'\n' order by n) from t42);
end $t$;
