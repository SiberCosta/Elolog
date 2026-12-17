-- Centro de Comando, fase 2 (redesign enterprise, 17/12): lista central de ocorrências para a administração da ELOLog.
-- A tabela ocorrencias não tem políticas de leitura (só se lê por funções). Até aqui só havia ocorrencias_da_encomenda(p_codigo),
-- uma encomenda de cada vez. Esta função devolve todas, com filtros e paginação no servidor, só a administradores da plataforma
-- (private.e_admin_plataforma: ativo + MFA). Só leitura: não muda dados, políticas nem a função existente.

create function public.admin_ocorrencias(p_estado text default null, p_gravidade text default null, p_tipo text default null,
  p_texto text default null, p_limite integer default 25, p_desvio integer default 0)
 returns jsonb
 language plpgsql
 stable
 security definer
 set search_path to ''
as $function$
declare
  v_lim integer := least(greatest(coalesce(p_limite, 25), 1), 200);
  v_des integer := greatest(coalesce(p_desvio, 0), 0);
  v_txt text := nullif(btrim(coalesce(p_texto, '')), '');
  v_total bigint; v_linhas jsonb;
begin
  if not coalesce(private.e_admin_plataforma(), false) then
    raise exception 'Só a administração da ELOLog pode consultar todas as ocorrências.' using errcode = '42501';
  end if;
  if v_txt is not null then v_txt := '%' || replace(replace(replace(v_txt, '\', '\\'), '%', '\%'), '_', '\_') || '%'; end if;

  with base as (
    select o.*, e.codigo as encomenda_codigo, e.origem, e.destino, coalesce(em.nome_comercial, em.nome) as prestador
      from public.ocorrencias o
      left join public.encomendas e on e.id = o.encomenda_id
      left join public.empresas em on em.id = o.empresa_id
     where (p_estado is null or o.estado = p_estado or (p_estado = 'abertas' and o.estado in ('aberta', 'em_resolucao')))
       and (p_gravidade is null or o.gravidade = p_gravidade)
       and (p_tipo is null or o.tipo = p_tipo)
       and (v_txt is null or o.codigo ilike v_txt or e.codigo ilike v_txt or o.descricao ilike v_txt
            or coalesce(em.nome_comercial, em.nome) ilike v_txt))
  select (select count(*) from base),
         coalesce((select jsonb_agg(s.x order by s.n) from (
           select jsonb_build_object('id', b.id, 'codigo', b.codigo, 'encomenda', b.encomenda_codigo, 'origem', b.origem,
                    'destino', b.destino, 'prestador', b.prestador, 'tipo', b.tipo, 'gravidade', b.gravidade, 'estado', b.estado,
                    'descricao', b.descricao, 'resolucao', b.resolucao, 'suspendeu', b.suspendeu, 'do_cliente', b.aberta_por_cliente,
                    'visivel_cliente', b.visivel_cliente, 'responsavel', (select f.nome from public.funcionarios f where f.id = b.responsavel_id),
                    'criada', b.created_at, 'atualizada', b.updated_at, 'encerrada', b.encerrada_em) x,
                  row_number() over (order by (b.estado in ('aberta', 'em_resolucao')) desc,
                     array_position(array['critica', 'alta', 'media', 'baixa'], b.gravidade), b.created_at desc, b.codigo desc) n
             from base b
            order by n
            limit v_lim offset v_des) s), '[]'::jsonb)
    into v_total, v_linhas;

  return jsonb_build_object('total', v_total, 'linhas', v_linhas);
end $function$;
alter function public.admin_ocorrencias(text, text, text, text, integer, integer) owner to postgres;
revoke all on function public.admin_ocorrencias(text, text, text, text, integer, integer) from public, anon;
grant execute on function public.admin_ocorrencias(text, text, text, text, integer, integer) to authenticated, service_role;
