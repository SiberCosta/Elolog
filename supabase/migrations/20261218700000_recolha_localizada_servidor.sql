-- N-02 (análise de 18/12/2026, decisão da ana: «morada deve ser localizada no servidor»).
-- Antes, o preço da recolha usava recolha_lat/recolha_lon escritos pelo navegador do cliente: com uma localização falsa perto do
-- armazém, a recolha saía quase grátis (private.km_recolha só limitava os km às coordenadas, que também vinham do cliente).
-- Agora:
--  1. Colunas novas recolha_lat_srv, recolha_lon_srv, recolha_morada_srv e recolha_localizada_em: só o servidor as escreve
--     (Edge Function «localizar-recolha» → servico_recolha_localizada). O cliente não tem INSERT/UPDATE nestas colunas.
--  2. Gatilho recolha_servidor (antes de gravar): recolha_lat/recolha_lon passam a ser SEMPRE as do servidor, e só enquanto a
--     morada for a mesma que o servidor localizou. O que o navegador escrever nestas duas colunas é ignorado.
--  3. Ao enviar ao prestador (rascunho → enviada), se há recolha na morada, o prestador tem armazéns ativos e a morada não foi
--     localizada pelo servidor, o preço automático é retirado: o pedido chega como «Pedido de cotação» e o prestador indica o
--     preço ao aceitar (fluxo que já existe). Assim nenhum preço usa uma distância que o servidor não confirmou.
-- O resto do motor de preços não muda: enviar_simulacao e private.km_recolha continuam iguais.

alter table public.simulacoes
  add column recolha_lat_srv numeric,
  add column recolha_lon_srv numeric,
  add column recolha_morada_srv text,
  add column recolha_localizada_em timestamptz;

comment on column public.simulacoes.recolha_lat_srv is 'Latitude da morada de recolha localizada pelo servidor (N-02, 18/12/2026). Só o servidor escreve.';
comment on column public.simulacoes.recolha_lon_srv is 'Longitude da morada de recolha localizada pelo servidor (N-02). Só o servidor escreve.';
comment on column public.simulacoes.recolha_morada_srv is 'Texto da morada que o servidor localizou; se a morada mudar, as coordenadas deixam de valer.';

create function private.simulacao_recolha_servidor()
 returns trigger
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  if new.recolha_na_morada and new.recolha_lat_srv is not null and new.recolha_lon_srv is not null
     and new.morada_recolha is not distinct from new.recolha_morada_srv then
    new.recolha_lat := new.recolha_lat_srv; new.recolha_lon := new.recolha_lon_srv;
  else
    new.recolha_lat := null; new.recolha_lon := null;
  end if;
  if tg_op = 'UPDATE' and old.estado = 'rascunho' and new.estado = 'enviada' and new.recolha_na_morada and new.recolha_lat is null
     and exists (select 1 from public.armazens a where a.empresa_id = new.empresa_destinatario_id and a.ativo) then
    new.preco_estimado := null; new.preco_detalhe := null; new.tarifa_estimada_id := null;
  end if;
  return new;
end $function$;
alter function private.simulacao_recolha_servidor() owner to postgres;
revoke all on function private.simulacao_recolha_servidor() from public, anon, authenticated;
create trigger recolha_servidor before insert or update on public.simulacoes
  for each row execute function private.simulacao_recolha_servidor();

-- Chamada só pela Edge Function «localizar-recolha» (service_role). Grava as coordenadas se a simulação for do cliente, estiver
-- em rascunho, tiver recolha na morada e a morada for exatamente a que foi localizada.
create function public.servico_recolha_localizada(p_simulacao uuid, p_cliente uuid, p_morada text, p_lat numeric, p_lon numeric)
 returns boolean
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare n int;
begin
  if p_lat is null or p_lon is null or abs(p_lat) > 90 or abs(p_lon) > 180 then return false; end if;
  update public.simulacoes s
     set recolha_lat_srv = p_lat, recolha_lon_srv = p_lon, recolha_morada_srv = p_morada, recolha_localizada_em = now()
   where s.id = p_simulacao and s.cliente_id = p_cliente and s.estado = 'rascunho' and s.recolha_na_morada
     and s.morada_recolha is not distinct from p_morada;
  get diagnostics n = row_count;
  return n = 1;
end $function$;
alter function public.servico_recolha_localizada(uuid, uuid, text, numeric, numeric) owner to postgres;
revoke all on function public.servico_recolha_localizada(uuid, uuid, text, numeric, numeric) from public, anon, authenticated;
grant execute on function public.servico_recolha_localizada(uuid, uuid, text, numeric, numeric) to service_role;
