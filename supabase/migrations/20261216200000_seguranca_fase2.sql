-- Auditoria de 16/12/2026: condições do Conselho ao PR 102 (R2, R3) e fase 2 de segurança (AUD-007, AUD-011, AUD-012).
-- Não muda regras de negócio aprovadas. Leitura da produção (16/12, só consulta): 0 pagamentos, documentos ou trabalhos de terreno
-- com empresa diferente da encomenda; 2 administradores da plataforma ativos, ambos com segundo fator verificado.
--
-- R2 · Nomes: a regra *_nome_seguro (20261216100000) passa a responder com uma frase clara em vez do nome técnico da regra.
--   O CHECK fica como rede de segurança; este gatilho corre antes dele.
-- R3 · Reembolsos: um reembolso concluído (tipo 'reembolso', estado 'pago') não pode passar o valor pago líquido da encomenda,
--   bloqueia a encomenda (FOR UPDATE) para que dois pedidos ao mesmo tempo não passem os dois, e o mesmo reembolso
--   (mesmo valor e motivo) repetido em menos de 2 minutos é recusado (duplo clique). Vale para o ecrã e para a API.
-- AUD-007 · Pagamentos, documentos e trabalhos de terreno só podem apontar para encomendas da mesma empresa.
-- AUD-011 · Só o papel admin da equipa da plataforma altera regras de comissão (decisão do Siber 09/12 15:27);
--   o resto da equipa continua a ler (política admin_plataforma_le).
-- AUD-012 · Encomendas só se criam pelas funções do servidor (criar_encomenda_prestador, aceitar_simulacao,
--   aceitar_proposta), que congelam a comissão; a app não faz INSERT direto.

-- R2 -------------------------------------------------------------------------------------------------------------
create or replace function private.nome_seguro_validar()
 returns trigger
 language plpgsql
 set search_path to 'public'
as $function$
begin
  if new.nome is not null and (char_length(new.nome) > 200 or new.nome ~ '[<>`[:cntrl:]]') then
    raise exception 'O nome não pode ter os caracteres < > ` nem mais de 200 caracteres.' using errcode = '23514';
  end if;
  return new;
end
$function$;
revoke all on function private.nome_seguro_validar() from public;

drop trigger if exists nome_seguro on public.clientes;
create trigger nome_seguro before insert or update of nome on public.clientes for each row execute function private.nome_seguro_validar();
drop trigger if exists nome_seguro on public.funcionarios;
create trigger nome_seguro before insert or update of nome on public.funcionarios for each row execute function private.nome_seguro_validar();
drop trigger if exists nome_seguro on public.empresas;
create trigger nome_seguro before insert or update of nome on public.empresas for each row execute function private.nome_seguro_validar();

-- AUD-007 --------------------------------------------------------------------------------------------------------
create or replace function private.coerencia_empresa_encomenda()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if new.encomenda_id is not null and new.empresa_id is not null
     and not exists (select 1 from encomendas e where e.id = new.encomenda_id and e.empresa_id = new.empresa_id) then
    raise exception 'A encomenda indicada não pertence a esta empresa.' using errcode = '42501';
  end if;
  return new;
end
$function$;
alter function private.coerencia_empresa_encomenda() owner to postgres;
revoke all on function private.coerencia_empresa_encomenda() from public, anon, authenticated;

drop trigger if exists coerencia_empresa on public.pagamentos;
create trigger coerencia_empresa before insert or update of empresa_id, encomenda_id on public.pagamentos
  for each row execute function private.coerencia_empresa_encomenda();
drop trigger if exists coerencia_empresa on public.documentos;
create trigger coerencia_empresa before insert or update of empresa_id, encomenda_id on public.documentos
  for each row execute function private.coerencia_empresa_encomenda();
drop trigger if exists coerencia_empresa on public.trabalhos_terreno;
create trigger coerencia_empresa before insert or update of empresa_id, encomenda_id on public.trabalhos_terreno
  for each row execute function private.coerencia_empresa_encomenda();

-- R3 -------------------------------------------------------------------------------------------------------------
-- Corre depois de pagamento_reembolso_estado (ordem alfabética dos gatilhos BEFORE), que já trocou 'reembolsado' por 'pago'.
create or replace function private.pagamento_reembolso_limite()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare v_enc uuid; v_bruto numeric; v_reemb numeric; v_liquido numeric;
begin
  if new.tipo <> 'reembolso' or new.estado <> 'pago' then return new; end if;
  select id into v_enc from encomendas where id = new.encomenda_id for update;
  if v_enc is null then raise exception 'Encomenda não encontrada.'; end if;
  if tg_op = 'INSERT' and exists (
       select 1 from pagamentos p
        where p.encomenda_id = new.encomenda_id and p.tipo = 'reembolso' and p.estado = 'pago' and p.valor = new.valor
          and coalesce(p.motivo_anulacao, '') = coalesce(new.motivo_anulacao, '') and p.created_at > now() - interval '2 minutes') then
    raise exception 'Este reembolso já foi registado há instantes. Atualize a página antes de repetir.' using errcode = '23505';
  end if;
  select coalesce(sum(valor) filter (where tipo <> 'reembolso'), 0),
         coalesce(sum(valor) filter (where tipo = 'reembolso' and id is distinct from new.id), 0)
    into v_bruto, v_reemb
    from pagamentos where encomenda_id = new.encomenda_id and estado = 'pago';
  v_liquido := round(v_bruto - v_reemb, 2);
  if new.valor > v_liquido + 0.005 then
    raise exception 'O reembolso não pode passar o valor pago líquido da encomenda (%).', to_char(greatest(v_liquido, 0), 'FM999999990.00')
      using errcode = '23514';
  end if;
  return new;
end
$function$;
alter function private.pagamento_reembolso_limite() owner to postgres;
revoke all on function private.pagamento_reembolso_limite() from public, anon, authenticated;

drop trigger if exists pagamento_reembolso_limite on public.pagamentos;
create trigger pagamento_reembolso_limite before insert or update of estado, tipo, valor, encomenda_id on public.pagamentos
  for each row execute function private.pagamento_reembolso_limite();

-- AUD-011 --------------------------------------------------------------------------------------------------------
alter policy comissoes_admin on public.regras_comissao
  using (private.e_admin_plataforma_admin()) with check (private.e_admin_plataforma_admin());

-- AUD-012 --------------------------------------------------------------------------------------------------------
drop policy if exists enc_empresa_criar on public.encomendas;
revoke insert on table public.encomendas from anon, authenticated;
