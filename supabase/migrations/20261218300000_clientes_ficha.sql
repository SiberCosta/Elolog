-- Redesign enterprise, fase 4 (Clientes), 18/12: ficha 360° do cliente para a administração.
--  1. admin_cliente_ficha(p_cliente): uma leitura com perfil, encomendas, simulações e propostas, pagamentos, documentos,
--     ocorrências, tickets, pedidos do cliente e atividade (registo de auditoria). Só administração da ELOLog (com MFA).
--     Não devolve campos privados: preco_detalhe e pin_validacao_hash das encomendas, conteúdo dos documentos, antes/depois da auditoria.
--  2. Auditoria do bloqueio e desbloqueio do cliente: até aqui o gatilho «auditar» de clientes só registava INSERT e DELETE,
--     por isso «Bloquear»/«Desbloquear» (UPDATE de estado pela política clientes_admin_upd) não deixava rasto.
--     O registo fica sem empresa_id (clientes não tem empresa), por isso só a plataforma o lê.
-- Não muda dados existentes nem apaga nada.

create function public.admin_cliente_ficha(p_cliente uuid)
 returns jsonb
 language plpgsql
 stable
 security definer
 set search_path to ''
as $function$
declare c public.clientes; v jsonb;
begin
  if not coalesce(private.e_admin_plataforma(), false) then
    raise exception 'Só a administração da ELOLog pode consultar a ficha do cliente.' using errcode = '42501';
  end if;
  select * into c from public.clientes where id = p_cliente;
  if c.id is null then raise exception 'Cliente inexistente.' using errcode = 'P0002'; end if;

  v := jsonb_build_object(
    'cliente', jsonb_build_object('id', c.id, 'nome', c.nome, 'nif', c.nif, 'email', c.email, 'telefone', c.telefone,
      'morada', c.morada, 'estado', c.estado, 'criado', c.created_at, 'atualizado', c.updated_at),
    'encomendas', (select jsonb_build_object('total', count(*),
        'em_curso', count(*) filter (where en.estado not in ('entregue', 'cancelada')),
        'entregues', count(*) filter (where en.estado = 'entregue'), 'canceladas', count(*) filter (where en.estado = 'cancelada'),
        'suspensas', count(*) filter (where en.suspensa), 'prestadores', count(distinct en.empresa_id),
        'primeira', min(en.created_at), 'ultima', max(en.created_at))
        from public.encomendas en where en.cliente_id = c.id),
    'valores', coalesce((select jsonb_agg(jsonb_build_object('moeda', q.m, 'total', q.t) order by q.m) from (
        select coalesce(en.moeda, 'EUR') m, sum(en.preco_total) t from public.encomendas en
         where en.cliente_id = c.id and en.estado <> 'cancelada' group by 1) q), '[]'::jsonb),
    'ultimas', coalesce((select jsonb_agg(q.x order by q.criada desc) from (
        select en.created_at criada, jsonb_build_object('codigo', en.codigo, 'estado', en.estado, 'origem', en.origem, 'destino', en.destino,
               'prestador', coalesce(em.nome_comercial, em.nome), 'valor', en.preco_total, 'moeda', en.moeda, 'suspensa', en.suspensa,
               'criada', en.created_at) x
          from public.encomendas en left join public.empresas em on em.id = en.empresa_id
         where en.cliente_id = c.id order by en.created_at desc limit 15) q), '[]'::jsonb),
    'simulacoes', coalesce((select jsonb_agg(q.x order by q.criada desc) from (
        select s.created_at criada, jsonb_build_object('codigo', s.codigo, 'estado', s.estado, 'origem', s.origem, 'destino', s.destino,
               'tipo_carga', s.tipo_carga, 'estimado', s.preco_estimado, 'moeda', s.moeda_estimada, 'criada', s.created_at,
               'propostas', (select count(*) from public.propostas p where p.simulacao_id = s.id),
               'aceite', exists (select 1 from public.propostas p where p.simulacao_id = s.id and p.estado = 'aceite')) x
          from public.simulacoes s where s.cliente_id = c.id order by s.created_at desc limit 15) q), '[]'::jsonb),
    'propostas', (select jsonb_build_object('total', count(*), 'aceites', count(*) filter (where p.estado = 'aceite'),
        'pendentes', count(*) filter (where p.estado = 'enviada'))
        from public.propostas p join public.simulacoes s on s.id = p.simulacao_id where s.cliente_id = c.id),
    'pagamentos', (select jsonb_build_object('total', count(*), 'pagos', count(*) filter (where pg.estado = 'pago'),
        'pendentes', count(*) filter (where pg.estado = 'pendente'))
        from public.pagamentos pg where pg.cliente_id = c.id),
    'pago', coalesce((select jsonb_agg(jsonb_build_object('moeda', q.m, 'total', q.t) order by q.m) from (
        select pg.moeda m, sum(pg.valor) t from public.pagamentos pg where pg.cliente_id = c.id and pg.estado = 'pago' group by 1) q), '[]'::jsonb),
    'ultimos_pagamentos', coalesce((select jsonb_agg(q.x order by q.criado desc) from (
        select pg.created_at criado, jsonb_build_object('codigo', pg.codigo, 'encomenda', en.codigo, 'tipo', pg.tipo, 'valor', pg.valor, 'moeda', pg.moeda,
               'estado', pg.estado, 'metodo', pg.metodo, 'pago_em', pg.pago_em, 'criado', pg.created_at) x
          from public.pagamentos pg left join public.encomendas en on en.id = pg.encomenda_id
         where pg.cliente_id = c.id order by pg.created_at desc limit 15) q), '[]'::jsonb),
    'documentos', coalesce((select jsonb_agg(q.x order by q.criado desc) from (
        select d.created_at criado, jsonb_build_object('categoria', d.categoria, 'nome', d.nome, 'encomenda', en.codigo, 'visibilidade', d.visibilidade,
               'verificado', d.verificado, 'criado', d.created_at) x
          from public.documentos d left join public.encomendas en on en.id = d.encomenda_id
         where d.cliente_id = c.id or en.cliente_id = c.id order by d.created_at desc limit 30) q), '[]'::jsonb),
    'ocorrencias', coalesce((select jsonb_agg(q.x order by q.criada desc) from (
        select o.created_at criada, jsonb_build_object('codigo', o.codigo, 'encomenda', en.codigo, 'tipo', o.tipo, 'gravidade', o.gravidade,
               'estado', o.estado, 'do_cliente', o.aberta_por_cliente, 'criada', o.created_at) x
          from public.ocorrencias o join public.encomendas en on en.id = o.encomenda_id
         where en.cliente_id = c.id order by o.created_at desc limit 20) q), '[]'::jsonb),
    'tickets', coalesce((select jsonb_agg(q.x order by q.criado desc) from (
        select t.created_at criado, jsonb_build_object('codigo', t.codigo, 'assunto', t.assunto, 'estado', t.estado, 'escalado', t.escalado,
               'criado', t.created_at, 'resolvido', t.resolvido_em) x
          from public.tickets t where t.cliente_id = c.id order by t.created_at desc limit 20) q), '[]'::jsonb),
    'pedidos', coalesce((select jsonb_agg(q.x order by q.criado desc) from (
        select pc.created_at criado, jsonb_build_object('tipo', pc.tipo, 'estado', pc.estado, 'criado', pc.created_at, 'tratado', pc.tratado_em) x
          from public.pedidos_cliente pc where pc.cliente_id = c.id order by pc.created_at desc limit 20) q), '[]'::jsonb),
    'atividade', coalesce((select jsonb_agg(q.x order by q.quando desc) from (
        select a.created_at quando, jsonb_build_object('acao', a.acao, 'entidade', a.entidade, 'entidade_id', a.entidade_id,
               'papel', a.papel, 'pelo_cliente', coalesce(a.user_id = c.id, false), 'motivo', a.motivo, 'quando', a.created_at) x
          from public.auditoria a where a.user_id = c.id or (a.entidade = 'clientes' and a.entidade_id = c.id::text)
         order by a.created_at desc limit 30) q), '[]'::jsonb));
  return v;
end $function$;
alter function public.admin_cliente_ficha(uuid) owner to postgres;
revoke all on function public.admin_cliente_ficha(uuid) from public, anon;
grant execute on function public.admin_cliente_ficha(uuid) to authenticated, service_role;

-- Bloqueio e desbloqueio passam a ficar no registo de auditoria (só a mudança de estado; sem empresa_id)
create trigger auditar_estado after update of estado on public.clientes
  for each row when (old.estado is distinct from new.estado)
  execute function private.auditar_alteracao('id,estado');
