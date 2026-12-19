-- CRM de recuperação de simulações abandonadas (pedido da ana, 19/12/2026; plano aprovado com consentimento explícito:
-- https://claude.ai/artifact/QfVXPUEQcErhLbQMeGY61B).
-- Só acrescenta. Não apaga nem muda o sentido de nenhuma tabela, coluna ou dado existente.
--
--  1. seguimento_simulacoes (já existente, uma linha por simulação) ganha o fluxo «recuperacao» e as colunas do CRM
--     (estado comercial, responsável, motivo de abandono, próximo contacto, tentativas, consentimento da recuperação).
--     O fluxo de nutrição e as boas-vindas continuam iguais; servico_seguimento_pendentes passa a ignorar a recuperação.
--  2. Tabelas novas, só para o que não existia: simulacao_atividade (o que o cliente fez e as propostas que viu, calculadas
--     pelo servidor), crm_contactos (cada contacto, automático ou manual), comunicacao_preferencias (preferências e oposição
--     do cliente) e crm_configuracao (sequência configurável, uma linha). Todas com RLS e sem acesso direto: só por funções.
--  3. Abandono: rascunho com propostas vistas e sem atividade há 30 min (configurável). Com atividade recente a simulação
--     está «em utilização» e nada é enviado. Deteção pela tarefa elolog-recuperacao (5 em 5 min).
--  4. Sequência por email (30 min, 24 h, 48 h, 4 dias, 7 dias) só com consentimento explícito da simulação, sem oposição,
--     no máximo 1 email automático por cliente a cada 24 h (configurável), entre as 9h e as 20h de Lisboa, sem duplicados
--     (reserva com skip locked e índice único por simulação e passo), 3 tentativas e depois «falhou».
--     Lembrete na Área de Cliente (notificação, sem email) a todos os que não se opuseram.
--  5. Sai sozinha quando a simulação é enviada a um prestador (recuperada), convertida, cancelada, ou quando o cliente recusa.
--  6. Nada aqui altera propostas, preços, disponibilidade ou cria encomendas.
-- Para desfazer: ver o fim do ficheiro.

-- ---------------------------------------------------------------- 1. seguimento_simulacoes: fluxo e colunas do CRM
alter table public.seguimento_simulacoes drop constraint if exists seguimento_simulacoes_fluxo_check;
alter table public.seguimento_simulacoes add constraint seguimento_simulacoes_fluxo_check
  check (fluxo in ('nutricao', 'boas_vindas', 'recuperacao'));
alter table public.seguimento_simulacoes drop constraint if exists seguimento_simulacoes_estado_check;
-- «inativo»: acompanhada no CRM sem envios automáticos (sem consentimento); «falhou»: o envio falhou 3 vezes.
alter table public.seguimento_simulacoes add constraint seguimento_simulacoes_estado_check
  check (estado in ('ativo', 'concluido', 'saiu', 'cancelado', 'inativo', 'falhou'));

alter table public.seguimento_simulacoes
  add column if not exists crm_estado text,
  add column if not exists abandonada_em timestamptz,
  add column if not exists recuperada_em timestamptz,
  add column if not exists convertida_em timestamptz,
  add column if not exists responsavel_id uuid references auth.users(id) on delete set null,
  add column if not exists motivo_abandono text,
  add column if not exists proximo_contacto timestamptz,
  add column if not exists tentativas integer not null default 0,
  add column if not exists rec_consentimento boolean not null default false,
  add column if not exists rec_consentimento_em timestamptz;
alter table public.seguimento_simulacoes drop constraint if exists seguimento_simulacoes_crm_estado_check;
alter table public.seguimento_simulacoes add constraint seguimento_simulacoes_crm_estado_check
  check (crm_estado is null or crm_estado in ('abandonada', 'interessado', 'contacto_pendente', 'em_negociacao', 'recuperada', 'convertida', 'perdida'));
alter table public.seguimento_simulacoes drop constraint if exists seguimento_simulacoes_motivo_abandono_check;
alter table public.seguimento_simulacoes add constraint seguimento_simulacoes_motivo_abandono_check
  check (motivo_abandono is null or motivo_abandono in ('preco', 'prazo', 'sem_prestador', 'a_comparar', 'mais_tarde', 'servico', 'outro'));
create index if not exists seguimento_crm_abandonada on public.seguimento_simulacoes (abandonada_em desc) where abandonada_em is not null;
create index if not exists seguimento_crm_responsavel on public.seguimento_simulacoes (responsavel_id) where responsavel_id is not null;

-- ---------------------------------------------------------------- 2. Tabelas novas
create table if not exists public.simulacao_atividade (
  id bigint generated always as identity primary key,
  simulacao_id uuid not null references public.simulacoes(id) on delete cascade,
  cliente_id uuid not null references auth.users(id) on delete cascade,
  tipo text not null check (tipo in ('sinal', 'propostas_vistas', 'proposta_vista', 'comparou', 'retomou', 'assistencia')),
  dados jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now());
-- um só «sinal» (última atividade) por simulação: o sinal de 60 s atualiza esta linha em vez de criar outra
create unique index if not exists simulacao_atividade_sinal on public.simulacao_atividade (simulacao_id) where tipo = 'sinal';
create index if not exists simulacao_atividade_sim on public.simulacao_atividade (simulacao_id, created_at desc);
create index if not exists simulacao_atividade_cliente on public.simulacao_atividade (cliente_id);

create table if not exists public.crm_contactos (
  id uuid primary key default gen_random_uuid(),
  simulacao_id uuid references public.simulacoes(id) on delete set null,
  cliente_id uuid not null references auth.users(id) on delete cascade,
  autor_id uuid references auth.users(id) on delete set null,          -- null = automático
  automatico boolean not null default false,
  canal text not null check (canal in ('email', 'whatsapp', 'telefone', 'app', 'outro')),
  direcao text not null default 'saida' check (direcao in ('saida', 'entrada')),
  passo integer,                                                       -- passo da sequência (só automáticos)
  assunto text check (length(assunto) <= 200),
  resumo text check (length(resumo) <= 2000),
  resultado text not null check (resultado in ('enviado', 'falhou', 'sem_resposta', 'interessado', 'vai_decidir', 'pediu_assistencia',
                                               'recusou', 'recuperado', 'outro')),
  erro text check (length(erro) <= 300),
  created_at timestamptz not null default now());
-- nunca dois envios automáticos com êxito do mesmo passo e canal para a mesma simulação
create unique index if not exists crm_contactos_um_por_passo on public.crm_contactos (simulacao_id, passo, canal)
  where automatico and resultado = 'enviado';
create index if not exists crm_contactos_sim on public.crm_contactos (simulacao_id, created_at desc);
create index if not exists crm_contactos_cliente on public.crm_contactos (cliente_id, created_at desc);
create index if not exists crm_contactos_autor on public.crm_contactos (autor_id) where autor_id is not null;

create table if not exists public.comunicacao_preferencias (
  cliente_id uuid primary key references auth.users(id) on delete cascade,
  acompanhamento boolean not null default true,     -- aceita lembretes sobre as suas simulações (na app; email só com consentimento)
  canal_email boolean not null default true,
  canal_whatsapp boolean not null default false,
  canal_telefone boolean not null default false,
  oposicao_marketing boolean not null default false,
  origem text not null default 'perfil' check (origem in ('perfil', 'email', 'equipa')),
  atualizado_por uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now());

create table if not exists public.crm_configuracao (
  id boolean primary key default true check (id),
  passos jsonb not null default '[{"passo":1,"minutos":30,"ativo":true},{"passo":2,"minutos":1440,"ativo":true},
    {"passo":3,"minutos":2880,"ativo":true},{"passo":4,"minutos":5760,"ativo":true},{"passo":5,"minutos":10080,"ativo":true}]'::jsonb,
  inatividade_min integer not null default 30 check (inatividade_min between 10 and 240),
  intervalo_horas integer not null default 24 check (intervalo_horas between 1 and 168),
  hora_inicio integer not null default 9 check (hora_inicio between 0 and 23),
  hora_fim integer not null default 20 check (hora_fim between 1 and 24),
  max_tentativas integer not null default 3 check (max_tentativas between 1 and 10),
  ativo boolean not null default true,
  atualizado_por uuid references auth.users(id) on delete set null,
  updated_at timestamptz not null default now(),
  check (hora_inicio < hora_fim));
insert into public.crm_configuracao (id) values (true) on conflict (id) do nothing;

alter table public.simulacao_atividade enable row level security;
alter table public.crm_contactos enable row level security;
alter table public.comunicacao_preferencias enable row level security;
alter table public.crm_configuracao enable row level security;
revoke all on public.simulacao_atividade, public.crm_contactos, public.comunicacao_preferencias, public.crm_configuracao from anon, authenticated;
revoke all on public.seguimento_simulacoes from anon, authenticated;

-- ---------------------------------------------------------------- auxiliares (privadas)
create or replace function private.crm_equipa() returns boolean
  language sql stable security definer set search_path to 'public' as $$
  select private.e_admin_plataforma_papel(array['admin', 'operador']) $$;

-- passo seguinte ativo depois de p_passo (null = acabou) e o atraso em minutos desde o abandono
create or replace function private.crm_proximo_passo(p_passo integer, out passo integer, out minutos integer)
  language sql stable security definer set search_path to 'public' as $$
  select (x ->> 'passo')::int, (x ->> 'minutos')::int
    from crm_configuracao c, jsonb_array_elements(c.passos) x
   where c.id and coalesce((x ->> 'ativo')::boolean, true) and (x ->> 'passo')::int > coalesce(p_passo, 0)
   order by (x ->> 'passo')::int limit 1 $$;

-- quando é o próximo email: só com consentimento, sem oposição e com passos por enviar
create or replace function private.crm_proximo_envio(p seguimento_simulacoes) returns timestamptz
  language sql stable security definer set search_path to 'public' as $$
  select case when p.abandonada_em is null or not p.rec_consentimento then null
              else p.abandonada_em + make_interval(mins => (private.crm_proximo_passo(p.passo)).minutos) end $$;

-- o cliente opôs-se ou desligou o acompanhamento no perfil
create or replace function private.crm_opos(p_cliente uuid) returns boolean
  language sql stable security definer set search_path to 'public' as $$
  select coalesce((select oposicao_marketing or not acompanhamento from comunicacao_preferencias where cliente_id = p_cliente), false) $$;

-- última atividade do cliente nesta simulação
create or replace function private.crm_ultima_atividade(p_simulacao uuid) returns timestamptz
  language sql stable security definer set search_path to 'public' as $$
  select max(created_at) from simulacao_atividade where simulacao_id = p_simulacao $$;

-- Propostas calculadas pelo servidor para a simulação, com as mesmas regras e a mesma função que o cliente usa (precos_comparar),
-- em nome do cliente dono da simulação. Devolve só o necessário: prestador, disponibilidade, preço, moeda e prazo. Nunca inventa.
create or replace function private.crm_propostas_atuais(p_simulacao uuid) returns jsonb
  language plpgsql security definer set search_path to 'public' as $$
declare s simulacoes; antes text := current_setting('request.jwt.claims', true); r jsonb := '[]'::jsonb;
begin
  select * into s from simulacoes where id = p_simulacao;
  if not found or coalesce(trim(s.origem), '') = '' or coalesce(trim(s.destino), '') = '' then return r; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', s.cliente_id, 'role', 'authenticated')::text, true);
  begin
    select coalesce(jsonb_agg(jsonb_build_object('prestador_id', x.prestador_id, 'prestador', x.prestador_nome, 'disponivel', x.disponivel,
             'preco', case when x.disponivel then x.preco_final end, 'moeda', x.moeda, 'prazo_dias', x.prazo_dias)
             order by x.disponivel desc, x.preco_final nulls last), '[]'::jsonb)
      into r
      from public.precos_comparar(jsonb_build_object('origem', s.origem, 'destino', s.destino, 'tipo_carga', s.tipo_carga,
             'quantidade', coalesce(s.quantidade, 0), 'peso_kg', coalesce(s.peso_kg, 0), 'volume_m3', coalesce(s.volume_m3, 0),
             'recolha', coalesce(s.recolha_na_morada, false), 'km', coalesce(s.recolha_distancia_km, 0),
             'lat', coalesce(s.recolha_lat_srv, s.recolha_lat), 'lon', coalesce(s.recolha_lon_srv, s.recolha_lon), 'kms', coalesce(s.recolha_kms, '{}'::jsonb),
             'descricao', left(s.descricao, 1000), 'viatura', s.viatura, 'valor_declarado', s.valor_declarado)) x;
  exception when others then r := '[]'::jsonb;   -- sem preços não se mostra nada (nunca um preço inventado)
  end;
  perform set_config('request.jwt.claims', coalesce(antes, ''), true);
  return r;
end $$;

-- ---------------------------------------------------------------- 3. Regras automáticas na base de dados
-- Estende o gatilho existente: as regras da nutrição e das boas-vindas ficam iguais; acrescenta as da recuperação.
create or replace function private.seguimento_estado_simulacao() returns trigger
  language plpgsql security definer set search_path to 'public' as $$
declare v_email text;
begin
  if new.estado = 'convertida' and old.estado is distinct from 'convertida' then
    select email into v_email from auth.users where id = new.cliente_id;
    if coalesce(v_email, '') <> '' then
      insert into seguimento_simulacoes (simulacao_id, user_id, email, fluxo, passo, proximo_envio, estado, motivo)
        values (new.id, new.cliente_id, v_email, 'boas_vindas', 0, now(), 'ativo', null)
      on conflict (simulacao_id) do update set fluxo = 'boas_vindas', passo = 0, proximo_envio = now(), estado = 'ativo',
        motivo = case when seguimento_simulacoes.fluxo = 'nutricao' then 'aprovou a cotação: saiu da nutrição' else seguimento_simulacoes.motivo end,
        -- CRM: uma simulação abandonada que deu encomenda conta como recuperada e convertida
        crm_estado = case when seguimento_simulacoes.abandonada_em is not null then 'convertida' else seguimento_simulacoes.crm_estado end,
        recuperada_em = case when seguimento_simulacoes.abandonada_em is not null then coalesce(seguimento_simulacoes.recuperada_em, now()) else seguimento_simulacoes.recuperada_em end,
        convertida_em = case when seguimento_simulacoes.abandonada_em is not null then now() else seguimento_simulacoes.convertida_em end,
        tentativas = 0, erro = null,
        updated_at = now();
    end if;
  elsif new.estado = 'cancelada' and old.estado is distinct from 'cancelada' then
    update seguimento_simulacoes set estado = 'saiu', motivo = 'simulação cancelada', updated_at = now()
     where simulacao_id = new.id and fluxo = 'nutricao' and estado = 'ativo';
    update seguimento_simulacoes set estado = case when estado in ('ativo', 'inativo') then 'saiu' else estado end, proximo_envio = null,
           motivo = 'simulação cancelada', crm_estado = case when crm_estado in ('abandonada', 'interessado', 'contacto_pendente', 'em_negociacao') then 'perdida' else crm_estado end,
           updated_at = now()
     where simulacao_id = new.id and fluxo = 'recuperacao';
  elsif old.estado = 'rascunho' and new.estado in ('enviada', 'respondida') then
    -- o cliente voltou e escolheu um prestador: sai da recuperação e conta como recuperada (se tinha sido abandonada)
    update seguimento_simulacoes set estado = case when estado in ('ativo', 'inativo', 'falhou') then 'saiu' else estado end, proximo_envio = null,
           motivo = 'escolheu um prestador',
           crm_estado = case when abandonada_em is not null and crm_estado is distinct from 'convertida' then 'recuperada' else crm_estado end,
           recuperada_em = case when abandonada_em is not null then coalesce(recuperada_em, now()) else recuperada_em end,
           updated_at = now()
     where simulacao_id = new.id and fluxo = 'recuperacao';
  end if;
  return new;
end $$;

-- Nutrição (consentimento ao enviar): igual à anterior, mas uma linha que estava na recuperação passa para a nutrição
-- (mantém as colunas do CRM; antes o «on conflict … where fluxo = 'nutricao'» não fazia nada).
create or replace function public.seguimento_simulacao(p_simulacao uuid, p_aceito boolean)
  returns boolean language plpgsql security definer set search_path to 'public' as $$
declare v_sim simulacoes; v_email text;
begin
  select * into v_sim from simulacoes where id = p_simulacao;
  if not found or v_sim.cliente_id is distinct from auth.uid() then return false; end if;
  if not coalesce(p_aceito, false) then
    update seguimento_simulacoes set estado = 'cancelado', motivo = 'retirou o consentimento', updated_at = now()
     where simulacao_id = p_simulacao and fluxo = 'nutricao' and estado = 'ativo';
    return true;
  end if;
  if v_sim.estado in ('convertida', 'cancelada') then return false; end if;
  if private.crm_opos(auth.uid()) then return false; end if;
  select email into v_email from auth.users where id = auth.uid();
  if coalesce(v_email, '') = '' then return false; end if;
  insert into seguimento_simulacoes (simulacao_id, user_id, email, fluxo, passo, proximo_envio, estado, consentimento_em)
    values (p_simulacao, auth.uid(), v_email, 'nutricao', 0, now() + interval '1 day', 'ativo', now())
  on conflict (simulacao_id) do update set estado = 'ativo', motivo = null, consentimento_em = now(), email = excluded.email,
    proximo_envio = case when seguimento_simulacoes.fluxo = 'recuperacao' then excluded.proximo_envio
                         else coalesce(seguimento_simulacoes.proximo_envio, excluded.proximo_envio) end,
    passo = case when seguimento_simulacoes.fluxo = 'recuperacao' then 0 else seguimento_simulacoes.passo end,
    tentativas = 0, erro = null,
    fluxo = 'nutricao', updated_at = now()
   where seguimento_simulacoes.fluxo in ('nutricao', 'recuperacao');
  insert into auditoria (user_id, acao, entidade, entidade_id) values (auth.uid(), 'seguimento_consentimento', 'simulacoes', p_simulacao::text);
  return true;
end $$;

-- Nutrição: igual à anterior, sem as linhas da recuperação (essas têm a sua própria função e regras).
create or replace function public.servico_seguimento_pendentes(p_limite integer default 50)
returns table (simulacao_id uuid, email text, nome text, fluxo text, passo integer, token uuid, codigo text, origem text, destino text,
               estado_simulacao text, propostas integer, encomenda text)
language plpgsql security definer set search_path to 'public' as $$
begin
  return query
  with alvo as (
    select s.simulacao_id from seguimento_simulacoes s
     where s.estado = 'ativo' and s.fluxo <> 'recuperacao' and s.proximo_envio <= now() order by s.proximo_envio limit greatest(1, least(p_limite, 200))
     for update skip locked),
  reserva as (
    update seguimento_simulacoes s set proximo_envio = now() + interval '15 minutes', updated_at = now()
      from alvo where s.simulacao_id = alvo.simulacao_id returning s.*)
  select r.simulacao_id, r.email, coalesce(c.nome, u.raw_user_meta_data ->> 'nome', '')::text, r.fluxo, r.passo, r.token,
         si.codigo, si.origem, si.destino, si.estado::text,
         (select count(*)::int from propostas p where p.simulacao_id = r.simulacao_id and p.estado = 'enviada'),
         (select e.codigo from encomendas e where e.simulacao_id = r.simulacao_id order by e.created_at desc limit 1)
    from reserva r join simulacoes si on si.id = r.simulacao_id
    left join clientes c on c.id = r.user_id left join auth.users u on u.id = r.user_id;
end $$;

-- «Deixar de receber» (ligação nos emails): passa a valer também para a recuperação e fica no histórico do CRM.
create or replace function public.servico_seguimento_sair(p_token uuid)
returns boolean language plpgsql security definer set search_path to 'public' as $$
declare v seguimento_simulacoes;
begin
  update seguimento_simulacoes set estado = 'cancelado', motivo = 'pediu para deixar de receber', proximo_envio = null,
         rec_consentimento = case when fluxo = 'recuperacao' then false else rec_consentimento end, updated_at = now()
   where token = p_token and fluxo in ('nutricao', 'recuperacao') and estado = 'ativo'
  returning * into v;
  if v.simulacao_id is null then return false; end if;
  if v.fluxo = 'recuperacao' then
    insert into crm_contactos (simulacao_id, cliente_id, canal, direcao, resultado, resumo)
      values (v.simulacao_id, v.user_id, 'email', 'entrada', 'recusou', 'Pediu para deixar de receber emails sobre esta simulação.');
  end if;
  return true;
end $$;

-- ---------------------------------------------------------------- 4. Deteção (tarefa agendada)
-- Marca as simulações abandonadas e avisa o cliente na Área de Cliente (sem email). Idempotente: pode correr a qualquer hora.
create or replace function private.crm_detetar_abandonos() returns integer
  language plpgsql security definer set search_path to 'public' as $$
declare cfg crm_configuracao; c record; v seguimento_simulacoes; n integer := 0; v_email text;
begin
  select * into cfg from crm_configuracao where id;
  if not found or not cfg.ativo then return 0; end if;
  for c in
    select s.id, s.cliente_id, s.codigo, s.origem, s.destino, max(a.created_at) as ultima
      from simulacoes s join simulacao_atividade a on a.simulacao_id = s.id
     where s.estado = 'rascunho' and s.created_at > now() - interval '30 days'
       and exists (select 1 from simulacao_atividade p where p.simulacao_id = s.id and p.tipo = 'propostas_vistas')
       and not exists (select 1 from seguimento_simulacoes g where g.simulacao_id = s.id and g.abandonada_em is not null)
     group by s.id, s.cliente_id, s.codigo, s.origem, s.destino
    having max(a.created_at) < now() - make_interval(mins => cfg.inatividade_min)
     limit 500
  loop
    select email into v_email from auth.users where id = c.cliente_id;
    if coalesce(v_email, '') = '' then continue; end if;
    insert into seguimento_simulacoes (simulacao_id, user_id, email, fluxo, passo, estado, crm_estado, abandonada_em, motivo)
      values (c.id, c.cliente_id, v_email, 'recuperacao', 0, 'inativo', 'abandonada', c.ultima, 'sem consentimento para emails')
    on conflict (simulacao_id) do update set abandonada_em = c.ultima, crm_estado = coalesce(seguimento_simulacoes.crm_estado, 'abandonada'),
      updated_at = now()
     where seguimento_simulacoes.fluxo = 'recuperacao' and seguimento_simulacoes.abandonada_em is null
    returning * into v;
    if v.simulacao_id is null then continue; end if;
    -- com consentimento e sem oposição: agenda o 1.º email da sequência
    if v.rec_consentimento and not private.crm_opos(c.cliente_id) then
      update seguimento_simulacoes set estado = 'ativo', motivo = null, proximo_envio = private.crm_proximo_envio(v), updated_at = now()
       where simulacao_id = c.id;
    end if;
    -- lembrete na Área de Cliente (não sai da plataforma): a todos os que não se opuseram
    if not private.crm_opos(c.cliente_id) then
      insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
        values (c.cliente_id, 'recuperacao_lembrete', 'A sua simulação ' || coalesce(c.codigo, '') || ' ficou a meio',
                'As propostas para ' || coalesce(c.origem, '') || ' → ' || coalesce(c.destino, '') || ' continuam guardadas. Pode retomar quando quiser, sem preencher tudo outra vez.',
                'simulacoes', c.id);
      insert into crm_contactos (simulacao_id, cliente_id, automatico, canal, passo, assunto, resultado)
        values (c.id, c.cliente_id, true, 'app', 1, 'Lembrete na Área de Cliente', 'enviado') on conflict do nothing;
    end if;
    n := n + 1;
  end loop;
  return n;
end $$;

-- Conservação: atividade com mais de 24 meses é apagada; o texto dos contactos antigos é anonimizado (fica o registo).
create or replace function private.crm_limpar() returns void
  language plpgsql security definer set search_path to 'public' as $$
begin
  delete from simulacao_atividade where created_at < now() - interval '24 months';
  update crm_contactos set resumo = null, assunto = null, erro = null where created_at < now() - interval '24 months' and (resumo is not null or assunto is not null);
end $$;

-- ---------------------------------------------------------------- 5. Envio (Edge Function «seguimento», ação «recuperacao»)
create or replace function public.servico_recuperacao_pendentes(p_limite integer default 20)
returns table (simulacao_id uuid, email text, nome text, passo integer, token uuid, codigo text, origem text, destino text,
               abandonada_em timestamptz, propostas_vistas jsonb, vistas_em timestamptz, propostas_agora jsonb)
language plpgsql security definer set search_path to 'public' as $$
declare cfg crm_configuracao; h integer := extract(hour from now() at time zone 'Europe/Lisbon');
begin
  select * into cfg from crm_configuracao where id;
  if not found or not cfg.ativo or h < cfg.hora_inicio or h >= cfg.hora_fim then return; end if;
  return query
  with cand as (
    select distinct on (s.user_id) s.simulacao_id, s.proximo_envio from seguimento_simulacoes s join simulacoes si on si.id = s.simulacao_id
     where s.fluxo = 'recuperacao' and s.estado = 'ativo' and s.rec_consentimento and s.proximo_envio <= now()
       and si.estado = 'rascunho'
       and not private.crm_opos(s.user_id)
       -- em utilização: atividade recente, não se envia nada
       and coalesce(private.crm_ultima_atividade(s.simulacao_id), '-infinity') < now() - make_interval(mins => cfg.inatividade_min)
       -- no máximo 1 email automático por cliente no intervalo configurado (todas as simulações)
       and not exists (select 1 from crm_contactos k where k.cliente_id = s.user_id and k.automatico and k.canal = 'email'
                        and k.resultado = 'enviado' and k.created_at > now() - make_interval(hours => cfg.intervalo_horas))
     order by s.user_id, s.proximo_envio),
  alvo as (
    select s.simulacao_id from seguimento_simulacoes s join cand on cand.simulacao_id = s.simulacao_id
     order by cand.proximo_envio limit greatest(1, least(p_limite, 100))
     for update of s skip locked),
  reserva as (
    update seguimento_simulacoes s set proximo_envio = now() + interval '15 minutes', updated_at = now()
      from alvo where s.simulacao_id = alvo.simulacao_id returning s.*)
  select r.simulacao_id, r.email, coalesce(c.nome, u.raw_user_meta_data ->> 'nome', '')::text,
         (private.crm_proximo_passo(r.passo)).passo, r.token, si.codigo, si.origem, si.destino, r.abandonada_em,
         coalesce(pv.dados -> 'propostas', '[]'::jsonb), pv.created_at,
         case when (private.crm_proximo_passo(r.passo)).passo in (2, 4) then private.crm_propostas_atuais(r.simulacao_id) else '[]'::jsonb end
    from reserva r join simulacoes si on si.id = r.simulacao_id
    left join clientes c on c.id = r.user_id left join auth.users u on u.id = r.user_id
    left join lateral (select a.dados, a.created_at from simulacao_atividade a where a.simulacao_id = r.simulacao_id and a.tipo = 'propostas_vistas'
                        order by a.created_at desc limit 1) pv on true;
end $$;

create or replace function public.servico_recuperacao_marcar(p_simulacao uuid, p_passo integer, p_ok boolean, p_assunto text default null, p_erro text default null)
returns text language plpgsql security definer set search_path to 'public' as $$
declare v seguimento_simulacoes; cfg crm_configuracao; esperado integer; n integer;
begin
  select * into cfg from crm_configuracao where id;
  select * into v from seguimento_simulacoes where simulacao_id = p_simulacao and fluxo = 'recuperacao' for update;
  if not found or v.estado <> 'ativo' then return 'ignorado'; end if;
  esperado := (private.crm_proximo_passo(v.passo)).passo;
  if esperado is distinct from p_passo then return 'ignorado'; end if;
  if p_ok then
    insert into crm_contactos (simulacao_id, cliente_id, automatico, canal, passo, assunto, resultado)
      values (p_simulacao, v.user_id, true, 'email', p_passo, left(p_assunto, 200), 'enviado') on conflict do nothing;
    get diagnostics n = row_count;
    update seguimento_simulacoes s set passo = p_passo, ultimo_envio = case when n > 0 then now() else s.ultimo_envio end, tentativas = 0, erro = null, updated_at = now()
     where s.simulacao_id = p_simulacao returning * into v;
    update seguimento_simulacoes s set proximo_envio = private.crm_proximo_envio(v),
           estado = case when (private.crm_proximo_passo(v.passo)).passo is null then 'concluido' else 'ativo' end,
           motivo = case when (private.crm_proximo_passo(v.passo)).passo is null then 'sequência terminada' else s.motivo end
     where s.simulacao_id = p_simulacao;
    return case when n > 0 then 'enviado' else 'duplicado' end;
  end if;
  insert into crm_contactos (simulacao_id, cliente_id, automatico, canal, passo, assunto, resultado, erro)
    values (p_simulacao, v.user_id, true, 'email', p_passo, left(p_assunto, 200), 'falhou', left(coalesce(p_erro, 'envio recusado'), 300));
  if v.tentativas + 1 >= coalesce(cfg.max_tentativas, 3) then
    update seguimento_simulacoes set tentativas = v.tentativas + 1, estado = 'falhou', proximo_envio = null, erro = left(p_erro, 300),
           motivo = 'o envio falhou ' || (v.tentativas + 1) || ' vezes', updated_at = now() where simulacao_id = p_simulacao;
    return 'falhou';
  end if;
  update seguimento_simulacoes set tentativas = v.tentativas + 1, proximo_envio = now() + interval '1 hour', erro = left(p_erro, 300), updated_at = now()
   where simulacao_id = p_simulacao;
  return 'repetir';
end $$;

-- ---------------------------------------------------------------- 6. Cliente
-- Sinais da app: atividade (a cada 60 s com o ecrã de propostas visível), propostas vistas (calculadas pelo servidor),
-- proposta aberta, comparação e retoma. Só o dono da simulação.
create or replace function public.simulacao_sinal(p_simulacao uuid, p_evento text, p_dados jsonb default '{}'::jsonb)
returns boolean language plpgsql security definer set search_path to 'public' as $$
declare s simulacoes; d jsonb := '{}'::jsonb; e uuid; nome text; n integer;
begin
  select * into s from simulacoes where id = p_simulacao;
  if not found or s.cliente_id is distinct from auth.uid() then raise exception 'Sem permissão.'; end if;
  if p_evento not in ('ativo', 'propostas_vistas', 'proposta_vista', 'comparou', 'retomou') then raise exception 'Evento desconhecido.'; end if;
  if s.estado <> 'rascunho' then return false; end if;
  if p_evento = 'ativo' then
    insert into simulacao_atividade (simulacao_id, cliente_id, tipo) values (p_simulacao, s.cliente_id, 'sinal')
    on conflict (simulacao_id) where tipo = 'sinal' do update set created_at = now();
    return true;
  end if;
  select count(*) into n from simulacao_atividade where simulacao_id = p_simulacao;
  if n >= 300 then return false; end if;   -- limite por simulação (o sinal acima continua a funcionar)
  if p_evento = 'propostas_vistas' then
    if exists (select 1 from simulacao_atividade where simulacao_id = p_simulacao and tipo = 'propostas_vistas' and created_at > now() - interval '2 minutes') then
      update simulacao_atividade set created_at = now() where simulacao_id = p_simulacao and tipo = 'sinal';
      return true;
    end if;
    d := jsonb_build_object('propostas', private.crm_propostas_atuais(p_simulacao));
  elsif p_evento = 'proposta_vista' then
    begin e := nullif(p_dados ->> 'prestador_id', '')::uuid; exception when others then e := null; end;
    select ed.nome into nome from empresas_disponiveis ed where ed.id = e;
    if nome is null then return false; end if;
    d := jsonb_build_object('prestador_id', e, 'prestador', nome);
  end if;
  insert into simulacao_atividade (simulacao_id, cliente_id, tipo, dados) values (p_simulacao, s.cliente_id, p_evento, d);
  insert into simulacao_atividade (simulacao_id, cliente_id, tipo) values (p_simulacao, s.cliente_id, 'sinal')
  on conflict (simulacao_id) where tipo = 'sinal' do update set created_at = now();
  -- voltou a uma simulação abandonada: passa a «interessado»
  update seguimento_simulacoes set crm_estado = 'interessado', updated_at = now()
   where simulacao_id = p_simulacao and fluxo = 'recuperacao' and crm_estado = 'abandonada' and p_evento <> 'propostas_vistas';
  update seguimento_simulacoes set crm_estado = 'interessado', updated_at = now()
   where simulacao_id = p_simulacao and fluxo = 'recuperacao' and crm_estado = 'abandonada' and p_evento = 'propostas_vistas'
     and abandonada_em < now() - interval '1 minute';
  return true;
end $$;

-- Consentimento explícito para os emails de recuperação desta simulação (caixa por marcar no ecrã de propostas).
create or replace function public.seguimento_recuperacao(p_simulacao uuid, p_aceito boolean)
returns boolean language plpgsql security definer set search_path to 'public' as $$
declare s simulacoes; v_email text; v seguimento_simulacoes;
begin
  select * into s from simulacoes where id = p_simulacao;
  if not found or s.cliente_id is distinct from auth.uid() then return false; end if;
  if not coalesce(p_aceito, false) then
    update seguimento_simulacoes set rec_consentimento = false, proximo_envio = null,
           estado = case when estado = 'ativo' then 'inativo' else estado end, motivo = 'retirou o consentimento', updated_at = now()
     where simulacao_id = p_simulacao and fluxo = 'recuperacao';
    insert into auditoria (user_id, acao, entidade, entidade_id) values (auth.uid(), 'recuperacao_sem_consentimento', 'simulacoes', p_simulacao::text);
    return true;
  end if;
  if s.estado <> 'rascunho' or private.crm_opos(auth.uid()) then return false; end if;
  select email into v_email from auth.users where id = auth.uid();
  if coalesce(v_email, '') = '' then return false; end if;
  insert into seguimento_simulacoes (simulacao_id, user_id, email, fluxo, passo, estado, rec_consentimento, rec_consentimento_em, consentimento_em)
    values (p_simulacao, auth.uid(), v_email, 'recuperacao', 0, 'inativo', true, now(), now())
  on conflict (simulacao_id) do update set rec_consentimento = true, rec_consentimento_em = now(), email = excluded.email, updated_at = now()
   where seguimento_simulacoes.fluxo = 'recuperacao'
  returning * into v;
  if v.simulacao_id is null then return false; end if;
  -- já abandonada (voltou e marcou a caixa): retoma a sequência onde ficou
  if v.abandonada_em is not null and v.estado in ('inativo', 'cancelado') then
    update seguimento_simulacoes set estado = case when private.crm_proximo_envio(v) is null then 'concluido' else 'ativo' end,
           proximo_envio = private.crm_proximo_envio(v), motivo = null, updated_at = now() where simulacao_id = p_simulacao;
  end if;
  insert into auditoria (user_id, acao, entidade, entidade_id) values (auth.uid(), 'recuperacao_consentimento', 'simulacoes', p_simulacao::text);
  return true;
end $$;

-- «Pedir assistência»: cria um contacto pendente no CRM e avisa a equipa da plataforma (na app, sem email).
create or replace function public.pedir_assistencia_simulacao(p_simulacao uuid, p_mensagem text default null)
returns boolean language plpgsql security definer set search_path to 'public' as $$
declare s simulacoes; v_email text;
begin
  select * into s from simulacoes where id = p_simulacao;
  if not found or s.cliente_id is distinct from auth.uid() then raise exception 'Sem permissão.'; end if;
  if length(coalesce(p_mensagem, '')) > 1000 then raise exception 'A mensagem é demasiado longa.'; end if;
  -- um pedido por hora e por simulação chega (evita pedidos repetidos ao carregar várias vezes)
  if exists (select 1 from crm_contactos where simulacao_id = p_simulacao and resultado = 'pediu_assistencia' and created_at > now() - interval '1 hour') then
    return true;
  end if;
  select email into v_email from auth.users where id = auth.uid();
  insert into seguimento_simulacoes (simulacao_id, user_id, email, fluxo, passo, estado, crm_estado, proximo_contacto, motivo)
    values (p_simulacao, auth.uid(), coalesce(v_email, ''), 'recuperacao', 0, 'inativo', 'contacto_pendente', now(), 'pediu assistência')
  on conflict (simulacao_id) do update set crm_estado = case when seguimento_simulacoes.crm_estado in ('recuperada', 'convertida') then seguimento_simulacoes.crm_estado else 'contacto_pendente' end,
    proximo_contacto = now(), updated_at = now();
  insert into simulacao_atividade (simulacao_id, cliente_id, tipo, dados) values (p_simulacao, s.cliente_id, 'assistencia', '{}'::jsonb);
  insert into crm_contactos (simulacao_id, cliente_id, canal, direcao, resultado, resumo)
    values (p_simulacao, s.cliente_id, 'app', 'entrada', 'pediu_assistencia', nullif(trim(coalesce(p_mensagem, '')), ''));
  insert into notificacoes (para_plataforma, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (true, 'crm_assistencia', 'Pedido de assistência na simulação ' || coalesce(s.codigo, ''),
            coalesce(s.origem, '') || ' → ' || coalesce(s.destino, '') || '. Veja em CRM, Recuperação de clientes.', 'simulacoes', p_simulacao);
  return true;
end $$;

create or replace function public.minhas_preferencias_comunicacao()
returns jsonb language sql stable security definer set search_path to 'public' as $$
  select coalesce((select jsonb_build_object('acompanhamento', p.acompanhamento, 'canal_email', p.canal_email, 'canal_whatsapp', p.canal_whatsapp,
           'canal_telefone', p.canal_telefone, 'oposicao_marketing', p.oposicao_marketing, 'updated_at', p.updated_at)
           from comunicacao_preferencias p where p.cliente_id = auth.uid()),
         jsonb_build_object('acompanhamento', true, 'canal_email', true, 'canal_whatsapp', false, 'canal_telefone', false, 'oposicao_marketing', false, 'updated_at', null)) $$;

create or replace function public.gravar_preferencias_comunicacao(p jsonb)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare b boolean; k text;
begin
  if auth.uid() is null or not exists (select 1 from clientes where id = auth.uid()) then raise exception 'Apenas clientes autenticados.'; end if;
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Dados inválidos.'; end if;
  foreach k in array array['acompanhamento', 'canal_email', 'canal_whatsapp', 'canal_telefone', 'oposicao_marketing'] loop
    if p ? k and jsonb_typeof(p -> k) <> 'boolean' then raise exception 'Dados inválidos.'; end if;
  end loop;
  insert into comunicacao_preferencias (cliente_id, acompanhamento, canal_email, canal_whatsapp, canal_telefone, oposicao_marketing, origem, atualizado_por)
    values (auth.uid(), coalesce((p ->> 'acompanhamento')::boolean, true), coalesce((p ->> 'canal_email')::boolean, true),
            coalesce((p ->> 'canal_whatsapp')::boolean, false), coalesce((p ->> 'canal_telefone')::boolean, false),
            coalesce((p ->> 'oposicao_marketing')::boolean, false), 'perfil', auth.uid())
  on conflict (cliente_id) do update set
    acompanhamento = coalesce((p ->> 'acompanhamento')::boolean, comunicacao_preferencias.acompanhamento),
    canal_email = coalesce((p ->> 'canal_email')::boolean, comunicacao_preferencias.canal_email),
    canal_whatsapp = coalesce((p ->> 'canal_whatsapp')::boolean, comunicacao_preferencias.canal_whatsapp),
    canal_telefone = coalesce((p ->> 'canal_telefone')::boolean, comunicacao_preferencias.canal_telefone),
    oposicao_marketing = coalesce((p ->> 'oposicao_marketing')::boolean, comunicacao_preferencias.oposicao_marketing),
    origem = 'perfil', atualizado_por = auth.uid(), updated_at = now();
  b := private.crm_opos(auth.uid());
  if b then   -- oposição: para já todos os envios automáticos (recuperação e nutrição) deste cliente
    insert into crm_contactos (simulacao_id, cliente_id, canal, direcao, resultado, resumo)
      select g.simulacao_id, g.user_id, 'app', 'entrada', 'recusou', 'Registou oposição às comunicações no perfil.'
        from seguimento_simulacoes g where g.user_id = auth.uid() and g.fluxo in ('recuperacao', 'nutricao') and g.estado = 'ativo';
    update seguimento_simulacoes set estado = 'cancelado', proximo_envio = null, motivo = 'oposição registada no perfil', updated_at = now()
     where user_id = auth.uid() and fluxo in ('recuperacao', 'nutricao') and estado = 'ativo';
  end if;
  insert into auditoria (user_id, acao, entidade, entidade_id, depois) values (auth.uid(), 'preferencias_comunicacao', 'clientes', auth.uid()::text, p);
  return public.minhas_preferencias_comunicacao();
end $$;

-- ---------------------------------------------------------------- 7. Administração (admin e operador da plataforma)
create or replace function public.crm_resumo(p_dias integer default 30)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare d integer := least(greatest(coalesce(p_dias, 30), 1), 365); r jsonb;
begin
  if not private.crm_equipa() then raise exception 'Sem permissão.'; end if;
  with b as (select * from seguimento_simulacoes where fluxo in ('recuperacao', 'nutricao', 'boas_vindas') and abandonada_em >= now() - make_interval(days => d)),
  t as (select count(*) ab, count(*) filter (where crm_estado = 'interessado') inter,
               count(*) filter (where crm_estado = 'contacto_pendente' or (proximo_contacto <= now() and crm_estado in ('abandonada', 'interessado', 'em_negociacao'))) pend,
               count(*) filter (where crm_estado = 'em_negociacao') neg, count(*) filter (where recuperada_em is not null) rec,
               count(*) filter (where convertida_em is not null) conv, count(*) filter (where crm_estado = 'perdida') perd,
               count(*) filter (where estado = 'falhou') falh from b)
  select jsonb_build_object('dias', d, 'abandonadas', ab, 'interessados', inter, 'pendentes', pend, 'negociacao', neg, 'recuperadas', rec,
           'conversoes', conv, 'perdidas', perd, 'falhas', falh,
           'taxa_recuperacao', case when ab > 0 then round(rec * 100.0 / ab, 1) end,
           'taxa_conversao', case when ab > 0 then round(conv * 100.0 / ab, 1) end,
           'em_utilizacao', (select count(distinct a.simulacao_id) from simulacao_atividade a join simulacoes s on s.id = a.simulacao_id
                              where a.tipo = 'sinal' and s.estado = 'rascunho' and a.created_at > now() - make_interval(mins => (select inatividade_min from crm_configuracao where id))))
    into r from t;
  return r;
end $$;

create or replace function public.crm_lista(p_estado text default null, p_texto text default null, p_responsavel uuid default null, p_dias integer default 90, p_limite integer default 200)
returns table (simulacao_id uuid, codigo text, cliente_id uuid, cliente text, email text, telefone text, origem text, destino text,
               crm_estado text, envio text, passo integer, abandonada_em timestamptz, ultima_atividade timestamptz, proximo_contacto timestamptz,
               responsavel_id uuid, responsavel text, motivo_abandono text, propostas integer, contactos integer, consentimento boolean,
               recuperada_em timestamptz, convertida_em timestamptz, erro text)
language plpgsql stable security definer set search_path to 'public' as $$
declare q text := nullif(lower(trim(coalesce(p_texto, ''))), '');
begin
  if not private.crm_equipa() then raise exception 'Sem permissão.'; end if;
  return query
  select g.simulacao_id, s.codigo::text, g.user_id, coalesce(c.nome, s.remetente ->> 'nome', '')::text, coalesce(c.email, g.email)::text,
         coalesce(c.telefone, s.remetente ->> 'telefone', s.remetente ->> 'phone')::text, s.origem, s.destino,
         g.crm_estado, g.estado, g.passo, g.abandonada_em, private.crm_ultima_atividade(g.simulacao_id), g.proximo_contacto,
         g.responsavel_id, ap.nome::text, g.motivo_abandono,
         coalesce((select jsonb_array_length(a.dados -> 'propostas') from simulacao_atividade a where a.simulacao_id = g.simulacao_id and a.tipo = 'propostas_vistas' order by a.created_at desc limit 1), 0)::int,
         (select count(*)::int from crm_contactos k where k.simulacao_id = g.simulacao_id),
         g.rec_consentimento and not private.crm_opos(g.user_id), g.recuperada_em, g.convertida_em, g.erro
    from seguimento_simulacoes g join simulacoes s on s.id = g.simulacao_id
    left join clientes c on c.id = g.user_id left join administradores_plataforma ap on ap.user_id = g.responsavel_id
   where g.crm_estado is not null
     and coalesce(g.abandonada_em, g.created_at) >= now() - make_interval(days => least(greatest(coalesce(p_dias, 90), 1), 730))
     and (p_estado is null or p_estado = '' or g.crm_estado = p_estado
          or (p_estado = 'pendentes' and (g.crm_estado = 'contacto_pendente' or (g.proximo_contacto <= now() and g.crm_estado in ('abandonada', 'interessado', 'em_negociacao'))))
          or (p_estado = 'falhou' and g.estado = 'falhou'))
     and (p_responsavel is null or g.responsavel_id = p_responsavel)
     and (q is null or lower(coalesce(s.codigo, '') || ' ' || coalesce(c.nome, '') || ' ' || coalesce(c.email, g.email, '') || ' ' || coalesce(c.telefone, '')
                             || ' ' || coalesce(s.origem, '') || ' ' || coalesce(s.destino, '')) like '%' || q || '%')
   order by (g.crm_estado = 'contacto_pendente') desc, coalesce(g.proximo_contacto, 'infinity') asc, g.abandonada_em desc nulls last
   limit least(greatest(coalesce(p_limite, 200), 1), 500);
end $$;

create or replace function public.crm_ficha(p_simulacao uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare g seguimento_simulacoes; s simulacoes; r jsonb;
begin
  if not private.crm_equipa() then raise exception 'Sem permissão.'; end if;
  select * into g from seguimento_simulacoes where simulacao_id = p_simulacao;
  select * into s from simulacoes where id = p_simulacao;
  if s.id is null then raise exception 'Simulação não encontrada.'; end if;
  select jsonb_build_object(
    'simulacao', jsonb_build_object('id', s.id, 'codigo', s.codigo, 'estado', s.estado, 'origem', s.origem, 'destino', s.destino, 'tipo_carga', s.tipo_carga,
       'descricao', s.descricao, 'quantidade', s.quantidade, 'peso_kg', s.peso_kg, 'volume_m3', s.volume_m3, 'data_prevista', s.data_prevista,
       'created_at', s.created_at, 'updated_at', s.updated_at),
    'cliente', (select jsonb_build_object('id', c.id, 'nome', c.nome, 'email', c.email, 'telefone', coalesce(c.telefone, s.remetente ->> 'telefone', s.remetente ->> 'phone'), 'estado', c.estado)
                  from clientes c where c.id = s.cliente_id),
    'preferencias', (select to_jsonb(p) - 'cliente_id' - 'atualizado_por' from comunicacao_preferencias p where p.cliente_id = s.cliente_id),
    'seguimento', case when g.simulacao_id is null then null else jsonb_build_object('fluxo', g.fluxo, 'estado', g.estado, 'passo', g.passo, 'crm_estado', g.crm_estado,
       'abandonada_em', g.abandonada_em, 'recuperada_em', g.recuperada_em, 'convertida_em', g.convertida_em, 'responsavel_id', g.responsavel_id,
       'motivo_abandono', g.motivo_abandono, 'proximo_contacto', g.proximo_contacto, 'proximo_envio', g.proximo_envio, 'consentimento', g.rec_consentimento,
       'consentimento_em', g.rec_consentimento_em, 'tentativas', g.tentativas, 'erro', g.erro, 'motivo', g.motivo, 'opos', private.crm_opos(g.user_id)) end,
    'propostas_vistas', (select jsonb_build_object('em', a.created_at, 'lista', a.dados -> 'propostas') from simulacao_atividade a
                          where a.simulacao_id = p_simulacao and a.tipo = 'propostas_vistas' order by a.created_at desc limit 1),
    'atividade', coalesce((select jsonb_agg(jsonb_build_object('tipo', a.tipo, 'em', a.created_at, 'prestador', a.dados ->> 'prestador') order by a.created_at desc)
                  from (select * from simulacao_atividade a where a.simulacao_id = p_simulacao order by a.created_at desc limit 100) a), '[]'::jsonb),
    'contactos', coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'em', k.created_at, 'canal', k.canal, 'direcao', k.direcao, 'automatico', k.automatico,
                  'passo', k.passo, 'assunto', k.assunto, 'resumo', k.resumo, 'resultado', k.resultado, 'erro', k.erro, 'autor', ap.nome) order by k.created_at desc)
                  from crm_contactos k left join administradores_plataforma ap on ap.user_id = k.autor_id where k.simulacao_id = p_simulacao), '[]'::jsonb),
    'equipa', coalesce((select jsonb_agg(jsonb_build_object('id', ap.user_id, 'nome', ap.nome) order by ap.nome) from administradores_plataforma ap
                  where ap.ativo and ap.papel in ('admin', 'operador')), '[]'::jsonb),
    'pode_configurar', private.e_admin_plataforma_papel(array['admin']))
  into r;
  return r;
end $$;

create or replace function public.crm_registar_contacto(p_simulacao uuid, p_canal text, p_resultado text, p_resumo text default null,
                                                        p_proximo timestamptz default null, p_direcao text default 'saida')
returns uuid language plpgsql security definer set search_path to 'public' as $$
declare s simulacoes; v_email text; id_novo uuid;
begin
  if not private.crm_equipa() then raise exception 'Sem permissão.'; end if;
  select * into s from simulacoes where id = p_simulacao;
  if not found then raise exception 'Simulação não encontrada.'; end if;
  if p_canal not in ('email', 'whatsapp', 'telefone', 'outro') then raise exception 'Canal inválido.'; end if;
  if p_resultado not in ('sem_resposta', 'interessado', 'vai_decidir', 'recusou', 'recuperado', 'outro', 'enviado') then raise exception 'Resultado inválido.'; end if;
  if p_direcao not in ('saida', 'entrada') then raise exception 'Direção inválida.'; end if;
  if length(coalesce(p_resumo, '')) > 2000 then raise exception 'O resumo é demasiado longo.'; end if;
  if p_proximo is not null and p_proximo < now() - interval '5 minutes' then raise exception 'O próximo contacto tem de ser no futuro.'; end if;
  insert into crm_contactos (simulacao_id, cliente_id, autor_id, canal, direcao, resultado, resumo)
    values (p_simulacao, s.cliente_id, auth.uid(), p_canal, p_direcao, p_resultado, nullif(trim(coalesce(p_resumo, '')), ''))
  returning id into id_novo;
  select email into v_email from auth.users where id = s.cliente_id;
  insert into seguimento_simulacoes (simulacao_id, user_id, email, fluxo, passo, estado, crm_estado)
    values (p_simulacao, s.cliente_id, coalesce(v_email, ''), 'recuperacao', 0, 'inativo', 'interessado')
  on conflict (simulacao_id) do nothing;
  update seguimento_simulacoes set proximo_contacto = p_proximo,
         responsavel_id = coalesce(responsavel_id, auth.uid()),
         -- quem pede para não ser contactado sai da sequência automática desta simulação
         rec_consentimento = case when p_resultado = 'recusou' then false else rec_consentimento end,
         estado = case when p_resultado = 'recusou' and estado = 'ativo' and fluxo = 'recuperacao' then 'cancelado' else estado end,
         proximo_envio = case when p_resultado = 'recusou' and fluxo = 'recuperacao' then null else proximo_envio end,
         crm_estado = case when crm_estado = 'contacto_pendente' and p_resultado <> 'sem_resposta' then 'em_negociacao' else crm_estado end,
         updated_at = now()
   where simulacao_id = p_simulacao;
  insert into auditoria (user_id, acao, entidade, entidade_id, depois)
    values (auth.uid(), 'crm_contacto', 'simulacoes', p_simulacao::text, jsonb_build_object('canal', p_canal, 'resultado', p_resultado, 'proximo', p_proximo));
  return id_novo;
end $$;

create or replace function public.crm_atualizar(p_simulacao uuid, p_dados jsonb)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare antes seguimento_simulacoes; depois seguimento_simulacoes; e text; m text; r uuid; px timestamptz;
begin
  if not private.crm_equipa() then raise exception 'Sem permissão.'; end if;
  if jsonb_typeof(p_dados) is distinct from 'object' then raise exception 'Dados inválidos.'; end if;
  select * into antes from seguimento_simulacoes where simulacao_id = p_simulacao for update;
  if not found or antes.crm_estado is null then raise exception 'Esta simulação não está no CRM.'; end if;
  if p_dados ? 'crm_estado' then
    e := p_dados ->> 'crm_estado';
    -- «recuperada» e «convertida» vêm só do que o cliente faz (nunca à mão)
    if e not in ('abandonada', 'interessado', 'contacto_pendente', 'em_negociacao', 'perdida') then raise exception 'Estado inválido.'; end if;
    if antes.crm_estado in ('recuperada', 'convertida') then raise exception 'Esta simulação já foi recuperada pelo cliente.'; end if;
  end if;
  if p_dados ? 'motivo_abandono' then
    m := nullif(p_dados ->> 'motivo_abandono', '');
    if m is not null and m not in ('preco', 'prazo', 'sem_prestador', 'a_comparar', 'mais_tarde', 'servico', 'outro') then raise exception 'Motivo inválido.'; end if;
  end if;
  if p_dados ? 'responsavel_id' then
    begin r := nullif(p_dados ->> 'responsavel_id', '')::uuid; exception when others then raise exception 'Responsável inválido.'; end;
    if r is not null and not exists (select 1 from administradores_plataforma where user_id = r and ativo and papel in ('admin', 'operador')) then
      raise exception 'Responsável inválido.'; end if;
  end if;
  if p_dados ? 'proximo_contacto' then
    begin px := nullif(p_dados ->> 'proximo_contacto', '')::timestamptz; exception when others then raise exception 'Data inválida.'; end;
  end if;
  update seguimento_simulacoes set
    crm_estado = case when p_dados ? 'crm_estado' then e else crm_estado end,
    motivo_abandono = case when p_dados ? 'motivo_abandono' then m else motivo_abandono end,
    responsavel_id = case when p_dados ? 'responsavel_id' then r else responsavel_id end,
    proximo_contacto = case when p_dados ? 'proximo_contacto' then px else proximo_contacto end,
    -- «perdida» ou pausar: a sequência automática para
    estado = case when fluxo = 'recuperacao' and estado = 'ativo' and (e = 'perdida' or coalesce((p_dados ->> 'pausar')::boolean, false)) then 'inativo' else estado end,
    proximo_envio = case when fluxo = 'recuperacao' and (e = 'perdida' or coalesce((p_dados ->> 'pausar')::boolean, false)) then null else proximo_envio end,
    updated_at = now()
  where simulacao_id = p_simulacao returning * into depois;
  insert into auditoria (user_id, acao, entidade, entidade_id, antes, depois)
    values (auth.uid(), 'crm_atualizar', 'simulacoes', p_simulacao::text,
            jsonb_build_object('crm_estado', antes.crm_estado, 'motivo_abandono', antes.motivo_abandono, 'responsavel_id', antes.responsavel_id, 'proximo_contacto', antes.proximo_contacto, 'estado', antes.estado),
            jsonb_build_object('crm_estado', depois.crm_estado, 'motivo_abandono', depois.motivo_abandono, 'responsavel_id', depois.responsavel_id, 'proximo_contacto', depois.proximo_contacto, 'estado', depois.estado));
  return jsonb_build_object('crm_estado', depois.crm_estado, 'estado', depois.estado);
end $$;

create or replace function public.crm_configuracao_ler()
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  if not private.crm_equipa() then raise exception 'Sem permissão.'; end if;
  return (select to_jsonb(c) - 'id' || jsonb_build_object('pode_configurar', private.e_admin_plataforma_papel(array['admin'])) from crm_configuracao c where c.id);
end $$;

create or replace function public.crm_configuracao_gravar(p jsonb)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare antes jsonb; x jsonb; ant integer := 0; n integer := 0;
begin
  if not private.e_admin_plataforma_papel(array['admin']) then raise exception 'Só o administrador da plataforma pode mudar a sequência.'; end if;
  if jsonb_typeof(p) is distinct from 'object' or jsonb_typeof(p -> 'passos') is distinct from 'array' or jsonb_array_length(p -> 'passos') <> 5 then raise exception 'A sequência tem de ter 5 passos.'; end if;
  for x in select * from jsonb_array_elements(p -> 'passos') loop
    n := n + 1;
    if (x ->> 'passo')::int is distinct from n or jsonb_typeof(x -> 'minutos') is distinct from 'number' or jsonb_typeof(x -> 'ativo') is distinct from 'boolean' then raise exception 'Passo % inválido.', n; end if;
    if (x ->> 'minutos')::int < 30 or (x ->> 'minutos')::int > 43200 or (x ->> 'minutos')::int <= ant then raise exception 'Os atrasos têm de crescer de passo para passo (mínimo 30 min, máximo 30 dias).'; end if;
    ant := (x ->> 'minutos')::int;
  end loop;
  select to_jsonb(c) into antes from crm_configuracao c where c.id;
  update crm_configuracao set
    passos = (select jsonb_agg(jsonb_build_object('passo', (y ->> 'passo')::int, 'minutos', (y ->> 'minutos')::int, 'ativo', (y ->> 'ativo')::boolean)) from jsonb_array_elements(p -> 'passos') y),
    inatividade_min = coalesce((p ->> 'inatividade_min')::int, inatividade_min),
    intervalo_horas = coalesce((p ->> 'intervalo_horas')::int, intervalo_horas),
    hora_inicio = coalesce((p ->> 'hora_inicio')::int, hora_inicio),
    hora_fim = coalesce((p ->> 'hora_fim')::int, hora_fim),
    max_tentativas = coalesce((p ->> 'max_tentativas')::int, max_tentativas),
    ativo = coalesce((p ->> 'ativo')::boolean, ativo),
    atualizado_por = auth.uid(), updated_at = now()
   where id;
  insert into auditoria (user_id, acao, entidade, entidade_id, antes, depois)
    values (auth.uid(), 'crm_configuracao', 'crm_configuracao', 'true', antes, (select to_jsonb(c) from crm_configuracao c where c.id));
  return public.crm_configuracao_ler();
end $$;

-- ---------------------------------------------------------------- Permissões
do $$
declare f text;
begin
  foreach f in array array[
    'private.crm_equipa()', 'private.crm_proximo_passo(integer)', 'private.crm_proximo_envio(public.seguimento_simulacoes)', 'private.crm_opos(uuid)',
    'private.crm_ultima_atividade(uuid)', 'private.crm_propostas_atuais(uuid)', 'private.crm_detetar_abandonos()', 'private.crm_limpar()',
    'public.servico_recuperacao_pendentes(integer)', 'public.servico_recuperacao_marcar(uuid, integer, boolean, text, text)',
    'public.simulacao_sinal(uuid, text, jsonb)', 'public.seguimento_recuperacao(uuid, boolean)', 'public.pedir_assistencia_simulacao(uuid, text)',
    'public.minhas_preferencias_comunicacao()', 'public.gravar_preferencias_comunicacao(jsonb)',
    'public.crm_resumo(integer)', 'public.crm_lista(text, text, uuid, integer, integer)', 'public.crm_ficha(uuid)',
    'public.crm_registar_contacto(uuid, text, text, text, timestamptz, text)', 'public.crm_atualizar(uuid, jsonb)',
    'public.crm_configuracao_ler()', 'public.crm_configuracao_gravar(jsonb)'] loop
    execute format('alter function %s owner to postgres', f);
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
  foreach f in array array[
    'public.simulacao_sinal(uuid, text, jsonb)', 'public.seguimento_recuperacao(uuid, boolean)', 'public.pedir_assistencia_simulacao(uuid, text)',
    'public.minhas_preferencias_comunicacao()', 'public.gravar_preferencias_comunicacao(jsonb)',
    'public.crm_resumo(integer)', 'public.crm_lista(text, text, uuid, integer, integer)', 'public.crm_ficha(uuid)',
    'public.crm_registar_contacto(uuid, text, text, text, timestamptz, text)', 'public.crm_atualizar(uuid, jsonb)',
    'public.crm_configuracao_ler()', 'public.crm_configuracao_gravar(jsonb)'] loop
    execute format('grant execute on function %s to authenticated', f);
  end loop;
  execute 'grant execute on function public.servico_recuperacao_pendentes(integer) to service_role';
  execute 'grant execute on function public.servico_recuperacao_marcar(uuid, integer, boolean, text, text) to service_role';
end $$;
alter function private.seguimento_estado_simulacao() owner to postgres;
alter function public.seguimento_simulacao(uuid, boolean) owner to postgres;
alter function public.servico_seguimento_pendentes(integer) owner to postgres;
alter function public.servico_seguimento_sair(uuid) owner to postgres;
revoke all on function public.servico_seguimento_pendentes(integer) from public, anon, authenticated;
revoke all on function public.servico_seguimento_sair(uuid) from public, anon, authenticated;
revoke all on function public.seguimento_simulacao(uuid, boolean) from public, anon;
grant execute on function public.servico_seguimento_pendentes(integer) to service_role;
grant execute on function public.servico_seguimento_sair(uuid) to service_role;
grant execute on function public.seguimento_simulacao(uuid, boolean) to authenticated;

-- ---------------------------------------------------------------- Tarefas agendadas
-- Uma só chamada por execução: deteta e, se houver emails na hora, chama a Edge Function «seguimento» (ação «recuperacao»).
create or replace function private.crm_tarefa() returns void
  language plpgsql security definer set search_path to 'public' as $$
begin
  perform private.crm_detetar_abandonos();
  if exists (select 1 from seguimento_simulacoes where fluxo = 'recuperacao' and estado = 'ativo' and proximo_envio <= now()) then
    perform private.chamar_funcao('seguimento', '{"acao":"recuperacao"}'::jsonb);
  end if;
end $$;
alter function private.crm_tarefa() owner to postgres;
revoke all on function private.crm_tarefa() from public, anon, authenticated;
-- elolog-recuperacao (5 em 5 min): deteta abandonos e chama a Edge Function só quando há emails na hora.
-- elolog-crm-limpeza (diária 03:41 UTC): conservação de 24 meses.
-- Como em 20261217700000: só na produção (cofre com url_projeto); na base do CI nada é agendado.
create or replace function private.agendar_tarefas_crm() returns void
  language plpgsql security definer set search_path to '' as $_$
begin
  perform cron.schedule('elolog-recuperacao', '*/5 * * * *', $c$select private.crm_tarefa()$c$);
  perform cron.schedule('elolog-crm-limpeza', '41 3 * * *', $c$select private.crm_limpar()$c$);
end $_$;
alter function private.agendar_tarefas_crm() owner to postgres;
revoke all on function private.agendar_tarefas_crm() from public, anon, authenticated;
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') and exists (select 1 from pg_extension where extname = 'supabase_vault') then
    if exists (select 1 from vault.secrets where name = 'url_projeto') then
      perform private.agendar_tarefas_crm();
    end if;
  end if;
end $$;

-- Para desfazer (pela ordem):
--   select cron.unschedule('elolog-recuperacao'); select cron.unschedule('elolog-crm-limpeza');
--   drop das funções novas acima; drop table crm_configuracao, comunicacao_preferencias, crm_contactos, simulacao_atividade;
--   delete from seguimento_simulacoes where fluxo = 'recuperacao'; repor as 3 restrições de seguimento_simulacoes e
--   as 4 funções redefinidas (seguimento_estado_simulacao, seguimento_simulacao, servico_seguimento_pendentes, servico_seguimento_sair)
--   a partir da linha de base 20261205000000; as colunas novas podem ficar (são todas opcionais ou com valor por omissão).
