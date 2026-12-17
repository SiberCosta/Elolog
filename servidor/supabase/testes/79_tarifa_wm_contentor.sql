-- Teste 79: migração 20261217900000 (AUD-081): medida das tarifas W/M e por contentor; os outros métodos não mudam.
-- Só funções puras; transação desfeita no fim.
begin;
do $teste$
declare ok int := 0; falhas int := 0; o text := ''; r record;
  tar constant text := '{"metodo":"%s","valor":%s,"preco_minimo":%s,"regras":{}}';
begin
  for r in select * from (values
    ('1 W/M: peso maior (2 500 kg = 2,5 t > 1,2 m³)', private.tarifa_medida('wm', '{}', 1, 2500, 1.2), 2.5::numeric),
    ('2 W/M: volume maior (500 kg = 0,5 t < 3 m³)', private.tarifa_medida('wm', '{}', 1, 500, 3), 3::numeric),
    ('3 W/M: equivalência própria (500 kg = 1 m³)', private.tarifa_medida('wm', '{"wmKgPorM3":500}', 1, 1000, 1), 2::numeric),
    ('4 W/M: sem peso nem volume = 0', private.tarifa_medida('wm', '{}', 1, null, null), 0::numeric),
    ('5 contentor: conta unidades, não m³', private.tarifa_medida('contentor', '{}', 2, 20000, 60), 2::numeric),
    ('6 volume não muda', private.tarifa_medida('volume', '{}', 5, 900, 3), 3::numeric),
    ('7 peso não muda (volumétrico 167)', private.tarifa_medida('peso', '{}', 1, 100, 1), 167::numeric),
    ('8 unidade não muda', private.tarifa_medida('unidade', '{}', 4, 100, 1), 4::numeric),
    ('9 fixo não muda', private.tarifa_medida('fixo', '{}', 4, 100, 1), 1::numeric),
    ('10 tarifa_preco W/M 100 €/t·m³', private.tarifa_preco('wm', 100, 0, null, '{}', 1, 2500, 1.2), 250::numeric),
    ('11 tarifa_preco contentor 1 500 €', private.tarifa_preco('contentor', 1500, 0, null, '{}', 2, 0, 60), 3000::numeric),
    ('12 preco_com_tarifa contentor', private.preco_com_tarifa(jsonb_populate_record(null::tarifas, format(tar, 'contentor', 1500, 0)::jsonb), 2, 0, 60), 3000::numeric),
    ('13 preco_com_tarifa W/M com mínimo', private.preco_com_tarifa(jsonb_populate_record(null::tarifas, format(tar, 'wm', 100, 400)::jsonb), 1, 500, 3), 400::numeric),
    ('14 preco_com_tarifa volume igual ao antigo', private.preco_com_tarifa(jsonb_populate_record(null::tarifas, format(tar, 'volume', 250, 400)::jsonb), 2, 0, 3), 750::numeric),
    ('15 preco_com_tarifa peso igual ao antigo', private.preco_com_tarifa(jsonb_populate_record(null::tarifas, format(tar, 'peso', 2, 0)::jsonb), 1, 100, 1), 334::numeric),
    ('16 preco_com_tarifa fixo igual ao antigo', private.preco_com_tarifa(jsonb_populate_record(null::tarifas, format(tar, 'fixo', 80, 0)::jsonb), 3, 10, 1), 80::numeric)
  ) v(nome, obtido, esperado) loop
    if r.obtido = r.esperado then ok := ok + 1; else falhas := falhas + 1; o := o || ' ' || r.nome || ' (obtido ' || coalesce(r.obtido::text, 'null') || ');'; end if;
  end loop;
  raise notice '%', coalesce(nullif(o, ''), ' sem falhas');
  raise exception 'RELATORIO ok=% falhas=%', ok, falhas;
end $teste$;
rollback;
