-- v189 — Modelo híbrido C (1/3): tarifas de transporte de viaturas (carros, motas, carrinhas como carga).
-- Não confundir com tarifas_veiculos (viaturas de RECOLHA, saída + km). Ver documentacao/MODELO_HIBRIDO.md.
-- Cada prestador usa o seu método. Em vigor não muda de preço: guarda-se uma nova versão (histórico em tarifas_historico).

create table if not exists public.tarifas_viaturas (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid references public.empresas(id) on delete cascade,          -- null = referência geral da Elolog
  tarifa_pai_id uuid references public.tarifas_viaturas(id), versao int not null default 1,
  nome text not null check (length(trim(nome)) between 1 and 120),
  metodo text not null check (metodo in ('categoria','marca_modelo','volume_m3','dimensoes','contentor','cotacao')),
  categoria text check (categoria in ('mota','ligeiro','suv','carrinha','pesado','outro')),
  marca text check (marca is null or length(marca) <= 60), modelo text check (modelo is null or length(modelo) <= 60),
  contentor text check (contentor in ('20','40','40hc','partilhado')),
  preco numeric check (preco is null or (preco >= 0 and preco <= 1000000)),
  preco_m3 numeric check (preco_m3 is null or (preco_m3 >= 0 and preco_m3 <= 100000)),
  preco_minimo numeric not null default 0 check (preco_minimo >= 0 and preco_minimo <= 1000000),
  preco_maximo numeric check (preco_maximo is null or preco_maximo > 0),
  comprimento_max numeric check (comprimento_max is null or comprimento_max > 0),
  largura_max numeric check (largura_max is null or largura_max > 0),
  altura_max numeric check (altura_max is null or altura_max > 0),
  origem text, destino text, moeda text not null default 'EUR' check (moeda ~ '^[A-Z]{3}$'),
  seguro_pct numeric not null default 0 check (seguro_pct >= 0 and seguro_pct <= 20),
  seguro_minimo numeric not null default 0 check (seguro_minimo >= 0),
  inoperacional_tipo text not null default 'fixo' check (inoperacional_tipo in ('fixo','percentual')),
  inoperacional_valor numeric not null default 0 check (inoperacional_valor >= 0),
  taxas jsonb not null default '[]'::jsonb check (jsonb_typeof(taxas) = 'array' and jsonb_array_length(taxas) <= 20),
  custo_operacional numeric not null default 0 check (custo_operacional >= 0),
  prazo_dias int check (prazo_dias is null or prazo_dias between 1 and 365),
  modalidade text check (modalidade is null or length(modalidade) <= 60),
  servicos_incluidos text[] not null default '{}', exclusoes text[] not null default '{}',
  estado text not null default 'aprovada' check (estado in ('rascunho','aprovada','suspensa','inativa','substituida')),
  validade_inicio date, validade_fim date, motivo_alteracao text, motivo_decisao text,
  criado_por uuid references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  constraint tarifas_viaturas_validade check (validade_fim is null or validade_inicio is null or validade_fim >= validade_inicio),
  constraint tarifas_viaturas_maximo check (preco_maximo is null or preco_maximo >= preco_minimo),
  constraint tarifas_viaturas_metodo check (case metodo
    when 'categoria' then categoria is not null and preco is not null
    when 'marca_modelo' then marca is not null and preco is not null
    when 'volume_m3' then preco_m3 is not null
    when 'dimensoes' then preco_m3 is not null
    when 'contentor' then contentor is not null and preco is not null
    else true end),
  constraint tarifas_viaturas_listas check (cardinality(servicos_incluidos) <= 20 and cardinality(exclusoes) <= 20));
create index if not exists tarifas_viaturas_empresa on public.tarifas_viaturas (empresa_id, estado);
create index if not exists tarifas_viaturas_pai on public.tarifas_viaturas (tarifa_pai_id);
create index if not exists tarifas_viaturas_criado_por on public.tarifas_viaturas (criado_por);

-- dados da viatura no pedido e na encomenda (categoria, marca, modelo, medidas, se anda, contentor preferido)
alter table public.simulacoes add column if not exists viatura jsonb check (viatura is null or jsonb_typeof(viatura) = 'object');
alter table public.encomendas add column if not exists viatura jsonb check (viatura is null or jsonb_typeof(viatura) = 'object');
alter table public.propostas add column if not exists prazo_detalhe jsonb;   -- prazo, modalidade, serviços e exclusões da proposta

alter table public.tarifas_viaturas enable row level security;
revoke all on public.tarifas_viaturas from anon;
grant select, insert, update on public.tarifas_viaturas to authenticated;
do $$ begin
  if not exists (select 1 from pg_policies where tablename = 'tarifas_viaturas' and policyname = 'tvi_admin') then
    create policy tvi_admin on public.tarifas_viaturas for all to authenticated using (private.e_admin_plataforma()) with check (private.e_admin_plataforma());
  end if;
  if not exists (select 1 from pg_policies where tablename = 'tarifas_viaturas' and policyname = 'tvi_empresa') then
    create policy tvi_empresa on public.tarifas_viaturas for all to authenticated
      using (empresa_id = private.minha_empresa() and private.papel_em(array['admin_empresa','financeiro']))
      with check (empresa_id = private.minha_empresa() and private.papel_em(array['admin_empresa','financeiro']));
  end if;
  if not exists (select 1 from pg_policies where tablename = 'tarifas_viaturas' and policyname = 'tvi_ver') then
    create policy tvi_ver on public.tarifas_viaturas for select to authenticated
      using ((empresa_id = private.minha_empresa()) or (empresa_id is null and estado = 'aprovada' and private.minha_empresa() is not null));
  end if;
end $$;

-- guarda: o prestador cria tarifas que entram em vigor; não aprova nem reativa o que a Elolog suspendeu; uma tarifa em vigor não muda de preço
create or replace function private.viatura_guarda() returns trigger language plpgsql security definer set search_path = public as $$
declare admin boolean := auth.uid() is null or private.e_admin_plataforma();
begin
  new.updated_at := now();
  new.marca := nullif(trim(new.marca), ''); new.modelo := nullif(trim(new.modelo), ''); new.nome := trim(new.nome);
  if new.taxas is not null and exists (select 1 from jsonb_array_elements(new.taxas) x
      where jsonb_typeof(x) <> 'object' or coalesce(trim(x ->> 'nome'), '') = '' or (x ->> 'tipo') not in ('fixo','percentual')
         or coalesce((x ->> 'valor')::numeric, -1) < 0 or (x ->> 'valor')::numeric > 1000000) then
    raise exception 'Cada taxa precisa de nome, tipo (fixo ou percentual) e valor não negativo.';
  end if;
  if tg_op = 'INSERT' then
    if not admin then
      if new.empresa_id is null then raise exception 'As tarifas gerais de viaturas são da administração Elolog.' using errcode = '42501'; end if;
      if new.estado not in ('rascunho','aprovada','inativa') then new.estado := 'aprovada'; end if;
      new.motivo_decisao := null;
    end if;
    if new.tarifa_pai_id is null then new.versao := 1; end if;
  else
    new.empresa_id := old.empresa_id; new.tarifa_pai_id := old.tarifa_pai_id; new.criado_por := old.criado_por; new.created_at := old.created_at;
    if not admin then
      new.motivo_decisao := old.motivo_decisao;
      if new.estado is distinct from old.estado and (old.estado = 'suspensa' or new.estado = 'suspensa') then
        raise exception 'Esta tarifa foi suspensa pela Elolog: só a Elolog a pode reativar.' using errcode = '42501';
      end if;
    end if;
    if old.estado <> 'rascunho' and (to_jsonb(new) - array['estado','motivo_alteracao','motivo_decisao','updated_at','nome'])
                                 is distinct from (to_jsonb(old) - array['estado','motivo_alteracao','motivo_decisao','updated_at','nome']) then
      raise exception 'Uma tarifa de viatura já usada não muda de preço nem de condições: guarde uma nova versão (os preços já dados mantêm-se).';
    end if;
  end if;
  return new;
end $$;
create or replace trigger tarifas_viaturas_guarda before insert or update on public.tarifas_viaturas for each row execute function private.viatura_guarda();
create or replace trigger tarifas_viaturas_registo after insert or update on public.tarifas_viaturas for each row execute function private.tarifa_registo();

-- nova versão: copia a tarifa com as alterações, a anterior passa a «substituída» (as simulações antigas guardam o preço que tinham)
create or replace function public.viatura_nova_versao(p_base uuid, p_dados jsonb, p_motivo text)
returns public.tarifas_viaturas language plpgsql security definer set search_path = public as $$
declare a tarifas_viaturas; n tarifas_viaturas;
begin
  select * into a from tarifas_viaturas where id = p_base for update;
  if not found then raise exception 'Tarifa inexistente.'; end if;
  if not (auth.uid() is null or private.e_admin_plataforma() or (a.empresa_id = private.minha_empresa() and private.papel_em(array['admin_empresa','financeiro']))) then
    raise exception 'Sem permissão para alterar esta tarifa.' using errcode = '42501'; end if;
  if a.estado = 'suspensa' and not private.e_admin_plataforma() then raise exception 'Esta tarifa foi suspensa pela Elolog.' using errcode = '42501'; end if;
  if coalesce(trim(p_motivo), '') = '' then raise exception 'Indique o motivo da alteração: fica no histórico.'; end if;
  n := jsonb_populate_record(a, (to_jsonb(a) || coalesce(p_dados, '{}') ||
       jsonb_build_object('id', gen_random_uuid(), 'tarifa_pai_id', coalesce(a.tarifa_pai_id, a.id), 'versao', a.versao + 1, 'estado', 'aprovada',
                          'motivo_alteracao', trim(p_motivo), 'criado_por', auth.uid(), 'created_at', now(), 'empresa_id', a.empresa_id)));
  update tarifas_viaturas set estado = 'substituida', motivo_alteracao = trim(p_motivo) where id = a.id;
  insert into tarifas_viaturas select n.* returning * into n;
  return n;
end $$;
revoke all on function public.viatura_nova_versao(uuid, jsonb, text) from public, anon;
grant execute on function public.viatura_nova_versao(uuid, jsonb, text) to authenticated;
