-- Auditoria de 16/12/2026, AUD-010. Decisão do Siber (16/12 20:11): uma encomenda pode ter preço 0 €, mas só pela plataforma.
-- Hoje a tabela aceita preco_total >= 0 para todos. Passa a recusar 0 € quando quem escreve é um utilizador que não é da
-- equipa da plataforma (papel admin ou operador). O motivo fica registado pelo caminho que já o exige (alterar_preco_encomenda).
-- Sem sessão (serviços, tarefas agendadas, SQL do administrador da base) não muda nada. Encomendas já a 0 € não são afetadas
-- enquanto o preço não mudar (na produção, a 16/12, não há nenhuma).
create or replace function private.encomenda_preco_zero()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  if new.preco_total = 0 and (tg_op = 'INSERT' or old.preco_total is distinct from 0)
     and auth.uid() is not null and not private.e_admin_plataforma_papel(array['admin', 'operador']) then
    raise exception 'O preço tem de ser maior que 0 €. Só a ELOLog pode registar uma encomenda sem custo.' using errcode = '23514';
  end if;
  return new;
end
$function$;
alter function private.encomenda_preco_zero() owner to postgres;
revoke all on function private.encomenda_preco_zero() from public, anon, authenticated;
drop trigger if exists encomenda_preco_zero on public.encomendas;
create trigger encomenda_preco_zero before insert or update of preco_total on public.encomendas for each row execute function private.encomenda_preco_zero();
