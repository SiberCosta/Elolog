-- Auditoria de 16/12/2026, fase 3e (AUD-021). As encomendas de demonstração (código ELO_DEMO-…) já não geravam avisos
-- automáticos (20261216000000), mas continuavam a gerar e-mails, eventos de webhook e lançamentos de comissão.
-- Agora a fila de e-mails, a fila de webhooks e o livro de comissões ignoram-nas à entrada (o INSERT é descartado em silêncio).
-- Os avisos dentro da aplicação continuam (servem para mostrar a plataforma). Nada muda para as encomendas reais.

create or replace function private.e_demo_encomenda(p_encomenda uuid)
 returns boolean
 language sql
 stable
 security definer
 set search_path to 'public'
as $function$
  select exists (select 1 from encomendas e where e.id = p_encomenda and e.codigo like 'ELO_DEMO-%')
$function$;
alter function private.e_demo_encomenda(uuid) owner to postgres;
revoke all on function private.e_demo_encomenda(uuid) from public, anon, authenticated;

create or replace function private.email_demo_descartar()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if new.titulo || ' ' || coalesce(new.corpo, '') like '%ELO_DEMO-%'
     or exists (select 1 from notificacoes n
                 where n.id = new.notificacao_id
                   and ((n.referencia_tabela = 'encomendas' and private.e_demo_encomenda(n.referencia_id))
                     or (n.referencia_tabela = 'pagamentos'
                         and exists (select 1 from pagamentos p where p.id = n.referencia_id and private.e_demo_encomenda(p.encomenda_id))))) then
    return null;
  end if;
  return new;
end
$function$;
alter function private.email_demo_descartar() owner to postgres;
revoke all on function private.email_demo_descartar() from public, anon, authenticated;

create or replace function private.evento_demo_descartar()
 returns trigger
 language plpgsql
 set search_path to 'public'
as $function$
begin
  if new.encomenda_codigo like 'ELO_DEMO-%' then return null; end if;
  return new;
end
$function$;
revoke all on function private.evento_demo_descartar() from public;

create or replace function private.comissao_demo_descartar()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if private.e_demo_encomenda(new.encomenda_id) then return null; end if;
  return new;
end
$function$;
alter function private.comissao_demo_descartar() owner to postgres;
revoke all on function private.comissao_demo_descartar() from public, anon, authenticated;

drop trigger if exists demo_descartar on public.emails_fila;
create trigger demo_descartar before insert on public.emails_fila for each row execute function private.email_demo_descartar();
drop trigger if exists demo_descartar on public.eventos_saida;
create trigger demo_descartar before insert on public.eventos_saida for each row execute function private.evento_demo_descartar();
drop trigger if exists demo_descartar on public.comissao_lancamentos;
create trigger demo_descartar before insert on public.comissao_lancamentos for each row execute function private.comissao_demo_descartar();
