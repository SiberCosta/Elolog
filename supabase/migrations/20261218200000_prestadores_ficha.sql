-- Redesign enterprise, fase 3 (Prestadores), 17/12: ficha completa do prestador para a administração e regras do site no servidor.
--  1. admin_prestador_ficha(p_empresa): uma leitura com tudo o que a administração precisa (dados, subscrição, equipa, armazéns,
--     documentos, serviços e tarifas, encomendas, desempenho e apresentação no site). Só administração da ELOLog (com MFA).
--  2. site_prestador_apresentacao(p_empresa, p_acao, p_valor): destacar, retirar, subir, descer, ocultar, mostrar e texto de destaque.
--     Só o papel «admin» da plataforma (como as políticas de site_definicoes e site_publicacoes).
--  3. Regra na base de dados: nenhum prestador sem aprovação e subscrição ativa (empresas_disponiveis) pode ser acrescentado aos
--     destaques nem receber publicações ativas no site, venha a escrita do ecrã novo, do ecrã «Site público» antigo ou da API.
--  4. Registo de auditoria em site_definicoes, site_publicacoes e prestador_classificacao (antes não havia).
-- Não muda dados existentes nem apaga nada.

create function public.admin_prestador_ficha(p_empresa uuid)
 returns jsonb
 language plpgsql
 stable
 security definer
 set search_path to ''
as $function$
declare e public.empresas; p jsonb; v jsonb;
begin
  if not coalesce(private.e_admin_plataforma(), false) then
    raise exception 'Só a administração da ELOLog pode consultar a ficha do prestador.' using errcode = '42501';
  end if;
  select * into e from public.empresas where id = p_empresa;
  if e.id is null then raise exception 'Prestador inexistente.' using errcode = 'P0002'; end if;
  select coalesce(valor, '{}'::jsonb) into p from public.site_definicoes where chave = 'prestadores';
  p := coalesce(p, '{}'::jsonb);

  v := jsonb_build_object(
    'empresa', jsonb_build_object('id', e.id, 'nome', e.nome, 'nome_comercial', e.nome_comercial, 'nif', e.nif, 'email', e.email,
      'telefone', e.telefone, 'morada', e.morada, 'codigo_postal', e.codigo_postal, 'cidade', e.cidade, 'pais', e.pais,
      'estado', e.estado, 'referencia', e.referencia, 'aprovada_em', e.aprovada_em, 'criada', e.created_at),
    'subscricao', (select jsonb_build_object('estado', s.estado, 'plano', pl.nome, 'valor', s.valor, 'periodicidade', s.periodicidade,
        'pago_em', s.pago_em, 'criada', s.created_at)
        from public.subscricoes s left join public.planos pl on pl.id = s.plano_id
       where s.empresa_id = e.id order by s.created_at desc limit 1),
    'classificacao', (select jsonb_build_object('nivel', c.nivel, 'logo', c.logo, 'nota_interna', c.nota_interna, 'atualizada', c.updated_at)
        from public.prestador_classificacao c where c.empresa_id = e.id),
    'equipa', (select jsonb_build_object('total', count(*), 'ativos', count(*) filter (where f.ativo),
        'papeis', coalesce((select jsonb_object_agg(q.papel, q.n) from (select f2.papel::text papel, count(*) n from public.funcionarios f2
                   where f2.empresa_id = e.id and f2.ativo and f2.papel is not null group by 1) q), '{}'::jsonb))
        from public.funcionarios f where f.empresa_id = e.id),
    'armazens', coalesce((select jsonb_agg(jsonb_build_object('nome', a.nome, 'morada', a.morada, 'ativo', a.ativo) order by a.nome)
        from public.armazens a where a.empresa_id = e.id), '[]'::jsonb),
    'documentos', coalesce((select jsonb_agg(x order by x->>'criado' desc) from (
        select jsonb_build_object('id', d.id, 'categoria', d.categoria, 'nome', d.nome, 'valido_ate', d.valido_ate, 'verificado', d.verificado,
               'versao', d.versao, 'criado', d.created_at) x
          from public.documentos d where d.empresa_id = e.id and d.encomenda_id is null
         order by d.created_at desc limit 50) q), '[]'::jsonb),
    'avisos_conformidade', (select count(*) from public.conformidade_avisos ca where ca.empresa_id = e.id and ca.criado_em > now() - interval '90 days'),
    'servicos', jsonb_build_object(
      'tarifas', coalesce((select jsonb_agg(x order by x->>'nome') from (
          select jsonb_build_object('nome', t.nome, 'aplicacao', t.aplicacao, 'transporte', t.transporte, 'origem', t.origem, 'destino', t.destino,
                 'metodo', t.metodo, 'valor', t.valor, 'moeda', t.moeda, 'estado', t.estado) x
            from public.tarifas t where t.empresa_id = e.id and coalesce(t.estado, '') <> 'substituida'
           order by t.ativa desc, t.nome limit 60) q), '[]'::jsonb),
      'viaturas_aprovadas', (select count(*) from public.tarifas_viaturas t where t.empresa_id = e.id and t.estado = 'aprovada'),
      'veiculos_aprovados', (select count(*) from public.tarifas_veiculos t where t.empresa_id = e.id and t.estado = 'aprovado'),
      'saidas_futuras', (select count(*) from public.viagens_maritimas m where m.empresa_id = e.id and m.partida >= current_date)),
    'encomendas', (select jsonb_build_object('total', count(*),
        'em_curso', count(*) filter (where en.estado not in ('entregue', 'cancelada')),
        'entregues', count(*) filter (where en.estado = 'entregue'), 'canceladas', count(*) filter (where en.estado = 'cancelada'),
        'suspensas', count(*) filter (where en.suspensa))
        from public.encomendas en where en.empresa_id = e.id),
    'valores', coalesce((select jsonb_agg(jsonb_build_object('moeda', m, 'total', t) order by m) from (
        select coalesce(en.moeda, 'EUR') m, sum(en.preco_total) t from public.encomendas en
         where en.empresa_id = e.id and en.estado <> 'cancelada' group by 1) q), '[]'::jsonb),
    'ultimas', coalesce((select jsonb_agg(x order by x->>'criada' desc) from (
        select jsonb_build_object('codigo', en.codigo, 'estado', en.estado, 'origem', en.origem, 'destino', en.destino,
               'cliente', en.cliente_nome, 'valor', en.preco_total, 'moeda', en.moeda, 'criada', en.created_at) x
          from public.encomendas en where en.empresa_id = e.id order by en.created_at desc limit 10) q), '[]'::jsonb),
    'desempenho', jsonb_build_object(
      'avaliacoes', (select jsonb_build_object('total', count(*), 'media', round(avg(r.nota)::numeric, 1),
          'pontualidade', round(avg(r.pontualidade)::numeric, 1), 'comunicacao', round(avg(r.comunicacao)::numeric, 1),
          'cuidado', round(avg(r.cuidado)::numeric, 1))
          from public.avaliacoes_prestador r where r.empresa_id = e.id and r.estado = 'publicada'),
      'ocorrencias', (select jsonb_build_object('total', count(*), 'abertas', count(*) filter (where o.estado in ('aberta', 'em_resolucao')),
          'graves', count(*) filter (where o.gravidade in ('alta', 'critica')),
          'encomendas_afetadas', count(distinct o.encomenda_id))
          from public.ocorrencias o where o.empresa_id = e.id)),
    'site', jsonb_build_object(
      'disponivel', exists (select 1 from public.empresas_disponiveis d where d.id = e.id),
      'mostrar', coalesce((p->>'mostrar')::boolean, true), 'automatico', coalesce((p->>'auto')::boolean, true),
      'oculto', coalesce(p->'ocultos', '[]'::jsonb) ? e.id::text,
      'posicao', array_position(array(select jsonb_array_elements_text(coalesce(p->'escolhidos', '[]'::jsonb))), e.id::text),
      'destacados', jsonb_array_length(coalesce(p->'escolhidos', '[]'::jsonb)),
      'texto', (select d.texto from public.site_publicacoes d where d.tipo = 'destaque' and d.empresa_id = e.id and d.ativo
                 order by d.updated_at desc limit 1)));
  return v;
end $function$;
alter function public.admin_prestador_ficha(uuid) owner to postgres;
revoke all on function public.admin_prestador_ficha(uuid) from public, anon;
grant execute on function public.admin_prestador_ficha(uuid) to authenticated, service_role;

-- Destaques e visibilidade no site, uma ação de cada vez, validadas no servidor
create function public.site_prestador_apresentacao(p_empresa uuid, p_acao text, p_valor text default null)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare p jsonb; esc text[]; ocu text[]; i integer; id text := p_empresa::text; nome text; d uuid;
begin
  if not coalesce(private.e_admin_plataforma_papel(array['admin']), false) then
    raise exception 'Só um administrador da ELOLog pode mudar a apresentação no site.' using errcode = '42501';
  end if;
  select coalesce(em.nome_comercial, em.nome) into nome from public.empresas em where em.id = p_empresa;
  if nome is null then raise exception 'Prestador inexistente.' using errcode = 'P0002'; end if;
  -- Retirar, ocultar e apagar o texto são sempre permitidos; o resto exige um prestador disponível.
  if p_acao in ('destacar', 'subir', 'descer', 'mostrar') or (p_acao = 'texto' and coalesce(btrim(p_valor), '') <> '') then
    if not exists (select 1 from public.empresas_disponiveis x where x.id = p_empresa) then
      raise exception 'Só prestadores aprovados e com subscrição ativa podem aparecer no site.' using errcode = '23514';
    end if;
  end if;

  select valor into p from public.site_definicoes where chave = 'prestadores' for update;
  p := coalesce(p, '{"mostrar": true, "auto": true, "max": 8}'::jsonb);
  esc := array(select jsonb_array_elements_text(coalesce(p->'escolhidos', '[]'::jsonb)));
  ocu := array(select jsonb_array_elements_text(coalesce(p->'ocultos', '[]'::jsonb)));
  i := array_position(esc, id);

  if p_acao = 'destacar' then
    if i is null then esc := esc || id; end if;
    ocu := array_remove(ocu, id);
  elsif p_acao = 'retirar' then
    esc := array_remove(esc, id);
  elsif p_acao in ('subir', 'descer') then
    if i is null then raise exception 'O prestador não está nos destaques.'; end if;
    if p_acao = 'subir' and i > 1 then esc[i] := esc[i - 1]; esc[i - 1] := id;
    elsif p_acao = 'descer' and i < cardinality(esc) then esc[i] := esc[i + 1]; esc[i + 1] := id; end if;
  elsif p_acao = 'ocultar' then
    if array_position(ocu, id) is null then ocu := ocu || id; end if;
    esc := array_remove(esc, id);
  elsif p_acao = 'mostrar' then
    ocu := array_remove(ocu, id);
  elsif p_acao = 'texto' then
    if length(coalesce(p_valor, '')) > 600 then raise exception 'O texto de destaque tem no máximo 600 caracteres.'; end if;
    select x.id into d from public.site_publicacoes x where x.tipo = 'destaque' and x.empresa_id = p_empresa and x.ativo
     order by x.updated_at desc limit 1;
    if coalesce(btrim(p_valor), '') = '' then
      update public.site_publicacoes set ativo = false, updated_at = now() where tipo = 'destaque' and empresa_id = p_empresa and ativo;
    elsif d is null then
      insert into public.site_publicacoes (tipo, titulo, texto, empresa_id, ativo, publico, para, criado_por)
        values ('destaque', left('Destaque: ' || nome, 120), btrim(p_valor), p_empresa, true, 'site', 'todos', auth.uid());
    else
      update public.site_publicacoes set texto = btrim(p_valor), updated_at = now() where id = d;
    end if;
  else
    raise exception 'Ação desconhecida: %', p_acao;
  end if;

  if p_acao <> 'texto' and (to_jsonb(esc) is distinct from coalesce(p->'escolhidos', '[]'::jsonb)
                          or to_jsonb(ocu) is distinct from coalesce(p->'ocultos', '[]'::jsonb)) then
    p := p || jsonb_build_object('escolhidos', to_jsonb(esc), 'ocultos', to_jsonb(ocu));
    insert into public.site_definicoes (chave, valor, updated_at) values ('prestadores', p, now())
      on conflict (chave) do update set valor = excluded.valor, updated_at = now();
  end if;
  return jsonb_build_object('escolhidos', to_jsonb(esc), 'ocultos', to_jsonb(ocu));
end $function$;
alter function public.site_prestador_apresentacao(uuid, text, text) owner to postgres;
revoke all on function public.site_prestador_apresentacao(uuid, text, text) from public, anon;
grant execute on function public.site_prestador_apresentacao(uuid, text, text) to authenticated, service_role;

-- Regra na base de dados: só prestadores disponíveis (aprovados + subscrição ativa) entram nos destaques ou em publicações ativas.
-- Só se verificam os que entram de novo: um destacado que entretanto foi suspenso não impede guardar outras definições
-- (e o site já não o mostra, porque site_conteudo lê empresas_disponiveis).
create function private.site_so_prestadores_disponiveis()
 returns trigger
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare novos text[];
begin
  if tg_table_name = 'site_definicoes' then
    if new.chave <> 'prestadores' then return new; end if;
    novos := array(select jsonb_array_elements_text(coalesce(new.valor->'escolhidos', '[]'::jsonb))
                   except select jsonb_array_elements_text(coalesce(case when tg_op = 'UPDATE' then old.valor->'escolhidos'
                     -- INSERT … ON CONFLICT (upsert do ecrã antigo e desta função) dispara primeiro o gatilho de INSERT: compara com a linha atual
                     else (select d.valor->'escolhidos' from public.site_definicoes d where d.chave = new.chave) end, '[]'::jsonb)));
    -- primeiro o formato (sem conversão), só depois a disponibilidade: assim nunca sai um erro de cast
    if exists (select 1 from unnest(novos) n where n !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') then
      raise exception 'Só prestadores aprovados e com subscrição ativa podem ser destacados no site.' using errcode = '23514';
    end if;
    if exists (select 1 from unnest(novos) n where not exists (select 1 from public.empresas_disponiveis x where x.id = n::uuid)) then
      raise exception 'Só prestadores aprovados e com subscrição ativa podem ser destacados no site.' using errcode = '23514';
    end if;
  elsif new.empresa_id is not null and new.ativo
        and (tg_op = 'INSERT' or new.empresa_id is distinct from old.empresa_id or not old.ativo)
        and not exists (select 1 from public.empresas_disponiveis x where x.id = new.empresa_id) then
    raise exception 'Só prestadores aprovados e com subscrição ativa podem aparecer no site.' using errcode = '23514';
  end if;
  return new;
end $function$;
alter function private.site_so_prestadores_disponiveis() owner to postgres;
revoke all on function private.site_so_prestadores_disponiveis() from public, anon, authenticated;

create trigger so_disponiveis before insert or update on public.site_definicoes
  for each row execute function private.site_so_prestadores_disponiveis();
create trigger so_disponiveis before insert or update on public.site_publicacoes
  for each row execute function private.site_so_prestadores_disponiveis();

-- Auditoria das alterações ao site e à classificação dos prestadores (Conselho C1/C2). Não se usa private.auditar_alteracao:
-- ela grava empresa_id da linha, e a política auditoria_empresa daria ao prestador a leitura da sua classificação interna
-- (nivel, nota_interna) e das publicações. Aqui empresa_id fica sempre NULL (só a plataforma lê) e entidade_id é o id,
-- a chave (site_definicoes) ou a empresa (prestador_classificacao).
create function private.auditar_plataforma()
 returns trigger
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare v_antes jsonb; v_depois jsonb;
begin
  if tg_op <> 'INSERT' then v_antes := to_jsonb(old); end if;
  if tg_op <> 'DELETE' then v_depois := to_jsonb(new); end if;
  if tg_op = 'UPDATE' and v_antes = v_depois then return new; end if;
  insert into public.auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, antes, depois)
  values (null, auth.uid(), coalesce(auth.role(), 'sistema'), lower(tg_op), tg_table_name,
          coalesce(v_depois->>'id', v_antes->>'id', v_depois->>'chave', v_antes->>'chave', v_depois->>'empresa_id', v_antes->>'empresa_id'),
          v_antes, v_depois);
  return coalesce(new, old);
end $function$;
alter function private.auditar_plataforma() owner to postgres;
revoke all on function private.auditar_plataforma() from public, anon, authenticated;

create trigger auditar after insert or update or delete on public.site_definicoes
  for each row execute function private.auditar_plataforma();
create trigger auditar after insert or update or delete on public.site_publicacoes
  for each row execute function private.auditar_plataforma();
create trigger auditar after insert or update or delete on public.prestador_classificacao
  for each row execute function private.auditar_plataforma();
