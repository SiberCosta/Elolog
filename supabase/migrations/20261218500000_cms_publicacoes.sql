-- Redesign enterprise, fase 5 (gestor de conteúdos do site), 18/12. Estende site_publicacoes; não cria tabela nova.
--  1. estado: 'rascunho' (só a administração vê) ou 'publicado'. Por omissão 'publicado', para as linhas que já existem
--     e para os destaques de prestador continuarem como estavam. A administração cria as novidades e avisos novos como rascunho.
--  2. Agendamento com hora: inicio e fim deixam de ser datas e passam a data e hora (timestamptz). Conversão sem perder nada:
--     inicio = 00:00 de Lisboa desse dia; fim = 00:00 de Lisboa do dia SEGUINTE (o dia «até» continua incluído).
--     Regra nova: mostra-se quando inicio <= agora < fim.
--  3. fixado: a publicação fica no topo das novidades. imagem: fotografia opcional do cartão, só do armazenamento site-publico.
--  4. site_conteudo e plataforma_avisos: só o que está publicado e dentro das horas; a novidade leva id, empresa_id, imagem
--     e fixado (o site compara o prestador pelo id para o selo de verificado, recomendação do Conselho no PR 143).
--  5. site_conteudo_previa(p_id): o conteúdo do site como ficaria com esta publicação (mesmo rascunho). Só administração com MFA.
-- A auditoria (gatilho auditar) e a regra dos prestadores aprovados (gatilho so_disponiveis) já cobrem a tabela.

alter table public.site_publicacoes
  add column estado text not null default 'publicado' constraint site_publicacoes_estado_check check (estado in ('rascunho', 'publicado')),
  add column fixado boolean not null default false,
  add column imagem text constraint site_publicacoes_imagem_check
    check (imagem is null or imagem ~ '^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/site-publico/publicacoes/[A-Za-z0-9._-]+$');

alter table public.site_publicacoes drop constraint site_publicacoes_check;
alter table public.site_publicacoes
  alter column inicio type timestamptz using (inicio::timestamp at time zone 'Europe/Lisbon'),
  alter column fim type timestamptz using ((fim + 1)::timestamp at time zone 'Europe/Lisbon');
alter table public.site_publicacoes add constraint site_publicacoes_check check (fim is null or inicio is null or fim > inicio);

comment on column public.site_publicacoes.estado is 'rascunho (só a administração vê) | publicado (fase 5 do redesign, 18/12)';
comment on column public.site_publicacoes.inicio is 'Mostrar a partir desta data e hora (null = já).';
comment on column public.site_publicacoes.fim is 'Deixa de se mostrar nesta data e hora (null = sem fim).';

create or replace function public.plataforma_avisos() returns jsonb
  language sql stable security definer
  set search_path to 'public'
as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', d.id, 'tipo', d.tipo, 'titulo', d.titulo, 'texto', d.texto, 'ligacao', d.ligacao,
         'cor', d.cor, 'fundo', d.fundo, 'cor_titulo', d.cor_titulo, 'data', coalesce(d.inicio, d.created_at))
         order by (d.cor = 'vermelho') desc nulls last, d.fixado desc, coalesce(d.inicio, d.created_at) desc), '[]')
    from site_publicacoes d
   where auth.uid() is not null and d.tipo in ('aviso', 'novidade') and d.ativo and d.estado = 'publicado' and d.publico in ('plataforma', 'ambos')
     and (d.inicio is null or d.inicio <= now()) and (d.fim is null or d.fim > now())
     and (d.para = 'todos' or (d.para = 'prestadores' and private.minha_empresa() is not null)
          or (d.para = 'clientes' and private.minha_empresa() is null and not private.e_admin_plataforma()));
$$;

-- novidade manual em JSON (a mesma forma no site e na pré-visualização)
create function private.site_novidade_json(d public.site_publicacoes) returns jsonb
  language sql stable security definer
  set search_path to ''
as $$
  select jsonb_build_object('id', d.id, 'tipo', 'novidade', 'cor', d.cor, 'fundo', d.fundo, 'cor_titulo', d.cor_titulo, 'titulo', d.titulo,
         'texto', d.texto, 'ligacao', d.ligacao, 'imagem', d.imagem, 'fixado', d.fixado,
         'empresa_id', (select e.id from public.empresas_disponiveis e where e.id = d.empresa_id),
         'prestador', (select e.nome from public.empresas_disponiveis e where e.id = d.empresa_id), 'data', coalesce(d.inicio, d.created_at));
$$;
revoke all on function private.site_novidade_json(public.site_publicacoes) from public;

create or replace function public.site_conteudo() returns jsonb
  language plpgsql stable security definer
  set search_path to 'public'
as $$
declare s jsonb; p jsonb; f jsonb; v_cal jsonb := '[]'; v_saidas jsonb := '[]'; v_prest jsonb := '[]'; v_feed jsonb := '[]'; v_avisos jsonb := '[]';
begin
  select valor into s from site_definicoes where chave = 'saidas';
  select valor into p from site_definicoes where chave = 'prestadores';
  select valor into f from site_definicoes where chave = 'feed';
  s := coalesce(s, '{}'); p := coalesce(p, '{}'); f := coalesce(f, '{}');
  if coalesce((s ->> 'mostrar')::boolean, true) then
    select coalesce(jsonb_agg(x order by x ->> 'partida'), '[]') into v_saidas from (
      select jsonb_build_object('id', v.id, 'navio', v.navio, 'viagem', v.viagem, 'origem', v.porto_origem, 'destino', v.porto_destino,
             'partida', v.partida, 'chegada', v.chegada, 'fecho_carga', v.fecho_carga, 'prestador', e.nome,
             'estado', v.estado, 'viaturas', coalesce(v.aceita_viaturas, false), 'grupagem', coalesce(v.grupagem_m3, 0) > 0) x
        from viagens_maritimas v join empresas_disponiveis e on e.id = v.empresa_id
       where v.publicada and v.partida >= current_date and coalesce(v.estado, 'planeada') not in ('cancelada', 'partiu', 'chegou')
         and not (coalesce(s -> 'ocultas', '[]') ? v.id::text)
       order by v.partida limit least(greatest(coalesce((s ->> 'max')::int, 6), 1), 24)) q;
  end if;
  if coalesce((s ->> 'calendario')::boolean, false) then
    select coalesce(jsonb_agg(x order by x ->> 'partida'), '[]') into v_cal from (
      select jsonb_build_object('partida', v.partida, 'fecho_carga', v.fecho_carga, 'origem', v.porto_origem, 'destino', v.porto_destino,
             'navio', v.navio, 'prestador', e.nome, 'estado', v.estado) x
        from viagens_maritimas v join empresas_disponiveis e on e.id = v.empresa_id
       where v.publicada and v.partida >= current_date and v.partida < current_date + 180
         and coalesce(v.estado, 'planeada') not in ('cancelada', 'partiu', 'chegou') and not (coalesce(s -> 'ocultas', '[]') ? v.id::text)
       order by v.partida limit 80) q;
  end if;
  if coalesce((p ->> 'mostrar')::boolean, true) then
    select coalesce(jsonb_agg(x order by o, r, m desc nulls last, n), '[]') into v_prest from (
      select jsonb_build_object('id', e.id, 'nome', e.nome, 'cidade', e.cidade, 'pais', e.pais,
             'saidas', (select count(*) from viagens_maritimas v where v.empresa_id = e.id and v.publicada and v.partida >= current_date),
             'texto', (select d.texto from site_publicacoes d where d.tipo = 'destaque' and d.empresa_id = e.id and d.ativo and d.estado = 'publicado'
                        order by d.updated_at desc limit 1),
             'nivel', c.nivel, 'logo', c.logo, 'media', a.media, 'avaliacoes', coalesce(a.total, 0)) x,
             coalesce(array_position(array(select jsonb_array_elements_text(coalesce(p -> 'escolhidos', '[]'))), e.id::text), 999) o,
             coalesce(array_position(array['recomendado', 'ouro', 'prata', 'bronze'], c.nivel), 9) r, a.media m, e.nome n
        from empresas_disponiveis e
        left join prestador_classificacao c on c.empresa_id = e.id
        left join lateral (select round(avg(r.nota)::numeric, 1) media, count(*) total from avaliacoes_prestador r where r.empresa_id = e.id and r.estado = 'publicada') a on true
       where not (coalesce(p -> 'ocultos', '[]') ? e.id::text)
         and (coalesce((p ->> 'auto')::boolean, true) or coalesce(p -> 'escolhidos', '[]') ? e.id::text)
       order by o, r, m desc nulls last, n limit least(greatest(coalesce((p ->> 'max')::int, 8), 1), 48)) q;
  end if;
  if coalesce((f ->> 'mostrar')::boolean, true) then
    select coalesce(jsonb_agg(x order by coalesce((x ->> 'fixado')::boolean, false) desc, x ->> 'data' desc), '[]') into v_feed from (
      select * from (
        select private.site_novidade_json(d) x
          from site_publicacoes d
         where d.tipo = 'novidade' and d.ativo and d.estado = 'publicado' and d.publico in ('site', 'ambos')
           and (d.inicio is null or d.inicio <= now()) and (d.fim is null or d.fim > now())
        union all
        select jsonb_build_object('tipo', 'prestador', 'titulo', e.nome || ' juntou-se à Elolog', 'texto', 'Novo prestador verificado' ||
               coalesce(' em ' || nullif(e.cidade, ''), '') || '. Já pode pedir-lhe preço no simulador.', 'prestador', e.nome, 'empresa_id', e.id,
               'data', em.aprovada_em) x
          from empresas_disponiveis e join empresas em on em.id = e.id
         where coalesce((f ->> 'auto')::boolean, true) and em.aprovada_em >= now() - interval '90 days'
           and not (coalesce(p -> 'ocultos', '[]') ? e.id::text)
        union all
        select jsonb_build_object('tipo', 'saida', 'titulo', 'Nova saída: ' || coalesce(v.porto_origem, '—') || ' → ' || coalesce(v.porto_destino, '—'),
               'texto', coalesce(v.navio || ' · ', '') || 'parte a ' || to_char(v.partida, 'DD/MM/YYYY') ||
               coalesce(', fecho de carga a ' || to_char(v.fecho_carga, 'DD/MM'), '') || '.', 'prestador', e.nome, 'empresa_id', e.id, 'data', v.created_at) x
          from viagens_maritimas v join empresas_disponiveis e on e.id = v.empresa_id
         where coalesce((f ->> 'auto')::boolean, true) and v.publicada and v.partida >= current_date and v.created_at >= now() - interval '30 days'
           and coalesce(v.estado, 'planeada') not in ('cancelada', 'partiu', 'chegou') and not (coalesce(s -> 'ocultas', '[]') ? v.id::text)
      ) t order by coalesce((x ->> 'fixado')::boolean, false) desc, x ->> 'data' desc limit least(greatest(coalesce((f ->> 'max')::int, 6), 1), 24)) q;
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('titulo', d.titulo, 'texto', d.texto, 'ligacao', d.ligacao, 'cor', coalesce(d.cor, 'amarelo'), 'fundo', d.fundo,
         'cor_titulo', d.cor_titulo) order by (d.cor = 'vermelho') desc nulls last, d.fixado desc, d.created_at desc), '[]') into v_avisos
    from site_publicacoes d where d.tipo = 'aviso' and d.ativo and d.estado = 'publicado' and d.publico in ('site', 'ambos')
     and (d.inicio is null or d.inicio <= now()) and (d.fim is null or d.fim > now());
  return jsonb_build_object('faixa', coalesce((f ->> 'faixa')::boolean, true), 'calendario', v_cal, 'calendario_ativo', coalesce((s ->> 'calendario')::boolean, false),
    'saidas', v_saidas, 'prestadores', v_prest, 'feed', v_feed, 'avisos', v_avisos, 'gerado', now());
end $$;

create function public.site_conteudo_previa(p_id uuid) returns jsonb
  language plpgsql stable security definer
  set search_path to ''
as $$
declare d public.site_publicacoes; c jsonb;
begin
  if not coalesce(private.e_admin_plataforma(), false) then
    raise exception 'Só a administração da ELOLog pode pré-visualizar o site.' using errcode = '42501';
  end if;
  select * into d from public.site_publicacoes where id = p_id and tipo in ('novidade', 'aviso');
  if d.id is null then raise exception 'Publicação inexistente.' using errcode = 'P0002'; end if;
  c := public.site_conteudo();
  if d.tipo = 'novidade' then
    c := jsonb_set(c, '{feed}', jsonb_build_array(private.site_novidade_json(d)) ||
         coalesce((select jsonb_agg(e) from jsonb_array_elements(c -> 'feed') e where e ->> 'id' is distinct from d.id::text), '[]'));
  else
    c := jsonb_set(c, '{avisos}', jsonb_build_array(jsonb_build_object('titulo', d.titulo, 'texto', d.texto, 'ligacao', d.ligacao,
         'cor', coalesce(d.cor, 'amarelo'), 'fundo', d.fundo, 'cor_titulo', d.cor_titulo)) ||
         coalesce((select jsonb_agg(e) from jsonb_array_elements(c -> 'avisos') e where e ->> 'titulo' is distinct from d.titulo), '[]'));
  end if;
  return c || jsonb_build_object('previa', d.id, 'previa_tipo', d.tipo);
end $$;
revoke all on function public.site_conteudo_previa(uuid) from public;
grant execute on function public.site_conteudo_previa(uuid) to authenticated, service_role;
