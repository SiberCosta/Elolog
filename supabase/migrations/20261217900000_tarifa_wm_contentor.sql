-- Tarifas W/M e por contentor (auditoria 17/12: AUD-081, P1; decisão E4, opção recomendada).
-- Antes: private.tarifa_medida tratava 'wm' e 'contentor' como volume (m³). Uma tarifa W/M cobrava só o volume, mesmo
-- quando o peso era maior; uma tarifa «por contentor» multiplicava o preço pelos m³ em vez do número de contentores.
-- Agora (regra marítima habitual):
--  'wm'        → a maior de: peso em toneladas (kg / 1000) ou volume em m³ (1 t = 1 m³). A equivalência pode mudar na
--                tarifa com regras.wmKgPorM3 (kg que valem 1 m³; por omissão 1000).
--  'contentor' → número de unidades (quantidade = número de contentores).
-- Os outros métodos não mudam. A 17/12 a produção não tem nenhuma tarifa W/M nem por contentor (só 'volume' e 'fixo'):
-- nenhum preço já calculado muda.
create or replace function private.tarifa_medida(p_metodo public.metodo_cobranca, p_regras jsonb, q integer, peso numeric, vol numeric)
  returns numeric language sql immutable set search_path to 'public' as $$
  select case p_metodo when 'fixo' then 1
    when 'peso' then greatest(coalesce(peso, 0), coalesce(vol, 0) * coalesce(nullif((p_regras ->> 'volumetricFactor')::numeric, 0), 167))
    when 'unidade' then coalesce(q, 0)::numeric
    when 'contentor' then coalesce(q, 0)::numeric
    when 'wm' then greatest(coalesce(peso, 0) / coalesce(nullif((p_regras ->> 'wmKgPorM3')::numeric, 0), 1000), coalesce(vol, 0))
    else coalesce(vol, 0) end $$;
alter function private.tarifa_medida(public.metodo_cobranca, jsonb, integer, numeric, numeric) owner to postgres;

-- O mesmo erro existia em private.preco_com_tarifa (usada ao aceitar uma simulação com tarifa do prestador). Passa a usar a
-- mesma medida (uma só regra para todos os caminhos); fixo, peso, unidade e volume dão exatamente o mesmo resultado que antes.
create or replace function private.preco_com_tarifa(t public.tarifas, p_quantidade integer, p_peso_kg numeric, p_volume_m3 numeric)
  returns numeric language sql immutable set search_path to 'public' as $$
  select round(greatest(case t.metodo when 'fixo' then t.valor
                        else private.tarifa_medida(t.metodo, t.regras, p_quantidade, p_peso_kg, p_volume_m3) * t.valor end, t.preco_minimo), 2) $$;
alter function private.preco_com_tarifa(public.tarifas, integer, numeric, numeric) owner to postgres;
