-- Provas operacionais sem apagar pela API e com rasto (auditoria 17/12: AUD-070, P1; decisão E3, opção recomendada).
-- Antes: as políticas «_gerir» eram FOR ALL, por isso um funcionário com o papel certo podia APAGAR, pela API, a prova de
-- entrega (assinatura/PIN), o recibo de armazém, a declaração de carga, o manifesto e os trabalhos de terreno, sem rasto.
-- Agora:
--  1. Cada política FOR ALL passa a duas: INSERT e UPDATE, com as MESMAS condições. Sem política DELETE → a API não apaga.
--     Exceção usada pela app: retirar uma encomenda de um manifesto ainda em 'rascunho' (manifestos-servidor.js:50).
--  2. Gatilho private.auditar_prova (AFTER UPDATE OR DELETE) nas 6 tabelas: guarda em auditoria o antes/depois, com a
--     empresa (direta ou pela encomenda/manifesto). Funções do servidor (SECURITY DEFINER) continuam a poder apagar
--     (ex.: limpeza autorizada), mas fica o registo.
-- Leitura não muda (políticas *_ver e admin_plataforma_le ficam iguais).

-- 1. Políticas ---------------------------------------------------------------------------------------------------------
drop policy if exists "entregas_gerir" on public.entregas;
create policy "entregas_inserir" on public.entregas for insert to authenticated
  with check (private.papel_em(array['admin_empresa', 'operador', 'operador_terreno'])
              and exists (select 1 from public.encomendas en where en.id = entregas.encomenda_id and en.empresa_id = private.minha_empresa()));
create policy "entregas_alterar" on public.entregas for update to authenticated
  using (private.papel_em(array['admin_empresa', 'operador', 'operador_terreno'])
         and exists (select 1 from public.encomendas en where en.id = entregas.encomenda_id and en.empresa_id = private.minha_empresa()))
  with check (private.papel_em(array['admin_empresa', 'operador', 'operador_terreno'])
              and exists (select 1 from public.encomendas en where en.id = entregas.encomenda_id and en.empresa_id = private.minha_empresa()));

drop policy if exists "recibos_gerir" on public.recibos_armazem;
create policy "recibos_inserir" on public.recibos_armazem for insert to authenticated
  with check (private.papel_em(array['admin_empresa', 'operador', 'armazem'])
              and exists (select 1 from public.encomendas en where en.id = recibos_armazem.encomenda_id and en.empresa_id = private.minha_empresa()));
create policy "recibos_alterar" on public.recibos_armazem for update to authenticated
  using (private.papel_em(array['admin_empresa', 'operador', 'armazem'])
         and exists (select 1 from public.encomendas en where en.id = recibos_armazem.encomenda_id and en.empresa_id = private.minha_empresa()))
  with check (private.papel_em(array['admin_empresa', 'operador', 'armazem'])
              and exists (select 1 from public.encomendas en where en.id = recibos_armazem.encomenda_id and en.empresa_id = private.minha_empresa()));

drop policy if exists "decl_gerir" on public.declaracoes_carga;
create policy "decl_inserir" on public.declaracoes_carga for insert to authenticated
  with check (empresa_id = private.minha_empresa() and private.papel_em(array['admin_empresa', 'operador', 'armazem']));
create policy "decl_alterar" on public.declaracoes_carga for update to authenticated
  using (empresa_id = private.minha_empresa() and private.papel_em(array['admin_empresa', 'operador', 'armazem']))
  with check (empresa_id = private.minha_empresa());

drop policy if exists "manif_gerir" on public.manifestos;
create policy "manif_inserir" on public.manifestos for insert to authenticated
  with check (empresa_id = private.minha_empresa() and private.papel_em(array['admin_empresa', 'operador', 'armazem']));
create policy "manif_alterar" on public.manifestos for update to authenticated
  using (empresa_id = private.minha_empresa() and private.papel_em(array['admin_empresa', 'operador', 'armazem']))
  with check (empresa_id = private.minha_empresa());

drop policy if exists "manif_enc_gerir" on public.manifesto_encomendas;
create policy "manif_enc_inserir" on public.manifesto_encomendas for insert to authenticated
  with check (private.papel_em(array['admin_empresa', 'operador', 'armazem'])
              and exists (select 1 from public.manifestos m where m.id = manifesto_encomendas.manifesto_id and m.empresa_id = private.minha_empresa()));
create policy "manif_enc_alterar" on public.manifesto_encomendas for update to authenticated
  using (private.papel_em(array['admin_empresa', 'operador', 'armazem'])
         and exists (select 1 from public.manifestos m where m.id = manifesto_encomendas.manifesto_id and m.empresa_id = private.minha_empresa()))
  with check (private.papel_em(array['admin_empresa', 'operador', 'armazem'])
              and exists (select 1 from public.manifestos m where m.id = manifesto_encomendas.manifesto_id and m.empresa_id = private.minha_empresa()));
-- Só se retira uma encomenda de um manifesto em rascunho (depois de confirmado, o manifesto é prova).
create policy "manif_enc_retirar_rascunho" on public.manifesto_encomendas for delete to authenticated
  using (private.papel_em(array['admin_empresa', 'operador', 'armazem'])
         and exists (select 1 from public.manifestos m where m.id = manifesto_encomendas.manifesto_id
                     and m.empresa_id = private.minha_empresa() and m.estado = 'rascunho'));

drop policy if exists "terreno_gerir" on public.trabalhos_terreno;
create policy "terreno_inserir" on public.trabalhos_terreno for insert to authenticated
  with check (empresa_id = private.minha_empresa() and private.papel_em(array['admin_empresa', 'operador']));
create policy "terreno_alterar" on public.trabalhos_terreno for update to authenticated
  using (empresa_id = private.minha_empresa() and private.papel_em(array['admin_empresa', 'operador']))
  with check (empresa_id = private.minha_empresa());

-- 2. Rasto ---------------------------------------------------------------------------------------------------------------
create or replace function private.auditar_prova() returns trigger
  language plpgsql security definer set search_path to 'public' as $$
declare v_antes jsonb := to_jsonb(old) - array['pin_validacao_hash']; v_depois jsonb; v_emp uuid; v_id text;
begin
  if tg_op = 'UPDATE' then
    v_depois := to_jsonb(new) - array['pin_validacao_hash'];
    if (v_antes - 'updated_at') = (v_depois - 'updated_at') then return new; end if;
  end if;
  v_emp := nullif(v_antes->>'empresa_id', '')::uuid;
  if v_emp is null and v_antes ? 'encomenda_id' then
    select en.empresa_id into v_emp from encomendas en where en.id = (v_antes->>'encomenda_id')::uuid; end if;
  if v_emp is null and v_antes ? 'manifesto_id' then
    select m.empresa_id into v_emp from manifestos m where m.id = (v_antes->>'manifesto_id')::uuid; end if;
  v_id := coalesce(v_antes->>'id', v_antes->>'encomenda_id');
  if tg_table_name = 'manifesto_encomendas' then v_id := (v_antes->>'manifesto_id') || ':' || (v_antes->>'encomenda_id'); end if;
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, antes, depois)
  values (v_emp, auth.uid(), coalesce(auth.role(), 'sistema'), lower(tg_op), tg_table_name, v_id, v_antes, v_depois);
  return coalesce(new, old);
end $$;
alter function private.auditar_prova() owner to postgres;
revoke all on function private.auditar_prova() from public, anon, authenticated;

drop trigger if exists auditar_prova on public.entregas;
create trigger auditar_prova after update or delete on public.entregas for each row execute function private.auditar_prova();
drop trigger if exists auditar_prova on public.recibos_armazem;
create trigger auditar_prova after update or delete on public.recibos_armazem for each row execute function private.auditar_prova();
drop trigger if exists auditar_prova on public.declaracoes_carga;
create trigger auditar_prova after update or delete on public.declaracoes_carga for each row execute function private.auditar_prova();
drop trigger if exists auditar_prova on public.manifestos;
create trigger auditar_prova after update or delete on public.manifestos for each row execute function private.auditar_prova();
drop trigger if exists auditar_prova on public.manifesto_encomendas;
create trigger auditar_prova after update or delete on public.manifesto_encomendas for each row execute function private.auditar_prova();
drop trigger if exists auditar_prova on public.trabalhos_terreno;
create trigger auditar_prova after update or delete on public.trabalhos_terreno for each row execute function private.auditar_prova();
