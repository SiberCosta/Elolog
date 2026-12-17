-- Tarefas automáticas completas no repositório (auditoria 17/12: AUD-031, parte de AUD-069).
-- A produção tem 8 tarefas pg_cron, mas private.agendar_tarefas (linha de base) só criava 3 (emails, pagamentos, limpeza)
-- e a conformidade é criada pela sua própria migração. As outras 4 foram criadas à mão no SQL Editor:
--   elolog-seguimento  23 * * * *     seguimento de viagens (Edge Function seguimento, ação processar)
--   elolog-terreno     */5 * * * *    alertas de atraso/sem sinal do terreno, só com seguimentos abertos
--   elolog-webhooks    */2 * * * *    entrega de webhooks, só com eventos pendentes
--   elolog-automacao   */15 * * * *   avisos automáticos da plataforma (ignora ELO_DEMO desde 20261216000000)
-- Esta migração:
--  1. agendar_tarefas passa a criar as 8 tarefas (mesmos nomes, horários e comandos da produção a 17/12/2026);
--  2. um bloco idempotente cria/atualiza as 5 tarefas extra SÓ se já houver tarefas agendadas (cofre com url_projeto),
--     ou seja, na produção. Na base descartável do CI nada é agendado (a automação não corre a meio dos testes).
-- Na produção os comandos são iguais aos atuais: cron.schedule com o mesmo nome só substitui pelo mesmo conteúdo.
-- As funções navios-ais e navios-mst ficam no repositório sem tarefa, como na produção (são chamadas à mão).

create or replace function private.agendar_tarefas(p_url text) returns text
  language plpgsql security definer set search_path to '' as $_$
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
  perform private.agendar_tarefas_extra();
  return 'Tarefas agendadas: emails (5 min), pagamentos (10 min), webhooks (2 min), terreno (5 min), automação (15 min), '
      || 'seguimento (de hora a hora), conformidade (diária 07:10 UTC), limpeza diária.';
end $_$;

-- As 5 tarefas que não chamavam o cofre na criação. Separada para a migração a poder chamar sem mexer no cofre.
create or replace function private.agendar_tarefas_extra() returns void
  language plpgsql security definer set search_path to '' as $_$
begin
  perform cron.schedule('elolog-seguimento', '23 * * * *', $c$select private.chamar_funcao('seguimento', '{"acao":"processar"}'::jsonb)$c$);
  perform cron.schedule('elolog-terreno', '*/5 * * * *',
    $c$select private.alertas_terreno() where exists (select 1 from public.trabalhos_seguimento where terminado_em is null)$c$);
  perform cron.schedule('elolog-webhooks', '*/2 * * * *',
    $c$select private.chamar_funcao('webhooks') where exists (select 1 from public.eventos_saida where estado = 'pendente' and proxima_em <= now())$c$);
  perform cron.schedule('elolog-automacao', '*/15 * * * *', $c$select private.automacao_plataforma()$c$);
  perform cron.schedule('elolog-conformidade', '10 7 * * *', $c$select private.conformidade_avisar()$c$);
end $_$;

alter function private.agendar_tarefas(text) owner to postgres;
alter function private.agendar_tarefas_extra() owner to postgres;
revoke all on function private.agendar_tarefas(text) from public, anon, authenticated;
revoke all on function private.agendar_tarefas_extra() from public, anon, authenticated;

do $$
begin
  -- Ifs encadeados: sem a extensão do cofre o esquema vault não existe e a consulta nem podia ser preparada.
  if exists (select 1 from pg_extension where extname = 'pg_cron') and exists (select 1 from pg_extension where extname = 'supabase_vault') then
    if exists (select 1 from vault.secrets where name = 'url_projeto') then
      perform private.agendar_tarefas_extra();
    end if;
  end if;
end $$;
