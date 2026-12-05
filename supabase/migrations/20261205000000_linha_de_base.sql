-- Elolog — linha de base: início. Durante a criação dos objetos, o papel postgres não dá permissões automáticas a ninguém no
-- esquema public: cada objeto fica só com as permissões que o esquema exportado lhe dá (como na produção).
-- No fim (linha-de-base-depois.sql) repõem-se as permissões por omissão que a produção tem hoje.
alter default privileges for role postgres in schema public revoke all on tables from anon, authenticated, service_role;
alter default privileges for role postgres in schema public revoke all on sequences from anon, authenticated, service_role;
alter default privileges for role postgres in schema public revoke all on functions from anon, authenticated, service_role, public;



SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;


CREATE EXTENSION IF NOT EXISTS "pg_cron" WITH SCHEMA "pg_catalog";






CREATE EXTENSION IF NOT EXISTS "pg_net" WITH SCHEMA "extensions";






CREATE SCHEMA IF NOT EXISTS "private";


ALTER SCHEMA "private" OWNER TO "postgres";


COMMENT ON SCHEMA "public" IS 'standard public schema';



CREATE EXTENSION IF NOT EXISTS "pg_stat_statements" WITH SCHEMA "extensions";






CREATE EXTENSION IF NOT EXISTS "pgcrypto" WITH SCHEMA "extensions";






CREATE EXTENSION IF NOT EXISTS "supabase_vault" WITH SCHEMA "vault";






CREATE EXTENSION IF NOT EXISTS "unaccent" WITH SCHEMA "extensions";






CREATE EXTENSION IF NOT EXISTS "uuid-ossp" WITH SCHEMA "extensions";






CREATE TYPE "public"."aplicacao_tarifa" AS ENUM (
    'carga',
    'recolha',
    'adicional'
);


ALTER TYPE "public"."aplicacao_tarifa" OWNER TO "postgres";


CREATE TYPE "public"."estado_empresa" AS ENUM (
    'pendente',
    'aprovada',
    'suspensa',
    'rejeitada'
);


ALTER TYPE "public"."estado_empresa" OWNER TO "postgres";


CREATE TYPE "public"."estado_encomenda" AS ENUM (
    'aprovacao',
    'agendamento',
    'recolha',
    'armazenamento',
    'expedicao',
    'em_transito',
    'destino',
    'disponivel',
    'entregue',
    'cancelada'
);


ALTER TYPE "public"."estado_encomenda" OWNER TO "postgres";


CREATE TYPE "public"."estado_manifesto" AS ENUM (
    'rascunho',
    'confirmado',
    'em_transito',
    'concluido',
    'cancelado'
);


ALTER TYPE "public"."estado_manifesto" OWNER TO "postgres";


CREATE TYPE "public"."estado_pagamento" AS ENUM (
    'pendente',
    'parcial',
    'pago',
    'reembolsado',
    'anulado'
);


ALTER TYPE "public"."estado_pagamento" OWNER TO "postgres";


CREATE TYPE "public"."estado_proposta" AS ENUM (
    'enviada',
    'aceite',
    'recusada',
    'cancelada'
);


ALTER TYPE "public"."estado_proposta" OWNER TO "postgres";


CREATE TYPE "public"."estado_simulacao" AS ENUM (
    'rascunho',
    'enviada',
    'respondida',
    'convertida',
    'cancelada'
);


ALTER TYPE "public"."estado_simulacao" OWNER TO "postgres";


CREATE TYPE "public"."estado_subscricao" AS ENUM (
    'pendente',
    'ativa',
    'suspensa',
    'cancelada'
);


ALTER TYPE "public"."estado_subscricao" OWNER TO "postgres";


CREATE TYPE "public"."estado_ticket" AS ENUM (
    'aberto',
    'em_tratamento',
    'escalado',
    'resolvido'
);


ALTER TYPE "public"."estado_ticket" OWNER TO "postgres";


CREATE TYPE "public"."estado_trabalho" AS ENUM (
    'planeada',
    'em_curso',
    'concluida',
    'cliente_ausente',
    'cancelada'
);


ALTER TYPE "public"."estado_trabalho" OWNER TO "postgres";


CREATE TYPE "public"."metodo_cobranca" AS ENUM (
    'unidade',
    'volume',
    'peso',
    'wm',
    'contentor',
    'fixo'
);


ALTER TYPE "public"."metodo_cobranca" OWNER TO "postgres";


CREATE TYPE "public"."origem_ticket" AS ENUM (
    'cliente',
    'prestador',
    'terreno',
    'reclamacao'
);


ALTER TYPE "public"."origem_ticket" OWNER TO "postgres";


CREATE TYPE "public"."papel_funcionario" AS ENUM (
    'admin_empresa',
    'operador',
    'operador_terreno',
    'armazem',
    'financeiro'
);


ALTER TYPE "public"."papel_funcionario" OWNER TO "postgres";


CREATE TYPE "public"."tipo_pagamento" AS ENUM (
    'total',
    'prestacao',
    'reembolso'
);


ALTER TYPE "public"."tipo_pagamento" OWNER TO "postgres";


CREATE TYPE "public"."tipo_trabalho" AS ENUM (
    'recolha',
    'entrega',
    'processamento_destino'
);


ALTER TYPE "public"."tipo_trabalho" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."aal2"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$ select private.sessao_reforcada() $$;


ALTER FUNCTION "private"."aal2"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."agendar_tarefas"("p_url" "text") RETURNS "text"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $_$
begin
  if p_url !~ '^https://[a-z0-9-]+\.supabase\.co$' then raise exception 'Endereço do projeto inválido: %', p_url; end if;
  if exists (select 1 from vault.secrets where name = 'url_projeto') then
    update vault.secrets set secret = p_url where name = 'url_projeto';
  else perform vault.create_secret(p_url, 'url_projeto', 'Endereço do projeto (tarefas agendadas)'); end if;
  if not exists (select 1 from vault.secrets where name = 'cron_secret') then
    perform vault.create_secret(encode(extensions.gen_random_bytes(32), 'hex'), 'cron_secret', 'Segredo das funções agendadas');
  end if;
  perform cron.schedule('elolog-emails', '*/5 * * * *', $c$select private.chamar_funcao('enviar-emails')$c$);
  perform cron.schedule('elolog-pagamentos', '*/10 * * * *', $c$select private.chamar_funcao('pagamentos', '{"acao":"verificar"}'::jsonb)$c$);
  perform cron.schedule('elolog-limpar-net', '17 3 * * *', concat('dele', 'te from net._http_response where created < now() - interval ''2 days'''));
  return 'Tarefas agendadas: emails (5 min), pagamentos (10 min), limpeza diária.';
end $_$;


ALTER FUNCTION "private"."agendar_tarefas"("p_url" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."alerta_pagamento_pendente"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if new.tipo <> 'reembolso' and new.estado in ('pendente', 'parcial') and (tg_op = 'INSERT' or old.estado is distinct from new.estado)
     and not exists (select 1 from notificacoes n where n.referencia_id = new.id and n.tipo = 'alerta_financeiro' and n.created_at > now() - interval '24 hours') then
    insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
      select new.empresa_id, 'alerta_financeiro', 'Pagamento ' || new.estado || ' — ' || coalesce(e.codigo, ''), new.valor || ' ' || new.moeda, 'pagamentos', new.id
        from encomendas e where e.id = new.encomenda_id;
  end if;
  return new;
end $$;


ALTER FUNCTION "private"."alerta_pagamento_pendente"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."alertas_terreno"() RETURNS integer
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare r record; n int := 0;
begin
  for r in select s.*, e.codigo, e.cliente_id, t.tipo from trabalhos_seguimento s join trabalhos_terreno t on t.id = s.trabalho_id left join encomendas e on e.id = s.encomenda_id
           where s.terminado_em is null loop
    if r.alerta_atraso_em is null and r.previsto_ate is not null and r.eta > r.previsto_ate + interval '15 minutes' then
      insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id) values (r.empresa_id, 'atraso_previsto',
        'Atraso previsto: ' || coalesce(r.codigo, 'serviço'), 'Chegada prevista às ' || to_char(r.eta at time zone 'Europe/Lisbon', 'HH24:MI') || ' (combinado até às ' || to_char(r.previsto_ate at time zone 'Europe/Lisbon', 'HH24:MI') || ').', 'encomendas', r.encomenda_id);
      if r.cliente_id is not null and r.tipo = 'entrega' then
        insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id) values (r.cliente_id, 'atraso_previsto', 'A sua entrega ' || r.codigo || ' vai chegar mais tarde',
          'Nova hora prevista: ' || to_char(r.eta at time zone 'Europe/Lisbon', 'HH24:MI') || '. Pedimos desculpa pelo atraso.', 'encomendas', r.encomenda_id); end if;
      perform private.emitir_evento(r.empresa_id, 'atraso.previsto', r.codigo, jsonb_build_object('eta', r.eta, 'previsto_ate', r.previsto_ate));
      update trabalhos_seguimento set alerta_atraso_em = now() where trabalho_id = r.trabalho_id; n := n + 1;
    end if;
    if r.alerta_sinal_em is null and r.atualizado_em < now() - interval '20 minutes' then
      insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id) values (r.empresa_id, 'sem_sinal',
        'Sem sinal do motorista: ' || coalesce(r.codigo, 'serviço'), 'A última posição tem mais de 20 minutos. Confirme com o motorista.', 'encomendas', r.encomenda_id);
      update trabalhos_seguimento set alerta_sinal_em = now() where trabalho_id = r.trabalho_id; n := n + 1;
    end if;
  end loop;
  return n;
end $$;


ALTER FUNCTION "private"."alertas_terreno"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."area_ativa"("a" "text") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select not exists (select 1 from funcionarios f where f.id = (select auth.uid()) and f.ativo
                       and f.papel <> 'admin_empresa' and a = any (f.areas_negadas))
$$;


ALTER FUNCTION "private"."area_ativa"("a" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."areas_validas"("p" "text"[]) RETURNS boolean
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO ''
    AS $$
  select coalesce(p <@ array['prop','op','rec','arm','tr','cli','eq','fin','doc']::text[], false)
$$;


ALTER FUNCTION "private"."areas_validas"("p" "text"[]) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."auditar_alteracao"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_antes jsonb; v_depois jsonb; v_id text; v_emp text; v_campos text[];
  v_secretos constant text[] := array['segredo_hash','mb_key','mbway_key','chave_antiphishing','pin_validacao_hash','segredo_id'];
begin
  if tg_nargs > 0 then v_campos := string_to_array(tg_argv[0], ','); end if;
  if tg_op <> 'INSERT' then v_antes := to_jsonb(old) - v_secretos; end if;
  if tg_op <> 'DELETE' then v_depois := to_jsonb(new) - v_secretos; end if;
  if tg_op = 'UPDATE' and v_antes = v_depois then return new; end if;
  v_id := coalesce(v_depois->>'id', v_antes->>'id', v_depois->>'user_id', v_antes->>'user_id', v_depois->>'empresa_id', v_antes->>'empresa_id');
  v_emp := case when tg_table_name = 'empresas' then v_id else coalesce(v_depois->>'empresa_id', v_antes->>'empresa_id') end;
  if v_campos is not null then
    select jsonb_object_agg(k, v) into v_antes from jsonb_each(v_antes) e(k, v) where k = any(v_campos);
    select jsonb_object_agg(k, v) into v_depois from jsonb_each(v_depois) e(k, v) where k = any(v_campos);
  end if;
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, antes, depois)
  values (nullif(v_emp, '')::uuid, auth.uid(), coalesce(auth.role(), 'sistema'), lower(tg_op), tg_table_name, v_id, v_antes, v_depois);
  return coalesce(new, old);
end $$;


ALTER FUNCTION "private"."auditar_alteracao"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."auditoria_imutavel"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public'
    AS $$
begin raise exception 'AUDITORIA_IMUTAVEL: o registo de auditoria não pode ser alterado nem apagado.'; end $$;


ALTER FUNCTION "private"."auditoria_imutavel"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."automacao_plataforma"() RETURNS integer
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare n int := 0; k int;
begin
  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
  select e.empresa_id, 'auto_aprovacao', 'Encomenda à espera de aprovação: ' || e.codigo,
         'A encomenda ' || e.codigo || ' (' || e.origem || ' → ' || e.destino || ') está em «Aprovação» há mais de 24 horas.', 'encomendas', e.id
  from encomendas e where e.estado = 'aprovacao' and e.created_at < now() - interval '24 hours' and not coalesce(e.suspensa, false)
    and not exists (select 1 from notificacoes x where x.tipo = 'auto_aprovacao' and x.referencia_id = e.id);
  get diagnostics k = row_count; n := n + k;

  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
  select s.empresa_destinatario_id, 'auto_pedido', 'Pedido sem resposta: ' || s.codigo,
         'O pedido ' || s.codigo || ' (' || s.origem || ' → ' || s.destino || ') espera pela sua proposta há mais de 24 horas.', 'simulacoes', s.id
  from simulacoes s where s.estado = 'enviada' and s.empresa_destinatario_id is not null and coalesce(s.enviada_em, s.created_at) < now() - interval '24 hours'
    and not exists (select 1 from propostas p where p.simulacao_id = s.id and p.empresa_id = s.empresa_destinatario_id)
    and not exists (select 1 from notificacoes x where x.tipo = 'auto_pedido' and x.referencia_id = s.id);
  get diagnostics k = row_count; n := n + k;

  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
  select p.empresa_id, 'auto_pagamento', 'Pagamento pendente: ' || coalesce(p.codigo, ''),
         'O pagamento ' || coalesce(p.codigo, '') || ' de ' || to_char(p.valor, 'FM999G999G990D00') || ' ' || p.moeda || ' está pendente há mais de 3 dias.', 'pagamentos', p.id
  from pagamentos p where p.estado = 'pendente' and p.empresa_id is not null and p.created_at < now() - interval '3 days'
    and not exists (select 1 from notificacoes x where x.tipo = 'auto_pagamento' and x.referencia_id = p.id);
  get diagnostics k = row_count; n := n + k;

  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
  select e.empresa_id, 'auto_atraso', 'Chegada prevista ultrapassada: ' || e.codigo,
         'A carga ' || e.codigo || coalesce(' (navio ' || e.navio || ')', '') || ' devia ter chegado a ' || to_char(e.chegada_prevista, 'DD/MM/YYYY') || '. Atualize o estado ou a nova data.', 'encomendas', e.id
  from encomendas e where e.estado = 'em_transito' and e.chegada_prevista < current_date
    and not exists (select 1 from notificacoes x where x.tipo = 'auto_atraso' and x.referencia_id = e.id);
  get diagnostics k = row_count; n := n + k;
  return n;
end $$;


ALTER FUNCTION "private"."automacao_plataforma"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."bloquear_estado_direto"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public'
    AS $$ begin
  if new.estado is distinct from old.estado
     and coalesce(current_setting('elolog.transicao', true), '') <> 'on' then
    raise exception 'O estado da encomenda só pode mudar através de transitar_encomenda().'; end if;
  return new; end $$;


ALTER FUNCTION "private"."bloquear_estado_direto"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."chamar_funcao"("p_nome" "text", "p_corpo" "jsonb" DEFAULT '{}'::"jsonb") RETURNS bigint
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare v_url text; v_seg text;
begin
  select decrypted_secret into v_url from vault.decrypted_secrets where name = 'url_projeto';
  select decrypted_secret into v_seg from vault.decrypted_secrets where name = 'cron_secret';
  if v_url is null or v_seg is null then return null; end if;
  return net.http_post(url := v_url || '/functions/v1/' || p_nome,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-cron-secret', v_seg),
    body := p_corpo, timeout_milliseconds := 55000);
end $$;


ALTER FUNCTION "private"."chamar_funcao"("p_nome" "text", "p_corpo" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."chat_membro"("p_user" "uuid", "p_grupo" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select exists (select 1 from chat_grupo_membros m join chat_grupos g on g.id = m.grupo_id
    where m.grupo_id = p_grupo and m.user_id = p_user and g.org = (select org from private.chat_perfil(p_user)))
$$;


ALTER FUNCTION "private"."chat_membro"("p_user" "uuid", "p_grupo" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."chat_perfil"("p_user" "uuid", OUT "org" "text", OUT "papel" "text", OUT "nome" "text") RETURNS "record"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select * from (select 'elolog'::text, a.papel, a.nome from administradores_plataforma a where a.user_id = p_user and a.ativo
    union all select f.empresa_id::text, f.papel::text, f.nome from funcionarios f where f.id = p_user and f.ativo) t limit 1
$$;


ALTER FUNCTION "private"."chat_perfil"("p_user" "uuid", OUT "org" "text", OUT "papel" "text", OUT "nome" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."chat_pode"("a" "uuid", "b" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select a <> b and coalesce((select x.org = y.org from private.chat_perfil(a) x, private.chat_perfil(b) y
    where x.org is not null and y.org is not null), false)
$$;


ALTER FUNCTION "private"."chat_pode"("a" "uuid", "b" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."cliente_visivel"("p_cliente" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$ select exists (select 1 from simulacoes s
                  where s.cliente_id = p_cliente and s.estado <> 'rascunho'
                    and s.empresa_destinatario_id = private.minha_empresa())
      or exists (select 1 from encomendas en
                  where en.cliente_id = p_cliente and en.empresa_id = private.minha_empresa()) $$;


ALTER FUNCTION "private"."cliente_visivel"("p_cliente" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."codigo_elo"("p_prefixo" "text") RETURNS "text"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v int;
begin
  insert into contadores (prefixo, ano, valor) values (p_prefixo, 0, 1)
  on conflict (prefixo, ano) do update set valor = contadores.valor + 1 returning valor into v;
  return p_prefixo || '-' || lpad(v::text, 6, '0');
end $$;


ALTER FUNCTION "private"."codigo_elo"("p_prefixo" "text") OWNER TO "postgres";

SET default_tablespace = '';

SET default_table_access_method = "heap";


CREATE TABLE IF NOT EXISTS "public"."regras_comissao" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "empresa_id" "uuid",
    "escopo" "text" NOT NULL,
    "evento" "text" NOT NULL,
    "tipo_valor" "text" DEFAULT 'percentagem'::"text" NOT NULL,
    "valor" numeric(12,4) NOT NULL,
    "regras" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "ativa" boolean DEFAULT true NOT NULL,
    "criado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "nome" "text",
    "metodo" "public"."metodo_cobranca",
    "rota_origem" "text",
    "rota_destino" "text",
    "promocional" boolean DEFAULT false NOT NULL,
    "inicio" "date",
    "fim" "date",
    "prioridade" integer DEFAULT 0 NOT NULL,
    "apresentacao" "text" DEFAULT 'incluida'::"text" NOT NULL,
    "motivo_alteracao" "text",
    CONSTRAINT "regras_comissao_apresentacao" CHECK ((("apresentacao" = ANY (ARRAY['incluida'::"text", 'separada'::"text"])) AND (("fim" IS NULL) OR ("inicio" IS NULL) OR ("fim" >= "inicio")))),
    CONSTRAINT "regras_comissao_tipo_valor_check" CHECK (("tipo_valor" = ANY (ARRAY['percentagem'::"text", 'fixo'::"text"]))),
    CONSTRAINT "regras_comissao_valor_check" CHECK (("valor" >= (0)::numeric))
);


ALTER TABLE "public"."regras_comissao" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."comissao_escolhida"("p_empresa" "uuid", "p_metodo" "public"."metodo_cobranca", "p_origem" "text", "p_destino" "text") RETURNS "public"."regras_comissao"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
  select c.* from regras_comissao c
   where c.ativa and (c.inicio is null or c.inicio <= current_date) and (c.fim is null or c.fim >= current_date)
     and (c.empresa_id is null or c.empresa_id = p_empresa) and (c.metodo is null or p_metodo is null or c.metodo = p_metodo)
     and private.rota_bate(c.rota_origem, p_origem) and private.rota_bate(c.rota_destino, p_destino)
   order by ((c.empresa_id is not null)::int + (c.metodo is not null)::int + (coalesce(c.rota_origem, '') <> '')::int + (coalesce(c.rota_destino, '') <> '')::int) desc,
            c.promocional desc, c.prioridade desc, c.updated_at desc limit 1 $$;


ALTER FUNCTION "private"."comissao_escolhida"("p_empresa" "uuid", "p_metodo" "public"."metodo_cobranca", "p_origem" "text", "p_destino" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."comissao_valor"("c" "public"."regras_comissao", "p_base" numeric) RETURNS numeric
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO 'public'
    AS $$
  select case when c.id is null then 0 when c.tipo_valor = 'percentagem' then round(p_base * c.valor / 100, 2) else round(c.valor, 2) end $$;


ALTER FUNCTION "private"."comissao_valor"("c" "public"."regras_comissao", "p_base" numeric) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."comprovativo_imutavel"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$ begin raise exception 'Um comprovativo do terreno não pode ser alterado nem apagado.'; end $$;


ALTER FUNCTION "private"."comprovativo_imutavel"() OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."comprovativos_terreno" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "id_local" "uuid" NOT NULL,
    "trabalho_id" "uuid" NOT NULL,
    "encomenda_id" "uuid",
    "empresa_id" "uuid" NOT NULL,
    "tipo" "text" NOT NULL,
    "resultado" "text" NOT NULL,
    "recebido_por" "text",
    "identificacao" "text",
    "assinatura" "text",
    "notas" "text",
    "volumes_conferidos" integer,
    "lat" numeric(9,6),
    "lon" numeric(9,6),
    "precisao_m" integer,
    "feito_em" timestamp with time zone NOT NULL,
    "recebido_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    "criado_por" "uuid" NOT NULL,
    CONSTRAINT "comprovativos_terreno_assinatura_check" CHECK ((("assinatura" ~ '^data:image/png;base64,[A-Za-z0-9+/=]+$'::"text") AND ("length"("assinatura") <= 300000))),
    CONSTRAINT "comprovativos_terreno_identificacao_check" CHECK (("length"("identificacao") <= 60)),
    CONSTRAINT "comprovativos_terreno_lat_check" CHECK ((("lat" >= ('-90'::integer)::numeric) AND ("lat" <= (90)::numeric))),
    CONSTRAINT "comprovativos_terreno_lon_check" CHECK ((("lon" >= ('-180'::integer)::numeric) AND ("lon" <= (180)::numeric))),
    CONSTRAINT "comprovativos_terreno_notas_check" CHECK (("length"("notas") <= 1000)),
    CONSTRAINT "comprovativos_terreno_recebido_por_check" CHECK (("length"("recebido_por") <= 120)),
    CONSTRAINT "comprovativos_terreno_resultado_check" CHECK (("resultado" = ANY (ARRAY['entregue'::"text", 'recolhido'::"text", 'cliente_ausente'::"text", 'recusado'::"text"]))),
    CONSTRAINT "comprovativos_terreno_tipo_check" CHECK (("tipo" = ANY (ARRAY['recolha'::"text", 'entrega'::"text"]))),
    CONSTRAINT "comprovativos_terreno_volumes_conferidos_check" CHECK ((("volumes_conferidos" >= 0) AND ("volumes_conferidos" <= 100000)))
);


ALTER TABLE "public"."comprovativos_terreno" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."comprovativo_visivel"("c" "public"."comprovativos_terreno") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select private.e_admin_plataforma() or (c.empresa_id = private.minha_empresa() and (private.meu_papel() <> 'operador_terreno' or c.criado_por = auth.uid()))
      or exists (select 1 from encomendas e where e.id = c.encomenda_id and e.cliente_id = auth.uid()) $$;


ALTER FUNCTION "private"."comprovativo_visivel"("c" "public"."comprovativos_terreno") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."custo_recolha_por_km"() RETURNS numeric
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO 'public'
    AS $$ select 1.00::numeric $$;


ALTER FUNCTION "private"."custo_recolha_por_km"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."declaracao_acesso"("p_codigo" "text", OUT "v_id" "uuid", OUT "v_papel" "text") RETURNS "record"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select e.id, case when e.cliente_id = auth.uid() then 'cliente' else 'empresa' end
  from encomendas e where e.codigo = p_codigo
    and (e.cliente_id = auth.uid() or (private.minha_empresa() is not null and e.empresa_id = private.minha_empresa()))
$$;


ALTER FUNCTION "private"."declaracao_acesso"("p_codigo" "text", OUT "v_id" "uuid", OUT "v_papel" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."descricao_bate"("p_desc" "text", "p_nome" "text", "p_regras" "jsonb") RETURNS boolean
    LANGUAGE "sql" STABLE
    SET "search_path" TO 'public', 'extensions'
    AS $$
  select coalesce(trim(p_desc), '') <> '' and exists (
    select 1 from (select p_nome as w union all
                   select jsonb_array_elements_text(case when jsonb_typeof(p_regras -> 'palavras') = 'array' then p_regras -> 'palavras' else '[]'::jsonb end)) x,
                  lateral (select trim(regexp_replace(private.norm(x.w), '[^a-z0-9]+', ' ', 'g')) as p) n
     where length(n.p) >= 3
       and strpos(' ' || regexp_replace(private.norm(p_desc), '[^a-z0-9]+', ' ', 'g') || ' ', ' ' || n.p) > 0) $$;


ALTER FUNCTION "private"."descricao_bate"("p_desc" "text", "p_nome" "text", "p_regras" "jsonb") OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."notificacoes" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid",
    "empresa_id" "uuid",
    "para_plataforma" boolean DEFAULT false NOT NULL,
    "tipo" "text" NOT NULL,
    "titulo" "text" NOT NULL,
    "corpo" "text",
    "referencia_tabela" "text",
    "referencia_id" "uuid",
    "lida_em" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "notificacoes_check" CHECK ((("user_id" IS NOT NULL) OR ("empresa_id" IS NOT NULL) OR "para_plataforma"))
);


ALTER TABLE "public"."notificacoes" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."destinatarios_email"("p_n" "public"."notificacoes") RETURNS TABLE("email" "text", "destino" "text")
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'auth'
    AS $$
  select distinct lower(u.email)::text, 'utilizador'::text
    from auth.users u
   where p_n.user_id is not null and u.id = p_n.user_id and u.email is not null and u.email_confirmed_at is not null
  union
  select distinct lower(u.email)::text, 'empresa'::text
    from funcionarios f join auth.users u on u.id = f.id
   where p_n.empresa_id is not null and p_n.user_id is null
     and f.empresa_id = p_n.empresa_id and f.ativo and u.email is not null and u.email_confirmed_at is not null
     and (f.papel = 'admin_empresa' or (p_n.tipo = 'nova_simulacao' and f.papel = 'operador'))
  union
  select distinct lower(u.email)::text, 'plataforma'::text
    from administradores_plataforma a join auth.users u on u.id = a.user_id
   where p_n.para_plataforma and u.email is not null and u.email_confirmed_at is not null
$$;


ALTER FUNCTION "private"."destinatarios_email"("p_n" "public"."notificacoes") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."documento_dados"("p_tipo" "text", "p_encomenda" "uuid", "p_pagamento" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas; r jsonb; pago numeric; pg pagamentos;
begin
  select * into e from encomendas where id = p_encomenda;
  r := jsonb_build_object(
    'empresa', (select jsonb_build_object('id', m.id, 'nome', coalesce(m.nome_comercial, m.nome), 'nif', m.nif, 'morada', concat_ws(', ', m.morada, nullif(concat_ws(' ', m.codigo_postal, m.cidade), ''), m.pais),
                  'telefone', m.telefone, 'email', m.email) from empresas m where m.id = e.empresa_id),
    'cliente', (select jsonb_build_object('nome', coalesce(c.nome, e.cliente_nome), 'nif', coalesce(c.nif, e.cliente_nif)) from (select 1) x left join clientes c on c.id = e.cliente_id),
    'remetente', coalesce(e.remetente, '{}'::jsonb) - 'nif', 'destinatario', coalesce(e.destinatario, '{}'::jsonb) - 'nif',
    'encomenda', jsonb_build_object('codigo', e.codigo, 'simulacao', (select s.codigo from simulacoes s where s.id = e.simulacao_id), 'origem', e.origem, 'destino', e.destino,
      'modalidade', case when e.navio is not null then 'Marítimo' else 'A confirmar pelo prestador' end, 'tipo_carga', e.tipo_carga, 'descricao', e.descricao,
      'quantidade', e.quantidade, 'peso_kg', e.peso_kg, 'volume_m3', e.volume_m3, 'volumes', coalesce(e.volumes, '[]'::jsonb), 'valor_declarado', e.valor_declarado,
      'data_prevista', e.data_prevista, 'morada_recolha', e.morada_recolha, 'navio', e.navio, 'viagem', e.viagem, 'partida_prevista', e.partida_prevista,
      'chegada_prevista', e.chegada_prevista, 'observacoes', e.observacoes),
    'ocorrencias', (select coalesce(jsonb_agg(jsonb_build_object('codigo', o.codigo, 'tipo', o.tipo, 'descricao', o.descricao, 'em', o.created_at) order by o.created_at), '[]'::jsonb)
                      from ocorrencias o where o.encomenda_id = e.id));
  if p_tipo = 'rececao' then
    r := r || jsonb_build_object('rececao', (select jsonb_build_object('em', ra.confirmado_em, 'por', f.nome, 'armazem', a.nome, 'quantidade_esperada', e.quantidade,
            'quantidade_recebida', ra.quantidade_recebida, 'conferida', ra.carga_conferida, 'localizacao', ra.localizacao, 'ocorrencias', ra.ocorrencias)
          from recibos_armazem ra left join armazens a on a.id = ra.armazem_id left join funcionarios f on f.id = ra.confirmado_por where ra.encomenda_id = e.id));
  elsif p_tipo = 'pagamento' then
    select * into pg from pagamentos where id = p_pagamento;
    select coalesce(sum(case when tipo = 'reembolso' then -valor else valor end), 0) into pago from pagamentos
     where encomenda_id = e.id and estado = 'pago' and coalesce(pago_em, created_at) <= coalesce(pg.pago_em, pg.created_at);
    r := r || jsonb_build_object('pagamento', jsonb_build_object('codigo', pg.codigo, 'valor', pg.valor, 'moeda', pg.moeda, 'metodo', pg.metodo, 'referencia', pg.referencia,
            'em', coalesce(pg.pago_em, pg.created_at), 'total_encomenda', e.preco_total, 'total_pago', pago, 'saldo', greatest(coalesce(e.preco_total, 0) - pago, 0),
            'estado', case when coalesce(e.preco_total, 0) - pago <= 0 then 'integral' else 'parcial' end));
  elsif p_tipo = 'entrega' then
    r := r || jsonb_build_object('entrega', (select jsonb_build_object('recebido_por', c.recebido_por, 'identificacao', c.identificacao, 'feito_em', c.feito_em, 'lat', c.lat, 'lon', c.lon,
            'precisao_m', c.precisao_m, 'volumes_conferidos', c.volumes_conferidos, 'notas', c.notas, 'assinatura', c.assinatura, 'motorista', f.nome,
            'fotos', (select count(*) from comprovativos_terreno_fotos x where x.comprovativo_id = c.id))
          from comprovativos_terreno c left join funcionarios f on f.id = c.criado_por where c.encomenda_id = e.id and c.resultado = 'entregue' order by c.recebido_em desc limit 1));
  end if;
  return r;
end $$;


ALTER FUNCTION "private"."documento_dados"("p_tipo" "text", "p_encomenda" "uuid", "p_pagamento" "uuid") OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."documentos_emitidos" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "tipo" "text" NOT NULL,
    "numero" "text" NOT NULL,
    "versao" integer DEFAULT 1 NOT NULL,
    "estado" "text" DEFAULT 'valido'::"text" NOT NULL,
    "encomenda_id" "uuid" NOT NULL,
    "pagamento_id" "uuid",
    "cliente_id" "uuid",
    "referencia" "text" NOT NULL,
    "dados" "jsonb" NOT NULL,
    "sha256" "text" NOT NULL,
    "codigo_validacao" "text" DEFAULT "encode"("extensions"."gen_random_bytes"(12), 'hex'::"text") NOT NULL,
    "motivo" "text",
    "substitui_id" "uuid",
    "emitido_por" "uuid",
    "emitido_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "documentos_emitidos_estado_check" CHECK (("estado" = ANY (ARRAY['valido'::"text", 'substituido'::"text", 'anulado'::"text"]))),
    CONSTRAINT "documentos_emitidos_tipo_check" CHECK (("tipo" = ANY (ARRAY['guia'::"text", 'rececao'::"text", 'pagamento'::"text", 'entrega'::"text"]))),
    CONSTRAINT "documentos_emitidos_versao_check" CHECK (("versao" >= 1))
);


ALTER TABLE "public"."documentos_emitidos" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."documento_emitir"("p_tipo" "text", "p_encomenda" "uuid", "p_pagamento" "uuid", "p_motivo" "text", "p_reemitir" boolean) RETURNS "public"."documentos_emitidos"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas; atual documentos_emitidos; novo documentos_emitidos; d jsonb; n int; v_ano int := extract(year from now())::int;
begin
  select * into e from encomendas where id = p_encomenda;
  if not found then raise exception 'Encomenda não encontrada.'; end if;
  select * into atual from documentos_emitidos where empresa_id = e.empresa_id and tipo = p_tipo and coalesce(pagamento_id, encomenda_id) = coalesce(p_pagamento, p_encomenda)
     and estado = 'valido' for update;
  if found and not p_reemitir then return atual; end if;
  d := private.documento_dados(p_tipo, p_encomenda, p_pagamento);
  if atual.id is not null then
    if atual.dados = d then raise exception 'Os dados não mudaram desde a versão %: não é preciso emitir nova versão.', atual.versao; end if;
    update documentos_emitidos set estado = 'substituido' where id = atual.id;
    insert into documentos_emitidos (empresa_id, tipo, numero, versao, encomenda_id, pagamento_id, cliente_id, referencia, dados, sha256, motivo, substitui_id, emitido_por)
    values (e.empresa_id, p_tipo, atual.numero, atual.versao + 1, p_encomenda, p_pagamento, e.cliente_id, e.codigo, d, encode(extensions.digest(d::text, 'sha256'), 'hex'),
            p_motivo, atual.id, auth.uid()) returning * into novo;
    insert into documentos_eventos (documento_id, acao, user_id, detalhe) values (novo.id, 'reemitido', auth.uid(), p_motivo);
  else
    insert into documentos_numeracao (empresa_id, tipo, ano, ultimo) values (e.empresa_id, p_tipo, v_ano, 1)
      on conflict (empresa_id, tipo, ano) do update set ultimo = documentos_numeracao.ultimo + 1 returning ultimo into n;
    insert into documentos_emitidos (empresa_id, tipo, numero, encomenda_id, pagamento_id, cliente_id, referencia, dados, sha256, emitido_por)
    values (e.empresa_id, p_tipo, 'EL-' || case p_tipo when 'guia' then 'GUI' when 'rececao' then 'REC' when 'entrega' then 'ENT' else 'RCP' end || '-' || v_ano || '-' || lpad(n::text, 6, '0'),
            p_encomenda, p_pagamento, e.cliente_id, e.codigo, d, encode(extensions.digest(d::text, 'sha256'), 'hex'), auth.uid()) returning * into novo;
    insert into documentos_eventos (documento_id, acao, user_id) values (novo.id, 'emitido', auth.uid());
  end if;
  if e.cliente_id is not null then
    insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (e.cliente_id, 'documento_emitido', case p_tipo when 'guia' then 'Guia da encomenda' when 'rececao' then 'Carga recebida no armazém' when 'entrega' then 'Comprovativo de entrega' else 'Comprovativo de pagamento' end
            || ' · ' || e.codigo, 'O documento ' || novo.numero || case when novo.versao > 1 then ' (versão ' || novo.versao || ')' else '' end || ' está disponível nos seus documentos.',
            'documentos_emitidos', novo.id);
  end if;
  return novo;
end $$;


ALTER FUNCTION "private"."documento_emitir"("p_tipo" "text", "p_encomenda" "uuid", "p_pagamento" "uuid", "p_motivo" "text", "p_reemitir" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."documento_imutavel"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public'
    AS $$
begin
  if tg_op = 'DELETE' then raise exception 'Os documentos emitidos não podem ser apagados.'; end if;
  if new.dados is distinct from old.dados or new.numero <> old.numero or new.versao <> old.versao or new.codigo_validacao <> old.codigo_validacao
     or new.sha256 <> old.sha256 or new.tipo <> old.tipo or new.empresa_id <> old.empresa_id or new.emitido_em <> old.emitido_em
     or not (old.estado = 'valido' and new.estado in ('valido', 'substituido', 'anulado')) then
    raise exception 'Um documento emitido não pode ser alterado: emita uma nova versão.';
  end if;
  return new;
end $$;


ALTER FUNCTION "private"."documento_imutavel"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."documento_papeis"("p_tipo" "text") RETURNS "text"[]
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO ''
    AS $$
  select case p_tipo when 'guia' then array['admin_empresa', 'operador'] when 'rececao' then array['admin_empresa', 'operador', 'armazem']
                     when 'entrega' then array['admin_empresa', 'operador', 'operador_terreno'] else array['admin_empresa', 'financeiro'] end $$;


ALTER FUNCTION "private"."documento_papeis"("p_tipo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."documento_pode"("p_tipo" "text", "p_encomenda" "uuid", "p_pagamento" "uuid") RETURNS "text"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select case p_tipo
    when 'guia' then case when (select estado from encomendas where id = p_encomenda) in ('aprovacao', 'cancelada') then 'A guia só é emitida depois de a encomenda ser aprovada.' end
    when 'rececao' then case when not exists (select 1 from recibos_armazem where encomenda_id = p_encomenda and confirmado) then 'A receção ainda não foi confirmada pelo armazém.' end
    when 'pagamento' then case when not exists (select 1 from pagamentos where id = p_pagamento and encomenda_id = p_encomenda and estado = 'pago' and tipo <> 'reembolso')
                               then 'O pagamento ainda não está confirmado.' end
    when 'entrega' then case when not exists (select 1 from comprovativos_terreno c where c.encomenda_id = p_encomenda and c.resultado = 'entregue')
                             then 'Ainda não há comprovativo de entrega assinado no terreno.' end
    else 'Tipo de documento inválido.' end $$;


ALTER FUNCTION "private"."documento_pode"("p_tipo" "text", "p_encomenda" "uuid", "p_pagamento" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."documento_validar"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'storage'
    AS $_$
declare o record; v_ext text; v_servico boolean := coalesce(auth.role(), 'service_role') = 'service_role';  -- sem JWT = ligação direta à base (migrações, tarefas)
begin
  if tg_op = 'UPDATE' then
    if not v_servico and (new.verificado is distinct from old.verificado or new.storage_path is distinct from old.storage_path
        or new.mime is distinct from old.mime or new.tamanho_bytes is distinct from old.tamanho_bytes or new.verificado_em is distinct from old.verificado_em) then
      raise exception 'FICHEIRO_RECUSADO: só o servidor pode alterar a verificação de um ficheiro.'; end if;
    return new;
  end if;
  if not v_servico then new.verificado := false; new.verificado_em := null; new.verificacao_motivo := null; end if;
  if new.mime is null or not (private.tipos_ficheiro() ? new.mime) then
    raise exception 'FICHEIRO_RECUSADO: tipo de ficheiro não permitido.'; end if;
  v_ext := lower(substring(new.storage_path from '\.([A-Za-z0-9]{1,5})$'));
  if v_ext is null or not ((private.tipos_ficheiro() -> new.mime) ? v_ext) then
    raise exception 'FICHEIRO_RECUSADO: a extensão do ficheiro não corresponde ao tipo.'; end if;
  if coalesce(new.tamanho_bytes, 0) < 1 or new.tamanho_bytes > 20971520 then
    raise exception 'FICHEIRO_RECUSADO: tamanho inválido (máximo 20 MB).'; end if;
  select owner, metadata into o from storage.objects where bucket_id = 'documentos' and name = new.storage_path;
  if not found then raise exception 'FICHEIRO_RECUSADO: o ficheiro não está no armazenamento.'; end if;
  if not v_servico and o.owner is distinct from auth.uid() then
    raise exception 'FICHEIRO_RECUSADO: o ficheiro não foi enviado por este utilizador.'; end if;
  if (o.metadata->>'mimetype') is distinct from new.mime or (o.metadata->>'size')::bigint is distinct from new.tamanho_bytes then
    raise exception 'FICHEIRO_RECUSADO: o ficheiro guardado não corresponde ao declarado.'; end if;
  if not v_servico then new.enviado_por := auth.uid(); end if;
  return new;
end $_$;


ALTER FUNCTION "private"."documento_validar"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."documento_visivel"("d" "public"."documentos_emitidos") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select private.e_admin_plataforma()
      or (d.cliente_id is not null and d.cliente_id = auth.uid())
      or (d.empresa_id = private.minha_empresa() and (d.tipo <> 'pagamento' or private.papel_em(array['admin_empresa', 'financeiro', 'operador']))) $$;


ALTER FUNCTION "private"."documento_visivel"("d" "public"."documentos_emitidos") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."documentos_automaticos"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare t text; enc uuid; pag uuid;
begin
  if tg_table_name = 'encomendas' then t := 'guia'; enc := new.id;
  elsif tg_table_name = 'recibos_armazem' then t := 'rececao'; enc := new.encomenda_id;
  else t := 'pagamento'; enc := new.encomenda_id; pag := new.id; end if;
  if enc is null or private.documento_pode(t, enc, pag) is not null then return new; end if;
  begin perform private.documento_emitir(t, enc, pag, null, false);
  exception when others then raise warning 'Centro documental: % não emitido para %: %', t, enc, sqlerrm; end;
  return new;
end $$;


ALTER FUNCTION "private"."documentos_automaticos"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."e_admin_plataforma"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select private.mfa_ok() and exists (select 1 from administradores_plataforma where user_id = auth.uid() and ativo)
$$;


ALTER FUNCTION "private"."e_admin_plataforma"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."ed_registar"("p_id" "uuid", "p_estado" "text", "p_papel" "text", "p_nota" "text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas_diretas;
begin
  update encomendas_diretas set estado = p_estado, updated_at = now() where id = p_id returning * into e;
  insert into encomendas_diretas_historico (encomenda_id, estado, papel, por, nota) values (p_id, p_estado, p_papel, auth.uid(), nullif(trim(p_nota), ''));
  insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (e.cliente_id, 'encomenda_direta', 'Encomenda direta ' || e.codigo, 'Estado: ' || replace(p_estado, '_', ' '), 'encomendas_diretas', e.id);
  if p_papel <> 'administracao' then
    insert into notificacoes (para_plataforma, tipo, titulo, corpo, referencia_tabela, referencia_id)
      values (true, 'encomenda_direta', 'Encomenda direta ' || e.codigo || ' — ' || replace(p_estado, '_', ' '), nullif(trim(p_nota), ''), 'encomendas_diretas', e.id); end if;
  if p_estado = 'enviada_prestador' then
    insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
      values (e.empresa_id, 'encomenda_direta', 'Nova encomenda direta ' || e.codigo, e.origem || ' → ' || e.destino, 'encomendas_diretas', e.id); end if;
end $$;


ALTER FUNCTION "private"."ed_registar"("p_id" "uuid", "p_estado" "text", "p_papel" "text", "p_nota" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."proximo_codigo"("p_prefixo" "text") RETURNS "text"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v int; a int := extract(year from now())::int; begin
  insert into contadores(prefixo, ano, valor) values (p_prefixo, a, 1)
  on conflict (prefixo, ano) do update set valor = contadores.valor + 1 returning valor into v;
  return p_prefixo || '-' || a || '-' || lpad(v::text, 6, '0'); end $$;


ALTER FUNCTION "private"."proximo_codigo"("p_prefixo" "text") OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."encomendas_diretas" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "codigo" "text" DEFAULT "private"."proximo_codigo"('ED'::"text") NOT NULL,
    "cliente_id" "uuid" NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "origem" "text" NOT NULL,
    "destino" "text" NOT NULL,
    "mercadoria" "text" NOT NULL,
    "volumes" integer NOT NULL,
    "peso_kg" numeric(12,2),
    "volume_m3" numeric(12,3),
    "valor_acordado" numeric(12,2) NOT NULL,
    "data_prevista" "date",
    "observacoes" "text",
    "documento_id" "uuid",
    "estado" "text" DEFAULT 'pendente_validacao'::"text" NOT NULL,
    "motivo_tipo" "text",
    "motivo" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "pedido_documentos" "text",
    "pedido_documentos_em" timestamp with time zone,
    "comprovativo_visto_em" timestamp with time zone,
    CONSTRAINT "encomendas_diretas_destino_check" CHECK ((("length"("destino") >= 2) AND ("length"("destino") <= 120))),
    CONSTRAINT "encomendas_diretas_estado_check" CHECK (("estado" = ANY (ARRAY['pendente_validacao'::"text", 'em_analise_admin'::"text", 'validada'::"text", 'nao_validada'::"text", 'enviada_prestador'::"text", 'em_analise_prestador'::"text", 'aceite'::"text", 'recusada'::"text", 'cancelada'::"text"]))),
    CONSTRAINT "encomendas_diretas_mercadoria_check" CHECK ((("length"("mercadoria") >= 2) AND ("length"("mercadoria") <= 300))),
    CONSTRAINT "encomendas_diretas_motivo_check" CHECK ((("motivo" IS NULL) OR ("length"("motivo") <= 500))),
    CONSTRAINT "encomendas_diretas_motivo_tipo_check" CHECK ((("motivo_tipo" IS NULL) OR ("motivo_tipo" = ANY (ARRAY['rota'::"text", 'espaco'::"text", 'preco'::"text", 'documentacao'::"text", 'mercadoria'::"text", 'outro'::"text"])))),
    CONSTRAINT "encomendas_diretas_observacoes_check" CHECK ((("observacoes" IS NULL) OR ("length"("observacoes") <= 1000))),
    CONSTRAINT "encomendas_diretas_origem_check" CHECK ((("length"("origem") >= 2) AND ("length"("origem") <= 120))),
    CONSTRAINT "encomendas_diretas_pedido_documentos_check" CHECK ((("pedido_documentos" IS NULL) OR ("length"("pedido_documentos") <= 500))),
    CONSTRAINT "encomendas_diretas_peso_kg_check" CHECK ((("peso_kg" IS NULL) OR ("peso_kg" >= (0)::numeric))),
    CONSTRAINT "encomendas_diretas_valor_acordado_check" CHECK (("valor_acordado" >= (0)::numeric)),
    CONSTRAINT "encomendas_diretas_volume_m3_check" CHECK ((("volume_m3" IS NULL) OR ("volume_m3" >= (0)::numeric))),
    CONSTRAINT "encomendas_diretas_volumes_check" CHECK ((("volumes" >= 1) AND ("volumes" <= 10000)))
);


ALTER TABLE "public"."encomendas_diretas" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."ed_visivel"("e" "public"."encomendas_diretas") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select e.cliente_id = auth.uid() or private.e_admin_plataforma()
      or (e.empresa_id = private.minha_empresa() and e.estado in ('enviada_prestador','em_analise_prestador','aceite','recusada')) $$;


ALTER FUNCTION "private"."ed_visivel"("e" "public"."encomendas_diretas") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."email_da_equipa"("p_user" "uuid", "p_caixa" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select exists (select 1 from caixas_email c where c.id = p_caixa and case when c.empresa_id is null
    then exists (select 1 from administradores_plataforma where user_id = p_user and ativo)
    else exists (select 1 from funcionarios where id = p_user and ativo and empresa_id = c.empresa_id) end)
$$;


ALTER FUNCTION "private"."email_da_equipa"("p_user" "uuid", "p_caixa" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."email_limpar_segredo"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if old.segredo_id is not null then delete from vault.secrets where id = old.segredo_id; end if;
  return old;
end $$;


ALTER FUNCTION "private"."email_limpar_segredo"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."email_pode"("p_user" "uuid", "p_empresa" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select case when p_empresa is null
    then exists (select 1 from administradores_plataforma where user_id = p_user and ativo and papel = 'admin')
    else exists (select 1 from funcionarios where id = p_user and ativo and papel = 'admin_empresa' and empresa_id = p_empresa) end
$$;


ALTER FUNCTION "private"."email_pode"("p_user" "uuid", "p_empresa" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."email_usar"("p_user" "uuid", "p_caixa" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select exists (select 1 from caixas_email c where c.id = p_caixa and (private.email_pode(p_user, c.empresa_id)
    or (exists (select 1 from caixas_email_acesso a where a.caixa_id = c.id and a.user_id = p_user)
        and case when c.empresa_id is null then exists (select 1 from administradores_plataforma where user_id = p_user and ativo)
                 else exists (select 1 from funcionarios where id = p_user and ativo and empresa_id = c.empresa_id) end)))
$$;


ALTER FUNCTION "private"."email_usar"("p_user" "uuid", "p_caixa" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."emitir_evento"("p_empresa" "uuid", "p_tipo" "text", "p_codigo" "text", "p_dados" "jsonb") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if p_empresa is null then return; end if;
  if exists (select 1 from integracoes_webhook w where w.empresa_id = p_empresa and w.ativo and (p_tipo = 'teste' or p_tipo = any (w.eventos))) then
    insert into eventos_saida (empresa_id, tipo, encomenda_codigo, dados) values (p_empresa, p_tipo, p_codigo, coalesce(p_dados, '{}'::jsonb));
  end if;
end $$;


ALTER FUNCTION "private"."emitir_evento"("p_empresa" "uuid", "p_tipo" "text", "p_codigo" "text", "p_dados" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."empresa_referencia_auto"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if new.referencia is null or new.referencia = '' then new.referencia := private.referencia_empresa(coalesce(nullif(new.nome_comercial, ''), new.nome), new.id); end if;
  new.referencia := upper(new.referencia);
  return new;
end $$;


ALTER FUNCTION "private"."empresa_referencia_auto"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."encomenda_codigo_auto"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if coalesce(new.codigo, '') = '' then
    new.codigo := private.codigo_elo('ELO_' || coalesce((select referencia from empresas where id = new.empresa_id), 'PRS'));
  end if;
  return new;
end $$;


ALTER FUNCTION "private"."encomenda_codigo_auto"() OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."encomendas" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "codigo" "text" DEFAULT ''::"text" NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "cliente_id" "uuid",
    "cliente_nome" "text",
    "cliente_nif" "text",
    "cliente_telefone" "text",
    "simulacao_id" "uuid",
    "proposta_id" "uuid",
    "origem" "text" NOT NULL,
    "destino" "text" NOT NULL,
    "tipo_carga" "text",
    "descricao" "text",
    "quantidade" integer,
    "peso_kg" numeric(12,3),
    "volume_m3" numeric(12,4),
    "volumes" "jsonb" DEFAULT '[]'::"jsonb" NOT NULL,
    "estado" "public"."estado_encomenda" DEFAULT 'aprovacao'::"public"."estado_encomenda" NOT NULL,
    "criada_no_terreno" boolean DEFAULT false NOT NULL,
    "preco_total" numeric(14,2) DEFAULT 0 NOT NULL,
    "moeda" character(3) DEFAULT 'EUR'::"bpchar" NOT NULL,
    "data_prevista" "date",
    "assinatura_documento_id" "uuid",
    "pin_validacao_hash" "text",
    "criado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "morada_recolha" "text",
    "remetente" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "destinatario" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "valor_declarado" numeric(14,2),
    "observacoes" "text",
    "suspensa" boolean DEFAULT false NOT NULL,
    "suspensa_motivo" "text",
    "suspensa_em" timestamp with time zone,
    "navio" "text",
    "viagem" "text",
    "partida_prevista" "date",
    "chegada_prevista" "date",
    "preco_detalhe" "jsonb",
    "viatura" "jsonb",
    CONSTRAINT "encomendas_destinatario_check" CHECK (("jsonb_typeof"("destinatario") = 'object'::"text")),
    CONSTRAINT "encomendas_preco_total_check" CHECK (("preco_total" >= (0)::numeric)),
    CONSTRAINT "encomendas_remetente_check" CHECK (("jsonb_typeof"("remetente") = 'object'::"text")),
    CONSTRAINT "encomendas_valor_declarado_check" CHECK (("valor_declarado" >= (0)::numeric)),
    CONSTRAINT "encomendas_viatura_check" CHECK ((("viatura" IS NULL) OR ("jsonb_typeof"("viatura") = 'object'::"text"))),
    CONSTRAINT "encomendas_volumes_check" CHECK (("jsonb_typeof"("volumes") = 'array'::"text"))
);


ALTER TABLE "public"."encomendas" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."encomenda_da_empresa"("p_encomenda" "uuid", "p_papeis" "text"[]) RETURNS "public"."encomendas"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas; begin
  select * into e from encomendas where id = p_encomenda;
  if not found or private.minha_empresa() is distinct from e.empresa_id then raise exception 'Sem permissão para esta encomenda.'; end if;
  if not private.papel_em(p_papeis) then raise exception 'A sua função não permite esta ação.'; end if;
  return e; end $$;


ALTER FUNCTION "private"."encomenda_da_empresa"("p_encomenda" "uuid", "p_papeis" "text"[]) OWNER TO "postgres";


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
      if not exists (select 1 from pagamentos pg where pg.encomenda_id = e.id and pg.tipo <> 'reembolso' and pg.estado in ('pendente','parcial','pago')) then f := f || text 'primeiro pagamento'; end if;
      if e.assinatura_documento_id is null and e.pin_validacao_hash is null then f := f || text 'assinatura ou PIN do cliente'; end if;
    end if;
    select * into r from recibos_armazem where encomenda_id = e.id;
    if r.encomenda_id is null or not r.confirmado or r.quantidade_recebida is null then f := f || text 'receção no armazém com quantidade confirmada';
    elsif e.quantidade is not null and r.quantidade_recebida <> e.quantidade and coalesce(trim(r.ocorrencias), '') = '' then
      f := f || ('ocorrência a explicar a diferença de quantidade (' || r.quantidade_recebida || ' de ' || e.quantidade || ')'); end if;
  end if;
  if p_para = 'expedicao' and not exists (select 1 from recibos_armazem ra where ra.encomenda_id = e.id and ra.confirmado and ra.carga_conferida) then
    f := f || text 'receção confirmada e carga conferida pelo armazém'; end if;
  if p_para = 'expedicao' and coalesce(e.preco_total, 0) > 0 then
    select coalesce(sum(pg.valor), 0) into v_pago from pagamentos pg where pg.encomenda_id = e.id and pg.tipo <> 'reembolso' and pg.estado = 'pago';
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


ALTER FUNCTION "private"."encomenda_falta"("e" "public"."encomendas", "p_para" "public"."estado_encomenda", "p_excecao" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."encomenda_nota"("e" "public"."encomendas", "p_nota" "text") RETURNS "void"
    LANGUAGE "sql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  insert into encomenda_historico (encomenda_id, empresa_id, de, para, nota, user_id, codigo, responsavel, prestador)
  select e.id, e.empresa_id, e.estado, e.estado, p_nota, auth.uid(), e.codigo, (select nome from funcionarios where id = auth.uid()),
         (select coalesce(nome_comercial, nome) from empresas where id = e.empresa_id) $$;


ALTER FUNCTION "private"."encomenda_nota"("e" "public"."encomendas", "p_nota" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."encomenda_viatura"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if new.viatura is null and new.simulacao_id is not null then select s.viatura into new.viatura from simulacoes s where s.id = new.simulacao_id; end if;
  return new;
end $$;


ALTER FUNCTION "private"."encomenda_viatura"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."enfileirar_emails"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if not private.tipo_envia_email(new.tipo) then return new; end if;
  begin
    -- Anti-inundação: ninguém recebe mais de 30 e-mails em 24 h (ex.: um cliente a gerar centenas de simulações
    -- para um prestador). Os avisos continuam a existir dentro da aplicação; só o e-mail é omitido.
    insert into emails_fila (notificacao_id, destinatario, destino, tipo, titulo, corpo)
      select new.id, d.email, d.destino, new.tipo, new.titulo, new.corpo
        from private.destinatarios_email(new) d
       where (select count(*) from emails_fila q
               where q.destinatario = d.email and q.created_at > now() - interval '24 hours') < 30
      on conflict (notificacao_id, destinatario) do nothing;
  exception when others then
    -- Um problema com a fila NUNCA pode impedir a notificação nem a decisão que a originou.
    raise warning 'Elolog: não foi possível enfileirar e-mails da notificação %: %', new.id, sqlerrm;
  end;
  return new;
end $$;


ALTER FUNCTION "private"."enfileirar_emails"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."entrega_confirmada"("p_encomenda" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select exists (select 1 from entregas en where en.encomenda_id = p_encomenda and coalesce(en.identificacao, '') <> '' and (en.assinatura_documento_id is not null or en.pin_validado))
      or exists (select 1 from comprovativos_terreno c where c.encomenda_id = p_encomenda and c.resultado = 'entregue' and c.assinatura is not null) $$;


ALTER FUNCTION "private"."entrega_confirmada"("p_encomenda" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."espaco_disponivel"("p_pasta" "text") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select case
    when p_pasta = private.minha_empresa()::text then private.espaco_usado(p_pasta) < private.espaco_limite_empresa(private.minha_empresa())
    when p_pasta = auth.uid()::text then private.espaco_usado(p_pasta) < 1073741824
    else true end
$$;


ALTER FUNCTION "private"."espaco_disponivel"("p_pasta" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."espaco_limite_empresa"("p_empresa" "uuid") RETURNS bigint
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_gb numeric; v_pers boolean;
begin
  select e.armazenamento_gb_acordado into v_gb from empresas e where e.id = p_empresa;
  if v_gb is null then
    select p.armazenamento_gb, p.personalizado into v_gb, v_pers from subscricoes s join planos p on p.id = s.plano_id
    where s.empresa_id = p_empresa order by (s.estado = 'ativa') desc, s.created_at desc limit 1;
    v_gb := coalesce(v_gb, case when v_pers then 50 else 2 end);
  end if;
  return (v_gb * 1073741824)::bigint;
end $$;


ALTER FUNCTION "private"."espaco_limite_empresa"("p_empresa" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."espaco_usado"("p_pasta" "text") RETURNS bigint
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select coalesce(sum(coalesce((o.metadata->>'size')::bigint, 0)), 0)::bigint
  from storage.objects o where o.bucket_id = 'documentos' and o.name like p_pasta || '/%'
$$;


ALTER FUNCTION "private"."espaco_usado"("p_pasta" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."evento_imutavel"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$ begin raise exception 'O histórico dos documentos não pode ser alterado.'; end $$;


ALTER FUNCTION "private"."evento_imutavel"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."eventos_encomenda"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if tg_table_name = 'encomendas' then
    if tg_op = 'INSERT' then perform private.emitir_evento(new.empresa_id, 'encomenda.criada', new.codigo, jsonb_build_object('estado', new.estado, 'origem', new.origem, 'destino', new.destino));
    elsif new.estado is distinct from old.estado then perform private.emitir_evento(new.empresa_id, 'encomenda.estado', new.codigo, jsonb_build_object('de', old.estado, 'para', new.estado, 'em', now())); end if;
  else
    perform private.emitir_evento(new.empresa_id, 'documento.emitido', new.referencia, jsonb_build_object('tipo', new.tipo, 'numero', new.numero, 'versao', new.versao, 'codigo_validacao', new.codigo_validacao));
  end if;
  return new;
exception when others then raise warning 'eventos: %', sqlerrm; return new;
end $$;


ALTER FUNCTION "private"."eventos_encomenda"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."fiabilidade"("p_empresa" "uuid") RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select jsonb_build_object('media', round(avg(a.nota)::numeric, 2), 'n', count(*))
    from avaliacoes_prestador a where a.empresa_id = p_empresa and a.estado = 'publicada' $$;


ALTER FUNCTION "private"."fiabilidade"("p_empresa" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."funcionario_numero_auto"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v int;
begin
  new.numero_interno := nullif(upper(trim(coalesce(new.numero_interno, ''))), '');
  if new.numero_interno is null then
    loop
      insert into contadores (prefixo, ano, valor) values ('FUNC_' || new.empresa_id::text, 0, 1)
      on conflict (prefixo, ano) do update set valor = contadores.valor + 1 returning valor into v;
      new.numero_interno := lpad(v::text, 4, '0');
      exit when not exists (select 1 from funcionarios f where f.empresa_id = new.empresa_id and f.id <> new.id
        and ltrim(upper(f.numero_interno), '0') = ltrim(new.numero_interno, '0'));
    end loop;
  end if;
  return new;
end $$;


ALTER FUNCTION "private"."funcionario_numero_auto"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."km_linha"("lat1" numeric, "lon1" numeric, "lat2" numeric, "lon2" numeric) RETURNS numeric
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO 'public'
    AS $$
  select 6371 * 2 * asin(sqrt(power(sin(radians(lat2 - lat1) / 2), 2) + cos(radians(lat1)) * cos(radians(lat2)) * power(sin(radians(lon2 - lon1) / 2), 2))) $$;


ALTER FUNCTION "private"."km_linha"("lat1" numeric, "lon1" numeric, "lat2" numeric, "lon2" numeric) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."km_recolha"("p_empresa" "uuid", "p_lat" numeric, "p_lon" numeric, "p_km" numeric) RETURNS numeric
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare h numeric;
begin
  if not exists (select 1 from armazens a where a.empresa_id = p_empresa and a.ativo) then return 0; end if;
  if p_lat is null or p_lon is null then return greatest(coalesce(p_km, 0), 0); end if;
  select min(private.km_linha(p_lat, p_lon, a.latitude, a.longitude)) into h
    from armazens a where a.empresa_id = p_empresa and a.ativo and a.latitude is not null;
  if h is null then return greatest(coalesce(p_km, 0), 0); end if;
  if p_km is null or p_km < h * 0.9 - 1 or p_km > h * 4 + 30 then return round(h * 1.3, 1); end if;
  return round(p_km, 1);
end $$;


ALTER FUNCTION "private"."km_recolha"("p_empresa" "uuid", "p_lat" numeric, "p_lon" numeric, "p_km" numeric) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."limitar_escritas"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_max int := coalesce(tg_argv[0], '60')::int; v_n int; v_chave text;
begin
  if auth.uid() is null or coalesce(auth.role(), '') = 'service_role' then return new; end if;
  v_chave := 'esc:' || tg_table_name || ':' || auth.uid();
  insert into tentativas_gate (chave, falhas, ultima_falha) values (v_chave, 1, now())
  on conflict (chave) do update set falhas = case when tentativas_gate.ultima_falha < now() - interval '10 minutes' then 1
    else tentativas_gate.falhas + 1 end, ultima_falha = now()
  returning falhas into v_n;
  if v_n > v_max then raise exception 'LIMITE_EXCEDIDO: demasiados pedidos. Aguarde alguns minutos.'; end if;
  return new;
end $$;


ALTER FUNCTION "private"."limitar_escritas"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."meu_papel"() RETURNS "public"."papel_funcionario"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$ select f.papel from funcionarios f
    join empresas em on em.id = f.empresa_id and em.estado = 'aprovada'
    join sessoes_empresa s on s.user_id = f.id and s.empresa_id = f.empresa_id and s.valida_ate > now()
   where f.id = auth.uid() and f.ativo and (f.papel <> 'admin_empresa' or private.sessao_reforcada())
     and not exists (select 1 from acessos_temporarios t where t.user_id = f.id) $$;


ALTER FUNCTION "private"."meu_papel"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."mfa_ok"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select coalesce((select valor from private.plataforma_config where chave = 'exigir_mfa_admin'), 'false') <> 'true'
      or private.sessao_reforcada() $$;


ALTER FUNCTION "private"."mfa_ok"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."minha_empresa"() RETURNS "uuid"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$ select f.empresa_id from funcionarios f
    join empresas em on em.id = f.empresa_id and em.estado = 'aprovada'
    join sessoes_empresa s on s.user_id = f.id and s.empresa_id = f.empresa_id and s.valida_ate > now()
   where f.id = auth.uid() and f.ativo and (f.papel <> 'admin_empresa' or private.sessao_reforcada())
     and not exists (select 1 from acessos_temporarios t where t.user_id = f.id) $$;


ALTER FUNCTION "private"."minha_empresa"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."motor_preco"("p_empresa" "uuid", "p_servico" "text", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "q" integer, "peso" numeric, "vol" numeric, "km" numeric) RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
  select private.motor_preco_d(p_empresa, p_servico, p_origem, p_destino, p_tipo_carga, q, peso, vol, km, null) $$;


ALTER FUNCTION "private"."motor_preco"("p_empresa" "uuid", "p_servico" "text", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "q" integer, "peso" numeric, "vol" numeric, "km" numeric) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."motor_preco_d"("p_empresa" "uuid", "p_servico" "text", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "q" integer, "peso" numeric, "vol" numeric, "km" numeric, "p_descricao" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
declare t tarifas; g tarifas_gerais; c regras_comissao; base numeric; sup jsonb; com numeric; ap text; met metodo_cobranca; tj jsonb; orig text; moeda text; achou boolean := false;
begin
  t := private.tarifa_escolhida_d(p_empresa, p_servico, p_origem, p_destino, p_tipo_carga, q, peso, vol, p_descricao);
  if t.id is not null then
    met := t.metodo; orig := 'prestador'; moeda := t.moeda; achou := private.descricao_bate(p_descricao, t.nome, t.regras);
    base := private.tarifa_preco(t.metodo, t.valor, t.preco_minimo, t.preco_maximo, t.regras, q, peso, vol);
    tj := jsonb_build_object('id', t.id, 'nome', t.nome, 'versao', t.versao, 'metodo', t.metodo, 'valor', t.valor, 'moeda', t.moeda, 'preco_minimo', t.preco_minimo,
          'preco_maximo', t.preco_maximo, 'limite_min', t.limite_min, 'limite_max', t.limite_max, 'regras', t.regras, 'validade_inicio', t.validade_inicio, 'validade_fim', t.validade_fim, 'notas', t.notas);
  else
    g := private.tarifa_geral_escolhida_d(p_empresa, p_servico, p_origem, p_destino, p_tipo_carga, q, peso, vol, p_descricao);
    if g.id is null then
      return jsonb_build_object('disponivel', false, 'mensagem', 'Não existe uma tarifa automática disponível. Solicite uma cotação personalizada.');
    end if;
    met := g.metodo; orig := 'geral'; moeda := g.moeda; achou := private.descricao_bate(p_descricao, g.nome, g.regras);
    base := private.tarifa_preco(g.metodo, g.valor, g.preco_minimo, g.preco_maximo, g.regras, q, peso, vol);
    tj := jsonb_build_object('id', g.id, 'codigo', g.codigo, 'nome', g.nome, 'versao', g.versao, 'metodo', g.metodo, 'valor', g.valor, 'moeda', g.moeda, 'preco_minimo', g.preco_minimo,
          'preco_maximo', g.preco_maximo, 'limite_min', g.limite_min, 'limite_max', g.limite_max, 'regras', g.regras, 'validade_inicio', g.validade_inicio, 'validade_fim', g.validade_fim, 'condicoes', g.condicoes);
  end if;
  sup := private.suplementos_calc_d(p_empresa, p_servico, p_tipo_carga, km, base, peso, vol);
  c := private.comissao_escolhida(p_empresa, met, p_origem, p_destino);
  com := private.comissao_valor(c, base + (sup ->> 'total')::numeric); ap := coalesce(c.apresentacao, 'incluida');
  return jsonb_build_object('disponivel', true, 'origem_tarifa', orig, 'tarifa_id', case when orig = 'prestador' then t.id end, 'tarifa', tj, 'moeda', moeda,
    'pela_descricao', achou,
    'pedido', jsonb_build_object('servico', p_servico, 'origem', p_origem, 'destino', p_destino, 'tipo_carga', p_tipo_carga, 'descricao', p_descricao, 'quantidade', q, 'peso_kg', peso,
                                 'volume_m3', vol, 'recolha_km', km, 'medida', private.tarifa_medida(met, tj -> 'regras', q, peso, vol)),
    'preco_prestador', base, 'suplementos', sup -> 'itens', 'suplementos_total', (sup ->> 'total')::numeric,
    'comissao', com, 'apresentacao', ap,
    'comissao_regra', case when c.id is null then null else jsonb_build_object('id', c.id, 'nome', c.nome, 'tipo_valor', c.tipo_valor, 'valor', c.valor, 'promocional', c.promocional) end,
    'preco_final', base + (sup ->> 'total')::numeric + case when ap = 'separada' then com else 0 end,
    'liquido_prestador', base + (sup ->> 'total')::numeric - case when ap = 'incluida' then com else 0 end, 'calculado_em', now());
end $$;


ALTER FUNCTION "private"."motor_preco_d"("p_empresa" "uuid", "p_servico" "text", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "q" integer, "peso" numeric, "vol" numeric, "km" numeric, "p_descricao" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."motor_preco_v"("p_empresa" "uuid", "p_servico" "text", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "q" integer, "peso" numeric, "vol" numeric, "km" numeric, "p_descricao" "text", "p_viatura" "jsonb", "p_valor" numeric) RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
declare t tarifas_viaturas; r jsonb; m jsonb; sup jsonb; c regras_comissao; com numeric; ap text; custo numeric; seg numeric; op numeric;
begin
  if p_viatura is not null then t := private.tarifa_viatura_escolhida(p_empresa, p_origem, p_destino, p_viatura); end if;
  if t.id is null then
    m := private.motor_preco_d(p_empresa, p_servico, p_origem, p_destino, p_tipo_carga, q, peso, vol, km, p_descricao);
    if not coalesce((m ->> 'disponivel')::boolean, false) then return m; end if;
    custo := (m ->> 'preco_prestador')::numeric + (m ->> 'suplementos_total')::numeric;
    return m || jsonb_build_object('custo_prestador', custo, 'seguro', 0, 'custos_operacionais', 0, 'custo_total', custo,
      'valor_liquidar', (m ->> 'liquido_prestador')::numeric, 'confirmada', true);
  end if;
  r := private.viatura_preco(t, p_viatura, p_valor);
  if not (r ->> 'disponivel')::boolean then
    return private.viatura_info(t) || jsonb_build_object('disponivel', false, 'origem_tarifa', 'viatura', 'moeda', t.moeda,
      'mensagem', (r ->> 'mensagem') || ' Peça uma cotação: o prestador responde com o preço.');
  end if;
  sup := private.suplementos_calc_d(p_empresa, p_servico, p_tipo_carga, km, (r ->> 'base')::numeric, peso, coalesce(vol, (r ->> 'volume_m3')::numeric));
  custo := (r ->> 'base')::numeric + (r ->> 'taxas_total')::numeric + (r ->> 'inoperacional')::numeric + (sup ->> 'total')::numeric;
  seg := (r ->> 'seguro')::numeric; op := (r ->> 'custo_operacional')::numeric;
  c := private.comissao_escolhida(p_empresa, null, p_origem, p_destino);
  com := private.comissao_valor(c, custo); ap := coalesce(c.apresentacao, 'incluida');
  return private.viatura_info(t) || jsonb_build_object('disponivel', true, 'confirmada', true, 'origem_tarifa', 'viatura', 'tarifa_id', null, 'moeda', t.moeda,
    'pedido', jsonb_build_object('servico', p_servico, 'origem', p_origem, 'destino', p_destino, 'tipo_carga', p_tipo_carga, 'descricao', p_descricao,
                                 'viatura', p_viatura, 'valor_declarado', p_valor, 'recolha_km', km),
    'preco_base', (r ->> 'base')::numeric, 'taxas', r -> 'taxas', 'taxas_total', (r ->> 'taxas_total')::numeric, 'inoperacional', (r ->> 'inoperacional')::numeric,
    'preco_prestador', (r ->> 'base')::numeric + (r ->> 'taxas_total')::numeric + (r ->> 'inoperacional')::numeric,
    'suplementos', sup -> 'itens', 'suplementos_total', (sup ->> 'total')::numeric,
    'custo_prestador', custo, 'seguro', seg, 'custos_operacionais', op, 'custo_total', custo + op,
    'comissao', com, 'apresentacao', ap,
    'comissao_regra', case when c.id is null then null else jsonb_build_object('id', c.id, 'nome', c.nome, 'tipo_valor', c.tipo_valor, 'valor', c.valor, 'promocional', c.promocional) end,
    'preco_final', custo + seg + op + case when ap = 'separada' then com else 0 end,
    'valor_liquidar', custo + seg + op - case when ap = 'incluida' then com else 0 end,
    'liquido_prestador', custo + seg + op - case when ap = 'incluida' then com else 0 end, 'calculado_em', now());
end $$;


ALTER FUNCTION "private"."motor_preco_v"("p_empresa" "uuid", "p_servico" "text", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "q" integer, "peso" numeric, "vol" numeric, "km" numeric, "p_descricao" "text", "p_viatura" "jsonb", "p_valor" numeric) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."nif_valido"("p" "text") RETURNS boolean
    LANGUAGE "plpgsql" IMMUTABLE
    SET "search_path" TO ''
    AS $_$
declare s int := 0; i int; d int;
begin
  if p = '999999990' then return true; end if;                -- consumidor final
  if p !~ '^[1-9][0-9]{8}$' then return false; end if;
  for i in 1..8 loop s := s + substr(p, i, 1)::int * (10 - i); end loop;
  d := 11 - (s % 11); if d >= 10 then d := 0; end if;
  return d = substr(p, 9, 1)::int;
end $_$;


ALTER FUNCTION "private"."nif_valido"("p" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."norm"("p" "text") RETURNS "text"
    LANGUAGE "sql" STABLE
    SET "search_path" TO 'public', 'extensions'
    AS $$
  select lower(trim(extensions.unaccent(coalesce(p, '')))) $$;


ALTER FUNCTION "private"."norm"("p" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."notificar_plataforma"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_tipo text; v_titulo text;
begin
  if tg_table_name = 'empresas' then
    v_tipo := 'novo_prestador';      v_titulo := 'Novo pedido de inscrição de prestador';
  elsif tg_table_name = 'subscricoes' then
    v_tipo := 'pedido_subscricao';   v_titulo := 'Novo pedido de subscrição';
  elsif tg_table_name = 'pedidos_cliente' then
    v_tipo := 'pedido_cliente';      v_titulo := 'Pedido do cliente: ' || new.tipo;
  else
    v_tipo := 'apoio';               v_titulo := 'Novo pedido de apoio ou reclamação';
  end if;
  insert into notificacoes (para_plataforma, tipo, titulo, referencia_tabela, referencia_id)
    values (true, v_tipo, v_titulo, tg_table_name, new.id);
  return new;
end $$;


ALTER FUNCTION "private"."notificar_plataforma"() OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."ocorrencias" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "codigo" "text" DEFAULT "private"."codigo_elo"('ELO_OC'::"text") NOT NULL,
    "encomenda_id" "uuid" NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "tipo" "text" DEFAULT 'outro'::"text" NOT NULL,
    "gravidade" "text" DEFAULT 'media'::"text" NOT NULL,
    "estado" "text" DEFAULT 'aberta'::"text" NOT NULL,
    "descricao" "text" NOT NULL,
    "resolucao" "text",
    "responsavel_id" "uuid",
    "visivel_cliente" boolean DEFAULT false NOT NULL,
    "suspendeu" boolean DEFAULT false NOT NULL,
    "aberta_por" "uuid",
    "aberta_por_cliente" boolean DEFAULT false NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "encerrada_em" timestamp with time zone,
    CONSTRAINT "ocorrencias_descricao_check" CHECK ((("length"("descricao") >= 3) AND ("length"("descricao") <= 2000))),
    CONSTRAINT "ocorrencias_estado_check" CHECK (("estado" = ANY (ARRAY['aberta'::"text", 'em_resolucao'::"text", 'resolvida'::"text", 'encerrada'::"text"]))),
    CONSTRAINT "ocorrencias_gravidade_check" CHECK (("gravidade" = ANY (ARRAY['baixa'::"text", 'media'::"text", 'alta'::"text", 'critica'::"text"]))),
    CONSTRAINT "ocorrencias_resolucao_check" CHECK (("length"("resolucao") <= 2000)),
    CONSTRAINT "ocorrencias_tipo_check" CHECK (("tipo" = ANY (ARRAY['atraso'::"text", 'dano'::"text", 'perda'::"text", 'documentacao'::"text", 'alfandega'::"text", 'pagamento'::"text", 'endereco'::"text", 'outro'::"text"])))
);


ALTER TABLE "public"."ocorrencias" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."ocorrencia_avisar_cliente"("o" "public"."ocorrencias", "p_titulo" "text", "p_corpo" "text") RETURNS "void"
    LANGUAGE "sql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
  select e.cliente_id, 'ocorrencia', p_titulo, left(p_corpo, 400), 'encomendas', e.id from encomendas e where e.id = o.encomenda_id and e.cliente_id is not null
$$;


ALTER FUNCTION "private"."ocorrencia_avisar_cliente"("o" "public"."ocorrencias", "p_titulo" "text", "p_corpo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."ocorrencia_encomenda"("p_codigo" "text", OUT "v_enc" "public"."encomendas", OUT "v_cliente" boolean) RETURNS "record"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  select * into v_enc from encomendas e where e.codigo = p_codigo
    and (e.cliente_id = auth.uid() or (private.minha_empresa() is not null and e.empresa_id = private.minha_empresa()));
  if v_enc.id is null then raise exception 'Encomenda não encontrada.'; end if;
  v_cliente := v_enc.cliente_id = auth.uid() and private.minha_empresa() is distinct from v_enc.empresa_id;
end $$;


ALTER FUNCTION "private"."ocorrencia_encomenda"("p_codigo" "text", OUT "v_enc" "public"."encomendas", OUT "v_cliente" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."ocorrencia_gestor"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$ select private.papel_em(array['admin_empresa','operador','armazem','operador_terreno']) $$;


ALTER FUNCTION "private"."ocorrencia_gestor"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."papel_em"("p" "text"[]) RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select coalesce(private.meu_papel()::text = any (p), false) $$;


ALTER FUNCTION "private"."papel_em"("p" "text"[]) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."permissoes_validas"("p" "text"[]) RETURNS boolean
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO 'public'
    AS $$
  select p <@ array['view_assigned_jobs','update_assigned_jobs','capture_load','register_signature',
                    'create_incident','confirm_field_prepayment','delete_order_history']::text[] $$;


ALTER FUNCTION "private"."permissoes_validas"("p" "text"[]) OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tarifas" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "tarifa_pai_id" "uuid",
    "versao" integer DEFAULT 1 NOT NULL,
    "nome" "text" NOT NULL,
    "aplicacao" "public"."aplicacao_tarifa" DEFAULT 'carga'::"public"."aplicacao_tarifa" NOT NULL,
    "tipo_carga" "text",
    "metodo" "public"."metodo_cobranca" NOT NULL,
    "valor" numeric(14,4) NOT NULL,
    "moeda" character(3) DEFAULT 'EUR'::"bpchar" NOT NULL,
    "quantidade_minima" numeric(14,3) DEFAULT 0 NOT NULL,
    "preco_minimo" numeric(14,2) DEFAULT 0 NOT NULL,
    "transporte" "text",
    "origem" "text",
    "destino" "text",
    "validade_inicio" "date",
    "validade_fim" "date",
    "ativa" boolean DEFAULT true NOT NULL,
    "regras" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "notas" "text",
    "criado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "estado" "text" DEFAULT 'rascunho'::"text" NOT NULL,
    "limite_min" numeric,
    "limite_max" numeric,
    "preco_maximo" numeric,
    "submetida_em" timestamp with time zone,
    "decidida_em" timestamp with time zone,
    "decidida_por" "uuid",
    "motivo_decisao" "text",
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "tarifas_check" CHECK ((("validade_fim" IS NULL) OR ("validade_inicio" IS NULL) OR ("validade_fim" >= "validade_inicio"))),
    CONSTRAINT "tarifas_estado_valido" CHECK (("estado" = ANY (ARRAY['rascunho'::"text", 'pendente'::"text", 'alteracoes_pedidas'::"text", 'aprovada'::"text", 'rejeitada'::"text", 'suspensa'::"text", 'inativa'::"text", 'substituida'::"text"]))),
    CONSTRAINT "tarifas_limites_validos" CHECK (((("limite_min" IS NULL) OR ("limite_min" >= (0)::numeric)) AND (("limite_max" IS NULL) OR ("limite_min" IS NULL) OR ("limite_max" >= "limite_min")) AND (("preco_maximo" IS NULL) OR ("preco_maximo" >= COALESCE("preco_minimo", (0)::numeric))) AND ("valor" <= (10000000)::numeric))),
    CONSTRAINT "tarifas_valor_check" CHECK (("valor" >= (0)::numeric))
);


ALTER TABLE "public"."tarifas" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."preco_com_tarifa"("t" "public"."tarifas", "p_quantidade" integer, "p_peso_kg" numeric, "p_volume_m3" numeric) RETURNS numeric
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO 'public'
    AS $$ select round(greatest( case t.metodo when 'fixo'    then t.valor
      when 'peso'    then greatest(coalesce(p_peso_kg, 0), coalesce(p_volume_m3, 0)
                                   * coalesce(nullif((t.regras ->> 'volumetricFactor')::numeric, 0), 167)) * t.valor
      when 'unidade' then coalesce(p_quantidade, 0) * t.valor
      else                coalesce(p_volume_m3, 0) * t.valor end, t.preco_minimo), 2) $$;


ALTER FUNCTION "private"."preco_com_tarifa"("t" "public"."tarifas", "p_quantidade" integer, "p_peso_kg" numeric, "p_volume_m3" numeric) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."preco_congelado"("p_det" "jsonb", "p_preco" numeric, "p_moeda" "text", "p_tarifa" "uuid") RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select coalesce(p_det, jsonb_build_object('origem_tarifa', 'cotacao', 'preco_final', p_preco, 'moeda', p_moeda, 'tarifa_id', p_tarifa,
           'tarifa', (select to_jsonb(t) - 'criado_por' from tarifas t where t.id = p_tarifa))) || jsonb_build_object('congelado_em', now()) $$;


ALTER FUNCTION "private"."preco_congelado"("p_det" "jsonb", "p_preco" numeric, "p_moeda" "text", "p_tarifa" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."prestacao_minima"("p_total" numeric, "p_falta" numeric) RETURNS numeric
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO ''
    AS $$
  select least(round(coalesce(p_falta, 0), 2), greatest(10::numeric, round(coalesce(p_total, 0) * 0.25, 2)));
$$;


ALTER FUNCTION "private"."prestacao_minima"("p_total" numeric, "p_falta" numeric) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."proposta_marca_respondida"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$ begin
  update simulacoes set estado = 'respondida' where id = new.simulacao_id and estado = 'enviada'; return new;
end $$;


ALTER FUNCTION "private"."proposta_marca_respondida"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."proposta_protecao"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $_$
declare s simulacoes; custo numeric; preco numeric; d jsonb; pd jsonb;
begin
  select * into s from simulacoes where id = new.simulacao_id;
  d := coalesce(new.preco_detalhe, s.preco_detalhe, '{}');
  pd := coalesce(case when new.preco_detalhe ? 'prazo_dias' or new.preco_detalhe ? 'modalidade' then new.preco_detalhe end, s.preco_detalhe, '{}');
  if new.prazo_detalhe is null and (pd ? 'prazo_dias' or pd ? 'modalidade') then
    new.prazo_detalhe := jsonb_build_object('prazo_dias', pd -> 'prazo_dias', 'modalidade', pd -> 'modalidade', 'servicos_incluidos', pd -> 'servicos_incluidos', 'exclusoes', pd -> 'exclusoes');
  end if;
  if new.prazo_dias is null and (pd ->> 'prazo_dias') ~ '^\d+$' then new.prazo_dias := (pd ->> 'prazo_dias')::int; end if;
  if new.estado not in ('enviada', 'aceite') then return new; end if;
  custo := nullif(s.preco_detalhe ->> 'custo_total', '')::numeric;
  if custo is null then return new; end if;
  preco := coalesce(nullif(d ->> 'custo_total', '')::numeric, coalesce((d ->> 'preco_prestador')::numeric, new.preco) + coalesce((d ->> 'suplementos_total')::numeric, 0));
  if preco >= custo - 0.005 then return new; end if;
  if private.e_admin_plataforma() or (new.empresa_id = private.minha_empresa() and private.papel_em(array['admin_empresa'])) then
    insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, depois)
    values (new.empresa_id, auth.uid(), coalesce(private.meu_papel()::text, 'admin_plataforma'), 'preco_abaixo_custo', 'simulacoes', s.id::text,
            jsonb_build_object('preco', preco, 'custo_total', custo));
    return new;
  end if;
  if exists (select 1 from precos_autorizacoes a where a.simulacao_id = s.id and a.preco_minimo <= preco + 0.005 and a.created_at > now() - interval '7 days') then return new; end if;
  raise exception 'Este preço (% €) fica abaixo do custo total calculado (% €). Só o administrador da empresa ou a Elolog o podem autorizar.',
    private.valor_pt(preco), private.valor_pt(custo) using errcode = '42501';
end $_$;


ALTER FUNCTION "private"."proposta_protecao"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."proteger_preco_detalhe"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public'
    AS $$
begin
  if old.preco_detalhe is not null and new.preco_detalhe is distinct from old.preco_detalhe and not private.e_admin_plataforma() then
    raise exception 'O preço acordado não muda depois de aprovado.'; end if;
  return new;
end $$;


ALTER FUNCTION "private"."proteger_preco_detalhe"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."proteger_preco_encomenda"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public'
    AS $$ begin
  if new.preco_total is distinct from old.preco_total
     and not (private.papel_em(array['admin_empresa','financeiro']) or private.e_admin_plataforma()) then
    raise exception 'Só o administrador ou o financeiro podem alterar o preço.'; end if; return new; end $$;


ALTER FUNCTION "private"."proteger_preco_encomenda"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."proteger_tarifa_usada"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$ begin
  if (exists (select 1 from propostas p where p.tarifa_id = old.id)
      or exists (select 1 from simulacoes s where s.tarifa_estimada_id = old.id)) and (
       (new.aplicacao, new.metodo, new.valor, new.moeda, new.quantidade_minima, new.preco_minimo,
        new.origem, new.destino, new.tipo_carga, new.transporte, new.regras::text) is distinct from
       (old.aplicacao, old.metodo, old.valor, old.moeda, old.quantidade_minima, old.preco_minimo,
        old.origem, old.destino, old.tipo_carga, old.transporte, old.regras::text)) then
    raise exception 'Tarifa já utilizada: crie uma nova versão (a anterior fica inativa).'; end if;
  return new; end $$;


ALTER FUNCTION "private"."proteger_tarifa_usada"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."referencia_empresa"("p_nome" "text", "p_id" "uuid") RETURNS "text"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_base text; v_ref text; n int := 1;
begin
  v_base := upper(translate(coalesce(p_nome, ''), 'ÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑáàâãäéèêëíìîïóòôõöúùûüçñ', 'AAAAAEEEEIIIIOOOOOUUUUCNaaaaaeeeeiiiiooooouuuucn'));
  v_base := regexp_replace(v_base, '\m(LDA|LIMITADA|SA|S\.A|UNIPESSOAL|SOCIEDADE|COMPANHIA|CIA)\M', '', 'g');
  v_base := left(regexp_replace(v_base, '[^A-Z]', '', 'g'), 4);
  if length(v_base) < 3 then v_base := rpad(coalesce(nullif(v_base, ''), 'PRS'), 3, 'X'); end if;
  v_ref := v_base;
  while exists (select 1 from empresas where referencia = v_ref and id <> p_id) loop n := n + 1; v_ref := v_base || n; end loop;
  return v_ref;
end $$;


ALTER FUNCTION "private"."referencia_empresa"("p_nome" "text", "p_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."regras_manifesto"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if new.estado in ('confirmado','cancelado') and new.estado is distinct from old.estado
     and not (private.meu_papel() = 'admin_empresa' or private.e_admin_plataforma()) then
    raise exception 'Só o administrador da empresa pode confirmar ou cancelar manifestos.';
  end if;
  if old.estado in ('confirmado','em_transito','concluido') and (
       (new.numero, new.versao, new.origem, new.destino, new.numero_viagem, new.partida, new.chegada,
        new.transportador, new.total_unidades, new.total_peso_kg, new.total_volume_m3)
       is distinct from
       (old.numero, old.versao, old.origem, old.destino, old.numero_viagem, old.partida, old.chegada,
        old.transportador, old.total_unidades, old.total_peso_kg, old.total_volume_m3)) then
    raise exception 'Manifesto confirmado não se altera: crie uma nova versão.';
  end if;
  return new;
end $$;


ALTER FUNCTION "private"."regras_manifesto"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."rota_bate"("p_regra" "text", "p_pedido" "text") RETURNS boolean
    LANGUAGE "sql" STABLE
    SET "search_path" TO 'public', 'extensions'
    AS $$
  select coalesce(p_regra, '') = '' or strpos(private.norm(p_pedido), private.norm(p_regra)) > 0 or strpos(private.norm(p_regra), private.norm(p_pedido)) > 0 $$;


ALTER FUNCTION "private"."rota_bate"("p_regra" "text", "p_pedido" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."seguimento_estado_simulacao"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_email text;
begin
  if new.estado = 'convertida' and old.estado is distinct from 'convertida' then
    select email into v_email from auth.users where id = new.cliente_id;
    if coalesce(v_email, '') <> '' then
      insert into seguimento_simulacoes (simulacao_id, user_id, email, fluxo, passo, proximo_envio, estado, motivo)
        values (new.id, new.cliente_id, v_email, 'boas_vindas', 0, now(), 'ativo', null)
      on conflict (simulacao_id) do update set fluxo = 'boas_vindas', passo = 0, proximo_envio = now(), estado = 'ativo',
        motivo = case when seguimento_simulacoes.fluxo = 'nutricao' then 'aprovou a cotação: saiu da nutrição' else seguimento_simulacoes.motivo end,
        updated_at = now();
    end if;
  elsif new.estado = 'cancelada' and old.estado is distinct from 'cancelada' then
    update seguimento_simulacoes set estado = 'saiu', motivo = 'simulação cancelada', updated_at = now()
     where simulacao_id = new.id and fluxo = 'nutricao' and estado = 'ativo';
  end if;
  return new;
end $$;


ALTER FUNCTION "private"."seguimento_estado_simulacao"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."sessao_reforcada"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select coalesce(auth.jwt() ->> 'aal', '') = 'aal2' or exists (select 1 from sessoes_reserva s
    where s.session_id::text = auth.jwt() ->> 'session_id' and s.user_id = auth.uid() and s.valida_ate > now()) $$;


ALTER FUNCTION "private"."sessao_reforcada"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."set_updated_at"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public'
    AS $$
begin new.updated_at := now(); return new; end $$;


ALTER FUNCTION "private"."set_updated_at"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."suplemento_guarda"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  new.updated_at := now();
  if auth.uid() is not null and not private.e_admin_plataforma() then
    if new.empresa_id is null then raise exception 'Os suplementos gerais são da administração Elolog.' using errcode = '42501'; end if;
    if tg_op = 'INSERT' then new.estado := case when new.estado = 'inativo' then 'inativo' else 'aprovado' end; new.motivo_decisao := null;
    else
      new.motivo_decisao := old.motivo_decisao;
      if new.estado = 'pendente' then new.estado := 'aprovado'; end if;
      if new.estado is distinct from old.estado and (old.estado = 'suspenso' or new.estado not in ('aprovado', 'inativo')) then
        raise exception 'Este suplemento foi suspenso pela Elolog: só a Elolog o pode reativar.' using errcode = '42501'; end if;
    end if;
  end if;
  return new;
end $$;


ALTER FUNCTION "private"."suplemento_guarda"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."suplementos_calc"("p_empresa" "uuid", "p_servico" "text", "p_tipo_carga" "text", "p_km" numeric, "p_base" numeric) RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
  select private.suplementos_calc_d(p_empresa, p_servico, p_tipo_carga, p_km, p_base, null, null) $$;


ALTER FUNCTION "private"."suplementos_calc"("p_empresa" "uuid", "p_servico" "text", "p_tipo_carga" "text", "p_km" numeric, "p_base" numeric) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."suplementos_calc_d"("p_empresa" "uuid", "p_servico" "text", "p_tipo_carga" "text", "p_km" numeric, "p_base" numeric, "peso" numeric, "vol" numeric) RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
declare r record; itens jsonb := '[]'; total numeric := 0; m numeric; tem_recolha boolean := false; vei jsonb;
begin
  if coalesce(p_km, 0) > 0 then
    vei := private.veiculo_escolhido(p_empresa, p_servico, peso, vol, p_km);
    if vei is not null then tem_recolha := true; total := (vei ->> 'montante')::numeric; itens := jsonb_build_array(vei); end if;
  end if;
  for r in select distinct on (s.chave, case when s.chave = 'outro' then s.id end) s.* from tarifa_suplementos s
            where s.estado = 'aprovado' and (s.empresa_id = p_empresa or s.empresa_id is null)
              and (s.validade_inicio is null or s.validade_inicio <= current_date) and (s.validade_fim is null or s.validade_fim >= current_date)
              and (coalesce(s.servico, '') = '' or coalesce(p_servico, '') = '' or private.norm(s.servico) = private.norm(p_servico))
              and (coalesce(s.tipo_carga, '') = '' or coalesce(p_tipo_carga, '') = '' or strpos(private.norm(p_tipo_carga), private.norm(s.tipo_carga)) > 0)
            order by s.chave, case when s.chave = 'outro' then s.id end, (s.empresa_id is null), s.updated_at desc loop
    if r.chave = 'recolha_km' then
      if coalesce(p_km, 0) <= 0 or vei is not null then continue; end if; tem_recolha := true;
    elsif not r.automatico then continue; end if;
    m := round(case r.tipo when 'fixo' then r.valor when 'percentual' then p_base * r.valor / 100 else coalesce(p_km, 0) * r.valor end, 2);
    total := total + m;
    itens := itens || jsonb_build_object('id', r.id, 'nome', r.nome, 'chave', r.chave, 'tipo', r.tipo, 'valor', r.valor, 'montante', m, 'origem', case when r.empresa_id is null then 'elolog' else 'prestador' end);
  end loop;
  if coalesce(p_km, 0) > 0 and not tem_recolha then
    m := round(p_km * private.custo_recolha_por_km(), 2); total := total + m;
    itens := itens || jsonb_build_object('nome', 'Recolha na morada', 'chave', 'recolha_km', 'tipo', 'por_km', 'valor', private.custo_recolha_por_km(), 'montante', m, 'origem', 'elolog');
  end if;
  return jsonb_build_object('total', total, 'itens', itens);
end $$;


ALTER FUNCTION "private"."suplementos_calc_d"("p_empresa" "uuid", "p_servico" "text", "p_tipo_carga" "text", "p_km" numeric, "p_base" numeric, "peso" numeric, "vol" numeric) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."tarifa_aplicavel"("p_empresa" "uuid", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "p_transporte" "text" DEFAULT NULL::"text") RETURNS "public"."tarifas"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$ select t.*
    from tarifas t where t.empresa_id = p_empresa and t.ativa and t.aplicacao = 'carga'
     and (t.validade_inicio is null or t.validade_inicio <= current_date)
     and (t.validade_fim    is null or t.validade_fim    >= current_date) and (coalesce(t.origem, '') = ''
          or strpos(private.norm(p_origem), private.norm(t.origem)) > 0
          or strpos(private.norm(t.origem), private.norm(p_origem)) > 0) and (coalesce(t.destino, '') = ''
          or strpos(private.norm(p_destino), private.norm(t.destino)) > 0
          or strpos(private.norm(t.destino), private.norm(p_destino)) > 0)
     and (coalesce(t.transporte, '') = '' or coalesce(p_transporte, '') = ''
          or private.norm(t.transporte) = private.norm(p_transporte))
     and (coalesce(t.tipo_carga, '') = '' or coalesce(p_tipo_carga, '') = ''
          or strpos(private.norm(p_tipo_carga), private.norm(t.tipo_carga)) > 0)
   order by ((coalesce(t.origem, '')     <> '')::int + (coalesce(t.destino, '')    <> '')::int
           + (coalesce(t.tipo_carga, '') <> '')::int) desc, t.versao desc, t.created_at desc limit 1 $$;


ALTER FUNCTION "private"."tarifa_aplicavel"("p_empresa" "uuid", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "p_transporte" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."tarifa_compativel"("p_metodo" "public"."metodo_cobranca", "p_regras" "jsonb", "p_min" numeric, "p_max" numeric, "q" integer, "peso" numeric, "vol" numeric) RETURNS boolean
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO 'public'
    AS $$
  select m > 0 and (p_min is null or m >= p_min) and (p_max is null or m <= p_max)
    from (select private.tarifa_medida(p_metodo, p_regras, q, peso, vol) m) x $$;


ALTER FUNCTION "private"."tarifa_compativel"("p_metodo" "public"."metodo_cobranca", "p_regras" "jsonb", "p_min" numeric, "p_max" numeric, "q" integer, "peso" numeric, "vol" numeric) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."tarifa_escolhida"("p_empresa" "uuid", "p_servico" "text", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "q" integer, "peso" numeric, "vol" numeric) RETURNS "public"."tarifas"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
  select * from private.tarifa_escolhida_d(p_empresa, p_servico, p_origem, p_destino, p_tipo_carga, q, peso, vol, null) $$;


ALTER FUNCTION "private"."tarifa_escolhida"("p_empresa" "uuid", "p_servico" "text", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "q" integer, "peso" numeric, "vol" numeric) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."tarifa_escolhida_d"("p_empresa" "uuid", "p_servico" "text", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "q" integer, "peso" numeric, "vol" numeric, "p_descricao" "text") RETURNS "public"."tarifas"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
  select t.* from tarifas t
   where t.empresa_id = p_empresa and t.estado = 'aprovada' and t.aplicacao = 'carga'
     and (t.validade_inicio is null or t.validade_inicio <= current_date) and (t.validade_fim is null or t.validade_fim >= current_date)
     and private.rota_bate(t.origem, p_origem) and private.rota_bate(t.destino, p_destino)
     and (coalesce(t.transporte, '') = '' or coalesce(p_servico, '') = '' or private.norm(t.transporte) = private.norm(p_servico))
     and (coalesce(t.tipo_carga, '') = '' or coalesce(p_tipo_carga, '') = '' or strpos(private.norm(p_tipo_carga), private.norm(t.tipo_carga)) > 0)
     and (coalesce(t.regras ->> 'so_descricao', '') <> 'true' or private.descricao_bate(p_descricao, t.nome, t.regras))
     and private.tarifa_compativel(t.metodo, t.regras, t.limite_min, t.limite_max, q, peso, vol)
   order by private.descricao_bate(p_descricao, t.nome, t.regras) desc,
            ((coalesce(t.origem, '') <> '')::int + (coalesce(t.destino, '') <> '')::int + (coalesce(t.tipo_carga, '') <> '')::int + (coalesce(t.transporte, '') <> '')::int) desc,
            t.versao desc, t.created_at desc limit 1 $$;


ALTER FUNCTION "private"."tarifa_escolhida_d"("p_empresa" "uuid", "p_servico" "text", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "q" integer, "peso" numeric, "vol" numeric, "p_descricao" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."tarifa_geral_codigo"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public'
    AS $$
begin
  new.updated_at := now();
  if new.codigo is null then new.codigo := 'TG-' || lpad(nextval('public.tarifas_gerais_seq')::text, 4, '0'); end if;
  if tg_op = 'UPDATE' and old.estado = 'substituida' and new.estado <> 'substituida' then raise exception 'Esta versão já foi substituída.'; end if;
  if tg_op = 'UPDATE' and old.estado = 'ativa' and (new.metodo, new.valor, new.moeda, new.preco_minimo, new.preco_maximo, new.limite_min, new.limite_max, new.origem, new.destino,
      new.tipo_carga, new.servico, new.regras::text, new.validade_inicio, new.validade_fim, new.prestadores, new.uso) is distinct from
     (old.metodo, old.valor, old.moeda, old.preco_minimo, old.preco_maximo, old.limite_min, old.limite_max, old.origem, old.destino,
      old.tipo_carga, old.servico, old.regras::text, old.validade_inicio, old.validade_fim, old.prestadores, old.uso) then
    if coalesce(trim(new.motivo_alteracao), '') = '' or new.motivo_alteracao is not distinct from old.motivo_alteracao then
      raise exception 'Indique o motivo da alteração: fica no histórico.'; end if;
    new.versao := old.versao + 1;
  end if;
  return new;
end $$;


ALTER FUNCTION "private"."tarifa_geral_codigo"() OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tarifas_gerais" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "codigo" "text",
    "nome" "text" NOT NULL,
    "uso" "text" DEFAULT 'referencia'::"text" NOT NULL,
    "servico" "text",
    "tipo_carga" "text",
    "metodo" "public"."metodo_cobranca" NOT NULL,
    "valor" numeric NOT NULL,
    "moeda" character(3) DEFAULT 'EUR'::"bpchar" NOT NULL,
    "preco_minimo" numeric DEFAULT 0 NOT NULL,
    "preco_maximo" numeric,
    "limite_min" numeric,
    "limite_max" numeric,
    "regras" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "origem" "text",
    "destino" "text",
    "condicoes" "text",
    "prestadores" "uuid"[] DEFAULT '{}'::"uuid"[] NOT NULL,
    "validade_inicio" "date",
    "validade_fim" "date",
    "estado" "text" DEFAULT 'rascunho'::"text" NOT NULL,
    "versao" integer DEFAULT 1 NOT NULL,
    "tarifa_pai_id" "uuid",
    "motivo_alteracao" "text",
    "criado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "tarifas_gerais_check" CHECK ((("validade_fim" IS NULL) OR ("validade_inicio" IS NULL) OR ("validade_fim" >= "validade_inicio"))),
    CONSTRAINT "tarifas_gerais_check1" CHECK (((("limite_max" IS NULL) OR ("limite_min" IS NULL) OR ("limite_max" >= "limite_min")) AND (("preco_maximo" IS NULL) OR ("preco_maximo" >= "preco_minimo")))),
    CONSTRAINT "tarifas_gerais_estado_check" CHECK (("estado" = ANY (ARRAY['rascunho'::"text", 'ativa'::"text", 'suspensa'::"text", 'inativa'::"text", 'substituida'::"text"]))),
    CONSTRAINT "tarifas_gerais_uso_check" CHECK (("uso" = ANY (ARRAY['referencia'::"text", 'comercial'::"text"]))),
    CONSTRAINT "tarifas_gerais_valor_check" CHECK ((("valor" >= (0)::numeric) AND ("valor" <= (10000000)::numeric)))
);


ALTER TABLE "public"."tarifas_gerais" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."tarifa_geral_escolhida"("p_empresa" "uuid", "p_servico" "text", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "q" integer, "peso" numeric, "vol" numeric) RETURNS "public"."tarifas_gerais"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
  select * from private.tarifa_geral_escolhida_d(p_empresa, p_servico, p_origem, p_destino, p_tipo_carga, q, peso, vol, null) $$;


ALTER FUNCTION "private"."tarifa_geral_escolhida"("p_empresa" "uuid", "p_servico" "text", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "q" integer, "peso" numeric, "vol" numeric) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."tarifa_geral_escolhida_d"("p_empresa" "uuid", "p_servico" "text", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "q" integer, "peso" numeric, "vol" numeric, "p_descricao" "text") RETURNS "public"."tarifas_gerais"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
  select g.* from tarifas_gerais g
   where g.uso = 'comercial' and g.estado = 'ativa' and p_empresa = any (g.prestadores)
     and (g.validade_inicio is null or g.validade_inicio <= current_date) and (g.validade_fim is null or g.validade_fim >= current_date)
     and private.rota_bate(g.origem, p_origem) and private.rota_bate(g.destino, p_destino)
     and (coalesce(g.servico, '') = '' or coalesce(p_servico, '') = '' or private.norm(g.servico) = private.norm(p_servico))
     and (coalesce(g.tipo_carga, '') = '' or coalesce(p_tipo_carga, '') = '' or strpos(private.norm(p_tipo_carga), private.norm(g.tipo_carga)) > 0)
     and (coalesce(g.regras ->> 'so_descricao', '') <> 'true' or private.descricao_bate(p_descricao, g.nome, g.regras))
     and private.tarifa_compativel(g.metodo, g.regras, g.limite_min, g.limite_max, q, peso, vol)
   order by private.descricao_bate(p_descricao, g.nome, g.regras) desc,
            ((coalesce(g.origem, '') <> '')::int + (coalesce(g.destino, '') <> '')::int + (coalesce(g.tipo_carga, '') <> '')::int) desc, g.versao desc limit 1 $$;


ALTER FUNCTION "private"."tarifa_geral_escolhida_d"("p_empresa" "uuid", "p_servico" "text", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "q" integer, "peso" numeric, "vol" numeric, "p_descricao" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."tarifa_guarda"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare confiavel boolean := auth.uid() is null; admin boolean := confiavel or private.e_admin_plataforma();
begin
  new.updated_at := now();
  if tg_op = 'INSERT' then
    if confiavel and new.estado = 'rascunho' and new.decidida_em is null then new.estado := case when new.ativa then 'aprovada' else 'inativa' end; end if;
    if not admin then
      if new.estado not in ('rascunho', 'inativa') then new.estado := 'aprovada'; end if;
      new.decidida_em := null; new.decidida_por := null; new.motivo_decisao := null;
    end if;
  else
    if not admin then
      new.decidida_em := old.decidida_em; new.decidida_por := old.decidida_por; new.motivo_decisao := old.motivo_decisao;
      if new.estado = 'pendente' then new.estado := 'aprovada'; end if;
      if new.estado is distinct from old.estado and (old.estado = 'suspensa' or new.estado in ('suspensa', 'rejeitada', 'alteracoes_pedidas')) then
        raise exception 'Esta tarifa foi suspensa pela Elolog: só a Elolog a pode reativar.' using errcode = '42501';
      end if;
      if old.estado in ('aprovada', 'suspensa', 'substituida', 'inativa') and
         (new.aplicacao, new.metodo, new.valor, new.moeda, new.quantidade_minima, new.preco_minimo, new.preco_maximo, new.limite_min, new.limite_max,
          new.origem, new.destino, new.tipo_carga, new.transporte, new.regras::text, new.validade_inicio, new.validade_fim) is distinct from
         (old.aplicacao, old.metodo, old.valor, old.moeda, old.quantidade_minima, old.preco_minimo, old.preco_maximo, old.limite_min, old.limite_max,
          old.origem, old.destino, old.tipo_carga, old.transporte, old.regras::text, old.validade_inicio, old.validade_fim) then
        raise exception 'Uma tarifa em vigor não muda de preço nem de condições: guarde uma nova versão (as encomendas já aceites mantêm o preço).';
      end if;
    end if;
  end if;
  new.ativa := new.estado = 'aprovada';
  return new;
end $$;


ALTER FUNCTION "private"."tarifa_guarda"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."tarifa_medida"("p_metodo" "public"."metodo_cobranca", "p_regras" "jsonb", "q" integer, "peso" numeric, "vol" numeric) RETURNS numeric
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO 'public'
    AS $$
  select case p_metodo when 'fixo' then 1
    when 'peso' then greatest(coalesce(peso, 0), coalesce(vol, 0) * coalesce(nullif((p_regras ->> 'volumetricFactor')::numeric, 0), 167))
    when 'unidade' then coalesce(q, 0)::numeric else coalesce(vol, 0) end $$;


ALTER FUNCTION "private"."tarifa_medida"("p_metodo" "public"."metodo_cobranca", "p_regras" "jsonb", "q" integer, "peso" numeric, "vol" numeric) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."tarifa_preco"("p_metodo" "public"."metodo_cobranca", "p_valor" numeric, "p_min" numeric, "p_max" numeric, "p_regras" "jsonb", "q" integer, "peso" numeric, "vol" numeric) RETURNS numeric
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO 'public'
    AS $$
  select round(least(greatest(case p_metodo when 'fixo' then p_valor else private.tarifa_medida(p_metodo, p_regras, q, peso, vol) * p_valor end, coalesce(p_min, 0)),
                     coalesce(p_max, 'infinity'::numeric)), 2) $$;


ALTER FUNCTION "private"."tarifa_preco"("p_metodo" "public"."metodo_cobranca", "p_valor" numeric, "p_min" numeric, "p_max" numeric, "p_regras" "jsonb", "q" integer, "peso" numeric, "vol" numeric) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."tarifa_registo"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare a jsonb := case when tg_op = 'UPDATE' then to_jsonb(old) - 'updated_at' else null end; d jsonb := to_jsonb(new) - 'updated_at';
        so text; sn text; nome text;
begin
  if a is not null and a = d then return new; end if;
  so := coalesce(a ->> 'estado', case when a ? 'ativa' then case when (a ->> 'ativa')::boolean then 'ativa' else 'inativa' end end);
  sn := coalesce(d ->> 'estado', case when d ? 'ativa' then case when (d ->> 'ativa')::boolean then 'ativa' else 'inativa' end end);
  select coalesce((select f.nome from funcionarios f where f.id = auth.uid()), (select ap.nome from administradores_plataforma ap where ap.user_id = auth.uid()),
                  (select u.email from auth.users u where u.id = auth.uid()), 'Sistema') into nome;
  insert into tarifas_historico (entidade, registo_id, empresa_id, versao, estado_anterior, estado_novo, antes, depois, motivo, user_id, user_nome)
  values (tg_table_name, new.id, nullif(d ->> 'empresa_id', '')::uuid, nullif(d ->> 'versao', '')::int, so, sn, a, d,
          coalesce(case when a is null or a ->> 'motivo_alteracao' is distinct from d ->> 'motivo_alteracao' then d ->> 'motivo_alteracao' end, nullif(current_setting('elolog.motivo', true), '')), auth.uid(), nome);
  return new;
end $$;


ALTER FUNCTION "private"."tarifa_registo"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."tarifa_registo_eliminada"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare nome text;
begin
  select coalesce((select f.nome from funcionarios f where f.id = auth.uid()), (select ap.nome from administradores_plataforma ap where ap.user_id = auth.uid()), 'Sistema') into nome;
  insert into tarifas_historico (entidade, registo_id, empresa_id, versao, estado_anterior, estado_novo, antes, depois, motivo, user_id, user_nome)
  values (tg_table_name, old.id, old.empresa_id, old.versao, old.estado, 'eliminada', to_jsonb(old), null,
          coalesce(nullif(current_setting('elolog.motivo', true), ''), 'Eliminada'), auth.uid(), nome);
  return old;
end $$;


ALTER FUNCTION "private"."tarifa_registo_eliminada"() OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tarifas_viaturas" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "empresa_id" "uuid",
    "tarifa_pai_id" "uuid",
    "versao" integer DEFAULT 1 NOT NULL,
    "nome" "text" NOT NULL,
    "metodo" "text" NOT NULL,
    "categoria" "text",
    "marca" "text",
    "modelo" "text",
    "contentor" "text",
    "preco" numeric,
    "preco_m3" numeric,
    "preco_minimo" numeric DEFAULT 0 NOT NULL,
    "preco_maximo" numeric,
    "comprimento_max" numeric,
    "largura_max" numeric,
    "altura_max" numeric,
    "origem" "text",
    "destino" "text",
    "moeda" "text" DEFAULT 'EUR'::"text" NOT NULL,
    "seguro_pct" numeric DEFAULT 0 NOT NULL,
    "seguro_minimo" numeric DEFAULT 0 NOT NULL,
    "inoperacional_tipo" "text" DEFAULT 'fixo'::"text" NOT NULL,
    "inoperacional_valor" numeric DEFAULT 0 NOT NULL,
    "taxas" "jsonb" DEFAULT '[]'::"jsonb" NOT NULL,
    "custo_operacional" numeric DEFAULT 0 NOT NULL,
    "prazo_dias" integer,
    "modalidade" "text",
    "servicos_incluidos" "text"[] DEFAULT '{}'::"text"[] NOT NULL,
    "exclusoes" "text"[] DEFAULT '{}'::"text"[] NOT NULL,
    "estado" "text" DEFAULT 'aprovada'::"text" NOT NULL,
    "validade_inicio" "date",
    "validade_fim" "date",
    "motivo_alteracao" "text",
    "motivo_decisao" "text",
    "criado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "tarifas_viaturas_altura_max_check" CHECK ((("altura_max" IS NULL) OR ("altura_max" > (0)::numeric))),
    CONSTRAINT "tarifas_viaturas_categoria_check" CHECK (("categoria" = ANY (ARRAY['mota'::"text", 'ligeiro'::"text", 'suv'::"text", 'carrinha'::"text", 'pesado'::"text", 'outro'::"text"]))),
    CONSTRAINT "tarifas_viaturas_comprimento_max_check" CHECK ((("comprimento_max" IS NULL) OR ("comprimento_max" > (0)::numeric))),
    CONSTRAINT "tarifas_viaturas_contentor_check" CHECK (("contentor" = ANY (ARRAY['20'::"text", '40'::"text", '40hc'::"text", 'partilhado'::"text"]))),
    CONSTRAINT "tarifas_viaturas_custo_operacional_check" CHECK (("custo_operacional" >= (0)::numeric)),
    CONSTRAINT "tarifas_viaturas_estado_check" CHECK (("estado" = ANY (ARRAY['rascunho'::"text", 'aprovada'::"text", 'suspensa'::"text", 'inativa'::"text", 'substituida'::"text"]))),
    CONSTRAINT "tarifas_viaturas_inoperacional_tipo_check" CHECK (("inoperacional_tipo" = ANY (ARRAY['fixo'::"text", 'percentual'::"text"]))),
    CONSTRAINT "tarifas_viaturas_inoperacional_valor_check" CHECK (("inoperacional_valor" >= (0)::numeric)),
    CONSTRAINT "tarifas_viaturas_largura_max_check" CHECK ((("largura_max" IS NULL) OR ("largura_max" > (0)::numeric))),
    CONSTRAINT "tarifas_viaturas_listas" CHECK ((("cardinality"("servicos_incluidos") <= 20) AND ("cardinality"("exclusoes") <= 20))),
    CONSTRAINT "tarifas_viaturas_marca_check" CHECK ((("marca" IS NULL) OR ("length"("marca") <= 60))),
    CONSTRAINT "tarifas_viaturas_maximo" CHECK ((("preco_maximo" IS NULL) OR ("preco_maximo" >= "preco_minimo"))),
    CONSTRAINT "tarifas_viaturas_metodo" CHECK (
CASE "metodo"
    WHEN 'categoria'::"text" THEN (("categoria" IS NOT NULL) AND ("preco" IS NOT NULL))
    WHEN 'marca_modelo'::"text" THEN (("marca" IS NOT NULL) AND ("preco" IS NOT NULL))
    WHEN 'volume_m3'::"text" THEN ("preco_m3" IS NOT NULL)
    WHEN 'dimensoes'::"text" THEN ("preco_m3" IS NOT NULL)
    WHEN 'contentor'::"text" THEN (("contentor" IS NOT NULL) AND ("preco" IS NOT NULL))
    ELSE true
END),
    CONSTRAINT "tarifas_viaturas_metodo_check" CHECK (("metodo" = ANY (ARRAY['categoria'::"text", 'marca_modelo'::"text", 'volume_m3'::"text", 'dimensoes'::"text", 'contentor'::"text", 'cotacao'::"text"]))),
    CONSTRAINT "tarifas_viaturas_modalidade_check" CHECK ((("modalidade" IS NULL) OR ("length"("modalidade") <= 60))),
    CONSTRAINT "tarifas_viaturas_modelo_check" CHECK ((("modelo" IS NULL) OR ("length"("modelo") <= 60))),
    CONSTRAINT "tarifas_viaturas_moeda_check" CHECK (("moeda" ~ '^[A-Z]{3}$'::"text")),
    CONSTRAINT "tarifas_viaturas_nome_check" CHECK ((("length"(TRIM(BOTH FROM "nome")) >= 1) AND ("length"(TRIM(BOTH FROM "nome")) <= 120))),
    CONSTRAINT "tarifas_viaturas_prazo_dias_check" CHECK ((("prazo_dias" IS NULL) OR (("prazo_dias" >= 1) AND ("prazo_dias" <= 365)))),
    CONSTRAINT "tarifas_viaturas_preco_check" CHECK ((("preco" IS NULL) OR (("preco" >= (0)::numeric) AND ("preco" <= (1000000)::numeric)))),
    CONSTRAINT "tarifas_viaturas_preco_m3_check" CHECK ((("preco_m3" IS NULL) OR (("preco_m3" >= (0)::numeric) AND ("preco_m3" <= (100000)::numeric)))),
    CONSTRAINT "tarifas_viaturas_preco_maximo_check" CHECK ((("preco_maximo" IS NULL) OR ("preco_maximo" > (0)::numeric))),
    CONSTRAINT "tarifas_viaturas_preco_minimo_check" CHECK ((("preco_minimo" >= (0)::numeric) AND ("preco_minimo" <= (1000000)::numeric))),
    CONSTRAINT "tarifas_viaturas_seguro_minimo_check" CHECK (("seguro_minimo" >= (0)::numeric)),
    CONSTRAINT "tarifas_viaturas_seguro_pct_check" CHECK ((("seguro_pct" >= (0)::numeric) AND ("seguro_pct" <= (20)::numeric))),
    CONSTRAINT "tarifas_viaturas_taxas_check" CHECK ((("jsonb_typeof"("taxas") = 'array'::"text") AND ("jsonb_array_length"("taxas") <= 20))),
    CONSTRAINT "tarifas_viaturas_validade" CHECK ((("validade_fim" IS NULL) OR ("validade_inicio" IS NULL) OR ("validade_fim" >= "validade_inicio")))
);


ALTER TABLE "public"."tarifas_viaturas" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."tarifa_viatura_escolhida"("p_empresa" "uuid", "p_origem" "text", "p_destino" "text", "v" "jsonb") RETURNS "public"."tarifas_viaturas"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
  select t.* from tarifas_viaturas t
   where t.estado = 'aprovada' and (t.empresa_id = p_empresa or t.empresa_id is null)
     and (t.validade_inicio is null or t.validade_inicio <= current_date) and (t.validade_fim is null or t.validade_fim >= current_date)
     and private.rota_bate(t.origem, p_origem) and private.rota_bate(t.destino, p_destino)
     and case t.metodo
           when 'marca_modelo' then private.norm(t.marca) = private.norm(v ->> 'marca') and (t.modelo is null or private.norm(t.modelo) = private.norm(v ->> 'modelo'))
           when 'categoria' then t.categoria = v ->> 'categoria'
           when 'contentor' then coalesce(v ->> 'contentor', '') in ('', t.contentor)
           when 'cotacao' then t.categoria is null or t.categoria = v ->> 'categoria'
           else true end
   order by (t.empresa_id is null),
            case t.metodo when 'marca_modelo' then case when t.modelo is null then 2 else 1 end when 'categoria' then 3 when 'dimensoes' then 4
                          when 'volume_m3' then 5 when 'contentor' then case when v ->> 'contentor' = t.contentor then 3 else 6 end else 7 end,
            t.updated_at desc
   limit 1 $$;


ALTER FUNCTION "private"."tarifa_viatura_escolhida"("p_empresa" "uuid", "p_origem" "text", "p_destino" "text", "v" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."tem_permissao"("p" "text") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select coalesce((select p = any (f.permissoes) from funcionarios f
                    where f.id = auth.uid() and f.ativo), false) $$;


ALTER FUNCTION "private"."tem_permissao"("p" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."tipo_envia_email"("p_tipo" "text") RETURNS boolean
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO 'public'
    AS $$
  select p_tipo in ('novo_prestador', 'pedido_subscricao', 'pedido_cliente', 'apoio', 'nova_simulacao', 'empresa_aprovada',
    'empresa_recusada', 'pagamento_confirmado', 'simulacao_aceite', 'simulacao_recusada', 'estado_encomenda', 'fatura_emitida',
    'pagamento_recebido', 'alerta_seguranca') $$;


ALTER FUNCTION "private"."tipo_envia_email"("p_tipo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."tipos_ficheiro"() RETURNS "jsonb"
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO 'public'
    AS $$ select '{
  "application/pdf":["pdf"], "image/jpeg":["jpg","jpeg"], "image/png":["png"], "image/webp":["webp"],
  "application/msword":["doc"], "application/vnd.ms-excel":["xls"],
  "application/vnd.openxmlformats-officedocument.wordprocessingml.document":["docx"],
  "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet":["xlsx"]}'::jsonb $$;


ALTER FUNCTION "private"."tipos_ficheiro"() OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."trabalhos_terreno" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "encomenda_id" "uuid" NOT NULL,
    "tipo" "public"."tipo_trabalho" NOT NULL,
    "operador_id" "uuid",
    "veiculo_id" "uuid",
    "data" "date",
    "estado" "public"."estado_trabalho" DEFAULT 'planeada'::"public"."estado_trabalho" NOT NULL,
    "notas" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."trabalhos_terreno" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."trabalho_meu"("p_trabalho" "uuid") RETURNS "public"."trabalhos_terreno"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare t trabalhos_terreno;
begin
  select * into t from trabalhos_terreno where id = p_trabalho;
  if not found or t.empresa_id is distinct from private.minha_empresa()
     or not (t.operador_id = auth.uid() or private.papel_em(array['admin_empresa', 'operador'])) then
    raise exception 'Este serviço não está atribuído a si.' using errcode = '42501'; end if;
  return t;
end $$;


ALTER FUNCTION "private"."trabalho_meu"("p_trabalho" "uuid") OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."funcionarios" (
    "id" "uuid" NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "nome" "text" NOT NULL,
    "email" "text" NOT NULL,
    "papel" "public"."papel_funcionario" NOT NULL,
    "ativo" boolean DEFAULT true NOT NULL,
    "numero_interno" "text",
    "veiculo_habitual" "text",
    "permissoes" "text"[] DEFAULT '{}'::"text"[] NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "telefone" "text",
    "licenca_conducao" "text",
    "areas_negadas" "text"[] DEFAULT '{}'::"text"[] NOT NULL,
    "areas_concedidas" "text"[] DEFAULT '{}'::"text"[] NOT NULL,
    CONSTRAINT "funcionarios_areas_validas" CHECK (("private"."areas_validas"("areas_negadas") AND "private"."areas_validas"("areas_concedidas")))
);


ALTER TABLE "public"."funcionarios" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."validar_alteracao_acesso"("p_empresa" "uuid", "p_alvo" "uuid", "p_autor" "uuid", "p_remove_admin" boolean) RETURNS "public"."funcionarios"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_f funcionarios; begin
  select * into v_f from funcionarios where id = p_alvo and empresa_id = p_empresa for update;
  if not found then raise exception 'Funcionário não encontrado nesta empresa.'; end if;
  if p_remove_admin then
    if p_alvo = p_autor then raise exception 'Não pode retirar o seu próprio acesso de administrador.'; end if;
    if v_f.papel = 'admin_empresa' and v_f.ativo and not exists ( select 1 from funcionarios o
          where o.empresa_id = p_empresa and o.id <> p_alvo and o.papel = 'admin_empresa' and o.ativo) then
      raise exception 'A empresa tem de manter pelo menos um administrador ativo.'; end if; end if;
  return v_f; end $$;


ALTER FUNCTION "private"."validar_alteracao_acesso"("p_empresa" "uuid", "p_alvo" "uuid", "p_autor" "uuid", "p_remove_admin" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."valor_pt"("p" numeric) RETURNS "text"
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO 'public'
    AS $$
  select replace(replace(replace(to_char(coalesce(p, 0), 'FM999G999G990D00'), ',', '#'), '.', ','), '#', ' ') $$;


ALTER FUNCTION "private"."valor_pt"("p" numeric) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."ve_ticket"("p_ticket" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$ select exists (select 1 from tickets t
                  where t.id = p_ticket and (t.cliente_id = auth.uid()
                         or (t.empresa_id is not null and t.empresa_id = private.minha_empresa())
                         or private.e_admin_plataforma())) $$;


ALTER FUNCTION "private"."ve_ticket"("p_ticket" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."veiculo_aviso"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if tg_op = 'INSERT' and new.empresa_id is not null then
    insert into notificacoes (para_plataforma, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (true, 'veiculo_publicado', 'Um prestador publicou uma tarifa de veículo',
            coalesce((select nome from empresas where id = new.empresa_id), 'Um prestador') || ' publicou «' || new.nome || '».', 'tarifas_veiculos', new.id);
  end if;
  return new;
end $$;


ALTER FUNCTION "private"."veiculo_aviso"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."veiculo_escolhido"("p_empresa" "uuid", "p_servico" "text", "peso" numeric, "vol" numeric, "km" numeric) RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
  select jsonb_build_object('id', v.id, 'nome', v.nome, 'chave', 'recolha_km', 'tipo', 'veiculo', 'veiculo', v.veiculo, 'valor', v.preco_km,
           'montante', round(greatest(v.preco_minimo, v.preco_saida + coalesce(km, 0) * v.preco_km), 2), 'origem', case when v.empresa_id is null then 'elolog' else 'prestador' end, 'versao', v.versao)
    from tarifas_veiculos v
   where v.estado = 'aprovado' and (v.empresa_id = p_empresa or v.empresa_id is null)
     and (v.validade_inicio is null or v.validade_inicio <= current_date) and (v.validade_fim is null or v.validade_fim >= current_date)
     and (coalesce(v.servico, '') = '' or coalesce(p_servico, '') = '' or private.norm(v.servico) = private.norm(p_servico))
     and (v.capacidade_kg is null or coalesce(peso, 0) <= v.capacidade_kg) and (v.capacidade_m3 is null or coalesce(vol, 0) <= v.capacidade_m3)
   order by (v.empresa_id is null), greatest(v.preco_minimo, v.preco_saida + coalesce(km, 0) * v.preco_km), v.updated_at desc limit 1 $$;


ALTER FUNCTION "private"."veiculo_escolhido"("p_empresa" "uuid", "p_servico" "text", "peso" numeric, "vol" numeric, "km" numeric) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."veiculo_guarda"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  new.updated_at := now();
  if auth.uid() is not null and not private.e_admin_plataforma() then
    if new.empresa_id is null then raise exception 'As tarifas gerais de veículos são da administração Elolog.' using errcode = '42501'; end if;
    if tg_op = 'INSERT' then new.estado := case when new.estado = 'inativo' then 'inativo' else 'aprovado' end; new.motivo_decisao := null; new.versao := 1;
    else
      new.motivo_decisao := old.motivo_decisao; new.empresa_id := old.empresa_id;
      if new.estado = 'pendente' then new.estado := 'aprovado'; end if;
      if new.estado is distinct from old.estado and (old.estado = 'suspenso' or new.estado not in ('aprovado', 'inativo')) then
        raise exception 'Esta tarifa de veículo foi suspensa pela Elolog: só a Elolog a pode reativar.' using errcode = '42501'; end if;
    end if;
  end if;
  if tg_op = 'UPDATE' and (new.preco_saida, new.preco_km, new.preco_minimo, new.capacidade_kg, new.capacidade_m3)
     is distinct from (old.preco_saida, old.preco_km, old.preco_minimo, old.capacidade_kg, old.capacidade_m3) then new.versao := old.versao + 1; end if;
  return new;
end $$;


ALTER FUNCTION "private"."veiculo_guarda"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."verificar_empresa"("p_nome" "text", "p_nif" "text", "p_senha" "text", OUT "p_empresa" "uuid", OUT "p_mensagem" "text") RETURNS "record"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$ declare v_emp  empresas;
  v_hash text; v_t    tentativas_gate; begin p_empresa := null;
  p_mensagem := 'Os dados de autenticação da empresa estão incorretos.';
  if coalesce(trim(p_nome), '') = '' or coalesce(trim(p_nif), '') = '' or coalesce(p_senha, '') = '' then
    return; end if; select e.* into v_emp from empresas e
   where private.norm(e.nif) = private.norm(p_nif) and private.norm(e.nome) = private.norm(p_nome);
  if not found then return; end if;       -- mesma mensagem para empresa inexistente
  select * into v_t from tentativas_gate where chave = v_emp.id::text;
  if found and v_t.bloqueado_ate is not null and v_t.bloqueado_ate > now() then
    p_mensagem := 'Demasiadas tentativas. Tente novamente dentro de alguns minutos.'; return; end if;
  select s.segredo_hash into v_hash from empresa_segredos s where s.empresa_id = v_emp.id;
  if v_hash is null or extensions.crypt(p_senha, v_hash) <> v_hash then
    insert into tentativas_gate (chave, falhas, ultima_falha) values (v_emp.id::text, 1, now())
    on conflict (chave) do update
      set falhas = case when tentativas_gate.ultima_falha < now() - interval '15 minutes'
                        then 1 else tentativas_gate.falhas + 1 end, ultima_falha = now(), bloqueado_ate = case
            when (case when tentativas_gate.ultima_falha < now() - interval '15 minutes'
                       then 1 else tentativas_gate.falhas + 1 end) >= 5
            then now() + interval '15 minutes' else null end; return; end if;
  if v_emp.estado = 'pendente'  then p_mensagem := 'O registo da empresa aguarda validação da administração.'; return; end if;
  if v_emp.estado <> 'aprovada' then p_mensagem := 'A empresa não está autorizada a aceder à plataforma.'; return; end if;
  delete from tentativas_gate where chave = v_emp.id::text; p_empresa := v_emp.id; p_mensagem := null; end $$;


ALTER FUNCTION "private"."verificar_empresa"("p_nome" "text", "p_nif" "text", "p_senha" "text", OUT "p_empresa" "uuid", OUT "p_mensagem" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."viagem_antes"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  new.updated_at := now();
  if tg_op = 'UPDATE' then new.empresa_id := old.empresa_id; new.criado_por := old.criado_por; end if;
  if new.mmsi is not null then
    insert into navios_seguidos (empresa_id, mmsi, nome, viagem) values (new.empresa_id, new.mmsi, new.navio, new.viagem)
    on conflict (empresa_id, mmsi) do nothing;
  end if;
  return new;
end $$;


ALTER FUNCTION "private"."viagem_antes"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."viagem_elolog_antes"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public'
    AS $$
begin new.updated_at := now(); if tg_op = 'UPDATE' then new.criado_por := old.criado_por; end if; return new; end $$;


ALTER FUNCTION "private"."viagem_elolog_antes"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."viatura_guarda"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare admin boolean := auth.uid() is null or private.e_admin_plataforma();
begin
  new.updated_at := now();
  new.marca := nullif(trim(new.marca), ''); new.modelo := nullif(trim(new.modelo), ''); new.nome := trim(new.nome);
  if new.taxas is not null and exists (select 1 from jsonb_array_elements(new.taxas) x
      where jsonb_typeof(x) <> 'object' or coalesce(trim(x ->> 'nome'), '') = '' or (x ->> 'tipo') not in ('fixo','percentual')
         or coalesce((x ->> 'valor')::numeric, -1) < 0 or (x ->> 'valor')::numeric > 1000000) then
    raise exception 'Cada taxa precisa de nome, tipo (fixo ou percentual) e valor não negativo.';
  end if;
  if tg_op = 'INSERT' then
    if not admin then
      if new.empresa_id is null then raise exception 'As tarifas gerais de viaturas são da administração Elolog.' using errcode = '42501'; end if;
      if new.estado not in ('rascunho','aprovada','inativa') then new.estado := 'aprovada'; end if;
      new.motivo_decisao := null;
    end if;
    if new.tarifa_pai_id is null then new.versao := 1; end if;
  else
    new.empresa_id := old.empresa_id; new.tarifa_pai_id := old.tarifa_pai_id; new.criado_por := old.criado_por; new.created_at := old.created_at;
    if not admin then
      new.motivo_decisao := old.motivo_decisao;
      if new.estado is distinct from old.estado and (old.estado = 'suspensa' or new.estado = 'suspensa') then
        raise exception 'Esta tarifa foi suspensa pela Elolog: só a Elolog a pode reativar.' using errcode = '42501';
      end if;
    end if;
    if old.estado <> 'rascunho' and (to_jsonb(new) - array['estado','motivo_alteracao','motivo_decisao','updated_at','nome'])
                                 is distinct from (to_jsonb(old) - array['estado','motivo_alteracao','motivo_decisao','updated_at','nome']) then
      raise exception 'Uma tarifa de viatura já usada não muda de preço nem de condições: guarde uma nova versão (os preços já dados mantêm-se).';
    end if;
  end if;
  return new;
end $$;


ALTER FUNCTION "private"."viatura_guarda"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."viatura_info"("t" "public"."tarifas_viaturas") RETURNS "jsonb"
    LANGUAGE "sql" IMMUTABLE
    AS $$
  select jsonb_build_object('tarifa_viatura_id', t.id, 'prazo_dias', t.prazo_dias, 'modalidade', t.modalidade,
    'servicos_incluidos', to_jsonb(t.servicos_incluidos), 'exclusoes', to_jsonb(t.exclusoes),
    'tarifa_viatura', jsonb_build_object('id', t.id, 'nome', t.nome, 'versao', t.versao, 'metodo', t.metodo, 'categoria', t.categoria, 'marca', t.marca,
      'modelo', t.modelo, 'contentor', t.contentor, 'preco', t.preco, 'preco_m3', t.preco_m3, 'preco_minimo', t.preco_minimo, 'preco_maximo', t.preco_maximo,
      'seguro_pct', t.seguro_pct, 'seguro_minimo', t.seguro_minimo, 'inoperacional_tipo', t.inoperacional_tipo, 'inoperacional_valor', t.inoperacional_valor,
      'taxas', t.taxas, 'custo_operacional', t.custo_operacional, 'validade_fim', t.validade_fim)) $$;


ALTER FUNCTION "private"."viatura_info"("t" "public"."tarifas_viaturas") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "private"."viatura_preco"("t" "public"."tarifas_viaturas", "v" "jsonb", "p_valor" numeric) RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE
    SET "search_path" TO 'public'
    AS $$
declare c numeric := nullif(v ->> 'comprimento_m', '')::numeric; l numeric := nullif(v ->> 'largura_m', '')::numeric; a numeric := nullif(v ->> 'altura_m', '')::numeric;
        vol numeric := coalesce(nullif(v ->> 'volume_m3', '')::numeric, c * l * a); anda text := v ->> 'operacional';
        base numeric; taxas jsonb := '[]'; tt numeric := 0; x jsonb; m numeric; ino numeric := 0; seg numeric := 0; falta text;
begin
  if t.metodo = 'cotacao' then falta := 'Este prestador cota as viaturas caso a caso.';
  elsif t.metodo = 'volume_m3' and coalesce(vol, 0) <= 0 then falta := 'Indique o volume ou as medidas da viatura.';
  elsif t.metodo = 'dimensoes' and (coalesce(c, 0) <= 0 or coalesce(l, 0) <= 0 or coalesce(a, 0) <= 0) then falta := 'Indique comprimento, largura e altura da viatura.';
  elsif t.metodo = 'dimensoes' and ((t.comprimento_max is not null and c > t.comprimento_max) or (t.largura_max is not null and l > t.largura_max)
                                    or (t.altura_max is not null and a > t.altura_max)) then falta := 'A viatura excede as medidas desta tarifa.';
  elsif t.inoperacional_valor > 0 and anda is null then falta := 'Indique se a viatura anda (operacional) ou não.';
  elsif t.seguro_pct > 0 and coalesce(p_valor, 0) <= 0 then falta := 'Indique o valor declarado da viatura para calcular o seguro.';
  end if;
  if falta is not null then return jsonb_build_object('disponivel', false, 'mensagem', falta); end if;
  base := case when t.metodo in ('volume_m3','dimensoes') then vol * t.preco_m3 else t.preco end;
  base := round(greatest(t.preco_minimo, base), 2); if t.preco_maximo is not null then base := least(base, t.preco_maximo); end if;
  for x in select * from jsonb_array_elements(t.taxas) loop
    m := round(case when x ->> 'tipo' = 'percentual' then base * (x ->> 'valor')::numeric / 100 else (x ->> 'valor')::numeric end, 2);
    tt := tt + m; taxas := taxas || jsonb_build_object('nome', x ->> 'nome', 'tipo', x ->> 'tipo', 'valor', (x ->> 'valor')::numeric, 'montante', m);
  end loop;
  if anda = 'false' then ino := round(case when t.inoperacional_tipo = 'percentual' then base * t.inoperacional_valor / 100 else t.inoperacional_valor end, 2); end if;
  if t.seguro_pct > 0 then seg := round(greatest(t.seguro_minimo, p_valor * t.seguro_pct / 100), 2); end if;
  return jsonb_build_object('disponivel', true, 'base', base, 'taxas', taxas, 'taxas_total', tt, 'inoperacional', ino, 'seguro', seg,
    'custo_operacional', t.custo_operacional, 'volume_m3', vol);
end $$;


ALTER FUNCTION "private"."viatura_preco"("t" "public"."tarifas_viaturas", "v" "jsonb", "p_valor" numeric) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."abrir_sessao_empresa"("p_nome" "text", "p_nif" "text", "p_senha" "text") RETURNS TABLE("ok" boolean, "mensagem" "text", "empresa_id" "uuid", "empresa_nome" "text", "papel" "public"."papel_funcionario", "funcionario_nome" "text", "email" "text", "valida_ate" timestamp with time zone)
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare r record; v_f funcionarios; v_validade timestamptz := now() + interval '12 hours';
begin
  select * into v_f from funcionarios where id = auth.uid() and ativo;
  if not found then
    return query select false, 'Esta conta não é de um funcionário ativo de uma empresa.', null::uuid, null::text, null::papel_funcionario, null::text, null::text, null::timestamptz; return;
  end if;
  select * into r from private.verificar_empresa(p_nome, p_nif, p_senha);
  if r.p_empresa is null then
    return query select false, r.p_mensagem, null::uuid, null::text, null::papel_funcionario, null::text, null::text, null::timestamptz; return;
  end if;
  if r.p_empresa <> v_f.empresa_id then
    return query select false, 'Esta conta de funcionário não pertence à empresa indicada.', null::uuid, null::text, null::papel_funcionario, null::text, null::text, null::timestamptz; return;
  end if;
  if v_f.papel = 'admin_empresa' and not private.aal2() then
    return query select false, 'MFA_NECESSARIO', null::uuid, null::text, v_f.papel, v_f.nome, v_f.email, null::timestamptz; return;
  end if;
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (auth.uid(), v_f.empresa_id, v_validade)
  on conflict (user_id) do update set empresa_id = excluded.empresa_id, valida_ate = excluded.valida_ate;
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id)
    values (v_f.empresa_id, auth.uid(), v_f.papel::text, 'abrir_sessao_empresa', 'funcionarios', auth.uid()::text);
  return query select true, null::text, e.id, e.nome, v_f.papel, v_f.nome, v_f.email, v_validade from empresas e where e.id = v_f.empresa_id;
end $$;


ALTER FUNCTION "public"."abrir_sessao_empresa"("p_nome" "text", "p_nif" "text", "p_senha" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."aceitar_proposta"("p_proposta" "uuid") RETURNS "public"."encomendas"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_prop propostas; v_sim simulacoes; v_enc encomendas; v_det jsonb;
begin
  select * into v_prop from propostas where id = p_proposta for update;
  if not found then raise exception 'Proposta inexistente.'; end if;
  select * into v_sim from simulacoes where id = v_prop.simulacao_id for update;
  if v_sim.cliente_id is distinct from auth.uid() then raise exception 'Sem permissão.'; end if;
  if v_prop.estado <> 'enviada' then raise exception 'A proposta já não está disponível (%).', v_prop.estado; end if;
  if v_prop.validade is not null and v_prop.validade < current_date then raise exception 'A proposta expirou.'; end if;
  v_det := private.preco_congelado(coalesce(v_prop.preco_detalhe, case when v_sim.preco_estimado = v_prop.preco then v_sim.preco_detalhe end), v_prop.preco, v_prop.moeda, v_prop.tarifa_id);
  update propostas set estado = 'aceite', respondida_em = now(), preco_detalhe = v_det where id = v_prop.id;
  update propostas set estado = 'recusada', respondida_em = now() where simulacao_id = v_prop.simulacao_id and id <> v_prop.id and estado = 'enviada';
  update simulacoes set estado = 'convertida' where id = v_sim.id;
  insert into encomendas (empresa_id, cliente_id, simulacao_id, proposta_id, origem, destino, tipo_carga, descricao, quantidade, peso_kg, volume_m3, volumes, preco_total, moeda, estado, criado_por, preco_detalhe)
  values (v_prop.empresa_id, v_sim.cliente_id, v_sim.id, v_prop.id, v_sim.origem, v_sim.destino, v_sim.tipo_carga, v_sim.descricao, v_sim.quantidade, v_sim.peso_kg, v_sim.volume_m3, v_sim.volumes,
          v_prop.preco, v_prop.moeda, 'aprovacao', auth.uid(), v_det) returning * into v_enc;
  insert into encomenda_historico (encomenda_id, empresa_id, de, para, nota, user_id) values (v_enc.id, v_enc.empresa_id, null, 'aprovacao', 'Proposta aceite pelo cliente', auth.uid());
  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (v_enc.empresa_id, 'proposta_aceite', 'O cliente aceitou o preço: nova encomenda ' || v_enc.codigo,
            v_enc.origem || ' → ' || v_enc.destino || ' · ' || private.valor_pt(v_prop.preco) || ' ' || coalesce(v_prop.moeda, 'EUR') || '. Aprove em «Aprovar pedidos».', 'encomendas', v_enc.id);
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, depois)
    values (v_enc.empresa_id, auth.uid(), 'cliente', 'aceitar_proposta', 'propostas', v_prop.id::text, jsonb_build_object('encomenda', v_enc.codigo));
  return v_enc;
end $$;


ALTER FUNCTION "public"."aceitar_proposta"("p_proposta" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."aceitar_simulacao"("p_simulacao" "uuid", "p_preco" numeric DEFAULT NULL::numeric) RETURNS "public"."encomendas"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_sim simulacoes; v_enc encomendas; v_prop uuid; v_preco numeric; v_det jsonb; c regras_comissao; com numeric;
begin
  if private.minha_empresa() is null or not private.papel_em(array['admin_empresa','operador']) then raise exception 'Sem permissão para aceitar simulações.'; end if;
  select * into v_sim from simulacoes where id = p_simulacao for update;
  if not found or v_sim.empresa_destinatario_id is distinct from private.minha_empresa() then raise exception 'Simulação inexistente.'; end if;
  if v_sim.estado not in ('enviada', 'respondida') then raise exception 'A simulação já não está disponível (%).', v_sim.estado; end if;
  v_preco := coalesce(p_preco, v_sim.preco_estimado);
  if v_preco is null or v_preco <= 0 then raise exception 'Indique o preço para este pedido de cotação.'; end if;
  if v_preco > 10000000 then raise exception 'Preço inválido.'; end if;
  v_preco := round(v_preco, 2);
  if p_preco is null or v_sim.preco_estimado is not distinct from v_preco then v_det := v_sim.preco_detalhe;
  else
    c := private.comissao_escolhida(v_sim.empresa_destinatario_id, null, v_sim.origem, v_sim.destino); com := private.comissao_valor(c, v_preco);
    v_det := jsonb_build_object('disponivel', true, 'origem_tarifa', 'cotacao', 'moeda', coalesce(v_sim.moeda_estimada, 'EUR'), 'preco_prestador', v_preco, 'suplementos', '[]'::jsonb,
      'suplementos_total', 0, 'comissao', com, 'apresentacao', coalesce(c.apresentacao, 'incluida'),
      'comissao_regra', case when c.id is null then null else jsonb_build_object('id', c.id, 'nome', c.nome, 'tipo_valor', c.tipo_valor, 'valor', c.valor) end,
      'preco_final', v_preco + case when c.apresentacao = 'separada' then com else 0 end,
      'liquido_prestador', v_preco - case when coalesce(c.apresentacao, 'incluida') = 'incluida' then com else 0 end);
    v_preco := (v_det ->> 'preco_final')::numeric;
  end if;
  v_det := private.preco_congelado(v_det, v_preco, coalesce(v_sim.moeda_estimada, 'EUR'), v_sim.tarifa_estimada_id);
  update propostas set estado = 'cancelada', respondida_em = now() where simulacao_id = v_sim.id and empresa_id = v_sim.empresa_destinatario_id and estado = 'enviada';
  if v_sim.cliente_id is not null and (v_sim.preco_estimado is null or v_preco > v_sim.preco_estimado) then
    insert into propostas (simulacao_id, empresa_id, tarifa_id, preco, moeda, estado, mensagem, criado_por, validade, preco_detalhe)
    values (v_sim.id, v_sim.empresa_destinatario_id, v_sim.tarifa_estimada_id, v_preco, coalesce(v_sim.moeda_estimada, 'EUR'), 'enviada',
            case when v_sim.preco_estimado is null then 'Preço indicado pelo prestador para o seu pedido de cotação.' else 'O prestador indicou um preço diferente do calculado.' end,
            auth.uid(), current_date + 7, v_det) returning id into v_prop;
    update simulacoes set estado = 'respondida' where id = v_sim.id;
    insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
      values (v_sim.cliente_id, 'proposta_recebida', 'Tem um preço para aceitar', coalesce(v_sim.codigo || ' · ', '') || v_sim.origem || ' → ' || v_sim.destino || ': ' ||
              private.valor_pt(v_preco) || ' ' || coalesce(v_sim.moeda_estimada, 'EUR') || '. Aceite ou recuse na sua área, em Propostas.', 'propostas', v_prop);
    insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, depois)
      values (v_sim.empresa_destinatario_id, auth.uid(), private.meu_papel()::text, 'propor_preco', 'simulacoes', v_sim.id::text,
              jsonb_build_object('proposta', v_prop, 'preco', v_preco, 'preco_calculado', v_sim.preco_estimado));
    return null;
  end if;
  insert into propostas (simulacao_id, empresa_id, tarifa_id, preco, moeda, estado, mensagem, criado_por, respondida_em, preco_detalhe)
  values (v_sim.id, v_sim.empresa_destinatario_id, v_sim.tarifa_estimada_id, v_preco, coalesce(v_sim.moeda_estimada, 'EUR'), 'aceite',
          case when p_preco is not null and v_sim.preco_estimado is distinct from round(p_preco, 2) then 'Aceite com preço indicado pelo prestador.' else 'Aceite ao preço calculado pelas tarifas do prestador.' end,
          auth.uid(), now(), v_det) returning id into v_prop;
  update simulacoes set estado = 'convertida', preco_estimado = v_preco where id = v_sim.id;
  insert into encomendas (empresa_id, cliente_id, simulacao_id, proposta_id, origem, destino, tipo_carga, descricao, quantidade, peso_kg, volume_m3, volumes, preco_total, moeda, estado,
                          data_prevista, morada_recolha, remetente, destinatario, valor_declarado, observacoes, criado_por, preco_detalhe)
  values (v_sim.empresa_destinatario_id, v_sim.cliente_id, v_sim.id, v_prop, v_sim.origem, v_sim.destino, v_sim.tipo_carga, v_sim.descricao, v_sim.quantidade, v_sim.peso_kg, v_sim.volume_m3,
          v_sim.volumes, v_preco, coalesce(v_sim.moeda_estimada, 'EUR'), 'aprovacao', v_sim.data_prevista, v_sim.morada_recolha, v_sim.remetente, v_sim.destinatario, v_sim.valor_declarado,
          v_sim.observacoes, auth.uid(), v_det) returning * into v_enc;
  insert into encomenda_historico (encomenda_id, empresa_id, de, para, nota, user_id) values (v_enc.id, v_enc.empresa_id, null, 'aprovacao', 'Simulação aceite pelo prestador', auth.uid());
  insert into notificacoes (user_id, para_plataforma, tipo, titulo, corpo, referencia_tabela, referencia_id)
  values (v_sim.cliente_id, v_sim.cliente_id is null, 'simulacao_aceite',
          case when v_sim.cliente_id is null then 'Prestador aceitou um pedido registado pela Elolog' else 'O prestador aceitou o seu pedido' end,
          'Encomenda ' || v_enc.codigo || ' criada' || case when v_sim.cliente_id is null then '. Informe o cliente: ' || coalesce(v_sim.remetente->>'nome','') || ' ' || coalesce(v_sim.remetente->>'telefone','') else ' e a aguardar aprovação operacional.' end,
          'encomendas', v_enc.id);
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, depois)
  values (v_enc.empresa_id, auth.uid(), private.meu_papel()::text, 'aceitar_simulacao', 'simulacoes', v_sim.id::text, jsonb_build_object('encomenda', v_enc.codigo, 'preco', v_preco));
  return v_enc;
end $$;


ALTER FUNCTION "public"."aceitar_simulacao"("p_simulacao" "uuid", "p_preco" numeric) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."acessos_temporarios_pendentes"() RETURNS TABLE("empresa_id" "uuid", "empresa" "text", "nif" "text", "admin_email" "text", "expira_em" timestamp with time zone, "expirado" boolean)
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if not private.e_admin_plataforma() then raise exception 'Sem permissão.'; end if;
  return query select e.id, coalesce(e.nome_comercial, e.nome), e.nif, f.email, t.expira_em, t.expira_em < now()
    from acessos_temporarios t join empresas e on e.id = t.empresa_id join funcionarios f on f.id = t.user_id order by t.created_at desc;
end $$;


ALTER FUNCTION "public"."acessos_temporarios_pendentes"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_comprovativo_visto"("p_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if not private.e_admin_plataforma() then raise exception 'Apenas a administração da plataforma.'; end if;
  update encomendas_diretas set comprovativo_visto_em = coalesce(comprovativo_visto_em, now()) where id = p_id;
end $$;


ALTER FUNCTION "public"."admin_comprovativo_visto"("p_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_corrigir_encomenda_direta"("p_id" "uuid", "p_dados" "jsonb", "p_nota" "text" DEFAULT NULL::"text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas_diretas; n encomendas_diretas; dif text := '';
begin
  if not private.e_admin_plataforma() then raise exception 'Apenas a administração da plataforma.'; end if;
  select * into e from encomendas_diretas where id = p_id for update;
  if not found then raise exception 'Encomenda direta não encontrada.'; end if;
  if e.estado not in ('pendente_validacao', 'em_analise_admin', 'validada') then raise exception 'Só pode corrigir antes de encaminhar ao prestador.'; end if;
  update encomendas_diretas set
    origem = coalesce(nullif(trim(p_dados->>'origem'), ''), origem), destino = coalesce(nullif(trim(p_dados->>'destino'), ''), destino),
    mercadoria = coalesce(nullif(trim(p_dados->>'mercadoria'), ''), mercadoria), volumes = coalesce((p_dados->>'volumes')::int, volumes),
    peso_kg = case when p_dados ? 'peso_kg' then (p_dados->>'peso_kg')::numeric else peso_kg end,
    volume_m3 = case when p_dados ? 'volume_m3' then (p_dados->>'volume_m3')::numeric else volume_m3 end,
    valor_acordado = coalesce((p_dados->>'valor_acordado')::numeric, valor_acordado),
    data_prevista = case when p_dados ? 'data_prevista' then (p_dados->>'data_prevista')::date else data_prevista end,
    observacoes = case when p_dados ? 'observacoes' then nullif(trim(p_dados->>'observacoes'), '') else observacoes end
   where id = p_id returning * into n;
  if not exists (select 1 from public.prestadores_encomenda_direta(n.origem, n.destino) x where x.id = n.empresa_id) then
    raise exception 'Com esta rota, o prestador escolhido pelo cliente deixa de ser elegível. Contacte o cliente.'; end if;
  if n.data_prevista is distinct from e.data_prevista and n.data_prevista < current_date then raise exception 'A data prevista não pode ser no passado.'; end if;
  dif := concat_ws('; ',
    case when n.origem is distinct from e.origem then 'origem: ' || e.origem || ' → ' || n.origem end,
    case when n.destino is distinct from e.destino then 'destino: ' || e.destino || ' → ' || n.destino end,
    case when n.mercadoria is distinct from e.mercadoria then 'mercadoria: ' || n.mercadoria end,
    case when n.volumes is distinct from e.volumes then 'volumes: ' || e.volumes || ' → ' || n.volumes end,
    case when n.peso_kg is distinct from e.peso_kg then 'peso: ' || coalesce(e.peso_kg::text, '—') || ' → ' || coalesce(n.peso_kg::text, '—') || ' kg' end,
    case when n.volume_m3 is distinct from e.volume_m3 then 'volume: ' || coalesce(e.volume_m3::text, '—') || ' → ' || coalesce(n.volume_m3::text, '—') || ' m³' end,
    case when n.valor_acordado is distinct from e.valor_acordado then 'valor: ' || e.valor_acordado || ' → ' || n.valor_acordado || ' €' end,
    case when n.data_prevista is distinct from e.data_prevista then 'data: ' || coalesce(to_char(e.data_prevista, 'DD/MM/YYYY'), '—') || ' → ' || coalesce(to_char(n.data_prevista, 'DD/MM/YYYY'), '—') end,
    case when n.observacoes is distinct from e.observacoes then 'observações atualizadas' end);
  if dif = '' then raise exception 'Não há alterações.'; end if;
  perform private.ed_registar(p_id, n.estado, 'administracao', 'Dados corrigidos — ' || dif || coalesce('. ' || nullif(trim(p_nota), ''), ''));
end $$;


ALTER FUNCTION "public"."admin_corrigir_encomenda_direta"("p_id" "uuid", "p_dados" "jsonb", "p_nota" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_encomenda_direta"("p_id" "uuid", "p_acao" "text", "p_nota" "text" DEFAULT NULL::"text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas_diretas; novo text;
begin
  if not private.e_admin_plataforma() then raise exception 'Apenas a administração da plataforma.'; end if;
  select * into e from encomendas_diretas where id = p_id for update;
  if not found then raise exception 'Encomenda direta não encontrada.'; end if;
  novo := case
    when p_acao = 'analisar'         and e.estado = 'pendente_validacao' then 'em_analise_admin'
    when p_acao = 'pedir_documentos' and e.estado in ('pendente_validacao', 'em_analise_admin', 'validada') then 'em_analise_admin'
    when p_acao in ('validar', 'validar_enviar') and e.estado in ('pendente_validacao', 'em_analise_admin') then 'validada'
    when p_acao = 'nao_validar'      and e.estado in ('pendente_validacao', 'em_analise_admin') then 'nao_validada'
    when p_acao = 'enviar'           and e.estado = 'validada' then 'enviada_prestador' end;
  if novo is null then raise exception 'Esta ação não é possível no estado atual (%).', e.estado; end if;
  if p_acao = 'pedir_documentos' then
    if length(trim(coalesce(p_nota, ''))) < 5 then raise exception 'Indique ao cliente que documentos são precisos.'; end if;
    update encomendas_diretas set pedido_documentos = trim(p_nota), pedido_documentos_em = now() where id = p_id;
    perform private.ed_registar(p_id, novo, 'administracao', 'Documentos pedidos: ' || trim(p_nota)); return; end if;
  if p_acao in ('validar', 'validar_enviar') then
    if e.comprovativo_visto_em is null then raise exception 'Abra e analise o comprovativo antes de validar.'; end if;
    if e.pedido_documentos is not null then raise exception 'Há documentos pedidos ao cliente ainda por receber.'; end if; end if;
  if novo = 'nao_validada' then
    if length(trim(coalesce(p_nota, ''))) < 5 then raise exception 'Indique ao cliente o motivo da não validação.'; end if;
    update encomendas_diretas set motivo = trim(p_nota), motivo_tipo = null, pedido_documentos = null where id = p_id; end if;
  if (novo = 'enviada_prestador' or p_acao = 'validar_enviar') and not exists (select 1 from empresas_disponiveis d where d.id = e.empresa_id) then
    raise exception 'O prestador escolhido já não está ativo. Contacte o cliente para escolher outro.'; end if;
  perform private.ed_registar(p_id, novo, 'administracao', p_nota);
  if p_acao = 'validar_enviar' then perform private.ed_registar(p_id, 'enviada_prestador', 'administracao', null); end if;
end $$;


ALTER FUNCTION "public"."admin_encomenda_direta"("p_id" "uuid", "p_acao" "text", "p_nota" "text") OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."simulacoes" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "codigo" "text" DEFAULT "private"."codigo_elo"('ELO_SM'::"text") NOT NULL,
    "cliente_id" "uuid",
    "empresa_destinatario_id" "uuid",
    "origem" "text" NOT NULL,
    "destino" "text" NOT NULL,
    "tipo_carga" "text",
    "descricao" "text",
    "quantidade" integer,
    "peso_kg" numeric(12,3),
    "volume_m3" numeric(12,4),
    "volumes" "jsonb" DEFAULT '[]'::"jsonb" NOT NULL,
    "recolha_na_morada" boolean DEFAULT false NOT NULL,
    "recolha_distancia_km" numeric(10,2),
    "estado" "public"."estado_simulacao" DEFAULT 'rascunho'::"public"."estado_simulacao" NOT NULL,
    "enviada_em" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "preco_estimado" numeric(14,2),
    "moeda_estimada" character(3),
    "tarifa_estimada_id" "uuid",
    "data_prevista" "date",
    "morada_recolha" "text",
    "remetente" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "destinatario" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "valor_declarado" numeric(14,2),
    "observacoes" "text",
    "registado_por" "uuid",
    "canal" "text" DEFAULT 'cliente'::"text" NOT NULL,
    "preco_detalhe" "jsonb",
    "recolha_lat" numeric,
    "recolha_lon" numeric,
    "recolha_kms" "jsonb",
    "viatura" "jsonb",
    CONSTRAINT "simulacao_envio_explicito" CHECK ((("estado" = ANY (ARRAY['rascunho'::"public"."estado_simulacao", 'cancelada'::"public"."estado_simulacao"])) OR (("empresa_destinatario_id" IS NOT NULL) AND ("enviada_em" IS NOT NULL)))),
    CONSTRAINT "simulacoes_canal_chk" CHECK (("canal" = ANY (ARRAY['cliente'::"text", 'telefone'::"text", 'email'::"text", 'balcao'::"text", 'outro'::"text"]))),
    CONSTRAINT "simulacoes_destinatario_check" CHECK (("jsonb_typeof"("destinatario") = 'object'::"text")),
    CONSTRAINT "simulacoes_preco_estimado_check" CHECK (("preco_estimado" >= (0)::numeric)),
    CONSTRAINT "simulacoes_remetente_check" CHECK (("jsonb_typeof"("remetente") = 'object'::"text")),
    CONSTRAINT "simulacoes_valor_declarado_check" CHECK (("valor_declarado" >= (0)::numeric)),
    CONSTRAINT "simulacoes_viatura_check" CHECK ((("viatura" IS NULL) OR ("jsonb_typeof"("viatura") = 'object'::"text"))),
    CONSTRAINT "simulacoes_volumes_check" CHECK (("jsonb_typeof"("volumes") = 'array'::"text"))
);


ALTER TABLE "public"."simulacoes" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_registar_pedido"("p_dados" "jsonb", "p_empresa" "uuid", "p_preco" numeric DEFAULT NULL::numeric) RETURNS "public"."simulacoes"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_sim simulacoes; v_t tarifas; v_preco numeric; v_cli uuid; v_rem jsonb;
begin
  if not private.e_admin_plataforma() then raise exception 'Sem permissão.'; end if;
  if coalesce(trim(p_dados->>'origem'),'') = '' or coalesce(trim(p_dados->>'destino'),'') = '' then raise exception 'Indique a origem e o destino.'; end if;
  if not exists (select 1 from empresas_disponiveis e where e.id = p_empresa) then raise exception 'Este prestador não está disponível.'; end if;
  if p_preco is not null and (p_preco <= 0 or p_preco > 10000000) then raise exception 'Preço inválido.'; end if;
  v_cli := nullif(p_dados->>'cliente_id','')::uuid;
  if v_cli is not null and not exists (select 1 from clientes where id = v_cli) then raise exception 'Cliente inexistente.'; end if;
  v_rem := coalesce(p_dados->'remetente', '{}'::jsonb);
  if v_cli is null and coalesce(trim(v_rem->>'nome'),'') = '' then raise exception 'Indique o cliente (nome e contacto).'; end if;
  if v_cli is null and coalesce(trim(v_rem->>'telefone'),'') = '' and coalesce(trim(v_rem->>'email'),'') = '' then raise exception 'Indique o telefone ou o email do cliente.'; end if;

  insert into simulacoes (cliente_id, origem, destino, tipo_carga, descricao, quantidade, peso_kg, volume_m3, volumes, recolha_na_morada,
                          recolha_distancia_km, data_prevista, morada_recolha, remetente, destinatario, valor_declarado, observacoes, registado_por, canal)
  values (v_cli, left(trim(p_dados->>'origem'),120), left(trim(p_dados->>'destino'),120), nullif(p_dados->>'tipo_carga',''), left(p_dados->>'descricao',500),
          coalesce((p_dados->>'quantidade')::int, 1), coalesce((p_dados->>'peso_kg')::numeric, 0), coalesce((p_dados->>'volume_m3')::numeric, 0),
          coalesce(p_dados->'volumes', '[]'::jsonb), coalesce((p_dados->>'recolha')::boolean, false), nullif(p_dados->>'km','')::numeric,
          nullif(p_dados->>'data_prevista','')::date, nullif(p_dados->>'morada_recolha',''), v_rem, coalesce(p_dados->'destinatario','{}'::jsonb),
          nullif(p_dados->>'valor_declarado','')::numeric, left(p_dados->>'observacoes',1000), auth.uid(), coalesce(nullif(p_dados->>'canal',''),'telefone'))
  returning * into v_sim;

  v_t := private.tarifa_aplicavel(p_empresa, v_sim.origem, v_sim.destino, v_sim.tipo_carga);
  if v_t.id is not null then
    v_preco := private.preco_com_tarifa(v_t, v_sim.quantidade, v_sim.peso_kg, v_sim.volume_m3)
               + case when v_sim.recolha_na_morada then round(coalesce(v_sim.recolha_distancia_km, 0) * private.custo_recolha_por_km(), 2) else 0 end;
  end if;
  v_preco := coalesce(round(p_preco, 2), v_preco);

  update simulacoes set estado = 'enviada', empresa_destinatario_id = p_empresa, enviada_em = now(), preco_estimado = v_preco,
         moeda_estimada = coalesce(v_t.moeda, 'EUR'), tarifa_estimada_id = v_t.id where id = v_sim.id returning * into v_sim;
  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (p_empresa, 'nova_simulacao', case when v_preco is null then 'Novo pedido de cotação (Elolog)' else 'Novo pedido registado pela Elolog' end,
            v_sim.origem || ' → ' || v_sim.destino || coalesce(' · ' || (v_rem->>'nome'), ''), 'simulacoes', v_sim.id);
  if v_cli is not null then
    insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
      values (v_cli, 'pedido_registado', 'A Elolog registou o seu pedido', v_sim.codigo || ' · ' || v_sim.origem || ' → ' || v_sim.destino, 'simulacoes', v_sim.id);
  end if;
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, depois)
    values (p_empresa, auth.uid(), 'admin_plataforma', 'admin_registar_pedido', 'simulacoes', v_sim.id::text,
            jsonb_build_object('preco', v_preco, 'preco_combinado', p_preco is not null, 'canal', v_sim.canal, 'cliente', v_cli));
  return v_sim;
end $$;


ALTER FUNCTION "public"."admin_registar_pedido"("p_dados" "jsonb", "p_empresa" "uuid", "p_preco" numeric) OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."precos_autorizacoes" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "simulacao_id" "uuid" NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "preco_minimo" numeric NOT NULL,
    "motivo" "text" NOT NULL,
    "autorizado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "precos_autorizacoes_motivo_check" CHECK ((("length"(TRIM(BOTH FROM "motivo")) >= 5) AND ("length"(TRIM(BOTH FROM "motivo")) <= 500))),
    CONSTRAINT "precos_autorizacoes_preco_minimo_check" CHECK (("preco_minimo" > (0)::numeric))
);


ALTER TABLE "public"."precos_autorizacoes" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."autorizar_preco_abaixo_custo"("p_simulacao" "uuid", "p_preco_minimo" numeric, "p_motivo" "text") RETURNS "public"."precos_autorizacoes"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare s simulacoes; a precos_autorizacoes;
begin
  select * into s from simulacoes where id = p_simulacao;
  if not found then raise exception 'Simulação inexistente.'; end if;
  if not (private.e_admin_plataforma() or (s.empresa_destinatario_id = private.minha_empresa() and private.papel_em(array['admin_empresa']))) then
    raise exception 'Só o administrador da empresa ou a Elolog podem autorizar um preço abaixo do custo.' using errcode = '42501'; end if;
  if coalesce(p_preco_minimo, 0) <= 0 then raise exception 'Indique o preço mínimo autorizado.'; end if;
  if length(trim(coalesce(p_motivo, ''))) < 5 then raise exception 'Explique o motivo (fica registado).'; end if;
  insert into precos_autorizacoes (simulacao_id, empresa_id, preco_minimo, motivo, autorizado_por)
  values (s.id, s.empresa_destinatario_id, round(p_preco_minimo, 2), trim(p_motivo), auth.uid()) returning * into a;
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, depois, motivo)
  values (s.empresa_destinatario_id, auth.uid(), coalesce(private.meu_papel()::text, 'admin_plataforma'), 'autorizar_preco_abaixo_custo', 'simulacoes', s.id::text,
          jsonb_build_object('preco_minimo', a.preco_minimo, 'custo_total', s.preco_detalhe ->> 'custo_total'), a.motivo);
  return a;
end $$;


ALTER FUNCTION "public"."autorizar_preco_abaixo_custo"("p_simulacao" "uuid", "p_preco_minimo" numeric, "p_motivo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."avaliacoes_minhas"() RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object('encomenda_id', e.id, 'codigo', e.codigo, 'origem', e.origem, 'destino', e.destino,
         'prestador', coalesce(em.nome_comercial, em.nome), 'entregue_em', e.updated_at, 'nota', a.nota, 'comentario', a.comentario,
         'pode_corrigir', a.id is null or a.created_at >= now() - interval '30 days') order by e.updated_at desc), '[]')
    from encomendas e join empresas em on em.id = e.empresa_id
    left join avaliacoes_prestador a on a.encomenda_id = e.id
   where auth.uid() is not null and e.cliente_id = auth.uid() and e.estado = 'entregue' and e.updated_at >= now() - interval '120 days';
$$;


ALTER FUNCTION "public"."avaliacoes_minhas"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."avaliar_prestador"("p_encomenda" "uuid", "p_nota" integer, "p_pontualidade" integer DEFAULT NULL::integer, "p_comunicacao" integer DEFAULT NULL::integer, "p_cuidado" integer DEFAULT NULL::integer, "p_comentario" "text" DEFAULT NULL::"text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e record; a record;
begin
  if auth.uid() is null then raise exception 'Inicie sessão para avaliar.'; end if;
  if p_nota is null or p_nota not between 1 and 5 then raise exception 'Escolha de 1 a 5 estrelas.'; end if;
  if coalesce(p_pontualidade, 3) not between 1 and 5 or coalesce(p_comunicacao, 3) not between 1 and 5 or coalesce(p_cuidado, 3) not between 1 and 5 then
    raise exception 'Cada critério vai de 1 a 5.'; end if;
  select id, empresa_id, cliente_id, estado into e from encomendas where id = p_encomenda;
  if e.id is null or e.cliente_id is distinct from auth.uid() then raise exception 'Só pode avaliar encomendas suas.'; end if;
  if e.estado <> 'entregue' then raise exception 'Pode avaliar depois de a encomenda ser entregue.'; end if;
  select * into a from avaliacoes_prestador where encomenda_id = p_encomenda;
  if a.id is not null and a.created_at < now() - interval '30 days' then raise exception 'A avaliação só pode ser corrigida nos primeiros 30 dias.'; end if;
  insert into avaliacoes_prestador (encomenda_id, empresa_id, cliente_id, nota, pontualidade, comunicacao, cuidado, comentario)
  values (p_encomenda, e.empresa_id, auth.uid(), p_nota, p_pontualidade, p_comunicacao, p_cuidado, nullif(left(trim(coalesce(p_comentario, '')), 500), ''))
  on conflict (encomenda_id) do update set nota = excluded.nota, pontualidade = excluded.pontualidade, comunicacao = excluded.comunicacao,
    cuidado = excluded.cuidado, comentario = excluded.comentario, updated_at = now();
  return jsonb_build_object('ok', true, 'nota', p_nota);
end $$;


ALTER FUNCTION "public"."avaliar_prestador"("p_encomenda" "uuid", "p_nota" integer, "p_pontualidade" integer, "p_comunicacao" integer, "p_cuidado" integer, "p_comentario" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."avancar_encomenda"("p_encomenda" "uuid", "p_para" "public"."estado_encomenda", "p_nota" "text" DEFAULT NULL::"text", "p_documentos" "uuid"[] DEFAULT NULL::"uuid"[], "p_excecao" "text" DEFAULT NULL::"text") RETURNS "public"."encomendas"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_enc encomendas; v_papel papel_funcionario; v_falta text[]; v_resp text; v_prest text;
begin
  select * into v_enc from encomendas where id = p_encomenda for update;
  if not found then raise exception 'Encomenda inexistente.'; end if;
  if private.minha_empresa() is distinct from v_enc.empresa_id then raise exception 'Sem permissão para esta encomenda (inicie a sessão da empresa).'; end if;
  v_papel := private.meu_papel();
  if v_papel is null then raise exception 'Sem permissão para esta encomenda.'; end if;
  if v_enc.suspensa and p_para <> 'cancelada' then raise exception 'A encomenda está suspensa (%). Retome-a antes de mudar o estado.', coalesce(v_enc.suspensa_motivo, 'ocorrência'); end if;
  if not exists (select 1 from encomenda_transicoes t where t.de = v_enc.estado and t.para = p_para and v_papel = any (t.papeis)) then
    raise exception 'Transição % → % não permitida para o papel %.', v_enc.estado, p_para, v_papel; end if;
  if v_enc.estado = 'recolha' and p_para = 'agendamento' and length(trim(coalesce(p_nota, ''))) < 5 then
    raise exception 'Indique porque falhou a recolha e o que fica combinado (o cliente vê esta observação).'; end if;
  if v_papel = 'operador_terreno' and not (coalesce(v_enc.criado_por = auth.uid(), false)
       or exists (select 1 from trabalhos_terreno tt where tt.encomenda_id = v_enc.id and tt.operador_id = auth.uid())) then
    raise exception 'Este serviço não está atribuído ao operador.'; end if;
  if p_documentos is not null and exists (select 1 from unnest(p_documentos) d where not exists (select 1 from documentos x where x.id = d and (x.empresa_id = v_enc.empresa_id or x.encomenda_id = v_enc.id))) then
    raise exception 'Documento inválido para esta encomenda.'; end if;
  v_falta := private.encomenda_falta(v_enc, p_para, p_excecao);
  if cardinality(v_falta) > 0 then raise exception 'Não é possível avançar. Complete: %.', array_to_string(v_falta, ', '); end if;
  perform set_config('elolog.transicao', 'on', true);
  update encomendas set estado = p_para where id = v_enc.id;
  perform set_config('elolog.transicao', 'off', true);
  if v_enc.estado = 'recolha' and p_para = 'agendamento' then
    update trabalhos_terreno set estado = 'cancelada', notas = coalesce(notas || ' · ', '') || 'Recolha reagendada: ' || left(trim(p_nota), 200), updated_at = now()
     where encomenda_id = v_enc.id and tipo = 'recolha' and estado in ('planeada', 'em_curso');
  end if;
  select nome into v_resp from funcionarios where id = auth.uid();
  select coalesce(nome_comercial, nome) into v_prest from empresas where id = v_enc.empresa_id;
  insert into encomenda_historico (encomenda_id, empresa_id, de, para, nota, user_id, codigo, responsavel, prestador, documentos, motivo_excecao)
    values (v_enc.id, v_enc.empresa_id, v_enc.estado, p_para, nullif(trim(p_nota), ''), auth.uid(), v_enc.codigo, v_resp, v_prest, p_documentos, nullif(trim(p_excecao), ''));
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, antes, depois, motivo)
    values (v_enc.empresa_id, auth.uid(), v_papel::text, 'transicao_encomenda', 'encomendas', v_enc.id::text,
            jsonb_build_object('estado', v_enc.estado), jsonb_build_object('estado', p_para), coalesce(nullif(trim(p_excecao), ''), p_nota));
  if v_enc.cliente_id is not null then
    insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
      values (v_enc.cliente_id, 'estado_encomenda', case when p_para = 'disponivel' then 'A sua encomenda ' || v_enc.codigo || ' está disponível para levantamento'
              when v_enc.estado = 'recolha' and p_para = 'agendamento' then 'A recolha da encomenda ' || v_enc.codigo || ' vai ser reagendada'
              else 'A sua encomenda ' || v_enc.codigo || ' mudou de estado' end,
              case when v_enc.estado = 'recolha' and p_para = 'agendamento' then left(trim(p_nota), 300) else p_para::text end, 'encomendas', v_enc.id); end if;
  if p_para = 'destino' then
    insert into trabalhos_terreno (empresa_id, encomenda_id, tipo, data, notas) values (v_enc.empresa_id, v_enc.id, 'processamento_destino', current_date, 'Processar a chegada: conferir carga e preparar a disponibilização.');
    insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
      values (v_enc.empresa_id, 'tarefa_destino', 'Chegada de ' || v_enc.codigo || ': processar no destino', v_enc.destino, 'encomendas', v_enc.id); end if;
  select * into v_enc from encomendas where id = p_encomenda;
  return v_enc;
end $$;


ALTER FUNCTION "public"."avancar_encomenda"("p_encomenda" "uuid", "p_para" "public"."estado_encomenda", "p_nota" "text", "p_documentos" "uuid"[], "p_excecao" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."calcular_precos"("p_origem" "text", "p_destino" "text", "p_tipo_carga" "text" DEFAULT NULL::"text", "p_quantidade" integer DEFAULT 0, "p_peso_kg" numeric DEFAULT 0, "p_volume_m3" numeric DEFAULT 0, "p_recolha_km" numeric DEFAULT 0, "p_servico" "text" DEFAULT NULL::"text") RETURNS TABLE("prestador_id" "uuid", "prestador_nome" "text", "disponivel" boolean, "preco_final" numeric, "taxa_servico" numeric, "moeda" character, "mensagem" "text")
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare r record; m jsonb;
begin
  if not exists (select 1 from clientes c where c.id = auth.uid()) and not private.e_admin_plataforma() then raise exception 'Apenas clientes autenticados.'; end if;
  if coalesce(trim(p_origem), '') = '' or coalesce(trim(p_destino), '') = '' then raise exception 'Indique origem e destino.'; end if;
  if least(coalesce(p_quantidade, 0), coalesce(p_peso_kg, 0), coalesce(p_volume_m3, 0), coalesce(p_recolha_km, 0)) < 0 then raise exception 'Valores negativos não são permitidos.'; end if;
  for r in select e.id, e.nome from empresas_disponiveis e order by e.nome loop
    m := private.motor_preco(r.id, p_servico, p_origem, p_destino, p_tipo_carga, p_quantidade, p_peso_kg, p_volume_m3, p_recolha_km);
    prestador_id := r.id; prestador_nome := r.nome; disponivel := (m ->> 'disponivel')::boolean;
    preco_final := (m ->> 'preco_final')::numeric; moeda := m ->> 'moeda'; mensagem := m ->> 'mensagem';
    taxa_servico := case when m ->> 'apresentacao' = 'separada' then (m ->> 'comissao')::numeric end;
    return next;
  end loop;
end $$;


ALTER FUNCTION "public"."calcular_precos"("p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "p_quantidade" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_recolha_km" numeric, "p_servico" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."calcular_propostas"("p_origem" "text", "p_destino" "text", "p_tipo_carga" "text" DEFAULT NULL::"text", "p_quantidade" integer DEFAULT 0, "p_peso_kg" numeric DEFAULT 0, "p_volume_m3" numeric DEFAULT 0, "p_recolha_km" numeric DEFAULT 0, "p_transporte" "text" DEFAULT NULL::"text") RETURNS TABLE("prestador_id" "uuid", "prestador_nome" "text", "disponivel" boolean, "preco_total" numeric, "moeda" character)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select x.prestador_id, x.prestador_nome, x.disponivel, x.preco_final, x.moeda from public.calcular_precos(p_origem, p_destino, p_tipo_carga, p_quantidade, p_peso_kg, p_volume_m3, p_recolha_km, p_transporte) x $$;


ALTER FUNCTION "public"."calcular_propostas"("p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "p_quantidade" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_recolha_km" numeric, "p_transporte" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."cancelar_simulacao"("p_simulacao" "uuid") RETURNS "public"."simulacoes"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$ declare v_sim simulacoes; begin
  select * into v_sim from simulacoes where id = p_simulacao for update;
  if not found or v_sim.cliente_id is distinct from auth.uid() then raise exception 'Simulação inexistente.';
  end if; if v_sim.estado not in ('rascunho', 'enviada', 'respondida') then
    raise exception 'Não é possível cancelar uma simulação (%).', v_sim.estado; end if;
  update propostas set estado = 'cancelada', respondida_em = now()
   where simulacao_id = v_sim.id and estado = 'enviada';
  update simulacoes set estado = 'cancelada' where id = v_sim.id returning * into v_sim; return v_sim; end $$;


ALTER FUNCTION "public"."cancelar_simulacao"("p_simulacao" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."chat_contactos"() RETURNS TABLE("user_id" "uuid", "nome" "text", "papel" "text", "organizacao" "text", "por_ler" integer, "ultima" "text", "ultima_em" timestamp with time zone)
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare eu uuid := auth.uid(); p record;
begin
  select * into p from private.chat_perfil(eu);
  if p.org is null then return; end if;
  return query
  with cand as (
    select a.user_id as id, a.nome, a.papel, 'Elolog'::text as org from administradores_plataforma a where a.ativo and p.org = 'elolog'
    union all
    select f.id, f.nome, f.papel::text, coalesce(e.nome_comercial, e.nome) from funcionarios f join empresas e on e.id = f.empresa_id
      where f.ativo and p.org <> 'elolog' and f.empresa_id::text = p.org
  )
  select c.id, c.nome, c.papel, c.org,
    (select count(*)::int from chat_mensagens m where m.de = c.id and m.para = eu and m.lida_em is null),
    (select left(m.texto, 80) from chat_mensagens m where (m.de = c.id and m.para = eu) or (m.de = eu and m.para = c.id) order by m.created_at desc limit 1),
    (select max(m.created_at) from chat_mensagens m where (m.de = c.id and m.para = eu) or (m.de = eu and m.para = c.id))
  from cand c where private.chat_pode(eu, c.id)
  order by 7 desc nulls last, 2 limit 300;
end $$;


ALTER FUNCTION "public"."chat_contactos"() OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."chat_mensagens" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "de" "uuid" NOT NULL,
    "para" "uuid" NOT NULL,
    "texto" "text" NOT NULL,
    "lida_em" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "chat_mensagens_texto_check" CHECK ((("length"("texto") >= 1) AND ("length"("texto") <= 2000)))
);


ALTER TABLE "public"."chat_mensagens" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."chat_conversa"("p_com" "uuid") RETURNS SETOF "public"."chat_mensagens"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare eu uuid := auth.uid();
begin
  if not private.chat_pode(eu, p_com) then raise exception 'Sem permissão para falar com este funcionário.'; end if;
  update chat_mensagens set lida_em = now() where de = p_com and para = eu and lida_em is null;
  return query select * from (select * from chat_mensagens m where (m.de = eu and m.para = p_com) or (m.de = p_com and m.para = eu)
    order by m.created_at desc limit 60) t order by t.created_at;
end $$;


ALTER FUNCTION "public"."chat_conversa"("p_com" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."chat_enviar"("p_para" "uuid", "p_texto" "text") RETURNS "public"."chat_mensagens"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare eu uuid := auth.uid(); r chat_mensagens;
begin
  if not private.chat_pode(eu, p_para) then raise exception 'A hierarquia da equipa não permite esta conversa.'; end if;
  if length(trim(coalesce(p_texto, ''))) = 0 then raise exception 'Escreva a mensagem.'; end if;
  if (select count(*) from chat_mensagens where de = eu and created_at > now() - interval '1 minute') >= 30 then
    raise exception 'Demasiadas mensagens seguidas. Aguarde um minuto.'; end if;
  insert into chat_mensagens (de, para, texto) values (eu, p_para, left(trim(p_texto), 2000)) returning * into r;
  return r;
end $$;


ALTER FUNCTION "public"."chat_enviar"("p_para" "uuid", "p_texto" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."chat_grupo_adicionar"("p_grupo" "uuid", "p_membros" "uuid"[]) RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare eu uuid := auth.uid(); m uuid;
begin
  if not private.chat_membro(eu, p_grupo) then raise exception 'Não pertence a este grupo.'; end if;
  foreach m in array coalesce(p_membros, '{}') loop
    if private.chat_pode(eu, m) then insert into chat_grupo_membros (grupo_id, user_id) values (p_grupo, m) on conflict do nothing; end if;
  end loop;
end $$;


ALTER FUNCTION "public"."chat_grupo_adicionar"("p_grupo" "uuid", "p_membros" "uuid"[]) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."chat_grupo_conversa"("p_grupo" "uuid") RETURNS TABLE("id" "uuid", "de" "uuid", "nome_de" "text", "texto" "text", "created_at" timestamp with time zone)
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if not private.chat_membro(auth.uid(), p_grupo) then raise exception 'Não pertence a este grupo.'; end if;
  update chat_grupo_membros set lido_ate = now() where grupo_id = p_grupo and user_id = auth.uid();
  return query select t.id, t.de, (select nome from private.chat_perfil(t.de)), t.texto, t.created_at from (
    select * from chat_grupo_mensagens x where x.grupo_id = p_grupo order by x.created_at desc limit 80) t order by t.created_at;
end $$;


ALTER FUNCTION "public"."chat_grupo_conversa"("p_grupo" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."chat_grupo_criar"("p_nome" "text", "p_membros" "uuid"[]) RETURNS "uuid"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare eu uuid := auth.uid(); v_org text := (select org from private.chat_perfil(auth.uid())); g uuid; m uuid;
begin
  if v_org is null then raise exception 'Sem permissão para criar grupos.'; end if;
  if length(trim(coalesce(p_nome, ''))) = 0 then raise exception 'Dê um nome ao grupo.'; end if;
  if coalesce(array_length(p_membros, 1), 0) = 0 then raise exception 'Escolha pelo menos um colega.'; end if;
  if (select count(*) from chat_grupos where criado_por = eu and created_at > now() - interval '1 hour') >= 20 then raise exception 'Demasiados grupos criados. Aguarde.'; end if;
  insert into chat_grupos (org, nome, criado_por) values (v_org, left(trim(p_nome), 80), eu) returning id into g;
  insert into chat_grupo_membros (grupo_id, user_id) values (g, eu);
  foreach m in array p_membros loop
    if private.chat_pode(eu, m) then insert into chat_grupo_membros (grupo_id, user_id) values (g, m) on conflict do nothing; end if;
  end loop;
  return g;
end $$;


ALTER FUNCTION "public"."chat_grupo_criar"("p_nome" "text", "p_membros" "uuid"[]) OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."chat_grupo_mensagens" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "grupo_id" "uuid" NOT NULL,
    "de" "uuid" NOT NULL,
    "texto" "text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "chat_grupo_mensagens_texto_check" CHECK ((("length"("texto") >= 1) AND ("length"("texto") <= 2000)))
);


ALTER TABLE "public"."chat_grupo_mensagens" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."chat_grupo_enviar"("p_grupo" "uuid", "p_texto" "text") RETURNS "public"."chat_grupo_mensagens"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare eu uuid := auth.uid(); r chat_grupo_mensagens;
begin
  if not private.chat_membro(eu, p_grupo) then raise exception 'Não pertence a este grupo.'; end if;
  if length(trim(coalesce(p_texto, ''))) = 0 then raise exception 'Escreva a mensagem.'; end if;
  if (select count(*) from chat_grupo_mensagens where de = eu and created_at > now() - interval '1 minute') >= 30 then raise exception 'Demasiadas mensagens seguidas. Aguarde um minuto.'; end if;
  insert into chat_grupo_mensagens (grupo_id, de, texto) values (p_grupo, eu, left(trim(p_texto), 2000)) returning * into r;
  update chat_grupo_membros set lido_ate = now() where grupo_id = p_grupo and user_id = eu;
  return r;
end $$;


ALTER FUNCTION "public"."chat_grupo_enviar"("p_grupo" "uuid", "p_texto" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."chat_grupo_sair"("p_grupo" "uuid") RETURNS "void"
    LANGUAGE "sql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  delete from chat_grupo_membros where grupo_id = p_grupo and user_id = auth.uid()
$$;


ALTER FUNCTION "public"."chat_grupo_sair"("p_grupo" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."chat_grupos"() RETURNS TABLE("id" "uuid", "nome" "text", "membros" integer, "por_ler" integer, "ultima" "text", "ultima_em" timestamp with time zone, "nomes" "text")
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select g.id, g.nome, (select count(*)::int from chat_grupo_membros x where x.grupo_id = g.id),
    (select count(*)::int from chat_grupo_mensagens t where t.grupo_id = g.id and t.de <> auth.uid() and t.created_at > m.lido_ate),
    (select left(t.texto, 80) from chat_grupo_mensagens t where t.grupo_id = g.id order by t.created_at desc limit 1),
    (select max(t.created_at) from chat_grupo_mensagens t where t.grupo_id = g.id),
    (select string_agg(p.nome, ', ' order by p.nome) from chat_grupo_membros x, private.chat_perfil(x.user_id) p where x.grupo_id = g.id and p.nome is not null)
  from chat_grupos g join chat_grupo_membros m on m.grupo_id = g.id and m.user_id = auth.uid()
  where private.chat_membro(auth.uid(), g.id) order by 6 desc nulls last, 2
$$;


ALTER FUNCTION "public"."chat_grupos"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."chat_por_ler"() RETURNS integer
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select (select count(*)::int from chat_mensagens where para = auth.uid() and lida_em is null and private.chat_pode(auth.uid(), de))
       + (select count(*)::int from chat_grupo_mensagens t join chat_grupo_membros m on m.grupo_id = t.grupo_id and m.user_id = auth.uid()
           where t.de <> auth.uid() and t.created_at > m.lido_ate and private.chat_membro(auth.uid(), t.grupo_id))
$$;


ALTER FUNCTION "public"."chat_por_ler"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."cliente_anexo_encomenda_direta"("p_id" "uuid", "p_documento" "uuid", "p_nota" "text" DEFAULT NULL::"text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas_diretas;
begin
  select * into e from encomendas_diretas where id = p_id and cliente_id = auth.uid() for update;
  if not found then raise exception 'Encomenda direta não encontrada.'; end if;
  if e.estado not in ('pendente_validacao', 'em_analise_admin', 'validada', 'nao_validada') then raise exception 'Já não é possível juntar documentos a esta encomenda.'; end if;
  if not exists (select 1 from documentos d where d.id = p_documento and d.cliente_id = auth.uid()) then raise exception 'Documento inválido.'; end if;
  insert into encomendas_diretas_anexos (encomenda_id, documento_id, nota, enviado_por) values (p_id, p_documento, nullif(trim(p_nota), ''), auth.uid());
  update encomendas_diretas set pedido_documentos = null, pedido_documentos_em = null where id = p_id;
  perform private.ed_registar(p_id, case when e.estado = 'nao_validada' then 'em_analise_admin' else e.estado end, 'cliente',
    'Documento adicional enviado' || coalesce(': ' || nullif(trim(p_nota), ''), '.'));
end $$;


ALTER FUNCTION "public"."cliente_anexo_encomenda_direta"("p_id" "uuid", "p_documento" "uuid", "p_nota" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."cliente_encomenda_direta"("p_id" "uuid", "p_acao" "text", "p_empresa" "uuid" DEFAULT NULL::"uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas_diretas;
begin
  select * into e from encomendas_diretas where id = p_id and cliente_id = auth.uid() for update;
  if not found then raise exception 'Encomenda direta não encontrada.'; end if;
  if p_acao = 'trocar_prestador' then
    if e.estado not in ('recusada', 'nao_validada') then raise exception 'Só pode trocar de prestador depois de uma recusa ou de uma não validação.'; end if;
    if not exists (select 1 from public.prestadores_encomenda_direta(e.origem, e.destino) x where x.id = p_empresa) then raise exception 'O prestador escolhido não está ativo ou não serve esta rota.'; end if;
    update encomendas_diretas set empresa_id = p_empresa, motivo = null, motivo_tipo = null where id = p_id;
    perform private.ed_registar(p_id, 'pendente_validacao', 'cliente', 'Novo prestador escolhido pelo cliente.');
  elsif p_acao = 'cancelar' then
    if e.estado not in ('pendente_validacao', 'em_analise_admin', 'nao_validada', 'recusada') then raise exception 'Esta encomenda já não pode ser cancelada pelo cliente.'; end if;
    perform private.ed_registar(p_id, 'cancelada', 'cliente', null);
  else raise exception 'Ação inválida.'; end if;
end $$;


ALTER FUNCTION "public"."cliente_encomenda_direta"("p_id" "uuid", "p_acao" "text", "p_empresa" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."clientes_administracao"("p_texto" "text" DEFAULT NULL::"text") RETURNS TABLE("id" "uuid", "nome" "text", "email" "text", "telefone" "text", "nif" "text", "morada" "text")
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if not private.e_admin_plataforma() then raise exception 'Sem permissão.'; end if;
  return query select c.id, c.nome, c.email, c.telefone, c.nif, c.morada from clientes c
    where p_texto is null or c.nome ilike '%' || p_texto || '%' or c.email ilike '%' || p_texto || '%' or c.telefone ilike '%' || p_texto || '%'
    order by c.nome limit 20;
end $$;


ALTER FUNCTION "public"."clientes_administracao"("p_texto" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."configurar_webhook"("p_url" "text", "p_eventos" "text"[], "p_ativo" boolean) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $_$
declare v_emp uuid := private.minha_empresa(); v_ok text[] := array['encomenda.criada','encomenda.estado','documento.emitido','percurso.iniciado','atraso.previsto','terreno.comprovativo'];
begin
  if v_emp is null or not private.papel_em(array['admin_empresa']) then raise exception 'Só o administrador da empresa configura integrações.' using errcode = '42501'; end if;
  p_url := lower(trim(coalesce(p_url, '')));
  if p_url !~ '^https://[a-z0-9.-]+(:443)?(/[^\s]*)?$' or p_url ~ '^https://(localhost|127\.|10\.|192\.168\.|169\.254\.|172\.(1[6-9]|2[0-9]|3[01])\.|0\.|\[)' or p_url ~ '^https://[^/]*\.(local|internal|lan)(/|:|$)' then
    raise exception 'Indique um endereço público https:// (sem endereços internos).'; end if;
  if p_eventos is null or cardinality(p_eventos) = 0 or not p_eventos <@ v_ok then raise exception 'Escolha pelo menos um evento válido.'; end if;
  insert into integracoes_webhook (empresa_id, url, eventos, ativo) values (v_emp, p_url, p_eventos, coalesce(p_ativo, true))
    on conflict (empresa_id) do update set url = excluded.url, eventos = excluded.eventos, ativo = excluded.ativo, atualizado_em = now();
  return public.ver_webhook();
end $_$;


ALTER FUNCTION "public"."configurar_webhook"("p_url" "text", "p_eventos" "text"[], "p_ativo" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."confirmar_codigo_email"("p_codigo" "text") RETURNS boolean
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_sess uuid; v_r codigos_email; v_c text := regexp_replace(coalesce(p_codigo, ''), '\D', '', 'g');
begin
  if auth.uid() is null then return false; end if;
  begin v_sess := (auth.jwt() ->> 'session_id')::uuid; exception when others then v_sess := null; end;
  if v_sess is null then return false; end if;
  select * into v_r from codigos_email where user_id = auth.uid() for update;
  if not found or v_r.expira_em < now() or v_r.session_id <> v_sess or v_r.tentativas >= 5 then return false; end if;
  if length(v_c) <> 6 or extensions.crypt(v_c, v_r.hash) <> v_r.hash then
    update codigos_email set tentativas = tentativas + 1 where user_id = auth.uid();
    insert into auditoria (user_id, acao, entidade, entidade_id) values (auth.uid(), 'codigo_email_errado', 'codigos_email', auth.uid()::text);
    return false;
  end if;
  update codigos_email set expira_em = now() - interval '1 second', tentativas = 99 where user_id = auth.uid();
  insert into sessoes_reserva (session_id, user_id, valida_ate) values (v_sess, auth.uid(), now() + interval '12 hours')
    on conflict (session_id) do update set valida_ate = excluded.valida_ate where sessoes_reserva.user_id = auth.uid();
  insert into auditoria (user_id, acao, entidade, entidade_id) values (auth.uid(), 'codigo_email_usado', 'codigos_email', auth.uid()::text);
  return true;
end $$;


ALTER FUNCTION "public"."confirmar_codigo_email"("p_codigo" "text") OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."subscricoes" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "plano_id" "uuid" NOT NULL,
    "estado" "public"."estado_subscricao" DEFAULT 'pendente'::"public"."estado_subscricao" NOT NULL,
    "periodicidade" "text" DEFAULT 'mensal'::"text" NOT NULL,
    "valor" numeric(12,2) NOT NULL,
    "metodo_pagamento" "text",
    "referencia" "text",
    "pago_em" timestamp with time zone,
    "confirmado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "subscricoes_periodicidade_check" CHECK (("periodicidade" = ANY (ARRAY['mensal'::"text", 'anual'::"text"]))),
    CONSTRAINT "subscricoes_valor_check" CHECK (("valor" >= (0)::numeric))
);


ALTER TABLE "public"."subscricoes" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."confirmar_pagamento_subscricao"("p_subscricao" "uuid", "p_nota" "text" DEFAULT NULL::"text") RETURNS "public"."subscricoes"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_sub  subscricoes;
  v_emp  empresas;
begin
  if not private.e_admin_plataforma() then raise exception 'Apenas a administração da plataforma.'; end if;

  select * into v_sub from subscricoes where id = p_subscricao for update;
  if not found then raise exception 'Subscrição inexistente.'; end if;
  if v_sub.pago_em is not null then raise exception 'O pagamento desta subscrição já foi confirmado.'; end if;
  if v_sub.estado = 'cancelada' then raise exception 'A subscrição está cancelada.'; end if;

  select * into v_emp from empresas where id = v_sub.empresa_id for update;

  if v_emp.estado = 'aprovada' and v_sub.estado in ('pendente', 'suspensa') then
    -- só pode haver uma ativa: a anterior (mudança de plano) é encerrada
    update subscricoes set estado = 'cancelada' where empresa_id = v_sub.empresa_id and estado = 'ativa' and id <> v_sub.id;
    update subscricoes set pago_em = now(), confirmado_por = auth.uid(), estado = 'ativa'
     where id = v_sub.id returning * into v_sub;
  else
    update subscricoes set pago_em = now(), confirmado_por = auth.uid()
     where id = v_sub.id returning * into v_sub;
  end if;

  insert into faturas_plataforma (empresa_id, tipo, valor, moeda, estado, criado_por)
    values (v_sub.empresa_id, 'recibo', v_sub.valor, 'EUR', 'paga', auth.uid());

  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (v_sub.empresa_id, 'pagamento_confirmado', 'O pagamento da subscrição foi confirmado',
            nullif(trim(coalesce(p_nota, '')), ''), 'subscricoes', v_sub.id);

  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, depois, motivo)
    values (v_sub.empresa_id, auth.uid(), 'admin_plataforma', 'confirmar_pagamento_subscricao', 'subscricoes',
            v_sub.id::text,
            jsonb_build_object('valor', v_sub.valor, 'metodo', v_sub.metodo_pagamento, 'referencia', v_sub.referencia,
                               'estado', v_sub.estado),
            nullif(trim(coalesce(p_nota, '')), ''));
  return v_sub;
end $$;


ALTER FUNCTION "public"."confirmar_pagamento_subscricao"("p_subscricao" "uuid", "p_nota" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."criar_encomenda_direta"("p_empresa" "uuid", "p_origem" "text", "p_destino" "text", "p_mercadoria" "text", "p_volumes" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_valor" numeric, "p_data" "date", "p_documento" "uuid", "p_observacoes" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_id uuid; v_cod text;
begin
  if auth.uid() is null or private.minha_empresa() is not null or private.e_admin_plataforma() then raise exception 'Só um cliente com sessão iniciada pode registar encomendas diretas.'; end if;
  if not exists (select 1 from public.prestadores_encomenda_direta(p_origem, p_destino) x where x.id = p_empresa) then
    raise exception 'O prestador escolhido não está ativo ou não serve esta rota.'; end if;
  if p_documento is null or not exists (select 1 from documentos d where d.id = p_documento and d.cliente_id = auth.uid()) then
    raise exception 'Anexe o comprovativo da negociação (proposta, orçamento, recibo ou documento de transporte).'; end if;
  if p_data is not null and p_data < current_date then raise exception 'A data prevista não pode ser no passado.'; end if;
  insert into encomendas_diretas (cliente_id, empresa_id, origem, destino, mercadoria, volumes, peso_kg, volume_m3, valor_acordado, data_prevista, documento_id, observacoes)
    values (auth.uid(), p_empresa, trim(p_origem), trim(p_destino), trim(p_mercadoria), p_volumes, p_peso_kg, p_volume_m3, p_valor, p_data, p_documento, nullif(trim(p_observacoes), ''))
    returning id, codigo into v_id, v_cod;
  perform private.ed_registar(v_id, 'pendente_validacao', 'cliente', null);
  return jsonb_build_object('id', v_id, 'codigo', v_cod);
end $$;


ALTER FUNCTION "public"."criar_encomenda_direta"("p_empresa" "uuid", "p_origem" "text", "p_destino" "text", "p_mercadoria" "text", "p_volumes" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_valor" numeric, "p_data" "date", "p_documento" "uuid", "p_observacoes" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."criar_encomenda_prestador"("p" "jsonb") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_emp uuid := private.minha_empresa(); v_papel text := private.meu_papel()::text; v_id text := trim(coalesce(p ->> 'id_local', '')); e encomendas; v_existe uuid;
        rem jsonb; dest jsonb; vols jsonb := '[]'::jsonb; v jsonb; preco numeric := nullif(p ->> 'preco_total', '')::numeric; km numeric := nullif(p ->> 'km_recolha', '')::numeric;
        t text := '';
begin
  if v_emp is null or v_papel not in ('admin_empresa', 'operador', 'operador_terreno') then raise exception 'Só funcionários da empresa (administração, operação ou terreno) criam encomendas.' using errcode = '42501'; end if;
  if length(v_id) < 4 then raise exception 'Encomenda sem código local.'; end if;
  select encomenda_id into v_existe from encomendas_origem_local where id_local = v_id and empresa_id = v_emp;
  if v_existe is not null then select * into e from encomendas where id = v_existe; return jsonb_build_object('id', e.id, 'codigo', e.codigo, 'repetido', true); end if;
  if coalesce(trim(p ->> 'origem'), '') = '' or coalesce(trim(p ->> 'destino'), '') = '' then raise exception 'Indique a origem e o destino.'; end if;
  if coalesce(trim(p ->> 'cliente_nome'), '') = '' then raise exception 'Indique o cliente ou remetente.'; end if;
  if preco is not null and (preco < 0 or preco > 10000000) then raise exception 'Valor da encomenda inválido.'; end if;
  if km is not null and (km < 0 or km > 5000) then raise exception 'Distância de recolha inválida.'; end if;
  if jsonb_typeof(coalesce(p -> 'volumes', '[]')) <> 'array' or jsonb_array_length(coalesce(p -> 'volumes', '[]')) > 200 then raise exception 'Lista de volumes inválida.'; end if;
  for v in select * from jsonb_array_elements(coalesce(p -> 'volumes', '[]')) loop
    vols := vols || jsonb_strip_nulls(jsonb_build_object('descricao', left(v ->> 'descricao', 200), 'quantidade', nullif(v ->> 'quantidade', '')::numeric, 'peso', nullif(v ->> 'peso', '')::numeric,
      'comprimento', nullif(v ->> 'comprimento', '')::numeric, 'largura', nullif(v ->> 'largura', '')::numeric, 'altura', nullif(v ->> 'altura', '')::numeric, 'valor', nullif(v ->> 'valor', '')::numeric));
  end loop;
  rem := jsonb_strip_nulls(jsonb_build_object('nome', left(nullif(trim(p -> 'remetente' ->> 'nome'), ''), 120), 'telefone', left(nullif(trim(p -> 'remetente' ->> 'telefone'), ''), 40),
    'email', left(nullif(trim(p -> 'remetente' ->> 'email'), ''), 160), 'morada', left(nullif(trim(p -> 'remetente' ->> 'morada'), ''), 300)));
  dest := jsonb_strip_nulls(jsonb_build_object('nome', left(nullif(trim(p -> 'destinatario' ->> 'nome'), ''), 120), 'telefone', left(nullif(trim(p -> 'destinatario' ->> 'telefone'), ''), 40),
    'email', left(nullif(trim(p -> 'destinatario' ->> 'email'), ''), 160), 'nif', left(nullif(trim(p -> 'destinatario' ->> 'nif'), ''), 20), 'morada', left(nullif(trim(p -> 'destinatario' ->> 'morada'), ''), 300)));
  insert into encomendas (empresa_id, cliente_nome, cliente_nif, cliente_telefone, origem, destino, tipo_carga, descricao, quantidade, peso_kg, volume_m3, volumes, estado, criada_no_terreno,
                          preco_total, data_prevista, criado_por, morada_recolha, remetente, destinatario, valor_declarado, observacoes, preco_detalhe)
  values (v_emp, left(trim(p ->> 'cliente_nome'), 160), left(nullif(trim(p ->> 'cliente_nif'), ''), 20), left(nullif(trim(p -> 'remetente' ->> 'telefone'), ''), 40),
          left(trim(p ->> 'origem'), 200), left(trim(p ->> 'destino'), 200), left(nullif(trim(p ->> 'tipo_carga'), ''), 120), left(nullif(trim(p ->> 'descricao'), ''), 1000),
          nullif(p ->> 'quantidade', '')::numeric::int, nullif(p ->> 'peso_kg', '')::numeric, nullif(p ->> 'volume_m3', '')::numeric, vols, 'aprovacao', v_papel = 'operador_terreno',
          preco, nullif(p ->> 'data_prevista', '')::date, auth.uid(), case when coalesce((p ->> 'recolha')::boolean, false) then left(nullif(trim(p ->> 'morada_recolha'), ''), 300) end,
          rem, dest, nullif(p ->> 'valor_declarado', '')::numeric, left(nullif(trim(p ->> 'observacoes'), ''), 1000),
          jsonb_strip_nulls(jsonb_build_object('origem', 'prestador', 'recolha_km', km, 'recolha_valor', nullif(p ->> 'recolha_valor', '')::numeric, 'recolha_tarifa', left(p ->> 'recolha_tarifa', 120),
            'carga_valor', nullif(p ->> 'carga_valor', '')::numeric, 'moeda', 'EUR')))
  returning * into e;
  insert into encomendas_origem_local (id_local, encomenda_id, empresa_id) values (v_id, e.id, v_emp);
  select coalesce(nome, '') into t from funcionarios where id = auth.uid();
  insert into encomenda_historico (encomenda_id, empresa_id, de, para, nota, user_id, codigo, responsavel, prestador)
  values (e.id, v_emp, null, 'aprovacao', 'Encomenda criada pelo prestador', auth.uid(), e.codigo, t, (select coalesce(nome_comercial, nome) from empresas where id = v_emp));
  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
  values (v_emp, 'encomenda_nova', 'Nova encomenda para aprovar: ' || e.codigo, t || ' criou a encomenda ' || e.origem || ' → ' || e.destino || '.', 'encomendas', e.id);
  return jsonb_build_object('id', e.id, 'codigo', e.codigo, 'repetido', false);
end $$;


ALTER FUNCTION "public"."criar_encomenda_prestador"("p" "jsonb") OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."empresas" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "nome" "text" NOT NULL,
    "nome_comercial" "text",
    "nif" "text" NOT NULL,
    "email" "text" NOT NULL,
    "telefone" "text",
    "morada" "text",
    "codigo_postal" "text",
    "cidade" "text",
    "pais" "text" DEFAULT 'Portugal'::"text" NOT NULL,
    "estado" "public"."estado_empresa" DEFAULT 'pendente'::"public"."estado_empresa" NOT NULL,
    "aprovada_por" "uuid",
    "aprovada_em" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "referencia" "text",
    "armazenamento_gb_acordado" numeric(8,2),
    "limite_fotos" integer,
    "limite_documentos" integer,
    CONSTRAINT "empresas_armazenamento_gb_acordado_check" CHECK ((("armazenamento_gb_acordado" IS NULL) OR ("armazenamento_gb_acordado" > (0)::numeric))),
    CONSTRAINT "empresas_limites_anexos" CHECK (((("limite_fotos" IS NULL) OR (("limite_fotos" >= 1) AND ("limite_fotos" <= 1000))) AND (("limite_documentos" IS NULL) OR (("limite_documentos" >= 1) AND ("limite_documentos" <= 1000))))),
    CONSTRAINT "empresas_nome_nif_nao_vazio" CHECK ((("length"(TRIM(BOTH FROM "nome")) > 0) AND ("length"(TRIM(BOTH FROM "nif")) > 0))),
    CONSTRAINT "empresas_referencia_chk" CHECK (("referencia" ~ '^[A-Z0-9]{2,8}$'::"text"))
);


ALTER TABLE "public"."empresas" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."decidir_empresa"("p_empresa" "uuid", "p_aprovar" boolean, "p_motivo" "text" DEFAULT NULL::"text") RETURNS "public"."empresas"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_emp   empresas;
  v_antes estado_empresa;
  v_sub   uuid;
begin
  if not private.e_admin_plataforma() then raise exception 'Apenas a administração da plataforma.'; end if;
  select estado into v_antes from empresas where id = p_empresa for update;
  if not found then raise exception 'Empresa inexistente.'; end if;

  if p_aprovar then
    if v_antes = 'aprovada' then raise exception 'A empresa já está aprovada.'; end if;
    if exists (select 1 from subscricoes s join planos pl on pl.id = s.plano_id
                where s.empresa_id = p_empresa and s.estado = 'pendente'
                  and pl.preco_mensal > 0 and s.pago_em is null) then
      raise exception 'O pagamento da subscrição ainda não foi confirmado.';
    end if;

    update empresas set estado = 'aprovada', aprovada_por = auth.uid(), aprovada_em = now()
     where id = p_empresa returning * into v_emp;

    select s.id into v_sub from subscricoes s
     where s.empresa_id = p_empresa and (s.estado = 'pendente' or (s.estado = 'suspensa' and s.pago_em is not null))
     order by (s.estado = 'pendente') desc, s.created_at desc limit 1;
    if v_sub is not null then
      update subscricoes set estado = 'ativa', confirmado_por = coalesce(confirmado_por, auth.uid()) where id = v_sub;
    end if;
  else
    if v_antes in ('rejeitada', 'suspensa') then raise exception 'A empresa já está %.', v_antes; end if;
    if length(trim(coalesce(p_motivo, ''))) < 3 then raise exception 'Indique o motivo da decisão.'; end if;

    update empresas set estado = case when v_antes = 'pendente' then 'rejeitada'::estado_empresa
                                      else 'suspensa'::estado_empresa end
     where id = p_empresa returning * into v_emp;
    update subscricoes set estado = 'suspensa' where empresa_id = p_empresa and estado in ('pendente', 'ativa');
    delete from sessoes_empresa where empresa_id = p_empresa;
  end if;

  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (p_empresa, case when p_aprovar then 'empresa_aprovada' else 'empresa_recusada' end,
            case when p_aprovar then 'A sua empresa foi autorizada na plataforma'
                 when v_antes = 'pendente' then 'O pedido de registo da empresa foi recusado'
                 else 'A empresa foi suspensa na plataforma' end,
            nullif(trim(coalesce(p_motivo, '')), ''), 'empresas', p_empresa);

  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, antes, depois, motivo)
    values (p_empresa, auth.uid(), 'admin_plataforma',
            case when p_aprovar then 'aprovar_empresa'
                 when v_antes = 'pendente' then 'recusar_empresa' else 'suspender_empresa' end,
            'empresas', p_empresa::text,
            jsonb_build_object('estado', v_antes), jsonb_build_object('estado', v_emp.estado), p_motivo);
  return v_emp;
end $$;


ALTER FUNCTION "public"."decidir_empresa"("p_empresa" "uuid", "p_aprovar" boolean, "p_motivo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."declaracoes_gravar"("p_codigo" "text", "p_dados" "jsonb") RETURNS timestamp with time zone
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare a record; v_antes jsonb; v_novo jsonb; v_quando timestamptz := now();
begin
  select * into a from private.declaracao_acesso(p_codigo);
  if a.v_id is null then raise exception 'Encomenda não encontrada.'; end if;
  if p_dados is null or jsonb_typeof(p_dados) <> 'object' then raise exception 'Dados inválidos.'; end if;
  if jsonb_typeof(coalesce(p_dados->'bens', '[]')) <> 'array' or jsonb_array_length(coalesce(p_dados->'bens', '[]')) > 300 then raise exception 'A lista de bens é inválida (máximo 300 linhas).'; end if;
  select dados into v_antes from encomenda_declaracoes where encomenda_id = a.v_id;
  v_novo := p_dados;
  if a.v_papel = 'cliente' then
    v_novo := (v_novo - 'embarque') || jsonb_build_object('embarque', coalesce(v_antes->'embarque', '{}'::jsonb));
  end if;
  insert into encomenda_declaracoes (encomenda_id, dados, atualizado_por, updated_at) values (a.v_id, v_novo, auth.uid(), v_quando)
  on conflict (encomenda_id) do update set dados = excluded.dados, atualizado_por = excluded.atualizado_por, updated_at = excluded.updated_at;
  return v_quando;
end $$;


ALTER FUNCTION "public"."declaracoes_gravar"("p_codigo" "text", "p_dados" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."declaracoes_ler"("p_codigo" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare a record; r jsonb;
begin
  select * into a from private.declaracao_acesso(p_codigo);
  if a.v_id is null then raise exception 'Encomenda não encontrada.'; end if;
  select jsonb_build_object('codigo', e.codigo, 'origem', e.origem, 'destino', e.destino, 'papel', a.v_papel,
      'cliente', jsonb_build_object('nome', c.nome, 'nif', c.nif, 'telefone', c.telefone, 'morada', c.morada, 'email', c.email),
      'empresa', jsonb_build_object('nome', coalesce(m.nome_comercial, m.nome), 'nif', m.nif, 'email', m.email, 'telefone', m.telefone),
      'dados', coalesce(d.dados, '{}'::jsonb), 'atualizado_em', d.updated_at)
    into r
  from encomendas e left join clientes c on c.id = e.cliente_id left join empresas m on m.id = e.empresa_id
    left join encomenda_declaracoes d on d.encomenda_id = e.id
  where e.id = a.v_id;
  return r;
end $$;


ALTER FUNCTION "public"."declaracoes_ler"("p_codigo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."definir_limites_anexos"("p_fotos" integer DEFAULT NULL::integer, "p_documentos" integer DEFAULT NULL::integer) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if private.minha_empresa() is null or not private.papel_em(array['admin_empresa']) then raise exception 'Só o administrador da empresa define os limites de anexos.' using errcode = '42501'; end if;
  if coalesce(p_fotos, 1) < 1 or coalesce(p_documentos, 1) < 1 or coalesce(p_fotos, 1) > 1000 or coalesce(p_documentos, 1) > 1000 then
    raise exception 'Indique um número entre 1 e 1000, ou deixe vazio para não ter limite.'; end if;
  update empresas set limite_fotos = p_fotos, limite_documentos = p_documentos where id = private.minha_empresa();
  return public.limites_anexos(private.minha_empresa());
end $$;


ALTER FUNCTION "public"."definir_limites_anexos"("p_fotos" integer, "p_documentos" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."definir_logotipo"("p_logotipo" "text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_emp uuid := private.minha_empresa();
begin
  if v_emp is null or not private.papel_em(array['admin_empresa']) then raise exception 'Só o administrador da empresa altera o logótipo.' using errcode = '42501'; end if;
  if coalesce(p_logotipo, '') = '' then raise exception 'Escolha uma imagem PNG, JPEG ou WebP.'; end if;
  insert into empresas_marca (empresa_id, logotipo) values (v_emp, p_logotipo)
    on conflict (empresa_id) do update set logotipo = excluded.logotipo, atualizado_em = now();
end $$;


ALTER FUNCTION "public"."definir_logotipo"("p_logotipo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."emitir_documento"("p_encomenda" "text", "p_tipo" "text", "p_pagamento" "text" DEFAULT NULL::"text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas; pg uuid; falta text; d documentos_emitidos;
begin
  select * into e from encomendas where codigo = upper(trim(p_encomenda));
  if not found or e.empresa_id is distinct from private.minha_empresa() then raise exception 'Encomenda não encontrada nesta empresa.'; end if;
  if not private.papel_em(private.documento_papeis(p_tipo)) then raise exception 'A sua função não pode emitir este documento.' using errcode = '42501'; end if;
  if p_tipo = 'pagamento' then select id into pg from pagamentos where codigo = p_pagamento and encomenda_id = e.id; end if;
  falta := private.documento_pode(p_tipo, e.id, pg);
  if falta is not null then raise exception '%', falta; end if;
  d := private.documento_emitir(p_tipo, e.id, pg, null, false);
  return jsonb_build_object('id', d.id, 'numero', d.numero, 'versao', d.versao);
end $$;


ALTER FUNCTION "public"."emitir_documento"("p_encomenda" "text", "p_tipo" "text", "p_pagamento" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."encomenda_expedicao"("p_encomenda" "uuid", "p_navio" "text", "p_viagem" "text", "p_partida" "date", "p_chegada" "date" DEFAULT NULL::"date") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas;
begin
  e := private.encomenda_da_empresa(p_encomenda, array['admin_empresa','operador','armazem']);
  if length(trim(coalesce(p_navio, ''))) < 2 or length(trim(coalesce(p_viagem, ''))) < 1 or p_partida is null then raise exception 'Indique o navio, a viagem e a data prevista de partida.'; end if;
  if p_chegada is not null and p_chegada < p_partida then raise exception 'A chegada prevista não pode ser antes da partida.'; end if;
  update encomendas set navio = trim(p_navio), viagem = trim(p_viagem), partida_prevista = p_partida, chegada_prevista = p_chegada where id = e.id;
  perform private.encomenda_nota(e, 'Expedição: navio ' || trim(p_navio) || ', viagem ' || trim(p_viagem) || ', partida ' || to_char(p_partida, 'DD/MM/YYYY') ||
    coalesce(', chegada ' || to_char(p_chegada, 'DD/MM/YYYY'), ''));
end $$;


ALTER FUNCTION "public"."encomenda_expedicao"("p_encomenda" "uuid", "p_navio" "text", "p_viagem" "text", "p_partida" "date", "p_chegada" "date") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."encomenda_ficha"("p_codigo" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas; adm boolean := private.e_admin_plataforma(); papel papel_funcionario := private.meu_papel(); r jsonb;
  pago numeric; comissao numeric; regra regras_comissao; ordem text[] := array['aprovacao','agendamento','recolha','armazenamento','expedicao','em_transito','destino','disponivel','entregue'];
begin
  select * into e from encomendas where codigo = upper(trim(p_codigo)) or id::text = trim(p_codigo);
  if not found then raise exception 'Encomenda não encontrada.'; end if;
  if not adm and private.minha_empresa() is distinct from e.empresa_id then raise exception 'Sem permissão para esta encomenda.'; end if;
  select coalesce(sum(case when tipo = 'reembolso' then -valor else valor end), 0) into pago from pagamentos where encomenda_id = e.id and estado = 'pago';
  select * into regra from regras_comissao c where c.ativa and (c.empresa_id = e.empresa_id or c.empresa_id is null) order by (c.empresa_id is null), c.updated_at desc limit 1;
  comissao := case when (e.preco_detalhe ->> 'comissao') is not null then (e.preco_detalhe ->> 'comissao')::numeric when regra.id is null then null when regra.tipo_valor = 'percentagem' then round(e.preco_total * regra.valor / 100, 2) else regra.valor end;
  r := jsonb_build_object(
    'encomenda', to_jsonb(e) - 'pin_validacao_hash',
    'prestador', (select coalesce(nome_comercial, nome) from empresas where id = e.empresa_id),
    'cliente', (select jsonb_build_object('nome', coalesce(c.nome, e.cliente_nome), 'email', c.email, 'telefone', coalesce(c.telefone, e.cliente_telefone), 'nif', coalesce(c.nif, e.cliente_nif))
                  from (select 1) x left join clientes c on c.id = e.cliente_id),
    'simulacao', (select jsonb_build_object('codigo', s.codigo, 'em', s.created_at) from simulacoes s where s.id = e.simulacao_id),
    'proposta', (select jsonb_build_object('preco', p.preco, 'estado', p.estado, 'em', p.respondida_em) from propostas p where p.id = e.proposta_id),
    'chegou_em', (select jsonb_object_agg(para, em) from (select h.para::text para, min(h.created_at) em from encomenda_historico h where h.encomenda_id = e.id group by h.para) t),
    'armazem', (select to_jsonb(ra) || jsonb_build_object('armazem', a.nome) from recibos_armazem ra left join armazens a on a.id = ra.armazem_id where ra.encomenda_id = e.id),
    'entrega', (select to_jsonb(en) from entregas en where en.encomenda_id = e.id),
    'tarefa_destino', (select jsonb_build_object('estado', t.estado, 'notas', t.notas, 'data', t.data) from trabalhos_terreno t where t.encomenda_id = e.id and t.tipo = 'processamento_destino' order by t.created_at desc limit 1),
    'documentos', (select coalesce(jsonb_agg(jsonb_build_object('id', d.id, 'nome', d.nome, 'categoria', d.categoria, 'mime', d.mime, 'caminho', d.storage_path, 'em', d.created_at) order by d.created_at), '[]'::jsonb)
                     from documentos d where d.encomenda_id = e.id and d.verificado),
    'pagamentos', (select coalesce(jsonb_agg(jsonb_build_object('codigo', pg.codigo, 'tipo', pg.tipo, 'valor', pg.valor, 'estado', pg.estado, 'metodo', pg.metodo, 'pago_em', pg.pago_em, 'em', pg.created_at) order by pg.created_at), '[]'::jsonb)
                     from pagamentos pg where pg.encomenda_id = e.id),
    'financeiro', jsonb_build_object('preco', e.preco_total, 'pago', pago, 'em_divida', greatest(e.preco_total - pago, 0), 'comissao', comissao,
                     'comissao_regra', case when regra.id is null then null when regra.tipo_valor = 'percentagem' then regra.valor || ' %' else regra.valor || ' € fixo' end,
                     'pendentes', (select count(*) from pagamentos pg where pg.encomenda_id = e.id and pg.estado in ('pendente','parcial'))),
    'historico', (select coalesce(jsonb_agg(jsonb_build_object('de', h.de, 'para', h.para, 'em', h.created_at, 'responsavel', coalesce(h.responsavel, f.nome), 'prestador', h.prestador,
                     'nota', h.nota, 'motivo_excecao', h.motivo_excecao, 'documentos', (select jsonb_agg(d.nome) from documentos d where d.id = any (h.documentos))) order by h.id), '[]'::jsonb)
                     from encomenda_historico h left join funcionarios f on f.id = h.user_id where h.encomenda_id = e.id),
    'ocorrencias', (select coalesce(jsonb_agg(jsonb_build_object('codigo', o.codigo, 'tipo', o.tipo, 'gravidade', o.gravidade, 'estado', o.estado, 'descricao', o.descricao, 'resolucao', o.resolucao, 'em', o.created_at) order by o.created_at), '[]'::jsonb)
                     from ocorrencias o where o.encomenda_id = e.id),
    'proximos', (select coalesce(jsonb_agg(jsonb_build_object('para', t.para, 'permitido', papel is not null and papel = any (t.papeis) and not adm,
                     'excecao', t.de = 'aprovacao' and t.para = 'armazenamento', 'falta', to_jsonb(private.encomenda_falta(e, t.para, case when t.de = 'aprovacao' and t.para = 'armazenamento' then 'motivo a indicar' end)))
                     order by array_position(ordem, t.para::text) nulls last), '[]'::jsonb)
                     from encomenda_transicoes t where t.de = e.estado and t.para <> 'cancelada' and not (t.de = 'destino' and t.para = 'entregue')),
    'pode_cancelar', exists (select 1 from encomenda_transicoes t where t.de = e.estado and t.para = 'cancelada' and papel = any (t.papeis)),
    'papel', coalesce(papel::text, case when adm then 'administracao' end));
  return r;
end $$;


ALTER FUNCTION "public"."encomenda_ficha"("p_codigo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."encomenda_levantamento"("p_encomenda" "uuid", "p_identificacao" "text", "p_documento" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas;
begin
  e := private.encomenda_da_empresa(p_encomenda, array['admin_empresa','operador','operador_terreno']);
  if e.estado <> 'disponivel' then raise exception 'O levantamento só se confirma com a encomenda Disponível.'; end if;
  if length(trim(coalesce(p_identificacao, ''))) < 3 then raise exception 'Indique a identificação de quem levanta.'; end if;
  if p_documento is null or not exists (select 1 from documentos d where d.id = p_documento and d.empresa_id = e.empresa_id) then raise exception 'Anexe o comprovativo de entrega assinado.'; end if;
  insert into entregas (encomenda_id, identificacao, assinatura_documento_id, entregue_por, entregue_em) values (e.id, trim(p_identificacao), p_documento, auth.uid(), now())
  on conflict (encomenda_id) do update set identificacao = excluded.identificacao, assinatura_documento_id = excluded.assinatura_documento_id, entregue_por = auth.uid(), entregue_em = now(), updated_at = now();
  perform private.encomenda_nota(e, 'Levantamento confirmado: ' || trim(p_identificacao));
end $$;


ALTER FUNCTION "public"."encomenda_levantamento"("p_encomenda" "uuid", "p_identificacao" "text", "p_documento" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."encomenda_processamento_destino"("p_encomenda" "uuid", "p_nota" "text" DEFAULT NULL::"text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas;
begin
  e := private.encomenda_da_empresa(p_encomenda, array['admin_empresa','operador','armazem']);
  if e.estado <> 'destino' then raise exception 'O processamento no destino faz-se depois de confirmar a chegada.'; end if;
  update trabalhos_terreno set estado = 'concluida', notas = coalesce(nullif(trim(p_nota), ''), notas) where encomenda_id = e.id and tipo = 'processamento_destino' and estado <> 'concluida';
  if not found then raise exception 'Não há tarefa de processamento por concluir.'; end if;
  perform private.encomenda_nota(e, 'Processamento no destino concluído' || coalesce(': ' || nullif(trim(p_nota), ''), '.'));
end $$;


ALTER FUNCTION "public"."encomenda_processamento_destino"("p_encomenda" "uuid", "p_nota" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."encomenda_rececao_armazem"("p_encomenda" "uuid", "p_quantidade" integer, "p_conferida" boolean, "p_ocorrencias" "text" DEFAULT NULL::"text", "p_localizacao" "text" DEFAULT NULL::"text", "p_armazem" "uuid" DEFAULT NULL::"uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas;
begin
  e := private.encomenda_da_empresa(p_encomenda, array['admin_empresa','operador','armazem']);
  if p_quantidade is null or p_quantidade < 0 then raise exception 'Indique a quantidade recebida.'; end if;
  if e.quantidade is not null and p_quantidade <> e.quantidade and length(trim(coalesce(p_ocorrencias, ''))) < 5 then
    raise exception 'A quantidade recebida (%) é diferente da prevista (%). Descreva a ocorrência.', p_quantidade, e.quantidade; end if;
  insert into recibos_armazem (encomenda_id, armazem_id, confirmado, carga_conferida, localizacao, ocorrencias, confirmado_por, confirmado_em, quantidade_recebida)
    values (e.id, p_armazem, true, coalesce(p_conferida, false), nullif(trim(p_localizacao), ''), nullif(trim(p_ocorrencias), ''), auth.uid(), now(), p_quantidade)
  on conflict (encomenda_id) do update set armazem_id = coalesce(excluded.armazem_id, recibos_armazem.armazem_id), confirmado = true, carga_conferida = excluded.carga_conferida,
    localizacao = coalesce(excluded.localizacao, recibos_armazem.localizacao), ocorrencias = excluded.ocorrencias, confirmado_por = auth.uid(), confirmado_em = now(),
    quantidade_recebida = excluded.quantidade_recebida, updated_at = now();
  perform private.encomenda_nota(e, 'Receção no armazém: ' || p_quantidade || ' volume(s)' || case when p_conferida then ', carga conferida' else '' end ||
    coalesce('. Ocorrências: ' || nullif(trim(p_ocorrencias), ''), ''));
end $$;


ALTER FUNCTION "public"."encomenda_rececao_armazem"("p_encomenda" "uuid", "p_quantidade" integer, "p_conferida" boolean, "p_ocorrencias" "text", "p_localizacao" "text", "p_armazem" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."encomenda_retomar"("p_codigo" "text", "p_nota" "text" DEFAULT NULL::"text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare a record;
begin
  select * into a from private.ocorrencia_encomenda(p_codigo);
  if a.v_cliente or not private.ocorrencia_gestor() then raise exception 'Sem permissão para retomar a encomenda.'; end if;
  if not (a.v_enc).suspensa then raise exception 'A encomenda não está suspensa.'; end if;
  update encomendas set suspensa = false, suspensa_motivo = null, suspensa_em = null where id = (a.v_enc).id;
  insert into encomenda_historico (encomenda_id, empresa_id, de, para, nota, user_id) values ((a.v_enc).id, (a.v_enc).empresa_id, (a.v_enc).estado, (a.v_enc).estado, 'Retomada' || coalesce(': ' || nullif(trim(p_nota), ''), ''), auth.uid());
  if (a.v_enc).cliente_id is not null then insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values ((a.v_enc).cliente_id, 'ocorrencia', 'A encomenda ' || p_codigo || ' foi retomada', coalesce(nullif(trim(p_nota), ''), 'O processo continua.'), 'encomendas', (a.v_enc).id); end if;
end $$;


ALTER FUNCTION "public"."encomenda_retomar"("p_codigo" "text", "p_nota" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."encomenda_suspender"("p_codigo" "text", "p_motivo" "text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare a record;
begin
  select * into a from private.ocorrencia_encomenda(p_codigo);
  if a.v_cliente or not private.ocorrencia_gestor() then raise exception 'Sem permissão para suspender a encomenda.'; end if;
  if length(trim(coalesce(p_motivo, ''))) < 3 then raise exception 'Indique o motivo da suspensão.'; end if;
  if (a.v_enc).estado in ('entregue','cancelada') then raise exception 'Não é possível suspender uma encomenda %.', (a.v_enc).estado; end if;
  update encomendas set suspensa = true, suspensa_motivo = left(trim(p_motivo), 300), suspensa_em = now() where id = (a.v_enc).id;
  insert into encomenda_historico (encomenda_id, empresa_id, de, para, nota, user_id) values ((a.v_enc).id, (a.v_enc).empresa_id, (a.v_enc).estado, (a.v_enc).estado, 'Suspensa: ' || left(trim(p_motivo), 300), auth.uid());
  if (a.v_enc).cliente_id is not null then insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values ((a.v_enc).cliente_id, 'ocorrencia', 'A encomenda ' || p_codigo || ' está suspensa', left(trim(p_motivo), 300), 'encomendas', (a.v_enc).id); end if;
end $$;


ALTER FUNCTION "public"."encomenda_suspender"("p_codigo" "text", "p_motivo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."encomendas_diretas_lista"() RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select coalesce(jsonb_agg(x order by x->>'created_at' desc), '[]'::jsonb) from (
    select to_jsonb(e) || jsonb_build_object(
      'prestador', coalesce(em.nome_comercial, em.nome),
      'cliente_nome', coalesce(c.nome, u.email),
      'cliente_email', case when private.e_admin_plataforma() or e.cliente_id = auth.uid() or e.estado = 'aceite' then coalesce(c.email, u.email) end,
      'cliente_telefone', case when private.e_admin_plataforma() or e.cliente_id = auth.uid() or e.estado = 'aceite' then c.telefone end,
      'documento', (select jsonb_build_object('nome', d.nome, 'caminho', d.storage_path, 'mime', d.mime, 'verificado', d.verificado) from documentos d where d.id = e.documento_id),
      'anexos', (select coalesce(jsonb_agg(jsonb_build_object('nome', d.nome, 'caminho', d.storage_path, 'mime', d.mime, 'nota', a.nota, 'em', a.created_at) order by a.id), '[]'::jsonb)
                   from encomendas_diretas_anexos a join documentos d on d.id = a.documento_id where a.encomenda_id = e.id),
      'historico', (select coalesce(jsonb_agg(jsonb_build_object('estado', h.estado, 'papel', h.papel, 'nota', h.nota, 'em', h.created_at) order by h.id), '[]'::jsonb)
                      from encomendas_diretas_historico h where h.encomenda_id = e.id)) as x
      from encomendas_diretas e join empresas em on em.id = e.empresa_id
      left join clientes c on c.id = e.cliente_id left join auth.users u on u.id = e.cliente_id
     where private.ed_visivel(e)) t $$;


ALTER FUNCTION "public"."encomendas_diretas_lista"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."entrar_por_email"() RETURNS TABLE("tipo" "text", "mensagem" "text", "empresa_id" "uuid", "empresa_nome" "text", "empresa_nome_registo" "text", "empresa_nif" "text", "papel" "public"."papel_funcionario", "funcionario_nome" "text", "email" "text", "valida_ate" timestamp with time zone)
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare f funcionarios; e empresas; v_validade timestamptz := now() + interval '12 hours';
begin
  if auth.uid() is null then raise exception 'Sem sessão iniciada.'; end if;
  if exists (select 1 from administradores_plataforma a where a.user_id = auth.uid()) then
    return query select 'equipa'::text, null::text, null::uuid, null::text, null::text, null::text, null::papel_funcionario, null::text, null::text, null::timestamptz; return;
  end if;
  select * into f from funcionarios where id = auth.uid();
  if not found then
    return query select 'cliente'::text, null::text, null::uuid, null::text, null::text, null::text, null::papel_funcionario, null::text, null::text, null::timestamptz; return;
  end if;
  select * into e from empresas where id = f.empresa_id;
  if not f.ativo then
    return query select 'recusado'::text, 'Esta conta de funcionário está desativada. Contacte o administrador da empresa.'::text,
      null::uuid, null::text, null::text, null::text, null::papel_funcionario, null::text, null::text, null::timestamptz; return;
  end if;
  if e.estado = 'pendente' then
    return query select 'recusado'::text, 'O registo da empresa aguarda validação da administração.'::text,
      null::uuid, null::text, null::text, null::text, null::papel_funcionario, null::text, null::text, null::timestamptz; return;
  end if;
  if e.estado <> 'aprovada' then
    return query select 'recusado'::text, 'A empresa não está autorizada a aceder à plataforma.'::text,
      null::uuid, null::text, null::text, null::text, null::papel_funcionario, null::text, null::text, null::timestamptz; return;
  end if;
  if f.papel = 'admin_empresa' then
    return query select 'admin_empresa'::text, null::text, e.id, coalesce(e.nome_comercial, e.nome), e.nome, e.nif, f.papel, f.nome, f.email, null::timestamptz; return;
  end if;
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (auth.uid(), f.empresa_id, v_validade)
  on conflict (user_id) do update set empresa_id = excluded.empresa_id, valida_ate = excluded.valida_ate;
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id)
    values (f.empresa_id, auth.uid(), f.papel::text, 'abrir_sessao_funcionario_email', 'funcionarios', auth.uid()::text);
  return query select 'funcionario'::text, null::text, e.id, coalesce(e.nome_comercial, e.nome), e.nome, e.nif, f.papel, f.nome, f.email, v_validade;
end $$;


ALTER FUNCTION "public"."entrar_por_email"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."enviar_simulacao"("p_simulacao" "uuid", "p_empresa" "uuid") RETURNS "public"."simulacoes"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_sim simulacoes; m jsonb; v_preco numeric;
begin
  select * into v_sim from simulacoes where id = p_simulacao for update;
  if not found or v_sim.cliente_id is distinct from auth.uid() then raise exception 'Simulação inexistente.'; end if;
  if v_sim.estado <> 'rascunho' then raise exception 'A simulação já foi enviada (%).', v_sim.estado; end if;
  if not exists (select 1 from empresas_disponiveis e where e.id = p_empresa) then raise exception 'Este prestador não está disponível.'; end if;
  m := private.motor_preco_v(p_empresa, null, v_sim.origem, v_sim.destino, v_sim.tipo_carga, v_sim.quantidade, v_sim.peso_kg, v_sim.volume_m3,
         case when v_sim.recolha_na_morada then private.km_recolha(p_empresa, v_sim.recolha_lat, v_sim.recolha_lon, coalesce(nullif(v_sim.recolha_kms ->> p_empresa::text, '')::numeric, v_sim.recolha_distancia_km)) else 0 end,
         v_sim.descricao, v_sim.viatura, v_sim.valor_declarado);
  if (m ->> 'disponivel')::boolean then v_preco := (m ->> 'preco_final')::numeric; end if;
  update simulacoes set estado = 'enviada', empresa_destinatario_id = p_empresa, enviada_em = now(), preco_estimado = v_preco,
         moeda_estimada = coalesce(m ->> 'moeda', 'EUR'), tarifa_estimada_id = (m ->> 'tarifa_id')::uuid, preco_detalhe = case when v_preco is not null then m end
   where id = v_sim.id returning * into v_sim;
  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (p_empresa, 'nova_simulacao', case when v_preco is null then 'Novo pedido de cotação' else 'Nova simulação recebida' end,
            case when v_preco is null then 'De ' || v_sim.origem || ' para ' || v_sim.destino || ': ' || coalesce(m ->> 'mensagem', 'ainda não tem tarifa para este pedido.') || ' Indique o preço ao aceitar.' end,
            'simulacoes', v_sim.id);
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, depois)
    values (p_empresa, auth.uid(), 'cliente', 'enviar_simulacao', 'simulacoes', v_sim.id::text,
            jsonb_build_object('preco_estimado', v_preco, 'tarifa', m ->> 'tarifa_id', 'tarifa_viatura', m ->> 'tarifa_viatura_id', 'origem_tarifa', m ->> 'origem_tarifa', 'pedido_cotacao', v_preco is null));
  return v_sim;
end $$;


ALTER FUNCTION "public"."enviar_simulacao"("p_simulacao" "uuid", "p_empresa" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."equipa_plataforma"() RETURNS TABLE("user_id" "uuid", "nome" "text", "email" "text", "papel" "text", "ativo" boolean, "created_at" timestamp with time zone, "sou_eu" boolean)
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if not private.e_admin_plataforma() then raise exception 'Sem permissão.'; end if;
  return query select a.user_id, a.nome, a.email, a.papel, a.ativo, a.created_at, a.user_id = auth.uid()
                 from administradores_plataforma a order by a.ativo desc, a.nome;
end $$;


ALTER FUNCTION "public"."equipa_plataforma"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."espaco_definir_acordado"("p_empresa" "uuid", "p_gb" numeric) RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if not private.e_admin_plataforma() then raise exception 'Sem permissão.'; end if;
  if p_gb is not null and (p_gb <= 0 or p_gb > 10000) then raise exception 'Indique um valor entre 0,1 e 10 000 GB.'; end if;
  update empresas set armazenamento_gb_acordado = p_gb where id = p_empresa;
end $$;


ALTER FUNCTION "public"."espaco_definir_acordado"("p_empresa" "uuid", "p_gb" numeric) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."espaco_empresas"() RETURNS TABLE("empresa_id" "uuid", "nome" "text", "plano" "text", "usado" bigint, "limite" bigint, "acordado_gb" numeric)
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if not private.e_admin_plataforma() then raise exception 'Sem permissão.'; end if;
  return query select e.id, coalesce(e.nome_comercial, e.nome),
    (select p.nome from subscricoes s join planos p on p.id = s.plano_id where s.empresa_id = e.id order by (s.estado = 'ativa') desc, s.created_at desc limit 1),
    private.espaco_usado(e.id::text), private.espaco_limite_empresa(e.id), e.armazenamento_gb_acordado
  from empresas e where e.estado = 'aprovada' order by 4 desc, 2;
end $$;


ALTER FUNCTION "public"."espaco_empresas"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."espaco_ficheiros"() RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_emp uuid := private.minha_empresa(); v_usado bigint; v_lim bigint; v_pct int; v_tit text;
begin
  if auth.uid() is null then raise exception 'Sessão inválida.'; end if;
  if v_emp is not null then v_usado := private.espaco_usado(v_emp::text); v_lim := private.espaco_limite_empresa(v_emp);
  else v_usado := private.espaco_usado(auth.uid()::text); v_lim := 1073741824; end if;
  v_pct := floor(100.0 * v_usado / greatest(v_lim, 1));
  if v_emp is not null and v_pct >= 80 then
    v_tit := case when v_pct >= 100 then 'Espaço de ficheiros esgotado' else 'Espaço de ficheiros quase cheio' end;
    if not exists (select 1 from notificacoes where empresa_id = v_emp and tipo = 'espaco' and titulo = v_tit and created_at > now() - interval '30 days') then
      insert into notificacoes (empresa_id, tipo, titulo, corpo) values (v_emp, 'espaco', v_tit,
        format('A empresa usa %s%% do espaço de ficheiros do plano. %s', v_pct,
          case when v_pct >= 100 then 'Novos documentos ficam bloqueados até libertar espaço ou mudar de plano.' else 'Considere mudar de plano antes de chegar ao limite.' end));
      if v_pct >= 100 then insert into notificacoes (para_plataforma, tipo, titulo, corpo, referencia_tabela, referencia_id)
        values (true, 'espaco', 'Empresa sem espaço de ficheiros', (select coalesce(nome_comercial, nome) from empresas where id = v_emp) || ' chegou ao limite do plano.', 'empresas', v_emp); end if;
    end if;
  end if;
  return jsonb_build_object('tipo', case when v_emp is null then 'cliente' else 'empresa' end, 'usado', v_usado, 'limite', v_lim, 'percentagem', v_pct);
end $$;


ALTER FUNCTION "public"."espaco_ficheiros"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."esquecer_dispositivos"() RETURNS integer
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_n int;
begin
  if auth.uid() is null then return 0; end if;
  update dispositivos_confiaveis set valida_ate = now() where user_id = auth.uid() and valida_ate > now();
  get diagnostics v_n = row_count;
  insert into auditoria (user_id, acao, entidade, entidade_id, depois)
    values (auth.uid(), 'dispositivos_esquecidos', 'dispositivos_confiaveis', auth.uid()::text, jsonb_build_object('quantos', v_n));
  return v_n;
end $$;


ALTER FUNCTION "public"."esquecer_dispositivos"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."estado_codigo_reserva"() RETURNS TABLE("tem" boolean, "criado_em" timestamp with time zone, "usado_em" timestamp with time zone)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select true, c.criado_em, c.usado_em from codigos_reserva c where c.user_id = auth.uid()
  union all select false, null, null where not exists (select 1 from codigos_reserva where user_id = auth.uid()) $$;


ALTER FUNCTION "public"."estado_codigo_reserva"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."gerar_codigo_reserva"() RETURNS "text"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_alf text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; v_b bytea := extensions.gen_random_bytes(16); v_c text := ''; i int;
begin
  if auth.uid() is null then raise exception 'SESSAO_INVALIDA'; end if;
  if coalesce(auth.jwt() ->> 'aal', '') <> 'aal2' then
    raise exception 'MFA_NECESSARIO: confirme primeiro o código da aplicação de autenticação.'; end if;
  for i in 0..15 loop
    v_c := v_c || substr(v_alf, (get_byte(v_b, i) % 32) + 1, 1);
    if i in (3, 7, 11) then v_c := v_c || '-'; end if;
  end loop;
  insert into codigos_reserva (user_id, hash) values (auth.uid(), extensions.crypt(v_c, extensions.gen_salt('bf', 10)))
  on conflict (user_id) do update set hash = excluded.hash, criado_em = now(), usado_em = null, usos = 0;
  insert into auditoria (user_id, acao, entidade, entidade_id) values (auth.uid(), 'codigo_reserva_gerado', 'codigos_reserva', auth.uid()::text);
  return v_c;
end $$;


ALTER FUNCTION "public"."gerar_codigo_reserva"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."gerar_segredo_webhook"() RETURNS "text"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_emp uuid := private.minha_empresa(); s text := 'whsec_' || encode(extensions.gen_random_bytes(24), 'hex'); n text;
begin
  if v_emp is null or not private.papel_em(array['admin_empresa']) then raise exception 'Só o administrador da empresa gera o segredo.' using errcode = '42501'; end if;
  if not exists (select 1 from integracoes_webhook where empresa_id = v_emp) then raise exception 'Grave primeiro o endereço da integração.'; end if;
  n := 'webhook_' || v_emp;
  if exists (select 1 from vault.secrets where name = n) then update vault.secrets set secret = s where name = n;
  else perform vault.create_secret(s, n, 'Segredo do webhook da empresa'); end if;
  update integracoes_webhook set segredo_gerado_em = now(), atualizado_em = now() where empresa_id = v_emp;
  return s;
end $$;


ALTER FUNCTION "public"."gerar_segredo_webhook"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."guardar_armazens"("p_armazens" "jsonb") RETURNS integer
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_emp uuid := private.minha_empresa(); a jsonb; n int := 0; v_id uuid;
begin
  if v_emp is null or not private.papel_em(array['admin_empresa', 'armazem']) then raise exception 'Só o administrador da empresa gere os armazéns.' using errcode = '42501'; end if;
  if jsonb_typeof(p_armazens) <> 'array' or jsonb_array_length(p_armazens) > 50 then raise exception 'Lista de armazéns inválida.'; end if;
  update armazens set ativo = false where empresa_id = v_emp;
  for a in select * from jsonb_array_elements(p_armazens) loop
    if coalesce(trim(a ->> 'morada'), '') = '' then continue; end if;
    select id into v_id from armazens where empresa_id = v_emp and lower(trim(morada)) = lower(trim(a ->> 'morada')) limit 1;
    if v_id is null then
      insert into armazens (empresa_id, nome, morada, latitude, longitude, ativo)
      values (v_emp, coalesce(nullif(trim(a ->> 'nome'), ''), 'Armazém'), trim(a ->> 'morada'), nullif(a ->> 'lat', '')::numeric, nullif(a ->> 'lon', '')::numeric, true);
    else
      update armazens set nome = coalesce(nullif(trim(a ->> 'nome'), ''), nome), ativo = true,
             latitude = coalesce(nullif(a ->> 'lat', '')::numeric, latitude), longitude = coalesce(nullif(a ->> 'lon', '')::numeric, longitude) where id = v_id;
    end if;
    v_id := null; n := n + 1;
  end loop;
  return n;
end $$;


ALTER FUNCTION "public"."guardar_armazens"("p_armazens" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."guardar_config_pagamentos"("p_mb_key" "text", "p_mbway_key" "text", "p_antiphishing" "text", "p_ativo" boolean, "p_sandbox" boolean) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $_$
declare v_emp uuid := private.minha_empresa(); limpa text;
begin
  if not private.papel_em(array['admin_empresa']) then raise exception 'Só o administrador da empresa altera os pagamentos.'; end if;
  foreach limpa in array array[p_mb_key, p_mbway_key] loop
    if nullif(trim(limpa), '') is not null and trim(limpa) !~ '^[A-Za-z0-9-]{6,40}$' then raise exception 'Chave ifthenpay com formato inválido.'; end if;
  end loop;
  if nullif(trim(p_antiphishing), '') is not null and length(trim(p_antiphishing)) < 12 then raise exception 'A chave anti-phishing deve ter pelo menos 12 caracteres.'; end if;
  insert into empresa_pagamentos_config (empresa_id) values (v_emp) on conflict (empresa_id) do nothing;
  update empresa_pagamentos_config set
    mb_key = coalesce(nullif(trim(p_mb_key), ''), mb_key), mbway_key = coalesce(nullif(trim(p_mbway_key), ''), mbway_key),
    chave_antiphishing = coalesce(nullif(trim(p_antiphishing), ''), chave_antiphishing),
    ativo = coalesce(p_ativo, ativo), sandbox = coalesce(p_sandbox, sandbox), updated_at = now()
  where empresa_id = v_emp;
  if p_ativo and exists (select 1 from empresa_pagamentos_config where empresa_id = v_emp
                         and (chave_antiphishing is null or (mb_key is null and mbway_key is null))) then
    raise exception 'Para ativar indique a chave anti-phishing e pelo menos uma chave (Multibanco ou MB WAY).'; end if;
  insert into auditoria (empresa_id, user_id, acao, entidade, entidade_id) values (v_emp, auth.uid(), 'config_pagamentos', 'empresas', v_emp::text);
  return public.ver_config_pagamentos();
end $_$;


ALTER FUNCTION "public"."guardar_config_pagamentos"("p_mb_key" "text", "p_mbway_key" "text", "p_antiphishing" "text", "p_ativo" boolean, "p_sandbox" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."guardar_recomendacao_pesos"("p" "jsonb", "p_motivo" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $_$
declare k text; n jsonb := '{}'; soma int := 0; antes jsonb := public.recomendacao_pesos();
begin
  if not private.e_admin_plataforma() then raise exception 'Só a administração Elolog define os pesos da recomendação.' using errcode = '42501'; end if;
  if length(trim(coalesce(p_motivo, ''))) < 5 then raise exception 'Explique o motivo da alteração (fica registado).'; end if;
  foreach k in array array['preco','fiabilidade','prazo','servicos'] loop
    if coalesce(p ->> k, '') !~ '^\d{1,3}$' or (p ->> k)::int > 100 then raise exception 'O peso «%» tem de ser um número inteiro de 0 a 100.', k; end if;
    n := n || jsonb_build_object(k, (p ->> k)::int); soma := soma + (p ->> k)::int;
  end loop;
  if soma <> 100 then raise exception 'Os pesos têm de somar 100 (somam %).', soma; end if;
  insert into private.plataforma_config (chave, valor) values ('recomendacao_pesos', n::text)
  on conflict (chave) do update set valor = excluded.valor;
  insert into auditoria (user_id, papel, acao, entidade, antes, depois, motivo)
  values (auth.uid(), 'admin_plataforma', 'pesos_recomendacao', 'plataforma_config', antes, n, trim(p_motivo));
  return n;
end $_$;


ALTER FUNCTION "public"."guardar_recomendacao_pesos"("p" "jsonb", "p_motivo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."here_uso_mes"() RETURNS TABLE("tipo" "text", "total" integer)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select tipo, total from here_uso where mes = to_char(now() at time zone 'Europe/Lisbon', 'YYYY-MM') and private.e_admin_plataforma() $$;


ALTER FUNCTION "public"."here_uso_mes"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."iniciar_percurso"("p_trabalho" "uuid", "p_lat" numeric, "p_lon" numeric, "p_precisao" integer DEFAULT NULL::integer, "p_previsto_ate" timestamp with time zone DEFAULT NULL::timestamp with time zone) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare t trabalhos_terreno; v_outra text;
begin
  t := private.trabalho_meu(p_trabalho);
  if t.estado not in ('planeada', 'em_curso') then raise exception 'Este serviço já está fechado.'; end if;
  if p_previsto_ate is not null and (p_previsto_ate < now() - interval '1 day' or p_previsto_ate > now() + interval '14 days') then raise exception 'Hora combinada inválida.'; end if;
  select upper(case when o.tipo = 'entrega' then 'ENT-' else 'REC-' end || left(o.id::text, 5)) || coalesce(' (' || e.codigo || ')', '') into v_outra
    from trabalhos_seguimento s join trabalhos_terreno o on o.id = s.trabalho_id left join encomendas e on e.id = s.encomenda_id
   where s.operador_id = coalesce(t.operador_id, auth.uid()) and s.trabalho_id <> t.id and s.terminado_em is null and o.estado = 'em_curso'
     and s.atualizado_em > now() - interval '12 hours' limit 1;
  if v_outra is not null then raise exception 'Termine primeiro a rota %: só pode ter uma rota a decorrer.', v_outra; end if;
  update trabalhos_terreno set estado = 'em_curso', operador_id = coalesce(operador_id, auth.uid()), updated_at = now() where id = t.id;
  insert into trabalhos_seguimento (trabalho_id, empresa_id, encomenda_id, operador_id, lat, lon, precisao_m, previsto_ate)
  values (t.id, t.empresa_id, t.encomenda_id, coalesce(t.operador_id, auth.uid()), p_lat, p_lon, p_precisao, p_previsto_ate)
  on conflict (trabalho_id) do update set lat = excluded.lat, lon = excluded.lon, precisao_m = excluded.precisao_m, atualizado_em = now(), terminado_em = null,
    previsto_ate = coalesce(excluded.previsto_ate, trabalhos_seguimento.previsto_ate), alerta_sinal_em = null;
  perform private.emitir_evento(t.empresa_id, 'percurso.iniciado', (select codigo from encomendas where id = t.encomenda_id), jsonb_build_object('servico', t.tipo, 'previsto_ate', p_previsto_ate));
  return jsonb_build_object('ok', true);
end $$;


ALTER FUNCTION "public"."iniciar_percurso"("p_trabalho" "uuid", "p_lat" numeric, "p_lon" numeric, "p_precisao" integer, "p_previsto_ate" timestamp with time zone) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."lembrar_dispositivo"("p_nome" "text" DEFAULT NULL::"text") RETURNS "text"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_token text; v_n int;
begin
  if auth.uid() is null or not private.sessao_reforcada() then return null; end if;
  v_token := encode(extensions.gen_random_bytes(32), 'hex');
  insert into dispositivos_confiaveis (user_id, resumo, nome)
    values (auth.uid(), encode(extensions.digest(v_token, 'sha256'), 'hex'), left(coalesce(p_nome, ''), 120));
  select count(*) into v_n from dispositivos_confiaveis where user_id = auth.uid() and valida_ate > now();
  if v_n > 5 then
    update dispositivos_confiaveis set valida_ate = now() where id in (
      select id from dispositivos_confiaveis where user_id = auth.uid() and valida_ate > now() order by criado_em limit v_n - 5);
  end if;
  insert into auditoria (user_id, acao, entidade, entidade_id, depois)
    values (auth.uid(), 'dispositivo_lembrado', 'dispositivos_confiaveis', auth.uid()::text, jsonb_build_object('nome', left(coalesce(p_nome, ''), 120)));
  return v_token;
end $$;


ALTER FUNCTION "public"."lembrar_dispositivo"("p_nome" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."limites_anexos"("p_empresa" "uuid" DEFAULT NULL::"uuid") RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select jsonb_build_object('fotos', e.limite_fotos, 'documentos', e.limite_documentos)
    from empresas e
   where e.id = coalesce(p_empresa, private.minha_empresa())
     and (e.id = private.minha_empresa() or exists (select 1 from empresas_disponiveis d where d.id = e.id) or private.e_admin_plataforma()) $$;


ALTER FUNCTION "public"."limites_anexos"("p_empresa" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."logotipo_empresa"("p_empresa" "uuid") RETURNS "text"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select logotipo from empresas_marca where empresa_id = p_empresa $$;


ALTER FUNCTION "public"."logotipo_empresa"("p_empresa" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."minhas_comissoes"() RETURNS TABLE("nome" "text", "tipo_valor" "text", "valor" numeric, "metodo" "text", "rota_origem" "text", "rota_destino" "text", "inicio" "date", "fim" "date", "promocional" boolean, "apresentacao" "text", "geral" boolean)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select c.nome, c.tipo_valor::text, c.valor, c.metodo::text, c.rota_origem, c.rota_destino, c.inicio, c.fim, c.promocional, c.apresentacao, c.empresa_id is null
    from regras_comissao c
   where private.minha_empresa() is not null and private.papel_em(array['admin_empresa','financeiro'])
     and c.ativa and (c.fim is null or c.fim >= current_date) and (c.empresa_id is null or c.empresa_id = private.minha_empresa())
   order by (c.empresa_id is not null) desc, c.prioridade desc $$;


ALTER FUNCTION "public"."minhas_comissoes"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."navios_na_rota"("p_sentido" "text" DEFAULT NULL::"text", "p_texto" "text" DEFAULT NULL::"text") RETURNS TABLE("mmsi" "text", "nome" "text", "imo" "text", "destino" "text", "eta" timestamp with time zone, "sentido" "text", "latitude" double precision, "longitude" double precision, "visto_em" timestamp with time zone, "velocidade_nos" numeric, "posicao_em" timestamp with time zone)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select r.mmsi, r.nome, r.imo, r.destino, r.eta, r.sentido,
         coalesce(p.latitude, r.latitude), coalesce(p.longitude, r.longitude), r.visto_em, p.velocidade_nos, p.posicao_em
    from navios_rota r left join navios_posicoes p on p.mmsi = r.mmsi
   where auth.uid() is not null
     and r.visto_em > now() - interval '21 days'
     and (p_sentido is null or r.sentido = p_sentido)
     and (nullif(trim(coalesce(p_texto, '')), '') is null
          or concat_ws(' ', r.nome, r.imo, r.mmsi, r.destino) ilike '%' || left(trim(p_texto), 60) || '%')
   order by coalesce(r.eta, r.visto_em + interval '30 days'), r.nome
   limit 100 $$;


ALTER FUNCTION "public"."navios_na_rota"("p_sentido" "text", "p_texto" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."navios_sao_tome"("p_texto" "text" DEFAULT NULL::"text") RETURNS TABLE("mmsi" "text", "nome" "text", "imo" "text", "estado" "text", "sentido" "text", "destino" "text", "eta" timestamp with time zone, "evento_em" timestamp with time zone, "tipo_txt" "text", "bandeira" "text", "gt" integer, "latitude" double precision, "longitude" double precision, "visto_em" timestamp with time zone, "fonte" "text")
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select r.mmsi, r.nome, r.imo, coalesce(r.estado, 'a_caminho'), r.sentido, r.destino, r.eta, r.evento_em, r.tipo_txt, r.bandeira, r.gt,
         coalesce(p.latitude, r.latitude), coalesce(p.longitude, r.longitude), r.visto_em, r.fonte
    from navios_rota r left join navios_posicoes p on p.mmsi = r.mmsi
   where auth.uid() is not null
     and ((r.fonte = 'myshiptracking' and ((r.estado in ('a_caminho', 'no_porto') and r.visto_em > now() - interval '24 hours')
                                          or (r.estado = 'partiu' and r.evento_em > now() - interval '10 days')))
          or (r.fonte <> 'myshiptracking' and r.visto_em > now() - interval '21 days'))
     and (nullif(trim(coalesce(p_texto, '')), '') is null
          or concat_ws(' ', r.nome, r.imo, r.mmsi, r.tipo_txt, r.bandeira) ilike '%' || left(trim(p_texto), 60) || '%')
   order by case coalesce(r.estado, 'a_caminho') when 'no_porto' then 0 when 'a_caminho' then 1 else 2 end,
            coalesce(r.eta, r.evento_em), r.nome
   limit 150 $$;


ALTER FUNCTION "public"."navios_sao_tome"("p_texto" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."navios_stp"("p_texto" "text" DEFAULT NULL::"text") RETURNS TABLE("mmsi" "text", "nome" "text", "imo" "text", "estado" "text", "sentido" "text", "destino" "text", "eta" timestamp with time zone, "evento_em" timestamp with time zone, "tipo_txt" "text", "bandeira" "text", "gt" integer, "latitude" double precision, "longitude" double precision, "visto_em" timestamp with time zone, "local" "text")
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select r.mmsi, r.nome, r.imo, coalesce(r.estado, 'a_caminho'), r.sentido, r.destino, r.eta, r.evento_em, r.tipo_txt, r.bandeira, r.gt,
         coalesce(p.latitude, r.latitude), coalesce(p.longitude, r.longitude), r.visto_em, r.local
    from navios_rota r left join navios_posicoes p on p.mmsi = r.mmsi
   where auth.uid() is not null and r.fonte = 'myshiptracking'
     and ((r.estado in ('a_caminho', 'no_porto') and r.visto_em > now() - interval '36 hours')
          or (r.estado = 'partiu' and coalesce(r.evento_em, r.visto_em) > now() - interval '30 days'))
     and (nullif(trim(coalesce(p_texto, '')), '') is null
          or concat_ws(' ', r.nome, r.imo, r.mmsi, r.destino, r.local, r.tipo_txt, r.bandeira) ilike '%' || left(trim(p_texto), 60) || '%')
   order by case coalesce(r.estado, 'a_caminho') when 'no_porto' then 0 when 'a_caminho' then 1 else 2 end,
            case when r.estado = 'partiu' then null else coalesce(r.eta, r.visto_em) end, r.evento_em desc nulls last, r.nome
   limit 200 $$;


ALTER FUNCTION "public"."navios_stp"("p_texto" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."ocorrencia_atualizar"("p_id" "uuid", "p_estado" "text" DEFAULT NULL::"text", "p_tipo" "text" DEFAULT NULL::"text", "p_gravidade" "text" DEFAULT NULL::"text", "p_responsavel" "uuid" DEFAULT NULL::"uuid", "p_resolucao" "text" DEFAULT NULL::"text", "p_comunicar" boolean DEFAULT NULL::boolean, "p_nota" "text" DEFAULT NULL::"text") RETURNS "public"."ocorrencias"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare o ocorrencias; v_nota text[] := '{}';
begin
  select * into o from ocorrencias where id = p_id for update;
  if o.id is null or o.empresa_id is distinct from private.minha_empresa() or not private.ocorrencia_gestor() then raise exception 'Sem permissão para esta ocorrência.'; end if;
  if o.estado = 'encerrada' then raise exception 'A ocorrência já está encerrada.'; end if;
  if p_responsavel is not null and not exists (select 1 from funcionarios where id = p_responsavel and empresa_id = o.empresa_id and ativo) then raise exception 'O responsável tem de ser um funcionário ativo da empresa.'; end if;
  if p_estado in ('resolvida','encerrada') and length(trim(coalesce(p_resolucao, o.resolucao, ''))) < 3 then raise exception 'Descreva a resolução antes de resolver ou encerrar.'; end if;
  if p_estado is not null and p_estado <> o.estado then v_nota := v_nota || ('Estado: ' || p_estado); end if;
  if p_tipo is not null and p_tipo <> o.tipo then v_nota := v_nota || ('Tipo: ' || p_tipo); end if;
  if p_gravidade is not null and p_gravidade <> o.gravidade then v_nota := v_nota || ('Gravidade: ' || p_gravidade); end if;
  if p_responsavel is not null and p_responsavel is distinct from o.responsavel_id then v_nota := v_nota || ('Responsável: ' || coalesce((select nome from funcionarios where id = p_responsavel), '?')); end if;
  if nullif(trim(p_resolucao), '') is not null then v_nota := v_nota || 'Resolução registada'::text; end if;
  if p_comunicar and not o.visivel_cliente then v_nota := v_nota || 'Comunicada ao cliente'::text; end if;
  update ocorrencias set estado = coalesce(p_estado, estado), tipo = coalesce(p_tipo, tipo), gravidade = coalesce(p_gravidade, gravidade),
    responsavel_id = coalesce(p_responsavel, responsavel_id), resolucao = coalesce(nullif(trim(p_resolucao), ''), resolucao),
    visivel_cliente = visivel_cliente or coalesce(p_comunicar, false), updated_at = now(),
    encerrada_em = case when coalesce(p_estado, estado) = 'encerrada' then now() else encerrada_em end
  where id = p_id returning * into o;
  insert into ocorrencia_registos (ocorrencia_id, user_id, acao, nota) values (o.id, auth.uid(), coalesce(nullif(array_to_string(v_nota, ' · '), ''), 'Nota'), nullif(left(trim(coalesce(p_nota, '')), 500), ''));
  if o.visivel_cliente and (p_comunicar or p_estado in ('resolvida','encerrada')) then
    perform private.ocorrencia_avisar_cliente(o, 'Ocorrência ' || o.codigo || ' — ' || case o.estado when 'resolvida' then 'resolvida' when 'encerrada' then 'encerrada' else 'atualização' end,
      coalesce(o.resolucao, o.descricao));
  end if;
  return o;
end $$;


ALTER FUNCTION "public"."ocorrencia_atualizar"("p_id" "uuid", "p_estado" "text", "p_tipo" "text", "p_gravidade" "text", "p_responsavel" "uuid", "p_resolucao" "text", "p_comunicar" boolean, "p_nota" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."ocorrencia_criar"("p_codigo" "text", "p_descricao" "text", "p_tipo" "text" DEFAULT 'outro'::"text", "p_gravidade" "text" DEFAULT 'media'::"text", "p_suspender" boolean DEFAULT false, "p_visivel_cliente" boolean DEFAULT false) RETURNS "public"."ocorrencias"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare a record; o ocorrencias;
begin
  select * into a from private.ocorrencia_encomenda(p_codigo);
  if not a.v_cliente and not private.ocorrencia_gestor() then raise exception 'Sem permissão para registar ocorrências.'; end if;
  if (select count(*) from ocorrencias where aberta_por = auth.uid() and created_at > now() - interval '1 hour') >= 20 then raise exception 'Demasiadas ocorrências seguidas. Aguarde.'; end if;
  insert into ocorrencias (encomenda_id, empresa_id, tipo, gravidade, descricao, visivel_cliente, suspendeu, aberta_por, aberta_por_cliente)
  values ((a.v_enc).id, (a.v_enc).empresa_id, case when a.v_cliente then 'outro' else coalesce(p_tipo, 'outro') end, case when a.v_cliente then 'media' else coalesce(p_gravidade, 'media') end,
    trim(p_descricao), a.v_cliente or coalesce(p_visivel_cliente, false), not a.v_cliente and coalesce(p_suspender, false), auth.uid(), a.v_cliente)
  returning * into o;
  insert into ocorrencia_registos (ocorrencia_id, user_id, acao, nota) values (o.id, auth.uid(), case when a.v_cliente then 'Comunicada pelo cliente' else 'Registada' end, left(trim(p_descricao), 300));
  if a.v_cliente then
    insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (o.empresa_id, 'ocorrencia', 'Ocorrência comunicada pelo cliente — ' || p_codigo, left(trim(p_descricao), 300), 'encomendas', o.encomenda_id);
  else
    if o.visivel_cliente then perform private.ocorrencia_avisar_cliente(o, 'Ocorrência na encomenda ' || p_codigo, trim(p_descricao)); end if;
    if o.suspendeu and not (a.v_enc).suspensa then perform public.encomenda_suspender(p_codigo, 'Ocorrência ' || o.codigo || ': ' || left(trim(p_descricao), 200)); end if;
  end if;
  return o;
end $$;


ALTER FUNCTION "public"."ocorrencia_criar"("p_codigo" "text", "p_descricao" "text", "p_tipo" "text", "p_gravidade" "text", "p_suspender" boolean, "p_visivel_cliente" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."ocorrencias_da_encomenda"("p_codigo" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare a record;
begin
  select * into a from private.ocorrencia_encomenda(p_codigo);
  return jsonb_build_object('suspensa', (a.v_enc).suspensa, 'motivo', (a.v_enc).suspensa_motivo, 'cliente', a.v_cliente,
    'pode_gerir', not a.v_cliente and private.ocorrencia_gestor(),
    'equipa', case when a.v_cliente then '[]'::jsonb else coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'nome', f.nome) order by f.nome) from funcionarios f where f.empresa_id = (a.v_enc).empresa_id and f.ativo), '[]') end,
    'lista', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'codigo', o.codigo, 'tipo', o.tipo, 'gravidade', o.gravidade, 'estado', o.estado, 'descricao', o.descricao,
        'resolucao', o.resolucao, 'responsavel', (select nome from funcionarios where id = o.responsavel_id), 'responsavel_id', o.responsavel_id, 'visivel_cliente', o.visivel_cliente,
        'suspendeu', o.suspendeu, 'do_cliente', o.aberta_por_cliente, 'criada', o.created_at,
        'registos', case when a.v_cliente then '[]'::jsonb else coalesce((select jsonb_agg(jsonb_build_object('acao', r.acao, 'nota', r.nota, 'quando', r.created_at,
            'quem', coalesce((select nome from funcionarios where id = r.user_id), (select nome from clientes where id = r.user_id), 'Sistema')) order by r.created_at) from ocorrencia_registos r where r.ocorrencia_id = o.id), '[]') end)
      order by o.created_at desc, o.codigo desc) from ocorrencias o where o.encomenda_id = (a.v_enc).id and (not a.v_cliente or o.visivel_cliente)), '[]'));
end $$;


ALTER FUNCTION "public"."ocorrencias_da_encomenda"("p_codigo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."pagamento_resumo"("p_encomenda" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare en encomendas; v_pago numeric; v_falta numeric; v_n int;
begin
  select * into en from encomendas where codigo = p_encomenda and cliente_id = auth.uid();
  if en.id is null then raise exception 'Encomenda não encontrada.'; end if;
  select coalesce(sum(valor), 0), count(*) into v_pago, v_n from pagamentos
   where encomenda_id = en.id and estado = 'pago' and tipo <> 'reembolso';
  v_falta := greatest(0, round(coalesce(en.preco_total, 0) - v_pago, 2));
  return jsonb_build_object('total', coalesce(en.preco_total, 0), 'pago', v_pago, 'falta', v_falta, 'pagamentos', v_n,
    'minimo', private.prestacao_minima(en.preco_total, v_falta),
    'online', exists (select 1 from empresa_pagamentos_config where empresa_id = en.empresa_id and ativo));
end $$;


ALTER FUNCTION "public"."pagamento_resumo"("p_encomenda" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."painel_administracao"("p_dias" integer DEFAULT 30) RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_ini timestamptz;
  v_res jsonb;
begin
  if not private.e_admin_plataforma() then raise exception 'Apenas a administração da plataforma.'; end if;
  if p_dias is null or p_dias not in (7, 14, 30, 60, 90, 180) then raise exception 'Período inválido: use 7, 30 ou 90 dias (ou o dobro, para comparar com o período anterior).'; end if;
  v_ini := now() - make_interval(days => p_dias);

  select jsonb_build_object(
    'gerado_em', now(),
    'periodo_dias', p_dias,

    'prestadores', (select jsonb_build_object(
        'ativos',              count(*) filter (where estado = 'aprovada'),
        'pendentes',           count(*) filter (where estado = 'pendente'),
        'suspensos',           count(*) filter (where estado = 'suspensa'),
        'recusados',           count(*) filter (where estado = 'rejeitada'),
        'pendentes_mais_48h',  count(*) filter (where estado = 'pendente' and created_at < now() - interval '48 hours'),
        'novos_periodo',       count(*) filter (where created_at >= v_ini))
      from empresas),

    -- receita recorrente mensal: subscrições ativas (as anuais a 1/12)
    'subscricoes', (select jsonb_build_object(
        'mrr',                     coalesce(sum(case when periodicidade = 'anual' then valor / 12 else valor end) filter (where estado = 'ativa'), 0),
        'ativas',                  count(*) filter (where estado = 'ativa'),
        'pagamentos_por_confirmar', count(*) filter (where estado = 'pendente' and pago_em is null),
        'valor_por_confirmar',     coalesce(sum(valor) filter (where estado = 'pendente' and pago_em is null), 0))
      from subscricoes),

    -- recibos internos emitidos ao confirmar pagamentos
    'receita', (select jsonb_build_object(
        'periodo', coalesce(sum(valor) filter (where tipo = 'recibo' and estado = 'paga' and emitida_em >= v_ini), 0),
        'mes',     coalesce(sum(valor) filter (where tipo = 'recibo' and estado = 'paga' and emitida_em >= date_trunc('month', now())), 0))
      from faturas_plataforma),

    'clientes', (select jsonb_build_object('total', count(*), 'novos_periodo', count(*) filter (where created_at >= v_ini)) from clientes),

    'funil', jsonb_build_object(
        'simulacoes', (select count(*) from simulacoes where estado <> 'rascunho' and enviada_em >= v_ini),
        'propostas',  (select count(*) from propostas where created_at >= v_ini),
        'aceites',    (select count(*) from propostas where estado = 'aceite' and created_at >= v_ini),
        'encomendas', (select count(*) from encomendas where created_at >= v_ini),
        'entregues',  (select count(*) from encomendas where estado = 'entregue' and created_at >= v_ini)),

    -- todos os estados aparecem, mesmo a zero (a ordem do fluxo é a do enum)
    'pipeline', (select jsonb_object_agg(e::text, coalesce(c.n, 0))
                   from unnest(enum_range(null::estado_encomenda)) e
                   left join (select estado, count(*) as n from encomendas group by estado) c on c.estado = e),

    'encomendas', (select jsonb_build_object(
        'em_curso',            count(*) filter (where estado not in ('entregue', 'cancelada')),
        'valor_em_curso',      coalesce(sum(preco_total) filter (where estado not in ('entregue', 'cancelada')), 0),
        'valor_periodo',       coalesce(sum(preco_total) filter (where created_at >= v_ini and estado <> 'cancelada'), 0),
        'paradas_mais_7d',     count(*) filter (where estado not in ('entregue', 'cancelada') and updated_at < now() - interval '7 days'),
        'canceladas_periodo',  count(*) filter (where estado = 'cancelada' and created_at >= v_ini))
      from encomendas),

    'rotas', coalesce((select jsonb_agg(r) from (
        select origem, destino, count(*) as pedidos, round(avg(preco_estimado), 2) as preco_medio
          from simulacoes where estado <> 'rascunho' and enviada_em >= v_ini
         group by origem, destino order by count(*) desc, origem, destino limit 5) r), '[]'::jsonb),

    'top_prestadores', coalesce((select jsonb_agg(t) from (
        select e.nome, count(*) as encomendas, coalesce(sum(o.preco_total), 0) as valor
          from encomendas o join empresas e on e.id = o.empresa_id
         where o.created_at >= v_ini and o.estado <> 'cancelada'
         group by e.nome order by count(*) desc, e.nome limit 5) t), '[]'::jsonb),

    -- últimas 8 semanas (segunda a domingo), incluindo a corrente
    'serie_semanal', (select jsonb_agg(s order by s.semana) from (
        select to_char(w, 'YYYY-MM-DD') as semana,
               (select count(*) from encomendas o where o.created_at >= w and o.created_at < w + interval '7 days') as encomendas,
               (select coalesce(sum(o.preco_total), 0) from encomendas o
                 where o.created_at >= w and o.created_at < w + interval '7 days' and o.estado <> 'cancelada') as valor
          from generate_series(date_trunc('week', now()) - interval '7 weeks', date_trunc('week', now()), interval '1 week') w) s),

    'apoio', (select jsonb_build_object('abertos', count(*) filter (where estado <> 'resolvido'),
                                        'escalados', count(*) filter (where estado = 'escalado')) from tickets),

    -- sem motivos nem dados pessoais: só o tipo de ação, quem agiu (papel), a empresa e quando
    'atividade', coalesce((select jsonb_agg(a) from (
        select au.acao, au.papel, e.nome as empresa, au.created_at
          from auditoria au left join empresas e on e.id = au.empresa_id
         order by au.created_at desc limit 8) a), '[]'::jsonb)
  ) into v_res;

  return v_res;
end $$;


ALTER FUNCTION "public"."painel_administracao"("p_dias" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."painel_vivo"() RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_hoje date := current_date; r jsonb;
  k_com numeric; k_planos numeric; k_media numeric; k_curso int; k_novas int; k_novas_ant int;
  k_prazo_n int; k_prazo_ok int; k_prazo_ant_n int; k_prazo_ant_ok int; k_risco numeric; k_risco_n int; k_atras int;
begin
  if not private.e_admin_plataforma() then raise exception 'Apenas a administração da plataforma.'; end if;
  with pg as (select p.empresa_id, p.pago_em::date d, sum(case when p.tipo = 'reembolso' then -p.valor else p.valor end) v
                from pagamentos p where p.estado = 'pago' and p.pago_em >= v_hoje - 14 group by 1, 2),
       c as (select pg.d, case when rc.tipo_valor = 'percentagem' then pg.v * rc.valor / 100 when rc.tipo_valor = 'fixo' then rc.valor else 0 end com
               from pg left join lateral (select * from regras_comissao x where x.ativa and (x.empresa_id = pg.empresa_id or x.empresa_id is null)
                                          order by (x.empresa_id is null), x.updated_at desc limit 1) rc on true)
  select coalesce(sum(com) filter (where d = v_hoje), 0), coalesce(sum(com) filter (where d < v_hoje), 0) / 14 into k_com, k_media from c;
  select coalesce(sum(valor), 0) into k_planos from faturas_plataforma where tipo = 'recibo' and estado = 'paga' and emitida_em::date = v_hoje;
  k_media := k_media + coalesce((select sum(valor) from faturas_plataforma where tipo = 'recibo' and estado = 'paga'
                                  and emitida_em::date >= v_hoje - 14 and emitida_em::date < v_hoje), 0) / 14;
  select count(*) filter (where estado not in ('entregue', 'cancelada')),
         count(*) filter (where created_at >= now() - interval '30 days'),
         count(*) filter (where created_at >= now() - interval '60 days' and created_at < now() - interval '30 days'),
         count(*) filter (where estado not in ('entregue', 'cancelada') and coalesce(chegada_prevista, data_prevista) < v_hoje)
    into k_curso, k_novas, k_novas_ant, k_atras from encomendas;
  select count(*) filter (where en.entregue_em >= now() - interval '30 days'),
         count(*) filter (where en.entregue_em >= now() - interval '30 days' and en.entregue_em::date <= coalesce(e.chegada_prevista, e.data_prevista, en.entregue_em::date)),
         count(*) filter (where en.entregue_em >= now() - interval '60 days' and en.entregue_em < now() - interval '30 days'),
         count(*) filter (where en.entregue_em >= now() - interval '60 days' and en.entregue_em < now() - interval '30 days'
                          and en.entregue_em::date <= coalesce(e.chegada_prevista, e.data_prevista, en.entregue_em::date))
    into k_prazo_n, k_prazo_ok, k_prazo_ant_n, k_prazo_ant_ok
    from entregas en join encomendas e on e.id = en.encomenda_id and e.estado = 'entregue';
  select coalesce(sum(valor), 0), count(*) into k_risco, k_risco_n from pagamentos where estado in ('pendente', 'parcial') and tipo <> 'reembolso';
  r := jsonb_build_object('gerado_em', now(),
    'kpis', jsonb_build_object(
      'receita_hoje', round(k_com + k_planos, 2), 'comissoes_hoje', round(k_com, 2), 'planos_hoje', k_planos, 'receita_media_14d', round(k_media, 2),
      'em_curso', k_curso, 'novas_30d', k_novas, 'novas_30d_anteriores', k_novas_ant,
      'prazo_pct', case when k_prazo_n > 0 then round(k_prazo_ok * 100.0 / k_prazo_n, 1) end,
      'prazo_pct_anterior', case when k_prazo_ant_n > 0 then round(k_prazo_ant_ok * 100.0 / k_prazo_ant_n, 1) end,
      'risco_valor', k_risco, 'risco_pagamentos', k_risco_n, 'atrasadas', k_atras),
    'viagens', coalesce((select jsonb_agg(v order by v->>'partida') from (
      select jsonb_build_object('navio', e.navio, 'viagem', e.viagem, 'origem', mode() within group (order by e.origem), 'destino', mode() within group (order by e.destino),
        'encomendas', count(*), 'codigos', jsonb_agg(e.codigo order by e.codigo), 'partida', min(e.partida_prevista), 'chegada', max(e.chegada_prevista),
        'em_transito', bool_or(e.estado = 'em_transito'), 'atrasada', bool_or(e.estado <> 'destino' and e.chegada_prevista < v_hoje),
        'prestadores', (select jsonb_agg(distinct coalesce(em.nome_comercial, em.nome)) from encomendas e2 join empresas em on em.id = e2.empresa_id
                         where e2.navio = e.navio and coalesce(e2.viagem, '') = coalesce(e.viagem, '') and e2.estado in ('expedicao', 'em_transito')),
        'ais', (select jsonb_build_object('lat', p.latitude, 'lon', p.longitude, 'nos', p.velocidade_nos, 'eta', p.eta, 'em', p.posicao_em)
                  from navios_posicoes p where lower(p.nome) = lower(e.navio) and p.latitude is not null order by p.posicao_em desc nulls last limit 1)) v
        from encomendas e where e.estado in ('expedicao', 'em_transito') and coalesce(e.navio, '') <> ''
       group by e.navio, e.viagem) x), '[]'::jsonb),
    'portos', coalesce((select jsonb_agg(jsonb_build_object('cidade', cidade, 'n', n) order by n desc) from (
      select case when estado in ('em_transito', 'destino', 'disponivel') then destino else origem end cidade, count(*) n
        from encomendas where estado not in ('entregue', 'cancelada') group by 1) p where cidade is not null), '[]'::jsonb),
    'veiculos', coalesce((select jsonb_agg(jsonb_build_object('matricula', v.matricula, 'descricao', v.descricao, 'empresa', coalesce(em.nome_comercial, em.nome),
        'servicos_hoje', (select count(*) from trabalhos_terreno t where t.veiculo_id = v.id and t.data = v_hoje),
        'por_fazer', (select count(*) from trabalhos_terreno t where t.veiculo_id = v.id and t.data = v_hoje and t.estado::text <> 'concluida'))
        order by em.nome, v.matricula) from veiculos v join empresas em on em.id = v.empresa_id where v.ativo), '[]'::jsonb),
    'armazens', coalesce((select jsonb_agg(jsonb_build_object('nome', a.nome, 'morada', a.morada, 'empresa', coalesce(em.nome_comercial, em.nome),
        'encomendas', (select count(*) from recibos_armazem ra join encomendas e on e.id = ra.encomenda_id where ra.armazem_id = a.id and e.estado = 'armazenamento'),
        'volumes', (select coalesce(sum(ra.quantidade_recebida), 0) from recibos_armazem ra join encomendas e on e.id = ra.encomenda_id where ra.armazem_id = a.id and e.estado = 'armazenamento'))
        order by a.nome) from armazens a join empresas em on em.id = a.empresa_id where a.ativo), '[]'::jsonb),
    'recentes', coalesce((select jsonb_agg(x order by x->>'atualizada' desc) from (
      select jsonb_build_object('codigo', e.codigo, 'origem', e.origem, 'destino', e.destino, 'chegada', coalesce(e.chegada_prevista, e.data_prevista),
        'transporte', case when coalesce(e.navio, '') <> '' then e.navio || coalesce(' ' || e.viagem, '') end, 'prestador', coalesce(em.nome_comercial, em.nome),
        'cliente', coalesce(e.cliente_nome, c.nome), 'estado', e.estado, 'suspensa', e.suspensa,
        'atrasada', e.estado not in ('entregue', 'cancelada') and coalesce(e.chegada_prevista, e.data_prevista) < v_hoje,
        'pagamento_pendente', exists (select 1 from pagamentos p where p.encomenda_id = e.id and p.estado in ('pendente', 'parcial')), 'atualizada', e.updated_at) x
        from encomendas e join empresas em on em.id = e.empresa_id left join clientes c on c.id = e.cliente_id
       order by e.updated_at desc limit 20) t), '[]'::jsonb));
  return r;
end $$;


ALTER FUNCTION "public"."painel_vivo"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."pesquisa_maritima"("p_texto" "text" DEFAULT NULL::"text", "p_sentido" "text" DEFAULT NULL::"text", "p_de" "date" DEFAULT NULL::"date", "p_ate" "date" DEFAULT NULL::"date", "p_porto" "text" DEFAULT NULL::"text", "p_so_disponivel" boolean DEFAULT false, "p_por" "text" DEFAULT 'partida'::"text") RETURNS TABLE("id" "uuid", "navio" "text", "imo" "text", "mmsi" "text", "linha" "text", "viagem" "text", "sentido" "text", "porto_origem" "text", "porto_destino" "text", "partida" "date", "chegada" "date", "fecho_carga" "date", "estado" "text", "cont20_livres" integer, "cont40_livres" integer, "grupagem_m3" numeric, "aceita_viaturas" boolean, "notas" "text", "prestador" "text", "empresa_id" "uuid", "minha" boolean, "latitude" double precision, "longitude" double precision, "velocidade_nos" numeric, "destino_ais" "text", "eta_ais" timestamp with time zone, "posicao_em" timestamp with time zone)
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_t text := nullif(left(trim(coalesce(p_texto, '')), 60), ''); v_p text := nullif(left(trim(coalesce(p_porto, '')), 60), '');
        v_emp uuid := private.minha_empresa(); v_adm boolean := private.e_admin_plataforma();
begin
  if auth.uid() is null then raise exception 'SESSAO_INVALIDA'; end if;
  if p_sentido is not null and p_sentido not in ('PT-STP', 'STP-PT') then raise exception 'Sentido inválido.'; end if;
  return query
  with todas as (
    select v.id, v.navio, v.imo, v.mmsi, v.linha, v.viagem, v.sentido, v.porto_origem, v.porto_destino, v.partida, v.chegada, v.fecho_carga, v.estado,
           v.cont20_livres, v.cont40_livres, v.grupagem_m3, v.aceita_viaturas, v.notas, coalesce(e.nome_comercial, e.nome) as prestador, v.empresa_id,
           v.empresa_id = v_emp as minha, concat_ws(' ', e.nome, e.nome_comercial) as pesquisa_extra
      from viagens_maritimas v join empresas e on e.id = v.empresa_id and e.estado = 'aprovada'
     where v.publicada or v.empresa_id = v_emp or v_adm
    union all
    select g.id, g.navio, g.imo, g.mmsi, g.linha, g.viagem, g.sentido, g.porto_origem, g.porto_destino, g.partida, g.chegada, g.fecho_carga, g.estado,
           g.cont20_livres, g.cont40_livres, g.grupagem_m3, g.aceita_viaturas, g.notas, 'Elolog', null::uuid, v_adm, 'Elolog'
      from viagens_elolog g
     where g.publicada or v_adm)
  select t.id, t.navio, t.imo, t.mmsi, t.linha, t.viagem, t.sentido, t.porto_origem, t.porto_destino, t.partida, t.chegada, t.fecho_carga, t.estado,
         t.cont20_livres, t.cont40_livres, t.grupagem_m3, t.aceita_viaturas, t.notas, t.prestador, t.empresa_id, t.minha,
         p.latitude, p.longitude, p.velocidade_nos, p.destino, p.eta, p.posicao_em
    from todas t left join navios_posicoes p on p.mmsi = t.mmsi
   where (p_sentido is null or t.sentido = p_sentido)
     and (p_de is null or (case when p_por = 'chegada' then coalesce(t.chegada, t.partida) else t.partida end) >= p_de)
     and (p_ate is null or (case when p_por = 'chegada' then coalesce(t.chegada, t.partida) else t.partida end) <= p_ate)
     and (v_p is null or t.porto_origem ilike '%' || v_p || '%' or t.porto_destino ilike '%' || v_p || '%')
     and (v_t is null or concat_ws(' ', t.navio, t.imo, t.mmsi, t.linha, t.viagem, t.pesquisa_extra) ilike '%' || v_t || '%')
     and (not p_so_disponivel or (t.estado in ('aberta', 'planeada', 'atrasada') and (t.fecho_carga is null or t.fecho_carga >= current_date)
          and (coalesce(t.cont20_livres, 0) + coalesce(t.cont40_livres, 0) > 0 or coalesce(t.grupagem_m3, 0) > 0 or t.aceita_viaturas)))
   order by case when p_por = 'chegada' then coalesce(t.chegada, t.partida) else t.partida end, t.navio
   limit 200;
end $$;


ALTER FUNCTION "public"."pesquisa_maritima"("p_texto" "text", "p_sentido" "text", "p_de" "date", "p_ate" "date", "p_porto" "text", "p_so_disponivel" boolean, "p_por" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."plataforma_avisos"() RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object('id', d.id, 'tipo', d.tipo, 'titulo', d.titulo, 'texto', d.texto, 'ligacao', d.ligacao,
         'cor', d.cor, 'fundo', d.fundo, 'cor_titulo', d.cor_titulo, 'data', coalesce(d.inicio::timestamptz, d.created_at))
         order by (d.cor = 'vermelho') desc nulls last, d.created_at desc), '[]')
    from site_publicacoes d
   where auth.uid() is not null and d.tipo in ('aviso', 'novidade') and d.ativo and d.publico in ('plataforma', 'ambos')
     and (d.inicio is null or d.inicio <= current_date) and (d.fim is null or d.fim >= current_date)
     and (d.para = 'todos' or (d.para = 'prestadores' and private.minha_empresa() is not null)
          or (d.para = 'clientes' and private.minha_empresa() is null and not private.e_admin_plataforma()));
$$;


ALTER FUNCTION "public"."plataforma_avisos"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."pontos_recolha"() RETURNS TABLE("empresa_id" "uuid", "armazem" "text", "lat" numeric, "lon" numeric)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select a.empresa_id, a.nome, a.latitude, a.longitude from armazens a
   where a.ativo and a.latitude is not null and a.longitude is not null
     and (exists (select 1 from empresas_disponiveis d where d.id = a.empresa_id) or a.empresa_id = private.minha_empresa() or private.e_admin_plataforma()) $$;


ALTER FUNCTION "public"."pontos_recolha"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."precos_automaticos"("p_origem" "text", "p_destino" "text", "p_tipo_carga" "text" DEFAULT NULL::"text", "p_quantidade" integer DEFAULT 0, "p_peso_kg" numeric DEFAULT 0, "p_volume_m3" numeric DEFAULT 0, "p_recolha_km" numeric DEFAULT 0, "p_servico" "text" DEFAULT NULL::"text", "p_descricao" "text" DEFAULT NULL::"text") RETURNS TABLE("prestador_id" "uuid", "prestador_nome" "text", "disponivel" boolean, "preco_final" numeric, "taxa_servico" numeric, "moeda" character, "mensagem" "text")
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare r record; m jsonb;
begin
  if not exists (select 1 from clientes c where c.id = auth.uid()) and not private.e_admin_plataforma() then raise exception 'Apenas clientes autenticados.'; end if;
  if coalesce(trim(p_origem), '') = '' or coalesce(trim(p_destino), '') = '' then raise exception 'Indique origem e destino.'; end if;
  if least(coalesce(p_quantidade, 0), coalesce(p_peso_kg, 0), coalesce(p_volume_m3, 0), coalesce(p_recolha_km, 0)) < 0 then raise exception 'Valores negativos não são permitidos.'; end if;
  if length(coalesce(p_descricao, '')) > 1000 then raise exception 'A descrição é demasiado longa.'; end if;
  for r in select e.id, e.nome from empresas_disponiveis e order by e.nome loop
    m := private.motor_preco_d(r.id, p_servico, p_origem, p_destino, p_tipo_carga, p_quantidade, p_peso_kg, p_volume_m3, p_recolha_km, p_descricao);
    prestador_id := r.id; prestador_nome := r.nome; disponivel := (m ->> 'disponivel')::boolean;
    preco_final := (m ->> 'preco_final')::numeric; moeda := m ->> 'moeda'; mensagem := m ->> 'mensagem';
    taxa_servico := case when m ->> 'apresentacao' = 'separada' then (m ->> 'comissao')::numeric end;
    return next;
  end loop;
end $$;


ALTER FUNCTION "public"."precos_automaticos"("p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "p_quantidade" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_recolha_km" numeric, "p_servico" "text", "p_descricao" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."precos_comparar"("p" "jsonb") RETURNS TABLE("prestador_id" "uuid", "prestador_nome" "text", "disponivel" boolean, "confirmada" boolean, "preco_final" numeric, "taxa_servico" numeric, "moeda" "text", "mensagem" "text", "recolha_km" numeric, "prazo_dias" integer, "modalidade" "text", "servicos_incluidos" "text"[], "exclusoes" "text"[], "resumo" "jsonb", "fiabilidade" numeric, "avaliacoes" integer, "pontuacao" numeric, "criterios" "jsonb", "recomendado" boolean, "avisos" "text"[])
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare r record; m jsonb; km numeric; rec boolean := coalesce((p ->> 'recolha')::boolean, false); w jsonb := public.recomendacao_pesos();
        lat numeric := nullif(p ->> 'lat', '')::numeric; lon numeric := nullif(p ->> 'lon', '')::numeric; v jsonb := p -> 'viatura';
        linhas jsonb := '[]'; l jsonb; pmin numeric; dmin numeric; smax numeric; f jsonb; sp numeric; sd numeric; ss numeric; sf numeric; tot numeric; melhor uuid; av text[];
begin
  if not exists (select 1 from clientes c where c.id = auth.uid()) and not private.e_admin_plataforma() then raise exception 'Apenas clientes autenticados.'; end if;
  if coalesce(trim(p ->> 'origem'), '') = '' or coalesce(trim(p ->> 'destino'), '') = '' then raise exception 'Indique origem e destino.'; end if;
  if least(coalesce((p ->> 'quantidade')::numeric, 0), coalesce((p ->> 'peso_kg')::numeric, 0), coalesce((p ->> 'volume_m3')::numeric, 0), coalesce((p ->> 'km')::numeric, 0),
           coalesce((p ->> 'valor_declarado')::numeric, 0)) < 0 then raise exception 'Valores negativos não são permitidos.'; end if;
  if length(coalesce(p ->> 'descricao', '')) > 1000 then raise exception 'A descrição é demasiado longa.'; end if;
  if v = 'null'::jsonb then v := null; end if;
  if v is not null and (jsonb_typeof(v) <> 'object' or length(v::text) > 2000) then raise exception 'Dados da viatura inválidos.'; end if;
  for r in select e.id, e.nome from empresas_disponiveis e order by e.nome loop
    km := case when rec then private.km_recolha(r.id, lat, lon, coalesce(nullif(p -> 'kms' ->> r.id::text, '')::numeric, nullif(p ->> 'km', '')::numeric)) else 0 end;
    m := private.motor_preco_v(r.id, nullif(p ->> 'servico', ''), p ->> 'origem', p ->> 'destino', nullif(p ->> 'tipo_carga', ''), round(coalesce((p ->> 'quantidade')::numeric, 0))::int,
           coalesce((p ->> 'peso_kg')::numeric, 0), coalesce((p ->> 'volume_m3')::numeric, 0), km, nullif(p ->> 'descricao', ''), v, nullif(p ->> 'valor_declarado', '')::numeric);
    f := private.fiabilidade(r.id);
    linhas := linhas || jsonb_build_object('id', r.id, 'nome', r.nome, 'm', m, 'km', km, 'f', f);
  end loop;
  select min((x -> 'm' ->> 'preco_final')::numeric), min(nullif(x -> 'm' ->> 'prazo_dias', '')::numeric),
         max(coalesce(jsonb_array_length(x -> 'm' -> 'servicos_incluidos'), 0))
    into pmin, dmin, smax from jsonb_array_elements(linhas) x where (x -> 'm' ->> 'disponivel')::boolean;
  for l in select * from jsonb_array_elements(linhas) loop
    m := l -> 'm'; av := '{}';
    if (m ->> 'disponivel')::boolean then
      sp := round(100 * pmin / nullif((m ->> 'preco_final')::numeric, 0), 1);
      if nullif(m ->> 'prazo_dias', '') is null then sd := 50; av := array_append(av, 'Prazo não indicado pelo prestador.'); else sd := round(100 * dmin / (m ->> 'prazo_dias')::numeric, 1); end if;
      if smax = 0 then ss := 50; else ss := round(100 * coalesce(jsonb_array_length(m -> 'servicos_incluidos'), 0) / smax, 1); end if;
      if coalesce((l -> 'f' ->> 'n')::int, 0) >= 3 then sf := round(100 * (l -> 'f' ->> 'media')::numeric / 5, 1);
      else sf := 50; av := array_append(av, 'Ainda com poucas avaliações de clientes (' || coalesce(l -> 'f' ->> 'n', '0') || ').'); end if;
      tot := round(((w ->> 'preco')::numeric * sp + (w ->> 'fiabilidade')::numeric * sf + (w ->> 'prazo')::numeric * sd + (w ->> 'servicos')::numeric * ss) / 100, 1);
      linhas := (select jsonb_agg(case when y ->> 'id' = l ->> 'id' then y || jsonb_build_object('tot', tot, 'av', to_jsonb(av),
                  'crit', jsonb_build_object('preco', sp, 'fiabilidade', sf, 'prazo', sd, 'servicos', ss, 'pesos', w)) else y end) from jsonb_array_elements(linhas) y);
    end if;
  end loop;
  select (x ->> 'id')::uuid into melhor from jsonb_array_elements(linhas) x where x ? 'tot'
   order by (x ->> 'tot')::numeric desc, (x -> 'm' ->> 'preco_final')::numeric, x ->> 'nome' limit 1;
  for l in select * from jsonb_array_elements(linhas) loop
    m := l -> 'm';
    prestador_id := (l ->> 'id')::uuid; prestador_nome := l ->> 'nome'; disponivel := coalesce((m ->> 'disponivel')::boolean, false);
    confirmada := disponivel and coalesce((m ->> 'confirmada')::boolean, true); recolha_km := (l ->> 'km')::numeric;
    preco_final := (m ->> 'preco_final')::numeric; moeda := coalesce(m ->> 'moeda', 'EUR'); mensagem := m ->> 'mensagem';
    taxa_servico := case when m ->> 'apresentacao' = 'separada' then (m ->> 'comissao')::numeric end;
    prazo_dias := nullif(m ->> 'prazo_dias', '')::int; modalidade := m ->> 'modalidade';
    servicos_incluidos := array(select jsonb_array_elements_text(coalesce(m -> 'servicos_incluidos', '[]')));
    exclusoes := array(select jsonb_array_elements_text(coalesce(m -> 'exclusoes', '[]')));
    resumo := case when disponivel then jsonb_strip_nulls(jsonb_build_object('preco_base', m -> 'preco_base', 'taxas', m -> 'taxas', 'inoperacional', m -> 'inoperacional',
                'seguro', m -> 'seguro', 'custos_operacionais', m -> 'custos_operacionais', 'suplementos', m -> 'suplementos')) end;
    fiabilidade := (l -> 'f' ->> 'media')::numeric; avaliacoes := coalesce((l -> 'f' ->> 'n')::int, 0);
    pontuacao := (l ->> 'tot')::numeric; criterios := l -> 'crit'; recomendado := prestador_id = melhor;
    avisos := case when not disponivel then array['Pendente de confirmação: o prestador indica o preço depois do pedido.']
                   else array(select jsonb_array_elements_text(coalesce(l -> 'av', '[]'))) end;
    return next;
  end loop;
end $$;


ALTER FUNCTION "public"."precos_comparar"("p" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."precos_simulacao"("p" "jsonb") RETURNS TABLE("prestador_id" "uuid", "prestador_nome" "text", "disponivel" boolean, "preco_final" numeric, "taxa_servico" numeric, "moeda" character, "mensagem" "text", "recolha_km" numeric)
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare r record; m jsonb; km numeric; rec boolean := coalesce((p ->> 'recolha')::boolean, false);
        lat numeric := nullif(p ->> 'lat', '')::numeric; lon numeric := nullif(p ->> 'lon', '')::numeric;
begin
  if not exists (select 1 from clientes c where c.id = auth.uid()) and not private.e_admin_plataforma() then raise exception 'Apenas clientes autenticados.'; end if;
  if coalesce(trim(p ->> 'origem'), '') = '' or coalesce(trim(p ->> 'destino'), '') = '' then raise exception 'Indique origem e destino.'; end if;
  if least(coalesce((p ->> 'quantidade')::numeric, 0), coalesce((p ->> 'peso_kg')::numeric, 0), coalesce((p ->> 'volume_m3')::numeric, 0), coalesce((p ->> 'km')::numeric, 0)) < 0 then raise exception 'Valores negativos não são permitidos.'; end if;
  if length(coalesce(p ->> 'descricao', '')) > 1000 then raise exception 'A descrição é demasiado longa.'; end if;
  for r in select e.id, e.nome from empresas_disponiveis e order by e.nome loop
    km := case when rec then private.km_recolha(r.id, lat, lon, coalesce(nullif(p -> 'kms' ->> r.id::text, '')::numeric, nullif(p ->> 'km', '')::numeric)) else 0 end;
    m := private.motor_preco_d(r.id, nullif(p ->> 'servico', ''), p ->> 'origem', p ->> 'destino', nullif(p ->> 'tipo_carga', ''), round(coalesce((p ->> 'quantidade')::numeric, 0))::int,
                               coalesce((p ->> 'peso_kg')::numeric, 0), coalesce((p ->> 'volume_m3')::numeric, 0), km, nullif(p ->> 'descricao', ''));
    prestador_id := r.id; prestador_nome := r.nome; disponivel := (m ->> 'disponivel')::boolean; recolha_km := km;
    preco_final := (m ->> 'preco_final')::numeric; moeda := m ->> 'moeda'; mensagem := m ->> 'mensagem';
    taxa_servico := case when m ->> 'apresentacao' = 'separada' then (m ->> 'comissao')::numeric end;
    return next;
  end loop;
end $$;


ALTER FUNCTION "public"."precos_simulacao"("p" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."prestador_corrigir_simulacao"("p_simulacao" "uuid", "p_dados" "jsonb") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_emp uuid := private.minha_empresa(); v_papel text := private.meu_papel()::text; s simulacoes; n simulacoes; v_preco numeric;
begin
  if v_emp is null or v_papel not in ('admin_empresa', 'operador') then
    raise exception 'Só a administração ou a operação da empresa podem corrigir simulações.' using errcode = '42501'; end if;
  if jsonb_typeof(coalesce(p_dados, '{}'::jsonb)) <> 'object' then raise exception 'Dados inválidos.'; end if;
  select * into s from simulacoes where id = p_simulacao for update;
  if not found or s.empresa_destinatario_id is distinct from v_emp then raise exception 'Simulação não encontrada.' using errcode = '42501'; end if;
  if s.estado <> 'enviada' then raise exception 'Esta simulação já foi respondida e não pode ser corrigida.'; end if;
  if coalesce(trim(p_dados ->> 'origem'), s.origem) = '' or coalesce(trim(p_dados ->> 'destino'), s.destino) = '' then raise exception 'Indique a origem e o destino.'; end if;
  v_preco := nullif(p_dados ->> 'preco', '')::numeric;
  if v_preco is not null and (v_preco <= 0 or v_preco > 10000000) then raise exception 'Preço inválido.'; end if;
  if p_dados ? 'volumes' and (jsonb_typeof(p_dados -> 'volumes') <> 'array' or jsonb_array_length(p_dados -> 'volumes') > 200) then raise exception 'Lista de volumes inválida.'; end if;
  update simulacoes set
    origem = coalesce(left(nullif(trim(p_dados ->> 'origem'), ''), 200), origem),
    destino = coalesce(left(nullif(trim(p_dados ->> 'destino'), ''), 200), destino),
    tipo_carga = coalesce(left(nullif(trim(p_dados ->> 'tipo_carga'), ''), 120), tipo_carga),
    descricao = coalesce(left(nullif(trim(p_dados ->> 'descricao'), ''), 1000), descricao),
    quantidade = coalesce(nullif(p_dados ->> 'quantidade', '')::numeric::int, quantidade),
    peso_kg = coalesce(nullif(p_dados ->> 'peso_kg', '')::numeric, peso_kg),
    volume_m3 = coalesce(nullif(p_dados ->> 'volume_m3', '')::numeric, volume_m3),
    volumes = case when p_dados ? 'volumes' then p_dados -> 'volumes' else volumes end,
    data_prevista = coalesce(nullif(p_dados ->> 'data_prevista', '')::date, data_prevista),
    recolha_na_morada = coalesce((p_dados ->> 'recolha')::boolean, recolha_na_morada),
    morada_recolha = case when p_dados ? 'morada_recolha' then left(nullif(trim(p_dados ->> 'morada_recolha'), ''), 300) else morada_recolha end,
    recolha_distancia_km = coalesce(nullif(p_dados ->> 'recolha_km', '')::numeric, recolha_distancia_km),
    remetente = case when jsonb_typeof(p_dados -> 'remetente') = 'object' then remetente || (p_dados -> 'remetente') else remetente end,
    destinatario = case when jsonb_typeof(p_dados -> 'destinatario') = 'object' then destinatario || (p_dados -> 'destinatario') else destinatario end,
    valor_declarado = case when p_dados ? 'valor_declarado' then nullif(p_dados ->> 'valor_declarado', '')::numeric else valor_declarado end,
    observacoes = case when p_dados ? 'observacoes' then left(nullif(trim(p_dados ->> 'observacoes'), ''), 1000) else observacoes end,
    preco_estimado = coalesce(v_preco, preco_estimado)
  where id = p_simulacao returning * into n;
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, antes, depois, motivo)
    values (v_emp, auth.uid(), v_papel, 'corrigir_simulacao', 'simulacoes', s.id::text,
            jsonb_build_object('origem', s.origem, 'destino', s.destino, 'peso_kg', s.peso_kg, 'volume_m3', s.volume_m3, 'preco', s.preco_estimado, 'data_prevista', s.data_prevista),
            jsonb_build_object('origem', n.origem, 'destino', n.destino, 'peso_kg', n.peso_kg, 'volume_m3', n.volume_m3, 'preco', n.preco_estimado, 'data_prevista', n.data_prevista),
            left(nullif(trim(p_dados ->> 'nota'), ''), 500));
  insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (s.cliente_id, 'simulacao_corrigida', 'O prestador corrigiu o seu pedido ' || s.codigo,
            'Reveja os dados atualizados' || case when n.preco_estimado is distinct from s.preco_estimado and n.preco_estimado is not null
              then '. Novo valor: ' || to_char(n.preco_estimado, 'FM999G999G990D00') || ' €' else '' end
            || coalesce('. Nota: ' || left(nullif(trim(p_dados ->> 'nota'), ''), 300), '') || '.', 'simulacoes', s.id);
  return jsonb_build_object('id', n.id, 'codigo', n.codigo, 'preco_estimado', n.preco_estimado);
end $$;


ALTER FUNCTION "public"."prestador_corrigir_simulacao"("p_simulacao" "uuid", "p_dados" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."prestador_encomenda_direta"("p_id" "uuid", "p_acao" "text", "p_motivo_tipo" "text" DEFAULT NULL::"text", "p_motivo" "text" DEFAULT NULL::"text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas_diretas; novo text;
begin
  if not private.papel_em(array['admin_empresa', 'operador']) then raise exception 'Sem permissão para decidir encomendas diretas.'; end if;
  select * into e from encomendas_diretas where id = p_id and empresa_id = private.minha_empresa() for update;
  if not found then raise exception 'Encomenda direta não encontrada.'; end if;
  novo := case
    when p_acao = 'analisar' and e.estado = 'enviada_prestador' then 'em_analise_prestador'
    when p_acao = 'aceitar'  and e.estado in ('enviada_prestador', 'em_analise_prestador') then 'aceite'
    when p_acao = 'recusar'  and e.estado in ('enviada_prestador', 'em_analise_prestador') then 'recusada' end;
  if novo is null then raise exception 'Esta ação não é possível no estado atual (%).', e.estado; end if;
  if novo = 'recusada' then
    if p_motivo_tipo is null or p_motivo_tipo not in ('rota','espaco','preco','documentacao','mercadoria','outro') then raise exception 'Escolha o motivo da recusa.'; end if;
    if p_motivo_tipo = 'outro' and length(trim(coalesce(p_motivo, ''))) < 5 then raise exception 'Descreva o motivo da recusa.'; end if;
    update encomendas_diretas set motivo_tipo = p_motivo_tipo, motivo = nullif(trim(p_motivo), '') where id = p_id; end if;
  perform private.ed_registar(p_id, novo, 'prestador', case when novo = 'recusada' then p_motivo_tipo || coalesce(': ' || nullif(trim(p_motivo), ''), '') end);
end $$;


ALTER FUNCTION "public"."prestador_encomenda_direta"("p_id" "uuid", "p_acao" "text", "p_motivo_tipo" "text", "p_motivo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."prestadores_encomenda_direta"("p_origem" "text" DEFAULT NULL::"text", "p_destino" "text" DEFAULT NULL::"text") RETURNS TABLE("id" "uuid", "nome" "text", "cidade" "text", "pais" "text")
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select d.id, d.nome, d.cidade, d.pais from empresas_disponiveis d
   where auth.uid() is not null
     and (nullif(trim(coalesce(p_origem,'')),'') is null or nullif(trim(coalesce(p_destino,'')),'') is null
          or not exists (select 1 from tarifas t where t.empresa_id = d.id and t.ativa and (t.origem is not null or t.destino is not null)
                           and (t.validade_fim is null or t.validade_fim >= current_date))
          or exists (select 1 from tarifas t where t.empresa_id = d.id and t.ativa and (t.validade_fim is null or t.validade_fim >= current_date)
                       and (t.origem is null or p_origem ilike '%' || t.origem || '%' or t.origem ilike '%' || p_origem || '%')
                       and (t.destino is null or p_destino ilike '%' || t.destino || '%' or t.destino ilike '%' || p_destino || '%')))
   order by d.nome $$;


ALTER FUNCTION "public"."prestadores_encomenda_direta"("p_origem" "text", "p_destino" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."primeiro_acesso"() RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select coalesce((select jsonb_build_object('pendente', true, 'expirado', t.expira_em < now(), 'expira_em', t.expira_em)
    from acessos_temporarios t where t.user_id = auth.uid()), jsonb_build_object('pendente', false))
$$;


ALTER FUNCTION "public"."primeiro_acesso"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."rastrear_encomenda"("p_codigo" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $_$
declare v_cod text := upper(regexp_replace(coalesce(p_codigo, ''), '\s', '', 'g')); v_ip text; e encomendas; v_etapas jsonb;
begin
  if v_cod !~ '^ELO_[A-Z0-9]{2,12}-\d{6}$' then return jsonb_build_object('encontrada', false, 'motivo', 'formato'); end if;
  begin v_ip := split_part(coalesce(current_setting('request.headers', true)::json ->> 'x-forwarded-for', ''), ',', 1); exception when others then v_ip := ''; end;
  if not public.servico_limite('rastreio:' || coalesce(nullif(trim(v_ip), ''), 'sem-ip'), 20, 10) then
    return jsonb_build_object('encontrada', false, 'motivo', 'limite'); end if;
  select * into e from encomendas where codigo = v_cod;
  if not found then return jsonb_build_object('encontrada', false, 'motivo', 'nao_existe'); end if;
  select coalesce(jsonb_agg(jsonb_build_object('etapa', h.para, 'data', h.created_at) order by h.created_at), '[]'::jsonb) into v_etapas
    from encomenda_historico h where h.encomenda_id = e.id and h.para is not null;
  return jsonb_build_object('encontrada', true, 'codigo', e.codigo, 'estado', e.estado, 'suspensa', coalesce(e.suspensa, false),
    'origem', left(e.origem, 80), 'destino', left(e.destino, 80), 'data_recolha', e.data_prevista,
    'partida_prevista', e.partida_prevista, 'chegada_prevista', e.chegada_prevista, 'atualizada', e.updated_at, 'etapas', v_etapas);
end $_$;


ALTER FUNCTION "public"."rastrear_encomenda"("p_codigo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."recomendacao_pesos"() RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select coalesce((select valor::jsonb from private.plataforma_config where chave = 'recomendacao_pesos'),
                  '{"preco":40,"fiabilidade":25,"prazo":20,"servicos":15}'::jsonb) $$;


ALTER FUNCTION "public"."recomendacao_pesos"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."reconhecer_dispositivo"("p_token" "text") RETURNS boolean
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_sess uuid; v_id uuid;
begin
  if auth.uid() is null or coalesce(length(p_token), 0) <> 64 then return false; end if;
  begin v_sess := (auth.jwt() ->> 'session_id')::uuid; exception when others then v_sess := null; end;
  if v_sess is null then return false; end if;
  if not public.servico_limite('dispositivo:' || auth.uid(), 10, 15) then return false; end if;
  select id into v_id from dispositivos_confiaveis
   where user_id = auth.uid() and resumo = encode(extensions.digest(p_token, 'sha256'), 'hex') and valida_ate > now();
  if v_id is null then return false; end if;
  insert into sessoes_reserva (session_id, user_id, valida_ate) values (v_sess, auth.uid(), now() + interval '12 hours')
    on conflict (session_id) do update set valida_ate = excluded.valida_ate where sessoes_reserva.user_id = auth.uid();
  update dispositivos_confiaveis set usado_em = now() where id = v_id;
  insert into auditoria (user_id, acao, entidade, entidade_id) values (auth.uid(), 'dispositivo_reconhecido', 'dispositivos_confiaveis', auth.uid()::text);
  return true;
end $$;


ALTER FUNCTION "public"."reconhecer_dispositivo"("p_token" "text") OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."propostas" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "codigo" "text" DEFAULT "private"."proximo_codigo"('PROP'::"text") NOT NULL,
    "simulacao_id" "uuid" NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "tarifa_id" "uuid",
    "preco" numeric(14,2) NOT NULL,
    "moeda" character(3) DEFAULT 'EUR'::"bpchar" NOT NULL,
    "prazo_dias" integer,
    "mensagem" "text",
    "validade" "date",
    "estado" "public"."estado_proposta" DEFAULT 'enviada'::"public"."estado_proposta" NOT NULL,
    "versao" integer DEFAULT 1 NOT NULL,
    "criado_por" "uuid",
    "respondida_em" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "preco_detalhe" "jsonb",
    "prazo_detalhe" "jsonb",
    CONSTRAINT "propostas_prazo_dias_check" CHECK (("prazo_dias" > 0)),
    CONSTRAINT "propostas_preco_check" CHECK (("preco" >= (0)::numeric))
);


ALTER TABLE "public"."propostas" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."recusar_proposta"("p_proposta" "uuid", "p_motivo" "text" DEFAULT NULL::"text") RETURNS "public"."propostas"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_prop propostas; v_sim simulacoes;
begin
  select * into v_prop from propostas where id = p_proposta for update;
  if not found then raise exception 'Proposta inexistente.'; end if;
  select * into v_sim from simulacoes where id = v_prop.simulacao_id for update;
  if v_sim.cliente_id is distinct from auth.uid() then raise exception 'Sem permissão.'; end if;
  if v_prop.estado <> 'enviada' then raise exception 'A proposta já não está disponível (%).', v_prop.estado; end if;
  update propostas set estado = 'recusada', respondida_em = now(), mensagem = coalesce(mensagem || ' · ', '') || 'Recusada pelo cliente' || coalesce(': ' || nullif(left(trim(p_motivo), 300), ''), '')
   where id = v_prop.id returning * into v_prop;
  update simulacoes set estado = 'enviada' where id = v_sim.id and estado = 'respondida';
  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (v_prop.empresa_id, 'proposta_recusada', 'O cliente recusou o preço proposto', coalesce(v_sim.codigo || ' · ', '') || v_sim.origem || ' → ' || v_sim.destino ||
            coalesce(' · ' || nullif(left(trim(p_motivo), 200), ''), '') || '. Pode indicar outro preço.', 'simulacoes', v_sim.id);
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, motivo)
    values (v_prop.empresa_id, auth.uid(), 'cliente', 'recusar_proposta', 'propostas', v_prop.id::text, nullif(trim(p_motivo), ''));
  return v_prop;
end $$;


ALTER FUNCTION "public"."recusar_proposta"("p_proposta" "uuid", "p_motivo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."recusar_simulacao"("p_simulacao" "uuid", "p_motivo" "text") RETURNS "public"."simulacoes"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_sim simulacoes;
begin
  if private.minha_empresa() is null or not private.papel_em(array['admin_empresa','operador']) then
    raise exception 'Sem permissão para recusar simulações.';
  end if;
  if length(trim(coalesce(p_motivo, ''))) < 3 then
    raise exception 'Indique o motivo da recusa.';
  end if;
  select * into v_sim from simulacoes where id = p_simulacao for update;
  if not found or v_sim.empresa_destinatario_id is distinct from private.minha_empresa() then
    raise exception 'Simulação inexistente.';
  end if;
  if v_sim.estado not in ('enviada', 'respondida') then
    raise exception 'A simulação já não está disponível (%).', v_sim.estado;
  end if;

  update propostas set estado = 'cancelada', respondida_em = now()
   where simulacao_id = v_sim.id and estado = 'enviada';
  update simulacoes set estado = 'cancelada' where id = v_sim.id returning * into v_sim;

  insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (v_sim.cliente_id, 'simulacao_recusada', 'O prestador não pôde aceitar o seu pedido',
            trim(p_motivo), 'simulacoes', v_sim.id);
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, motivo)
    values (v_sim.empresa_destinatario_id, auth.uid(), private.meu_papel()::text, 'recusar_simulacao',
            'simulacoes', v_sim.id::text, trim(p_motivo));
  return v_sim;
end $$;


ALTER FUNCTION "public"."recusar_simulacao"("p_simulacao" "uuid", "p_motivo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."reemitir_documento"("p_documento" "uuid", "p_motivo" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare d documentos_emitidos; n documentos_emitidos;
begin
  select * into d from documentos_emitidos where id = p_documento;
  if not found or d.empresa_id is distinct from private.minha_empresa() then raise exception 'Documento não encontrado nesta empresa.'; end if;
  if d.estado <> 'valido' then raise exception 'Só a versão em vigor pode ser corrigida.'; end if;
  if not private.papel_em(private.documento_papeis(d.tipo)) then raise exception 'A sua função não pode emitir este documento.' using errcode = '42501'; end if;
  if length(trim(coalesce(p_motivo, ''))) < 5 then raise exception 'Indique o motivo da nova versão.'; end if;
  n := private.documento_emitir(d.tipo, d.encomenda_id, d.pagamento_id, trim(p_motivo), true);
  return jsonb_build_object('id', n.id, 'numero', n.numero, 'versao', n.versao);
end $$;


ALTER FUNCTION "public"."reemitir_documento"("p_documento" "uuid", "p_motivo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."registar_comprovativo"("p" "jsonb") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare t trabalhos_terreno; c comprovativos_terreno; v_id uuid; v_quando timestamptz; v_res text := p ->> 'resultado'; f text; i int := 0; lim int; aviso text; e encomendas;
begin
  begin v_id := (p ->> 'id_local')::uuid; exception when others then raise exception 'Comprovativo sem código local válido.'; end;
  select * into c from comprovativos_terreno where id_local = v_id;
  if found then return jsonb_build_object('id', c.id, 'repetido', true); end if;
  t := private.trabalho_meu((p ->> 'trabalho')::uuid);
  if t.tipo not in ('recolha', 'entrega') then raise exception 'Este serviço não tem comprovativo.'; end if;
  if v_res not in ('entregue', 'recolhido', 'cliente_ausente', 'recusado') or (t.tipo = 'entrega' and v_res = 'recolhido') or (t.tipo = 'recolha' and v_res = 'entregue') then raise exception 'Resultado inválido.'; end if;
  if v_res in ('entregue', 'recolhido') then
    if length(trim(coalesce(p ->> 'recebido_por', ''))) < 2 then raise exception 'Indique o nome de quem %.', case when v_res = 'entregue' then 'recebeu' else 'entregou a carga' end; end if;
    if coalesce(p ->> 'assinatura', '') = '' then raise exception 'Falta a assinatura.'; end if;
  end if;
  v_quando := coalesce(nullif(p ->> 'feito_em', '')::timestamptz, now());
  if v_quando < now() - interval '7 days' or v_quando > now() + interval '10 minutes' then v_quando := now(); end if;
  lim := nullif((public.limites_anexos(t.empresa_id) ->> 'fotos'), '')::int;
  if lim is not null and jsonb_array_length(coalesce(p -> 'fotos', '[]')) > lim then raise exception 'A empresa permite no máximo % fotografia(s) por serviço.', lim; end if;
  insert into comprovativos_terreno (id_local, trabalho_id, encomenda_id, empresa_id, tipo, resultado, recebido_por, identificacao, assinatura, notas, volumes_conferidos, lat, lon, precisao_m, feito_em, criado_por)
  values (v_id, t.id, t.encomenda_id, t.empresa_id, t.tipo::text, v_res, nullif(trim(p ->> 'recebido_por'), ''), nullif(trim(p ->> 'identificacao'), ''), nullif(p ->> 'assinatura', ''),
          nullif(trim(p ->> 'notas'), ''), nullif(p ->> 'volumes', '')::int, nullif(p ->> 'lat', '')::numeric, nullif(p ->> 'lon', '')::numeric, nullif(p ->> 'precisao', '')::int, v_quando, auth.uid())
  returning * into c;
  for f in select jsonb_array_elements_text(coalesce(p -> 'fotos', '[]')) loop i := i + 1; insert into comprovativos_terreno_fotos (comprovativo_id, n, imagem) values (c.id, i, f); end loop;
  update trabalhos_terreno set estado = case when v_res in ('cliente_ausente', 'recusado') then 'cliente_ausente'::estado_trabalho else 'concluida' end, updated_at = now() where id = t.id;
  update trabalhos_seguimento set terminado_em = coalesce(terminado_em, now()) where trabalho_id = t.id;
  perform private.emitir_evento(t.empresa_id, 'terreno.comprovativo', (select codigo from encomendas where id = t.encomenda_id), jsonb_build_object('servico', t.tipo, 'resultado', v_res, 'feito_em', v_quando));
  if t.tipo = 'entrega' and v_res = 'entregue' and t.encomenda_id is not null then
    insert into entregas (encomenda_id, identificacao, entregue_por, entregue_em) values (t.encomenda_id, coalesce(c.identificacao, c.recebido_por), auth.uid(), v_quando)
      on conflict (encomenda_id) do update set identificacao = excluded.identificacao, entregue_por = excluded.entregue_por, entregue_em = excluded.entregue_em, updated_at = now();
    select * into e from encomendas where id = t.encomenda_id;
    if e.estado = 'disponivel' then
      begin perform public.avancar_encomenda(e.id, 'entregue', 'Entregue a ' || c.recebido_por || ' (comprovativo assinado no terreno)');
      exception when others then aviso := 'Comprovativo guardado; a encomenda não passou a «Entregue»: ' || sqlerrm; end;
    else aviso := 'Comprovativo guardado. A encomenda está em «' || e.estado || '»: o escritório conclui a entrega.'; end if;
    begin perform private.documento_emitir('entrega', t.encomenda_id, null, null, false);
    exception when others then raise warning 'Centro documental: comprovativo de entrega não emitido: %', sqlerrm; end;
  end if;
  return jsonb_build_object('id', c.id, 'repetido', false, 'aviso', aviso);
end $$;


ALTER FUNCTION "public"."registar_comprovativo"("p" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."registar_evento_documento"("p_documento" "uuid", "p_acao" "text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare d documentos_emitidos;
begin
  if p_acao not in ('consultado', 'impresso', 'descarregado') then raise exception 'Ação inválida.'; end if;
  select * into d from documentos_emitidos where id = p_documento;
  if not found or not private.documento_visivel(d) then raise exception 'Documento não encontrado.'; end if;
  insert into documentos_eventos (documento_id, acao, user_id) values (d.id, p_acao, auth.uid());
end $$;


ALTER FUNCTION "public"."registar_evento_documento"("p_documento" "uuid", "p_acao" "text") OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."faturas" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "encomenda_id" "uuid",
    "cliente_id" "uuid",
    "documento_id" "uuid",
    "tipo_documento" "text" NOT NULL,
    "numero" "text" NOT NULL,
    "atcud" "text" NOT NULL,
    "data_emissao" "date" NOT NULL,
    "nif_emitente" "text" NOT NULL,
    "nif_adquirente" "text" NOT NULL,
    "total" numeric(12,2) NOT NULL,
    "total_iva" numeric(12,2) DEFAULT 0 NOT NULL,
    "hash4" "text",
    "certificado" "text",
    "qr_texto" "text" NOT NULL,
    "estado" "text" DEFAULT 'valida'::"text" NOT NULL,
    "registada_por" "uuid" DEFAULT "auth"."uid"() NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "faturas_estado_check" CHECK (("estado" = ANY (ARRAY['valida'::"text", 'anulada'::"text"]))),
    CONSTRAINT "faturas_total_check" CHECK (("total" >= (0)::numeric))
);


ALTER TABLE "public"."faturas" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."registar_fatura"("p_documento" "uuid", "p_qr" "text", "p_encomenda" "uuid" DEFAULT NULL::"uuid") RETURNS "public"."faturas"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $_$
declare m jsonb := '{}'; parte text; k text; v text; e empresas; en encomendas; d documentos; f faturas;
        v_total numeric; v_data date; v_faturado numeric;
begin
  if not private.papel_em(array['admin_empresa','financeiro']) then raise exception 'Só o administrador ou o financeiro registam faturas.'; end if;
  select * into e from empresas where id = private.minha_empresa();
  select * into d from documentos where id = p_documento and empresa_id = e.id;
  if d.id is null then raise exception 'Documento não encontrado nesta empresa.'; end if;
  if length(coalesce(p_qr, '')) not between 20 and 1000 then raise exception 'Código QR da fatura em falta ou inválido.'; end if;
  foreach parte in array string_to_array(p_qr, '*') loop
    k := split_part(parte, ':', 1); v := substr(parte, length(k) + 2);
    if k <> '' then m := m || jsonb_build_object(k, v); end if;
  end loop;
  if not (m ? 'A' and m ? 'B' and m ? 'D' and m ? 'F' and m ? 'G' and m ? 'H' and m ? 'O') then
    raise exception 'O QR não tem os campos obrigatórios da AT (A, B, D, F, G, H, O).'; end if;
  if regexp_replace(m->>'A', '^PT', '') <> regexp_replace(coalesce(e.nif, ''), '^PT', '') then
    raise exception 'O NIF do emitente (%) não é o NIF da empresa.', m->>'A'; end if;
  if not private.nif_valido(m->>'B') then raise exception 'NIF do cliente inválido: %', m->>'B'; end if;
  if m->>'D' not in ('FT','FR','FS','NC','ND') then raise exception 'Tipo de documento não aceite: %', m->>'D'; end if;
  if coalesce(m->>'E', 'N') = 'A' then raise exception 'Esta fatura está anulada.'; end if;
  if m->>'H' !~ '^[A-Z0-9]{8,}-[0-9]+$' then raise exception 'ATCUD inválido: %', m->>'H'; end if;
  begin v_data := to_date(m->>'F', 'YYYYMMDD'); v_total := (m->>'O')::numeric;
  exception when others then raise exception 'Data ou total ilegíveis no QR.'; end;
  if v_data > current_date or v_data < current_date - 400 then raise exception 'Data da fatura fora do intervalo aceite.'; end if;
  if p_encomenda is not null then
    select * into en from encomendas where id = p_encomenda and empresa_id = e.id;
    if en.id is null then raise exception 'Encomenda não encontrada nesta empresa.'; end if;
    if en.cliente_nif is not null and m->>'B' <> '999999990' and m->>'B' <> en.cliente_nif then
      raise exception 'O NIF do cliente na fatura (%) não corresponde ao da encomenda.', m->>'B'; end if;
    select coalesce(sum(case when tipo_documento = 'NC' then -total else total end), 0) into v_faturado
      from faturas where encomenda_id = en.id and estado = 'valida';
    if m->>'D' <> 'NC' and en.preco_total is not null and v_faturado + v_total > en.preco_total + 0.01 then
      raise exception 'O total faturado (% €) passaria o preço da encomenda (% €).', v_faturado + v_total, en.preco_total; end if;
  end if;
  insert into faturas (empresa_id, encomenda_id, cliente_id, documento_id, tipo_documento, numero, atcud, data_emissao,
    nif_emitente, nif_adquirente, total, total_iva, hash4, certificado, qr_texto)
  values (e.id, en.id, en.cliente_id, d.id, m->>'D', m->>'G', m->>'H', v_data, m->>'A', m->>'B', v_total,
    coalesce(nullif(m->>'N', '')::numeric, 0), m->>'Q', m->>'R', p_qr)
  returning * into f;
  update documentos set categoria = 'fatura', visibilidade = case when en.id is null then visibilidade else 'cliente' end,
    encomenda_id = coalesce(en.id, encomenda_id) where id = d.id;
  if en.cliente_id is not null then
    insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (en.cliente_id, 'fatura_emitida', 'Fatura ' || f.numero, 'A fatura da encomenda ' || en.codigo || ' já está nos seus documentos.', 'faturas', f.id);
  end if;
  insert into auditoria (empresa_id, user_id, acao, entidade, entidade_id, depois)
  values (e.id, auth.uid(), 'registar_fatura', 'faturas', f.id::text, jsonb_build_object('numero', f.numero, 'total', f.total));
  return f;
exception when unique_violation then raise exception 'Esta fatura (número ou ATCUD) já foi registada.';
end $_$;


ALTER FUNCTION "public"."registar_fatura"("p_documento" "uuid", "p_qr" "text", "p_encomenda" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."registar_posicao"("p_trabalho" "uuid", "p_lat" numeric, "p_lon" numeric, "p_precisao" integer DEFAULT NULL::integer, "p_velocidade" numeric DEFAULT NULL::numeric, "p_eta" timestamp with time zone DEFAULT NULL::timestamp with time zone, "p_distancia" numeric DEFAULT NULL::numeric) RETURNS boolean
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare s trabalhos_seguimento;
begin
  select * into s from trabalhos_seguimento where trabalho_id = p_trabalho and operador_id = auth.uid() and terminado_em is null;
  if not found then raise exception 'Inicie o percurso antes de partilhar a posição.' using errcode = '42501'; end if;
  if s.atualizado_em > now() - interval '15 seconds' then return false; end if;
  update trabalhos_seguimento set lat = p_lat, lon = p_lon, precisao_m = p_precisao, velocidade_kmh = least(greatest(p_velocidade, 0), 300),
    eta = case when p_eta between now() - interval '1 hour' and now() + interval '3 days' then p_eta end, distancia_km = greatest(p_distancia, 0),
    atualizado_em = now(), alerta_sinal_em = null where trabalho_id = p_trabalho;
  return true;
end $$;


ALTER FUNCTION "public"."registar_posicao"("p_trabalho" "uuid", "p_lat" numeric, "p_lon" numeric, "p_precisao" integer, "p_velocidade" numeric, "p_eta" timestamp with time zone, "p_distancia" numeric) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."rota_ativa"() RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select jsonb_build_object('trabalho_id', s.trabalho_id, 'tipo', t.tipo, 'codigo', e.codigo, 'iniciado_em', s.iniciado_em)
    from trabalhos_seguimento s join trabalhos_terreno t on t.id = s.trabalho_id left join encomendas e on e.id = s.encomenda_id
   where s.operador_id = auth.uid() and s.terminado_em is null and t.estado = 'em_curso' and s.atualizado_em > now() - interval '12 hours'
   order by s.atualizado_em desc limit 1 $$;


ALTER FUNCTION "public"."rota_ativa"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."seguimento_simulacao"("p_simulacao" "uuid", "p_aceito" boolean) RETURNS boolean
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_sim simulacoes; v_email text;
begin
  select * into v_sim from simulacoes where id = p_simulacao;
  if not found or v_sim.cliente_id is distinct from auth.uid() then return false; end if;
  if not coalesce(p_aceito, false) then
    update seguimento_simulacoes set estado = 'cancelado', motivo = 'retirou o consentimento', updated_at = now()
     where simulacao_id = p_simulacao and fluxo = 'nutricao' and estado = 'ativo';
    return true;
  end if;
  if v_sim.estado in ('convertida', 'cancelada') then return false; end if;
  select email into v_email from auth.users where id = auth.uid();
  if coalesce(v_email, '') = '' then return false; end if;
  insert into seguimento_simulacoes (simulacao_id, user_id, email, fluxo, passo, proximo_envio, estado, consentimento_em)
    values (p_simulacao, auth.uid(), v_email, 'nutricao', 0, now() + interval '1 day', 'ativo', now())
  on conflict (simulacao_id) do update set estado = 'ativo', motivo = null, consentimento_em = now(), email = excluded.email,
    proximo_envio = coalesce(seguimento_simulacoes.proximo_envio, excluded.proximo_envio), updated_at = now()
   where seguimento_simulacoes.fluxo = 'nutricao';
  insert into auditoria (user_id, acao, entidade, entidade_id) values (auth.uid(), 'seguimento_consentimento', 'simulacoes', p_simulacao::text);
  return true;
end $$;


ALTER FUNCTION "public"."seguimento_simulacao"("p_simulacao" "uuid", "p_aceito" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_abrir_sessao_funcionario"("p_user" "uuid") RETURNS timestamp with time zone
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare f funcionarios; v_validade timestamptz := now() + interval '12 hours';
begin
  select * into f from funcionarios where id = p_user and ativo;
  if not found then raise exception 'Conta de funcionário inativa.'; end if;
  if f.papel = 'admin_empresa' then raise exception 'O administrador da empresa entra com a palavra-passe da empresa.'; end if;
  if not exists (select 1 from empresas where id = f.empresa_id and estado = 'aprovada') then raise exception 'A empresa ainda não está aprovada.'; end if;
  insert into sessoes_empresa (user_id, empresa_id, valida_ate) values (p_user, f.empresa_id, v_validade)
  on conflict (user_id) do update set empresa_id = excluded.empresa_id, valida_ate = excluded.valida_ate;
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id)
    values (f.empresa_id, p_user, f.papel::text, 'abrir_sessao_funcionario', 'funcionarios', p_user::text);
  return v_validade;
end $$;


ALTER FUNCTION "public"."servico_abrir_sessao_funcionario"("p_user" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_acesso_temporario"("p_user" "uuid") RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select jsonb_build_object('empresa_id', t.empresa_id, 'expirado', t.expira_em < now()) from acessos_temporarios t where t.user_id = p_user
$$;


ALTER FUNCTION "public"."servico_acesso_temporario"("p_user" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_admin_empresa"("p_user" "uuid") RETURNS "uuid"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$ select f.empresa_id from funcionarios f
    join empresas em on em.id = f.empresa_id and em.estado = 'aprovada'
    join sessoes_empresa s on s.user_id = f.id and s.empresa_id = f.empresa_id and s.valida_ate > now()
   where f.id = p_user and f.ativo and f.papel = 'admin_empresa' and not exists (select 1 from acessos_temporarios t where t.user_id = f.id) $$;


ALTER FUNCTION "public"."servico_admin_empresa"("p_user" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_admin_empresa_aal"("p_user" "uuid", "p_aal" "text") RETURNS "uuid"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$ select f.empresa_id from funcionarios f
    join empresas em on em.id = f.empresa_id and em.estado = 'aprovada'
    join sessoes_empresa s on s.user_id = f.id and s.empresa_id = f.empresa_id and s.valida_ate > now()
   where f.id = p_user and f.ativo and f.papel = 'admin_empresa' and p_aal = 'aal2'
     and not exists (select 1 from acessos_temporarios t where t.user_id = f.id) $$;


ALTER FUNCTION "public"."servico_admin_empresa_aal"("p_user" "uuid", "p_aal" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_atualizar_funcionario"("p_empresa" "uuid", "p_alvo" "uuid", "p_autor" "uuid", "p_alt" "jsonb") RETURNS "public"."funcionarios"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$ declare
  v_old funcionarios; v_new funcionarios; v_papel papel_funcionario; v_ativo boolean; v_perm text[];
  v_neg text[]; v_con text[]; v_tira_acesso boolean; begin
  if jsonb_typeof(p_alt) is distinct from 'object' then raise exception 'Alterações inválidas.'; end if;
  v_old := (select f from funcionarios f where f.id = p_alvo and f.empresa_id = p_empresa);
  if v_old.id is null then raise exception 'Funcionário não encontrado nesta empresa.'; end if;
  v_papel := coalesce((p_alt ->> 'papel')::papel_funcionario, v_old.papel);
  v_ativo := coalesce((p_alt ->> 'ativo')::boolean, v_old.ativo); v_perm  := case when p_alt ? 'permissoes'
                  then array(select jsonb_array_elements_text(p_alt -> 'permissoes')) else v_old.permissoes end;
  if not private.permissoes_validas(coalesce(v_perm, '{}')) then raise exception 'Permissão desconhecida.'; end if;
  v_neg := case when p_alt ? 'areas_negadas' then array(select distinct jsonb_array_elements_text(p_alt -> 'areas_negadas')) else v_old.areas_negadas end;
  v_con := case when p_alt ? 'areas_concedidas' then array(select distinct jsonb_array_elements_text(p_alt -> 'areas_concedidas')) else v_old.areas_concedidas end;
  if not private.areas_validas(coalesce(v_neg, '{}')) or not private.areas_validas(coalesce(v_con, '{}')) then raise exception 'Área desconhecida.'; end if;
  if v_neg && v_con then raise exception 'Uma área não pode estar negada e concedida ao mesmo tempo.'; end if;
  if v_papel in ('admin_empresa', 'operador_terreno') then v_neg := '{}'; v_con := '{}'; end if;
  if v_papel not in ('operador', 'financeiro') and v_con && array['prop', 'fin'] then
    raise exception 'Propostas e Financeiro só podem ser dados a operadores e financeiros.'; end if;
  v_tira_acesso := (v_old.ativo and not v_ativo) or (v_old.papel = 'admin_empresa' and v_papel <> 'admin_empresa');
  if v_tira_acesso then perform private.validar_alteracao_acesso(p_empresa, p_alvo, p_autor, true); end if;
  if v_ativo and not v_old.ativo then perform public.servico_verificar_limite_funcionarios(p_empresa); end if;
  update funcionarios set nome             = coalesce(nullif(trim(p_alt ->> 'nome'), ''), nome),
      papel            = v_papel, ativo            = v_ativo,
      numero_interno   = case when p_alt ? 'numero_interno'   then nullif(trim(p_alt ->> 'numero_interno'), '')   else numero_interno end,
      veiculo_habitual = case when p_alt ? 'veiculo_habitual' then nullif(trim(p_alt ->> 'veiculo_habitual'), '') else veiculo_habitual end,
      telefone         = case when p_alt ? 'telefone'         then nullif(trim(p_alt ->> 'telefone'), '')         else telefone end,
      licenca_conducao = case when p_alt ? 'licenca_conducao' then nullif(trim(p_alt ->> 'licenca_conducao'), '') else licenca_conducao end,
      permissoes       = coalesce(v_perm, '{}'), areas_negadas = coalesce(v_neg, '{}'), areas_concedidas = coalesce(v_con, '{}')
    where id = p_alvo and empresa_id = p_empresa
   returning * into v_new;
  if v_tira_acesso or v_new.papel is distinct from v_old.papel then
    delete from sessoes_empresa where user_id = p_alvo; end if;
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, antes, depois)
    values (p_empresa, p_autor, 'admin_empresa', 'atualizar_funcionario', 'funcionarios', p_alvo::text,
            jsonb_build_object('papel', v_old.papel, 'ativo', v_old.ativo, 'permissoes', v_old.permissoes,
                               'areas_negadas', v_old.areas_negadas, 'areas_concedidas', v_old.areas_concedidas),
            jsonb_build_object('papel', v_new.papel, 'ativo', v_new.ativo, 'permissoes', v_new.permissoes,
                               'areas_negadas', v_new.areas_negadas, 'areas_concedidas', v_new.areas_concedidas));
  return v_new; end $$;


ALTER FUNCTION "public"."servico_atualizar_funcionario"("p_empresa" "uuid", "p_alvo" "uuid", "p_autor" "uuid", "p_alt" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_atualizar_pedido"("p_id" "uuid", "p_estado" "text", "p_dados" "jsonb") RETURNS "void"
    LANGUAGE "sql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  update pedidos_pagamento set estado = coalesce(p_estado, estado), request_id = coalesce(p_dados->>'request_id', request_id),
    entidade = coalesce(p_dados->>'entidade', entidade), referencia = coalesce(p_dados->>'referencia', referencia),
    expira_em = coalesce((p_dados->>'expira_em')::timestamptz, expira_em), mensagem = left(coalesce(p_dados->>'mensagem', mensagem), 300),
    updated_at = now()
  where id = p_id and estado = 'pendente' $$;


ALTER FUNCTION "public"."servico_atualizar_pedido"("p_id" "uuid", "p_estado" "text", "p_dados" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_auditar"("p_empresa" "uuid", "p_user" "uuid", "p_acao" "text", "p_entidade_id" "text", "p_depois" "jsonb") RETURNS "void"
    LANGUAGE "sql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, depois)
  values (p_empresa, p_user, 'admin_empresa', p_acao, 'funcionarios', p_entidade_id, coalesce(p_depois, '{}'::jsonb))
$$;


ALTER FUNCTION "public"."servico_auditar"("p_empresa" "uuid", "p_user" "uuid", "p_acao" "text", "p_entidade_id" "text", "p_depois" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_codigo_email_criar"("p_user" "uuid", "p_sessao" "uuid") RETURNS TABLE("codigo" "text", "email" "text", "nome" "text")
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_b bytea := extensions.gen_random_bytes(4); v_c text; v_f funcionarios;
begin
  select * into v_f from funcionarios where id = p_user and ativo;
  if not found or coalesce(v_f.email, '') = '' or p_sessao is null then return; end if;
  v_c := lpad(((get_byte(v_b,0)::bigint * 16777216 + get_byte(v_b,1) * 65536 + get_byte(v_b,2) * 256 + get_byte(v_b,3)) % 1000000)::text, 6, '0');
  insert into codigos_email (user_id, session_id, hash, expira_em, tentativas, created_at)
    values (p_user, p_sessao, extensions.crypt(v_c, extensions.gen_salt('bf')), now() + interval '10 minutes', 0, now())
    on conflict (user_id) do update set session_id = excluded.session_id, hash = excluded.hash, expira_em = excluded.expira_em, tentativas = 0, created_at = now();
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id)
    values (v_f.empresa_id, p_user, v_f.papel::text, 'codigo_email_enviado', 'codigos_email', p_user::text);
  return query select v_c, v_f.email, v_f.nome;
end $$;


ALTER FUNCTION "public"."servico_codigo_email_criar"("p_user" "uuid", "p_sessao" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_concluir_primeiro_acesso"("p_user" "uuid", "p_senha_empresa" "text") RETURNS "uuid"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
declare t acessos_temporarios;
begin
  select * into t from acessos_temporarios where user_id = p_user for update;
  if not found then raise exception 'Não há nenhum primeiro acesso pendente.'; end if;
  if t.expira_em < now() then raise exception 'O código temporário expirou. Peça um novo à Elolog.'; end if;
  if length(coalesce(p_senha_empresa, '')) < 8 then raise exception 'A palavra-passe da empresa é demasiado curta (mínimo 8 caracteres).'; end if;
  update empresa_segredos set segredo_hash = extensions.crypt(p_senha_empresa, extensions.gen_salt('bf')) where empresa_id = t.empresa_id;
  delete from acessos_temporarios where user_id = p_user;
  insert into notificacoes (empresa_id, tipo, titulo, corpo) values (t.empresa_id, 'seguranca', 'Primeiro acesso concluído', 'As palavras-passe temporárias foram substituídas pelo administrador da empresa.');
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id) values (t.empresa_id, p_user, 'admin_empresa', 'concluir_primeiro_acesso', 'empresas', t.empresa_id::text);
  return t.empresa_id;
end $$;


ALTER FUNCTION "public"."servico_concluir_primeiro_acesso"("p_user" "uuid", "p_senha_empresa" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_confirmar_pedido"("p_order_id" "text", "p_chave" "text", "p_valor" numeric, "p_origem" "text") RETURNS "text"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare p pedidos_pagamento; c empresa_pagamentos_config; v_pag uuid; en encomendas; v_pago numeric; v_resta numeric;
begin
  select * into p from pedidos_pagamento where order_id = p_order_id for update;
  if p.id is null then return 'desconhecido'; end if;
  select * into c from empresa_pagamentos_config where empresa_id = p.empresa_id;
  if p_origem = 'aviso' and (c.chave_antiphishing is null or p_chave is distinct from c.chave_antiphishing) then return 'chave_invalida'; end if;
  if p.estado = 'pago' then return 'ja_pago'; end if;
  if abs(coalesce(p_valor, -1) - p.valor) > 0.009 then return 'valor_diferente'; end if;
  select * into en from encomendas where id = p.encomenda_id;
  select coalesce(sum(valor), 0) into v_pago from pagamentos where encomenda_id = p.encomenda_id and estado = 'pago' and tipo <> 'reembolso';
  v_resta := greatest(0, round(coalesce(en.preco_total, 0) - v_pago - p.valor, 2));
  insert into pagamentos (empresa_id, encomenda_id, cliente_id, tipo, valor, estado, metodo, referencia, pago_em)
  values (p.empresa_id, p.encomenda_id, p.cliente_id, case when v_resta > 0 then 'prestacao' else 'total' end::tipo_pagamento, p.valor, 'pago',
    case when p.metodo = 'mbway' then 'MB WAY' else 'Multibanco' end, coalesce(p.referencia, p.request_id, p.order_id), now())
  returning id into v_pag;
  update pedidos_pagamento set estado = 'pago', pago_em = now(), pagamento_id = v_pag, updated_at = now() where id = p.id;
  insert into notificacoes (user_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
  values (p.cliente_id, 'pagamento_recebido', case when v_resta > 0 then 'Prestação recebida' else 'Pagamento recebido' end,
    'Recebemos ' || private.valor_pt(p.valor) || ' € da encomenda ' || en.codigo || '.'
      || case when v_resta > 0 then ' Falta pagar ' || private.valor_pt(v_resta) || ' € antes da expedição.' else ' A encomenda está paga.' end,
    'pagamentos', v_pag);
  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
  values (p.empresa_id, 'pagamento_recebido', case when v_resta > 0 then 'Prestação recebida · ' else 'Pagamento recebido · ' end || en.codigo,
    private.valor_pt(p.valor) || ' € por ' || case when p.metodo = 'mbway' then 'MB WAY' else 'Multibanco' end || '.'
      || case when v_resta > 0 then ' Em dívida: ' || private.valor_pt(v_resta) || ' €.' else '' end,
    'pagamentos', v_pag);
  insert into auditoria (empresa_id, acao, entidade, entidade_id, depois)
  values (p.empresa_id, 'pagamento_online', 'pagamentos', v_pag::text,
    jsonb_build_object('metodo', p.metodo, 'valor', p.valor, 'origem', p_origem, 'resta', v_resta));
  return 'pago';
end $$;


ALTER FUNCTION "public"."servico_confirmar_pedido"("p_order_id" "text", "p_chave" "text", "p_valor" numeric, "p_origem" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_criar_funcionario"("p_empresa" "uuid", "p_user" "uuid", "p_autor" "uuid", "p_nome" "text", "p_email" "text", "p_papel" "public"."papel_funcionario", "p_numero" "text", "p_veiculo" "text", "p_telefone" "text", "p_licenca" "text", "p_permissoes" "text"[], "p_ativo" boolean) RETURNS "public"."funcionarios"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_f funcionarios; begin
  perform 1 from empresas where id = p_empresa for update;      -- serializa criações simultâneas
  if not found then raise exception 'Empresa inexistente.'; end if;
  if p_ativo then perform public.servico_verificar_limite_funcionarios(p_empresa); end if;
  if not private.permissoes_validas(coalesce(p_permissoes, '{}')) then raise exception 'Permissão desconhecida.'; end if;
  insert into funcionarios (id, empresa_id, nome, email, papel, ativo, numero_interno, veiculo_habitual,
                            telefone, licenca_conducao, permissoes)
  values (p_user, p_empresa, trim(p_nome), lower(trim(p_email)), p_papel, p_ativo, nullif(trim(p_numero), ''),
          nullif(trim(p_veiculo), ''), nullif(trim(p_telefone), ''), nullif(trim(p_licenca), ''),
          coalesce(p_permissoes, '{}')) returning * into v_f;
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, depois)
    values (p_empresa, p_autor, 'admin_empresa', 'criar_funcionario', 'funcionarios', p_user::text,
            jsonb_build_object('email', v_f.email, 'papel', p_papel, 'ativo', p_ativo)); return v_f; end $$;


ALTER FUNCTION "public"."servico_criar_funcionario"("p_empresa" "uuid", "p_user" "uuid", "p_autor" "uuid", "p_nome" "text", "p_email" "text", "p_papel" "public"."papel_funcionario", "p_numero" "text", "p_veiculo" "text", "p_telefone" "text", "p_licenca" "text", "p_permissoes" "text"[], "p_ativo" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_criar_prestador_admin"("p_autor" "uuid", "p_user" "uuid", "p_empresa" "jsonb", "p_admin_nome" "text", "p_admin_email" "text", "p_plano" "text", "p_aprovada" boolean, "p_codigo" "text", "p_expira" timestamp with time zone) RETURNS "uuid"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $_$
declare v_emp uuid; v_plano planos; t text := '';
begin
  if not public.servico_equipa_pode_gerir(p_autor) then raise exception 'Só um administrador da plataforma pode criar prestadores.'; end if;
  if length(trim(coalesce(p_empresa->>'nome', ''))) < 2 then raise exception 'Indique o nome legal da empresa.'; end if;
  if coalesce(p_empresa->>'nif', '') !~ '^\s*\d{9}\s*$' then raise exception 'O NIF da empresa deve ter 9 algarismos.'; end if;
  if exists (select 1 from empresas where private.norm(nif) = private.norm(p_empresa->>'nif')) then raise exception 'Já existe uma empresa registada com este NIF.'; end if;
  if length(coalesce(p_codigo, '')) < 10 then raise exception 'Código temporário inválido.'; end if;
  select * into v_plano from planos where lower(nome) = lower(trim(coalesce(p_plano, ''))) and ativo;
  insert into empresas (nome, nome_comercial, nif, email, telefone, morada, codigo_postal, cidade, pais, estado, aprovada_por, aprovada_em)
  values (trim(p_empresa->>'nome'), nullif(trim(p_empresa->>'nome_comercial'), ''), trim(p_empresa->>'nif'), lower(trim(p_empresa->>'email')),
    nullif(trim(p_empresa->>'telefone'), ''), nullif(trim(p_empresa->>'morada'), ''), nullif(trim(p_empresa->>'codigo_postal'), ''),
    nullif(trim(p_empresa->>'cidade'), ''), coalesce(nullif(trim(p_empresa->>'pais'), ''), 'Portugal'),
    (case when p_aprovada then 'aprovada' else 'pendente' end)::estado_empresa, case when p_aprovada then p_autor end, case when p_aprovada then now() end)
  returning id into v_emp;
  insert into empresa_segredos (empresa_id, segredo_hash) values (v_emp, extensions.crypt(p_codigo, extensions.gen_salt('bf')));
  if v_plano.id is not null then
    insert into subscricoes (empresa_id, plano_id, estado, periodicidade, valor) values (v_emp, v_plano.id, 'pendente', 'mensal', v_plano.preco_mensal);
  end if;
  insert into funcionarios (id, empresa_id, nome, email, papel) values (p_user, v_emp, trim(p_admin_nome), lower(trim(p_admin_email)), 'admin_empresa');
  insert into acessos_temporarios (user_id, empresa_id, expira_em, criado_por) values (p_user, v_emp, p_expira, p_autor);
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, depois)
    values (v_emp, p_autor, 'admin_plataforma', 'criar_prestador_admin', 'empresas', v_emp::text, jsonb_build_object('plano', v_plano.nome, 'aprovada', p_aprovada, 'expira_em', p_expira));
  return v_emp;
end $_$;


ALTER FUNCTION "public"."servico_criar_prestador_admin"("p_autor" "uuid", "p_user" "uuid", "p_empresa" "jsonb", "p_admin_nome" "text", "p_admin_email" "text", "p_plano" "text", "p_aprovada" boolean, "p_codigo" "text", "p_expira" timestamp with time zone) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_documento_verificado"("p_id" "uuid", "p_ok" boolean, "p_motivo" "text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$ begin
  update documentos set verificado = p_ok, verificado_em = now(), verificacao_motivo = left(p_motivo, 200) where id = p_id;
  insert into auditoria (user_id, papel, acao, entidade, entidade_id, motivo)
  values (null, 'sistema', case when p_ok then 'ficheiro_verificado' else 'ficheiro_recusado' end, 'documentos', p_id::text, left(p_motivo, 200));
end $$;


ALTER FUNCTION "public"."servico_documento_verificado"("p_id" "uuid", "p_ok" boolean, "p_motivo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_email_acesso"("p_user" "uuid") RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select jsonb_build_object('plataforma', private.email_pode(p_user, null),
    'empresa', (select empresa_id from funcionarios where id = p_user and ativo and papel = 'admin_empresa'),
    'delegado', exists (select 1 from caixas_email_acesso a where a.user_id = p_user and private.email_usar(p_user, a.caixa_id))
             or exists (select 1 from email_atribuicoes t where t.atribuido_a = p_user and private.email_da_equipa(p_user, t.caixa_id)))
$$;


ALTER FUNCTION "public"."servico_email_acesso"("p_user" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_email_acessos"("p_user" "uuid", "p_caixa" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_emp uuid;
begin
  select empresa_id into v_emp from caixas_email where id = p_caixa;
  if not found or not private.email_pode(p_user, v_emp) then raise exception 'Só o administrador pode dar acessos a esta caixa.'; end if;
  return coalesce((select jsonb_agg(x order by x->>'nome') from (
      select jsonb_build_object('user_id', a.user_id, 'nome', a.nome, 'email', a.email, 'papel', a.papel,
        'acesso', exists (select 1 from caixas_email_acesso g where g.caixa_id = p_caixa and g.user_id = a.user_id)) x
        from administradores_plataforma a where v_emp is null and a.ativo and a.user_id <> p_user
      union all
      select jsonb_build_object('user_id', f.id, 'nome', f.nome, 'email', f.email, 'papel', f.papel::text,
        'acesso', exists (select 1 from caixas_email_acesso g where g.caixa_id = p_caixa and g.user_id = f.id))
        from funcionarios f where v_emp is not null and f.empresa_id = v_emp and f.ativo and f.id <> p_user) t), '[]'::jsonb);
end $$;


ALTER FUNCTION "public"."servico_email_acessos"("p_user" "uuid", "p_caixa" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_email_atribuidos"("p_user" "uuid") RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'caixa', t.caixa_id, 'caixa_email', c.email, 'uid', t.uid, 'de', t.de, 'assunto', t.assunto,
      'nota', t.nota, 'estado', t.estado, 'data', t.created_at, 'por', coalesce((select nome from administradores_plataforma where user_id = t.atribuido_por),
      (select nome from funcionarios where id = t.atribuido_por), '')) order by t.estado, t.created_at desc), '[]'::jsonb)
  from email_atribuicoes t join caixas_email c on c.id = t.caixa_id
  where t.atribuido_a = p_user and private.email_da_equipa(p_user, t.caixa_id)
$$;


ALTER FUNCTION "public"."servico_email_atribuidos"("p_user" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_email_atribuir"("p_user" "uuid", "p_caixa" "uuid", "p_uid" bigint, "p_alvo" "uuid", "p_de" "text", "p_assunto" "text", "p_nota" "text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_email text;
begin
  if not private.email_usar(p_user, p_caixa) then raise exception 'Sem acesso a esta caixa.'; end if;
  if p_alvo = p_user or not private.email_da_equipa(p_alvo, p_caixa) then raise exception 'Escolha um colega desta equipa.'; end if;
  insert into email_atribuicoes (caixa_id, uid, de, assunto, atribuido_a, atribuido_por, nota)
  values (p_caixa, p_uid, left(coalesce(p_de, ''), 300), left(coalesce(p_assunto, ''), 300), p_alvo, p_user, nullif(left(trim(coalesce(p_nota, '')), 500), ''))
  on conflict (caixa_id, uid, atribuido_a) do update set estado = 'aberto', nota = excluded.nota, atribuido_por = excluded.atribuido_por, updated_at = now();
  select email into v_email from caixas_email where id = p_caixa;
  insert into chat_mensagens (de, para, texto) values (p_user, p_alvo, left(
    '📧 Encaminhei-lhe um email para responder (' || v_email || '): «' || coalesce(nullif(p_assunto, ''), 'sem assunto') || '» de ' || coalesce(p_de, '') ||
    coalesce(E'\nNota: ' || nullif(trim(p_nota), ''), '') || E'\nAbra Email › Atribuídos.', 2000));
end $$;


ALTER FUNCTION "public"."servico_email_atribuir"("p_user" "uuid", "p_caixa" "uuid", "p_uid" bigint, "p_alvo" "uuid", "p_de" "text", "p_assunto" "text", "p_nota" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_email_caixas"("p_user" "uuid") RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'email', email, 'nome', nome, 'imap_host', imap_host, 'imap_porta', imap_porta,
    'smtp_host', smtp_host, 'smtp_porta', smtp_porta, 'utilizador', utilizador, 'elolog', empresa_id is null, 'tem_senha', segredo_id is not null,
    'gerir', private.email_pode(p_user, c.empresa_id)) order by empresa_id nulls first, email), '[]'::jsonb)
  from caixas_email c where private.email_usar(p_user, c.id)
$$;


ALTER FUNCTION "public"."servico_email_caixas"("p_user" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_email_conceder"("p_user" "uuid", "p_caixa" "uuid", "p_alvo" "uuid", "p_sim" boolean) RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_emp uuid;
begin
  select empresa_id into v_emp from caixas_email where id = p_caixa;
  if not found or not private.email_pode(p_user, v_emp) then raise exception 'Só o administrador pode dar acessos a esta caixa.'; end if;
  if p_sim then
    if not (case when v_emp is null then exists (select 1 from administradores_plataforma where user_id = p_alvo and ativo)
                 else exists (select 1 from funcionarios where id = p_alvo and ativo and empresa_id = v_emp) end) then
      raise exception 'Esse funcionário não pertence a esta equipa.'; end if;
    insert into caixas_email_acesso (caixa_id, user_id, concedido_por) values (p_caixa, p_alvo, p_user) on conflict do nothing;
  else
    delete from caixas_email_acesso where caixa_id = p_caixa and user_id = p_alvo;
  end if;
end $$;


ALTER FUNCTION "public"."servico_email_conceder"("p_user" "uuid", "p_caixa" "uuid", "p_alvo" "uuid", "p_sim" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_email_credenciais"("p_user" "uuid", "p_caixa" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare r caixas_email; v_senha text;
begin
  select * into r from caixas_email where id = p_caixa;
  if not found or not private.email_usar(p_user, p_caixa) then raise exception 'Caixa de email inexistente.'; end if;
  select decrypted_secret into v_senha from vault.decrypted_secrets where id = r.segredo_id;
  return jsonb_build_object('elolog', r.empresa_id is null, 'gerir', private.email_pode(p_user, r.empresa_id), 'email', r.email, 'nome', r.nome,
    'imap_host', r.imap_host, 'imap_porta', r.imap_porta, 'smtp_host', r.smtp_host, 'smtp_porta', r.smtp_porta, 'utilizador', r.utilizador, 'senha', v_senha);
end $$;


ALTER FUNCTION "public"."servico_email_credenciais"("p_user" "uuid", "p_caixa" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_email_credenciais2"("p_user" "uuid", "p_caixa" "uuid", "p_uid" bigint DEFAULT NULL::bigint) RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare r caixas_email; v_senha text; v_restrito boolean := false;
begin
  select * into r from caixas_email where id = p_caixa;
  if not found then raise exception 'Caixa de email inexistente.'; end if;
  if not private.email_usar(p_user, p_caixa) then
    if p_uid is null or not private.email_da_equipa(p_user, p_caixa)
       or not exists (select 1 from email_atribuicoes where caixa_id = p_caixa and uid = p_uid and atribuido_a = p_user) then
      raise exception 'Caixa de email inexistente.'; end if;
    v_restrito := true;
  end if;
  select decrypted_secret into v_senha from vault.decrypted_secrets where id = r.segredo_id;
  return jsonb_build_object('elolog', r.empresa_id is null, 'gerir', private.email_pode(p_user, r.empresa_id), 'restrito', v_restrito,
    'email', r.email, 'nome', r.nome, 'imap_host', r.imap_host, 'imap_porta', r.imap_porta, 'smtp_host', r.smtp_host, 'smtp_porta', r.smtp_porta,
    'utilizador', r.utilizador, 'senha', v_senha);
end $$;


ALTER FUNCTION "public"."servico_email_credenciais2"("p_user" "uuid", "p_caixa" "uuid", "p_uid" bigint) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_email_equipa"("p_user" "uuid", "p_caixa" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_emp uuid;
begin
  if not private.email_usar(p_user, p_caixa) then raise exception 'Sem acesso a esta caixa.'; end if;
  select empresa_id into v_emp from caixas_email where id = p_caixa;
  return coalesce((select jsonb_agg(x order by x->>'nome') from (
      select jsonb_build_object('user_id', a.user_id, 'nome', a.nome, 'papel', a.papel) x from administradores_plataforma a
        where v_emp is null and a.ativo and a.user_id <> p_user
      union all
      select jsonb_build_object('user_id', f.id, 'nome', f.nome, 'papel', f.papel::text) from funcionarios f
        where v_emp is not null and f.empresa_id = v_emp and f.ativo and f.id <> p_user) t), '[]'::jsonb);
end $$;


ALTER FUNCTION "public"."servico_email_equipa"("p_user" "uuid", "p_caixa" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_email_gravar"("p_user" "uuid", "p_id" "uuid", "p_dados" "jsonb", "p_senha" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare r caixas_email; v_emp uuid; v_seg uuid;
begin
  if p_id is not null then
    select * into r from caixas_email where id = p_id;
    if not found or not private.email_pode(p_user, r.empresa_id) then raise exception 'Caixa de email inexistente.'; end if;
    v_emp := r.empresa_id;
  else
    if private.email_pode(p_user, null) and coalesce(p_dados->>'ambito', 'elolog') = 'elolog' then v_emp := null;
    else select empresa_id into v_emp from funcionarios where id = p_user and ativo and papel = 'admin_empresa';
      if v_emp is null then raise exception 'Sem permissão para configurar caixas de email.'; end if; end if;
    if (select count(*) from caixas_email where empresa_id is not distinct from v_emp) >= 5 then raise exception 'Máximo de 5 caixas de email.'; end if;
    if p_senha is null then raise exception 'Indique a palavra-passe da caixa.'; end if;
  end if;
  insert into caixas_email as c (id, empresa_id, email, nome, imap_host, imap_porta, smtp_host, smtp_porta, utilizador, criado_por)
  values (coalesce(p_id, gen_random_uuid()), v_emp, lower(trim(p_dados->>'email')), left(coalesce(trim(p_dados->>'nome'), ''), 80),
          lower(trim(p_dados->>'imap_host')), 993, lower(trim(p_dados->>'smtp_host')), 465, trim(p_dados->>'utilizador'), p_user)
  on conflict (id) do update set email = excluded.email, nome = excluded.nome, imap_host = excluded.imap_host,
    smtp_host = excluded.smtp_host, utilizador = excluded.utilizador, updated_at = now()
  returning * into r;
  if p_senha is not null then
    if r.segredo_id is null then
      v_seg := vault.create_secret(p_senha, 'email_caixa_' || r.id::text, 'Palavra-passe da caixa ' || r.email);
      update caixas_email set segredo_id = v_seg where id = r.id;
    else perform vault.update_secret(r.segredo_id, p_senha); end if;
  end if;
  return jsonb_build_object('id', r.id, 'email', r.email);
exception when unique_violation then raise exception 'Essa caixa de email já está configurada.';
end $$;


ALTER FUNCTION "public"."servico_email_gravar"("p_user" "uuid", "p_id" "uuid", "p_dados" "jsonb", "p_senha" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_email_remover"("p_user" "uuid", "p_caixa" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_emp uuid;
begin
  select empresa_id into v_emp from caixas_email where id = p_caixa;
  if not found or not private.email_pode(p_user, v_emp) then raise exception 'Caixa de email inexistente.'; end if;
  delete from caixas_email where id = p_caixa;
end $$;


ALTER FUNCTION "public"."servico_email_remover"("p_user" "uuid", "p_caixa" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_email_respondido"("p_user" "uuid", "p_caixa" "uuid", "p_uid" bigint) RETURNS "void"
    LANGUAGE "sql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  update email_atribuicoes set estado = 'respondido', updated_at = now() where caixa_id = p_caixa and uid = p_uid and atribuido_a = p_user
$$;


ALTER FUNCTION "public"."servico_email_respondido"("p_user" "uuid", "p_caixa" "uuid", "p_uid" bigint) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_emails_enviados_hoje"() RETURNS integer
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select count(*)::int from emails_fila
   where estado = 'enviado' and enviado_em >= (date_trunc('day', now() at time zone 'UTC') at time zone 'UTC')
$$;


ALTER FUNCTION "public"."servico_emails_enviados_hoje"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_empresa_definir_senha"("p_id" "uuid", "p_senha" "text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if length(coalesce(p_senha, '')) < 8 then raise exception 'A palavra-passe da empresa é demasiado curta (mínimo 8 caracteres).'; end if;
  insert into empresa_segredos (empresa_id, segredo_hash) values (p_id, extensions.crypt(p_senha, extensions.gen_salt('bf')))
  on conflict (empresa_id) do update set segredo_hash = excluded.segredo_hash;
  delete from tentativas_gate where chave = p_id::text;
  insert into notificacoes (empresa_id, tipo, titulo, corpo)
  values (p_id, 'seguranca', 'Palavra-passe da empresa alterada', 'A palavra-passe de acesso da empresa foi reposta através do email oficial.');
end $$;


ALTER FUNCTION "public"."servico_empresa_definir_senha"("p_id" "uuid", "p_senha" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_empresa_reposicao"("p_nome" "text", "p_nif" "text", "p_id" "uuid" DEFAULT NULL::"uuid") RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select jsonb_build_object('id', e.id, 'nome', coalesce(e.nome_comercial, e.nome), 'email', e.email, 'estado', e.estado,
    'impressao', md5(coalesce(s.segredo_hash, '') || e.id::text))
  from empresas e left join empresa_segredos s on s.empresa_id = e.id
  where (p_id is not null and e.id = p_id)
     or (p_id is null and private.norm(e.nif) = private.norm(p_nif) and private.norm(e.nome) = private.norm(p_nome))
  limit 1
$$;


ALTER FUNCTION "public"."servico_empresa_reposicao"("p_nome" "text", "p_nif" "text", "p_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_encerrar_sessoes"("p_alvo" "uuid") RETURNS "void"
    LANGUAGE "sql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  delete from sessoes_empresa where user_id = p_alvo
$$;


ALTER FUNCTION "public"."servico_encerrar_sessoes"("p_alvo" "uuid") OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."administradores_plataforma" (
    "user_id" "uuid" NOT NULL,
    "nome" "text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "email" "text",
    "papel" "text" DEFAULT 'admin'::"text" NOT NULL,
    "ativo" boolean DEFAULT true NOT NULL,
    "criado_por" "uuid",
    CONSTRAINT "administradores_plataforma_papel_chk" CHECK (("papel" = ANY (ARRAY['admin'::"text", 'operador'::"text", 'apoio'::"text"])))
);


ALTER TABLE "public"."administradores_plataforma" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_equipa_alterar"("p_alvo" "uuid", "p_ativo" boolean, "p_papel" "text", "p_autor" "uuid") RETURNS "public"."administradores_plataforma"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare r administradores_plataforma;
begin
  if not public.servico_equipa_pode_gerir(p_autor) then raise exception 'Só um administrador da plataforma pode alterar a equipa.'; end if;
  if p_alvo = p_autor then raise exception 'Não pode alterar o seu próprio acesso.'; end if;
  if p_papel is not null and p_papel not in ('admin','operador','apoio') then raise exception 'Função inválida.'; end if;
  update administradores_plataforma set ativo = coalesce(p_ativo, ativo), papel = coalesce(p_papel, papel) where user_id = p_alvo returning * into r;
  if not found then raise exception 'Funcionário inexistente.'; end if;
  if not exists (select 1 from administradores_plataforma where ativo and papel = 'admin') then raise exception 'Tem de existir pelo menos um administrador ativo.'; end if;
  insert into auditoria (user_id, papel, acao, entidade, entidade_id, depois)
    values (p_autor, 'admin_plataforma', 'alterar_funcionario_plataforma', 'administradores_plataforma', p_alvo::text, jsonb_build_object('ativo', r.ativo, 'papel', r.papel));
  return r;
end $$;


ALTER FUNCTION "public"."servico_equipa_alterar"("p_alvo" "uuid", "p_ativo" boolean, "p_papel" "text", "p_autor" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_equipa_criar"("p_user" "uuid", "p_nome" "text", "p_email" "text", "p_papel" "text", "p_autor" "uuid") RETURNS "public"."administradores_plataforma"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare r administradores_plataforma;
begin
  if not public.servico_equipa_pode_gerir(p_autor) then raise exception 'Só um administrador da plataforma pode criar funcionários.'; end if;
  if p_papel not in ('admin','operador','apoio') then raise exception 'Função inválida.'; end if;
  insert into administradores_plataforma (user_id, nome, email, papel, ativo, criado_por)
    values (p_user, left(trim(p_nome), 120), lower(trim(p_email)), p_papel, true, p_autor) returning * into r;
  insert into auditoria (user_id, papel, acao, entidade, entidade_id, depois)
    values (p_autor, 'admin_plataforma', 'criar_funcionario_plataforma', 'administradores_plataforma', p_user::text, jsonb_build_object('papel', p_papel, 'email', r.email));
  return r;
end $$;


ALTER FUNCTION "public"."servico_equipa_criar"("p_user" "uuid", "p_nome" "text", "p_email" "text", "p_papel" "text", "p_autor" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_equipa_pode_gerir"("p_user" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select exists (select 1 from administradores_plataforma where user_id = p_user and ativo and papel = 'admin')
$$;


ALTER FUNCTION "public"."servico_equipa_pode_gerir"("p_user" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_exportar_dados"() RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare r record; j jsonb; res jsonb := '{}'::jsonb; n int := 0;
begin
  for r in select ns.nspname as esquema, c.relname as tabela from pg_class c join pg_namespace ns on ns.oid = c.relnamespace
           where c.relkind = 'r' and ns.nspname in ('public', 'private') order by 1, 2 loop
    execute format('select coalesce(jsonb_agg(to_jsonb(x)), ''[]''::jsonb) from %I.%I x', r.esquema, r.tabela) into j;
    res := res || jsonb_build_object(r.esquema || '.' || r.tabela, j); n := n + jsonb_array_length(j);
  end loop;
  return jsonb_build_object('formato', 'elolog-dados-1', 'gerado_em', now(), 'registos', n, 'tabelas', res);
end $$;


ALTER FUNCTION "public"."servico_exportar_dados"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_funcionario_por_numero"("p_nif" "text", "p_numero" "text") RETURNS TABLE("user_id" "uuid", "email" "text", "nome" "text", "papel" "public"."papel_funcionario", "ativo" boolean, "empresa_id" "uuid", "empresa_nome" "text", "empresa_aprovada" boolean)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select f.id, f.email, f.nome, f.papel, f.ativo, e.id, coalesce(e.nome_comercial, e.nome), e.estado = 'aprovada'
  from funcionarios f join empresas e on e.id = f.empresa_id
  where private.norm(e.nif) = private.norm(regexp_replace(coalesce(p_nif, ''), '\s', '', 'g'))
    and ltrim(upper(f.numero_interno), '0') = ltrim(upper(trim(coalesce(p_numero, ''))), '0')
    and trim(coalesce(p_numero, '')) <> ''
  limit 1
$$;


ALTER FUNCTION "public"."servico_funcionario_por_numero"("p_nif" "text", "p_numero" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_here_contar"("p_tipo" "text", "p_max" integer) RETURNS boolean
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v int; m text := to_char(now() at time zone 'Europe/Lisbon', 'YYYY-MM');
begin
  if p_tipo not in ('rota', 'morada') or p_max < 0 then raise exception 'Parâmetros inválidos.'; end if;
  insert into here_uso (mes, tipo, total) values (m, p_tipo, 1)
  on conflict (mes, tipo) do update set total = here_uso.total + 1, atualizado_em = now() where here_uso.total < p_max
  returning total into v;
  return v is not null and v <= p_max;
end $$;


ALTER FUNCTION "public"."servico_here_contar"("p_tipo" "text", "p_max" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_limite"("p_chave" "text", "p_max" integer, "p_janela_min" integer) RETURNS boolean
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$ declare v_falhas int; begin
  if coalesce(p_chave, '') = '' or p_max < 1 or p_janela_min < 1 then
    raise exception 'Parâmetros de limite inválidos.'; end if;
  delete from tentativas_gate where ultima_falha < now() - interval '2 days';
  insert into tentativas_gate (chave, falhas, ultima_falha) values (p_chave, 1, now())
  on conflict (chave) do update
    set falhas = case when tentativas_gate.ultima_falha < now() - make_interval(mins => p_janela_min)
                      then 1 else tentativas_gate.falhas + 1 end, ultima_falha = now()
  returning falhas into v_falhas; return v_falhas <= p_max; end $$;


ALTER FUNCTION "public"."servico_limite"("p_chave" "text", "p_max" integer, "p_janela_min" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_marcar_email"("p_id" "uuid", "p_resultado" "text", "p_fornecedor_id" "text" DEFAULT NULL::"text", "p_erro" "text" DEFAULT NULL::"text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v emails_fila;
begin
  select * into v from emails_fila where id = p_id for update;
  if not found then return; end if;
  if p_resultado = 'enviado' then
    update emails_fila set estado = 'enviado', enviado_em = now(), fornecedor_id = left(p_fornecedor_id, 120),
                           erro = null, reservado_ate = null where id = p_id;
  elsif p_resultado = 'falhou' then
    update emails_fila set estado = 'falhou', erro = left(coalesce(p_erro, 'Falha definitiva.'), 300), reservado_ate = null where id = p_id;
  elsif p_resultado = 'libertar' then
    update emails_fila set estado = 'pendente', tentativas = greatest(v.tentativas - 1, 0), reservado_ate = null,
                           proxima_tentativa = now() + interval '2 minutes', erro = left(p_erro, 300) where id = p_id;
  elsif p_resultado = 'repetir' then
    if v.tentativas >= 5 then
      update emails_fila set estado = 'falhou', erro = left(coalesce(p_erro, 'Falha temporária repetida.'), 300), reservado_ate = null where id = p_id;
    else
      update emails_fila set estado = 'pendente', reservado_ate = null, erro = left(p_erro, 300),
                             proxima_tentativa = now() + make_interval(mins => least(60, (2 ^ v.tentativas)::int)) where id = p_id;
    end if;
  else
    raise exception 'Resultado desconhecido: %', p_resultado;
  end if;
end $$;


ALTER FUNCTION "public"."servico_marcar_email"("p_id" "uuid", "p_resultado" "text", "p_fornecedor_id" "text", "p_erro" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_navios_seguidos"() RETURNS TABLE("mmsi" "text")
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select distinct mmsi from navios_seguidos order by 1 limit 50 $$;


ALTER FUNCTION "public"."servico_navios_seguidos"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_obter_funcionario"("p_empresa" "uuid", "p_alvo" "uuid") RETURNS "public"."funcionarios"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select * from funcionarios where id = p_alvo and empresa_id = p_empresa $$;


ALTER FUNCTION "public"."servico_obter_funcionario"("p_empresa" "uuid", "p_alvo" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_pedidos_mbway_pendentes"() RETURNS TABLE("id" "uuid", "order_id" "text", "request_id" "text", "valor" numeric, "chave" "text", "sandbox" boolean)
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  update pedidos_pagamento pp set estado = 'expirado', updated_at = now()
    where pp.estado = 'pendente' and (pp.metodo = 'mbway' and pp.created_at < now() - interval '30 minutes' or pp.expira_em < now());
  return query select pp.id, pp.order_id, pp.request_id, pp.valor, c.mbway_key, c.sandbox from pedidos_pagamento pp
    join empresa_pagamentos_config c on c.empresa_id = pp.empresa_id
    where pp.metodo = 'mbway' and pp.estado = 'pendente' and pp.request_id is not null limit 50;
end $$;


ALTER FUNCTION "public"."servico_pedidos_mbway_pendentes"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_preparar_pedido"("p_cliente" "uuid", "p_encomenda" "text", "p_metodo" "text", "p_telemovel" "text", "p_valor" numeric DEFAULT NULL::numeric) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $_$
declare en encomendas; c empresa_pagamentos_config; v_pago numeric; v_falta numeric; v_min numeric; v_valor numeric; p pedidos_pagamento;
begin
  select * into en from encomendas where codigo = p_encomenda and cliente_id = p_cliente;
  if en.id is null then raise exception 'Encomenda não encontrada.'; end if;
  select * into c from empresa_pagamentos_config where empresa_id = en.empresa_id and ativo;
  if c.empresa_id is null then raise exception 'Esta empresa ainda não aceita pagamentos online.'; end if;
  if p_metodo = 'multibanco' and c.mb_key is null or p_metodo = 'mbway' and c.mbway_key is null then
    raise exception 'Método não disponível para esta empresa.'; end if;
  if p_metodo = 'mbway' and coalesce(p_telemovel, '') !~ '^9[1236][0-9]{7}$' then
    raise exception 'Indique um telemóvel português válido (9 dígitos).'; end if;
  if (select count(*) from pedidos_pagamento where encomenda_id = en.id and created_at > now() - interval '1 hour') >= 6 then
    raise exception 'Demasiados pedidos de pagamento seguidos. Tente daqui a pouco.'; end if;
  select coalesce(sum(valor), 0) into v_pago from pagamentos where encomenda_id = en.id and estado = 'pago' and tipo <> 'reembolso';
  v_falta := round(coalesce(en.preco_total, 0) - v_pago, 2);
  if v_falta <= 0 then raise exception 'Esta encomenda já está paga.'; end if;
  if p_valor is null then v_valor := v_falta;
  else
    v_valor := round(p_valor, 2);
    v_min := private.prestacao_minima(en.preco_total, v_falta);
    if v_valor > v_falta then raise exception 'O valor não pode passar o que falta pagar (% €).', private.valor_pt(v_falta); end if;
    if v_valor < v_min then raise exception 'Cada prestação tem de ser de pelo menos % €.', private.valor_pt(v_min); end if;
  end if;
  select * into p from pedidos_pagamento where encomenda_id = en.id and metodo = 'multibanco' and p_metodo = 'multibanco'
    and estado = 'pendente' and valor = v_valor and referencia is not null and (expira_em is null or expira_em > now()) limit 1;
  if p.id is not null then return jsonb_build_object('reutilizar', true, 'pedido', to_jsonb(p)); end if;
  update pedidos_pagamento set estado = 'expirado', updated_at = now() where encomenda_id = en.id and estado = 'pendente' and metodo = p_metodo;
  insert into pedidos_pagamento (order_id, empresa_id, encomenda_id, cliente_id, metodo, valor, telemovel)
  values ('EL' || upper(substr(md5(gen_random_uuid()::text), 1, 12)), en.empresa_id, en.id, p_cliente, p_metodo, v_valor, nullif(p_telemovel, ''))
  returning * into p;
  return jsonb_build_object('reutilizar', false, 'pedido', to_jsonb(p), 'sandbox', c.sandbox,
    'chave', case when p_metodo = 'multibanco' then c.mb_key else c.mbway_key end,
    'descricao', 'Encomenda ' || en.codigo || case when v_valor < v_falta then ' (prestação)' else '' end);
end $_$;


ALTER FUNCTION "public"."servico_preparar_pedido"("p_cliente" "uuid", "p_encomenda" "text", "p_metodo" "text", "p_telemovel" "text", "p_valor" numeric) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_preparar_remocao"("p_empresa" "uuid", "p_alvo" "uuid", "p_autor" "uuid") RETURNS "public"."funcionarios"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_f funcionarios;
begin
  v_f := private.validar_alteracao_acesso(p_empresa, p_alvo, p_autor, true);
  delete from sessoes_empresa where user_id = p_alvo;
  return v_f;
end $$;


ALTER FUNCTION "public"."servico_preparar_remocao"("p_empresa" "uuid", "p_alvo" "uuid", "p_autor" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_registar_bloqueio"("p_funcao" "text", "p_motivo" "text", "p_user" "uuid" DEFAULT NULL::"uuid") RETURNS "void"
    LANGUAGE "sql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  insert into auditoria (user_id, papel, acao, entidade, motivo)
  values (p_user, 'sistema', 'bloqueio_seguranca', left(coalesce(p_funcao, '?'), 60), left(coalesce(p_motivo, ''), 300)) $$;


ALTER FUNCTION "public"."servico_registar_bloqueio"("p_funcao" "text", "p_motivo" "text", "p_user" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_registar_prestador"("p_user" "uuid", "p_nome" "text", "p_nif" "text", "p_email" "text", "p_telefone" "text", "p_senha_empresa" "text", "p_admin_nome" "text", "p_admin_email" "text", "p_plano" "text", "p_metodo" "text", "p_referencia" "text") RETURNS "uuid"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$ declare v_plano planos;
  v_emp   uuid; begin
  if length(coalesce(p_senha_empresa, '')) < 8 then raise exception 'A palavra-passe da empresa é demasiado curta.'; end if;
  if not exists (select 1 from auth.users where id = p_user) then raise exception 'Utilizador de autenticação inexistente.'; end if;
  select * into v_plano from planos
   where lower(nome) = lower(trim(p_plano)) and ativo and not personalizado and preco_mensal > 0;
  if not found then raise exception 'O plano escolhido não está disponível.'; end if;
  if exists (select 1 from empresas where private.norm(nif) = private.norm(p_nif)) then
    raise exception 'Já existe uma empresa registada com este NIF.' using errcode = 'unique_violation';
  end if; insert into empresas (nome, nif, email, telefone, estado)
    values (trim(p_nome), trim(p_nif), lower(trim(p_email)), nullif(trim(p_telefone), ''), 'pendente')
    returning id into v_emp; insert into empresa_segredos (empresa_id, segredo_hash)
    values (v_emp, extensions.crypt(p_senha_empresa, extensions.gen_salt('bf')));
  -- O pagamento só é DECLARADO aqui (método e referência). pago_em fica nulo até a administração o confirmar;
  -- decidir_empresa() recusa aprovar uma subscrição paga sem confirmação.
  insert into subscricoes (empresa_id, plano_id, estado, periodicidade, valor, metodo_pagamento, referencia)
    values (v_emp, v_plano.id, 'pendente', 'mensal', v_plano.preco_mensal,
            nullif(trim(p_metodo), ''), nullif(trim(p_referencia), ''));
  insert into funcionarios (id, empresa_id, nome, email, papel)
    values (p_user, v_emp, trim(p_admin_nome), lower(trim(p_admin_email)), 'admin_empresa');
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, depois)
    values (v_emp, p_user, 'admin_empresa', 'registo_prestador', 'empresas', v_emp::text,
            jsonb_build_object('plano', v_plano.nome, 'termos_aceites', true, 'aceites_em', now()));
  return v_emp; end $$;


ALTER FUNCTION "public"."servico_registar_prestador"("p_user" "uuid", "p_nome" "text", "p_nif" "text", "p_email" "text", "p_telefone" "text", "p_senha_empresa" "text", "p_admin_nome" "text", "p_admin_email" "text", "p_plano" "text", "p_metodo" "text", "p_referencia" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_renovar_acesso_temporario"("p_autor" "uuid", "p_empresa" "uuid", "p_codigo" "text", "p_expira" timestamp with time zone) RETURNS TABLE("user_id" "uuid", "email" "text", "nome" "text", "empresa" "text", "nif" "text")
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
begin
  if not public.servico_equipa_pode_gerir(p_autor) then raise exception 'Só um administrador da plataforma pode reenviar códigos.'; end if;
  if length(coalesce(p_codigo, '')) < 10 then raise exception 'Código temporário inválido.'; end if;
  update acessos_temporarios t set expira_em = p_expira, criado_por = p_autor where t.empresa_id = p_empresa;
  if not found then raise exception 'Esta empresa já concluiu o primeiro acesso.'; end if;
  update empresa_segredos set segredo_hash = extensions.crypt(p_codigo, extensions.gen_salt('bf')) where empresa_id = p_empresa;
  delete from tentativas_gate where chave = p_empresa::text;
  return query select t.user_id, f.email, f.nome, e.nome, e.nif
    from acessos_temporarios t join funcionarios f on f.id = t.user_id join empresas e on e.id = t.empresa_id where t.empresa_id = p_empresa;
end $$;


ALTER FUNCTION "public"."servico_renovar_acesso_temporario"("p_autor" "uuid", "p_empresa" "uuid", "p_codigo" "text", "p_expira" timestamp with time zone) OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."emails_fila" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "notificacao_id" "uuid" NOT NULL,
    "destinatario" "text" NOT NULL,
    "destino" "text" NOT NULL,
    "tipo" "text" NOT NULL,
    "titulo" "text" NOT NULL,
    "corpo" "text",
    "estado" "text" DEFAULT 'pendente'::"text" NOT NULL,
    "tentativas" integer DEFAULT 0 NOT NULL,
    "proxima_tentativa" timestamp with time zone DEFAULT "now"() NOT NULL,
    "reservado_ate" timestamp with time zone,
    "fornecedor_id" "text",
    "erro" "text",
    "enviado_em" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "emails_fila_destinatario_check" CHECK ((("length"("destinatario") <= 254) AND ("destinatario" ~* '^[^\s@]+@[^\s@]+\.[^\s@]+$'::"text"))),
    CONSTRAINT "emails_fila_destino_check" CHECK (("destino" = ANY (ARRAY['plataforma'::"text", 'empresa'::"text", 'utilizador'::"text"]))),
    CONSTRAINT "emails_fila_estado_check" CHECK (("estado" = ANY (ARRAY['pendente'::"text", 'a_enviar'::"text", 'enviado'::"text", 'falhou'::"text"])))
);


ALTER TABLE "public"."emails_fila" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_reservar_emails"("p_max" integer DEFAULT 20, "p_reserva_min" integer DEFAULT 5) RETURNS SETOF "public"."emails_fila"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_ids uuid[];
begin
  if p_max < 1 or p_max > 100 or p_reserva_min < 1 then raise exception 'Parâmetros inválidos.'; end if;

  update emails_fila set estado = 'falhou', erro = 'Expirado: mais de 3 dias na fila.'
   where estado = 'pendente' and created_at < now() - interval '3 days';
  delete from emails_fila where estado in ('enviado', 'falhou') and created_at < now() - interval '90 days';

  -- skip locked: duas chamadas em simultâneo nunca reservam as mesmas linhas
  select array_agg(s.id) into v_ids from (
    select id from emails_fila
     where (estado = 'pendente' and proxima_tentativa <= now())
        or (estado = 'a_enviar' and reservado_ate < now())
     order by created_at
     limit p_max
     for update skip locked) s;
  if v_ids is null then return; end if;

  update emails_fila
     set estado = 'a_enviar', tentativas = tentativas + 1, reservado_ate = now() + make_interval(mins => p_reserva_min)
   where id = any (v_ids);

  return query select * from emails_fila where id = any (v_ids) order by created_at;
end $$;


ALTER FUNCTION "public"."servico_reservar_emails"("p_max" integer, "p_reserva_min" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_segredo_cron"() RETURNS "text"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  select decrypted_secret from vault.decrypted_secrets where name = 'cron_secret' $$;


ALTER FUNCTION "public"."servico_segredo_cron"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_seguimento_marcar"("p_simulacao" "uuid", "p_ok" boolean, "p_erro" "text" DEFAULT NULL::"text", "p_saltar" boolean DEFAULT false) RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v seguimento_simulacoes;
begin
  select * into v from seguimento_simulacoes where simulacao_id = p_simulacao for update;
  if not found then return; end if;
  if not p_ok and not p_saltar then
    update seguimento_simulacoes set proximo_envio = now() + interval '1 hour', erro = left(p_erro, 300), updated_at = now() where simulacao_id = p_simulacao;
    return;
  end if;
  if v.fluxo = 'boas_vindas' or v.passo >= 2 then
    update seguimento_simulacoes set passo = v.passo + 1, estado = 'concluido', proximo_envio = null, ultimo_envio = case when p_ok then now() else ultimo_envio end,
      erro = null, updated_at = now() where simulacao_id = p_simulacao;
  else
    update seguimento_simulacoes set passo = v.passo + 1, ultimo_envio = case when p_ok then now() else ultimo_envio end, erro = null, updated_at = now(),
      proximo_envio = v.consentimento_em + case v.passo when 0 then interval '3 days' else interval '7 days' end
     where simulacao_id = p_simulacao;
  end if;
end $$;


ALTER FUNCTION "public"."servico_seguimento_marcar"("p_simulacao" "uuid", "p_ok" boolean, "p_erro" "text", "p_saltar" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_seguimento_pendentes"("p_limite" integer DEFAULT 50) RETURNS TABLE("simulacao_id" "uuid", "email" "text", "nome" "text", "fluxo" "text", "passo" integer, "token" "uuid", "codigo" "text", "origem" "text", "destino" "text", "estado_simulacao" "text", "propostas" integer, "encomenda" "text")
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  return query
  with alvo as (
    select s.simulacao_id from seguimento_simulacoes s
     where s.estado = 'ativo' and s.proximo_envio <= now() order by s.proximo_envio limit greatest(1, least(p_limite, 200))
     for update skip locked),
  reserva as (
    update seguimento_simulacoes s set proximo_envio = now() + interval '15 minutes', updated_at = now()
      from alvo where s.simulacao_id = alvo.simulacao_id returning s.*)
  select r.simulacao_id, r.email, coalesce(c.nome, u.raw_user_meta_data ->> 'nome', '')::text, r.fluxo, r.passo, r.token,
         si.codigo, si.origem, si.destino, si.estado::text,
         (select count(*)::int from propostas p where p.simulacao_id = r.simulacao_id and p.estado = 'enviada'),
         (select e.codigo from encomendas e where e.simulacao_id = r.simulacao_id order by e.created_at desc limit 1)
    from reserva r join simulacoes si on si.id = r.simulacao_id
    left join clientes c on c.id = r.user_id left join auth.users u on u.id = r.user_id;
end $$;


ALTER FUNCTION "public"."servico_seguimento_pendentes"("p_limite" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_seguimento_sair"("p_token" "uuid") RETURNS boolean
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  update seguimento_simulacoes set estado = 'cancelado', motivo = 'pediu para deixar de receber', proximo_envio = null, updated_at = now()
   where token = p_token and fluxo = 'nutricao' and estado = 'ativo';
  return found;
end $$;


ALTER FUNCTION "public"."servico_seguimento_sair"("p_token" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_sessao_reforcada"("p_user" "uuid", "p_session" "text") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select exists (select 1 from sessoes_reserva s where s.user_id = p_user and s.session_id::text = p_session and s.valida_ate > now()) $$;


ALTER FUNCTION "public"."servico_sessao_reforcada"("p_user" "uuid", "p_session" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_utilizador_existe"("p_email" "text") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'auth'
    AS $$
  select exists (select 1 from auth.users u where lower(u.email) = lower(trim(p_email))) $$;


ALTER FUNCTION "public"."servico_utilizador_existe"("p_email" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_validar_documento"("p_codigo" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $_$
declare d documentos_emitidos; ultima int;
begin
  if p_codigo !~ '^[0-9a-f]{24}$' then return jsonb_build_object('encontrado', false); end if;
  select * into d from documentos_emitidos where codigo_validacao = p_codigo;
  if not found then return jsonb_build_object('encontrado', false); end if;
  select max(versao) into ultima from documentos_emitidos where empresa_id = d.empresa_id and numero = d.numero;
  insert into documentos_eventos (documento_id, acao, user_id) values (d.id, 'validado', auth.uid());
  return jsonb_build_object('encontrado', true, 'tipo', d.tipo, 'numero', d.numero, 'versao', d.versao, 'versao_atual', ultima, 'estado', d.estado,
    'emitido_em', d.emitido_em, 'referencia', d.referencia, 'empresa', d.dados -> 'empresa' ->> 'nome', 'sha256', d.sha256,
    'logotipo', (select logotipo from empresas_marca where empresa_id = d.empresa_id));
end $_$;


ALTER FUNCTION "public"."servico_validar_documento"("p_codigo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_verificar_limite_funcionarios"("p_empresa" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$ declare v_max int; v_ativos int; begin
  select pl.max_funcionarios into v_max from subscricoes s join planos pl on pl.id = s.plano_id
   where s.empresa_id = p_empresa and s.estado = 'ativa';
  select count(*) into v_ativos from funcionarios where empresa_id = p_empresa and ativo;
  if v_max is not null and v_ativos >= v_max then
    raise exception 'O plano da empresa permite % funcionários ativos e já estão todos em uso.', v_max;
  end if; end $$;


ALTER FUNCTION "public"."servico_verificar_limite_funcionarios"("p_empresa" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_webhook_resultado"("p_id" bigint, "p_ok" boolean, "p_erro" "text" DEFAULT NULL::"text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e eventos_saida;
begin
  update eventos_saida set tentativas = tentativas + 1, enviado_em = case when p_ok then now() end, ultimo_erro = case when p_ok then null else left(p_erro, 300) end,
    estado = case when p_ok then 'enviado' when tentativas + 1 >= 8 then 'falhou' else 'pendente' end,
    proxima_em = now() + make_interval(mins => least(power(2, tentativas + 1)::int, 240)) where id = p_id returning * into e;
  update integracoes_webhook set ultimo_estado = case when p_ok then 'entregue' else 'falhou: ' || left(coalesce(p_erro, ''), 120) end, ultimo_em = now() where empresa_id = e.empresa_id;
end $$;


ALTER FUNCTION "public"."servico_webhook_resultado"("p_id" bigint, "p_ok" boolean, "p_erro" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_webhooks_pendentes"("p_limite" integer DEFAULT 25) RETURNS TABLE("id" bigint, "empresa_id" "uuid", "tipo" "text", "encomenda_codigo" "text", "dados" "jsonb", "criado_em" timestamp with time zone, "tentativas" integer, "url" "text", "segredo" "text")
    LANGUAGE "sql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select e.id, e.empresa_id, e.tipo, e.encomenda_codigo, e.dados, e.criado_em, e.tentativas, w.url,
         (select decrypted_secret from vault.decrypted_secrets v where v.name = 'webhook_' || e.empresa_id)
    from eventos_saida e join integracoes_webhook w on w.empresa_id = e.empresa_id and w.ativo
   where e.estado = 'pendente' and e.proxima_em <= now() order by e.id limit least(greatest(p_limite, 1), 100) $$;


ALTER FUNCTION "public"."servico_webhooks_pendentes"("p_limite" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_whatsapp_estado"("p_codigo" "text", "p_telefone" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare e encomendas; v_tel text := right(regexp_replace(coalesce(p_telefone, ''), '\D', '', 'g'), 9); v_ok boolean;
begin
  if length(v_tel) < 9 then return jsonb_build_object('autorizado', false); end if;
  select * into e from encomendas where upper(codigo) = upper(trim(p_codigo));
  if not found then return jsonb_build_object('autorizado', false); end if;
  select v_tel in (
           right(regexp_replace(coalesce(e.cliente_telefone, ''), '\D', '', 'g'), 9),
           right(regexp_replace(coalesce(e.destinatario->>'telefone', ''), '\D', '', 'g'), 9),
           right(regexp_replace(coalesce((select c.telefone from clientes c where c.id = e.cliente_id), ''), '\D', '', 'g'), 9))
    into v_ok;
  if not coalesce(v_ok, false) then return jsonb_build_object('autorizado', false); end if;
  return jsonb_build_object('autorizado', true, 'codigo', e.codigo, 'estado', e.estado::text, 'origem', e.origem,
    'destino', e.destino, 'data_prevista', e.data_prevista, 'atualizado', e.updated_at,
    'prestador', (select coalesce(m.nome_comercial, m.nome) from empresas m where m.id = e.empresa_id));
end $$;


ALTER FUNCTION "public"."servico_whatsapp_estado"("p_codigo" "text", "p_telefone" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servico_whatsapp_pedido_humano"("p_telefone" "text", "p_nome" "text", "p_mensagem" "text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  insert into notificacoes (para_plataforma, tipo, titulo, corpo)
  values (true, 'apoio', 'Pedido de contacto por WhatsApp',
          left(coalesce(nullif(trim(p_nome), ''), 'Sem nome') || ' · +' || regexp_replace(coalesce(p_telefone, ''), '\D', '', 'g')
               || coalesce(' · «' || nullif(trim(p_mensagem), '') || '»', ''), 480));
  update whatsapp_conversas set humano_desde = now(), updated_at = now() where telefone = regexp_replace(p_telefone, '\D', '', 'g');
end $$;


ALTER FUNCTION "public"."servico_whatsapp_pedido_humano"("p_telefone" "text", "p_nome" "text", "p_mensagem" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."servicos_a_caminho"() RETURNS TABLE("codigo" "text", "tipo" "text", "lat" numeric, "lon" numeric, "precisao_m" integer, "eta" timestamp with time zone, "distancia_km" numeric, "previsto_ate" timestamp with time zone, "atualizado_em" timestamp with time zone, "estado" "text", "empresa" "text", "motorista" "text", "destino" "text")
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select e.codigo, t.tipo::text, s.lat, s.lon, s.precisao_m, s.eta, s.distancia_km, s.previsto_ate, s.atualizado_em,
         case when s.atualizado_em < now() - interval '20 minutes' then 'sem_sinal'
              when s.previsto_ate is not null and s.eta > s.previsto_ate + interval '15 minutes' then 'atrasado' else 'a_tempo' end,
         (select coalesce(m.nome_comercial, m.nome) from empresas m where m.id = s.empresa_id), split_part((select f.nome from funcionarios f where f.id = s.operador_id), ' ', 1),
         case when t.tipo = 'recolha' then e.morada_recolha else coalesce(e.destinatario ->> 'morada', e.destino) end
    from trabalhos_seguimento s join trabalhos_terreno t on t.id = s.trabalho_id left join encomendas e on e.id = s.encomenda_id
   where s.terminado_em is null
     and (private.e_admin_plataforma()
          or (s.empresa_id = private.minha_empresa() and (private.meu_papel() <> 'operador_terreno' or s.operador_id = auth.uid()))
          or (e.cliente_id = auth.uid() and s.atualizado_em > now() - interval '30 minutes'))
   order by s.atualizado_em desc limit 200 $$;


ALTER FUNCTION "public"."servicos_a_caminho"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."sessao_empresa_ativa"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$ select private.minha_empresa() is not null
$$;


ALTER FUNCTION "public"."sessao_empresa_ativa"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."simulacoes_administracao"("p_limite" integer DEFAULT 50) RETURNS TABLE("id" "uuid", "codigo" "text", "estado" "text", "origem" "text", "destino" "text", "tipo_carga" "text", "volume_m3" numeric, "peso_kg" numeric, "preco_estimado" numeric, "cliente" "text", "cliente_email" "text", "prestador" "text", "canal" "text", "created_at" timestamp with time zone, "enviada_em" timestamp with time zone)
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if not private.e_admin_plataforma() then raise exception 'Sem permissão.'; end if;
  return query
    select s.id, s.codigo::text, s.estado::text, s.origem, s.destino, s.tipo_carga, s.volume_m3, s.peso_kg, s.preco_estimado,
           coalesce(c.nome, s.remetente->>'nome')::text, coalesce(c.email, s.remetente->>'email')::text, e.nome::text, s.canal, s.created_at, s.enviada_em
      from simulacoes s left join clientes c on c.id = s.cliente_id left join empresas e on e.id = s.empresa_destinatario_id
     order by s.created_at desc limit least(greatest(coalesce(p_limite, 50), 1), 200);
end $$;


ALTER FUNCTION "public"."simulacoes_administracao"("p_limite" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."simular_preco"("p_empresa" "uuid", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text" DEFAULT NULL::"text", "p_quantidade" integer DEFAULT 0, "p_peso_kg" numeric DEFAULT 0, "p_volume_m3" numeric DEFAULT 0, "p_recolha_km" numeric DEFAULT 0, "p_servico" "text" DEFAULT NULL::"text", "p_descricao" "text" DEFAULT NULL::"text") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_emp uuid := p_empresa;
begin
  if not private.e_admin_plataforma() then
    if private.minha_empresa() is null or not private.papel_em(array['admin_empresa','financeiro']) then
      raise exception 'Só a administração Elolog ou o financeiro da empresa podem simular preços.' using errcode = '42501'; end if;
    v_emp := private.minha_empresa();
  end if;
  if v_emp is null then raise exception 'Escolha o prestador.'; end if;
  if least(coalesce(p_quantidade, 0), coalesce(p_peso_kg, 0), coalesce(p_volume_m3, 0), coalesce(p_recolha_km, 0)) < 0 then raise exception 'Valores negativos não são permitidos.'; end if;
  return private.motor_preco_d(v_emp, p_servico, p_origem, p_destino, p_tipo_carga, p_quantidade, p_peso_kg, p_volume_m3, p_recolha_km, p_descricao);
end $$;


ALTER FUNCTION "public"."simular_preco"("p_empresa" "uuid", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "p_quantidade" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_recolha_km" numeric, "p_servico" "text", "p_descricao" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."site_conteudo"() RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare s jsonb; p jsonb; f jsonb; v_cal jsonb := '[]'; v_saidas jsonb := '[]'; v_prest jsonb := '[]'; v_feed jsonb := '[]'; v_avisos jsonb := '[]';
begin
  select valor into s from site_definicoes where chave = 'saidas';
  select valor into p from site_definicoes where chave = 'prestadores';
  select valor into f from site_definicoes where chave = 'feed';
  s := coalesce(s, '{}'); p := coalesce(p, '{}'); f := coalesce(f, '{}');
  if coalesce((s ->> 'mostrar')::boolean, true) then
    select coalesce(jsonb_agg(x order by x ->> 'partida'), '[]') into v_saidas from (
      select jsonb_build_object('id', v.id, 'navio', v.navio, 'viagem', v.viagem, 'origem', v.porto_origem, 'destino', v.porto_destino,
             'partida', v.partida, 'chegada', v.chegada, 'fecho_carga', v.fecho_carga, 'prestador', e.nome,
             'estado', v.estado, 'viaturas', coalesce(v.aceita_viaturas, false), 'grupagem', coalesce(v.grupagem_m3, 0) > 0) x
        from viagens_maritimas v join empresas_disponiveis e on e.id = v.empresa_id
       where v.publicada and v.partida >= current_date and coalesce(v.estado, 'planeada') not in ('cancelada', 'partiu', 'chegou')
         and not (coalesce(s -> 'ocultas', '[]') ? v.id::text)
       order by v.partida limit least(greatest(coalesce((s ->> 'max')::int, 6), 1), 24)) q;
  end if;
  if coalesce((s ->> 'calendario')::boolean, false) then
    select coalesce(jsonb_agg(x order by x ->> 'partida'), '[]') into v_cal from (
      select jsonb_build_object('partida', v.partida, 'fecho_carga', v.fecho_carga, 'origem', v.porto_origem, 'destino', v.porto_destino,
             'navio', v.navio, 'prestador', e.nome, 'estado', v.estado) x
        from viagens_maritimas v join empresas_disponiveis e on e.id = v.empresa_id
       where v.publicada and v.partida >= current_date and v.partida < current_date + 180
         and coalesce(v.estado, 'planeada') not in ('cancelada', 'partiu', 'chegou') and not (coalesce(s -> 'ocultas', '[]') ? v.id::text)
       order by v.partida limit 80) q;
  end if;
  if coalesce((p ->> 'mostrar')::boolean, true) then
    select coalesce(jsonb_agg(x order by o, r, m desc nulls last, n), '[]') into v_prest from (
      select jsonb_build_object('id', e.id, 'nome', e.nome, 'cidade', e.cidade, 'pais', e.pais,
             'saidas', (select count(*) from viagens_maritimas v where v.empresa_id = e.id and v.publicada and v.partida >= current_date),
             'texto', (select d.texto from site_publicacoes d where d.tipo = 'destaque' and d.empresa_id = e.id and d.ativo order by d.updated_at desc limit 1),
             'nivel', c.nivel, 'logo', c.logo, 'media', a.media, 'avaliacoes', coalesce(a.total, 0)) x,
             coalesce(array_position(array(select jsonb_array_elements_text(coalesce(p -> 'escolhidos', '[]'))), e.id::text), 999) o,
             coalesce(array_position(array['recomendado', 'ouro', 'prata', 'bronze'], c.nivel), 9) r, a.media m, e.nome n
        from empresas_disponiveis e
        left join prestador_classificacao c on c.empresa_id = e.id
        left join lateral (select round(avg(r.nota)::numeric, 1) media, count(*) total from avaliacoes_prestador r where r.empresa_id = e.id and r.estado = 'publicada') a on true
       where not (coalesce(p -> 'ocultos', '[]') ? e.id::text)
         and (coalesce((p ->> 'auto')::boolean, true) or coalesce(p -> 'escolhidos', '[]') ? e.id::text)
       order by o, r, m desc nulls last, n limit least(greatest(coalesce((p ->> 'max')::int, 8), 1), 48)) q;
  end if;
  if coalesce((f ->> 'mostrar')::boolean, true) then
    select coalesce(jsonb_agg(x order by x ->> 'data' desc), '[]') into v_feed from (
      select * from (
        select jsonb_build_object('tipo', 'novidade', 'cor', d.cor, 'fundo', d.fundo, 'cor_titulo', d.cor_titulo, 'titulo', d.titulo, 'texto', d.texto, 'ligacao', d.ligacao,
               'prestador', (select nome from empresas_disponiveis where id = d.empresa_id), 'data', coalesce(d.inicio::timestamptz, d.created_at)) x
          from site_publicacoes d
         where d.tipo = 'novidade' and d.ativo and d.publico in ('site', 'ambos') and (d.inicio is null or d.inicio <= current_date) and (d.fim is null or d.fim >= current_date)
        union all
        select jsonb_build_object('tipo', 'prestador', 'titulo', e.nome || ' juntou-se à Elolog', 'texto', 'Novo prestador verificado' ||
               coalesce(' em ' || nullif(e.cidade, ''), '') || '. Já pode pedir-lhe preço no simulador.', 'prestador', e.nome, 'data', em.aprovada_em) x
          from empresas_disponiveis e join empresas em on em.id = e.id
         where coalesce((f ->> 'auto')::boolean, true) and em.aprovada_em >= now() - interval '90 days'
           and not (coalesce(p -> 'ocultos', '[]') ? e.id::text)
        union all
        select jsonb_build_object('tipo', 'saida', 'titulo', 'Nova saída: ' || coalesce(v.porto_origem, '—') || ' → ' || coalesce(v.porto_destino, '—'),
               'texto', coalesce(v.navio || ' · ', '') || 'parte a ' || to_char(v.partida, 'DD/MM/YYYY') ||
               coalesce(', fecho de carga a ' || to_char(v.fecho_carga, 'DD/MM'), '') || '.', 'prestador', e.nome, 'data', v.created_at) x
          from viagens_maritimas v join empresas_disponiveis e on e.id = v.empresa_id
         where coalesce((f ->> 'auto')::boolean, true) and v.publicada and v.partida >= current_date and v.created_at >= now() - interval '30 days'
           and coalesce(v.estado, 'planeada') not in ('cancelada', 'partiu', 'chegou') and not (coalesce(s -> 'ocultas', '[]') ? v.id::text)
      ) t order by x ->> 'data' desc limit least(greatest(coalesce((f ->> 'max')::int, 6), 1), 24)) q;
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('titulo', d.titulo, 'texto', d.texto, 'ligacao', d.ligacao, 'cor', coalesce(d.cor, 'amarelo'), 'fundo', d.fundo, 'cor_titulo', d.cor_titulo) order by (d.cor = 'vermelho') desc nulls last, d.created_at desc), '[]') into v_avisos
    from site_publicacoes d where d.tipo = 'aviso' and d.ativo and d.publico in ('site', 'ambos') and (d.inicio is null or d.inicio <= current_date) and (d.fim is null or d.fim >= current_date);
  return jsonb_build_object('faixa', coalesce((f ->> 'faixa')::boolean, true), 'calendario', v_cal, 'calendario_ativo', coalesce((s ->> 'calendario')::boolean, false), 'saidas', v_saidas, 'prestadores', v_prest, 'feed', v_feed, 'avisos', v_avisos, 'gerado', now());
end $$;


ALTER FUNCTION "public"."site_conteudo"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."sou_admin_plataforma"() RETURNS TABLE("ok" boolean, "nome" "text")
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select true, a.nome from administradores_plataforma a where a.user_id = auth.uid() and private.mfa_ok()
$$;


ALTER FUNCTION "public"."sou_admin_plataforma"() OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tarifa_suplementos" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "empresa_id" "uuid",
    "nome" "text" NOT NULL,
    "chave" "text" DEFAULT 'outro'::"text" NOT NULL,
    "tipo" "text" NOT NULL,
    "valor" numeric NOT NULL,
    "servico" "text",
    "tipo_carga" "text",
    "automatico" boolean DEFAULT true NOT NULL,
    "estado" "text" DEFAULT 'pendente'::"text" NOT NULL,
    "validade_inicio" "date",
    "validade_fim" "date",
    "motivo_decisao" "text",
    "motivo_alteracao" "text",
    "criado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "tarifa_suplementos_chave_check" CHECK (("chave" = ANY (ARRAY['recolha_km'::"text", 'combustivel'::"text", 'seguro'::"text", 'manuseamento'::"text", 'urgente'::"text", 'outro'::"text"]))),
    CONSTRAINT "tarifa_suplementos_estado_check" CHECK (("estado" = ANY (ARRAY['pendente'::"text", 'aprovado'::"text", 'rejeitado'::"text", 'suspenso'::"text", 'inativo'::"text"]))),
    CONSTRAINT "tarifa_suplementos_tipo_check" CHECK (("tipo" = ANY (ARRAY['fixo'::"text", 'percentual'::"text", 'por_km'::"text"]))),
    CONSTRAINT "tarifa_suplementos_valor_check" CHECK ((("valor" >= (0)::numeric) AND ("valor" <= (1000000)::numeric)))
);


ALTER TABLE "public"."tarifa_suplementos" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."suplemento_decidir"("p_suplemento" "uuid", "p_decisao" "text", "p_motivo" "text" DEFAULT NULL::"text") RETURNS "public"."tarifa_suplementos"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v tarifa_suplementos; v_para text := case p_decisao when 'aprovar' then 'aprovado' when 'rejeitar' then 'rejeitado' when 'suspender' then 'suspenso' when 'reativar' then 'aprovado' end;
begin
  if not private.e_admin_plataforma() then raise exception 'Só a administração Elolog decide sobre suplementos.' using errcode = '42501'; end if;
  if v_para is null then raise exception 'Decisão desconhecida.'; end if;
  if p_decisao in ('rejeitar', 'suspender') and coalesce(trim(p_motivo), '') = '' then raise exception 'Indique o motivo: o prestador vai lê-lo.'; end if;
  perform set_config('elolog.motivo', coalesce(nullif(trim(p_motivo), ''), initcap(p_decisao)), true);
  update tarifa_suplementos set estado = v_para, motivo_decisao = nullif(trim(p_motivo), '') where id = p_suplemento returning * into v;
  if not found then raise exception 'Suplemento inexistente.'; end if;
  if v.empresa_id is not null then
    insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (v.empresa_id, 'suplemento_decisao', 'Suplemento ' || v_para, '«' || v.nome || '»' || coalesce('. ' || nullif(trim(p_motivo), ''), '.'), 'tarifa_suplementos', v.id);
  end if;
  perform set_config('elolog.motivo', '', true);
  return v;
end $$;


ALTER FUNCTION "public"."suplemento_decidir"("p_suplemento" "uuid", "p_decisao" "text", "p_motivo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tarifa_decidir"("p_tarifa" "uuid", "p_decisao" "text", "p_motivo" "text" DEFAULT NULL::"text") RETURNS "public"."tarifas"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v tarifas; v_para text; v_tit text;
begin
  if not private.e_admin_plataforma() then raise exception 'Só a administração Elolog decide sobre tarifas.' using errcode = '42501'; end if;
  select * into v from tarifas where id = p_tarifa for update;
  if not found then raise exception 'Tarifa inexistente.'; end if;
  v_para := case p_decisao when 'aprovar' then 'aprovada' when 'rejeitar' then 'rejeitada' when 'pedir_alteracoes' then 'alteracoes_pedidas'
                           when 'suspender' then 'suspensa' when 'reativar' then 'aprovada' end;
  if v_para is null then raise exception 'Decisão desconhecida.'; end if;
  if p_decisao in ('aprovar', 'rejeitar', 'pedir_alteracoes') and v.estado <> 'pendente' then raise exception 'Só uma tarifa submetida pode ser %.', replace(p_decisao, '_', ' '); end if;
  if p_decisao = 'suspender' and v.estado <> 'aprovada' then raise exception 'Só uma tarifa aprovada pode ser suspensa.'; end if;
  if p_decisao = 'reativar' and v.estado <> 'suspensa' then raise exception 'Só uma tarifa suspensa pode ser reativada.'; end if;
  if p_decisao <> 'aprovar' and p_decisao <> 'reativar' and coalesce(trim(p_motivo), '') = '' then raise exception 'Indique o motivo: o prestador vai lê-lo.'; end if;
  if v_para = 'aprovada' and v.validade_fim is not null and v.validade_fim < current_date then raise exception 'Esta tarifa já expirou a %.', to_char(v.validade_fim, 'DD/MM/YYYY'); end if;
  perform set_config('elolog.motivo', coalesce(nullif(trim(p_motivo), ''), initcap(replace(p_decisao, '_', ' '))), true);
  update tarifas set estado = v_para, decidida_em = now(), decidida_por = auth.uid(), motivo_decisao = nullif(trim(p_motivo), '') where id = v.id returning * into v;
  if p_decisao = 'aprovar' and v.tarifa_pai_id is not null then
    perform set_config('elolog.motivo', 'Substituída pela versão ' || v.versao, true);
    update tarifas set estado = 'substituida' where id = v.tarifa_pai_id and estado in ('aprovada', 'suspensa', 'inativa', 'pendente', 'alteracoes_pedidas', 'rejeitada');
  end if;
  v_tit := case p_decisao when 'aprovar' then 'Tarifa aprovada: já entra nas simulações' when 'rejeitar' then 'Tarifa rejeitada'
           when 'pedir_alteracoes' then 'A Elolog pediu alterações a uma tarifa' when 'suspender' then 'Tarifa suspensa' else 'Tarifa reativada' end;
  insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
  values (v.empresa_id, 'tarifa_decisao', v_tit, '«' || v.nome || '» (versão ' || v.versao || ')' || coalesce('. ' || nullif(trim(p_motivo), ''), '.'), 'tarifas', v.id);
  insert into auditoria (empresa_id, user_id, papel, acao, entidade, entidade_id, depois, motivo)
  values (v.empresa_id, auth.uid(), 'admin_plataforma', 'tarifa_' || p_decisao, 'tarifas', v.id::text, jsonb_build_object('estado', v.estado, 'versao', v.versao), nullif(trim(p_motivo), ''));
  perform set_config('elolog.motivo', '', true);
  return v;
end $$;


ALTER FUNCTION "public"."tarifa_decidir"("p_tarifa" "uuid", "p_decisao" "text", "p_motivo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tarifa_guardar"("p_dados" "jsonb", "p_base" "uuid" DEFAULT NULL::"uuid", "p_submeter" boolean DEFAULT true, "p_motivo" "text" DEFAULT NULL::"text") RETURNS "public"."tarifas"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_emp uuid := private.minha_empresa(); v_base tarifas; v_nova tarifas; v_valor numeric := (p_dados ->> 'valor')::numeric;
        v_min numeric := nullif(p_dados ->> 'limite_min', '')::numeric; v_max numeric := nullif(p_dados ->> 'limite_max', '')::numeric;
begin
  if v_emp is null or not private.papel_em(array['admin_empresa', 'financeiro']) then raise exception 'Só o administrador ou o financeiro da empresa podem gravar tarifas.' using errcode = '42501'; end if;
  if coalesce(trim(p_dados ->> 'nome'), '') = '' or length(p_dados ->> 'nome') > 120 then raise exception 'Indique o nome da tarifa (até 120 caracteres).'; end if;
  if v_valor is null or v_valor < 0 or v_valor > 10000000 then raise exception 'Indique um valor entre 0 e 10 000 000.'; end if;
  if v_min is not null and v_max is not null and v_max < v_min then raise exception 'O limite máximo é menor do que o mínimo.'; end if;
  if nullif(p_dados ->> 'validade_fim', '')::date < current_date then raise exception 'A data de fim já passou: esta tarifa nasceria expirada.'; end if;
  if p_base is not null then
    select * into v_base from tarifas where id = p_base and empresa_id = v_emp;
    if not found then raise exception 'Tarifa de origem inexistente.'; end if;
    if v_base.estado = 'substituida' then raise exception 'Esta versão já foi substituída; parta da versão em vigor.'; end if;
    if v_base.estado = 'suspensa' then raise exception 'Esta tarifa foi suspensa pela Elolog: fale com a Elolog antes de a alterar.'; end if;
  end if;
  perform set_config('elolog.motivo', coalesce(nullif(trim(p_motivo), ''), case when p_base is null then 'Nova tarifa' else 'Nova versão' end), true);
  insert into tarifas (empresa_id, tarifa_pai_id, versao, nome, aplicacao, tipo_carga, metodo, valor, moeda, quantidade_minima, preco_minimo, preco_maximo,
                       limite_min, limite_max, transporte, origem, destino, validade_inicio, validade_fim, regras, notas, estado, criado_por)
  values (v_emp, p_base, coalesce(v_base.versao, 0) + 1, trim(p_dados ->> 'nome'), coalesce(nullif(p_dados ->> 'aplicacao', ''), 'carga')::aplicacao_tarifa,
          nullif(trim(p_dados ->> 'tipo_carga'), ''), (p_dados ->> 'metodo')::metodo_cobranca, round(v_valor, 4), coalesce(nullif(p_dados ->> 'moeda', ''), 'EUR'),
          coalesce(nullif(p_dados ->> 'quantidade_minima', '')::numeric, 0), coalesce(nullif(p_dados ->> 'preco_minimo', '')::numeric, 0), nullif(p_dados ->> 'preco_maximo', '')::numeric,
          v_min, v_max, nullif(trim(p_dados ->> 'transporte'), ''), nullif(trim(p_dados ->> 'origem'), ''), nullif(trim(p_dados ->> 'destino'), ''),
          nullif(p_dados ->> 'validade_inicio', '')::date, nullif(p_dados ->> 'validade_fim', '')::date, coalesce(p_dados -> 'regras', '{}'), nullif(trim(p_dados ->> 'notas'), ''),
          case when p_submeter then 'aprovada' else 'rascunho' end, auth.uid())
  returning * into v_nova;
  if p_submeter and p_base is not null and v_base.estado in ('aprovada', 'inativa', 'rascunho', 'pendente', 'alteracoes_pedidas', 'rejeitada') then
    update tarifas set estado = 'substituida' where id = p_base;
  end if;
  perform set_config('elolog.motivo', '', true);
  return v_nova;
end $$;


ALTER FUNCTION "public"."tarifa_guardar"("p_dados" "jsonb", "p_base" "uuid", "p_submeter" boolean, "p_motivo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."terminar_percurso"("p_trabalho" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin perform private.trabalho_meu(p_trabalho); update trabalhos_seguimento set terminado_em = coalesce(terminado_em, now()) where trabalho_id = p_trabalho; end $$;


ALTER FUNCTION "public"."terminar_percurso"("p_trabalho" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."terminar_sessao_empresa"() RETURNS "void"
    LANGUAGE "sql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  delete from sessoes_empresa where user_id = auth.uid() $$;


ALTER FUNCTION "public"."terminar_sessao_empresa"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."testar_preco"("p_empresa" "uuid", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text" DEFAULT NULL::"text", "p_quantidade" integer DEFAULT 0, "p_peso_kg" numeric DEFAULT 0, "p_volume_m3" numeric DEFAULT 0, "p_recolha_km" numeric DEFAULT 0, "p_servico" "text" DEFAULT NULL::"text") RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if not private.e_admin_plataforma() then raise exception 'Só a administração Elolog pode testar o motor de preços.' using errcode = '42501'; end if;
  return private.motor_preco(p_empresa, p_servico, p_origem, p_destino, p_tipo_carga, p_quantidade, p_peso_kg, p_volume_m3, p_recolha_km);
end $$;


ALTER FUNCTION "public"."testar_preco"("p_empresa" "uuid", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "p_quantidade" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_recolha_km" numeric, "p_servico" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."testar_webhook"() RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if not private.papel_em(array['admin_empresa']) then raise exception 'Só o administrador da empresa testa a integração.' using errcode = '42501'; end if;
  perform private.emitir_evento(private.minha_empresa(), 'teste', null, jsonb_build_object('mensagem', 'Evento de teste da Elolog'));
end $$;


ALTER FUNCTION "public"."testar_webhook"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tipo_conta"() RETURNS "text"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select case when exists (select 1 from administradores_plataforma where user_id = auth.uid()) then 'equipa'
              when exists (select 1 from funcionarios where id = auth.uid()) then 'funcionario'
              when exists (select 1 from clientes where id = auth.uid()) then 'cliente' end
$$;


ALTER FUNCTION "public"."tipo_conta"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."transitar_encomenda"("p_encomenda" "uuid", "p_para" "public"."estado_encomenda", "p_nota" "text" DEFAULT NULL::"text") RETURNS "public"."encomendas"
    LANGUAGE "sql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$ select public.avancar_encomenda(p_encomenda, p_para, p_nota, null, null) $$;


ALTER FUNCTION "public"."transitar_encomenda"("p_encomenda" "uuid", "p_para" "public"."estado_encomenda", "p_nota" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."usar_codigo_reserva"("p_codigo" "text") RETURNS boolean
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v_c text := upper(regexp_replace(coalesce(p_codigo, ''), '[^A-Za-z0-9]', '', 'g')); v_h text; v_sess uuid;
begin
  if auth.uid() is null then return false; end if;
  begin v_sess := (auth.jwt() ->> 'session_id')::uuid; exception when others then v_sess := null; end;
  if v_sess is null then return false; end if;
  if not public.servico_limite('reserva:' || auth.uid(), 5, 15) then
    insert into auditoria (user_id, acao, entidade, entidade_id, depois)
      values (auth.uid(), 'bloqueio_seguranca', 'codigos_reserva', auth.uid()::text, jsonb_build_object('motivo', 'demasiadas tentativas do código de reserva'));
    return false;
  end if;
  select hash into v_h from codigos_reserva where user_id = auth.uid();
  if v_h is null or length(v_c) <> 16
     or extensions.crypt(substr(v_c,1,4)||'-'||substr(v_c,5,4)||'-'||substr(v_c,9,4)||'-'||substr(v_c,13,4), v_h) <> v_h then
    insert into auditoria (user_id, acao, entidade, entidade_id) values (auth.uid(), 'codigo_reserva_errado', 'codigos_reserva', auth.uid()::text);
    return false;
  end if;
  insert into sessoes_reserva (session_id, user_id, valida_ate) values (v_sess, auth.uid(), now() + interval '12 hours')
  on conflict (session_id) do update set valida_ate = excluded.valida_ate where sessoes_reserva.user_id = auth.uid();
  update codigos_reserva set usado_em = now(), usos = usos + 1 where user_id = auth.uid();
  insert into auditoria (user_id, acao, entidade, entidade_id) values (auth.uid(), 'codigo_reserva_usado', 'codigos_reserva', auth.uid()::text);
  insert into notificacoes (user_id, tipo, titulo, corpo)
    values (auth.uid(), 'alerta_seguranca', 'Entrada com o código de reserva',
            'Alguém entrou na sua conta com o código de reserva. Se não foi você, mude já a palavra-passe e gere um novo código.');
  return true;
end $$;


ALTER FUNCTION "public"."usar_codigo_reserva"("p_codigo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."validar_empresa"("p_nome" "text", "p_nif" "text", "p_senha" "text") RETURNS TABLE("ok" boolean, "empresa_id" "uuid", "empresa_nome" "text", "mensagem" "text")
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$ declare r record; begin
  select * into r from private.verificar_empresa(p_nome, p_nif, p_senha); if r.p_empresa is null then
    return query select false, null::uuid, null::text, r.p_mensagem; else
    return query select true, e.id, e.nome, null::text from empresas e where e.id = r.p_empresa; end if;
end $$;


ALTER FUNCTION "public"."validar_empresa"("p_nome" "text", "p_nif" "text", "p_senha" "text") OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tarifas_veiculos" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "empresa_id" "uuid",
    "nome" "text" NOT NULL,
    "veiculo" "text" DEFAULT 'carrinha'::"text" NOT NULL,
    "capacidade_kg" numeric,
    "capacidade_m3" numeric,
    "preco_saida" numeric DEFAULT 0 NOT NULL,
    "preco_km" numeric DEFAULT 0 NOT NULL,
    "preco_minimo" numeric DEFAULT 0 NOT NULL,
    "moeda" "text" DEFAULT 'EUR'::"text" NOT NULL,
    "servico" "text",
    "versao" integer DEFAULT 1 NOT NULL,
    "estado" "text" DEFAULT 'pendente'::"text" NOT NULL,
    "validade_inicio" "date",
    "validade_fim" "date",
    "motivo_decisao" "text",
    "motivo_alteracao" "text",
    "criado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "tarifas_veiculos_capacidade_kg_check" CHECK ((("capacidade_kg" IS NULL) OR ("capacidade_kg" > (0)::numeric))),
    CONSTRAINT "tarifas_veiculos_capacidade_m3_check" CHECK ((("capacidade_m3" IS NULL) OR ("capacidade_m3" > (0)::numeric))),
    CONSTRAINT "tarifas_veiculos_estado_check" CHECK (("estado" = ANY (ARRAY['pendente'::"text", 'aprovado'::"text", 'rejeitado'::"text", 'suspenso'::"text", 'inativo'::"text"]))),
    CONSTRAINT "tarifas_veiculos_nome_check" CHECK ((("length"(TRIM(BOTH FROM "nome")) >= 1) AND ("length"(TRIM(BOTH FROM "nome")) <= 120))),
    CONSTRAINT "tarifas_veiculos_preco_km_check" CHECK ((("preco_km" >= (0)::numeric) AND ("preco_km" <= (100000)::numeric))),
    CONSTRAINT "tarifas_veiculos_preco_minimo_check" CHECK ((("preco_minimo" >= (0)::numeric) AND ("preco_minimo" <= (1000000)::numeric))),
    CONSTRAINT "tarifas_veiculos_preco_saida_check" CHECK ((("preco_saida" >= (0)::numeric) AND ("preco_saida" <= (1000000)::numeric))),
    CONSTRAINT "tarifas_veiculos_validade" CHECK ((("validade_fim" IS NULL) OR ("validade_inicio" IS NULL) OR ("validade_fim" >= "validade_inicio"))),
    CONSTRAINT "tarifas_veiculos_veiculo_check" CHECK (("veiculo" = ANY (ARRAY['mota'::"text", 'ligeiro'::"text", 'carrinha'::"text", 'camiao_pequeno'::"text", 'camiao'::"text", 'pesado'::"text", 'outro'::"text"])))
);


ALTER TABLE "public"."tarifas_veiculos" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."veiculo_decidir"("p_veiculo" "uuid", "p_decisao" "text", "p_motivo" "text" DEFAULT NULL::"text") RETURNS "public"."tarifas_veiculos"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare v tarifas_veiculos; v_para text := case p_decisao when 'aprovar' then 'aprovado' when 'rejeitar' then 'rejeitado' when 'suspender' then 'suspenso' when 'reativar' then 'aprovado' end;
begin
  if not private.e_admin_plataforma() then raise exception 'Só a administração Elolog decide sobre tarifas de veículos.' using errcode = '42501'; end if;
  if v_para is null then raise exception 'Decisão desconhecida.'; end if;
  if p_decisao in ('rejeitar', 'suspender') and coalesce(trim(p_motivo), '') = '' then raise exception 'Indique o motivo: o prestador vai lê-lo.'; end if;
  perform set_config('elolog.motivo', coalesce(nullif(trim(p_motivo), ''), initcap(p_decisao)), true);
  update tarifas_veiculos set estado = v_para, motivo_decisao = nullif(trim(p_motivo), '') where id = p_veiculo returning * into v;
  if not found then raise exception 'Tarifa de veículo inexistente.'; end if;
  if v.empresa_id is not null then
    insert into notificacoes (empresa_id, tipo, titulo, corpo, referencia_tabela, referencia_id)
    values (v.empresa_id, 'veiculo_decisao', 'Tarifa de veículo ' || v_para, '«' || v.nome || '»' || coalesce('. ' || nullif(trim(p_motivo), ''), '.'), 'tarifas_veiculos', v.id);
  end if;
  perform set_config('elolog.motivo', '', true);
  return v;
end $$;


ALTER FUNCTION "public"."veiculo_decidir"("p_veiculo" "uuid", "p_decisao" "text", "p_motivo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."ver_config_pagamentos"() RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare c empresa_pagamentos_config; mascara text := '••••';
begin
  if not private.papel_em(array['admin_empresa','financeiro']) then raise exception 'Sem permissão.'; end if;
  select * into c from empresa_pagamentos_config where empresa_id = private.minha_empresa();
  return jsonb_build_object('multibanco', case when c.mb_key is null then null else mascara || right(c.mb_key, 3) end,
    'mbway', case when c.mbway_key is null then null else mascara || right(c.mbway_key, 3) end,
    'antiphishing', c.chave_antiphishing is not null, 'ativo', coalesce(c.ativo, false), 'sandbox', coalesce(c.sandbox, true));
end $$;


ALTER FUNCTION "public"."ver_config_pagamentos"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."ver_webhook"() RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select coalesce((select jsonb_build_object('url', w.url, 'eventos', w.eventos, 'ativo', w.ativo, 'tem_segredo', w.segredo_gerado_em is not null, 'segredo_gerado_em', w.segredo_gerado_em,
           'ultimo_estado', w.ultimo_estado, 'ultimo_em', w.ultimo_em, 'pendentes', (select count(*) from eventos_saida e where e.empresa_id = w.empresa_id and e.estado = 'pendente'))
    from integracoes_webhook w where w.empresa_id = private.minha_empresa() and private.papel_em(array['admin_empresa'])), '{}'::jsonb) $$;


ALTER FUNCTION "public"."ver_webhook"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."viatura_nova_versao"("p_base" "uuid", "p_dados" "jsonb", "p_motivo" "text") RETURNS "public"."tarifas_viaturas"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare a tarifas_viaturas; n tarifas_viaturas;
begin
  select * into a from tarifas_viaturas where id = p_base for update;
  if not found then raise exception 'Tarifa inexistente.'; end if;
  if not (auth.uid() is null or private.e_admin_plataforma() or (a.empresa_id = private.minha_empresa() and private.papel_em(array['admin_empresa','financeiro']))) then
    raise exception 'Sem permissão para alterar esta tarifa.' using errcode = '42501'; end if;
  if a.estado = 'suspensa' and not private.e_admin_plataforma() then raise exception 'Esta tarifa foi suspensa pela Elolog.' using errcode = '42501'; end if;
  if coalesce(trim(p_motivo), '') = '' then raise exception 'Indique o motivo da alteração: fica no histórico.'; end if;
  n := jsonb_populate_record(a, (to_jsonb(a) || coalesce(p_dados, '{}') ||
       jsonb_build_object('id', gen_random_uuid(), 'tarifa_pai_id', coalesce(a.tarifa_pai_id, a.id), 'versao', a.versao + 1, 'estado', 'aprovada',
                          'motivo_alteracao', trim(p_motivo), 'criado_por', auth.uid(), 'created_at', now(), 'empresa_id', a.empresa_id)));
  update tarifas_viaturas set estado = 'substituida', motivo_alteracao = trim(p_motivo) where id = a.id;
  insert into tarifas_viaturas select n.* returning * into n;
  return n;
end $$;


ALTER FUNCTION "public"."viatura_nova_versao"("p_base" "uuid", "p_dados" "jsonb", "p_motivo" "text") OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "private"."plataforma_config" (
    "chave" "text" NOT NULL,
    "valor" "text" NOT NULL
);


ALTER TABLE "private"."plataforma_config" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "private"."politicas_copia_v136" (
    "tabela" "text" NOT NULL,
    "politica" "text" NOT NULL,
    "original" "text",
    "guardado_em" timestamp with time zone DEFAULT "now"()
);


ALTER TABLE "private"."politicas_copia_v136" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."acessos_temporarios" (
    "user_id" "uuid" NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "expira_em" timestamp with time zone NOT NULL,
    "criado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."acessos_temporarios" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."armazens" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "nome" "text" NOT NULL,
    "morada" "text",
    "latitude" numeric(9,6),
    "longitude" numeric(9,6),
    "ativo" boolean DEFAULT true NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."armazens" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."auditoria" (
    "id" bigint NOT NULL,
    "empresa_id" "uuid",
    "user_id" "uuid",
    "papel" "text",
    "acao" "text" NOT NULL,
    "entidade" "text" NOT NULL,
    "entidade_id" "text",
    "antes" "jsonb",
    "depois" "jsonb",
    "motivo" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."auditoria" OWNER TO "postgres";


ALTER TABLE "public"."auditoria" ALTER COLUMN "id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."auditoria_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."avaliacoes_prestador" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "encomenda_id" "uuid" NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "cliente_id" "uuid" DEFAULT "auth"."uid"() NOT NULL,
    "nota" smallint NOT NULL,
    "pontualidade" smallint,
    "comunicacao" smallint,
    "cuidado" smallint,
    "comentario" "text",
    "estado" "text" DEFAULT 'publicada'::"text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "avaliacoes_prestador_comentario_check" CHECK ((("comentario" IS NULL) OR ("length"("comentario") <= 500))),
    CONSTRAINT "avaliacoes_prestador_comunicacao_check" CHECK ((("comunicacao" >= 1) AND ("comunicacao" <= 5))),
    CONSTRAINT "avaliacoes_prestador_cuidado_check" CHECK ((("cuidado" >= 1) AND ("cuidado" <= 5))),
    CONSTRAINT "avaliacoes_prestador_estado_check" CHECK (("estado" = ANY (ARRAY['publicada'::"text", 'oculta'::"text"]))),
    CONSTRAINT "avaliacoes_prestador_nota_check" CHECK ((("nota" >= 1) AND ("nota" <= 5))),
    CONSTRAINT "avaliacoes_prestador_pontualidade_check" CHECK ((("pontualidade" >= 1) AND ("pontualidade" <= 5)))
);


ALTER TABLE "public"."avaliacoes_prestador" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."caixas_email" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "empresa_id" "uuid",
    "email" "text" NOT NULL,
    "nome" "text" DEFAULT ''::"text" NOT NULL,
    "imap_host" "text" NOT NULL,
    "imap_porta" integer DEFAULT 993 NOT NULL,
    "smtp_host" "text" NOT NULL,
    "smtp_porta" integer DEFAULT 465 NOT NULL,
    "utilizador" "text" NOT NULL,
    "segredo_id" "uuid",
    "criado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "caixas_email_email_check" CHECK ((("length"("email") <= 254) AND ("email" ~ '^[^\s@]+@[^\s@]+\.[^\s@]+$'::"text"))),
    CONSTRAINT "caixas_email_imap_host_check" CHECK (("imap_host" ~ '^[a-z0-9.-]+\.[a-z]{2,}$'::"text")),
    CONSTRAINT "caixas_email_imap_porta_check" CHECK (("imap_porta" = 993)),
    CONSTRAINT "caixas_email_smtp_host_check" CHECK (("smtp_host" ~ '^[a-z0-9.-]+\.[a-z]{2,}$'::"text")),
    CONSTRAINT "caixas_email_smtp_porta_check" CHECK (("smtp_porta" = 465)),
    CONSTRAINT "caixas_email_utilizador_check" CHECK ((("length"("utilizador") >= 1) AND ("length"("utilizador") <= 254)))
);


ALTER TABLE "public"."caixas_email" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."caixas_email_acesso" (
    "caixa_id" "uuid" NOT NULL,
    "user_id" "uuid" NOT NULL,
    "concedido_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."caixas_email_acesso" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."chat_grupo_membros" (
    "grupo_id" "uuid" NOT NULL,
    "user_id" "uuid" NOT NULL,
    "lido_ate" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."chat_grupo_membros" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."chat_grupos" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "org" "text" NOT NULL,
    "nome" "text" NOT NULL,
    "criado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "chat_grupos_nome_check" CHECK ((("length"("nome") >= 1) AND ("length"("nome") <= 80)))
);


ALTER TABLE "public"."chat_grupos" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."cliente_notas" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "cliente_id" "uuid" NOT NULL,
    "nota" "text" NOT NULL,
    "autor_id" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."cliente_notas" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."clientes" (
    "id" "uuid" NOT NULL,
    "nome" "text" NOT NULL,
    "nif" "text",
    "telefone" "text",
    "email" "text" NOT NULL,
    "morada" "text",
    "estado" "text" DEFAULT 'ativo'::"text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "clientes_estado_check" CHECK (("estado" = ANY (ARRAY['ativo'::"text", 'bloqueado'::"text", 'eliminado'::"text"])))
);


ALTER TABLE "public"."clientes" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."codigos_email" (
    "user_id" "uuid" NOT NULL,
    "session_id" "uuid" NOT NULL,
    "hash" "text" NOT NULL,
    "expira_em" timestamp with time zone NOT NULL,
    "tentativas" integer DEFAULT 0 NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."codigos_email" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."codigos_reserva" (
    "user_id" "uuid" NOT NULL,
    "hash" "text" NOT NULL,
    "criado_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    "usado_em" timestamp with time zone,
    "usos" integer DEFAULT 0 NOT NULL
);


ALTER TABLE "public"."codigos_reserva" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."comprovativos_terreno_fotos" (
    "id" bigint NOT NULL,
    "comprovativo_id" "uuid" NOT NULL,
    "n" integer NOT NULL,
    "imagem" "text" NOT NULL,
    CONSTRAINT "comprovativos_terreno_fotos_imagem_check" CHECK ((("imagem" ~ '^data:image/(jpeg|webp|png);base64,[A-Za-z0-9+/=]+$'::"text") AND ("length"("imagem") <= 700000)))
);


ALTER TABLE "public"."comprovativos_terreno_fotos" OWNER TO "postgres";


ALTER TABLE "public"."comprovativos_terreno_fotos" ALTER COLUMN "id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."comprovativos_terreno_fotos_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."contadores" (
    "prefixo" "text" NOT NULL,
    "ano" integer NOT NULL,
    "valor" integer DEFAULT 0 NOT NULL
);


ALTER TABLE "public"."contadores" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."declaracoes_carga" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "encomenda_id" "uuid" NOT NULL,
    "versao" integer DEFAULT 1 NOT NULL,
    "estado" "text" DEFAULT 'rascunho'::"text" NOT NULL,
    "itens" "jsonb" DEFAULT '[]'::"jsonb" NOT NULL,
    "assinatura_declarante_documento_id" "uuid",
    "criado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "declaracoes_carga_estado_check" CHECK (("estado" = ANY (ARRAY['rascunho'::"text", 'confirmada'::"text", 'assinada'::"text", 'enviada'::"text", 'arquivada'::"text"]))),
    CONSTRAINT "declaracoes_carga_itens_check" CHECK (("jsonb_typeof"("itens") = 'array'::"text"))
);


ALTER TABLE "public"."declaracoes_carga" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."dispositivos_confiaveis" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid" NOT NULL,
    "resumo" "text" NOT NULL,
    "nome" "text",
    "criado_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    "usado_em" timestamp with time zone,
    "valida_ate" timestamp with time zone DEFAULT ("now"() + '30 days'::interval) NOT NULL
);


ALTER TABLE "public"."dispositivos_confiaveis" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."documentos" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "empresa_id" "uuid",
    "encomenda_id" "uuid",
    "cliente_id" "uuid",
    "categoria" "text" NOT NULL,
    "nome" "text" NOT NULL,
    "visibilidade" "text" DEFAULT 'interna'::"text" NOT NULL,
    "storage_path" "text" NOT NULL,
    "mime" "text",
    "tamanho_bytes" bigint,
    "sha256" "text",
    "versao" integer DEFAULT 1 NOT NULL,
    "substitui_id" "uuid",
    "valido_ate" "date",
    "enviado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "verificado" boolean DEFAULT false NOT NULL,
    "verificado_em" timestamp with time zone,
    "verificacao_motivo" "text",
    CONSTRAINT "documentos_check" CHECK ((("empresa_id" IS NOT NULL) OR ("cliente_id" IS NOT NULL))),
    CONSTRAINT "documentos_visibilidade_check" CHECK (("visibilidade" = ANY (ARRAY['interna'::"text", 'cliente'::"text"])))
);


ALTER TABLE "public"."documentos" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."documentos_eventos" (
    "id" bigint NOT NULL,
    "documento_id" "uuid" NOT NULL,
    "acao" "text" NOT NULL,
    "user_id" "uuid",
    "detalhe" "text",
    "em" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "documentos_eventos_acao_check" CHECK (("acao" = ANY (ARRAY['emitido'::"text", 'reemitido'::"text", 'consultado'::"text", 'impresso'::"text", 'descarregado'::"text", 'validado'::"text"])))
);


ALTER TABLE "public"."documentos_eventos" OWNER TO "postgres";


ALTER TABLE "public"."documentos_eventos" ALTER COLUMN "id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."documentos_eventos_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."documentos_numeracao" (
    "empresa_id" "uuid" NOT NULL,
    "tipo" "text" NOT NULL,
    "ano" integer NOT NULL,
    "ultimo" integer DEFAULT 0 NOT NULL
);


ALTER TABLE "public"."documentos_numeracao" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."email_atribuicoes" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "caixa_id" "uuid" NOT NULL,
    "uid" bigint NOT NULL,
    "de" "text" DEFAULT ''::"text" NOT NULL,
    "assunto" "text" DEFAULT ''::"text" NOT NULL,
    "atribuido_a" "uuid" NOT NULL,
    "atribuido_por" "uuid",
    "nota" "text",
    "estado" "text" DEFAULT 'aberto'::"text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "email_atribuicoes_estado_check" CHECK (("estado" = ANY (ARRAY['aberto'::"text", 'respondido'::"text"]))),
    CONSTRAINT "email_atribuicoes_nota_check" CHECK (("length"("nota") <= 500)),
    CONSTRAINT "email_atribuicoes_uid_check" CHECK (("uid" > 0))
);


ALTER TABLE "public"."email_atribuicoes" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."empresa_pagamentos_config" (
    "empresa_id" "uuid" NOT NULL,
    "mb_key" "text",
    "mbway_key" "text",
    "chave_antiphishing" "text",
    "ativo" boolean DEFAULT false NOT NULL,
    "sandbox" boolean DEFAULT true NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."empresa_pagamentos_config" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."empresa_segredos" (
    "empresa_id" "uuid" NOT NULL,
    "segredo_hash" "text" NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."empresa_segredos" OWNER TO "postgres";


CREATE OR REPLACE VIEW "public"."empresas_disponiveis" WITH ("security_invoker"='true') AS
 SELECT "id",
    COALESCE("nome_comercial", "nome") AS "nome",
    "cidade",
    "pais"
   FROM "public"."empresas" "e"
  WHERE (("estado" = 'aprovada'::"public"."estado_empresa") AND (EXISTS ( SELECT 1
           FROM "public"."subscricoes" "s"
          WHERE (("s"."empresa_id" = "e"."id") AND ("s"."estado" = 'ativa'::"public"."estado_subscricao")))));


ALTER VIEW "public"."empresas_disponiveis" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."empresas_marca" (
    "empresa_id" "uuid" NOT NULL,
    "logotipo" "text" NOT NULL,
    "atualizado_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "empresas_marca_logotipo_check" CHECK ((("logotipo" ~ '^data:image/(png|jpeg|webp);base64,[A-Za-z0-9+/=]+$'::"text") AND ("length"("logotipo") <= 400000)))
);


ALTER TABLE "public"."empresas_marca" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."encomenda_declaracoes" (
    "encomenda_id" "uuid" NOT NULL,
    "dados" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "atualizado_por" "uuid",
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "encomenda_declaracoes_dados_check" CHECK ((("jsonb_typeof"("dados") = 'object'::"text") AND ("pg_column_size"("dados") < 200000)))
);


ALTER TABLE "public"."encomenda_declaracoes" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."encomenda_historico" (
    "id" bigint NOT NULL,
    "encomenda_id" "uuid" NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "de" "public"."estado_encomenda",
    "para" "public"."estado_encomenda" NOT NULL,
    "nota" "text",
    "user_id" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "codigo" "text",
    "responsavel" "text",
    "prestador" "text",
    "documentos" "uuid"[],
    "motivo_excecao" "text"
);


ALTER TABLE "public"."encomenda_historico" OWNER TO "postgres";


ALTER TABLE "public"."encomenda_historico" ALTER COLUMN "id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."encomenda_historico_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."encomenda_transicoes" (
    "de" "public"."estado_encomenda" NOT NULL,
    "para" "public"."estado_encomenda" NOT NULL,
    "papeis" "public"."papel_funcionario"[] NOT NULL
);


ALTER TABLE "public"."encomenda_transicoes" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."encomendas_diretas_anexos" (
    "id" bigint NOT NULL,
    "encomenda_id" "uuid" NOT NULL,
    "documento_id" "uuid" NOT NULL,
    "nota" "text",
    "enviado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "encomendas_diretas_anexos_nota_check" CHECK ((("nota" IS NULL) OR ("length"("nota") <= 300)))
);


ALTER TABLE "public"."encomendas_diretas_anexos" OWNER TO "postgres";


ALTER TABLE "public"."encomendas_diretas_anexos" ALTER COLUMN "id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."encomendas_diretas_anexos_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."encomendas_diretas_historico" (
    "id" bigint NOT NULL,
    "encomenda_id" "uuid" NOT NULL,
    "estado" "text" NOT NULL,
    "papel" "text" NOT NULL,
    "por" "uuid",
    "nota" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "encomendas_diretas_historico_papel_check" CHECK (("papel" = ANY (ARRAY['cliente'::"text", 'administracao'::"text", 'prestador'::"text"])))
);


ALTER TABLE "public"."encomendas_diretas_historico" OWNER TO "postgres";


ALTER TABLE "public"."encomendas_diretas_historico" ALTER COLUMN "id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."encomendas_diretas_historico_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."encomendas_origem_local" (
    "id_local" "text" NOT NULL,
    "encomenda_id" "uuid" NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "criado_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "encomendas_origem_local_id_local_check" CHECK ((("length"("id_local") >= 4) AND ("length"("id_local") <= 80)))
);


ALTER TABLE "public"."encomendas_origem_local" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."entregas" (
    "encomenda_id" "uuid" NOT NULL,
    "identificacao" "text",
    "assinatura_documento_id" "uuid",
    "pin_validado" boolean DEFAULT false NOT NULL,
    "entregue_por" "uuid",
    "entregue_em" timestamp with time zone,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."entregas" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."eventos_saida" (
    "id" bigint NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "tipo" "text" NOT NULL,
    "encomenda_codigo" "text",
    "dados" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "criado_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    "estado" "text" DEFAULT 'pendente'::"text" NOT NULL,
    "tentativas" integer DEFAULT 0 NOT NULL,
    "proxima_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    "ultimo_erro" "text",
    "enviado_em" timestamp with time zone,
    CONSTRAINT "eventos_saida_estado_check" CHECK (("estado" = ANY (ARRAY['pendente'::"text", 'enviado'::"text", 'falhou'::"text"])))
);


ALTER TABLE "public"."eventos_saida" OWNER TO "postgres";


ALTER TABLE "public"."eventos_saida" ALTER COLUMN "id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."eventos_saida_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."faturas_plataforma" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "tipo" "text" NOT NULL,
    "numero_fiscal" "text",
    "fatura_origem_id" "uuid",
    "valor" numeric(14,2) NOT NULL,
    "moeda" character(3) DEFAULT 'EUR'::"bpchar" NOT NULL,
    "estado" "text" DEFAULT 'emitida'::"text" NOT NULL,
    "documento_id" "uuid",
    "emitida_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    "criado_por" "uuid",
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "faturas_plataforma_estado_check" CHECK (("estado" = ANY (ARRAY['emitida'::"text", 'paga'::"text", 'anulada'::"text"]))),
    CONSTRAINT "faturas_plataforma_tipo_check" CHECK (("tipo" = ANY (ARRAY['fatura'::"text", 'recibo'::"text", 'nota_credito'::"text"])))
);


ALTER TABLE "public"."faturas_plataforma" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."here_uso" (
    "mes" "text" NOT NULL,
    "tipo" "text" NOT NULL,
    "total" integer DEFAULT 0 NOT NULL,
    "atualizado_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "here_uso_mes_check" CHECK (("mes" ~ '^\d{4}-\d{2}$'::"text")),
    CONSTRAINT "here_uso_tipo_check" CHECK (("tipo" = ANY (ARRAY['rota'::"text", 'morada'::"text"])))
);


ALTER TABLE "public"."here_uso" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."integracoes_webhook" (
    "empresa_id" "uuid" NOT NULL,
    "url" "text" NOT NULL,
    "eventos" "text"[] DEFAULT ARRAY['encomenda.criada'::"text", 'encomenda.estado'::"text", 'documento.emitido'::"text", 'percurso.iniciado'::"text", 'atraso.previsto'::"text", 'terreno.comprovativo'::"text"] NOT NULL,
    "ativo" boolean DEFAULT true NOT NULL,
    "segredo_gerado_em" timestamp with time zone,
    "ultimo_estado" "text",
    "ultimo_em" timestamp with time zone,
    "atualizado_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "integracoes_webhook_url_check" CHECK ((("url" ~ '^https://[a-z0-9.-]+(:443)?(/[^\s]*)?$'::"text") AND ("length"("url") <= 500)))
);


ALTER TABLE "public"."integracoes_webhook" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."manifesto_encomendas" (
    "manifesto_id" "uuid" NOT NULL,
    "encomenda_id" "uuid" NOT NULL
);


ALTER TABLE "public"."manifesto_encomendas" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."manifestos" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "numero" "text" NOT NULL,
    "versao" integer DEFAULT 1 NOT NULL,
    "estado" "public"."estado_manifesto" DEFAULT 'rascunho'::"public"."estado_manifesto" NOT NULL,
    "origem" "text",
    "destino" "text",
    "numero_viagem" "text",
    "partida" "date",
    "chegada" "date",
    "transportador" "text",
    "total_unidades" integer DEFAULT 0 NOT NULL,
    "total_peso_kg" numeric(12,3) DEFAULT 0 NOT NULL,
    "total_volume_m3" numeric(12,4) DEFAULT 0 NOT NULL,
    "criado_por" "uuid",
    "confirmado_por" "uuid",
    "confirmado_em" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "detalhes" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    CONSTRAINT "manifestos_detalhes_objeto" CHECK ((("jsonb_typeof"("detalhes") = 'object'::"text") AND ("pg_column_size"("detalhes") < 200000)))
);


ALTER TABLE "public"."manifestos" OWNER TO "postgres";


COMMENT ON COLUMN "public"."manifestos"."detalhes" IS 'Detalhes do manifesto (contentor, selo, viatura, notas, anexos, registo de alterações) — v146';



CREATE TABLE IF NOT EXISTS "public"."navios_posicoes" (
    "mmsi" "text" NOT NULL,
    "nome" "text",
    "imo" "text",
    "latitude" double precision,
    "longitude" double precision,
    "velocidade_nos" numeric,
    "rumo" numeric,
    "destino" "text",
    "eta" timestamp with time zone,
    "posicao_em" timestamp with time zone,
    "atualizado_em" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."navios_posicoes" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."navios_rota" (
    "mmsi" "text" NOT NULL,
    "nome" "text",
    "imo" "text",
    "tipo" integer,
    "destino" "text" NOT NULL,
    "eta" timestamp with time zone,
    "sentido" "text" NOT NULL,
    "latitude" double precision,
    "longitude" double precision,
    "visto_em" timestamp with time zone NOT NULL,
    "atualizado_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    "estado" "text",
    "fonte" "text" DEFAULT 'ais'::"text" NOT NULL,
    "evento_em" timestamp with time zone,
    "tipo_txt" "text",
    "bandeira" "text",
    "gt" integer,
    "local" "text",
    CONSTRAINT "navios_rota_estado_check" CHECK (("estado" = ANY (ARRAY['a_caminho'::"text", 'no_porto'::"text", 'partiu'::"text"]))),
    CONSTRAINT "navios_rota_mmsi_check" CHECK (("mmsi" ~ '^[0-9]{9}$'::"text")),
    CONSTRAINT "navios_rota_sentido_check" CHECK (("sentido" = ANY (ARRAY['PT-STP'::"text", 'STP-PT'::"text"])))
);


ALTER TABLE "public"."navios_rota" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."navios_seguidos" (
    "empresa_id" "uuid" NOT NULL,
    "mmsi" "text" NOT NULL,
    "nome" "text" NOT NULL,
    "viagem" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "navios_seguidos_mmsi_check" CHECK (("mmsi" ~ '^[0-9]{9}$'::"text")),
    CONSTRAINT "navios_seguidos_nome_check" CHECK ((("length"("nome") >= 2) AND ("length"("nome") <= 80)))
);


ALTER TABLE "public"."navios_seguidos" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."ocorrencia_registos" (
    "id" bigint NOT NULL,
    "ocorrencia_id" "uuid" NOT NULL,
    "user_id" "uuid",
    "acao" "text" NOT NULL,
    "nota" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."ocorrencia_registos" OWNER TO "postgres";


ALTER TABLE "public"."ocorrencia_registos" ALTER COLUMN "id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."ocorrencia_registos_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."pagamentos" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "codigo" "text" DEFAULT "private"."proximo_codigo"('PAY'::"text") NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "encomenda_id" "uuid" NOT NULL,
    "cliente_id" "uuid",
    "tipo" "public"."tipo_pagamento" DEFAULT 'total'::"public"."tipo_pagamento" NOT NULL,
    "valor" numeric(14,2) NOT NULL,
    "moeda" character(3) DEFAULT 'EUR'::"bpchar" NOT NULL,
    "estado" "public"."estado_pagamento" DEFAULT 'pendente'::"public"."estado_pagamento" NOT NULL,
    "metodo" "text",
    "referencia" "text",
    "numerario_terreno" boolean DEFAULT false NOT NULL,
    "registado_por" "uuid",
    "pago_em" timestamp with time zone,
    "reconciliado" boolean DEFAULT false NOT NULL,
    "reconciliado_por" "uuid",
    "reconciliado_em" timestamp with time zone,
    "motivo_anulacao" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "pagamento_anulacao_com_motivo" CHECK ((("estado" <> 'anulado'::"public"."estado_pagamento") OR (COALESCE("motivo_anulacao", ''::"text") <> ''::"text"))),
    CONSTRAINT "pagamentos_valor_check" CHECK (("valor" > (0)::numeric))
);


ALTER TABLE "public"."pagamentos" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."pedidos_cliente" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "cliente_id" "uuid" NOT NULL,
    "tipo" "text" NOT NULL,
    "estado" "text" DEFAULT 'pendente'::"text" NOT NULL,
    "dados" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "tratado_por" "uuid",
    "tratado_em" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "pedidos_cliente_estado_check" CHECK (("estado" = ANY (ARRAY['pendente'::"text", 'aprovado'::"text", 'recusado'::"text"]))),
    CONSTRAINT "pedidos_cliente_tipo_check" CHECK (("tipo" = ANY (ARRAY['alteracao_dados'::"text", 'eliminacao_conta'::"text"])))
);


ALTER TABLE "public"."pedidos_cliente" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."pedidos_pagamento" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "order_id" "text" NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "encomenda_id" "uuid" NOT NULL,
    "cliente_id" "uuid" NOT NULL,
    "metodo" "text" NOT NULL,
    "valor" numeric(12,2) NOT NULL,
    "estado" "text" DEFAULT 'pendente'::"text" NOT NULL,
    "request_id" "text",
    "entidade" "text",
    "referencia" "text",
    "telemovel" "text",
    "mensagem" "text",
    "expira_em" timestamp with time zone,
    "pago_em" timestamp with time zone,
    "pagamento_id" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "pedidos_pagamento_estado_check" CHECK (("estado" = ANY (ARRAY['pendente'::"text", 'pago'::"text", 'expirado'::"text", 'recusado'::"text", 'erro'::"text"]))),
    CONSTRAINT "pedidos_pagamento_metodo_check" CHECK (("metodo" = ANY (ARRAY['multibanco'::"text", 'mbway'::"text"]))),
    CONSTRAINT "pedidos_pagamento_order_id_check" CHECK (("length"("order_id") <= 15)),
    CONSTRAINT "pedidos_pagamento_valor_check" CHECK (("valor" > (0)::numeric))
);


ALTER TABLE "public"."pedidos_pagamento" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."planos" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "nome" "text" NOT NULL,
    "preco_mensal" numeric(12,2) DEFAULT 0 NOT NULL,
    "personalizado" boolean DEFAULT false NOT NULL,
    "trial_dias" integer DEFAULT 0 NOT NULL,
    "max_funcionarios" integer,
    "max_operacoes" integer,
    "armazenamento_gb" integer,
    "suporte" "text",
    "ativo" boolean DEFAULT true NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "planos_preco_mensal_check" CHECK (("preco_mensal" >= (0)::numeric))
);


ALTER TABLE "public"."planos" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."prestador_classificacao" (
    "empresa_id" "uuid" NOT NULL,
    "nivel" "text",
    "nota_interna" "text",
    "atualizado_por" "uuid" DEFAULT "auth"."uid"(),
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "logo" "text",
    CONSTRAINT "prestador_classificacao_logo_check" CHECK ((("logo" IS NULL) OR ("logo" ~ '^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/site-publico/'::"text"))),
    CONSTRAINT "prestador_classificacao_nivel_check" CHECK ((("nivel" IS NULL) OR ("nivel" = ANY (ARRAY['recomendado'::"text", 'ouro'::"text", 'prata'::"text", 'bronze'::"text"])))),
    CONSTRAINT "prestador_classificacao_nota_interna_check" CHECK ((("nota_interna" IS NULL) OR ("length"("nota_interna") <= 500)))
);


ALTER TABLE "public"."prestador_classificacao" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."recibos_armazem" (
    "encomenda_id" "uuid" NOT NULL,
    "armazem_id" "uuid",
    "confirmado" boolean DEFAULT false NOT NULL,
    "carga_conferida" boolean DEFAULT false NOT NULL,
    "localizacao" "text",
    "ocorrencias" "text",
    "confirmado_por" "uuid",
    "confirmado_em" timestamp with time zone,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "quantidade_recebida" integer,
    CONSTRAINT "recibos_armazem_quantidade_recebida_check" CHECK ((("quantidade_recebida" IS NULL) OR ("quantidade_recebida" >= 0)))
);


ALTER TABLE "public"."recibos_armazem" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."regras_conformidade" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "empresa_id" "uuid",
    "escopo" "text" NOT NULL,
    "nome" "text" NOT NULL,
    "obrigatorio" boolean DEFAULT true NOT NULL,
    "exige_validade" boolean DEFAULT false NOT NULL,
    "validade_dias" integer,
    "ativa" boolean DEFAULT true NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."regras_conformidade" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."regras_financeiras" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "tipo" "text" NOT NULL,
    "nome" "text" NOT NULL,
    "valor" numeric(14,4) DEFAULT 0 NOT NULL,
    "regras" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "ativa" boolean DEFAULT true NOT NULL,
    "criado_por" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "regras_financeiras_tipo_check" CHECK (("tipo" = ANY (ARRAY['servico_adicional'::"text", 'armazenagem'::"text", 'imposto'::"text", 'desconto'::"text"])))
);


ALTER TABLE "public"."regras_financeiras" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."seguimento_simulacoes" (
    "simulacao_id" "uuid" NOT NULL,
    "user_id" "uuid" NOT NULL,
    "email" "text" NOT NULL,
    "fluxo" "text" DEFAULT 'nutricao'::"text" NOT NULL,
    "passo" integer DEFAULT 0 NOT NULL,
    "proximo_envio" timestamp with time zone,
    "estado" "text" DEFAULT 'ativo'::"text" NOT NULL,
    "motivo" "text",
    "token" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "consentimento_em" timestamp with time zone,
    "ultimo_envio" timestamp with time zone,
    "erro" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "seguimento_simulacoes_estado_check" CHECK (("estado" = ANY (ARRAY['ativo'::"text", 'concluido'::"text", 'saiu'::"text", 'cancelado'::"text"]))),
    CONSTRAINT "seguimento_simulacoes_fluxo_check" CHECK (("fluxo" = ANY (ARRAY['nutricao'::"text", 'boas_vindas'::"text"])))
);


ALTER TABLE "public"."seguimento_simulacoes" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."sessoes_empresa" (
    "user_id" "uuid" NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "valida_ate" timestamp with time zone NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."sessoes_empresa" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."sessoes_reserva" (
    "session_id" "uuid" NOT NULL,
    "user_id" "uuid" NOT NULL,
    "valida_ate" timestamp with time zone NOT NULL
);


ALTER TABLE "public"."sessoes_reserva" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."site_definicoes" (
    "chave" "text" NOT NULL,
    "valor" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "site_definicoes_chave_check" CHECK (("chave" = ANY (ARRAY['saidas'::"text", 'prestadores'::"text", 'feed'::"text"])))
);


ALTER TABLE "public"."site_definicoes" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."site_publicacoes" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "tipo" "text" NOT NULL,
    "titulo" "text" NOT NULL,
    "texto" "text",
    "empresa_id" "uuid",
    "ligacao" "text",
    "ativo" boolean DEFAULT true NOT NULL,
    "inicio" "date",
    "fim" "date",
    "criado_por" "uuid" DEFAULT "auth"."uid"(),
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "cor" "text",
    "fundo" "text",
    "publico" "text" DEFAULT 'site'::"text" NOT NULL,
    "para" "text" DEFAULT 'todos'::"text" NOT NULL,
    "cor_titulo" "text",
    CONSTRAINT "site_publicacoes_check" CHECK ((("fim" IS NULL) OR ("inicio" IS NULL) OR ("fim" >= "inicio"))),
    CONSTRAINT "site_publicacoes_cor_check" CHECK ((("cor" IS NULL) OR ("cor" = ANY (ARRAY['azul'::"text", 'verde'::"text", 'amarelo'::"text", 'vermelho'::"text"])))),
    CONSTRAINT "site_publicacoes_cor_titulo_check" CHECK ((("cor_titulo" IS NULL) OR ("cor_titulo" ~ '^#[0-9a-fA-F]{6}$'::"text"))),
    CONSTRAINT "site_publicacoes_fundo_check" CHECK ((("fundo" IS NULL) OR ("fundo" ~ '^#[0-9a-fA-F]{6}$'::"text"))),
    CONSTRAINT "site_publicacoes_ligacao_check" CHECK ((("ligacao" IS NULL) OR ("ligacao" ~ '^(https://(www\.)?elolog\.pt(/|$)|/|#|\.\./)'::"text"))),
    CONSTRAINT "site_publicacoes_para_check" CHECK (("para" = ANY (ARRAY['todos'::"text", 'clientes'::"text", 'prestadores'::"text"]))),
    CONSTRAINT "site_publicacoes_publico_check" CHECK (("publico" = ANY (ARRAY['site'::"text", 'plataforma'::"text", 'ambos'::"text"]))),
    CONSTRAINT "site_publicacoes_texto_check" CHECK ((("texto" IS NULL) OR ("length"("texto") <= 600))),
    CONSTRAINT "site_publicacoes_tipo_check" CHECK (("tipo" = ANY (ARRAY['novidade'::"text", 'aviso'::"text", 'destaque'::"text"]))),
    CONSTRAINT "site_publicacoes_titulo_check" CHECK ((("length"(TRIM(BOTH FROM "titulo")) >= 3) AND ("length"(TRIM(BOTH FROM "titulo")) <= 120)))
);


ALTER TABLE "public"."site_publicacoes" OWNER TO "postgres";


CREATE SEQUENCE IF NOT EXISTS "public"."tarifas_gerais_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE "public"."tarifas_gerais_seq" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tarifas_historico" (
    "id" bigint NOT NULL,
    "entidade" "text" NOT NULL,
    "registo_id" "uuid" NOT NULL,
    "empresa_id" "uuid",
    "versao" integer,
    "estado_anterior" "text",
    "estado_novo" "text",
    "antes" "jsonb",
    "depois" "jsonb",
    "motivo" "text",
    "user_id" "uuid",
    "user_nome" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."tarifas_historico" OWNER TO "postgres";


ALTER TABLE "public"."tarifas_historico" ALTER COLUMN "id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."tarifas_historico_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."tentativas_gate" (
    "chave" "text" NOT NULL,
    "falhas" integer DEFAULT 0 NOT NULL,
    "bloqueado_ate" timestamp with time zone,
    "ultima_falha" timestamp with time zone
);


ALTER TABLE "public"."tentativas_gate" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."ticket_mensagens" (
    "id" bigint NOT NULL,
    "ticket_id" "uuid" NOT NULL,
    "autor_id" "uuid" NOT NULL,
    "corpo" "text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."ticket_mensagens" OWNER TO "postgres";


ALTER TABLE "public"."ticket_mensagens" ALTER COLUMN "id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."ticket_mensagens_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."tickets" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "codigo" "text" DEFAULT "private"."proximo_codigo"('TKT'::"text") NOT NULL,
    "empresa_id" "uuid",
    "cliente_id" "uuid",
    "encomenda_id" "uuid",
    "origem" "public"."origem_ticket" NOT NULL,
    "assunto" "text" NOT NULL,
    "estado" "public"."estado_ticket" DEFAULT 'aberto'::"public"."estado_ticket" NOT NULL,
    "escalado" boolean DEFAULT false NOT NULL,
    "criado_por" "uuid",
    "resolvido_em" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."tickets" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."trabalhos_seguimento" (
    "trabalho_id" "uuid" NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "encomenda_id" "uuid",
    "operador_id" "uuid" NOT NULL,
    "lat" numeric(9,6) NOT NULL,
    "lon" numeric(9,6) NOT NULL,
    "precisao_m" integer,
    "velocidade_kmh" numeric(6,1),
    "eta" timestamp with time zone,
    "distancia_km" numeric(8,1),
    "previsto_ate" timestamp with time zone,
    "iniciado_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    "atualizado_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    "terminado_em" timestamp with time zone,
    "alerta_atraso_em" timestamp with time zone,
    "alerta_sinal_em" timestamp with time zone,
    CONSTRAINT "trabalhos_seguimento_distancia_km_check" CHECK (("distancia_km" >= (0)::numeric)),
    CONSTRAINT "trabalhos_seguimento_lat_check" CHECK ((("lat" >= ('-90'::integer)::numeric) AND ("lat" <= (90)::numeric))),
    CONSTRAINT "trabalhos_seguimento_lon_check" CHECK ((("lon" >= ('-180'::integer)::numeric) AND ("lon" <= (180)::numeric))),
    CONSTRAINT "trabalhos_seguimento_precisao_m_check" CHECK ((("precisao_m" >= 0) AND ("precisao_m" <= 100000))),
    CONSTRAINT "trabalhos_seguimento_velocidade_kmh_check" CHECK ((("velocidade_kmh" >= (0)::numeric) AND ("velocidade_kmh" <= (300)::numeric)))
);


ALTER TABLE "public"."trabalhos_seguimento" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."veiculos" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "matricula" "text" NOT NULL,
    "descricao" "text",
    "ativo" boolean DEFAULT true NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."veiculos" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."viagens_elolog" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "navio" "text" NOT NULL,
    "imo" "text",
    "mmsi" "text",
    "linha" "text",
    "viagem" "text",
    "sentido" "text" NOT NULL,
    "porto_origem" "text" NOT NULL,
    "porto_destino" "text" NOT NULL,
    "partida" "date" NOT NULL,
    "chegada" "date",
    "fecho_carga" "date",
    "estado" "text" DEFAULT 'aberta'::"text" NOT NULL,
    "cont20_livres" integer,
    "cont40_livres" integer,
    "grupagem_m3" numeric(9,2),
    "aceita_viaturas" boolean DEFAULT false NOT NULL,
    "notas" "text",
    "publicada" boolean DEFAULT true NOT NULL,
    "criado_por" "uuid" DEFAULT "auth"."uid"(),
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "viagens_elolog_check" CHECK ((("chegada" IS NULL) OR ("chegada" >= "partida"))),
    CONSTRAINT "viagens_elolog_check1" CHECK ((("fecho_carga" IS NULL) OR ("fecho_carga" <= "partida"))),
    CONSTRAINT "viagens_elolog_cont20_livres_check" CHECK ((("cont20_livres" >= 0) AND ("cont20_livres" <= 9999))),
    CONSTRAINT "viagens_elolog_cont40_livres_check" CHECK ((("cont40_livres" >= 0) AND ("cont40_livres" <= 9999))),
    CONSTRAINT "viagens_elolog_estado_check" CHECK (("estado" = ANY (ARRAY['planeada'::"text", 'aberta'::"text", 'lotada'::"text", 'partiu'::"text", 'chegou'::"text", 'atrasada'::"text", 'cancelada'::"text"]))),
    CONSTRAINT "viagens_elolog_grupagem_m3_check" CHECK ((("grupagem_m3" >= (0)::numeric) AND ("grupagem_m3" <= (99999)::numeric))),
    CONSTRAINT "viagens_elolog_imo_check" CHECK (("imo" ~ '^[0-9]{7}$'::"text")),
    CONSTRAINT "viagens_elolog_linha_check" CHECK (("length"("linha") <= 80)),
    CONSTRAINT "viagens_elolog_mmsi_check" CHECK (("mmsi" ~ '^[0-9]{9}$'::"text")),
    CONSTRAINT "viagens_elolog_navio_check" CHECK ((("length"("navio") >= 2) AND ("length"("navio") <= 80))),
    CONSTRAINT "viagens_elolog_notas_check" CHECK (("length"("notas") <= 300)),
    CONSTRAINT "viagens_elolog_porto_destino_check" CHECK ((("length"("porto_destino") >= 2) AND ("length"("porto_destino") <= 60))),
    CONSTRAINT "viagens_elolog_porto_origem_check" CHECK ((("length"("porto_origem") >= 2) AND ("length"("porto_origem") <= 60))),
    CONSTRAINT "viagens_elolog_sentido_check" CHECK (("sentido" = ANY (ARRAY['PT-STP'::"text", 'STP-PT'::"text"]))),
    CONSTRAINT "viagens_elolog_viagem_check" CHECK (("length"("viagem") <= 30))
);


ALTER TABLE "public"."viagens_elolog" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."viagens_maritimas" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "empresa_id" "uuid" NOT NULL,
    "navio" "text" NOT NULL,
    "imo" "text",
    "mmsi" "text",
    "linha" "text",
    "viagem" "text",
    "sentido" "text" NOT NULL,
    "porto_origem" "text" NOT NULL,
    "porto_destino" "text" NOT NULL,
    "partida" "date" NOT NULL,
    "chegada" "date",
    "fecho_carga" "date",
    "estado" "text" DEFAULT 'aberta'::"text" NOT NULL,
    "cont20_livres" integer,
    "cont40_livres" integer,
    "grupagem_m3" numeric(9,2),
    "aceita_viaturas" boolean DEFAULT false NOT NULL,
    "notas" "text",
    "publicada" boolean DEFAULT true NOT NULL,
    "criado_por" "uuid" DEFAULT "auth"."uid"(),
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "viagens_maritimas_check" CHECK ((("chegada" IS NULL) OR ("chegada" >= "partida"))),
    CONSTRAINT "viagens_maritimas_check1" CHECK ((("fecho_carga" IS NULL) OR ("fecho_carga" <= "partida"))),
    CONSTRAINT "viagens_maritimas_cont20_livres_check" CHECK ((("cont20_livres" >= 0) AND ("cont20_livres" <= 9999))),
    CONSTRAINT "viagens_maritimas_cont40_livres_check" CHECK ((("cont40_livres" >= 0) AND ("cont40_livres" <= 9999))),
    CONSTRAINT "viagens_maritimas_estado_check" CHECK (("estado" = ANY (ARRAY['planeada'::"text", 'aberta'::"text", 'lotada'::"text", 'partiu'::"text", 'chegou'::"text", 'atrasada'::"text", 'cancelada'::"text"]))),
    CONSTRAINT "viagens_maritimas_grupagem_m3_check" CHECK ((("grupagem_m3" >= (0)::numeric) AND ("grupagem_m3" <= (99999)::numeric))),
    CONSTRAINT "viagens_maritimas_imo_check" CHECK (("imo" ~ '^[0-9]{7}$'::"text")),
    CONSTRAINT "viagens_maritimas_linha_check" CHECK (("length"("linha") <= 80)),
    CONSTRAINT "viagens_maritimas_mmsi_check" CHECK (("mmsi" ~ '^[0-9]{9}$'::"text")),
    CONSTRAINT "viagens_maritimas_navio_check" CHECK ((("length"("navio") >= 2) AND ("length"("navio") <= 80))),
    CONSTRAINT "viagens_maritimas_notas_check" CHECK (("length"("notas") <= 300)),
    CONSTRAINT "viagens_maritimas_porto_destino_check" CHECK ((("length"("porto_destino") >= 2) AND ("length"("porto_destino") <= 60))),
    CONSTRAINT "viagens_maritimas_porto_origem_check" CHECK ((("length"("porto_origem") >= 2) AND ("length"("porto_origem") <= 60))),
    CONSTRAINT "viagens_maritimas_sentido_check" CHECK (("sentido" = ANY (ARRAY['PT-STP'::"text", 'STP-PT'::"text"]))),
    CONSTRAINT "viagens_maritimas_viagem_check" CHECK (("length"("viagem") <= 30))
);


ALTER TABLE "public"."viagens_maritimas" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."whatsapp_conversas" (
    "telefone" "text" NOT NULL,
    "nome" "text",
    "passo" "text",
    "dados" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "humano_desde" timestamp with time zone,
    "mensagens" integer DEFAULT 0 NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."whatsapp_conversas" OWNER TO "postgres";


ALTER TABLE ONLY "private"."plataforma_config"
    ADD CONSTRAINT "plataforma_config_pkey" PRIMARY KEY ("chave");



ALTER TABLE ONLY "private"."politicas_copia_v136"
    ADD CONSTRAINT "politicas_copia_v136_pkey" PRIMARY KEY ("tabela", "politica");



ALTER TABLE ONLY "public"."acessos_temporarios"
    ADD CONSTRAINT "acessos_temporarios_pkey" PRIMARY KEY ("user_id");



ALTER TABLE ONLY "public"."administradores_plataforma"
    ADD CONSTRAINT "administradores_plataforma_pkey" PRIMARY KEY ("user_id");



ALTER TABLE ONLY "public"."armazens"
    ADD CONSTRAINT "armazens_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."auditoria"
    ADD CONSTRAINT "auditoria_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."avaliacoes_prestador"
    ADD CONSTRAINT "avaliacoes_prestador_encomenda_id_key" UNIQUE ("encomenda_id");



ALTER TABLE ONLY "public"."avaliacoes_prestador"
    ADD CONSTRAINT "avaliacoes_prestador_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."caixas_email_acesso"
    ADD CONSTRAINT "caixas_email_acesso_pkey" PRIMARY KEY ("caixa_id", "user_id");



ALTER TABLE ONLY "public"."caixas_email"
    ADD CONSTRAINT "caixas_email_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."chat_grupo_membros"
    ADD CONSTRAINT "chat_grupo_membros_pkey" PRIMARY KEY ("grupo_id", "user_id");



ALTER TABLE ONLY "public"."chat_grupo_mensagens"
    ADD CONSTRAINT "chat_grupo_mensagens_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."chat_grupos"
    ADD CONSTRAINT "chat_grupos_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."chat_mensagens"
    ADD CONSTRAINT "chat_mensagens_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."cliente_notas"
    ADD CONSTRAINT "cliente_notas_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."clientes"
    ADD CONSTRAINT "clientes_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."codigos_email"
    ADD CONSTRAINT "codigos_email_pkey" PRIMARY KEY ("user_id");



ALTER TABLE ONLY "public"."codigos_reserva"
    ADD CONSTRAINT "codigos_reserva_pkey" PRIMARY KEY ("user_id");



ALTER TABLE ONLY "public"."comprovativos_terreno_fotos"
    ADD CONSTRAINT "comprovativos_terreno_fotos_comprovativo_id_n_key" UNIQUE ("comprovativo_id", "n");



ALTER TABLE ONLY "public"."comprovativos_terreno_fotos"
    ADD CONSTRAINT "comprovativos_terreno_fotos_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."comprovativos_terreno"
    ADD CONSTRAINT "comprovativos_terreno_id_local_key" UNIQUE ("id_local");



ALTER TABLE ONLY "public"."comprovativos_terreno"
    ADD CONSTRAINT "comprovativos_terreno_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."contadores"
    ADD CONSTRAINT "contadores_pkey" PRIMARY KEY ("prefixo", "ano");



ALTER TABLE ONLY "public"."declaracoes_carga"
    ADD CONSTRAINT "declaracoes_carga_encomenda_id_versao_key" UNIQUE ("encomenda_id", "versao");



ALTER TABLE ONLY "public"."declaracoes_carga"
    ADD CONSTRAINT "declaracoes_carga_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."dispositivos_confiaveis"
    ADD CONSTRAINT "dispositivos_confiaveis_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."dispositivos_confiaveis"
    ADD CONSTRAINT "dispositivos_confiaveis_resumo_key" UNIQUE ("resumo");



ALTER TABLE ONLY "public"."documentos_emitidos"
    ADD CONSTRAINT "documentos_emitidos_codigo_validacao_key" UNIQUE ("codigo_validacao");



ALTER TABLE ONLY "public"."documentos_emitidos"
    ADD CONSTRAINT "documentos_emitidos_empresa_id_numero_versao_key" UNIQUE ("empresa_id", "numero", "versao");



ALTER TABLE ONLY "public"."documentos_emitidos"
    ADD CONSTRAINT "documentos_emitidos_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."documentos_eventos"
    ADD CONSTRAINT "documentos_eventos_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."documentos_numeracao"
    ADD CONSTRAINT "documentos_numeracao_pkey" PRIMARY KEY ("empresa_id", "tipo", "ano");



ALTER TABLE ONLY "public"."documentos"
    ADD CONSTRAINT "documentos_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."documentos"
    ADD CONSTRAINT "documentos_storage_path_key" UNIQUE ("storage_path");



ALTER TABLE ONLY "public"."email_atribuicoes"
    ADD CONSTRAINT "email_atribuicoes_caixa_id_uid_atribuido_a_key" UNIQUE ("caixa_id", "uid", "atribuido_a");



ALTER TABLE ONLY "public"."email_atribuicoes"
    ADD CONSTRAINT "email_atribuicoes_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."emails_fila"
    ADD CONSTRAINT "emails_fila_notificacao_id_destinatario_key" UNIQUE ("notificacao_id", "destinatario");



ALTER TABLE ONLY "public"."emails_fila"
    ADD CONSTRAINT "emails_fila_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."empresa_pagamentos_config"
    ADD CONSTRAINT "empresa_pagamentos_config_pkey" PRIMARY KEY ("empresa_id");



ALTER TABLE ONLY "public"."empresa_segredos"
    ADD CONSTRAINT "empresa_segredos_pkey" PRIMARY KEY ("empresa_id");



ALTER TABLE ONLY "public"."empresas_marca"
    ADD CONSTRAINT "empresas_marca_pkey" PRIMARY KEY ("empresa_id");



ALTER TABLE ONLY "public"."empresas"
    ADD CONSTRAINT "empresas_nif_unico" UNIQUE ("nif");



ALTER TABLE ONLY "public"."empresas"
    ADD CONSTRAINT "empresas_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."encomenda_declaracoes"
    ADD CONSTRAINT "encomenda_declaracoes_pkey" PRIMARY KEY ("encomenda_id");



ALTER TABLE ONLY "public"."encomenda_historico"
    ADD CONSTRAINT "encomenda_historico_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."encomenda_transicoes"
    ADD CONSTRAINT "encomenda_transicoes_pkey" PRIMARY KEY ("de", "para");



ALTER TABLE ONLY "public"."encomendas"
    ADD CONSTRAINT "encomendas_codigo_key" UNIQUE ("codigo");



ALTER TABLE ONLY "public"."encomendas_diretas_anexos"
    ADD CONSTRAINT "encomendas_diretas_anexos_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."encomendas_diretas"
    ADD CONSTRAINT "encomendas_diretas_codigo_key" UNIQUE ("codigo");



ALTER TABLE ONLY "public"."encomendas_diretas_historico"
    ADD CONSTRAINT "encomendas_diretas_historico_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."encomendas_diretas"
    ADD CONSTRAINT "encomendas_diretas_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."encomendas_origem_local"
    ADD CONSTRAINT "encomendas_origem_local_pkey" PRIMARY KEY ("id_local");



ALTER TABLE ONLY "public"."encomendas"
    ADD CONSTRAINT "encomendas_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."entregas"
    ADD CONSTRAINT "entregas_pkey" PRIMARY KEY ("encomenda_id");



ALTER TABLE ONLY "public"."eventos_saida"
    ADD CONSTRAINT "eventos_saida_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."faturas"
    ADD CONSTRAINT "faturas_empresa_id_atcud_key" UNIQUE ("empresa_id", "atcud");



ALTER TABLE ONLY "public"."faturas"
    ADD CONSTRAINT "faturas_empresa_id_numero_key" UNIQUE ("empresa_id", "numero");



ALTER TABLE ONLY "public"."faturas"
    ADD CONSTRAINT "faturas_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."faturas_plataforma"
    ADD CONSTRAINT "faturas_plataforma_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."funcionarios"
    ADD CONSTRAINT "funcionarios_empresa_id_email_key" UNIQUE ("empresa_id", "email");



ALTER TABLE ONLY "public"."funcionarios"
    ADD CONSTRAINT "funcionarios_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."here_uso"
    ADD CONSTRAINT "here_uso_pkey" PRIMARY KEY ("mes", "tipo");



ALTER TABLE ONLY "public"."integracoes_webhook"
    ADD CONSTRAINT "integracoes_webhook_pkey" PRIMARY KEY ("empresa_id");



ALTER TABLE ONLY "public"."manifesto_encomendas"
    ADD CONSTRAINT "manifesto_encomendas_pkey" PRIMARY KEY ("manifesto_id", "encomenda_id");



ALTER TABLE ONLY "public"."manifestos"
    ADD CONSTRAINT "manifestos_empresa_id_numero_versao_key" UNIQUE ("empresa_id", "numero", "versao");



ALTER TABLE ONLY "public"."manifestos"
    ADD CONSTRAINT "manifestos_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."navios_posicoes"
    ADD CONSTRAINT "navios_posicoes_pkey" PRIMARY KEY ("mmsi");



ALTER TABLE ONLY "public"."navios_rota"
    ADD CONSTRAINT "navios_rota_pkey" PRIMARY KEY ("mmsi");



ALTER TABLE ONLY "public"."navios_seguidos"
    ADD CONSTRAINT "navios_seguidos_pkey" PRIMARY KEY ("empresa_id", "mmsi");



ALTER TABLE ONLY "public"."notificacoes"
    ADD CONSTRAINT "notificacoes_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."ocorrencia_registos"
    ADD CONSTRAINT "ocorrencia_registos_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."ocorrencias"
    ADD CONSTRAINT "ocorrencias_codigo_key" UNIQUE ("codigo");



ALTER TABLE ONLY "public"."ocorrencias"
    ADD CONSTRAINT "ocorrencias_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."pagamentos"
    ADD CONSTRAINT "pagamentos_codigo_key" UNIQUE ("codigo");



ALTER TABLE ONLY "public"."pagamentos"
    ADD CONSTRAINT "pagamentos_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."pedidos_cliente"
    ADD CONSTRAINT "pedidos_cliente_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."pedidos_pagamento"
    ADD CONSTRAINT "pedidos_pagamento_order_id_key" UNIQUE ("order_id");



ALTER TABLE ONLY "public"."pedidos_pagamento"
    ADD CONSTRAINT "pedidos_pagamento_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."planos"
    ADD CONSTRAINT "planos_nome_key" UNIQUE ("nome");



ALTER TABLE ONLY "public"."planos"
    ADD CONSTRAINT "planos_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."precos_autorizacoes"
    ADD CONSTRAINT "precos_autorizacoes_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."prestador_classificacao"
    ADD CONSTRAINT "prestador_classificacao_pkey" PRIMARY KEY ("empresa_id");



ALTER TABLE ONLY "public"."propostas"
    ADD CONSTRAINT "propostas_codigo_key" UNIQUE ("codigo");



ALTER TABLE ONLY "public"."propostas"
    ADD CONSTRAINT "propostas_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."recibos_armazem"
    ADD CONSTRAINT "recibos_armazem_pkey" PRIMARY KEY ("encomenda_id");



ALTER TABLE "public"."regras_comissao"
    ADD CONSTRAINT "regras_comissao_percentagem_valida" CHECK ((("valor" >= (0)::numeric) AND (("tipo_valor" <> 'percentagem'::"text") OR ("valor" <= (100)::numeric)))) NOT VALID;



ALTER TABLE ONLY "public"."regras_comissao"
    ADD CONSTRAINT "regras_comissao_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."regras_conformidade"
    ADD CONSTRAINT "regras_conformidade_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."regras_financeiras"
    ADD CONSTRAINT "regras_financeiras_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."seguimento_simulacoes"
    ADD CONSTRAINT "seguimento_simulacoes_pkey" PRIMARY KEY ("simulacao_id");



ALTER TABLE ONLY "public"."seguimento_simulacoes"
    ADD CONSTRAINT "seguimento_simulacoes_token_key" UNIQUE ("token");



ALTER TABLE ONLY "public"."sessoes_empresa"
    ADD CONSTRAINT "sessoes_empresa_pkey" PRIMARY KEY ("user_id");



ALTER TABLE ONLY "public"."sessoes_reserva"
    ADD CONSTRAINT "sessoes_reserva_pkey" PRIMARY KEY ("session_id");



ALTER TABLE ONLY "public"."simulacoes"
    ADD CONSTRAINT "simulacoes_codigo_key" UNIQUE ("codigo");



ALTER TABLE ONLY "public"."simulacoes"
    ADD CONSTRAINT "simulacoes_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."site_definicoes"
    ADD CONSTRAINT "site_definicoes_pkey" PRIMARY KEY ("chave");



ALTER TABLE ONLY "public"."site_publicacoes"
    ADD CONSTRAINT "site_publicacoes_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."subscricoes"
    ADD CONSTRAINT "subscricoes_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tarifa_suplementos"
    ADD CONSTRAINT "tarifa_suplementos_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tarifas_gerais"
    ADD CONSTRAINT "tarifas_gerais_codigo_key" UNIQUE ("codigo");



ALTER TABLE ONLY "public"."tarifas_gerais"
    ADD CONSTRAINT "tarifas_gerais_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tarifas_historico"
    ADD CONSTRAINT "tarifas_historico_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tarifas"
    ADD CONSTRAINT "tarifas_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tarifas_veiculos"
    ADD CONSTRAINT "tarifas_veiculos_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tarifas_viaturas"
    ADD CONSTRAINT "tarifas_viaturas_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tentativas_gate"
    ADD CONSTRAINT "tentativas_gate_pkey" PRIMARY KEY ("chave");



ALTER TABLE ONLY "public"."ticket_mensagens"
    ADD CONSTRAINT "ticket_mensagens_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tickets"
    ADD CONSTRAINT "tickets_codigo_key" UNIQUE ("codigo");



ALTER TABLE ONLY "public"."tickets"
    ADD CONSTRAINT "tickets_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."trabalhos_seguimento"
    ADD CONSTRAINT "trabalhos_seguimento_pkey" PRIMARY KEY ("trabalho_id");



ALTER TABLE ONLY "public"."trabalhos_terreno"
    ADD CONSTRAINT "trabalhos_terreno_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."veiculos"
    ADD CONSTRAINT "veiculos_empresa_id_matricula_key" UNIQUE ("empresa_id", "matricula");



ALTER TABLE ONLY "public"."veiculos"
    ADD CONSTRAINT "veiculos_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."viagens_elolog"
    ADD CONSTRAINT "viagens_elolog_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."viagens_maritimas"
    ADD CONSTRAINT "viagens_maritimas_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."whatsapp_conversas"
    ADD CONSTRAINT "whatsapp_conversas_pkey" PRIMARY KEY ("telefone");



CREATE INDEX "auditoria_empresa" ON "public"."auditoria" USING "btree" ("empresa_id", "created_at" DESC);



CREATE INDEX "auditoria_entidade" ON "public"."auditoria" USING "btree" ("entidade", "entidade_id");



CREATE INDEX "avaliacoes_prestador_empresa" ON "public"."avaliacoes_prestador" USING "btree" ("empresa_id", "estado");



CREATE UNIQUE INDEX "caixas_email_unica" ON "public"."caixas_email" USING "btree" (COALESCE("empresa_id", '00000000-0000-0000-0000-000000000000'::"uuid"), "lower"("email"));



CREATE INDEX "chat_conversa" ON "public"."chat_mensagens" USING "btree" (LEAST("de", "para"), GREATEST("de", "para"), "created_at" DESC);



CREATE INDEX "chat_grupo_msgs" ON "public"."chat_grupo_mensagens" USING "btree" ("grupo_id", "created_at" DESC);



CREATE INDEX "chat_por_ler" ON "public"."chat_mensagens" USING "btree" ("para") WHERE ("lida_em" IS NULL);



CREATE INDEX "clientes_nif" ON "public"."clientes" USING "btree" ("nif");



CREATE INDEX "comprovativos_terreno_encomenda" ON "public"."comprovativos_terreno" USING "btree" ("encomenda_id");



CREATE INDEX "dispositivos_confiaveis_user" ON "public"."dispositivos_confiaveis" USING "btree" ("user_id");



CREATE INDEX "documentos_emitidos_empresa" ON "public"."documentos_emitidos" USING "btree" ("empresa_id", "tipo", "emitido_em" DESC);



CREATE INDEX "documentos_emitidos_encomenda" ON "public"."documentos_emitidos" USING "btree" ("encomenda_id");



CREATE UNIQUE INDEX "documentos_emitidos_um_valido" ON "public"."documentos_emitidos" USING "btree" ("empresa_id", "tipo", COALESCE("pagamento_id", "encomenda_id")) WHERE ("estado" = 'valido'::"text");



CREATE INDEX "documentos_encomenda" ON "public"."documentos" USING "btree" ("encomenda_id");



CREATE INDEX "documentos_eventos_doc" ON "public"."documentos_eventos" USING "btree" ("documento_id", "em" DESC);



CREATE INDEX "emails_fila_destinatario" ON "public"."emails_fila" USING "btree" ("destinatario", "created_at");



CREATE INDEX "emails_fila_enviados" ON "public"."emails_fila" USING "btree" ("enviado_em") WHERE ("estado" = 'enviado'::"text");



CREATE INDEX "emails_fila_pendentes" ON "public"."emails_fila" USING "btree" ("proxima_tentativa") WHERE ("estado" = ANY (ARRAY['pendente'::"text", 'a_enviar'::"text"]));



CREATE UNIQUE INDEX "empresas_referencia" ON "public"."empresas" USING "btree" ("referencia");



CREATE INDEX "encomenda_historico_enc" ON "public"."encomenda_historico" USING "btree" ("encomenda_id", "created_at");



CREATE INDEX "encomendas_cliente" ON "public"."encomendas" USING "btree" ("cliente_id");



CREATE INDEX "encomendas_diretas_anexos_enc" ON "public"."encomendas_diretas_anexos" USING "btree" ("encomenda_id", "id");



CREATE INDEX "encomendas_diretas_cliente" ON "public"."encomendas_diretas" USING "btree" ("cliente_id", "created_at" DESC);



CREATE INDEX "encomendas_diretas_empresa" ON "public"."encomendas_diretas" USING "btree" ("empresa_id", "estado");



CREATE INDEX "encomendas_diretas_historico_enc" ON "public"."encomendas_diretas_historico" USING "btree" ("encomenda_id", "id");



CREATE INDEX "encomendas_empresa_estado" ON "public"."encomendas" USING "btree" ("empresa_id", "estado");



CREATE INDEX "eventos_saida_empresa" ON "public"."eventos_saida" USING "btree" ("empresa_id", "criado_em" DESC);



CREATE INDEX "eventos_saida_pendentes" ON "public"."eventos_saida" USING "btree" ("proxima_em") WHERE ("estado" = 'pendente'::"text");



CREATE UNIQUE INDEX "faturas_numero_fiscal_unico" ON "public"."faturas_plataforma" USING "btree" ("numero_fiscal") WHERE ("numero_fiscal" IS NOT NULL);



CREATE INDEX "funcionarios_empresa" ON "public"."funcionarios" USING "btree" ("empresa_id");



CREATE UNIQUE INDEX "funcionarios_numero_unico" ON "public"."funcionarios" USING "btree" ("empresa_id", "ltrim"("upper"("numero_interno"), '0'::"text"));



CREATE INDEX "idx_acessos_temporarios_criado_por" ON "public"."acessos_temporarios" USING "btree" ("criado_por");



CREATE INDEX "idx_acessos_temporarios_empresa_id" ON "public"."acessos_temporarios" USING "btree" ("empresa_id");



CREATE INDEX "idx_armazens_empresa_id" ON "public"."armazens" USING "btree" ("empresa_id");



CREATE INDEX "idx_caixas_email_acesso_concedido_por" ON "public"."caixas_email_acesso" USING "btree" ("concedido_por");



CREATE INDEX "idx_caixas_email_acesso_user_id" ON "public"."caixas_email_acesso" USING "btree" ("user_id");



CREATE INDEX "idx_caixas_email_criado_por" ON "public"."caixas_email" USING "btree" ("criado_por");



CREATE INDEX "idx_caixas_email_empresa_id" ON "public"."caixas_email" USING "btree" ("empresa_id");



CREATE INDEX "idx_chat_grupo_membros_user_id" ON "public"."chat_grupo_membros" USING "btree" ("user_id");



CREATE INDEX "idx_chat_grupo_mensagens_de" ON "public"."chat_grupo_mensagens" USING "btree" ("de");



CREATE INDEX "idx_chat_grupos_criado_por" ON "public"."chat_grupos" USING "btree" ("criado_por");



CREATE INDEX "idx_chat_mensagens_de" ON "public"."chat_mensagens" USING "btree" ("de");



CREATE INDEX "idx_cliente_notas_autor_id" ON "public"."cliente_notas" USING "btree" ("autor_id");



CREATE INDEX "idx_cliente_notas_cliente_id" ON "public"."cliente_notas" USING "btree" ("cliente_id");



CREATE INDEX "idx_cliente_notas_empresa_id" ON "public"."cliente_notas" USING "btree" ("empresa_id");



CREATE INDEX "idx_comprovativos_terreno_empresa_id" ON "public"."comprovativos_terreno" USING "btree" ("empresa_id");



CREATE INDEX "idx_comprovativos_terreno_trabalho_id" ON "public"."comprovativos_terreno" USING "btree" ("trabalho_id");



CREATE INDEX "idx_declaracoes_carga_assinatura_declarante_documento_id" ON "public"."declaracoes_carga" USING "btree" ("assinatura_declarante_documento_id");



CREATE INDEX "idx_declaracoes_carga_criado_por" ON "public"."declaracoes_carga" USING "btree" ("criado_por");



CREATE INDEX "idx_declaracoes_carga_empresa_id" ON "public"."declaracoes_carga" USING "btree" ("empresa_id");



CREATE INDEX "idx_documentos_cliente_id" ON "public"."documentos" USING "btree" ("cliente_id");



CREATE INDEX "idx_documentos_emitidos_pagamento_id" ON "public"."documentos_emitidos" USING "btree" ("pagamento_id");



CREATE INDEX "idx_documentos_emitidos_substitui_id" ON "public"."documentos_emitidos" USING "btree" ("substitui_id");



CREATE INDEX "idx_documentos_empresa_id" ON "public"."documentos" USING "btree" ("empresa_id");



CREATE INDEX "idx_documentos_enviado_por" ON "public"."documentos" USING "btree" ("enviado_por");



CREATE INDEX "idx_documentos_substitui_id" ON "public"."documentos" USING "btree" ("substitui_id");



CREATE INDEX "idx_email_atribuicoes_atribuido_a" ON "public"."email_atribuicoes" USING "btree" ("atribuido_a");



CREATE INDEX "idx_email_atribuicoes_atribuido_por" ON "public"."email_atribuicoes" USING "btree" ("atribuido_por");



CREATE INDEX "idx_empresas_aprovada_por" ON "public"."empresas" USING "btree" ("aprovada_por");



CREATE INDEX "idx_encomenda_declaracoes_atualizado_por" ON "public"."encomenda_declaracoes" USING "btree" ("atualizado_por");



CREATE INDEX "idx_encomenda_historico_empresa_id" ON "public"."encomenda_historico" USING "btree" ("empresa_id");



CREATE INDEX "idx_encomenda_historico_user_id" ON "public"."encomenda_historico" USING "btree" ("user_id");



CREATE INDEX "idx_encomendas_assinatura_documento_id" ON "public"."encomendas" USING "btree" ("assinatura_documento_id");



CREATE INDEX "idx_encomendas_criado_por" ON "public"."encomendas" USING "btree" ("criado_por");



CREATE INDEX "idx_encomendas_diretas_anexos_documento_id" ON "public"."encomendas_diretas_anexos" USING "btree" ("documento_id");



CREATE INDEX "idx_encomendas_diretas_documento_id" ON "public"."encomendas_diretas" USING "btree" ("documento_id");



CREATE INDEX "idx_encomendas_origem_local_empresa_id" ON "public"."encomendas_origem_local" USING "btree" ("empresa_id");



CREATE INDEX "idx_encomendas_origem_local_encomenda_id" ON "public"."encomendas_origem_local" USING "btree" ("encomenda_id");



CREATE INDEX "idx_encomendas_proposta_id" ON "public"."encomendas" USING "btree" ("proposta_id");



CREATE INDEX "idx_encomendas_simulacao_id" ON "public"."encomendas" USING "btree" ("simulacao_id");



CREATE INDEX "idx_entregas_assinatura_documento_id" ON "public"."entregas" USING "btree" ("assinatura_documento_id");



CREATE INDEX "idx_entregas_entregue_por" ON "public"."entregas" USING "btree" ("entregue_por");



CREATE INDEX "idx_faturas_documento_id" ON "public"."faturas" USING "btree" ("documento_id");



CREATE INDEX "idx_faturas_encomenda_id" ON "public"."faturas" USING "btree" ("encomenda_id");



CREATE INDEX "idx_faturas_plataforma_criado_por" ON "public"."faturas_plataforma" USING "btree" ("criado_por");



CREATE INDEX "idx_faturas_plataforma_documento_id" ON "public"."faturas_plataforma" USING "btree" ("documento_id");



CREATE INDEX "idx_faturas_plataforma_empresa_id" ON "public"."faturas_plataforma" USING "btree" ("empresa_id");



CREATE INDEX "idx_faturas_plataforma_fatura_origem_id" ON "public"."faturas_plataforma" USING "btree" ("fatura_origem_id");



CREATE INDEX "idx_manifesto_encomendas_encomenda_id" ON "public"."manifesto_encomendas" USING "btree" ("encomenda_id");



CREATE INDEX "idx_manifestos_confirmado_por" ON "public"."manifestos" USING "btree" ("confirmado_por");



CREATE INDEX "idx_manifestos_criado_por" ON "public"."manifestos" USING "btree" ("criado_por");



CREATE INDEX "idx_ocorrencia_registos_ocorrencia_id" ON "public"."ocorrencia_registos" USING "btree" ("ocorrencia_id");



CREATE INDEX "idx_ocorrencia_registos_user_id" ON "public"."ocorrencia_registos" USING "btree" ("user_id");



CREATE INDEX "idx_ocorrencias_aberta_por" ON "public"."ocorrencias" USING "btree" ("aberta_por");



CREATE INDEX "idx_ocorrencias_responsavel_id" ON "public"."ocorrencias" USING "btree" ("responsavel_id");



CREATE INDEX "idx_pagamentos_cliente_id" ON "public"."pagamentos" USING "btree" ("cliente_id");



CREATE INDEX "idx_pagamentos_reconciliado_por" ON "public"."pagamentos" USING "btree" ("reconciliado_por");



CREATE INDEX "idx_pagamentos_registado_por" ON "public"."pagamentos" USING "btree" ("registado_por");



CREATE INDEX "idx_pedidos_cliente_cliente_id" ON "public"."pedidos_cliente" USING "btree" ("cliente_id");



CREATE INDEX "idx_pedidos_cliente_tratado_por" ON "public"."pedidos_cliente" USING "btree" ("tratado_por");



CREATE INDEX "idx_pedidos_pagamento_empresa_id" ON "public"."pedidos_pagamento" USING "btree" ("empresa_id");



CREATE INDEX "idx_pedidos_pagamento_pagamento_id" ON "public"."pedidos_pagamento" USING "btree" ("pagamento_id");



CREATE INDEX "idx_propostas_criado_por" ON "public"."propostas" USING "btree" ("criado_por");



CREATE INDEX "idx_propostas_empresa_id" ON "public"."propostas" USING "btree" ("empresa_id");



CREATE INDEX "idx_propostas_tarifa_id" ON "public"."propostas" USING "btree" ("tarifa_id");



CREATE INDEX "idx_recibos_armazem_armazem_id" ON "public"."recibos_armazem" USING "btree" ("armazem_id");



CREATE INDEX "idx_recibos_armazem_confirmado_por" ON "public"."recibos_armazem" USING "btree" ("confirmado_por");



CREATE INDEX "idx_regras_comissao_criado_por" ON "public"."regras_comissao" USING "btree" ("criado_por");



CREATE INDEX "idx_regras_comissao_empresa_id" ON "public"."regras_comissao" USING "btree" ("empresa_id");



CREATE INDEX "idx_regras_conformidade_empresa_id" ON "public"."regras_conformidade" USING "btree" ("empresa_id");



CREATE INDEX "idx_regras_financeiras_criado_por" ON "public"."regras_financeiras" USING "btree" ("criado_por");



CREATE INDEX "idx_regras_financeiras_empresa_id" ON "public"."regras_financeiras" USING "btree" ("empresa_id");



CREATE INDEX "idx_seguimento_simulacoes_user_id" ON "public"."seguimento_simulacoes" USING "btree" ("user_id");



CREATE INDEX "idx_sessoes_empresa_empresa_id" ON "public"."sessoes_empresa" USING "btree" ("empresa_id");



CREATE INDEX "idx_sessoes_reserva_user_id" ON "public"."sessoes_reserva" USING "btree" ("user_id");



CREATE INDEX "idx_simulacoes_tarifa_estimada_id" ON "public"."simulacoes" USING "btree" ("tarifa_estimada_id");



CREATE INDEX "idx_subscricoes_confirmado_por" ON "public"."subscricoes" USING "btree" ("confirmado_por");



CREATE INDEX "idx_subscricoes_plano_id" ON "public"."subscricoes" USING "btree" ("plano_id");



CREATE INDEX "idx_tarifa_suplementos_criado_por" ON "public"."tarifa_suplementos" USING "btree" ("criado_por");



CREATE INDEX "idx_tarifa_suplementos_empresa_id" ON "public"."tarifa_suplementos" USING "btree" ("empresa_id");



CREATE INDEX "idx_tarifas_criado_por" ON "public"."tarifas" USING "btree" ("criado_por");



CREATE INDEX "idx_tarifas_gerais_criado_por" ON "public"."tarifas_gerais" USING "btree" ("criado_por");



CREATE INDEX "idx_tarifas_gerais_tarifa_pai_id" ON "public"."tarifas_gerais" USING "btree" ("tarifa_pai_id");



CREATE INDEX "idx_tarifas_tarifa_pai_id" ON "public"."tarifas" USING "btree" ("tarifa_pai_id");



CREATE INDEX "idx_tarifas_veiculos_criado_por" ON "public"."tarifas_veiculos" USING "btree" ("criado_por");



CREATE INDEX "idx_ticket_mensagens_autor_id" ON "public"."ticket_mensagens" USING "btree" ("autor_id");



CREATE INDEX "idx_ticket_mensagens_ticket_id" ON "public"."ticket_mensagens" USING "btree" ("ticket_id");



CREATE INDEX "idx_tickets_cliente_id" ON "public"."tickets" USING "btree" ("cliente_id");



CREATE INDEX "idx_tickets_criado_por" ON "public"."tickets" USING "btree" ("criado_por");



CREATE INDEX "idx_tickets_empresa_id" ON "public"."tickets" USING "btree" ("empresa_id");



CREATE INDEX "idx_tickets_encomenda_id" ON "public"."tickets" USING "btree" ("encomenda_id");



CREATE INDEX "idx_trabalhos_seguimento_encomenda_id" ON "public"."trabalhos_seguimento" USING "btree" ("encomenda_id");



CREATE INDEX "idx_trabalhos_terreno_empresa_id" ON "public"."trabalhos_terreno" USING "btree" ("empresa_id");



CREATE INDEX "idx_trabalhos_terreno_encomenda_id" ON "public"."trabalhos_terreno" USING "btree" ("encomenda_id");



CREATE INDEX "idx_trabalhos_terreno_veiculo_id" ON "public"."trabalhos_terreno" USING "btree" ("veiculo_id");



CREATE INDEX "idx_viagens_elolog_criado_por" ON "public"."viagens_elolog" USING "btree" ("criado_por");



CREATE INDEX "idx_viagens_maritimas_criado_por" ON "public"."viagens_maritimas" USING "btree" ("criado_por");



CREATE INDEX "navios_rota_sentido" ON "public"."navios_rota" USING "btree" ("sentido", "visto_em" DESC);



CREATE INDEX "notificacoes_empresa" ON "public"."notificacoes" USING "btree" ("empresa_id", "created_at" DESC);



CREATE INDEX "notificacoes_user" ON "public"."notificacoes" USING "btree" ("user_id", "created_at" DESC);



CREATE INDEX "ocorrencias_empresa" ON "public"."ocorrencias" USING "btree" ("empresa_id", "estado");



CREATE INDEX "ocorrencias_encomenda" ON "public"."ocorrencias" USING "btree" ("encomenda_id", "created_at" DESC);



CREATE INDEX "pagamentos_empresa" ON "public"."pagamentos" USING "btree" ("empresa_id", "estado");



CREATE INDEX "pagamentos_encomenda" ON "public"."pagamentos" USING "btree" ("encomenda_id");



CREATE INDEX "pedidos_pagamento_encomenda" ON "public"."pedidos_pagamento" USING "btree" ("encomenda_id", "estado");



CREATE INDEX "precos_autorizacoes_empresa" ON "public"."precos_autorizacoes" USING "btree" ("empresa_id");



CREATE INDEX "precos_autorizacoes_por" ON "public"."precos_autorizacoes" USING "btree" ("autorizado_por");



CREATE INDEX "precos_autorizacoes_sim" ON "public"."precos_autorizacoes" USING "btree" ("simulacao_id");



CREATE UNIQUE INDEX "propostas_ativa_unica" ON "public"."propostas" USING "btree" ("simulacao_id", "empresa_id") WHERE ("estado" = ANY (ARRAY['enviada'::"public"."estado_proposta", 'aceite'::"public"."estado_proposta"]));



CREATE INDEX "seguimento_pendentes" ON "public"."seguimento_simulacoes" USING "btree" ("proximo_envio") WHERE ("estado" = 'ativo'::"text");



CREATE INDEX "simulacoes_cliente" ON "public"."simulacoes" USING "btree" ("cliente_id");



CREATE INDEX "simulacoes_empresa" ON "public"."simulacoes" USING "btree" ("empresa_destinatario_id") WHERE ("estado" <> 'rascunho'::"public"."estado_simulacao");



CREATE UNIQUE INDEX "subscricoes_uma_ativa" ON "public"."subscricoes" USING "btree" ("empresa_id") WHERE ("estado" = 'ativa'::"public"."estado_subscricao");



CREATE INDEX "tarifas_estado" ON "public"."tarifas" USING "btree" ("estado", "empresa_id");



CREATE INDEX "tarifas_historico_registo" ON "public"."tarifas_historico" USING "btree" ("entidade", "registo_id", "created_at" DESC);



CREATE INDEX "tarifas_pesquisa" ON "public"."tarifas" USING "btree" ("empresa_id", "ativa", "aplicacao", "origem", "destino");



CREATE INDEX "tarifas_veiculos_empresa" ON "public"."tarifas_veiculos" USING "btree" ("empresa_id", "estado");



CREATE INDEX "tarifas_viaturas_criado_por" ON "public"."tarifas_viaturas" USING "btree" ("criado_por");



CREATE INDEX "tarifas_viaturas_empresa" ON "public"."tarifas_viaturas" USING "btree" ("empresa_id", "estado");



CREATE INDEX "tarifas_viaturas_pai" ON "public"."tarifas_viaturas" USING "btree" ("tarifa_pai_id");



CREATE INDEX "trabalhos_operador" ON "public"."trabalhos_terreno" USING "btree" ("operador_id", "data");



CREATE INDEX "trabalhos_seguimento_ativos" ON "public"."trabalhos_seguimento" USING "btree" ("empresa_id") WHERE ("terminado_em" IS NULL);



CREATE INDEX "viagens_elolog_partida" ON "public"."viagens_elolog" USING "btree" ("sentido", "partida");



CREATE INDEX "viagens_maritimas_empresa" ON "public"."viagens_maritimas" USING "btree" ("empresa_id", "partida" DESC);



CREATE INDEX "viagens_maritimas_partida" ON "public"."viagens_maritimas" USING "btree" ("sentido", "partida");



CREATE OR REPLACE TRIGGER "alerta_pagamento_pendente" AFTER INSERT OR UPDATE ON "public"."pagamentos" FOR EACH ROW EXECUTE FUNCTION "private"."alerta_pagamento_pendente"();



CREATE OR REPLACE TRIGGER "auditar" AFTER INSERT OR DELETE OR UPDATE ON "public"."acessos_temporarios" FOR EACH ROW EXECUTE FUNCTION "private"."auditar_alteracao"();



CREATE OR REPLACE TRIGGER "auditar" AFTER INSERT OR DELETE OR UPDATE ON "public"."administradores_plataforma" FOR EACH ROW EXECUTE FUNCTION "private"."auditar_alteracao"();



CREATE OR REPLACE TRIGGER "auditar" AFTER INSERT OR DELETE OR UPDATE ON "public"."caixas_email" FOR EACH ROW EXECUTE FUNCTION "private"."auditar_alteracao"();



CREATE OR REPLACE TRIGGER "auditar" AFTER INSERT OR DELETE OR UPDATE ON "public"."caixas_email_acesso" FOR EACH ROW EXECUTE FUNCTION "private"."auditar_alteracao"();



CREATE OR REPLACE TRIGGER "auditar" AFTER INSERT OR DELETE ON "public"."clientes" FOR EACH ROW EXECUTE FUNCTION "private"."auditar_alteracao"('id,estado,created_at');



CREATE OR REPLACE TRIGGER "auditar" AFTER INSERT OR DELETE OR UPDATE ON "public"."documentos" FOR EACH ROW EXECUTE FUNCTION "private"."auditar_alteracao"();



CREATE OR REPLACE TRIGGER "auditar" AFTER INSERT OR DELETE OR UPDATE ON "public"."empresa_pagamentos_config" FOR EACH ROW EXECUTE FUNCTION "private"."auditar_alteracao"('empresa_id,ativo,sandbox,updated_at');



CREATE OR REPLACE TRIGGER "auditar" AFTER INSERT OR DELETE OR UPDATE ON "public"."empresa_segredos" FOR EACH ROW EXECUTE FUNCTION "private"."auditar_alteracao"('empresa_id,updated_at');



CREATE OR REPLACE TRIGGER "auditar" AFTER INSERT OR DELETE OR UPDATE ON "public"."empresas" FOR EACH ROW EXECUTE FUNCTION "private"."auditar_alteracao"();



CREATE OR REPLACE TRIGGER "auditar" AFTER INSERT OR DELETE ON "public"."encomendas" FOR EACH ROW EXECUTE FUNCTION "private"."auditar_alteracao"('id,codigo,empresa_id,estado,preco_total,suspensa');



CREATE OR REPLACE TRIGGER "auditar" AFTER INSERT OR UPDATE ON "public"."encomendas_diretas" FOR EACH ROW EXECUTE FUNCTION "private"."auditar_alteracao"('updated_at');



CREATE OR REPLACE TRIGGER "auditar" AFTER INSERT OR DELETE OR UPDATE ON "public"."faturas" FOR EACH ROW EXECUTE FUNCTION "private"."auditar_alteracao"();



CREATE OR REPLACE TRIGGER "auditar" AFTER INSERT OR DELETE OR UPDATE ON "public"."faturas_plataforma" FOR EACH ROW EXECUTE FUNCTION "private"."auditar_alteracao"();



CREATE OR REPLACE TRIGGER "auditar" AFTER INSERT OR DELETE OR UPDATE ON "public"."funcionarios" FOR EACH ROW EXECUTE FUNCTION "private"."auditar_alteracao"();



CREATE OR REPLACE TRIGGER "auditar" AFTER INSERT OR DELETE OR UPDATE ON "public"."pagamentos" FOR EACH ROW EXECUTE FUNCTION "private"."auditar_alteracao"();



CREATE OR REPLACE TRIGGER "auditar" AFTER INSERT OR DELETE OR UPDATE ON "public"."pedidos_pagamento" FOR EACH ROW EXECUTE FUNCTION "private"."auditar_alteracao"();



CREATE OR REPLACE TRIGGER "auditar" AFTER INSERT OR DELETE OR UPDATE ON "public"."planos" FOR EACH ROW EXECUTE FUNCTION "private"."auditar_alteracao"();



CREATE OR REPLACE TRIGGER "auditar" AFTER INSERT OR DELETE OR UPDATE ON "public"."regras_comissao" FOR EACH ROW EXECUTE FUNCTION "private"."auditar_alteracao"();



CREATE OR REPLACE TRIGGER "auditar" AFTER INSERT OR DELETE OR UPDATE ON "public"."regras_conformidade" FOR EACH ROW EXECUTE FUNCTION "private"."auditar_alteracao"();



CREATE OR REPLACE TRIGGER "auditar" AFTER INSERT OR DELETE OR UPDATE ON "public"."regras_financeiras" FOR EACH ROW EXECUTE FUNCTION "private"."auditar_alteracao"();



CREATE OR REPLACE TRIGGER "auditar" AFTER INSERT OR DELETE OR UPDATE ON "public"."subscricoes" FOR EACH ROW EXECUTE FUNCTION "private"."auditar_alteracao"();



CREATE OR REPLACE TRIGGER "auditar" AFTER INSERT OR DELETE OR UPDATE ON "public"."tarifas" FOR EACH ROW EXECUTE FUNCTION "private"."auditar_alteracao"();



CREATE OR REPLACE TRIGGER "auditar" AFTER INSERT OR DELETE OR UPDATE ON "public"."viagens_elolog" FOR EACH ROW EXECUTE FUNCTION "private"."auditar_alteracao"();



CREATE OR REPLACE TRIGGER "auditar" AFTER INSERT OR DELETE OR UPDATE ON "public"."viagens_maritimas" FOR EACH ROW EXECUTE FUNCTION "private"."auditar_alteracao"();



CREATE OR REPLACE TRIGGER "auditar_estado" AFTER UPDATE ON "public"."encomendas" FOR EACH ROW WHEN ((("old"."estado" IS DISTINCT FROM "new"."estado") OR ("old"."preco_total" IS DISTINCT FROM "new"."preco_total") OR ("old"."suspensa" IS DISTINCT FROM "new"."suspensa") OR ("old"."empresa_id" IS DISTINCT FROM "new"."empresa_id") OR ("old"."cliente_id" IS DISTINCT FROM "new"."cliente_id"))) EXECUTE FUNCTION "private"."auditar_alteracao"('id,codigo,empresa_id,estado,preco_total,suspensa,suspensa_motivo');



CREATE OR REPLACE TRIGGER "auditoria_imutavel" BEFORE DELETE OR UPDATE ON "public"."auditoria" FOR EACH ROW EXECUTE FUNCTION "private"."auditoria_imutavel"();



CREATE OR REPLACE TRIGGER "caixas_email_limpar" AFTER DELETE ON "public"."caixas_email" FOR EACH ROW EXECUTE FUNCTION "private"."email_limpar_segredo"();



CREATE OR REPLACE TRIGGER "comprovativos_fotos_imutavel" BEFORE DELETE OR UPDATE ON "public"."comprovativos_terreno_fotos" FOR EACH ROW EXECUTE FUNCTION "private"."comprovativo_imutavel"();



CREATE OR REPLACE TRIGGER "comprovativos_imutavel" BEFORE DELETE OR UPDATE ON "public"."comprovativos_terreno" FOR EACH ROW EXECUTE FUNCTION "private"."comprovativo_imutavel"();



CREATE OR REPLACE TRIGGER "documento_validar" BEFORE INSERT OR UPDATE ON "public"."documentos" FOR EACH ROW EXECUTE FUNCTION "private"."documento_validar"();



CREATE OR REPLACE TRIGGER "documentos_emitidos_imutavel" BEFORE DELETE OR UPDATE ON "public"."documentos_emitidos" FOR EACH ROW EXECUTE FUNCTION "private"."documento_imutavel"();



CREATE OR REPLACE TRIGGER "documentos_eventos_imutavel" BEFORE DELETE OR UPDATE ON "public"."documentos_eventos" FOR EACH ROW EXECUTE FUNCTION "private"."evento_imutavel"();



CREATE OR REPLACE TRIGGER "documentos_guia" AFTER INSERT OR UPDATE OF "estado" ON "public"."encomendas" FOR EACH ROW EXECUTE FUNCTION "private"."documentos_automaticos"();



CREATE OR REPLACE TRIGGER "documentos_pagamento" AFTER INSERT OR UPDATE OF "estado" ON "public"."pagamentos" FOR EACH ROW EXECUTE FUNCTION "private"."documentos_automaticos"();



CREATE OR REPLACE TRIGGER "documentos_rececao" AFTER INSERT OR UPDATE OF "confirmado" ON "public"."recibos_armazem" FOR EACH ROW EXECUTE FUNCTION "private"."documentos_automaticos"();



CREATE OR REPLACE TRIGGER "empresas_referencia_auto" BEFORE INSERT OR UPDATE OF "referencia" ON "public"."empresas" FOR EACH ROW EXECUTE FUNCTION "private"."empresa_referencia_auto"();



CREATE OR REPLACE TRIGGER "encomendas_codigo_auto" BEFORE INSERT ON "public"."encomendas" FOR EACH ROW EXECUTE FUNCTION "private"."encomenda_codigo_auto"();



CREATE OR REPLACE TRIGGER "encomendas_preco_detalhe" BEFORE UPDATE OF "preco_detalhe" ON "public"."encomendas" FOR EACH ROW EXECUTE FUNCTION "private"."proteger_preco_detalhe"();



CREATE OR REPLACE TRIGGER "encomendas_viatura" BEFORE INSERT ON "public"."encomendas" FOR EACH ROW EXECUTE FUNCTION "private"."encomenda_viatura"();



CREATE OR REPLACE TRIGGER "eventos_documento" AFTER INSERT ON "public"."documentos_emitidos" FOR EACH ROW EXECUTE FUNCTION "private"."eventos_encomenda"();



CREATE OR REPLACE TRIGGER "eventos_encomenda" AFTER INSERT OR UPDATE OF "estado" ON "public"."encomendas" FOR EACH ROW EXECUTE FUNCTION "private"."eventos_encomenda"();



CREATE OR REPLACE TRIGGER "funcionarios_numero_auto" BEFORE INSERT OR UPDATE OF "numero_interno" ON "public"."funcionarios" FOR EACH ROW EXECUTE FUNCTION "private"."funcionario_numero_auto"();



CREATE OR REPLACE TRIGGER "limitar_escritas" BEFORE INSERT ON "public"."chat_grupo_mensagens" FOR EACH ROW EXECUTE FUNCTION "private"."limitar_escritas"('150');



CREATE OR REPLACE TRIGGER "limitar_escritas" BEFORE INSERT ON "public"."chat_mensagens" FOR EACH ROW EXECUTE FUNCTION "private"."limitar_escritas"('150');



CREATE OR REPLACE TRIGGER "limitar_escritas" BEFORE INSERT ON "public"."cliente_notas" FOR EACH ROW EXECUTE FUNCTION "private"."limitar_escritas"('60');



CREATE OR REPLACE TRIGGER "limitar_escritas" BEFORE INSERT ON "public"."documentos" FOR EACH ROW EXECUTE FUNCTION "private"."limitar_escritas"('60');



CREATE OR REPLACE TRIGGER "limitar_escritas" BEFORE INSERT ON "public"."encomendas" FOR EACH ROW EXECUTE FUNCTION "private"."limitar_escritas"('120');



CREATE OR REPLACE TRIGGER "limitar_escritas" BEFORE INSERT ON "public"."encomendas_diretas" FOR EACH ROW EXECUTE FUNCTION "private"."limitar_escritas"('20');



CREATE OR REPLACE TRIGGER "limitar_escritas" BEFORE INSERT ON "public"."ocorrencia_registos" FOR EACH ROW EXECUTE FUNCTION "private"."limitar_escritas"('60');



CREATE OR REPLACE TRIGGER "limitar_escritas" BEFORE INSERT ON "public"."ocorrencias" FOR EACH ROW EXECUTE FUNCTION "private"."limitar_escritas"('30');



CREATE OR REPLACE TRIGGER "limitar_escritas" BEFORE INSERT ON "public"."pagamentos" FOR EACH ROW EXECUTE FUNCTION "private"."limitar_escritas"('120');



CREATE OR REPLACE TRIGGER "limitar_escritas" BEFORE INSERT ON "public"."pedidos_cliente" FOR EACH ROW EXECUTE FUNCTION "private"."limitar_escritas"('30');



CREATE OR REPLACE TRIGGER "limitar_escritas" BEFORE INSERT ON "public"."propostas" FOR EACH ROW EXECUTE FUNCTION "private"."limitar_escritas"('120');



CREATE OR REPLACE TRIGGER "limitar_escritas" BEFORE INSERT ON "public"."simulacoes" FOR EACH ROW EXECUTE FUNCTION "private"."limitar_escritas"('60');



CREATE OR REPLACE TRIGGER "limitar_escritas" BEFORE INSERT ON "public"."ticket_mensagens" FOR EACH ROW EXECUTE FUNCTION "private"."limitar_escritas"('60');



CREATE OR REPLACE TRIGGER "limitar_escritas" BEFORE INSERT ON "public"."tickets" FOR EACH ROW EXECUTE FUNCTION "private"."limitar_escritas"('20');



CREATE OR REPLACE TRIGGER "limitar_escritas" BEFORE INSERT OR UPDATE ON "public"."viagens_elolog" FOR EACH ROW EXECUTE FUNCTION "private"."limitar_escritas"('60');



CREATE OR REPLACE TRIGGER "limitar_escritas" BEFORE INSERT OR UPDATE ON "public"."viagens_maritimas" FOR EACH ROW EXECUTE FUNCTION "private"."limitar_escritas"('60');



CREATE OR REPLACE TRIGGER "propostas_protecao" BEFORE INSERT ON "public"."propostas" FOR EACH ROW EXECUTE FUNCTION "private"."proposta_protecao"();



CREATE OR REPLACE TRIGGER "regras_comissao_registo" AFTER INSERT OR UPDATE ON "public"."regras_comissao" FOR EACH ROW EXECUTE FUNCTION "private"."tarifa_registo"();



CREATE OR REPLACE TRIGGER "seguimento_estado" AFTER UPDATE OF "estado" ON "public"."simulacoes" FOR EACH ROW EXECUTE FUNCTION "private"."seguimento_estado_simulacao"();



CREATE OR REPLACE TRIGGER "tarifa_suplementos_guarda" BEFORE INSERT OR UPDATE ON "public"."tarifa_suplementos" FOR EACH ROW EXECUTE FUNCTION "private"."suplemento_guarda"();



CREATE OR REPLACE TRIGGER "tarifa_suplementos_registo" AFTER INSERT OR UPDATE ON "public"."tarifa_suplementos" FOR EACH ROW EXECUTE FUNCTION "private"."tarifa_registo"();



CREATE OR REPLACE TRIGGER "tarifas_gerais_codigo" BEFORE INSERT OR UPDATE ON "public"."tarifas_gerais" FOR EACH ROW EXECUTE FUNCTION "private"."tarifa_geral_codigo"();



CREATE OR REPLACE TRIGGER "tarifas_gerais_registo" AFTER INSERT OR UPDATE ON "public"."tarifas_gerais" FOR EACH ROW EXECUTE FUNCTION "private"."tarifa_registo"();



CREATE OR REPLACE TRIGGER "tarifas_guarda" BEFORE INSERT OR UPDATE ON "public"."tarifas" FOR EACH ROW EXECUTE FUNCTION "private"."tarifa_guarda"();



CREATE OR REPLACE TRIGGER "tarifas_registo" AFTER INSERT OR UPDATE ON "public"."tarifas" FOR EACH ROW EXECUTE FUNCTION "private"."tarifa_registo"();



CREATE OR REPLACE TRIGGER "tarifas_veiculos_aviso" AFTER INSERT OR UPDATE OF "estado" ON "public"."tarifas_veiculos" FOR EACH ROW EXECUTE FUNCTION "private"."veiculo_aviso"();



CREATE OR REPLACE TRIGGER "tarifas_veiculos_eliminada" AFTER DELETE ON "public"."tarifas_veiculos" FOR EACH ROW EXECUTE FUNCTION "private"."tarifa_registo_eliminada"();



CREATE OR REPLACE TRIGGER "tarifas_veiculos_guarda" BEFORE INSERT OR UPDATE ON "public"."tarifas_veiculos" FOR EACH ROW EXECUTE FUNCTION "private"."veiculo_guarda"();



CREATE OR REPLACE TRIGGER "tarifas_veiculos_registo" AFTER INSERT OR UPDATE ON "public"."tarifas_veiculos" FOR EACH ROW EXECUTE FUNCTION "private"."tarifa_registo"();



CREATE OR REPLACE TRIGGER "tarifas_viaturas_guarda" BEFORE INSERT OR UPDATE ON "public"."tarifas_viaturas" FOR EACH ROW EXECUTE FUNCTION "private"."viatura_guarda"();



CREATE OR REPLACE TRIGGER "tarifas_viaturas_registo" AFTER INSERT OR UPDATE ON "public"."tarifas_viaturas" FOR EACH ROW EXECUTE FUNCTION "private"."tarifa_registo"();



CREATE OR REPLACE TRIGGER "trg_enc_preco" BEFORE UPDATE ON "public"."encomendas" FOR EACH ROW EXECUTE FUNCTION "private"."proteger_preco_encomenda"();



CREATE OR REPLACE TRIGGER "trg_encomenda_estado_direto" BEFORE UPDATE ON "public"."encomendas" FOR EACH ROW EXECUTE FUNCTION "private"."bloquear_estado_direto"();



CREATE OR REPLACE TRIGGER "trg_manifesto_regras" BEFORE UPDATE ON "public"."manifestos" FOR EACH ROW EXECUTE FUNCTION "private"."regras_manifesto"();



CREATE OR REPLACE TRIGGER "trg_notif_empresas" AFTER INSERT ON "public"."empresas" FOR EACH ROW EXECUTE FUNCTION "private"."notificar_plataforma"();



CREATE OR REPLACE TRIGGER "trg_notif_pedidos" AFTER INSERT ON "public"."pedidos_cliente" FOR EACH ROW EXECUTE FUNCTION "private"."notificar_plataforma"();



CREATE OR REPLACE TRIGGER "trg_notif_subscricoes" AFTER INSERT ON "public"."subscricoes" FOR EACH ROW EXECUTE FUNCTION "private"."notificar_plataforma"();



CREATE OR REPLACE TRIGGER "trg_notif_tickets" AFTER INSERT ON "public"."tickets" FOR EACH ROW WHEN ((("new"."origem" = ANY (ARRAY['cliente'::"public"."origem_ticket", 'reclamacao'::"public"."origem_ticket"])) OR "new"."escalado")) EXECUTE FUNCTION "private"."notificar_plataforma"();



CREATE OR REPLACE TRIGGER "trg_notificacoes_emails" AFTER INSERT ON "public"."notificacoes" FOR EACH ROW EXECUTE FUNCTION "private"."enfileirar_emails"();



CREATE OR REPLACE TRIGGER "trg_proposta_respondida" AFTER INSERT ON "public"."propostas" FOR EACH ROW EXECUTE FUNCTION "private"."proposta_marca_respondida"();



CREATE OR REPLACE TRIGGER "trg_tarifa_usada" BEFORE UPDATE ON "public"."tarifas" FOR EACH ROW EXECUTE FUNCTION "private"."proteger_tarifa_usada"();



CREATE OR REPLACE TRIGGER "trg_updated_at" BEFORE UPDATE ON "public"."cliente_notas" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "trg_updated_at" BEFORE UPDATE ON "public"."clientes" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "trg_updated_at" BEFORE UPDATE ON "public"."declaracoes_carga" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "trg_updated_at" BEFORE UPDATE ON "public"."empresa_segredos" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "trg_updated_at" BEFORE UPDATE ON "public"."empresas" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "trg_updated_at" BEFORE UPDATE ON "public"."encomendas" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "trg_updated_at" BEFORE UPDATE ON "public"."entregas" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "trg_updated_at" BEFORE UPDATE ON "public"."faturas_plataforma" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "trg_updated_at" BEFORE UPDATE ON "public"."funcionarios" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "trg_updated_at" BEFORE UPDATE ON "public"."manifestos" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "trg_updated_at" BEFORE UPDATE ON "public"."pagamentos" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "trg_updated_at" BEFORE UPDATE ON "public"."pedidos_cliente" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "trg_updated_at" BEFORE UPDATE ON "public"."propostas" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "trg_updated_at" BEFORE UPDATE ON "public"."recibos_armazem" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "trg_updated_at" BEFORE UPDATE ON "public"."regras_comissao" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "trg_updated_at" BEFORE UPDATE ON "public"."regras_conformidade" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "trg_updated_at" BEFORE UPDATE ON "public"."regras_financeiras" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "trg_updated_at" BEFORE UPDATE ON "public"."simulacoes" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "trg_updated_at" BEFORE UPDATE ON "public"."subscricoes" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "trg_updated_at" BEFORE UPDATE ON "public"."tickets" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "trg_updated_at" BEFORE UPDATE ON "public"."trabalhos_terreno" FOR EACH ROW EXECUTE FUNCTION "private"."set_updated_at"();



CREATE OR REPLACE TRIGGER "viagem_antes" BEFORE INSERT OR UPDATE ON "public"."viagens_maritimas" FOR EACH ROW EXECUTE FUNCTION "private"."viagem_antes"();



CREATE OR REPLACE TRIGGER "viagem_elolog_antes" BEFORE INSERT OR UPDATE ON "public"."viagens_elolog" FOR EACH ROW EXECUTE FUNCTION "private"."viagem_elolog_antes"();



ALTER TABLE ONLY "public"."acessos_temporarios"
    ADD CONSTRAINT "acessos_temporarios_criado_por_fkey" FOREIGN KEY ("criado_por") REFERENCES "auth"."users"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."acessos_temporarios"
    ADD CONSTRAINT "acessos_temporarios_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."acessos_temporarios"
    ADD CONSTRAINT "acessos_temporarios_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."administradores_plataforma"
    ADD CONSTRAINT "administradores_plataforma_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."armazens"
    ADD CONSTRAINT "armazens_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."avaliacoes_prestador"
    ADD CONSTRAINT "avaliacoes_prestador_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."avaliacoes_prestador"
    ADD CONSTRAINT "avaliacoes_prestador_encomenda_id_fkey" FOREIGN KEY ("encomenda_id") REFERENCES "public"."encomendas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."caixas_email_acesso"
    ADD CONSTRAINT "caixas_email_acesso_caixa_id_fkey" FOREIGN KEY ("caixa_id") REFERENCES "public"."caixas_email"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."caixas_email_acesso"
    ADD CONSTRAINT "caixas_email_acesso_concedido_por_fkey" FOREIGN KEY ("concedido_por") REFERENCES "auth"."users"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."caixas_email_acesso"
    ADD CONSTRAINT "caixas_email_acesso_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."caixas_email"
    ADD CONSTRAINT "caixas_email_criado_por_fkey" FOREIGN KEY ("criado_por") REFERENCES "auth"."users"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."caixas_email"
    ADD CONSTRAINT "caixas_email_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."chat_grupo_membros"
    ADD CONSTRAINT "chat_grupo_membros_grupo_id_fkey" FOREIGN KEY ("grupo_id") REFERENCES "public"."chat_grupos"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."chat_grupo_membros"
    ADD CONSTRAINT "chat_grupo_membros_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."chat_grupo_mensagens"
    ADD CONSTRAINT "chat_grupo_mensagens_de_fkey" FOREIGN KEY ("de") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."chat_grupo_mensagens"
    ADD CONSTRAINT "chat_grupo_mensagens_grupo_id_fkey" FOREIGN KEY ("grupo_id") REFERENCES "public"."chat_grupos"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."chat_grupos"
    ADD CONSTRAINT "chat_grupos_criado_por_fkey" FOREIGN KEY ("criado_por") REFERENCES "auth"."users"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."chat_mensagens"
    ADD CONSTRAINT "chat_mensagens_de_fkey" FOREIGN KEY ("de") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."chat_mensagens"
    ADD CONSTRAINT "chat_mensagens_para_fkey" FOREIGN KEY ("para") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."cliente_notas"
    ADD CONSTRAINT "cliente_notas_autor_id_fkey" FOREIGN KEY ("autor_id") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."cliente_notas"
    ADD CONSTRAINT "cliente_notas_cliente_id_fkey" FOREIGN KEY ("cliente_id") REFERENCES "public"."clientes"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."cliente_notas"
    ADD CONSTRAINT "cliente_notas_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."clientes"
    ADD CONSTRAINT "clientes_id_fkey" FOREIGN KEY ("id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."codigos_email"
    ADD CONSTRAINT "codigos_email_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."codigos_reserva"
    ADD CONSTRAINT "codigos_reserva_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."comprovativos_terreno"
    ADD CONSTRAINT "comprovativos_terreno_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id");



ALTER TABLE ONLY "public"."comprovativos_terreno"
    ADD CONSTRAINT "comprovativos_terreno_encomenda_id_fkey" FOREIGN KEY ("encomenda_id") REFERENCES "public"."encomendas"("id");



ALTER TABLE ONLY "public"."comprovativos_terreno_fotos"
    ADD CONSTRAINT "comprovativos_terreno_fotos_comprovativo_id_fkey" FOREIGN KEY ("comprovativo_id") REFERENCES "public"."comprovativos_terreno"("id");



ALTER TABLE ONLY "public"."comprovativos_terreno"
    ADD CONSTRAINT "comprovativos_terreno_trabalho_id_fkey" FOREIGN KEY ("trabalho_id") REFERENCES "public"."trabalhos_terreno"("id");



ALTER TABLE ONLY "public"."declaracoes_carga"
    ADD CONSTRAINT "declaracoes_carga_assinatura_declarante_documento_id_fkey" FOREIGN KEY ("assinatura_declarante_documento_id") REFERENCES "public"."documentos"("id");



ALTER TABLE ONLY "public"."declaracoes_carga"
    ADD CONSTRAINT "declaracoes_carga_criado_por_fkey" FOREIGN KEY ("criado_por") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."declaracoes_carga"
    ADD CONSTRAINT "declaracoes_carga_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."declaracoes_carga"
    ADD CONSTRAINT "declaracoes_carga_encomenda_id_fkey" FOREIGN KEY ("encomenda_id") REFERENCES "public"."encomendas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."dispositivos_confiaveis"
    ADD CONSTRAINT "dispositivos_confiaveis_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."documentos"
    ADD CONSTRAINT "documentos_cliente_id_fkey" FOREIGN KEY ("cliente_id") REFERENCES "public"."clientes"("id");



ALTER TABLE ONLY "public"."documentos_emitidos"
    ADD CONSTRAINT "documentos_emitidos_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id");



ALTER TABLE ONLY "public"."documentos_emitidos"
    ADD CONSTRAINT "documentos_emitidos_encomenda_id_fkey" FOREIGN KEY ("encomenda_id") REFERENCES "public"."encomendas"("id");



ALTER TABLE ONLY "public"."documentos_emitidos"
    ADD CONSTRAINT "documentos_emitidos_pagamento_id_fkey" FOREIGN KEY ("pagamento_id") REFERENCES "public"."pagamentos"("id");



ALTER TABLE ONLY "public"."documentos_emitidos"
    ADD CONSTRAINT "documentos_emitidos_substitui_id_fkey" FOREIGN KEY ("substitui_id") REFERENCES "public"."documentos_emitidos"("id");



ALTER TABLE ONLY "public"."documentos"
    ADD CONSTRAINT "documentos_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id");



ALTER TABLE ONLY "public"."documentos"
    ADD CONSTRAINT "documentos_encomenda_id_fkey" FOREIGN KEY ("encomenda_id") REFERENCES "public"."encomendas"("id");



ALTER TABLE ONLY "public"."documentos"
    ADD CONSTRAINT "documentos_enviado_por_fkey" FOREIGN KEY ("enviado_por") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."documentos_eventos"
    ADD CONSTRAINT "documentos_eventos_documento_id_fkey" FOREIGN KEY ("documento_id") REFERENCES "public"."documentos_emitidos"("id");



ALTER TABLE ONLY "public"."documentos_numeracao"
    ADD CONSTRAINT "documentos_numeracao_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id");



ALTER TABLE ONLY "public"."documentos"
    ADD CONSTRAINT "documentos_substitui_id_fkey" FOREIGN KEY ("substitui_id") REFERENCES "public"."documentos"("id");



ALTER TABLE ONLY "public"."email_atribuicoes"
    ADD CONSTRAINT "email_atribuicoes_atribuido_a_fkey" FOREIGN KEY ("atribuido_a") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."email_atribuicoes"
    ADD CONSTRAINT "email_atribuicoes_atribuido_por_fkey" FOREIGN KEY ("atribuido_por") REFERENCES "auth"."users"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."email_atribuicoes"
    ADD CONSTRAINT "email_atribuicoes_caixa_id_fkey" FOREIGN KEY ("caixa_id") REFERENCES "public"."caixas_email"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."emails_fila"
    ADD CONSTRAINT "emails_fila_notificacao_id_fkey" FOREIGN KEY ("notificacao_id") REFERENCES "public"."notificacoes"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."empresa_pagamentos_config"
    ADD CONSTRAINT "empresa_pagamentos_config_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."empresa_segredos"
    ADD CONSTRAINT "empresa_segredos_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."empresas"
    ADD CONSTRAINT "empresas_aprovada_por_fkey" FOREIGN KEY ("aprovada_por") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."empresas_marca"
    ADD CONSTRAINT "empresas_marca_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id");



ALTER TABLE ONLY "public"."encomenda_declaracoes"
    ADD CONSTRAINT "encomenda_declaracoes_atualizado_por_fkey" FOREIGN KEY ("atualizado_por") REFERENCES "auth"."users"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."encomenda_declaracoes"
    ADD CONSTRAINT "encomenda_declaracoes_encomenda_id_fkey" FOREIGN KEY ("encomenda_id") REFERENCES "public"."encomendas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."encomenda_historico"
    ADD CONSTRAINT "encomenda_historico_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id");



ALTER TABLE ONLY "public"."encomenda_historico"
    ADD CONSTRAINT "encomenda_historico_encomenda_id_fkey" FOREIGN KEY ("encomenda_id") REFERENCES "public"."encomendas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."encomenda_historico"
    ADD CONSTRAINT "encomenda_historico_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."encomendas"
    ADD CONSTRAINT "encomendas_assinatura_fk" FOREIGN KEY ("assinatura_documento_id") REFERENCES "public"."documentos"("id");



ALTER TABLE ONLY "public"."encomendas"
    ADD CONSTRAINT "encomendas_cliente_id_fkey" FOREIGN KEY ("cliente_id") REFERENCES "public"."clientes"("id");



ALTER TABLE ONLY "public"."encomendas"
    ADD CONSTRAINT "encomendas_criado_por_fkey" FOREIGN KEY ("criado_por") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."encomendas_diretas_anexos"
    ADD CONSTRAINT "encomendas_diretas_anexos_documento_id_fkey" FOREIGN KEY ("documento_id") REFERENCES "public"."documentos"("id");



ALTER TABLE ONLY "public"."encomendas_diretas_anexos"
    ADD CONSTRAINT "encomendas_diretas_anexos_encomenda_id_fkey" FOREIGN KEY ("encomenda_id") REFERENCES "public"."encomendas_diretas"("id");



ALTER TABLE ONLY "public"."encomendas_diretas"
    ADD CONSTRAINT "encomendas_diretas_cliente_id_fkey" FOREIGN KEY ("cliente_id") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."encomendas_diretas"
    ADD CONSTRAINT "encomendas_diretas_documento_id_fkey" FOREIGN KEY ("documento_id") REFERENCES "public"."documentos"("id");



ALTER TABLE ONLY "public"."encomendas_diretas"
    ADD CONSTRAINT "encomendas_diretas_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id");



ALTER TABLE ONLY "public"."encomendas_diretas_historico"
    ADD CONSTRAINT "encomendas_diretas_historico_encomenda_id_fkey" FOREIGN KEY ("encomenda_id") REFERENCES "public"."encomendas_diretas"("id");



ALTER TABLE ONLY "public"."encomendas"
    ADD CONSTRAINT "encomendas_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id");



ALTER TABLE ONLY "public"."encomendas_origem_local"
    ADD CONSTRAINT "encomendas_origem_local_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id");



ALTER TABLE ONLY "public"."encomendas_origem_local"
    ADD CONSTRAINT "encomendas_origem_local_encomenda_id_fkey" FOREIGN KEY ("encomenda_id") REFERENCES "public"."encomendas"("id");



ALTER TABLE ONLY "public"."encomendas"
    ADD CONSTRAINT "encomendas_proposta_id_fkey" FOREIGN KEY ("proposta_id") REFERENCES "public"."propostas"("id");



ALTER TABLE ONLY "public"."encomendas"
    ADD CONSTRAINT "encomendas_simulacao_id_fkey" FOREIGN KEY ("simulacao_id") REFERENCES "public"."simulacoes"("id");



ALTER TABLE ONLY "public"."entregas"
    ADD CONSTRAINT "entregas_assinatura_documento_id_fkey" FOREIGN KEY ("assinatura_documento_id") REFERENCES "public"."documentos"("id");



ALTER TABLE ONLY "public"."entregas"
    ADD CONSTRAINT "entregas_encomenda_id_fkey" FOREIGN KEY ("encomenda_id") REFERENCES "public"."encomendas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."entregas"
    ADD CONSTRAINT "entregas_entregue_por_fkey" FOREIGN KEY ("entregue_por") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."eventos_saida"
    ADD CONSTRAINT "eventos_saida_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id");



ALTER TABLE ONLY "public"."faturas"
    ADD CONSTRAINT "faturas_documento_id_fkey" FOREIGN KEY ("documento_id") REFERENCES "public"."documentos"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."faturas"
    ADD CONSTRAINT "faturas_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."faturas"
    ADD CONSTRAINT "faturas_encomenda_id_fkey" FOREIGN KEY ("encomenda_id") REFERENCES "public"."encomendas"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."faturas_plataforma"
    ADD CONSTRAINT "faturas_plataforma_criado_por_fkey" FOREIGN KEY ("criado_por") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."faturas_plataforma"
    ADD CONSTRAINT "faturas_plataforma_documento_id_fkey" FOREIGN KEY ("documento_id") REFERENCES "public"."documentos"("id");



ALTER TABLE ONLY "public"."faturas_plataforma"
    ADD CONSTRAINT "faturas_plataforma_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id");



ALTER TABLE ONLY "public"."faturas_plataforma"
    ADD CONSTRAINT "faturas_plataforma_fatura_origem_id_fkey" FOREIGN KEY ("fatura_origem_id") REFERENCES "public"."faturas_plataforma"("id");



ALTER TABLE ONLY "public"."funcionarios"
    ADD CONSTRAINT "funcionarios_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."funcionarios"
    ADD CONSTRAINT "funcionarios_id_fkey" FOREIGN KEY ("id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."integracoes_webhook"
    ADD CONSTRAINT "integracoes_webhook_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id");



ALTER TABLE ONLY "public"."manifesto_encomendas"
    ADD CONSTRAINT "manifesto_encomendas_encomenda_id_fkey" FOREIGN KEY ("encomenda_id") REFERENCES "public"."encomendas"("id");



ALTER TABLE ONLY "public"."manifesto_encomendas"
    ADD CONSTRAINT "manifesto_encomendas_manifesto_id_fkey" FOREIGN KEY ("manifesto_id") REFERENCES "public"."manifestos"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."manifestos"
    ADD CONSTRAINT "manifestos_confirmado_por_fkey" FOREIGN KEY ("confirmado_por") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."manifestos"
    ADD CONSTRAINT "manifestos_criado_por_fkey" FOREIGN KEY ("criado_por") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."manifestos"
    ADD CONSTRAINT "manifestos_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."navios_seguidos"
    ADD CONSTRAINT "navios_seguidos_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."notificacoes"
    ADD CONSTRAINT "notificacoes_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."notificacoes"
    ADD CONSTRAINT "notificacoes_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."ocorrencia_registos"
    ADD CONSTRAINT "ocorrencia_registos_ocorrencia_id_fkey" FOREIGN KEY ("ocorrencia_id") REFERENCES "public"."ocorrencias"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."ocorrencia_registos"
    ADD CONSTRAINT "ocorrencia_registos_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."ocorrencias"
    ADD CONSTRAINT "ocorrencias_aberta_por_fkey" FOREIGN KEY ("aberta_por") REFERENCES "auth"."users"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."ocorrencias"
    ADD CONSTRAINT "ocorrencias_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id");



ALTER TABLE ONLY "public"."ocorrencias"
    ADD CONSTRAINT "ocorrencias_encomenda_id_fkey" FOREIGN KEY ("encomenda_id") REFERENCES "public"."encomendas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."ocorrencias"
    ADD CONSTRAINT "ocorrencias_responsavel_id_fkey" FOREIGN KEY ("responsavel_id") REFERENCES "auth"."users"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."pagamentos"
    ADD CONSTRAINT "pagamentos_cliente_id_fkey" FOREIGN KEY ("cliente_id") REFERENCES "public"."clientes"("id");



ALTER TABLE ONLY "public"."pagamentos"
    ADD CONSTRAINT "pagamentos_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id");



ALTER TABLE ONLY "public"."pagamentos"
    ADD CONSTRAINT "pagamentos_encomenda_id_fkey" FOREIGN KEY ("encomenda_id") REFERENCES "public"."encomendas"("id");



ALTER TABLE ONLY "public"."pagamentos"
    ADD CONSTRAINT "pagamentos_reconciliado_por_fkey" FOREIGN KEY ("reconciliado_por") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."pagamentos"
    ADD CONSTRAINT "pagamentos_registado_por_fkey" FOREIGN KEY ("registado_por") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."pedidos_cliente"
    ADD CONSTRAINT "pedidos_cliente_cliente_id_fkey" FOREIGN KEY ("cliente_id") REFERENCES "public"."clientes"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."pedidos_cliente"
    ADD CONSTRAINT "pedidos_cliente_tratado_por_fkey" FOREIGN KEY ("tratado_por") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."pedidos_pagamento"
    ADD CONSTRAINT "pedidos_pagamento_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."pedidos_pagamento"
    ADD CONSTRAINT "pedidos_pagamento_encomenda_id_fkey" FOREIGN KEY ("encomenda_id") REFERENCES "public"."encomendas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."pedidos_pagamento"
    ADD CONSTRAINT "pedidos_pagamento_pagamento_id_fkey" FOREIGN KEY ("pagamento_id") REFERENCES "public"."pagamentos"("id");



ALTER TABLE ONLY "public"."precos_autorizacoes"
    ADD CONSTRAINT "precos_autorizacoes_autorizado_por_fkey" FOREIGN KEY ("autorizado_por") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."precos_autorizacoes"
    ADD CONSTRAINT "precos_autorizacoes_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."precos_autorizacoes"
    ADD CONSTRAINT "precos_autorizacoes_simulacao_id_fkey" FOREIGN KEY ("simulacao_id") REFERENCES "public"."simulacoes"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."prestador_classificacao"
    ADD CONSTRAINT "prestador_classificacao_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."propostas"
    ADD CONSTRAINT "propostas_criado_por_fkey" FOREIGN KEY ("criado_por") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."propostas"
    ADD CONSTRAINT "propostas_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id");



ALTER TABLE ONLY "public"."propostas"
    ADD CONSTRAINT "propostas_simulacao_id_fkey" FOREIGN KEY ("simulacao_id") REFERENCES "public"."simulacoes"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."propostas"
    ADD CONSTRAINT "propostas_tarifa_id_fkey" FOREIGN KEY ("tarifa_id") REFERENCES "public"."tarifas"("id");



ALTER TABLE ONLY "public"."recibos_armazem"
    ADD CONSTRAINT "recibos_armazem_armazem_id_fkey" FOREIGN KEY ("armazem_id") REFERENCES "public"."armazens"("id");



ALTER TABLE ONLY "public"."recibos_armazem"
    ADD CONSTRAINT "recibos_armazem_confirmado_por_fkey" FOREIGN KEY ("confirmado_por") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."recibos_armazem"
    ADD CONSTRAINT "recibos_armazem_encomenda_id_fkey" FOREIGN KEY ("encomenda_id") REFERENCES "public"."encomendas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."regras_comissao"
    ADD CONSTRAINT "regras_comissao_criado_por_fkey" FOREIGN KEY ("criado_por") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."regras_comissao"
    ADD CONSTRAINT "regras_comissao_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."regras_conformidade"
    ADD CONSTRAINT "regras_conformidade_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."regras_financeiras"
    ADD CONSTRAINT "regras_financeiras_criado_por_fkey" FOREIGN KEY ("criado_por") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."regras_financeiras"
    ADD CONSTRAINT "regras_financeiras_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."seguimento_simulacoes"
    ADD CONSTRAINT "seguimento_simulacoes_simulacao_id_fkey" FOREIGN KEY ("simulacao_id") REFERENCES "public"."simulacoes"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."seguimento_simulacoes"
    ADD CONSTRAINT "seguimento_simulacoes_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."sessoes_empresa"
    ADD CONSTRAINT "sessoes_empresa_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."sessoes_empresa"
    ADD CONSTRAINT "sessoes_empresa_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."sessoes_reserva"
    ADD CONSTRAINT "sessoes_reserva_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."simulacoes"
    ADD CONSTRAINT "simulacoes_cliente_id_fkey" FOREIGN KEY ("cliente_id") REFERENCES "public"."clientes"("id");



ALTER TABLE ONLY "public"."simulacoes"
    ADD CONSTRAINT "simulacoes_empresa_destinatario_id_fkey" FOREIGN KEY ("empresa_destinatario_id") REFERENCES "public"."empresas"("id");



ALTER TABLE ONLY "public"."simulacoes"
    ADD CONSTRAINT "simulacoes_tarifa_estimada_id_fkey" FOREIGN KEY ("tarifa_estimada_id") REFERENCES "public"."tarifas"("id");



ALTER TABLE ONLY "public"."site_publicacoes"
    ADD CONSTRAINT "site_publicacoes_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."subscricoes"
    ADD CONSTRAINT "subscricoes_confirmado_por_fkey" FOREIGN KEY ("confirmado_por") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."subscricoes"
    ADD CONSTRAINT "subscricoes_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."subscricoes"
    ADD CONSTRAINT "subscricoes_plano_id_fkey" FOREIGN KEY ("plano_id") REFERENCES "public"."planos"("id");



ALTER TABLE ONLY "public"."tarifa_suplementos"
    ADD CONSTRAINT "tarifa_suplementos_criado_por_fkey" FOREIGN KEY ("criado_por") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."tarifa_suplementos"
    ADD CONSTRAINT "tarifa_suplementos_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tarifas"
    ADD CONSTRAINT "tarifas_criado_por_fkey" FOREIGN KEY ("criado_por") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."tarifas"
    ADD CONSTRAINT "tarifas_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tarifas_gerais"
    ADD CONSTRAINT "tarifas_gerais_criado_por_fkey" FOREIGN KEY ("criado_por") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."tarifas_gerais"
    ADD CONSTRAINT "tarifas_gerais_tarifa_pai_id_fkey" FOREIGN KEY ("tarifa_pai_id") REFERENCES "public"."tarifas_gerais"("id");



ALTER TABLE ONLY "public"."tarifas"
    ADD CONSTRAINT "tarifas_tarifa_pai_id_fkey" FOREIGN KEY ("tarifa_pai_id") REFERENCES "public"."tarifas"("id");



ALTER TABLE ONLY "public"."tarifas_veiculos"
    ADD CONSTRAINT "tarifas_veiculos_criado_por_fkey" FOREIGN KEY ("criado_por") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."tarifas_veiculos"
    ADD CONSTRAINT "tarifas_veiculos_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tarifas_viaturas"
    ADD CONSTRAINT "tarifas_viaturas_criado_por_fkey" FOREIGN KEY ("criado_por") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."tarifas_viaturas"
    ADD CONSTRAINT "tarifas_viaturas_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tarifas_viaturas"
    ADD CONSTRAINT "tarifas_viaturas_tarifa_pai_id_fkey" FOREIGN KEY ("tarifa_pai_id") REFERENCES "public"."tarifas_viaturas"("id");



ALTER TABLE ONLY "public"."ticket_mensagens"
    ADD CONSTRAINT "ticket_mensagens_autor_id_fkey" FOREIGN KEY ("autor_id") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."ticket_mensagens"
    ADD CONSTRAINT "ticket_mensagens_ticket_id_fkey" FOREIGN KEY ("ticket_id") REFERENCES "public"."tickets"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tickets"
    ADD CONSTRAINT "tickets_cliente_id_fkey" FOREIGN KEY ("cliente_id") REFERENCES "public"."clientes"("id");



ALTER TABLE ONLY "public"."tickets"
    ADD CONSTRAINT "tickets_criado_por_fkey" FOREIGN KEY ("criado_por") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."tickets"
    ADD CONSTRAINT "tickets_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id");



ALTER TABLE ONLY "public"."tickets"
    ADD CONSTRAINT "tickets_encomenda_id_fkey" FOREIGN KEY ("encomenda_id") REFERENCES "public"."encomendas"("id");



ALTER TABLE ONLY "public"."trabalhos_seguimento"
    ADD CONSTRAINT "trabalhos_seguimento_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id");



ALTER TABLE ONLY "public"."trabalhos_seguimento"
    ADD CONSTRAINT "trabalhos_seguimento_encomenda_id_fkey" FOREIGN KEY ("encomenda_id") REFERENCES "public"."encomendas"("id");



ALTER TABLE ONLY "public"."trabalhos_seguimento"
    ADD CONSTRAINT "trabalhos_seguimento_trabalho_id_fkey" FOREIGN KEY ("trabalho_id") REFERENCES "public"."trabalhos_terreno"("id");



ALTER TABLE ONLY "public"."trabalhos_terreno"
    ADD CONSTRAINT "trabalhos_terreno_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."trabalhos_terreno"
    ADD CONSTRAINT "trabalhos_terreno_encomenda_id_fkey" FOREIGN KEY ("encomenda_id") REFERENCES "public"."encomendas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."trabalhos_terreno"
    ADD CONSTRAINT "trabalhos_terreno_operador_id_fkey" FOREIGN KEY ("operador_id") REFERENCES "public"."funcionarios"("id");



ALTER TABLE ONLY "public"."trabalhos_terreno"
    ADD CONSTRAINT "trabalhos_terreno_veiculo_id_fkey" FOREIGN KEY ("veiculo_id") REFERENCES "public"."veiculos"("id");



ALTER TABLE ONLY "public"."veiculos"
    ADD CONSTRAINT "veiculos_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."viagens_elolog"
    ADD CONSTRAINT "viagens_elolog_criado_por_fkey" FOREIGN KEY ("criado_por") REFERENCES "auth"."users"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."viagens_maritimas"
    ADD CONSTRAINT "viagens_maritimas_criado_por_fkey" FOREIGN KEY ("criado_por") REFERENCES "auth"."users"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."viagens_maritimas"
    ADD CONSTRAINT "viagens_maritimas_empresa_id_fkey" FOREIGN KEY ("empresa_id") REFERENCES "public"."empresas"("id") ON DELETE CASCADE;



ALTER TABLE "private"."plataforma_config" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "private"."politicas_copia_v136" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."acessos_temporarios" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "admin_plataforma_le" ON "public"."administradores_plataforma" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."armazens" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."auditoria" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."cliente_notas" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."clientes" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."declaracoes_carga" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."documentos" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."empresas" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."encomenda_historico" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."encomenda_transicoes" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."encomendas" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."entregas" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."faturas_plataforma" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."funcionarios" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."manifesto_encomendas" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."manifestos" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."notificacoes" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."pagamentos" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."pedidos_cliente" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."planos" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."propostas" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."recibos_armazem" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."regras_comissao" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."regras_conformidade" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."regras_financeiras" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."simulacoes" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."subscricoes" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."tarifas" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."ticket_mensagens" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."tickets" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."trabalhos_terreno" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "admin_plataforma_le" ON "public"."veiculos" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



ALTER TABLE "public"."administradores_plataforma" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."armazens" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "armazens_gerir" ON "public"."armazens" TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'armazem'::"text"]))) WITH CHECK (("empresa_id" = "private"."minha_empresa"()));



CREATE POLICY "armazens_ver" ON "public"."armazens" FOR SELECT TO "authenticated" USING (("empresa_id" = "private"."minha_empresa"()));



ALTER TABLE "public"."auditoria" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "auditoria_empresa" ON "public"."auditoria" FOR SELECT TO "authenticated" USING ((("empresa_id" IS NOT NULL) AND ("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text"])));



CREATE POLICY "aval_admin" ON "public"."avaliacoes_prestador" FOR UPDATE TO "authenticated" USING ("private"."e_admin_plataforma"()) WITH CHECK ("private"."e_admin_plataforma"());



CREATE POLICY "aval_ver" ON "public"."avaliacoes_prestador" FOR SELECT TO "authenticated" USING ((("cliente_id" = ( SELECT "auth"."uid"() AS "uid")) OR ("empresa_id" = "private"."minha_empresa"()) OR "private"."e_admin_plataforma"()));



ALTER TABLE "public"."avaliacoes_prestador" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."caixas_email" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."caixas_email_acesso" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."chat_grupo_membros" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."chat_grupo_mensagens" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."chat_grupos" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."chat_mensagens" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "class_admin" ON "public"."prestador_classificacao" TO "authenticated" USING ("private"."e_admin_plataforma"()) WITH CHECK ("private"."e_admin_plataforma"());



ALTER TABLE "public"."cliente_notas" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "cliente_notas_empresa" ON "public"."cliente_notas" TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text", 'financeiro'::"text"]) AND ( SELECT "private"."area_ativa"('cli'::"text") AS "area_ativa"))) WITH CHECK ((("empresa_id" = "private"."minha_empresa"()) AND ("autor_id" = ( SELECT "auth"."uid"() AS "uid")) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text", 'financeiro'::"text"]) AND ( SELECT "private"."area_ativa"('cli'::"text") AS "area_ativa")));



ALTER TABLE "public"."clientes" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "clientes_admin_upd" ON "public"."clientes" FOR UPDATE TO "authenticated" USING ("private"."e_admin_plataforma"()) WITH CHECK ("private"."e_admin_plataforma"());



CREATE POLICY "clientes_criar" ON "public"."clientes" FOR INSERT TO "authenticated" WITH CHECK (("id" = ( SELECT "auth"."uid"() AS "uid")));



CREATE POLICY "clientes_so_clientes" ON "public"."clientes" AS RESTRICTIVE FOR INSERT TO "authenticated" WITH CHECK (((NOT (EXISTS ( SELECT 1
   FROM "public"."administradores_plataforma" "a"
  WHERE ("a"."user_id" = ( SELECT "auth"."uid"() AS "uid"))))) AND (NOT (EXISTS ( SELECT 1
   FROM "public"."funcionarios" "f"
  WHERE ("f"."id" = ( SELECT "auth"."uid"() AS "uid")))))));



CREATE POLICY "clientes_ver" ON "public"."clientes" FOR SELECT TO "authenticated" USING ((("id" = ( SELECT "auth"."uid"() AS "uid")) OR ("private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text", 'armazem'::"text", 'financeiro'::"text"]) AND "private"."cliente_visivel"("id"))));



ALTER TABLE "public"."codigos_email" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."codigos_reserva" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "comissoes_admin" ON "public"."regras_comissao" TO "authenticated" USING ("private"."e_admin_plataforma"()) WITH CHECK ("private"."e_admin_plataforma"());



CREATE POLICY "comissoes_empresa" ON "public"."regras_comissao" FOR SELECT TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'financeiro'::"text"]) AND ( SELECT "private"."area_ativa"('fin'::"text") AS "area_ativa")));



CREATE POLICY "comprovativos_fotos_ver" ON "public"."comprovativos_terreno_fotos" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."comprovativos_terreno" "c"
  WHERE (("c"."id" = "comprovativos_terreno_fotos"."comprovativo_id") AND "private"."comprovativo_visivel"("c".*)))));



ALTER TABLE "public"."comprovativos_terreno" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."comprovativos_terreno_fotos" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "comprovativos_ver" ON "public"."comprovativos_terreno" FOR SELECT TO "authenticated" USING ("private"."comprovativo_visivel"("comprovativos_terreno".*));



CREATE POLICY "conformidade_admin" ON "public"."regras_conformidade" TO "authenticated" USING ("private"."e_admin_plataforma"()) WITH CHECK ("private"."e_admin_plataforma"());



CREATE POLICY "conformidade_ver" ON "public"."regras_conformidade" FOR SELECT TO "authenticated" USING ((("private"."minha_empresa"() IS NOT NULL) AND (("empresa_id" IS NULL) OR ("empresa_id" = "private"."minha_empresa"()))));



ALTER TABLE "public"."contadores" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "decl_gerir" ON "public"."declaracoes_carga" TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text", 'armazem'::"text"]))) WITH CHECK (("empresa_id" = "private"."minha_empresa"()));



CREATE POLICY "decl_ver" ON "public"."declaracoes_carga" FOR SELECT TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text", 'armazem'::"text", 'financeiro'::"text"])));



ALTER TABLE "public"."declaracoes_carga" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."dispositivos_confiaveis" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "docs_cliente_criar" ON "public"."documentos" FOR INSERT TO "authenticated" WITH CHECK ((("cliente_id" = ( SELECT "auth"."uid"() AS "uid")) AND ("empresa_id" IS NULL) AND ("enviado_por" = ( SELECT "auth"."uid"() AS "uid")) AND (("encomenda_id" IS NULL) OR (EXISTS ( SELECT 1
   FROM "public"."encomendas" "en"
  WHERE (("en"."id" = "documentos"."encomenda_id") AND ("en"."cliente_id" = ( SELECT "auth"."uid"() AS "uid"))))))));



CREATE POLICY "docs_cliente_ver" ON "public"."documentos" FOR SELECT TO "authenticated" USING ((("cliente_id" = ( SELECT "auth"."uid"() AS "uid")) OR (("visibilidade" = 'cliente'::"text") AND (EXISTS ( SELECT 1
   FROM "public"."encomendas" "en"
  WHERE (("en"."id" = "documentos"."encomenda_id") AND ("en"."cliente_id" = ( SELECT "auth"."uid"() AS "uid"))))))));



CREATE POLICY "docs_empresa_criar" ON "public"."documentos" FOR INSERT TO "authenticated" WITH CHECK ((("empresa_id" = "private"."minha_empresa"()) AND ("enviado_por" = ( SELECT "auth"."uid"() AS "uid"))));



CREATE POLICY "docs_empresa_ver" ON "public"."documentos" FOR SELECT TO "authenticated" USING (("empresa_id" = "private"."minha_empresa"()));



CREATE POLICY "docs_empresa_ver_cliente" ON "public"."documentos" FOR SELECT TO "authenticated" USING ((("encomenda_id" IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM "public"."encomendas" "en"
  WHERE (("en"."id" = "documentos"."encomenda_id") AND ("en"."empresa_id" = "private"."minha_empresa"()))))));



CREATE POLICY "docs_encomenda_direta_anexos_prestador" ON "public"."documentos" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM ("public"."encomendas_diretas_anexos" "a"
     JOIN "public"."encomendas_diretas" "e" ON (("e"."id" = "a"."encomenda_id")))
  WHERE (("a"."documento_id" = "documentos"."id") AND ("e"."empresa_id" = "private"."minha_empresa"()) AND ("e"."estado" = ANY (ARRAY['enviada_prestador'::"text", 'em_analise_prestador'::"text", 'aceite'::"text", 'recusada'::"text"]))))));



CREATE POLICY "docs_encomenda_direta_prestador" ON "public"."documentos" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."encomendas_diretas" "e"
  WHERE (("e"."documento_id" = "documentos"."id") AND ("e"."empresa_id" = "private"."minha_empresa"()) AND ("e"."estado" = ANY (ARRAY['enviada_prestador'::"text", 'em_analise_prestador'::"text", 'aceite'::"text", 'recusada'::"text"]))))));



ALTER TABLE "public"."documentos" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."documentos_emitidos" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "documentos_emitidos_ver" ON "public"."documentos_emitidos" FOR SELECT TO "authenticated" USING ("private"."documento_visivel"("documentos_emitidos".*));



ALTER TABLE "public"."documentos_eventos" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "documentos_eventos_ver" ON "public"."documentos_eventos" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."documentos_emitidos" "d"
  WHERE (("d"."id" = "documentos_eventos"."documento_id") AND "private"."documento_visivel"("d".*)))));



ALTER TABLE "public"."documentos_numeracao" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "documentos_so_verificados" ON "public"."documentos" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (("verificado" OR ("enviado_por" = ( SELECT "auth"."uid"() AS "uid"))));



CREATE POLICY "ed_ver" ON "public"."encomendas_diretas" FOR SELECT TO "authenticated" USING ("private"."ed_visivel"("encomendas_diretas".*));



CREATE POLICY "eda_ver" ON "public"."encomendas_diretas_anexos" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."encomendas_diretas" "e"
  WHERE (("e"."id" = "encomendas_diretas_anexos"."encomenda_id") AND "private"."ed_visivel"("e".*)))));



CREATE POLICY "edh_ver" ON "public"."encomendas_diretas_historico" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."encomendas_diretas" "e"
  WHERE (("e"."id" = "encomendas_diretas_historico"."encomenda_id") AND "private"."ed_visivel"("e".*)))));



ALTER TABLE "public"."email_atribuicoes" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."emails_fila" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."empresa_pagamentos_config" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."empresa_segredos" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."empresas" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "empresas_editar" ON "public"."empresas" FOR UPDATE TO "authenticated" USING ((("id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text"]))) WITH CHECK (("id" = "private"."minha_empresa"()));



ALTER TABLE "public"."empresas_marca" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "empresas_propria" ON "public"."empresas" FOR SELECT TO "authenticated" USING (("id" = "private"."minha_empresa"()));



CREATE POLICY "enc_cliente_ver" ON "public"."encomendas" FOR SELECT TO "authenticated" USING (("cliente_id" = ( SELECT "auth"."uid"() AS "uid")));



CREATE POLICY "enc_empresa_criar" ON "public"."encomendas" FOR INSERT TO "authenticated" WITH CHECK ((("empresa_id" = "private"."minha_empresa"()) AND ("criado_por" = ( SELECT "auth"."uid"() AS "uid")) AND (("private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text"]) AND ("estado" = 'aprovacao'::"public"."estado_encomenda") AND (NOT "criada_no_terreno")) OR ("private"."papel_em"(ARRAY['operador_terreno'::"text", 'operador'::"text", 'admin_empresa'::"text"]) AND "criada_no_terreno" AND ("estado" = 'recolha'::"public"."estado_encomenda")))));



CREATE POLICY "enc_empresa_editar" ON "public"."encomendas" FOR UPDATE TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text", 'operador_terreno'::"text"]))) WITH CHECK (("empresa_id" = "private"."minha_empresa"()));



CREATE POLICY "enc_empresa_ver" ON "public"."encomendas" FOR SELECT TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND (("private"."meu_papel"() <> 'operador_terreno'::"public"."papel_funcionario") OR ("criado_por" = ( SELECT "auth"."uid"() AS "uid")) OR (EXISTS ( SELECT 1
   FROM "public"."trabalhos_terreno" "tt"
  WHERE (("tt"."encomenda_id" = "encomendas"."id") AND ("tt"."operador_id" = ( SELECT "auth"."uid"() AS "uid"))))))));



CREATE POLICY "enc_historico_ver" ON "public"."encomenda_historico" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."encomendas" "en"
  WHERE ("en"."id" = "encomenda_historico"."encomenda_id"))));



ALTER TABLE "public"."encomenda_declaracoes" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."encomenda_historico" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."encomenda_transicoes" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."encomendas" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."encomendas_diretas" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."encomendas_diretas_anexos" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."encomendas_diretas_historico" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."encomendas_origem_local" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."entregas" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "entregas_gerir" ON "public"."entregas" TO "authenticated" USING (("private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text", 'operador_terreno'::"text"]) AND (EXISTS ( SELECT 1
   FROM "public"."encomendas" "en"
  WHERE (("en"."id" = "entregas"."encomenda_id") AND ("en"."empresa_id" = "private"."minha_empresa"())))))) WITH CHECK (("private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text", 'operador_terreno'::"text"]) AND (EXISTS ( SELECT 1
   FROM "public"."encomendas" "en"
  WHERE (("en"."id" = "entregas"."encomenda_id") AND ("en"."empresa_id" = "private"."minha_empresa"()))))));



CREATE POLICY "entregas_ver" ON "public"."entregas" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."encomendas" "en"
  WHERE ("en"."id" = "entregas"."encomenda_id"))));



ALTER TABLE "public"."eventos_saida" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "eventos_saida_ver" ON "public"."eventos_saida" FOR SELECT TO "authenticated" USING (("private"."e_admin_plataforma"() OR (("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text"]))));



ALTER TABLE "public"."faturas" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "faturas_admin" ON "public"."faturas_plataforma" TO "authenticated" USING ("private"."e_admin_plataforma"()) WITH CHECK ("private"."e_admin_plataforma"());



CREATE POLICY "faturas_admin_ver" ON "public"."faturas" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "faturas_cliente_ver" ON "public"."faturas" FOR SELECT TO "authenticated" USING (("cliente_id" = ( SELECT "auth"."uid"() AS "uid")));



CREATE POLICY "faturas_empresa" ON "public"."faturas_plataforma" FOR SELECT TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'financeiro'::"text"]) AND ( SELECT "private"."area_ativa"('fin'::"text") AS "area_ativa")));



CREATE POLICY "faturas_empresa_ver" ON "public"."faturas" FOR SELECT TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'financeiro'::"text", 'operador'::"text"]) AND ( SELECT "private"."area_ativa"('fin'::"text") AS "area_ativa")));



ALTER TABLE "public"."faturas_plataforma" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."funcionarios" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "funcionarios_gerir" ON "public"."funcionarios" FOR UPDATE TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text"]))) WITH CHECK (("empresa_id" = "private"."minha_empresa"()));



CREATE POLICY "funcionarios_ver" ON "public"."funcionarios" FOR SELECT TO "authenticated" USING ((("id" = ( SELECT "auth"."uid"() AS "uid")) OR (("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text"]))));



ALTER TABLE "public"."here_uso" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."integracoes_webhook" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "manif_enc_gerir" ON "public"."manifesto_encomendas" TO "authenticated" USING (("private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text", 'armazem'::"text"]) AND (EXISTS ( SELECT 1
   FROM "public"."manifestos" "m"
  WHERE (("m"."id" = "manifesto_encomendas"."manifesto_id") AND ("m"."empresa_id" = "private"."minha_empresa"())))))) WITH CHECK (("private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text", 'armazem'::"text"]) AND (EXISTS ( SELECT 1
   FROM "public"."manifestos" "m"
  WHERE (("m"."id" = "manifesto_encomendas"."manifesto_id") AND ("m"."empresa_id" = "private"."minha_empresa"()))))));



CREATE POLICY "manif_enc_ver" ON "public"."manifesto_encomendas" FOR SELECT TO "authenticated" USING (((EXISTS ( SELECT 1
   FROM "public"."manifestos" "m"
  WHERE (("m"."id" = "manifesto_encomendas"."manifesto_id") AND ("m"."empresa_id" = "private"."minha_empresa"())))) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text", 'armazem'::"text", 'financeiro'::"text"])));



CREATE POLICY "manif_gerir" ON "public"."manifestos" TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text", 'armazem'::"text"]))) WITH CHECK (("empresa_id" = "private"."minha_empresa"()));



CREATE POLICY "manif_ver" ON "public"."manifestos" FOR SELECT TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text", 'armazem'::"text", 'financeiro'::"text"])));



ALTER TABLE "public"."manifesto_encomendas" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."manifestos" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."navios_posicoes" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "navios_posicoes_ver" ON "public"."navios_posicoes" FOR SELECT TO "authenticated" USING (("private"."e_admin_plataforma"() OR (EXISTS ( SELECT 1
   FROM "public"."navios_seguidos" "s"
  WHERE (("s"."mmsi" = "navios_posicoes"."mmsi") AND ("s"."empresa_id" = "private"."minha_empresa"()))))));



ALTER TABLE "public"."navios_rota" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."navios_seguidos" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "navios_seguidos_empresa" ON "public"."navios_seguidos" TO "authenticated" USING (("empresa_id" = "private"."minha_empresa"())) WITH CHECK ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text", 'armazem'::"text"])));



CREATE POLICY "notif_admin_upd" ON "public"."notificacoes" FOR UPDATE TO "authenticated" USING (("para_plataforma" AND "private"."e_admin_plataforma"())) WITH CHECK (("para_plataforma" AND "private"."e_admin_plataforma"()));



CREATE POLICY "notif_marcar_lida" ON "public"."notificacoes" FOR UPDATE TO "authenticated" USING ((("user_id" = ( SELECT "auth"."uid"() AS "uid")) OR (("empresa_id" IS NOT NULL) AND ("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text"])))) WITH CHECK ((("user_id" = ( SELECT "auth"."uid"() AS "uid")) OR (("empresa_id" IS NOT NULL) AND ("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text"]))));



CREATE POLICY "notif_ver" ON "public"."notificacoes" FOR SELECT TO "authenticated" USING ((("user_id" = ( SELECT "auth"."uid"() AS "uid")) OR (("empresa_id" IS NOT NULL) AND ("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text"]))));



ALTER TABLE "public"."notificacoes" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."ocorrencia_registos" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."ocorrencias" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "pa_ver" ON "public"."precos_autorizacoes" FOR SELECT TO "authenticated" USING (("private"."e_admin_plataforma"() OR ("empresa_id" = "private"."minha_empresa"())));



CREATE POLICY "pag_cliente_ver" ON "public"."pagamentos" FOR SELECT TO "authenticated" USING (("cliente_id" = ( SELECT "auth"."uid"() AS "uid")));



CREATE POLICY "pag_empresa_ver" ON "public"."pagamentos" FOR SELECT TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND (("private"."papel_em"(ARRAY['admin_empresa'::"text", 'financeiro'::"text", 'operador'::"text"]) AND ( SELECT "private"."area_ativa"('fin'::"text") AS "area_ativa")) OR ("registado_por" = ( SELECT "auth"."uid"() AS "uid")))));



CREATE POLICY "pag_financeiro_criar" ON "public"."pagamentos" FOR INSERT TO "authenticated" WITH CHECK ((("empresa_id" = "private"."minha_empresa"()) AND ("registado_por" = ( SELECT "auth"."uid"() AS "uid")) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'financeiro'::"text"]) AND ( SELECT "private"."area_ativa"('fin'::"text") AS "area_ativa")));



CREATE POLICY "pag_financeiro_editar" ON "public"."pagamentos" FOR UPDATE TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'financeiro'::"text"]) AND ( SELECT "private"."area_ativa"('fin'::"text") AS "area_ativa"))) WITH CHECK (("empresa_id" = "private"."minha_empresa"()));



CREATE POLICY "pag_terreno_criar" ON "public"."pagamentos" FOR INSERT TO "authenticated" WITH CHECK ((("empresa_id" = "private"."minha_empresa"()) AND ("registado_por" = ( SELECT "auth"."uid"() AS "uid")) AND "private"."papel_em"(ARRAY['operador_terreno'::"text"]) AND "numerario_terreno" AND "private"."tem_permissao"('confirm_field_prepayment'::"text") AND ("estado" = 'pendente'::"public"."estado_pagamento") AND (NOT "reconciliado") AND (EXISTS ( SELECT 1
   FROM "public"."encomendas" "en"
  WHERE ("en"."id" = "pagamentos"."encomenda_id")))));



ALTER TABLE "public"."pagamentos" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "pedidos_admin_upd" ON "public"."pedidos_cliente" FOR UPDATE TO "authenticated" USING ("private"."e_admin_plataforma"()) WITH CHECK ("private"."e_admin_plataforma"());



CREATE POLICY "pedidos_admin_ver" ON "public"."pedidos_pagamento" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



ALTER TABLE "public"."pedidos_cliente" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "pedidos_cliente_criar" ON "public"."pedidos_cliente" FOR INSERT TO "authenticated" WITH CHECK ((("cliente_id" = ( SELECT "auth"."uid"() AS "uid")) AND ("estado" = 'pendente'::"text")));



CREATE POLICY "pedidos_cliente_ver" ON "public"."pedidos_cliente" FOR SELECT TO "authenticated" USING (("cliente_id" = ( SELECT "auth"."uid"() AS "uid")));



CREATE POLICY "pedidos_cliente_ver" ON "public"."pedidos_pagamento" FOR SELECT TO "authenticated" USING (("cliente_id" = ( SELECT "auth"."uid"() AS "uid")));



CREATE POLICY "pedidos_empresa_ver" ON "public"."pedidos_pagamento" FOR SELECT TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'financeiro'::"text", 'operador'::"text"]) AND ( SELECT "private"."area_ativa"('fin'::"text") AS "area_ativa")));



ALTER TABLE "public"."pedidos_pagamento" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."planos" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "planos_admin" ON "public"."planos" TO "authenticated" USING ("private"."e_admin_plataforma"()) WITH CHECK ("private"."e_admin_plataforma"());



CREATE POLICY "planos_ativos" ON "public"."planos" FOR SELECT TO "authenticated" USING ("ativo");



ALTER TABLE "public"."precos_autorizacoes" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."prestador_classificacao" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "prop_cliente_ver" ON "public"."propostas" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."simulacoes" "s"
  WHERE (("s"."id" = "propostas"."simulacao_id") AND ("s"."cliente_id" = ( SELECT "auth"."uid"() AS "uid"))))));



CREATE POLICY "prop_prestador_criar" ON "public"."propostas" FOR INSERT TO "authenticated" WITH CHECK ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text", 'financeiro'::"text"]) AND ( SELECT "private"."area_ativa"('prop'::"text") AS "area_ativa") AND (EXISTS ( SELECT 1
   FROM "public"."simulacoes" "s"
  WHERE (("s"."id" = "propostas"."simulacao_id") AND ("s"."empresa_destinatario_id" = "propostas"."empresa_id") AND ("s"."estado" = ANY (ARRAY['enviada'::"public"."estado_simulacao", 'respondida'::"public"."estado_simulacao"])))))));



CREATE POLICY "prop_prestador_editar" ON "public"."propostas" FOR UPDATE TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text", 'financeiro'::"text"]) AND ( SELECT "private"."area_ativa"('prop'::"text") AS "area_ativa"))) WITH CHECK (("empresa_id" = "private"."minha_empresa"()));



CREATE POLICY "prop_prestador_ver" ON "public"."propostas" FOR SELECT TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text", 'financeiro'::"text"])));



ALTER TABLE "public"."propostas" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."recibos_armazem" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "recibos_gerir" ON "public"."recibos_armazem" TO "authenticated" USING (("private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text", 'armazem'::"text"]) AND (EXISTS ( SELECT 1
   FROM "public"."encomendas" "en"
  WHERE (("en"."id" = "recibos_armazem"."encomenda_id") AND ("en"."empresa_id" = "private"."minha_empresa"())))))) WITH CHECK (("private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text", 'armazem'::"text"]) AND (EXISTS ( SELECT 1
   FROM "public"."encomendas" "en"
  WHERE (("en"."id" = "recibos_armazem"."encomenda_id") AND ("en"."empresa_id" = "private"."minha_empresa"()))))));



CREATE POLICY "recibos_ver" ON "public"."recibos_armazem" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."encomendas" "en"
  WHERE (("en"."id" = "recibos_armazem"."encomenda_id") AND ("en"."empresa_id" = "private"."minha_empresa"())))));



ALTER TABLE "public"."regras_comissao" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."regras_conformidade" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "regras_fin_empresa" ON "public"."regras_financeiras" TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'financeiro'::"text"]) AND ( SELECT "private"."area_ativa"('fin'::"text") AS "area_ativa"))) WITH CHECK ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'financeiro'::"text"]) AND ( SELECT "private"."area_ativa"('fin'::"text") AS "area_ativa")));



ALTER TABLE "public"."regras_financeiras" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."seguimento_simulacoes" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "seguimento_ver" ON "public"."trabalhos_seguimento" FOR SELECT TO "authenticated" USING (("private"."e_admin_plataforma"() OR (("empresa_id" = "private"."minha_empresa"()) AND (("private"."meu_papel"() <> 'operador_terreno'::"public"."papel_funcionario") OR ("operador_id" = ( SELECT "auth"."uid"() AS "uid"))))));



ALTER TABLE "public"."sessoes_empresa" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."sessoes_reserva" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "sim_cliente_apagar" ON "public"."simulacoes" FOR DELETE TO "authenticated" USING ((("cliente_id" = ( SELECT "auth"."uid"() AS "uid")) AND ("estado" = 'rascunho'::"public"."estado_simulacao")));



CREATE POLICY "sim_cliente_criar" ON "public"."simulacoes" FOR INSERT TO "authenticated" WITH CHECK ((("cliente_id" = ( SELECT "auth"."uid"() AS "uid")) AND ("estado" = 'rascunho'::"public"."estado_simulacao")));



CREATE POLICY "sim_cliente_editar" ON "public"."simulacoes" FOR UPDATE TO "authenticated" USING ((("cliente_id" = ( SELECT "auth"."uid"() AS "uid")) AND ("estado" = 'rascunho'::"public"."estado_simulacao"))) WITH CHECK ((("cliente_id" = ( SELECT "auth"."uid"() AS "uid")) AND ("estado" = 'rascunho'::"public"."estado_simulacao")));



CREATE POLICY "sim_cliente_ver" ON "public"."simulacoes" FOR SELECT TO "authenticated" USING (("cliente_id" = ( SELECT "auth"."uid"() AS "uid")));



CREATE POLICY "sim_prestador_ver" ON "public"."simulacoes" FOR SELECT TO "authenticated" USING ((("empresa_destinatario_id" = "private"."minha_empresa"()) AND ("estado" <> 'rascunho'::"public"."estado_simulacao") AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text", 'financeiro'::"text"])));



ALTER TABLE "public"."simulacoes" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "site_def_admin" ON "public"."site_definicoes" TO "authenticated" USING ("private"."e_admin_plataforma"()) WITH CHECK ("private"."e_admin_plataforma"());



ALTER TABLE "public"."site_definicoes" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "site_pub_admin" ON "public"."site_publicacoes" TO "authenticated" USING ("private"."e_admin_plataforma"()) WITH CHECK ("private"."e_admin_plataforma"());



ALTER TABLE "public"."site_publicacoes" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."subscricoes" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "subscricoes_admin" ON "public"."subscricoes" TO "authenticated" USING ("private"."e_admin_plataforma"()) WITH CHECK ("private"."e_admin_plataforma"());



CREATE POLICY "subscricoes_propria" ON "public"."subscricoes" FOR SELECT TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'financeiro'::"text"]) AND ( SELECT "private"."area_ativa"('fin'::"text") AS "area_ativa")));



CREATE POLICY "sup_admin" ON "public"."tarifa_suplementos" TO "authenticated" USING ("private"."e_admin_plataforma"()) WITH CHECK ("private"."e_admin_plataforma"());



CREATE POLICY "sup_empresa" ON "public"."tarifa_suplementos" TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'financeiro'::"text"]))) WITH CHECK ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'financeiro'::"text"])));



ALTER TABLE "public"."tarifa_suplementos" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."tarifas" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."tarifas_gerais" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "tarifas_gerir" ON "public"."tarifas" TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'financeiro'::"text"]))) WITH CHECK ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'financeiro'::"text"])));



ALTER TABLE "public"."tarifas_historico" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."tarifas_veiculos" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "tarifas_ver" ON "public"."tarifas" FOR SELECT TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'financeiro'::"text", 'operador'::"text"])));



CREATE POLICY "tarifas_ver_equipa" ON "public"."tarifas" FOR SELECT TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND ("estado" = 'aprovada'::"text")));



ALTER TABLE "public"."tarifas_viaturas" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."tentativas_gate" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "terreno_atribuido" ON "public"."trabalhos_terreno" FOR UPDATE TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND ("operador_id" = ( SELECT "auth"."uid"() AS "uid")))) WITH CHECK ((("empresa_id" = "private"."minha_empresa"()) AND ("operador_id" = ( SELECT "auth"."uid"() AS "uid"))));



CREATE POLICY "terreno_gerir" ON "public"."trabalhos_terreno" TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text"]))) WITH CHECK (("empresa_id" = "private"."minha_empresa"()));



CREATE POLICY "terreno_ver" ON "public"."trabalhos_terreno" FOR SELECT TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND (("private"."meu_papel"() <> 'operador_terreno'::"public"."papel_funcionario") OR ("operador_id" = ( SELECT "auth"."uid"() AS "uid")))));



CREATE POLICY "tg_admin" ON "public"."tarifas_gerais" TO "authenticated" USING ("private"."e_admin_plataforma"()) WITH CHECK ("private"."e_admin_plataforma"());



CREATE POLICY "tg_prestador_ref" ON "public"."tarifas_gerais" FOR SELECT TO "authenticated" USING ((("uso" = 'referencia'::"text") AND ("estado" = 'ativa'::"text") AND ("private"."minha_empresa"() IS NOT NULL)));



CREATE POLICY "tg_prestador_ve" ON "public"."tarifas_gerais" FOR SELECT TO "authenticated" USING ((("uso" = 'comercial'::"text") AND ("estado" = 'ativa'::"text") AND ("private"."minha_empresa"() = ANY ("prestadores"))));



CREATE POLICY "th_admin" ON "public"."tarifas_historico" FOR SELECT TO "authenticated" USING ("private"."e_admin_plataforma"());



CREATE POLICY "th_empresa" ON "public"."tarifas_historico" FOR SELECT TO "authenticated" USING ((("empresa_id" IS NOT NULL) AND ("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'financeiro'::"text"])));



ALTER TABLE "public"."ticket_mensagens" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "ticket_msg_criar" ON "public"."ticket_mensagens" FOR INSERT TO "authenticated" WITH CHECK ((("autor_id" = ( SELECT "auth"."uid"() AS "uid")) AND "private"."ve_ticket"("ticket_id")));



CREATE POLICY "ticket_msg_ver" ON "public"."ticket_mensagens" FOR SELECT TO "authenticated" USING ("private"."ve_ticket"("ticket_id"));



ALTER TABLE "public"."tickets" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "tickets_admin_upd" ON "public"."tickets" FOR UPDATE TO "authenticated" USING ("private"."e_admin_plataforma"()) WITH CHECK ("private"."e_admin_plataforma"());



CREATE POLICY "tickets_cliente_criar" ON "public"."tickets" FOR INSERT TO "authenticated" WITH CHECK ((("cliente_id" = ( SELECT "auth"."uid"() AS "uid")) AND ("criado_por" = ( SELECT "auth"."uid"() AS "uid")) AND ("origem" = ANY (ARRAY['cliente'::"public"."origem_ticket", 'reclamacao'::"public"."origem_ticket"]))));



CREATE POLICY "tickets_empresa_criar" ON "public"."tickets" FOR INSERT TO "authenticated" WITH CHECK ((("empresa_id" = "private"."minha_empresa"()) AND ("criado_por" = ( SELECT "auth"."uid"() AS "uid")) AND ("origem" = ANY (ARRAY['prestador'::"public"."origem_ticket", 'terreno'::"public"."origem_ticket"]))));



CREATE POLICY "tickets_empresa_editar" ON "public"."tickets" FOR UPDATE TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text"]))) WITH CHECK (("empresa_id" = "private"."minha_empresa"()));



CREATE POLICY "tickets_ver" ON "public"."tickets" FOR SELECT TO "authenticated" USING ((("cliente_id" = ( SELECT "auth"."uid"() AS "uid")) OR (("empresa_id" IS NOT NULL) AND ("empresa_id" = "private"."minha_empresa"()))));



ALTER TABLE "public"."trabalhos_seguimento" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."trabalhos_terreno" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "transicoes_ver" ON "public"."encomenda_transicoes" FOR SELECT TO "authenticated" USING (true);



CREATE POLICY "tv_admin" ON "public"."tarifas_veiculos" TO "authenticated" USING ("private"."e_admin_plataforma"()) WITH CHECK ("private"."e_admin_plataforma"());



CREATE POLICY "tv_empresa" ON "public"."tarifas_veiculos" TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'financeiro'::"text"]))) WITH CHECK ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'financeiro'::"text"])));



CREATE POLICY "tv_equipa_ve" ON "public"."tarifas_veiculos" FOR SELECT TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND ("estado" = 'aprovado'::"text")));



CREATE POLICY "tv_geral_ve" ON "public"."tarifas_veiculos" FOR SELECT TO "authenticated" USING ((("empresa_id" IS NULL) AND ("estado" = 'aprovado'::"text") AND ("private"."minha_empresa"() IS NOT NULL)));



CREATE POLICY "tvi_admin" ON "public"."tarifas_viaturas" TO "authenticated" USING ("private"."e_admin_plataforma"()) WITH CHECK ("private"."e_admin_plataforma"());



CREATE POLICY "tvi_empresa" ON "public"."tarifas_viaturas" TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'financeiro'::"text"]))) WITH CHECK ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'financeiro'::"text"])));



CREATE POLICY "tvi_ver" ON "public"."tarifas_viaturas" FOR SELECT TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) OR (("empresa_id" IS NULL) AND ("estado" = 'aprovada'::"text") AND ("private"."minha_empresa"() IS NOT NULL))));



ALTER TABLE "public"."veiculos" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "veiculos_gerir" ON "public"."veiculos" TO "authenticated" USING ((("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text"]))) WITH CHECK (("empresa_id" = "private"."minha_empresa"()));



CREATE POLICY "veiculos_ver" ON "public"."veiculos" FOR SELECT TO "authenticated" USING (("empresa_id" = "private"."minha_empresa"()));



ALTER TABLE "public"."viagens_elolog" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "viagens_elolog_gerir" ON "public"."viagens_elolog" TO "authenticated" USING ("private"."e_admin_plataforma"()) WITH CHECK ("private"."e_admin_plataforma"());



CREATE POLICY "viagens_elolog_ver" ON "public"."viagens_elolog" FOR SELECT TO "authenticated" USING (("publicada" OR "private"."e_admin_plataforma"()));



CREATE POLICY "viagens_gerir" ON "public"."viagens_maritimas" TO "authenticated" USING (("private"."e_admin_plataforma"() OR (("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text"])))) WITH CHECK (("private"."e_admin_plataforma"() OR (("empresa_id" = "private"."minha_empresa"()) AND "private"."papel_em"(ARRAY['admin_empresa'::"text", 'operador'::"text"]))));



ALTER TABLE "public"."viagens_maritimas" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "viagens_ver" ON "public"."viagens_maritimas" FOR SELECT TO "authenticated" USING (("publicada" OR ("empresa_id" = "private"."minha_empresa"()) OR "private"."e_admin_plataforma"()));



ALTER TABLE "public"."whatsapp_conversas" ENABLE ROW LEVEL SECURITY;




ALTER PUBLICATION "supabase_realtime" OWNER TO "postgres";


ALTER PUBLICATION "supabase_realtime" ADD TABLE ONLY "public"."cliente_notas";



ALTER PUBLICATION "supabase_realtime" ADD TABLE ONLY "public"."encomenda_historico";



ALTER PUBLICATION "supabase_realtime" ADD TABLE ONLY "public"."encomendas";



ALTER PUBLICATION "supabase_realtime" ADD TABLE ONLY "public"."notificacoes";



ALTER PUBLICATION "supabase_realtime" ADD TABLE ONLY "public"."pagamentos";



ALTER PUBLICATION "supabase_realtime" ADD TABLE ONLY "public"."simulacoes";



ALTER PUBLICATION "supabase_realtime" ADD TABLE ONLY "public"."ticket_mensagens";



ALTER PUBLICATION "supabase_realtime" ADD TABLE ONLY "public"."tickets";



ALTER PUBLICATION "supabase_realtime" ADD TABLE ONLY "public"."trabalhos_terreno";









GRANT USAGE ON SCHEMA "private" TO "authenticated";
GRANT USAGE ON SCHEMA "private" TO "service_role";



GRANT USAGE ON SCHEMA "public" TO "postgres";
GRANT USAGE ON SCHEMA "public" TO "anon";
GRANT USAGE ON SCHEMA "public" TO "authenticated";
GRANT USAGE ON SCHEMA "public" TO "service_role";























































































































































































REVOKE ALL ON FUNCTION "private"."agendar_tarefas"("p_url" "text") FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."alertas_terreno"() FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."area_ativa"("a" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "private"."area_ativa"("a" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "private"."automacao_plataforma"() FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."chamar_funcao"("p_nome" "text", "p_corpo" "jsonb") FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."chat_membro"("p_user" "uuid", "p_grupo" "uuid") FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."chat_perfil"("p_user" "uuid", OUT "org" "text", OUT "papel" "text", OUT "nome" "text") FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."chat_pode"("a" "uuid", "b" "uuid") FROM PUBLIC;



GRANT ALL ON FUNCTION "private"."cliente_visivel"("p_cliente" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "private"."cliente_visivel"("p_cliente" "uuid") TO "service_role";



GRANT ALL ON FUNCTION "private"."codigo_elo"("p_prefixo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "private"."codigo_elo"("p_prefixo" "text") TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."regras_comissao" TO "authenticated";
GRANT ALL ON TABLE "public"."regras_comissao" TO "service_role";



GRANT ALL ON TABLE "public"."comprovativos_terreno" TO "service_role";
GRANT SELECT ON TABLE "public"."comprovativos_terreno" TO "authenticated";



REVOKE ALL ON FUNCTION "private"."comprovativo_visivel"("c" "public"."comprovativos_terreno") FROM PUBLIC;
GRANT ALL ON FUNCTION "private"."comprovativo_visivel"("c" "public"."comprovativos_terreno") TO "authenticated";



REVOKE ALL ON FUNCTION "private"."custo_recolha_por_km"() FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."declaracao_acesso"("p_codigo" "text", OUT "v_id" "uuid", OUT "v_papel" "text") FROM PUBLIC;



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN ON TABLE "public"."notificacoes" TO "authenticated";
GRANT ALL ON TABLE "public"."notificacoes" TO "service_role";



GRANT UPDATE("lida_em") ON TABLE "public"."notificacoes" TO "authenticated";



REVOKE ALL ON FUNCTION "private"."destinatarios_email"("p_n" "public"."notificacoes") FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."documento_dados"("p_tipo" "text", "p_encomenda" "uuid", "p_pagamento" "uuid") FROM PUBLIC;



GRANT ALL ON TABLE "public"."documentos_emitidos" TO "service_role";
GRANT SELECT ON TABLE "public"."documentos_emitidos" TO "authenticated";



REVOKE ALL ON FUNCTION "private"."documento_emitir"("p_tipo" "text", "p_encomenda" "uuid", "p_pagamento" "uuid", "p_motivo" "text", "p_reemitir" boolean) FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."documento_pode"("p_tipo" "text", "p_encomenda" "uuid", "p_pagamento" "uuid") FROM PUBLIC;



GRANT ALL ON FUNCTION "private"."e_admin_plataforma"() TO "authenticated";
GRANT ALL ON FUNCTION "private"."e_admin_plataforma"() TO "service_role";



REVOKE ALL ON FUNCTION "private"."ed_registar"("p_id" "uuid", "p_estado" "text", "p_papel" "text", "p_nota" "text") FROM PUBLIC;



GRANT ALL ON FUNCTION "private"."proximo_codigo"("p_prefixo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "private"."proximo_codigo"("p_prefixo" "text") TO "service_role";



GRANT ALL ON TABLE "public"."encomendas_diretas" TO "service_role";
GRANT SELECT ON TABLE "public"."encomendas_diretas" TO "authenticated";



REVOKE ALL ON FUNCTION "private"."email_da_equipa"("p_user" "uuid", "p_caixa" "uuid") FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."email_pode"("p_user" "uuid", "p_empresa" "uuid") FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."email_usar"("p_user" "uuid", "p_caixa" "uuid") FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."emitir_evento"("p_empresa" "uuid", "p_tipo" "text", "p_codigo" "text", "p_dados" "jsonb") FROM PUBLIC;



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN ON TABLE "public"."encomendas" TO "authenticated";
GRANT ALL ON TABLE "public"."encomendas" TO "service_role";



GRANT UPDATE("cliente_nome") ON TABLE "public"."encomendas" TO "authenticated";



GRANT UPDATE("cliente_nif") ON TABLE "public"."encomendas" TO "authenticated";



GRANT UPDATE("cliente_telefone") ON TABLE "public"."encomendas" TO "authenticated";



GRANT UPDATE("origem") ON TABLE "public"."encomendas" TO "authenticated";



GRANT UPDATE("destino") ON TABLE "public"."encomendas" TO "authenticated";



GRANT UPDATE("tipo_carga") ON TABLE "public"."encomendas" TO "authenticated";



GRANT UPDATE("descricao") ON TABLE "public"."encomendas" TO "authenticated";



GRANT UPDATE("quantidade") ON TABLE "public"."encomendas" TO "authenticated";



GRANT UPDATE("peso_kg") ON TABLE "public"."encomendas" TO "authenticated";



GRANT UPDATE("volume_m3") ON TABLE "public"."encomendas" TO "authenticated";



GRANT UPDATE("volumes") ON TABLE "public"."encomendas" TO "authenticated";



GRANT UPDATE("preco_total") ON TABLE "public"."encomendas" TO "authenticated";



GRANT UPDATE("data_prevista") ON TABLE "public"."encomendas" TO "authenticated";



GRANT UPDATE("assinatura_documento_id") ON TABLE "public"."encomendas" TO "authenticated";



GRANT UPDATE("pin_validacao_hash") ON TABLE "public"."encomendas" TO "authenticated";



GRANT UPDATE("morada_recolha") ON TABLE "public"."encomendas" TO "authenticated";



GRANT UPDATE("destinatario") ON TABLE "public"."encomendas" TO "authenticated";



GRANT UPDATE("valor_declarado") ON TABLE "public"."encomendas" TO "authenticated";



GRANT UPDATE("observacoes") ON TABLE "public"."encomendas" TO "authenticated";



REVOKE ALL ON FUNCTION "private"."encomenda_da_empresa"("p_encomenda" "uuid", "p_papeis" "text"[]) FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."encomenda_falta"("e" "public"."encomendas", "p_para" "public"."estado_encomenda", "p_excecao" "text") FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."encomenda_nota"("e" "public"."encomendas", "p_nota" "text") FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."enfileirar_emails"() FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."entrega_confirmada"("p_encomenda" "uuid") FROM PUBLIC;



GRANT ALL ON FUNCTION "private"."espaco_disponivel"("p_pasta" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "private"."espaco_limite_empresa"("p_empresa" "uuid") FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."espaco_usado"("p_pasta" "text") FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."eventos_encomenda"() FROM PUBLIC;



GRANT ALL ON FUNCTION "private"."meu_papel"() TO "authenticated";
GRANT ALL ON FUNCTION "private"."meu_papel"() TO "service_role";



GRANT ALL ON FUNCTION "private"."mfa_ok"() TO "authenticated";
GRANT ALL ON FUNCTION "private"."mfa_ok"() TO "service_role";



GRANT ALL ON FUNCTION "private"."minha_empresa"() TO "authenticated";
GRANT ALL ON FUNCTION "private"."minha_empresa"() TO "service_role";



REVOKE ALL ON FUNCTION "private"."motor_preco"("p_empresa" "uuid", "p_servico" "text", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "q" integer, "peso" numeric, "vol" numeric, "km" numeric) FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."motor_preco_d"("p_empresa" "uuid", "p_servico" "text", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "q" integer, "peso" numeric, "vol" numeric, "km" numeric, "p_descricao" "text") FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."norm"("p" "text") FROM PUBLIC;



GRANT ALL ON TABLE "public"."ocorrencias" TO "service_role";



REVOKE ALL ON FUNCTION "private"."ocorrencia_avisar_cliente"("o" "public"."ocorrencias", "p_titulo" "text", "p_corpo" "text") FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."ocorrencia_encomenda"("p_codigo" "text", OUT "v_enc" "public"."encomendas", OUT "v_cliente" boolean) FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."ocorrencia_gestor"() FROM PUBLIC;



GRANT ALL ON FUNCTION "private"."papel_em"("p" "text"[]) TO "authenticated";
GRANT ALL ON FUNCTION "private"."papel_em"("p" "text"[]) TO "service_role";



REVOKE ALL ON FUNCTION "private"."permissoes_validas"("p" "text"[]) FROM PUBLIC;



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."tarifas" TO "authenticated";
GRANT ALL ON TABLE "public"."tarifas" TO "service_role";



REVOKE ALL ON FUNCTION "private"."preco_com_tarifa"("t" "public"."tarifas", "p_quantidade" integer, "p_peso_kg" numeric, "p_volume_m3" numeric) FROM PUBLIC;



REVOKE ALL ON FUNCTION "private"."tarifa_aplicavel"("p_empresa" "uuid", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "p_transporte" "text") FROM PUBLIC;



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."tarifas_gerais" TO "authenticated";
GRANT ALL ON TABLE "public"."tarifas_gerais" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."tarifas_viaturas" TO "authenticated";
GRANT ALL ON TABLE "public"."tarifas_viaturas" TO "service_role";



GRANT ALL ON FUNCTION "private"."tem_permissao"("p" "text") TO "authenticated";
GRANT ALL ON FUNCTION "private"."tem_permissao"("p" "text") TO "service_role";



REVOKE ALL ON FUNCTION "private"."tipo_envia_email"("p_tipo" "text") FROM PUBLIC;



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."trabalhos_terreno" TO "authenticated";
GRANT ALL ON TABLE "public"."trabalhos_terreno" TO "service_role";



REVOKE ALL ON FUNCTION "private"."trabalho_meu"("p_trabalho" "uuid") FROM PUBLIC;



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN ON TABLE "public"."funcionarios" TO "authenticated";
GRANT ALL ON TABLE "public"."funcionarios" TO "service_role";



REVOKE ALL ON FUNCTION "private"."validar_alteracao_acesso"("p_empresa" "uuid", "p_alvo" "uuid", "p_autor" "uuid", "p_remove_admin" boolean) FROM PUBLIC;



GRANT ALL ON FUNCTION "private"."ve_ticket"("p_ticket" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "private"."ve_ticket"("p_ticket" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "private"."verificar_empresa"("p_nome" "text", "p_nif" "text", "p_senha" "text", OUT "p_empresa" "uuid", OUT "p_mensagem" "text") FROM PUBLIC;



REVOKE ALL ON FUNCTION "public"."abrir_sessao_empresa"("p_nome" "text", "p_nif" "text", "p_senha" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."abrir_sessao_empresa"("p_nome" "text", "p_nif" "text", "p_senha" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."abrir_sessao_empresa"("p_nome" "text", "p_nif" "text", "p_senha" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."aceitar_proposta"("p_proposta" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."aceitar_proposta"("p_proposta" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."aceitar_proposta"("p_proposta" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."aceitar_simulacao"("p_simulacao" "uuid", "p_preco" numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."aceitar_simulacao"("p_simulacao" "uuid", "p_preco" numeric) TO "authenticated";
GRANT ALL ON FUNCTION "public"."aceitar_simulacao"("p_simulacao" "uuid", "p_preco" numeric) TO "service_role";



REVOKE ALL ON FUNCTION "public"."acessos_temporarios_pendentes"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."acessos_temporarios_pendentes"() TO "service_role";
GRANT ALL ON FUNCTION "public"."acessos_temporarios_pendentes"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_comprovativo_visto"("p_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_comprovativo_visto"("p_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."admin_comprovativo_visto"("p_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."admin_corrigir_encomenda_direta"("p_id" "uuid", "p_dados" "jsonb", "p_nota" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_corrigir_encomenda_direta"("p_id" "uuid", "p_dados" "jsonb", "p_nota" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."admin_corrigir_encomenda_direta"("p_id" "uuid", "p_dados" "jsonb", "p_nota" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."admin_encomenda_direta"("p_id" "uuid", "p_acao" "text", "p_nota" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_encomenda_direta"("p_id" "uuid", "p_acao" "text", "p_nota" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."admin_encomenda_direta"("p_id" "uuid", "p_acao" "text", "p_nota" "text") TO "service_role";



GRANT SELECT,REFERENCES,DELETE,TRIGGER,MAINTAIN ON TABLE "public"."simulacoes" TO "authenticated";
GRANT ALL ON TABLE "public"."simulacoes" TO "service_role";



GRANT INSERT("cliente_id") ON TABLE "public"."simulacoes" TO "authenticated";



GRANT INSERT("origem"),UPDATE("origem") ON TABLE "public"."simulacoes" TO "authenticated";



GRANT INSERT("destino"),UPDATE("destino") ON TABLE "public"."simulacoes" TO "authenticated";



GRANT INSERT("tipo_carga"),UPDATE("tipo_carga") ON TABLE "public"."simulacoes" TO "authenticated";



GRANT INSERT("descricao"),UPDATE("descricao") ON TABLE "public"."simulacoes" TO "authenticated";



GRANT INSERT("quantidade"),UPDATE("quantidade") ON TABLE "public"."simulacoes" TO "authenticated";



GRANT INSERT("peso_kg"),UPDATE("peso_kg") ON TABLE "public"."simulacoes" TO "authenticated";



GRANT INSERT("volume_m3"),UPDATE("volume_m3") ON TABLE "public"."simulacoes" TO "authenticated";



GRANT INSERT("volumes"),UPDATE("volumes") ON TABLE "public"."simulacoes" TO "authenticated";



GRANT INSERT("recolha_na_morada"),UPDATE("recolha_na_morada") ON TABLE "public"."simulacoes" TO "authenticated";



GRANT INSERT("recolha_distancia_km"),UPDATE("recolha_distancia_km") ON TABLE "public"."simulacoes" TO "authenticated";



GRANT INSERT("data_prevista"),UPDATE("data_prevista") ON TABLE "public"."simulacoes" TO "authenticated";



GRANT INSERT("morada_recolha"),UPDATE("morada_recolha") ON TABLE "public"."simulacoes" TO "authenticated";



GRANT INSERT("remetente"),UPDATE("remetente") ON TABLE "public"."simulacoes" TO "authenticated";



GRANT INSERT("destinatario"),UPDATE("destinatario") ON TABLE "public"."simulacoes" TO "authenticated";



GRANT INSERT("valor_declarado"),UPDATE("valor_declarado") ON TABLE "public"."simulacoes" TO "authenticated";



GRANT INSERT("observacoes"),UPDATE("observacoes") ON TABLE "public"."simulacoes" TO "authenticated";



GRANT INSERT("recolha_lat"),UPDATE("recolha_lat") ON TABLE "public"."simulacoes" TO "authenticated";



GRANT INSERT("recolha_lon"),UPDATE("recolha_lon") ON TABLE "public"."simulacoes" TO "authenticated";



GRANT INSERT("recolha_kms"),UPDATE("recolha_kms") ON TABLE "public"."simulacoes" TO "authenticated";



GRANT INSERT("viatura"),UPDATE("viatura") ON TABLE "public"."simulacoes" TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_registar_pedido"("p_dados" "jsonb", "p_empresa" "uuid", "p_preco" numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_registar_pedido"("p_dados" "jsonb", "p_empresa" "uuid", "p_preco" numeric) TO "authenticated";
GRANT ALL ON FUNCTION "public"."admin_registar_pedido"("p_dados" "jsonb", "p_empresa" "uuid", "p_preco" numeric) TO "service_role";



GRANT ALL ON TABLE "public"."precos_autorizacoes" TO "service_role";
GRANT SELECT ON TABLE "public"."precos_autorizacoes" TO "authenticated";



REVOKE ALL ON FUNCTION "public"."autorizar_preco_abaixo_custo"("p_simulacao" "uuid", "p_preco_minimo" numeric, "p_motivo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."autorizar_preco_abaixo_custo"("p_simulacao" "uuid", "p_preco_minimo" numeric, "p_motivo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."autorizar_preco_abaixo_custo"("p_simulacao" "uuid", "p_preco_minimo" numeric, "p_motivo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."avaliacoes_minhas"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."avaliacoes_minhas"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."avaliacoes_minhas"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."avaliar_prestador"("p_encomenda" "uuid", "p_nota" integer, "p_pontualidade" integer, "p_comunicacao" integer, "p_cuidado" integer, "p_comentario" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."avaliar_prestador"("p_encomenda" "uuid", "p_nota" integer, "p_pontualidade" integer, "p_comunicacao" integer, "p_cuidado" integer, "p_comentario" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."avaliar_prestador"("p_encomenda" "uuid", "p_nota" integer, "p_pontualidade" integer, "p_comunicacao" integer, "p_cuidado" integer, "p_comentario" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."avancar_encomenda"("p_encomenda" "uuid", "p_para" "public"."estado_encomenda", "p_nota" "text", "p_documentos" "uuid"[], "p_excecao" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."avancar_encomenda"("p_encomenda" "uuid", "p_para" "public"."estado_encomenda", "p_nota" "text", "p_documentos" "uuid"[], "p_excecao" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."avancar_encomenda"("p_encomenda" "uuid", "p_para" "public"."estado_encomenda", "p_nota" "text", "p_documentos" "uuid"[], "p_excecao" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."calcular_precos"("p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "p_quantidade" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_recolha_km" numeric, "p_servico" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."calcular_precos"("p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "p_quantidade" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_recolha_km" numeric, "p_servico" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."calcular_precos"("p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "p_quantidade" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_recolha_km" numeric, "p_servico" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."calcular_propostas"("p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "p_quantidade" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_recolha_km" numeric, "p_transporte" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."calcular_propostas"("p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "p_quantidade" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_recolha_km" numeric, "p_transporte" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."calcular_propostas"("p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "p_quantidade" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_recolha_km" numeric, "p_transporte" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."cancelar_simulacao"("p_simulacao" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."cancelar_simulacao"("p_simulacao" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."cancelar_simulacao"("p_simulacao" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."chat_contactos"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."chat_contactos"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."chat_contactos"() TO "service_role";



GRANT ALL ON TABLE "public"."chat_mensagens" TO "service_role";



REVOKE ALL ON FUNCTION "public"."chat_conversa"("p_com" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."chat_conversa"("p_com" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."chat_conversa"("p_com" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."chat_enviar"("p_para" "uuid", "p_texto" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."chat_enviar"("p_para" "uuid", "p_texto" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."chat_enviar"("p_para" "uuid", "p_texto" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."chat_grupo_adicionar"("p_grupo" "uuid", "p_membros" "uuid"[]) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."chat_grupo_adicionar"("p_grupo" "uuid", "p_membros" "uuid"[]) TO "authenticated";
GRANT ALL ON FUNCTION "public"."chat_grupo_adicionar"("p_grupo" "uuid", "p_membros" "uuid"[]) TO "service_role";



REVOKE ALL ON FUNCTION "public"."chat_grupo_conversa"("p_grupo" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."chat_grupo_conversa"("p_grupo" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."chat_grupo_conversa"("p_grupo" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."chat_grupo_criar"("p_nome" "text", "p_membros" "uuid"[]) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."chat_grupo_criar"("p_nome" "text", "p_membros" "uuid"[]) TO "authenticated";
GRANT ALL ON FUNCTION "public"."chat_grupo_criar"("p_nome" "text", "p_membros" "uuid"[]) TO "service_role";



GRANT ALL ON TABLE "public"."chat_grupo_mensagens" TO "service_role";



REVOKE ALL ON FUNCTION "public"."chat_grupo_enviar"("p_grupo" "uuid", "p_texto" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."chat_grupo_enviar"("p_grupo" "uuid", "p_texto" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."chat_grupo_enviar"("p_grupo" "uuid", "p_texto" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."chat_grupo_sair"("p_grupo" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."chat_grupo_sair"("p_grupo" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."chat_grupo_sair"("p_grupo" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."chat_grupos"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."chat_grupos"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."chat_grupos"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."chat_por_ler"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."chat_por_ler"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."chat_por_ler"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."cliente_anexo_encomenda_direta"("p_id" "uuid", "p_documento" "uuid", "p_nota" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."cliente_anexo_encomenda_direta"("p_id" "uuid", "p_documento" "uuid", "p_nota" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."cliente_anexo_encomenda_direta"("p_id" "uuid", "p_documento" "uuid", "p_nota" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."cliente_encomenda_direta"("p_id" "uuid", "p_acao" "text", "p_empresa" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."cliente_encomenda_direta"("p_id" "uuid", "p_acao" "text", "p_empresa" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."cliente_encomenda_direta"("p_id" "uuid", "p_acao" "text", "p_empresa" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."clientes_administracao"("p_texto" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."clientes_administracao"("p_texto" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."clientes_administracao"("p_texto" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."configurar_webhook"("p_url" "text", "p_eventos" "text"[], "p_ativo" boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."configurar_webhook"("p_url" "text", "p_eventos" "text"[], "p_ativo" boolean) TO "service_role";
GRANT ALL ON FUNCTION "public"."configurar_webhook"("p_url" "text", "p_eventos" "text"[], "p_ativo" boolean) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."confirmar_codigo_email"("p_codigo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."confirmar_codigo_email"("p_codigo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."confirmar_codigo_email"("p_codigo" "text") TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."subscricoes" TO "authenticated";
GRANT ALL ON TABLE "public"."subscricoes" TO "service_role";



REVOKE ALL ON FUNCTION "public"."confirmar_pagamento_subscricao"("p_subscricao" "uuid", "p_nota" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."confirmar_pagamento_subscricao"("p_subscricao" "uuid", "p_nota" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."confirmar_pagamento_subscricao"("p_subscricao" "uuid", "p_nota" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."criar_encomenda_direta"("p_empresa" "uuid", "p_origem" "text", "p_destino" "text", "p_mercadoria" "text", "p_volumes" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_valor" numeric, "p_data" "date", "p_documento" "uuid", "p_observacoes" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."criar_encomenda_direta"("p_empresa" "uuid", "p_origem" "text", "p_destino" "text", "p_mercadoria" "text", "p_volumes" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_valor" numeric, "p_data" "date", "p_documento" "uuid", "p_observacoes" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."criar_encomenda_direta"("p_empresa" "uuid", "p_origem" "text", "p_destino" "text", "p_mercadoria" "text", "p_volumes" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_valor" numeric, "p_data" "date", "p_documento" "uuid", "p_observacoes" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."criar_encomenda_prestador"("p" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."criar_encomenda_prestador"("p" "jsonb") TO "authenticated";
GRANT ALL ON FUNCTION "public"."criar_encomenda_prestador"("p" "jsonb") TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN ON TABLE "public"."empresas" TO "authenticated";
GRANT ALL ON TABLE "public"."empresas" TO "service_role";



GRANT UPDATE("nome_comercial") ON TABLE "public"."empresas" TO "authenticated";



GRANT UPDATE("telefone") ON TABLE "public"."empresas" TO "authenticated";



GRANT UPDATE("morada") ON TABLE "public"."empresas" TO "authenticated";



GRANT UPDATE("codigo_postal") ON TABLE "public"."empresas" TO "authenticated";



GRANT UPDATE("cidade") ON TABLE "public"."empresas" TO "authenticated";



REVOKE ALL ON FUNCTION "public"."decidir_empresa"("p_empresa" "uuid", "p_aprovar" boolean, "p_motivo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."decidir_empresa"("p_empresa" "uuid", "p_aprovar" boolean, "p_motivo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."decidir_empresa"("p_empresa" "uuid", "p_aprovar" boolean, "p_motivo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."declaracoes_gravar"("p_codigo" "text", "p_dados" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."declaracoes_gravar"("p_codigo" "text", "p_dados" "jsonb") TO "authenticated";
GRANT ALL ON FUNCTION "public"."declaracoes_gravar"("p_codigo" "text", "p_dados" "jsonb") TO "service_role";



REVOKE ALL ON FUNCTION "public"."declaracoes_ler"("p_codigo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."declaracoes_ler"("p_codigo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."declaracoes_ler"("p_codigo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."definir_limites_anexos"("p_fotos" integer, "p_documentos" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."definir_limites_anexos"("p_fotos" integer, "p_documentos" integer) TO "authenticated";
GRANT ALL ON FUNCTION "public"."definir_limites_anexos"("p_fotos" integer, "p_documentos" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."definir_logotipo"("p_logotipo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."definir_logotipo"("p_logotipo" "text") TO "service_role";
GRANT ALL ON FUNCTION "public"."definir_logotipo"("p_logotipo" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."emitir_documento"("p_encomenda" "text", "p_tipo" "text", "p_pagamento" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."emitir_documento"("p_encomenda" "text", "p_tipo" "text", "p_pagamento" "text") TO "service_role";
GRANT ALL ON FUNCTION "public"."emitir_documento"("p_encomenda" "text", "p_tipo" "text", "p_pagamento" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."encomenda_expedicao"("p_encomenda" "uuid", "p_navio" "text", "p_viagem" "text", "p_partida" "date", "p_chegada" "date") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."encomenda_expedicao"("p_encomenda" "uuid", "p_navio" "text", "p_viagem" "text", "p_partida" "date", "p_chegada" "date") TO "authenticated";
GRANT ALL ON FUNCTION "public"."encomenda_expedicao"("p_encomenda" "uuid", "p_navio" "text", "p_viagem" "text", "p_partida" "date", "p_chegada" "date") TO "service_role";



REVOKE ALL ON FUNCTION "public"."encomenda_ficha"("p_codigo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."encomenda_ficha"("p_codigo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."encomenda_ficha"("p_codigo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."encomenda_levantamento"("p_encomenda" "uuid", "p_identificacao" "text", "p_documento" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."encomenda_levantamento"("p_encomenda" "uuid", "p_identificacao" "text", "p_documento" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."encomenda_levantamento"("p_encomenda" "uuid", "p_identificacao" "text", "p_documento" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."encomenda_processamento_destino"("p_encomenda" "uuid", "p_nota" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."encomenda_processamento_destino"("p_encomenda" "uuid", "p_nota" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."encomenda_processamento_destino"("p_encomenda" "uuid", "p_nota" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."encomenda_rececao_armazem"("p_encomenda" "uuid", "p_quantidade" integer, "p_conferida" boolean, "p_ocorrencias" "text", "p_localizacao" "text", "p_armazem" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."encomenda_rececao_armazem"("p_encomenda" "uuid", "p_quantidade" integer, "p_conferida" boolean, "p_ocorrencias" "text", "p_localizacao" "text", "p_armazem" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."encomenda_rececao_armazem"("p_encomenda" "uuid", "p_quantidade" integer, "p_conferida" boolean, "p_ocorrencias" "text", "p_localizacao" "text", "p_armazem" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."encomenda_retomar"("p_codigo" "text", "p_nota" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."encomenda_retomar"("p_codigo" "text", "p_nota" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."encomenda_retomar"("p_codigo" "text", "p_nota" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."encomenda_suspender"("p_codigo" "text", "p_motivo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."encomenda_suspender"("p_codigo" "text", "p_motivo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."encomenda_suspender"("p_codigo" "text", "p_motivo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."encomendas_diretas_lista"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."encomendas_diretas_lista"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."encomendas_diretas_lista"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."entrar_por_email"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."entrar_por_email"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."entrar_por_email"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."enviar_simulacao"("p_simulacao" "uuid", "p_empresa" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."enviar_simulacao"("p_simulacao" "uuid", "p_empresa" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."enviar_simulacao"("p_simulacao" "uuid", "p_empresa" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."equipa_plataforma"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."equipa_plataforma"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."equipa_plataforma"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."espaco_definir_acordado"("p_empresa" "uuid", "p_gb" numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."espaco_definir_acordado"("p_empresa" "uuid", "p_gb" numeric) TO "authenticated";
GRANT ALL ON FUNCTION "public"."espaco_definir_acordado"("p_empresa" "uuid", "p_gb" numeric) TO "service_role";



REVOKE ALL ON FUNCTION "public"."espaco_empresas"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."espaco_empresas"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."espaco_empresas"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."espaco_ficheiros"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."espaco_ficheiros"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."espaco_ficheiros"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."esquecer_dispositivos"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."esquecer_dispositivos"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."esquecer_dispositivos"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."estado_codigo_reserva"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."estado_codigo_reserva"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."estado_codigo_reserva"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."gerar_codigo_reserva"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."gerar_codigo_reserva"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."gerar_codigo_reserva"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."gerar_segredo_webhook"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."gerar_segredo_webhook"() TO "service_role";
GRANT ALL ON FUNCTION "public"."gerar_segredo_webhook"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."guardar_armazens"("p_armazens" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."guardar_armazens"("p_armazens" "jsonb") TO "authenticated";
GRANT ALL ON FUNCTION "public"."guardar_armazens"("p_armazens" "jsonb") TO "service_role";



REVOKE ALL ON FUNCTION "public"."guardar_config_pagamentos"("p_mb_key" "text", "p_mbway_key" "text", "p_antiphishing" "text", "p_ativo" boolean, "p_sandbox" boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."guardar_config_pagamentos"("p_mb_key" "text", "p_mbway_key" "text", "p_antiphishing" "text", "p_ativo" boolean, "p_sandbox" boolean) TO "authenticated";
GRANT ALL ON FUNCTION "public"."guardar_config_pagamentos"("p_mb_key" "text", "p_mbway_key" "text", "p_antiphishing" "text", "p_ativo" boolean, "p_sandbox" boolean) TO "service_role";



REVOKE ALL ON FUNCTION "public"."guardar_recomendacao_pesos"("p" "jsonb", "p_motivo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."guardar_recomendacao_pesos"("p" "jsonb", "p_motivo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."guardar_recomendacao_pesos"("p" "jsonb", "p_motivo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."here_uso_mes"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."here_uso_mes"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."here_uso_mes"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."iniciar_percurso"("p_trabalho" "uuid", "p_lat" numeric, "p_lon" numeric, "p_precisao" integer, "p_previsto_ate" timestamp with time zone) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."iniciar_percurso"("p_trabalho" "uuid", "p_lat" numeric, "p_lon" numeric, "p_precisao" integer, "p_previsto_ate" timestamp with time zone) TO "authenticated";
GRANT ALL ON FUNCTION "public"."iniciar_percurso"("p_trabalho" "uuid", "p_lat" numeric, "p_lon" numeric, "p_precisao" integer, "p_previsto_ate" timestamp with time zone) TO "service_role";



REVOKE ALL ON FUNCTION "public"."lembrar_dispositivo"("p_nome" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."lembrar_dispositivo"("p_nome" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."lembrar_dispositivo"("p_nome" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."limites_anexos"("p_empresa" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."limites_anexos"("p_empresa" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."limites_anexos"("p_empresa" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."logotipo_empresa"("p_empresa" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."logotipo_empresa"("p_empresa" "uuid") TO "service_role";
GRANT ALL ON FUNCTION "public"."logotipo_empresa"("p_empresa" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."minhas_comissoes"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."minhas_comissoes"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."minhas_comissoes"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."navios_na_rota"("p_sentido" "text", "p_texto" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."navios_na_rota"("p_sentido" "text", "p_texto" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."navios_na_rota"("p_sentido" "text", "p_texto" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."navios_sao_tome"("p_texto" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."navios_sao_tome"("p_texto" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."navios_sao_tome"("p_texto" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."navios_stp"("p_texto" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."navios_stp"("p_texto" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."navios_stp"("p_texto" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."ocorrencia_atualizar"("p_id" "uuid", "p_estado" "text", "p_tipo" "text", "p_gravidade" "text", "p_responsavel" "uuid", "p_resolucao" "text", "p_comunicar" boolean, "p_nota" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."ocorrencia_atualizar"("p_id" "uuid", "p_estado" "text", "p_tipo" "text", "p_gravidade" "text", "p_responsavel" "uuid", "p_resolucao" "text", "p_comunicar" boolean, "p_nota" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."ocorrencia_atualizar"("p_id" "uuid", "p_estado" "text", "p_tipo" "text", "p_gravidade" "text", "p_responsavel" "uuid", "p_resolucao" "text", "p_comunicar" boolean, "p_nota" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."ocorrencia_criar"("p_codigo" "text", "p_descricao" "text", "p_tipo" "text", "p_gravidade" "text", "p_suspender" boolean, "p_visivel_cliente" boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."ocorrencia_criar"("p_codigo" "text", "p_descricao" "text", "p_tipo" "text", "p_gravidade" "text", "p_suspender" boolean, "p_visivel_cliente" boolean) TO "authenticated";
GRANT ALL ON FUNCTION "public"."ocorrencia_criar"("p_codigo" "text", "p_descricao" "text", "p_tipo" "text", "p_gravidade" "text", "p_suspender" boolean, "p_visivel_cliente" boolean) TO "service_role";



REVOKE ALL ON FUNCTION "public"."ocorrencias_da_encomenda"("p_codigo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."ocorrencias_da_encomenda"("p_codigo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."ocorrencias_da_encomenda"("p_codigo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."pagamento_resumo"("p_encomenda" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."pagamento_resumo"("p_encomenda" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."pagamento_resumo"("p_encomenda" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."painel_administracao"("p_dias" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."painel_administracao"("p_dias" integer) TO "authenticated";
GRANT ALL ON FUNCTION "public"."painel_administracao"("p_dias" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."painel_vivo"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."painel_vivo"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."painel_vivo"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."pesquisa_maritima"("p_texto" "text", "p_sentido" "text", "p_de" "date", "p_ate" "date", "p_porto" "text", "p_so_disponivel" boolean, "p_por" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."pesquisa_maritima"("p_texto" "text", "p_sentido" "text", "p_de" "date", "p_ate" "date", "p_porto" "text", "p_so_disponivel" boolean, "p_por" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."pesquisa_maritima"("p_texto" "text", "p_sentido" "text", "p_de" "date", "p_ate" "date", "p_porto" "text", "p_so_disponivel" boolean, "p_por" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."plataforma_avisos"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."plataforma_avisos"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."plataforma_avisos"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."pontos_recolha"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."pontos_recolha"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."pontos_recolha"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."precos_automaticos"("p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "p_quantidade" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_recolha_km" numeric, "p_servico" "text", "p_descricao" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."precos_automaticos"("p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "p_quantidade" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_recolha_km" numeric, "p_servico" "text", "p_descricao" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."precos_automaticos"("p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "p_quantidade" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_recolha_km" numeric, "p_servico" "text", "p_descricao" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."precos_comparar"("p" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."precos_comparar"("p" "jsonb") TO "authenticated";
GRANT ALL ON FUNCTION "public"."precos_comparar"("p" "jsonb") TO "service_role";



REVOKE ALL ON FUNCTION "public"."precos_simulacao"("p" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."precos_simulacao"("p" "jsonb") TO "authenticated";
GRANT ALL ON FUNCTION "public"."precos_simulacao"("p" "jsonb") TO "service_role";



REVOKE ALL ON FUNCTION "public"."prestador_corrigir_simulacao"("p_simulacao" "uuid", "p_dados" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."prestador_corrigir_simulacao"("p_simulacao" "uuid", "p_dados" "jsonb") TO "authenticated";
GRANT ALL ON FUNCTION "public"."prestador_corrigir_simulacao"("p_simulacao" "uuid", "p_dados" "jsonb") TO "service_role";



REVOKE ALL ON FUNCTION "public"."prestador_encomenda_direta"("p_id" "uuid", "p_acao" "text", "p_motivo_tipo" "text", "p_motivo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."prestador_encomenda_direta"("p_id" "uuid", "p_acao" "text", "p_motivo_tipo" "text", "p_motivo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."prestador_encomenda_direta"("p_id" "uuid", "p_acao" "text", "p_motivo_tipo" "text", "p_motivo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."prestadores_encomenda_direta"("p_origem" "text", "p_destino" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."prestadores_encomenda_direta"("p_origem" "text", "p_destino" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."prestadores_encomenda_direta"("p_origem" "text", "p_destino" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."primeiro_acesso"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."primeiro_acesso"() TO "service_role";
GRANT ALL ON FUNCTION "public"."primeiro_acesso"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."rastrear_encomenda"("p_codigo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."rastrear_encomenda"("p_codigo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."rastrear_encomenda"("p_codigo" "text") TO "service_role";
GRANT ALL ON FUNCTION "public"."rastrear_encomenda"("p_codigo" "text") TO "anon";



REVOKE ALL ON FUNCTION "public"."recomendacao_pesos"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."recomendacao_pesos"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."recomendacao_pesos"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."reconhecer_dispositivo"("p_token" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."reconhecer_dispositivo"("p_token" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."reconhecer_dispositivo"("p_token" "text") TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."propostas" TO "authenticated";
GRANT ALL ON TABLE "public"."propostas" TO "service_role";



REVOKE ALL ON FUNCTION "public"."recusar_proposta"("p_proposta" "uuid", "p_motivo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."recusar_proposta"("p_proposta" "uuid", "p_motivo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."recusar_proposta"("p_proposta" "uuid", "p_motivo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."recusar_simulacao"("p_simulacao" "uuid", "p_motivo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."recusar_simulacao"("p_simulacao" "uuid", "p_motivo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."recusar_simulacao"("p_simulacao" "uuid", "p_motivo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."reemitir_documento"("p_documento" "uuid", "p_motivo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."reemitir_documento"("p_documento" "uuid", "p_motivo" "text") TO "service_role";
GRANT ALL ON FUNCTION "public"."reemitir_documento"("p_documento" "uuid", "p_motivo" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."registar_comprovativo"("p" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."registar_comprovativo"("p" "jsonb") TO "authenticated";
GRANT ALL ON FUNCTION "public"."registar_comprovativo"("p" "jsonb") TO "service_role";



REVOKE ALL ON FUNCTION "public"."registar_evento_documento"("p_documento" "uuid", "p_acao" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."registar_evento_documento"("p_documento" "uuid", "p_acao" "text") TO "service_role";
GRANT ALL ON FUNCTION "public"."registar_evento_documento"("p_documento" "uuid", "p_acao" "text") TO "authenticated";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."faturas" TO "authenticated";
GRANT ALL ON TABLE "public"."faturas" TO "service_role";



REVOKE ALL ON FUNCTION "public"."registar_fatura"("p_documento" "uuid", "p_qr" "text", "p_encomenda" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."registar_fatura"("p_documento" "uuid", "p_qr" "text", "p_encomenda" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."registar_fatura"("p_documento" "uuid", "p_qr" "text", "p_encomenda" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."registar_posicao"("p_trabalho" "uuid", "p_lat" numeric, "p_lon" numeric, "p_precisao" integer, "p_velocidade" numeric, "p_eta" timestamp with time zone, "p_distancia" numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."registar_posicao"("p_trabalho" "uuid", "p_lat" numeric, "p_lon" numeric, "p_precisao" integer, "p_velocidade" numeric, "p_eta" timestamp with time zone, "p_distancia" numeric) TO "authenticated";
GRANT ALL ON FUNCTION "public"."registar_posicao"("p_trabalho" "uuid", "p_lat" numeric, "p_lon" numeric, "p_precisao" integer, "p_velocidade" numeric, "p_eta" timestamp with time zone, "p_distancia" numeric) TO "service_role";



REVOKE ALL ON FUNCTION "public"."rota_ativa"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."rota_ativa"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."rota_ativa"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."seguimento_simulacao"("p_simulacao" "uuid", "p_aceito" boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."seguimento_simulacao"("p_simulacao" "uuid", "p_aceito" boolean) TO "authenticated";
GRANT ALL ON FUNCTION "public"."seguimento_simulacao"("p_simulacao" "uuid", "p_aceito" boolean) TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_abrir_sessao_funcionario"("p_user" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_abrir_sessao_funcionario"("p_user" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_acesso_temporario"("p_user" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_acesso_temporario"("p_user" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_admin_empresa"("p_user" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_admin_empresa"("p_user" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_admin_empresa_aal"("p_user" "uuid", "p_aal" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_admin_empresa_aal"("p_user" "uuid", "p_aal" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_atualizar_funcionario"("p_empresa" "uuid", "p_alvo" "uuid", "p_autor" "uuid", "p_alt" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_atualizar_funcionario"("p_empresa" "uuid", "p_alvo" "uuid", "p_autor" "uuid", "p_alt" "jsonb") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_atualizar_pedido"("p_id" "uuid", "p_estado" "text", "p_dados" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_atualizar_pedido"("p_id" "uuid", "p_estado" "text", "p_dados" "jsonb") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_auditar"("p_empresa" "uuid", "p_user" "uuid", "p_acao" "text", "p_entidade_id" "text", "p_depois" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_auditar"("p_empresa" "uuid", "p_user" "uuid", "p_acao" "text", "p_entidade_id" "text", "p_depois" "jsonb") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_codigo_email_criar"("p_user" "uuid", "p_sessao" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_codigo_email_criar"("p_user" "uuid", "p_sessao" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_concluir_primeiro_acesso"("p_user" "uuid", "p_senha_empresa" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_concluir_primeiro_acesso"("p_user" "uuid", "p_senha_empresa" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_confirmar_pedido"("p_order_id" "text", "p_chave" "text", "p_valor" numeric, "p_origem" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_confirmar_pedido"("p_order_id" "text", "p_chave" "text", "p_valor" numeric, "p_origem" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_criar_funcionario"("p_empresa" "uuid", "p_user" "uuid", "p_autor" "uuid", "p_nome" "text", "p_email" "text", "p_papel" "public"."papel_funcionario", "p_numero" "text", "p_veiculo" "text", "p_telefone" "text", "p_licenca" "text", "p_permissoes" "text"[], "p_ativo" boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_criar_funcionario"("p_empresa" "uuid", "p_user" "uuid", "p_autor" "uuid", "p_nome" "text", "p_email" "text", "p_papel" "public"."papel_funcionario", "p_numero" "text", "p_veiculo" "text", "p_telefone" "text", "p_licenca" "text", "p_permissoes" "text"[], "p_ativo" boolean) TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_criar_prestador_admin"("p_autor" "uuid", "p_user" "uuid", "p_empresa" "jsonb", "p_admin_nome" "text", "p_admin_email" "text", "p_plano" "text", "p_aprovada" boolean, "p_codigo" "text", "p_expira" timestamp with time zone) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_criar_prestador_admin"("p_autor" "uuid", "p_user" "uuid", "p_empresa" "jsonb", "p_admin_nome" "text", "p_admin_email" "text", "p_plano" "text", "p_aprovada" boolean, "p_codigo" "text", "p_expira" timestamp with time zone) TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_documento_verificado"("p_id" "uuid", "p_ok" boolean, "p_motivo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_documento_verificado"("p_id" "uuid", "p_ok" boolean, "p_motivo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_email_acesso"("p_user" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_email_acesso"("p_user" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_email_acessos"("p_user" "uuid", "p_caixa" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_email_acessos"("p_user" "uuid", "p_caixa" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_email_atribuidos"("p_user" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_email_atribuidos"("p_user" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_email_atribuir"("p_user" "uuid", "p_caixa" "uuid", "p_uid" bigint, "p_alvo" "uuid", "p_de" "text", "p_assunto" "text", "p_nota" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_email_atribuir"("p_user" "uuid", "p_caixa" "uuid", "p_uid" bigint, "p_alvo" "uuid", "p_de" "text", "p_assunto" "text", "p_nota" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_email_caixas"("p_user" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_email_caixas"("p_user" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_email_conceder"("p_user" "uuid", "p_caixa" "uuid", "p_alvo" "uuid", "p_sim" boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_email_conceder"("p_user" "uuid", "p_caixa" "uuid", "p_alvo" "uuid", "p_sim" boolean) TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_email_credenciais"("p_user" "uuid", "p_caixa" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_email_credenciais"("p_user" "uuid", "p_caixa" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_email_credenciais2"("p_user" "uuid", "p_caixa" "uuid", "p_uid" bigint) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_email_credenciais2"("p_user" "uuid", "p_caixa" "uuid", "p_uid" bigint) TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_email_equipa"("p_user" "uuid", "p_caixa" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_email_equipa"("p_user" "uuid", "p_caixa" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_email_gravar"("p_user" "uuid", "p_id" "uuid", "p_dados" "jsonb", "p_senha" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_email_gravar"("p_user" "uuid", "p_id" "uuid", "p_dados" "jsonb", "p_senha" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_email_remover"("p_user" "uuid", "p_caixa" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_email_remover"("p_user" "uuid", "p_caixa" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_email_respondido"("p_user" "uuid", "p_caixa" "uuid", "p_uid" bigint) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_email_respondido"("p_user" "uuid", "p_caixa" "uuid", "p_uid" bigint) TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_emails_enviados_hoje"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_emails_enviados_hoje"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_empresa_definir_senha"("p_id" "uuid", "p_senha" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_empresa_definir_senha"("p_id" "uuid", "p_senha" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_empresa_reposicao"("p_nome" "text", "p_nif" "text", "p_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_empresa_reposicao"("p_nome" "text", "p_nif" "text", "p_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_encerrar_sessoes"("p_alvo" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_encerrar_sessoes"("p_alvo" "uuid") TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."administradores_plataforma" TO "authenticated";
GRANT ALL ON TABLE "public"."administradores_plataforma" TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_equipa_alterar"("p_alvo" "uuid", "p_ativo" boolean, "p_papel" "text", "p_autor" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_equipa_alterar"("p_alvo" "uuid", "p_ativo" boolean, "p_papel" "text", "p_autor" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_equipa_criar"("p_user" "uuid", "p_nome" "text", "p_email" "text", "p_papel" "text", "p_autor" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_equipa_criar"("p_user" "uuid", "p_nome" "text", "p_email" "text", "p_papel" "text", "p_autor" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_equipa_pode_gerir"("p_user" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_equipa_pode_gerir"("p_user" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_exportar_dados"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_exportar_dados"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_funcionario_por_numero"("p_nif" "text", "p_numero" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_funcionario_por_numero"("p_nif" "text", "p_numero" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_here_contar"("p_tipo" "text", "p_max" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_here_contar"("p_tipo" "text", "p_max" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_limite"("p_chave" "text", "p_max" integer, "p_janela_min" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_limite"("p_chave" "text", "p_max" integer, "p_janela_min" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_marcar_email"("p_id" "uuid", "p_resultado" "text", "p_fornecedor_id" "text", "p_erro" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_marcar_email"("p_id" "uuid", "p_resultado" "text", "p_fornecedor_id" "text", "p_erro" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_navios_seguidos"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_navios_seguidos"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_obter_funcionario"("p_empresa" "uuid", "p_alvo" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_obter_funcionario"("p_empresa" "uuid", "p_alvo" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_pedidos_mbway_pendentes"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_pedidos_mbway_pendentes"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_preparar_pedido"("p_cliente" "uuid", "p_encomenda" "text", "p_metodo" "text", "p_telemovel" "text", "p_valor" numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_preparar_pedido"("p_cliente" "uuid", "p_encomenda" "text", "p_metodo" "text", "p_telemovel" "text", "p_valor" numeric) TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_preparar_remocao"("p_empresa" "uuid", "p_alvo" "uuid", "p_autor" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_preparar_remocao"("p_empresa" "uuid", "p_alvo" "uuid", "p_autor" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_registar_bloqueio"("p_funcao" "text", "p_motivo" "text", "p_user" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_registar_bloqueio"("p_funcao" "text", "p_motivo" "text", "p_user" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_registar_prestador"("p_user" "uuid", "p_nome" "text", "p_nif" "text", "p_email" "text", "p_telefone" "text", "p_senha_empresa" "text", "p_admin_nome" "text", "p_admin_email" "text", "p_plano" "text", "p_metodo" "text", "p_referencia" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_registar_prestador"("p_user" "uuid", "p_nome" "text", "p_nif" "text", "p_email" "text", "p_telefone" "text", "p_senha_empresa" "text", "p_admin_nome" "text", "p_admin_email" "text", "p_plano" "text", "p_metodo" "text", "p_referencia" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_renovar_acesso_temporario"("p_autor" "uuid", "p_empresa" "uuid", "p_codigo" "text", "p_expira" timestamp with time zone) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_renovar_acesso_temporario"("p_autor" "uuid", "p_empresa" "uuid", "p_codigo" "text", "p_expira" timestamp with time zone) TO "service_role";



GRANT ALL ON TABLE "public"."emails_fila" TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_reservar_emails"("p_max" integer, "p_reserva_min" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_reservar_emails"("p_max" integer, "p_reserva_min" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_segredo_cron"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_segredo_cron"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_seguimento_marcar"("p_simulacao" "uuid", "p_ok" boolean, "p_erro" "text", "p_saltar" boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_seguimento_marcar"("p_simulacao" "uuid", "p_ok" boolean, "p_erro" "text", "p_saltar" boolean) TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_seguimento_pendentes"("p_limite" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_seguimento_pendentes"("p_limite" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_seguimento_sair"("p_token" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_seguimento_sair"("p_token" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_sessao_reforcada"("p_user" "uuid", "p_session" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_sessao_reforcada"("p_user" "uuid", "p_session" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_utilizador_existe"("p_email" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_utilizador_existe"("p_email" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_validar_documento"("p_codigo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_validar_documento"("p_codigo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_verificar_limite_funcionarios"("p_empresa" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_verificar_limite_funcionarios"("p_empresa" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_webhook_resultado"("p_id" bigint, "p_ok" boolean, "p_erro" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_webhook_resultado"("p_id" bigint, "p_ok" boolean, "p_erro" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_webhooks_pendentes"("p_limite" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_webhooks_pendentes"("p_limite" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_whatsapp_estado"("p_codigo" "text", "p_telefone" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_whatsapp_estado"("p_codigo" "text", "p_telefone" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servico_whatsapp_pedido_humano"("p_telefone" "text", "p_nome" "text", "p_mensagem" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servico_whatsapp_pedido_humano"("p_telefone" "text", "p_nome" "text", "p_mensagem" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."servicos_a_caminho"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."servicos_a_caminho"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."servicos_a_caminho"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."sessao_empresa_ativa"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."sessao_empresa_ativa"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."sessao_empresa_ativa"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."simulacoes_administracao"("p_limite" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."simulacoes_administracao"("p_limite" integer) TO "authenticated";
GRANT ALL ON FUNCTION "public"."simulacoes_administracao"("p_limite" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."simular_preco"("p_empresa" "uuid", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "p_quantidade" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_recolha_km" numeric, "p_servico" "text", "p_descricao" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."simular_preco"("p_empresa" "uuid", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "p_quantidade" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_recolha_km" numeric, "p_servico" "text", "p_descricao" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."simular_preco"("p_empresa" "uuid", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "p_quantidade" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_recolha_km" numeric, "p_servico" "text", "p_descricao" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."site_conteudo"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."site_conteudo"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."site_conteudo"() TO "service_role";
GRANT ALL ON FUNCTION "public"."site_conteudo"() TO "anon";



REVOKE ALL ON FUNCTION "public"."sou_admin_plataforma"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."sou_admin_plataforma"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."sou_admin_plataforma"() TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."tarifa_suplementos" TO "authenticated";
GRANT ALL ON TABLE "public"."tarifa_suplementos" TO "service_role";



REVOKE ALL ON FUNCTION "public"."suplemento_decidir"("p_suplemento" "uuid", "p_decisao" "text", "p_motivo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."suplemento_decidir"("p_suplemento" "uuid", "p_decisao" "text", "p_motivo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."suplemento_decidir"("p_suplemento" "uuid", "p_decisao" "text", "p_motivo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tarifa_decidir"("p_tarifa" "uuid", "p_decisao" "text", "p_motivo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tarifa_decidir"("p_tarifa" "uuid", "p_decisao" "text", "p_motivo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tarifa_decidir"("p_tarifa" "uuid", "p_decisao" "text", "p_motivo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."tarifa_guardar"("p_dados" "jsonb", "p_base" "uuid", "p_submeter" boolean, "p_motivo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tarifa_guardar"("p_dados" "jsonb", "p_base" "uuid", "p_submeter" boolean, "p_motivo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."tarifa_guardar"("p_dados" "jsonb", "p_base" "uuid", "p_submeter" boolean, "p_motivo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."terminar_percurso"("p_trabalho" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."terminar_percurso"("p_trabalho" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."terminar_percurso"("p_trabalho" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."terminar_sessao_empresa"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."terminar_sessao_empresa"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."terminar_sessao_empresa"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."testar_preco"("p_empresa" "uuid", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "p_quantidade" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_recolha_km" numeric, "p_servico" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."testar_preco"("p_empresa" "uuid", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "p_quantidade" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_recolha_km" numeric, "p_servico" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."testar_preco"("p_empresa" "uuid", "p_origem" "text", "p_destino" "text", "p_tipo_carga" "text", "p_quantidade" integer, "p_peso_kg" numeric, "p_volume_m3" numeric, "p_recolha_km" numeric, "p_servico" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."testar_webhook"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."testar_webhook"() TO "service_role";
GRANT ALL ON FUNCTION "public"."testar_webhook"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."tipo_conta"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."tipo_conta"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."tipo_conta"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."transitar_encomenda"("p_encomenda" "uuid", "p_para" "public"."estado_encomenda", "p_nota" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."transitar_encomenda"("p_encomenda" "uuid", "p_para" "public"."estado_encomenda", "p_nota" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."transitar_encomenda"("p_encomenda" "uuid", "p_para" "public"."estado_encomenda", "p_nota" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."usar_codigo_reserva"("p_codigo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."usar_codigo_reserva"("p_codigo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."usar_codigo_reserva"("p_codigo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."validar_empresa"("p_nome" "text", "p_nif" "text", "p_senha" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."validar_empresa"("p_nome" "text", "p_nif" "text", "p_senha" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."validar_empresa"("p_nome" "text", "p_nif" "text", "p_senha" "text") TO "service_role";
GRANT ALL ON FUNCTION "public"."validar_empresa"("p_nome" "text", "p_nif" "text", "p_senha" "text") TO "anon";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."tarifas_veiculos" TO "authenticated";
GRANT ALL ON TABLE "public"."tarifas_veiculos" TO "service_role";



REVOKE ALL ON FUNCTION "public"."veiculo_decidir"("p_veiculo" "uuid", "p_decisao" "text", "p_motivo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."veiculo_decidir"("p_veiculo" "uuid", "p_decisao" "text", "p_motivo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."veiculo_decidir"("p_veiculo" "uuid", "p_decisao" "text", "p_motivo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."ver_config_pagamentos"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."ver_config_pagamentos"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."ver_config_pagamentos"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."ver_webhook"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."ver_webhook"() TO "service_role";
GRANT ALL ON FUNCTION "public"."ver_webhook"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."viatura_nova_versao"("p_base" "uuid", "p_dados" "jsonb", "p_motivo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."viatura_nova_versao"("p_base" "uuid", "p_dados" "jsonb", "p_motivo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."viatura_nova_versao"("p_base" "uuid", "p_dados" "jsonb", "p_motivo" "text") TO "service_role";
























GRANT ALL ON TABLE "public"."acessos_temporarios" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."armazens" TO "authenticated";
GRANT ALL ON TABLE "public"."armazens" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."auditoria" TO "authenticated";
GRANT ALL ON TABLE "public"."auditoria" TO "service_role";



GRANT ALL ON SEQUENCE "public"."auditoria_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."auditoria_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."avaliacoes_prestador" TO "authenticated";
GRANT ALL ON TABLE "public"."avaliacoes_prestador" TO "service_role";



GRANT ALL ON TABLE "public"."caixas_email" TO "service_role";



GRANT ALL ON TABLE "public"."caixas_email_acesso" TO "service_role";



GRANT ALL ON TABLE "public"."chat_grupo_membros" TO "service_role";



GRANT ALL ON TABLE "public"."chat_grupos" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."cliente_notas" TO "authenticated";
GRANT ALL ON TABLE "public"."cliente_notas" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."clientes" TO "authenticated";
GRANT ALL ON TABLE "public"."clientes" TO "service_role";



GRANT ALL ON TABLE "public"."codigos_email" TO "service_role";



GRANT ALL ON TABLE "public"."codigos_reserva" TO "service_role";



GRANT ALL ON TABLE "public"."comprovativos_terreno_fotos" TO "service_role";
GRANT SELECT ON TABLE "public"."comprovativos_terreno_fotos" TO "authenticated";



GRANT ALL ON SEQUENCE "public"."comprovativos_terreno_fotos_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."comprovativos_terreno_fotos_id_seq" TO "service_role";



GRANT ALL ON TABLE "public"."contadores" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."declaracoes_carga" TO "authenticated";
GRANT ALL ON TABLE "public"."declaracoes_carga" TO "service_role";



GRANT ALL ON TABLE "public"."dispositivos_confiaveis" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."documentos" TO "authenticated";
GRANT ALL ON TABLE "public"."documentos" TO "service_role";



GRANT ALL ON TABLE "public"."documentos_eventos" TO "service_role";
GRANT SELECT ON TABLE "public"."documentos_eventos" TO "authenticated";



GRANT ALL ON SEQUENCE "public"."documentos_eventos_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."documentos_eventos_id_seq" TO "service_role";



GRANT ALL ON TABLE "public"."documentos_numeracao" TO "service_role";



GRANT ALL ON TABLE "public"."email_atribuicoes" TO "service_role";



GRANT ALL ON TABLE "public"."empresa_pagamentos_config" TO "service_role";



GRANT ALL ON TABLE "public"."empresa_segredos" TO "service_role";



GRANT ALL ON TABLE "public"."empresas_disponiveis" TO "service_role";



GRANT ALL ON TABLE "public"."empresas_marca" TO "service_role";



GRANT ALL ON TABLE "public"."encomenda_declaracoes" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."encomenda_historico" TO "authenticated";
GRANT ALL ON TABLE "public"."encomenda_historico" TO "service_role";



GRANT ALL ON SEQUENCE "public"."encomenda_historico_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."encomenda_historico_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."encomenda_transicoes" TO "authenticated";
GRANT ALL ON TABLE "public"."encomenda_transicoes" TO "service_role";



GRANT ALL ON TABLE "public"."encomendas_diretas_anexos" TO "service_role";
GRANT SELECT ON TABLE "public"."encomendas_diretas_anexos" TO "authenticated";



GRANT ALL ON SEQUENCE "public"."encomendas_diretas_anexos_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."encomendas_diretas_anexos_id_seq" TO "service_role";



GRANT ALL ON TABLE "public"."encomendas_diretas_historico" TO "service_role";
GRANT SELECT ON TABLE "public"."encomendas_diretas_historico" TO "authenticated";



GRANT ALL ON SEQUENCE "public"."encomendas_diretas_historico_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."encomendas_diretas_historico_id_seq" TO "service_role";



GRANT ALL ON TABLE "public"."encomendas_origem_local" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."entregas" TO "authenticated";
GRANT ALL ON TABLE "public"."entregas" TO "service_role";



GRANT ALL ON TABLE "public"."eventos_saida" TO "service_role";
GRANT SELECT ON TABLE "public"."eventos_saida" TO "authenticated";



GRANT ALL ON SEQUENCE "public"."eventos_saida_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."eventos_saida_id_seq" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."faturas_plataforma" TO "authenticated";
GRANT ALL ON TABLE "public"."faturas_plataforma" TO "service_role";



GRANT ALL ON TABLE "public"."here_uso" TO "service_role";



GRANT ALL ON TABLE "public"."integracoes_webhook" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."manifesto_encomendas" TO "authenticated";
GRANT ALL ON TABLE "public"."manifesto_encomendas" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."manifestos" TO "authenticated";
GRANT ALL ON TABLE "public"."manifestos" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."navios_posicoes" TO "authenticated";
GRANT ALL ON TABLE "public"."navios_posicoes" TO "service_role";



GRANT ALL ON TABLE "public"."navios_rota" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."navios_seguidos" TO "authenticated";
GRANT ALL ON TABLE "public"."navios_seguidos" TO "service_role";



GRANT ALL ON TABLE "public"."ocorrencia_registos" TO "service_role";



GRANT ALL ON SEQUENCE "public"."ocorrencia_registos_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."ocorrencia_registos_id_seq" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."pagamentos" TO "authenticated";
GRANT ALL ON TABLE "public"."pagamentos" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."pedidos_cliente" TO "authenticated";
GRANT ALL ON TABLE "public"."pedidos_cliente" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."pedidos_pagamento" TO "authenticated";
GRANT ALL ON TABLE "public"."pedidos_pagamento" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."planos" TO "authenticated";
GRANT ALL ON TABLE "public"."planos" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."prestador_classificacao" TO "authenticated";
GRANT ALL ON TABLE "public"."prestador_classificacao" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."recibos_armazem" TO "authenticated";
GRANT ALL ON TABLE "public"."recibos_armazem" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."regras_conformidade" TO "authenticated";
GRANT ALL ON TABLE "public"."regras_conformidade" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."regras_financeiras" TO "authenticated";
GRANT ALL ON TABLE "public"."regras_financeiras" TO "service_role";



GRANT ALL ON TABLE "public"."seguimento_simulacoes" TO "service_role";



GRANT ALL ON TABLE "public"."sessoes_empresa" TO "service_role";



GRANT ALL ON TABLE "public"."sessoes_reserva" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."site_definicoes" TO "authenticated";
GRANT ALL ON TABLE "public"."site_definicoes" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."site_publicacoes" TO "authenticated";
GRANT ALL ON TABLE "public"."site_publicacoes" TO "service_role";



GRANT ALL ON SEQUENCE "public"."tarifas_gerais_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."tarifas_gerais_seq" TO "service_role";



GRANT ALL ON TABLE "public"."tarifas_historico" TO "service_role";
GRANT SELECT ON TABLE "public"."tarifas_historico" TO "authenticated";



GRANT ALL ON SEQUENCE "public"."tarifas_historico_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."tarifas_historico_id_seq" TO "service_role";



GRANT ALL ON TABLE "public"."tentativas_gate" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."ticket_mensagens" TO "authenticated";
GRANT ALL ON TABLE "public"."ticket_mensagens" TO "service_role";



GRANT ALL ON SEQUENCE "public"."ticket_mensagens_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."ticket_mensagens_id_seq" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."tickets" TO "authenticated";
GRANT ALL ON TABLE "public"."tickets" TO "service_role";



GRANT ALL ON TABLE "public"."trabalhos_seguimento" TO "service_role";
GRANT SELECT ON TABLE "public"."trabalhos_seguimento" TO "authenticated";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."veiculos" TO "authenticated";
GRANT ALL ON TABLE "public"."veiculos" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."viagens_elolog" TO "authenticated";
GRANT ALL ON TABLE "public"."viagens_elolog" TO "service_role";



GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLE "public"."viagens_maritimas" TO "authenticated";
GRANT ALL ON TABLE "public"."viagens_maritimas" TO "service_role";



GRANT ALL ON TABLE "public"."whatsapp_conversas" TO "service_role";









ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "service_role";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "service_role";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT SELECT,INSERT,REFERENCES,DELETE,TRIGGER,MAINTAIN,UPDATE ON TABLES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "service_role";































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
