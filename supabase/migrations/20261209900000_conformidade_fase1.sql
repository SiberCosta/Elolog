-- Conformidade, fase 1 (proposta aprovada pelo Conselho com correções C1–C5 e C7, Siber 09/12/2026: «ok»).
-- Só avisos e estado: nenhum prestador é limitado ou suspenso (a ação automática fica para decisão do Siber).
--  1. categorias_conformidade: vocabulário fechado das categorias de documento de empresa (C2). Escrita só do admin da ELOLog.
--  2. regras_conformidade: + categoria_documento (FK ao vocabulário), aviso_1_dias, aviso_2_dias, tolerancia_dias, acao (só 'alertar', C5),
--     escalar_dias, prioridade, instrucoes. Validações: aviso_1 > aviso_2 >= 0, tolerância e escalar >= 0.
--  3. Escrita das regras só pelo papel 'admin' da plataforma (C3); a leitura mantém-se (admin_plataforma_le, conformidade_ver).
--  4. private.conformidade_linhas: estado por empresa e regra (ok, a_vencer, em_tolerancia, vencido, em_falta, opcional, sem_data).
--     Só contam documentos da empresa (sem encomenda nem cliente), verificados, da versão mais recente (sem substituto) e da categoria da regra.
--     Datas em Europe/Lisbon.
--  5. conformidade_avisos: um aviso por (empresa, regra, limiar, ciclo) garantido por índice único (C1); o ciclo é a data de validade do documento,
--     por isso um documento renovado abre um ciclo novo. «Em falta» aparece no estado mas não gera notificação (ainda não há envio de documentos
--     de empresa no servidor; avisaria todos os prestadores).
--  6. private.conformidade_avisar (tarefa diária elolog-conformidade, só o pg_cron/postgres, C4): cria o aviso e as notificações (empresa e plataforma).
--  7. public.conformidade_prestadores() (administradores da plataforma) e public.minha_conformidade() (empresa, filtrada por minha_empresa(), C4).

create table if not exists public.categorias_conformidade (
  codigo text primary key check (codigo ~ '^[a-z][a-z_]*$'),
  nome text not null check (length(trim(nome)) > 1),
  ativa boolean not null default true
);
alter table public.categorias_conformidade enable row level security;
insert into public.categorias_conformidade (codigo, nome) values
  ('licenca_atividade', 'Licença de atividade'), ('seguro_responsabilidade', 'Seguro de responsabilidade'),
  ('certidao_comercial', 'Certidão comercial'), ('outro_conformidade', 'Outro documento de conformidade')
on conflict (codigo) do nothing;

create or replace function private.e_admin_plataforma_admin() returns boolean
  language sql stable security definer set search_path to 'public' as
$$ select private.e_admin_plataforma() and exists (select 1 from administradores_plataforma a where a.user_id = auth.uid() and a.ativo and a.papel = 'admin') $$;
alter function private.e_admin_plataforma_admin() owner to postgres;
revoke all on function private.e_admin_plataforma_admin() from public;
grant execute on function private.e_admin_plataforma_admin() to authenticated;

create policy categorias_conformidade_ver on public.categorias_conformidade for select to authenticated using (true);
create policy categorias_conformidade_escrita on public.categorias_conformidade for all to authenticated
  using (private.e_admin_plataforma_admin()) with check (private.e_admin_plataforma_admin());
revoke all on public.categorias_conformidade from anon;

alter table public.regras_conformidade
  add column if not exists categoria_documento text references public.categorias_conformidade (codigo),
  add column if not exists aviso_1_dias integer,
  add column if not exists aviso_2_dias integer,
  add column if not exists tolerancia_dias integer not null default 0,
  add column if not exists acao text not null default 'alertar',
  add column if not exists escalar_dias integer not null default 0,
  add column if not exists prioridade text not null default 'normal',
  add column if not exists instrucoes text;
alter table public.regras_conformidade
  add constraint regras_conformidade_acao check (acao = 'alertar'),
  add constraint regras_conformidade_prioridade check (prioridade in ('baixa', 'normal', 'alta', 'critica')),
  add constraint regras_conformidade_avisos check (aviso_1_dias is null or aviso_2_dias is null or (aviso_1_dias > aviso_2_dias and aviso_2_dias >= 0)),
  add constraint regras_conformidade_avisos_pos check (coalesce(aviso_1_dias, 0) >= 0 and coalesce(aviso_2_dias, 0) >= 0 and tolerancia_dias >= 0 and escalar_dias >= 0);

drop policy if exists conformidade_admin on public.regras_conformidade;
create policy conformidade_escrita_admin on public.regras_conformidade for all to authenticated
  using (private.e_admin_plataforma_admin()) with check (private.e_admin_plataforma_admin());

create table if not exists public.conformidade_avisos (
  id bigint generated always as identity primary key,
  empresa_id uuid not null references public.empresas (id) on delete cascade,
  regra_id uuid not null references public.regras_conformidade (id) on delete cascade,
  limiar text not null check (limiar in ('aviso_1', 'aviso_2', 'vencido')),
  ciclo date not null,
  documento_id uuid references public.documentos (id) on delete set null,
  criado_em timestamptz not null default now(),
  unique (empresa_id, regra_id, limiar, ciclo)
);
alter table public.conformidade_avisos enable row level security;
create policy conformidade_avisos_admin on public.conformidade_avisos for select to authenticated using (private.e_admin_plataforma());
revoke all on public.conformidade_avisos from anon, authenticated;
grant select on public.conformidade_avisos to authenticated;

create or replace function private.conformidade_linhas(p_empresa uuid default null)
returns table (empresa_id uuid, regra_id uuid, regra text, categoria text, obrigatorio boolean, documento_id uuid, valido_ate date, dias integer,
               estado text, aviso_1_dias integer, aviso_2_dias integer, tolerancia_dias integer, exige_validade boolean)
  language sql stable security definer set search_path to 'public' as
$$
  with x as (
    select e.id as eid, r.id as rid, r.nome, r.categoria_documento as cat, r.obrigatorio as obr, r.exige_validade as exv,
           r.aviso_1_dias as a1, r.aviso_2_dias as a2, r.tolerancia_dias as tol, doc.id as did, doc.valido_ate as vat,
           (doc.valido_ate - (now() at time zone 'Europe/Lisbon')::date) as d
      from regras_conformidade r
      join empresas e on e.estado = 'aprovada' and (r.empresa_id is null or r.empresa_id = e.id) and (p_empresa is null or e.id = p_empresa)
      left join lateral (
        select d.id, d.valido_ate from documentos d
         where d.empresa_id = e.id and d.encomenda_id is null and d.cliente_id is null and d.verificado
           and d.categoria = r.categoria_documento
           and not exists (select 1 from documentos s where s.substitui_id = d.id)
         order by d.created_at desc limit 1) doc on true
     where r.ativa and r.categoria_documento is not null)
  select eid, rid, nome, cat, obr, did, vat, d,
         case when did is null then case when obr then 'em_falta' else 'opcional' end
              when not exv then 'ok'
              when vat is null then 'sem_data'
              when d < 0 then case when -d <= tol then 'em_tolerancia' else 'vencido' end
              when a1 is not null and d <= a1 then 'a_vencer'
              else 'ok' end,
         a1, a2, tol, exv
    from x
$$;
alter function private.conformidade_linhas(uuid) owner to postgres;
revoke all on function private.conformidade_linhas(uuid) from public, anon, authenticated;

create or replace function private.conformidade_avisar() returns integer
  language plpgsql security definer set search_path to 'public' as
$$
declare l record; lim text; novos integer := 0; n integer; tit text; corpo text;
begin
  for l in select * from private.conformidade_linhas() where documento_id is not null and exige_validade and estado in ('a_vencer', 'em_tolerancia', 'vencido') loop
    lim := case when l.dias < 0 then 'vencido' when l.aviso_2_dias is not null and l.dias <= l.aviso_2_dias then 'aviso_2' else 'aviso_1' end;
    insert into conformidade_avisos (empresa_id, regra_id, limiar, ciclo, documento_id) values (l.empresa_id, l.regra_id, lim, l.valido_ate, l.documento_id)
      on conflict (empresa_id, regra_id, limiar, ciclo) do nothing;
    get diagnostics n = row_count;
    if n = 1 then
      novos := novos + 1;
      tit := case when lim = 'vencido' then 'Documento vencido: ' else 'Documento a vencer: ' end || l.regra;
      corpo := case when lim = 'vencido' then 'O documento «' || l.regra || '» terminou a ' || to_char(l.valido_ate, 'DD/MM/YYYY') || '. Envie o documento renovado.'
                    else 'O documento «' || l.regra || '» termina a ' || to_char(l.valido_ate, 'DD/MM/YYYY') || ' (faltam ' || l.dias || ' dias). Envie o documento renovado.' end;
      insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id) values (l.empresa_id, 'conformidade_aviso', tit, corpo, 'documentos', l.documento_id);
      insert into notificacoes (para_plataforma, tipo, titulo, corpo, referencia_tabela, referencia_id)
        values (true, 'conformidade_aviso', tit || ' (' || (select coalesce(nome_comercial, nome) from empresas where id = l.empresa_id) || ')', corpo, 'documentos', l.documento_id);
    end if;
  end loop;
  return novos;
end $$;
alter function private.conformidade_avisar() owner to postgres;
revoke all on function private.conformidade_avisar() from public, anon, authenticated;

create or replace function public.conformidade_prestadores() returns jsonb
  language plpgsql stable security definer set search_path to 'public' as
$$
begin
  if not private.e_admin_plataforma() then raise exception 'Só a administração da ELOLog vê a conformidade dos prestadores.' using errcode = '42501'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('empresa_id', c.empresa_id, 'empresa', coalesce(e.nome_comercial, e.nome), 'regra_id', c.regra_id, 'regra', c.regra,
            'categoria', c.categoria, 'obrigatorio', c.obrigatorio, 'documento_id', c.documento_id, 'valido_ate', c.valido_ate, 'dias', c.dias, 'estado', c.estado)
            order by coalesce(e.nome_comercial, e.nome), c.regra)
          from private.conformidade_linhas() c join empresas e on e.id = c.empresa_id), '[]'::jsonb);
end $$;
alter function public.conformidade_prestadores() owner to postgres;
revoke all on function public.conformidade_prestadores() from public, anon;
grant execute on function public.conformidade_prestadores() to authenticated;

create or replace function public.minha_conformidade() returns jsonb
  language plpgsql stable security definer set search_path to 'public' as
$$
declare emp uuid := private.minha_empresa();
begin
  if emp is null then raise exception 'Sem sessão de empresa.' using errcode = '42501'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('regra_id', c.regra_id, 'regra', c.regra, 'categoria', c.categoria, 'obrigatorio', c.obrigatorio,
            'documento_id', c.documento_id, 'valido_ate', c.valido_ate, 'dias', c.dias, 'estado', c.estado) order by c.regra)
          from private.conformidade_linhas(emp) c), '[]'::jsonb);
end $$;
alter function public.minha_conformidade() owner to postgres;
revoke all on function public.minha_conformidade() from public, anon;
grant execute on function public.minha_conformidade() to authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('elolog-conformidade', '10 7 * * *', $c$select private.conformidade_avisar()$c$);
  end if;
end $$;
