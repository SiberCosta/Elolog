-- Elolog — linha de base: fim. O que fica fora do esquema exportado (public/private): os dois buckets do Storage e as suas políticas.
-- Só configuração; nenhum ficheiro nem dado de clientes. No fim, as permissões por omissão do papel postgres no esquema public,
-- iguais às da produção em 05/12/2026 (anon nada; authenticated sem TRUNCATE; funções sem PUBLIC).
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('documentos', 'documentos', false, 20971520, array['application/pdf','image/jpeg','image/png','image/webp','application/msword',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document','application/vnd.ms-excel',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet']),
  ('site-publico', 'site-publico', true, 1048576, array['image/png','image/jpeg','image/webp'])
on conflict (id) do nothing;

create policy site_publico_admin_alterar on storage.objects as permissive for update to authenticated
  using (((bucket_id = 'site-publico'::text) and private.e_admin_plataforma()))
  with check (((bucket_id = 'site-publico'::text) and private.e_admin_plataforma()));
create policy site_publico_admin_apagar on storage.objects as permissive for delete to authenticated
  using (((bucket_id = 'site-publico'::text) and private.e_admin_plataforma()));
create policy site_publico_admin_inserir on storage.objects as permissive for insert to authenticated
  with check (((bucket_id = 'site-publico'::text) and private.e_admin_plataforma()));
create policy storage_documentos_enviar on storage.objects as permissive for insert to authenticated
  with check (((bucket_id = 'documentos'::text) and ((storage.foldername(name))[1] = any (array[coalesce((private.minha_empresa())::text, ''::text), (auth.uid())::text]))));
create policy storage_documentos_espaco on storage.objects as restrictive for insert to authenticated
  with check (((bucket_id <> 'documentos'::text) or private.espaco_disponivel((storage.foldername(name))[1])));
create policy storage_documentos_ler on storage.objects as permissive for select to authenticated
  using (((bucket_id = 'documentos'::text) and (exists (select 1 from public.documentos d where (d.storage_path = objects.name)))));
create policy storage_documentos_verificados on storage.objects as restrictive for select to authenticated
  using (((bucket_id <> 'documentos'::text) or (owner = auth.uid()) or (exists (select 1 from public.documentos d where ((d.storage_path = objects.name) and d.verificado)))));

alter default privileges for role postgres in schema public grant select, insert, update, delete, references, trigger, maintain on tables to authenticated;
alter default privileges for role postgres in schema public grant all on tables to service_role;
alter default privileges for role postgres in schema public grant usage, select, update on sequences to authenticated, service_role;
alter default privileges for role postgres in schema public grant execute on functions to authenticated, service_role;
