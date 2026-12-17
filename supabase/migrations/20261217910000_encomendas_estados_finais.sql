-- Estados finais e dados da encomenda protegidos (auditoria 17/12: AUD-023 parcial, AUD-071, AUD-024).
--  1. Gatilho private.encomenda_proteger (BEFORE UPDATE em encomendas):
--     a) encomenda 'entregue' ou 'cancelada': preço, moeda, rota, carga, destinatário, valor declarado, descrição, morada de
--        recolha e data prevista já não mudam, venha de onde vier (API ou funções do servidor). Corrige-se com reembolso.
--     b) a partir de 'expedicao', por escrita direta da API (papel authenticated): rota, carga, destinatário, valor declarado e
--        morada de recolha já não mudam. As funções do servidor continuam a decidir as suas próprias regras.
--  2. AUD-024: a API deixa de poder escrever pin_validacao_hash e assinatura_documento_id (nada na app os escreve; eram a
--     única forma de cumprir o portão do terreno, o que permitia «assinar» sem cliente). O portão de Armazenamento para
--     encomendas criadas no terreno passa a aceitar também o comprovativo de recolha assinado (registar_comprovativo),
--     que é como a app recolhe a assinatura. A 17/12 a produção tem 0 encomendas de terreno e 0 com PIN/assinatura.
--  3. AUD-023: a receção no armazém (recibos_armazem) só é aceite até Armazenamento; depois de Expedição é recusada.
--  4. AUD-071: o gatilho auditar_estado passa a registar também rota, carga, cliente, destinatário, valor declarado,
--     observações, morada e data prevista (antes só estado, preço, suspensão, empresa e cliente).

-- 1 ----------------------------------------------------------------------------------------------------------------------
create or replace function private.encomenda_proteger() returns trigger
  language plpgsql set search_path to 'public' as $$
begin
  if old.estado in ('entregue', 'cancelada') and
     (old.preco_total, old.moeda, old.origem, old.destino, old.quantidade, old.peso_kg, old.volume_m3, old.volumes, old.valor_declarado,
      old.destinatario, old.tipo_carga, old.descricao, old.morada_recolha, old.data_prevista)
     is distinct from
     (new.preco_total, new.moeda, new.origem, new.destino, new.quantidade, new.peso_kg, new.volume_m3, new.volumes, new.valor_declarado,
      new.destinatario, new.tipo_carga, new.descricao, new.morada_recolha, new.data_prevista) then
    raise exception 'A encomenda % está %: o preço e os dados da carga já não podem mudar.', old.codigo,
      case old.estado when 'entregue' then 'levantada' else 'cancelada' end using errcode = '55000';
  end if;
  if current_user = 'authenticated' and old.estado >= 'expedicao' and
     (old.origem, old.destino, old.quantidade, old.peso_kg, old.volume_m3, old.volumes, old.valor_declarado, old.destinatario, old.tipo_carga, old.morada_recolha)
     is distinct from
     (new.origem, new.destino, new.quantidade, new.peso_kg, new.volume_m3, new.volumes, new.valor_declarado, new.destinatario, new.tipo_carga, new.morada_recolha) then
    raise exception 'A encomenda % já foi expedida: a rota, a carga e o destinatário já não podem mudar.', old.codigo using errcode = '55000';
  end if;
  return new;
end $$;
alter function private.encomenda_proteger() owner to postgres;
revoke all on function private.encomenda_proteger() from public, anon, authenticated;
drop trigger if exists encomenda_proteger on public.encomendas;
create trigger encomenda_proteger before update on public.encomendas for each row execute function private.encomenda_proteger();

-- 2 ----------------------------------------------------------------------------------------------------------------------
revoke update (pin_validacao_hash, assinatura_documento_id) on public.encomendas from authenticated;

-- Portão: comprovativo de recolha assinado também conta (resto da função igual a 20261216700000).
CREATE OR REPLACE FUNCTION "private"."encomenda_falta"("e" "public"."encomendas", "p_para" "public"."estado_encomenda", "p_excecao" "text" DEFAULT NULL::"text") RETURNS "text"[]
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare f text[] := '{}'; r recibos_armazem; v_pago numeric;
begin
  if e.estado = 'aprovacao' and p_para = 'armazenamento' then
    if not (e.criada_no_terreno or private.meu_papel() = 'admin_empresa') then f := f || text 'fluxo autorizado direto para armazém (registo no terreno ou administrador da empresa)'; end if;
    if length(trim(coalesce(p_excecao, ''))) < 5 then f := f || text 'motivo de exceção para dispensar a aprovação'; end if;
  end if;
  if p_para = 'armazenamento' then
    if e.criada_no_terreno then
      if e.cliente_id is null and coalesce(e.cliente_nome, '') = '' then f := f || text 'cliente'; end if;
      if coalesce(e.origem, '') = '' or coalesce(e.destino, '') = '' then f := f || text 'rota'; end if;
      if not exists (select 1 from pagamentos pg where pg.encomenda_id = e.id and pg.tipo <> 'reembolso' and pg.estado = 'pago') then f := f || text 'primeiro pagamento'; end if;
      if e.assinatura_documento_id is null and e.pin_validacao_hash is null
         and not exists (select 1 from comprovativos_terreno ct where ct.encomenda_id = e.id and ct.tipo = 'recolha'
                         and ct.resultado = 'recolhido' and ct.assinatura is not null) then f := f || text 'assinatura ou PIN do cliente'; end if;
    end if;
    select * into r from recibos_armazem where encomenda_id = e.id;
    if r.encomenda_id is null or not r.confirmado or r.quantidade_recebida is null then f := f || text 'receção no armazém com quantidade confirmada';
    elsif e.quantidade is not null and r.quantidade_recebida <> e.quantidade and coalesce(trim(r.ocorrencias), '') = '' then
      f := f || ('ocorrência a explicar a diferença de quantidade (' || r.quantidade_recebida || ' de ' || e.quantidade || ')'); end if;
  end if;
  if p_para = 'expedicao' and not exists (select 1 from recibos_armazem ra where ra.encomenda_id = e.id and ra.confirmado and ra.carga_conferida) then
    f := f || text 'receção confirmada e carga conferida pelo armazém'; end if;
  if p_para = 'expedicao' and coalesce(e.preco_total, 0) > 0 then
    -- Mesmo cálculo que o cliente e a operação veem (private.pagamento_estado): reembolsos subtraídos.
    v_pago := (private.pagamento_estado(e.id) ->> 'pago')::numeric;
    if v_pago < e.preco_total - 0.01 and not (private.meu_papel() = 'admin_empresa' and length(trim(coalesce(p_excecao, ''))) >= 5) then
      f := f || ('pagamento total do cliente (pago ' || private.valor_pt(v_pago) || ' de ' || private.valor_pt(e.preco_total) || ' ' || coalesce(e.moeda, 'EUR') ||
                 '; só o administrador da empresa pode expedir sem pagamento, indicando o motivo)'); end if;
  end if;
  if p_para = 'em_transito' and not (coalesce(e.navio, '') <> '' and coalesce(e.viagem, '') <> '' and e.partida_prevista is not null)
     and not exists (select 1 from manifesto_encomendas me join manifestos m on m.id = me.manifesto_id where me.encomenda_id = e.id
                      and coalesce(m.transportador, '') <> '' and coalesce(m.numero_viagem, '') <> '' and m.partida is not null) then
    f := f || text 'navio, viagem e data prevista de partida'; end if;
  if p_para = 'disponivel' and not exists (select 1 from trabalhos_terreno t where t.encomenda_id = e.id and t.tipo = 'processamento_destino' and t.estado = 'concluida') then
    f := f || text 'processamento no destino concluído'; end if;
  if p_para = 'entregue' then
    if e.estado <> 'disponivel' then f := f || text 'passar por Destino e Disponível (chegada e aviso ao cliente)'; end if;
    if not private.entrega_confirmada(e.id) then f := f || text 'confirmação do levantamento (identificação e assinatura/PIN)'; end if;
  end if;
  return f;
end $$;

alter function private.encomenda_falta(public.encomendas, public.estado_encomenda, text) owner to postgres;

-- 3 ----------------------------------------------------------------------------------------------------------------------
create or replace function private.rececao_so_ate_armazenamento() returns trigger
  language plpgsql security definer set search_path to 'public' as $$
declare v_estado estado_encomenda; v_codigo text;
begin
  select estado, codigo into v_estado, v_codigo from encomendas where id = new.encomenda_id;
  if v_estado >= 'expedicao' then
    raise exception 'A encomenda % já saiu do armazém: a receção já não pode ser registada nem alterada.', v_codigo using errcode = '55000';
  end if;
  return new;
end $$;
alter function private.rececao_so_ate_armazenamento() owner to postgres;
revoke all on function private.rececao_so_ate_armazenamento() from public, anon, authenticated;
drop trigger if exists rececao_so_ate_armazenamento on public.recibos_armazem;
create trigger rececao_so_ate_armazenamento before insert or update on public.recibos_armazem
  for each row execute function private.rececao_so_ate_armazenamento();

-- 4 ----------------------------------------------------------------------------------------------------------------------
drop trigger if exists auditar_estado on public.encomendas;
create trigger auditar_estado after update on public.encomendas for each row
  when ((old.estado, old.preco_total, old.suspensa, old.empresa_id, old.cliente_id, old.origem, old.destino, old.quantidade, old.peso_kg,
         old.volume_m3, old.valor_declarado, old.destinatario, old.cliente_nome, old.cliente_nif, old.cliente_telefone, old.observacoes,
         old.morada_recolha, old.data_prevista)
        is distinct from
        (new.estado, new.preco_total, new.suspensa, new.empresa_id, new.cliente_id, new.origem, new.destino, new.quantidade, new.peso_kg,
         new.volume_m3, new.valor_declarado, new.destinatario, new.cliente_nome, new.cliente_nif, new.cliente_telefone, new.observacoes,
         new.morada_recolha, new.data_prevista))
  execute function private.auditar_alteracao('id,codigo,empresa_id,estado,preco_total,suspensa,suspensa_motivo,cliente_id,origem,destino,quantidade,peso_kg,volume_m3,valor_declarado,destinatario,cliente_nome,cliente_nif,cliente_telefone,observacoes,morada_recolha,data_prevista');
