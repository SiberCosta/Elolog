-- v189 — Modelo híbrido C (2/3): motor de preço de viaturas e separação financeira.
-- private.motor_preco_v = motor antigo (motor_preco_d) + tarifas de viaturas, com custo do prestador, comissão (uma só vez),
-- seguro, custos operacionais, preço final e valor a liquidar sempre separados. Sem dados suficientes: cotação manual.

create or replace function private.tarifa_viatura_escolhida(p_empresa uuid, p_origem text, p_destino text, v jsonb)
returns public.tarifas_viaturas language sql stable security definer set search_path = public, extensions as $$
  select t.* from tarifas_viaturas t
   where t.estado = 'aprovada' and (t.empresa_id = p_empresa or t.empresa_id is null)
     and (t.validade_inicio is null or t.validade_inicio <= current_date) and (t.validade_fim is null or t.validade_fim >= current_date)
     and private.rota_bate(t.origem, p_origem) and private.rota_bate(t.destino, p_destino)
     and case t.metodo
           when 'marca_modelo' then private.norm(t.marca) = private.norm(v ->> 'marca') and (t.modelo is null or private.norm(t.modelo) = private.norm(v ->> 'modelo'))
           when 'categoria' then t.categoria = v ->> 'categoria'
           when 'contentor' then coalesce(v ->> 'contentor', '') in ('', t.contentor)
           when 'cotacao' then t.categoria is null or t.categoria = v ->> 'categoria'
           else true end
   order by (t.empresa_id is null),
            case t.metodo when 'marca_modelo' then case when t.modelo is null then 2 else 1 end when 'categoria' then 3 when 'dimensoes' then 4
                          when 'volume_m3' then 5 when 'contentor' then case when v ->> 'contentor' = t.contentor then 3 else 6 end else 7 end,
            t.updated_at desc
   limit 1 $$;

-- preço de uma tarifa de viatura para os dados do pedido; nunca inventa: se faltar um dado de que o método precisa, devolve «falta»
create or replace function private.viatura_preco(t public.tarifas_viaturas, v jsonb, p_valor numeric)
returns jsonb language plpgsql stable set search_path = public as $$
declare c numeric := nullif(v ->> 'comprimento_m', '')::numeric; l numeric := nullif(v ->> 'largura_m', '')::numeric; a numeric := nullif(v ->> 'altura_m', '')::numeric;
        vol numeric := coalesce(nullif(v ->> 'volume_m3', '')::numeric, c * l * a); anda text := v ->> 'operacional';
        base numeric; taxas jsonb := '[]'; tt numeric := 0; x jsonb; m numeric; ino numeric := 0; seg numeric := 0; falta text;
begin
  if t.metodo = 'cotacao' then falta := 'Este prestador cota as viaturas caso a caso.';
  elsif t.metodo = 'volume_m3' and coalesce(vol, 0) <= 0 then falta := 'Indique o volume ou as medidas da viatura.';
  elsif t.metodo = 'dimensoes' and (coalesce(c, 0) <= 0 or coalesce(l, 0) <= 0 or coalesce(a, 0) <= 0) then falta := 'Indique comprimento, largura e altura da viatura.';
  elsif t.metodo = 'dimensoes' and ((t.comprimento_max is not null and c > t.comprimento_max) or (t.largura_max is not null and l > t.largura_max)
                                    or (t.altura_max is not null and a > t.altura_max)) then falta := 'A viatura excede as medidas desta tarifa.';
  elsif t.inoperacional_valor > 0 and anda is null then falta := 'Indique se a viatura anda (operacional) ou não.';
  elsif t.seguro_pct > 0 and coalesce(p_valor, 0) <= 0 then falta := 'Indique o valor declarado da viatura para calcular o seguro.';
  end if;
  if falta is not null then return jsonb_build_object('disponivel', false, 'mensagem', falta); end if;
  base := case when t.metodo in ('volume_m3','dimensoes') then vol * t.preco_m3 else t.preco end;
  base := round(greatest(t.preco_minimo, base), 2); if t.preco_maximo is not null then base := least(base, t.preco_maximo); end if;
  for x in select * from jsonb_array_elements(t.taxas) loop
    m := round(case when x ->> 'tipo' = 'percentual' then base * (x ->> 'valor')::numeric / 100 else (x ->> 'valor')::numeric end, 2);
    tt := tt + m; taxas := taxas || jsonb_build_object('nome', x ->> 'nome', 'tipo', x ->> 'tipo', 'valor', (x ->> 'valor')::numeric, 'montante', m);
  end loop;
  if anda = 'false' then ino := round(case when t.inoperacional_tipo = 'percentual' then base * t.inoperacional_valor / 100 else t.inoperacional_valor end, 2); end if;
  if t.seguro_pct > 0 then seg := round(greatest(t.seguro_minimo, p_valor * t.seguro_pct / 100), 2); end if;
  return jsonb_build_object('disponivel', true, 'base', base, 'taxas', taxas, 'taxas_total', tt, 'inoperacional', ino, 'seguro', seg,
    'custo_operacional', t.custo_operacional, 'volume_m3', vol);
end $$;

-- informação comercial da tarifa (prazo, modalidade, serviços), igual para preço automático e cotação
create or replace function private.viatura_info(t public.tarifas_viaturas) returns jsonb language sql immutable as $$
  select jsonb_build_object('tarifa_viatura_id', t.id, 'prazo_dias', t.prazo_dias, 'modalidade', t.modalidade,
    'servicos_incluidos', to_jsonb(t.servicos_incluidos), 'exclusoes', to_jsonb(t.exclusoes),
    'tarifa_viatura', jsonb_build_object('id', t.id, 'nome', t.nome, 'versao', t.versao, 'metodo', t.metodo, 'categoria', t.categoria, 'marca', t.marca,
      'modelo', t.modelo, 'contentor', t.contentor, 'preco', t.preco, 'preco_m3', t.preco_m3, 'preco_minimo', t.preco_minimo, 'preco_maximo', t.preco_maximo,
      'seguro_pct', t.seguro_pct, 'seguro_minimo', t.seguro_minimo, 'inoperacional_tipo', t.inoperacional_tipo, 'inoperacional_valor', t.inoperacional_valor,
      'taxas', t.taxas, 'custo_operacional', t.custo_operacional, 'validade_fim', t.validade_fim)) $$;

create or replace function private.motor_preco_v(p_empresa uuid, p_servico text, p_origem text, p_destino text, p_tipo_carga text, q integer, peso numeric,
  vol numeric, km numeric, p_descricao text, p_viatura jsonb, p_valor numeric)
returns jsonb language plpgsql stable security definer set search_path = public, extensions as $$
declare t tarifas_viaturas; r jsonb; m jsonb; sup jsonb; c regras_comissao; com numeric; ap text; custo numeric; seg numeric; op numeric;
begin
  if p_viatura is not null then t := private.tarifa_viatura_escolhida(p_empresa, p_origem, p_destino, p_viatura); end if;
  if t.id is null then   -- sem tarifa de viatura: motor de sempre, com os campos financeiros separados
    m := private.motor_preco_d(p_empresa, p_servico, p_origem, p_destino, p_tipo_carga, q, peso, vol, km, p_descricao);
    if not coalesce((m ->> 'disponivel')::boolean, false) then return m; end if;
    custo := (m ->> 'preco_prestador')::numeric + (m ->> 'suplementos_total')::numeric;
    return m || jsonb_build_object('custo_prestador', custo, 'seguro', 0, 'custos_operacionais', 0, 'custo_total', custo,
      'valor_liquidar', (m ->> 'liquido_prestador')::numeric, 'confirmada', true);
  end if;
  r := private.viatura_preco(t, p_viatura, p_valor);
  if not (r ->> 'disponivel')::boolean then
    return private.viatura_info(t) || jsonb_build_object('disponivel', false, 'origem_tarifa', 'viatura', 'moeda', t.moeda,
      'mensagem', (r ->> 'mensagem') || ' Peça uma cotação: o prestador responde com o preço.');
  end if;
  sup := private.suplementos_calc_d(p_empresa, p_servico, p_tipo_carga, km, (r ->> 'base')::numeric, peso, coalesce(vol, (r ->> 'volume_m3')::numeric));
  custo := (r ->> 'base')::numeric + (r ->> 'taxas_total')::numeric + (r ->> 'inoperacional')::numeric + (sup ->> 'total')::numeric;
  seg := (r ->> 'seguro')::numeric; op := (r ->> 'custo_operacional')::numeric;
  c := private.comissao_escolhida(p_empresa, null, p_origem, p_destino);
  com := private.comissao_valor(c, custo); ap := coalesce(c.apresentacao, 'incluida');      -- a comissão só incide sobre o custo do prestador
  return private.viatura_info(t) || jsonb_build_object('disponivel', true, 'confirmada', true, 'origem_tarifa', 'viatura', 'tarifa_id', null, 'moeda', t.moeda,
    'pedido', jsonb_build_object('servico', p_servico, 'origem', p_origem, 'destino', p_destino, 'tipo_carga', p_tipo_carga, 'descricao', p_descricao,
                                 'viatura', p_viatura, 'valor_declarado', p_valor, 'recolha_km', km),
    'preco_base', (r ->> 'base')::numeric, 'taxas', r -> 'taxas', 'taxas_total', (r ->> 'taxas_total')::numeric, 'inoperacional', (r ->> 'inoperacional')::numeric,
    'preco_prestador', (r ->> 'base')::numeric + (r ->> 'taxas_total')::numeric + (r ->> 'inoperacional')::numeric,
    'suplementos', sup -> 'itens', 'suplementos_total', (sup ->> 'total')::numeric,
    'custo_prestador', custo, 'seguro', seg, 'custos_operacionais', op, 'custo_total', custo + op,
    'comissao', com, 'apresentacao', ap,
    'comissao_regra', case when c.id is null then null else jsonb_build_object('id', c.id, 'nome', c.nome, 'tipo_valor', c.tipo_valor, 'valor', c.valor, 'promocional', c.promocional) end,
    'preco_final', custo + seg + op + case when ap = 'separada' then com else 0 end,
    'valor_liquidar', custo + seg + op - case when ap = 'incluida' then com else 0 end,
    'liquido_prestador', custo + seg + op - case when ap = 'incluida' then com else 0 end, 'calculado_em', now());
end $$;
