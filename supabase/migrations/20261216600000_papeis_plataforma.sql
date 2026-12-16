-- Auditoria de 16/12/2026, AUD-026. Decisão do Siber (cartão 16/12 17:26): papéis da equipa ELOLog na administração.
--   admin    → altera tudo;
--   operador → altera clientes, pedidos de clientes, tickets, avisos da plataforma e viagens;
--   apoio    → altera só tickets e avisos da plataforma.
-- Planos, subscrições, faturas da plataforma, tarifas gerais/suplementos/veículos/viaturas, classificação e avaliações
-- de prestadores e o conteúdo do site (definições, publicações, ficheiros) passam a ser só do admin.
-- A LEITURA não muda: as políticas ALL antigas também davam leitura, por isso cada uma ganha uma política SELECT igual à antiga.
-- As funções de administração (RPC) que escrevem continuam a verificar só e_admin_plataforma(); passam a papéis num PR seguinte.

create or replace function private.e_admin_plataforma_papel(p_papeis text[])
 returns boolean
 language sql
 stable
 security definer
 set search_path to 'public'
as $function$
  select private.e_admin_plataforma()
     and exists (select 1 from administradores_plataforma a where a.user_id = auth.uid() and a.ativo and a.papel = any (p_papeis))
$function$;
alter function private.e_admin_plataforma_papel(text[]) owner to postgres;
revoke all on function private.e_admin_plataforma_papel(text[]) from public, anon;
grant execute on function private.e_admin_plataforma_papel(text[]) to authenticated;

alter policy aval_admin on public.avaliacoes_prestador using (private.e_admin_plataforma_papel(array['admin'])) with check (private.e_admin_plataforma_papel(array['admin']));
alter policy clientes_admin_upd on public.clientes using (private.e_admin_plataforma_papel(array['admin','operador'])) with check (private.e_admin_plataforma_papel(array['admin','operador']));

-- public.faturas_plataforma: só admin alteram; a leitura fica como estava
drop policy if exists faturas_admin on public.faturas_plataforma;
drop policy if exists faturas_admin_ler on public.faturas_plataforma;
create policy faturas_admin_ler on public.faturas_plataforma for select to authenticated using (private.e_admin_plataforma());
drop policy if exists faturas_admin_inserir on public.faturas_plataforma;
create policy faturas_admin_inserir on public.faturas_plataforma for insert to authenticated with check (private.e_admin_plataforma_papel(array['admin']));
drop policy if exists faturas_admin_alterar on public.faturas_plataforma;
create policy faturas_admin_alterar on public.faturas_plataforma for update to authenticated using (private.e_admin_plataforma_papel(array['admin'])) with check (private.e_admin_plataforma_papel(array['admin']));
drop policy if exists faturas_admin_apagar on public.faturas_plataforma;
create policy faturas_admin_apagar on public.faturas_plataforma for delete to authenticated using (private.e_admin_plataforma_papel(array['admin']));
alter policy notif_admin_upd on public.notificacoes using ((para_plataforma and private.e_admin_plataforma_papel(array['admin','operador','apoio']))) with check ((para_plataforma and private.e_admin_plataforma_papel(array['admin','operador','apoio'])));
alter policy site_publico_admin_alterar on storage.objects using (((bucket_id = 'site-publico'::text) and private.e_admin_plataforma_papel(array['admin']))) with check (((bucket_id = 'site-publico'::text) and private.e_admin_plataforma_papel(array['admin'])));
alter policy site_publico_admin_apagar on storage.objects using (((bucket_id = 'site-publico'::text) and private.e_admin_plataforma_papel(array['admin'])));
alter policy site_publico_admin_inserir on storage.objects with check (((bucket_id = 'site-publico'::text) and private.e_admin_plataforma_papel(array['admin'])));
alter policy pedidos_admin_upd on public.pedidos_cliente using (private.e_admin_plataforma_papel(array['admin','operador'])) with check (private.e_admin_plataforma_papel(array['admin','operador']));

-- public.planos: só admin alteram; a leitura fica como estava
drop policy if exists planos_admin on public.planos;
drop policy if exists planos_admin_ler on public.planos;
create policy planos_admin_ler on public.planos for select to authenticated using (private.e_admin_plataforma());
drop policy if exists planos_admin_inserir on public.planos;
create policy planos_admin_inserir on public.planos for insert to authenticated with check (private.e_admin_plataforma_papel(array['admin']));
drop policy if exists planos_admin_alterar on public.planos;
create policy planos_admin_alterar on public.planos for update to authenticated using (private.e_admin_plataforma_papel(array['admin'])) with check (private.e_admin_plataforma_papel(array['admin']));
drop policy if exists planos_admin_apagar on public.planos;
create policy planos_admin_apagar on public.planos for delete to authenticated using (private.e_admin_plataforma_papel(array['admin']));

-- public.prestador_classificacao: só admin alteram; a leitura fica como estava
drop policy if exists class_admin on public.prestador_classificacao;
drop policy if exists class_admin_ler on public.prestador_classificacao;
create policy class_admin_ler on public.prestador_classificacao for select to authenticated using (private.e_admin_plataforma());
drop policy if exists class_admin_inserir on public.prestador_classificacao;
create policy class_admin_inserir on public.prestador_classificacao for insert to authenticated with check (private.e_admin_plataforma_papel(array['admin']));
drop policy if exists class_admin_alterar on public.prestador_classificacao;
create policy class_admin_alterar on public.prestador_classificacao for update to authenticated using (private.e_admin_plataforma_papel(array['admin'])) with check (private.e_admin_plataforma_papel(array['admin']));
drop policy if exists class_admin_apagar on public.prestador_classificacao;
create policy class_admin_apagar on public.prestador_classificacao for delete to authenticated using (private.e_admin_plataforma_papel(array['admin']));

-- public.site_definicoes: só admin alteram; a leitura fica como estava
drop policy if exists site_def_admin on public.site_definicoes;
drop policy if exists site_def_admin_ler on public.site_definicoes;
create policy site_def_admin_ler on public.site_definicoes for select to authenticated using (private.e_admin_plataforma());
drop policy if exists site_def_admin_inserir on public.site_definicoes;
create policy site_def_admin_inserir on public.site_definicoes for insert to authenticated with check (private.e_admin_plataforma_papel(array['admin']));
drop policy if exists site_def_admin_alterar on public.site_definicoes;
create policy site_def_admin_alterar on public.site_definicoes for update to authenticated using (private.e_admin_plataforma_papel(array['admin'])) with check (private.e_admin_plataforma_papel(array['admin']));
drop policy if exists site_def_admin_apagar on public.site_definicoes;
create policy site_def_admin_apagar on public.site_definicoes for delete to authenticated using (private.e_admin_plataforma_papel(array['admin']));

-- public.site_publicacoes: só admin alteram; a leitura fica como estava
drop policy if exists site_pub_admin on public.site_publicacoes;
drop policy if exists site_pub_admin_ler on public.site_publicacoes;
create policy site_pub_admin_ler on public.site_publicacoes for select to authenticated using (private.e_admin_plataforma());
drop policy if exists site_pub_admin_inserir on public.site_publicacoes;
create policy site_pub_admin_inserir on public.site_publicacoes for insert to authenticated with check (private.e_admin_plataforma_papel(array['admin']));
drop policy if exists site_pub_admin_alterar on public.site_publicacoes;
create policy site_pub_admin_alterar on public.site_publicacoes for update to authenticated using (private.e_admin_plataforma_papel(array['admin'])) with check (private.e_admin_plataforma_papel(array['admin']));
drop policy if exists site_pub_admin_apagar on public.site_publicacoes;
create policy site_pub_admin_apagar on public.site_publicacoes for delete to authenticated using (private.e_admin_plataforma_papel(array['admin']));

-- public.subscricoes: só admin alteram; a leitura fica como estava
drop policy if exists subscricoes_admin on public.subscricoes;
drop policy if exists subscricoes_admin_ler on public.subscricoes;
create policy subscricoes_admin_ler on public.subscricoes for select to authenticated using (private.e_admin_plataforma());
drop policy if exists subscricoes_admin_inserir on public.subscricoes;
create policy subscricoes_admin_inserir on public.subscricoes for insert to authenticated with check (private.e_admin_plataforma_papel(array['admin']));
drop policy if exists subscricoes_admin_alterar on public.subscricoes;
create policy subscricoes_admin_alterar on public.subscricoes for update to authenticated using (private.e_admin_plataforma_papel(array['admin'])) with check (private.e_admin_plataforma_papel(array['admin']));
drop policy if exists subscricoes_admin_apagar on public.subscricoes;
create policy subscricoes_admin_apagar on public.subscricoes for delete to authenticated using (private.e_admin_plataforma_papel(array['admin']));

-- public.tarifa_suplementos: só admin alteram; a leitura fica como estava
drop policy if exists sup_admin on public.tarifa_suplementos;
drop policy if exists sup_admin_ler on public.tarifa_suplementos;
create policy sup_admin_ler on public.tarifa_suplementos for select to authenticated using (private.e_admin_plataforma());
drop policy if exists sup_admin_inserir on public.tarifa_suplementos;
create policy sup_admin_inserir on public.tarifa_suplementos for insert to authenticated with check (private.e_admin_plataforma_papel(array['admin']));
drop policy if exists sup_admin_alterar on public.tarifa_suplementos;
create policy sup_admin_alterar on public.tarifa_suplementos for update to authenticated using (private.e_admin_plataforma_papel(array['admin'])) with check (private.e_admin_plataforma_papel(array['admin']));
drop policy if exists sup_admin_apagar on public.tarifa_suplementos;
create policy sup_admin_apagar on public.tarifa_suplementos for delete to authenticated using (private.e_admin_plataforma_papel(array['admin']));

-- public.tarifas_gerais: só admin alteram; a leitura fica como estava
drop policy if exists tg_admin on public.tarifas_gerais;
drop policy if exists tg_admin_ler on public.tarifas_gerais;
create policy tg_admin_ler on public.tarifas_gerais for select to authenticated using (private.e_admin_plataforma());
drop policy if exists tg_admin_inserir on public.tarifas_gerais;
create policy tg_admin_inserir on public.tarifas_gerais for insert to authenticated with check (private.e_admin_plataforma_papel(array['admin']));
drop policy if exists tg_admin_alterar on public.tarifas_gerais;
create policy tg_admin_alterar on public.tarifas_gerais for update to authenticated using (private.e_admin_plataforma_papel(array['admin'])) with check (private.e_admin_plataforma_papel(array['admin']));
drop policy if exists tg_admin_apagar on public.tarifas_gerais;
create policy tg_admin_apagar on public.tarifas_gerais for delete to authenticated using (private.e_admin_plataforma_papel(array['admin']));

-- public.tarifas_veiculos: só admin alteram; a leitura fica como estava
drop policy if exists tv_admin on public.tarifas_veiculos;
drop policy if exists tv_admin_ler on public.tarifas_veiculos;
create policy tv_admin_ler on public.tarifas_veiculos for select to authenticated using (private.e_admin_plataforma());
drop policy if exists tv_admin_inserir on public.tarifas_veiculos;
create policy tv_admin_inserir on public.tarifas_veiculos for insert to authenticated with check (private.e_admin_plataforma_papel(array['admin']));
drop policy if exists tv_admin_alterar on public.tarifas_veiculos;
create policy tv_admin_alterar on public.tarifas_veiculos for update to authenticated using (private.e_admin_plataforma_papel(array['admin'])) with check (private.e_admin_plataforma_papel(array['admin']));
drop policy if exists tv_admin_apagar on public.tarifas_veiculos;
create policy tv_admin_apagar on public.tarifas_veiculos for delete to authenticated using (private.e_admin_plataforma_papel(array['admin']));

-- public.tarifas_viaturas: só admin alteram; a leitura fica como estava
drop policy if exists tvi_admin on public.tarifas_viaturas;
drop policy if exists tvi_admin_ler on public.tarifas_viaturas;
create policy tvi_admin_ler on public.tarifas_viaturas for select to authenticated using (private.e_admin_plataforma());
drop policy if exists tvi_admin_inserir on public.tarifas_viaturas;
create policy tvi_admin_inserir on public.tarifas_viaturas for insert to authenticated with check (private.e_admin_plataforma_papel(array['admin']));
drop policy if exists tvi_admin_alterar on public.tarifas_viaturas;
create policy tvi_admin_alterar on public.tarifas_viaturas for update to authenticated using (private.e_admin_plataforma_papel(array['admin'])) with check (private.e_admin_plataforma_papel(array['admin']));
drop policy if exists tvi_admin_apagar on public.tarifas_viaturas;
create policy tvi_admin_apagar on public.tarifas_viaturas for delete to authenticated using (private.e_admin_plataforma_papel(array['admin']));
alter policy tickets_admin_upd on public.tickets using (private.e_admin_plataforma_papel(array['admin','operador','apoio'])) with check (private.e_admin_plataforma_papel(array['admin','operador','apoio']));

-- public.viagens_elolog: admin e operador alteram; a leitura fica como estava
drop policy if exists viagens_elolog_gerir on public.viagens_elolog;
drop policy if exists viagens_elolog_gerir_ler on public.viagens_elolog;
create policy viagens_elolog_gerir_ler on public.viagens_elolog for select to authenticated using (private.e_admin_plataforma());
drop policy if exists viagens_elolog_gerir_inserir on public.viagens_elolog;
create policy viagens_elolog_gerir_inserir on public.viagens_elolog for insert to authenticated with check (private.e_admin_plataforma_papel(array['admin','operador']));
drop policy if exists viagens_elolog_gerir_alterar on public.viagens_elolog;
create policy viagens_elolog_gerir_alterar on public.viagens_elolog for update to authenticated using (private.e_admin_plataforma_papel(array['admin','operador'])) with check (private.e_admin_plataforma_papel(array['admin','operador']));
drop policy if exists viagens_elolog_gerir_apagar on public.viagens_elolog;
create policy viagens_elolog_gerir_apagar on public.viagens_elolog for delete to authenticated using (private.e_admin_plataforma_papel(array['admin','operador']));

-- public.viagens_maritimas: admin e operador alteram; a leitura fica como estava
drop policy if exists viagens_gerir on public.viagens_maritimas;
drop policy if exists viagens_gerir_ler on public.viagens_maritimas;
create policy viagens_gerir_ler on public.viagens_maritimas for select to authenticated using ((private.e_admin_plataforma() or ((empresa_id = private.minha_empresa()) and private.papel_em(array['admin_empresa'::text, 'operador'::text]))));
drop policy if exists viagens_gerir_inserir on public.viagens_maritimas;
create policy viagens_gerir_inserir on public.viagens_maritimas for insert to authenticated with check ((private.e_admin_plataforma_papel(array['admin','operador']) or ((empresa_id = private.minha_empresa()) and private.papel_em(array['admin_empresa'::text, 'operador'::text]))));
drop policy if exists viagens_gerir_alterar on public.viagens_maritimas;
create policy viagens_gerir_alterar on public.viagens_maritimas for update to authenticated using ((private.e_admin_plataforma_papel(array['admin','operador']) or ((empresa_id = private.minha_empresa()) and private.papel_em(array['admin_empresa'::text, 'operador'::text])))) with check ((private.e_admin_plataforma_papel(array['admin','operador']) or ((empresa_id = private.minha_empresa()) and private.papel_em(array['admin_empresa'::text, 'operador'::text]))));
drop policy if exists viagens_gerir_apagar on public.viagens_maritimas;
create policy viagens_gerir_apagar on public.viagens_maritimas for delete to authenticated using ((private.e_admin_plataforma_papel(array['admin','operador']) or ((empresa_id = private.minha_empresa()) and private.papel_em(array['admin_empresa'::text, 'operador'::text]))));
