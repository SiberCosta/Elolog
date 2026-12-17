-- AUD-025, parte 2 (auditoria 17/12): o cliente deixa de ler o histórico da encomenda linha a linha.
-- Antes: a política enc_historico_ver deixava o cliente ler encomenda_historico inteiro das suas encomendas, incluindo
-- motivo_excecao (justificação interna de uma passagem fora da regra), user_id do funcionário e ids de documentos.
-- Agora:
--  1. A leitura direta da tabela fica só para a equipa da empresa (com as mesmas regras de encomendas, incluindo o
--     operador de terreno) e para a administração da ELOLog (política admin_plataforma_le, sem mudança).
--  2. O cliente lê pela função historico_cliente(encomendas): só as suas encomendas e só os campos que a app já lhe
--     mostrava (estado anterior e novo, responsável, observação, data). A observação continua visível ao cliente,
--     como até aqui (a app avisa a equipa disso ao reagendar a recolha).
-- Ordem na produção: este script ANTES da app nova (a app antiga, sem a função, só deixa de mostrar o último passo).

drop policy if exists enc_historico_ver on public.encomenda_historico;
create policy enc_historico_empresa on public.encomenda_historico for select to authenticated
  using (exists (select 1 from public.encomendas en where en.id = encomenda_historico.encomenda_id
                   and en.empresa_id = (select private.minha_empresa())));

create function public.historico_cliente(p_encomendas uuid[])
 returns table(encomenda_id uuid, de estado_encomenda, para estado_encomenda, responsavel text, nota text, created_at timestamptz)
 language sql
 stable
 security definer
 set search_path to 'public'
as $function$
  select h.encomenda_id, h.de, h.para, h.responsavel, h.nota, h.created_at
    from encomenda_historico h join encomendas e on e.id = h.encomenda_id
   where e.cliente_id = (select auth.uid()) and auth.uid() is not null
     and h.encomenda_id = any (coalesce(p_encomendas, '{}'::uuid[]))
   order by h.created_at desc
   limit 1000
$function$;
alter function public.historico_cliente(uuid[]) owner to postgres;
revoke all on function public.historico_cliente(uuid[]) from public, anon;
grant execute on function public.historico_cliente(uuid[]) to authenticated, service_role;
