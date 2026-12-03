-- v189 — correção de 00216: juntar avisos com array_append ("av || 'texto'" era lido como lista e falhava quando faltava o prazo).
-- Encontrado ao verificar em produção, antes de a interface usar a função. Igual a 00216 já corrigida.
-- Todas as propostas dos prestadores ativos aparecem; só as confirmadas (preço completo) são pontuadas e recomendáveis.
-- Pesos configuráveis pela administração (preço 40, fiabilidade 25, prazo 20, serviços 15). A comissão não entra.

create or replace function public.recomendacao_pesos() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce((select valor::jsonb from private.plataforma_config where chave = 'recomendacao_pesos'),
                  '{"preco":40,"fiabilidade":25,"prazo":20,"servicos":15}'::jsonb) $$;
revoke all on function public.recomendacao_pesos() from public, anon;
grant execute on function public.recomendacao_pesos() to authenticated;

create or replace function public.guardar_recomendacao_pesos(p jsonb, p_motivo text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k text; n jsonb := '{}'; soma int := 0; antes jsonb := public.recomendacao_pesos();
begin
  if not private.e_admin_plataforma() then raise exception 'Só a administração Elolog define os pesos da recomendação.' using errcode = '42501'; end if;
  if length(trim(coalesce(p_motivo, ''))) < 5 then raise exception 'Explique o motivo da alteração (fica registado).'; end if;
  foreach k in array array['preco','fiabilidade','prazo','servicos'] loop
    if coalesce(p ->> k, '') !~ '^\d{1,3}$' or (p ->> k)::int > 100 then raise exception 'O peso «%» tem de ser um número inteiro de 0 a 100.', k; end if;
    n := n || jsonb_build_object(k, (p ->> k)::int); soma := soma + (p ->> k)::int;
  end loop;
  if soma <> 100 then raise exception 'Os pesos têm de somar 100 (somam %).', soma; end if;
  insert into private.plataforma_config (chave, valor) values ('recomendacao_pesos', n::text)
  on conflict (chave) do update set valor = excluded.valor;
  insert into auditoria (user_id, papel, acao, entidade, antes, depois, motivo)
  values (auth.uid(), 'admin_plataforma', 'pesos_recomendacao', 'plataforma_config', antes, n, trim(p_motivo));
  return n;
end $$;
revoke all on function public.guardar_recomendacao_pesos(jsonb, text) from public, anon;
grant execute on function public.guardar_recomendacao_pesos(jsonb, text) to authenticated;

-- fiabilidade a partir das avaliações publicadas dos clientes (0–5); com menos de 3 avaliações não conta como conhecida
create or replace function private.fiabilidade(p_empresa uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('media', round(avg(a.nota)::numeric, 2), 'n', count(*))
    from avaliacoes_prestador a where a.empresa_id = p_empresa and a.estado = 'publicada' $$;

create or replace function public.precos_comparar(p jsonb)
returns table (prestador_id uuid, prestador_nome text, disponivel boolean, confirmada boolean, preco_final numeric, taxa_servico numeric, moeda text,
  mensagem text, recolha_km numeric, prazo_dias int, modalidade text, servicos_incluidos text[], exclusoes text[], resumo jsonb,
  fiabilidade numeric, avaliacoes int, pontuacao numeric, criterios jsonb, recomendado boolean, avisos text[])
language plpgsql stable security definer set search_path = public as $$
declare r record; m jsonb; km numeric; rec boolean := coalesce((p ->> 'recolha')::boolean, false); w jsonb := public.recomendacao_pesos();
        lat numeric := nullif(p ->> 'lat', '')::numeric; lon numeric := nullif(p ->> 'lon', '')::numeric; v jsonb := p -> 'viatura';
        linhas jsonb := '[]'; l jsonb; pmin numeric; dmin numeric; smax numeric; f jsonb; sp numeric; sd numeric; ss numeric; sf numeric; tot numeric; melhor uuid; av text[];
begin
  if not exists (select 1 from clientes c where c.id = auth.uid()) and not private.e_admin_plataforma() then raise exception 'Apenas clientes autenticados.'; end if;
  if coalesce(trim(p ->> 'origem'), '') = '' or coalesce(trim(p ->> 'destino'), '') = '' then raise exception 'Indique origem e destino.'; end if;
  if least(coalesce((p ->> 'quantidade')::numeric, 0), coalesce((p ->> 'peso_kg')::numeric, 0), coalesce((p ->> 'volume_m3')::numeric, 0), coalesce((p ->> 'km')::numeric, 0),
           coalesce((p ->> 'valor_declarado')::numeric, 0)) < 0 then raise exception 'Valores negativos não são permitidos.'; end if;
  if length(coalesce(p ->> 'descricao', '')) > 1000 then raise exception 'A descrição é demasiado longa.'; end if;
  if v = 'null'::jsonb then v := null; end if;                           -- o cliente envia «viatura: null» quando não é viatura
  if v is not null and (jsonb_typeof(v) <> 'object' or length(v::text) > 2000) then raise exception 'Dados da viatura inválidos.'; end if;
  for r in select e.id, e.nome from empresas_disponiveis e order by e.nome loop
    km := case when rec then private.km_recolha(r.id, lat, lon, coalesce(nullif(p -> 'kms' ->> r.id::text, '')::numeric, nullif(p ->> 'km', '')::numeric)) else 0 end;
    m := private.motor_preco_v(r.id, nullif(p ->> 'servico', ''), p ->> 'origem', p ->> 'destino', nullif(p ->> 'tipo_carga', ''), round(coalesce((p ->> 'quantidade')::numeric, 0))::int,
           coalesce((p ->> 'peso_kg')::numeric, 0), coalesce((p ->> 'volume_m3')::numeric, 0), km, nullif(p ->> 'descricao', ''), v, nullif(p ->> 'valor_declarado', '')::numeric);
    f := private.fiabilidade(r.id);
    linhas := linhas || jsonb_build_object('id', r.id, 'nome', r.nome, 'm', m, 'km', km, 'f', f);
  end loop;
  select min((x -> 'm' ->> 'preco_final')::numeric), min(nullif(x -> 'm' ->> 'prazo_dias', '')::numeric),
         max(coalesce(jsonb_array_length(x -> 'm' -> 'servicos_incluidos'), 0))
    into pmin, dmin, smax from jsonb_array_elements(linhas) x where (x -> 'm' ->> 'disponivel')::boolean;
  -- pontuação (só confirmadas): cada critério de 0 a 100; sem informação fica neutro (50) e o cliente é avisado
  for l in select * from jsonb_array_elements(linhas) loop
    m := l -> 'm'; av := '{}';
    if (m ->> 'disponivel')::boolean then
      sp := round(100 * pmin / nullif((m ->> 'preco_final')::numeric, 0), 1);
      if nullif(m ->> 'prazo_dias', '') is null then sd := 50; av := array_append(av, 'Prazo não indicado pelo prestador.'); else sd := round(100 * dmin / (m ->> 'prazo_dias')::numeric, 1); end if;
      if smax = 0 then ss := 50; else ss := round(100 * coalesce(jsonb_array_length(m -> 'servicos_incluidos'), 0) / smax, 1); end if;
      if coalesce((l -> 'f' ->> 'n')::int, 0) >= 3 then sf := round(100 * (l -> 'f' ->> 'media')::numeric / 5, 1);
      else sf := 50; av := array_append(av, 'Ainda com poucas avaliações de clientes (' || coalesce(l -> 'f' ->> 'n', '0') || ').'); end if;
      tot := round(((w ->> 'preco')::numeric * sp + (w ->> 'fiabilidade')::numeric * sf + (w ->> 'prazo')::numeric * sd + (w ->> 'servicos')::numeric * ss) / 100, 1);
      linhas := (select jsonb_agg(case when y ->> 'id' = l ->> 'id' then y || jsonb_build_object('tot', tot, 'av', to_jsonb(av),
                  'crit', jsonb_build_object('preco', sp, 'fiabilidade', sf, 'prazo', sd, 'servicos', ss, 'pesos', w)) else y end) from jsonb_array_elements(linhas) y);
    end if;
  end loop;
  select (x ->> 'id')::uuid into melhor from jsonb_array_elements(linhas) x where x ? 'tot'
   order by (x ->> 'tot')::numeric desc, (x -> 'm' ->> 'preco_final')::numeric, x ->> 'nome' limit 1;
  for l in select * from jsonb_array_elements(linhas) loop
    m := l -> 'm';
    prestador_id := (l ->> 'id')::uuid; prestador_nome := l ->> 'nome'; disponivel := coalesce((m ->> 'disponivel')::boolean, false);
    confirmada := disponivel and coalesce((m ->> 'confirmada')::boolean, true); recolha_km := (l ->> 'km')::numeric;
    preco_final := (m ->> 'preco_final')::numeric; moeda := coalesce(m ->> 'moeda', 'EUR'); mensagem := m ->> 'mensagem';
    taxa_servico := case when m ->> 'apresentacao' = 'separada' then (m ->> 'comissao')::numeric end;
    prazo_dias := nullif(m ->> 'prazo_dias', '')::int; modalidade := m ->> 'modalidade';
    servicos_incluidos := array(select jsonb_array_elements_text(coalesce(m -> 'servicos_incluidos', '[]')));
    exclusoes := array(select jsonb_array_elements_text(coalesce(m -> 'exclusoes', '[]')));
    resumo := case when disponivel then jsonb_strip_nulls(jsonb_build_object('preco_base', m -> 'preco_base', 'taxas', m -> 'taxas', 'inoperacional', m -> 'inoperacional',
                'seguro', m -> 'seguro', 'custos_operacionais', m -> 'custos_operacionais', 'suplementos', m -> 'suplementos')) end;
    fiabilidade := (l -> 'f' ->> 'media')::numeric; avaliacoes := coalesce((l -> 'f' ->> 'n')::int, 0);
    pontuacao := (l ->> 'tot')::numeric; criterios := l -> 'crit'; recomendado := prestador_id = melhor;
    avisos := case when not disponivel then array['Pendente de confirmação: o prestador indica o preço depois do pedido.']
                   else array(select jsonb_array_elements_text(coalesce(l -> 'av', '[]'))) end;
    return next;
  end loop;
end $$;
revoke all on function public.precos_comparar(jsonb) from public, anon;
grant execute on function public.precos_comparar(jsonb) to authenticated;
