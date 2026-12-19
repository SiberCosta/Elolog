-- Teste 96: migração 20261219200000 (CRM de recuperação de simulações). Usa os dados sintéticos (cliente, prestador com tarifa
-- Lisboa → São Tomé a 250 €/m³, administrador da plataforma). Cobre os testes pedidos: simulação iniciada e abandonada,
-- concluída sem escolha, cliente que regressa e escolhe, cliente que recusa, contactos duplicados, falhas de envio,
-- permissões e integridade dos dados e do histórico. Transação desfeita no fim.
begin;
do $teste$
declare
  ad constant uuid := 'a0000000-0000-4000-8000-000000000001';  -- administrador da plataforma (papel admin)
  op constant uuid := 'a0000000-0000-4000-8000-000000000095';  -- membro da plataforma com papel operador
  fa constant uuid := 'e0000000-0000-4000-8000-000000000005';  -- financeiro do prestador
  c1 constant uuid := 'c0000000-0000-4000-8000-000000000001';  -- cliente
  em constant uuid := 'b0000000-0000-4000-8000-000000000001';  -- prestador com tarifa
  s1 constant uuid := '95000000-0000-4000-8000-000000000001';  -- abandonada sem consentimento
  s2 constant uuid := '95000000-0000-4000-8000-000000000002';  -- abandonada com consentimento (sequência)
  s3 constant uuid := '95000000-0000-4000-8000-000000000003';  -- cliente regressa e escolhe
  s4 constant uuid := '95000000-0000-4000-8000-000000000004';  -- depois da oposição
  o text := ''; ok int := 0; falhas int := 0; r text; n int; m int; j jsonb; t timestamptz; prop0 int; enc0 int; preco0 numeric;
begin
  execute $f$ create function pg_temp.chama(p_user uuid, p_sql text) returns text language plpgsql as $b$
  declare v text; begin
    if p_user is null then perform set_config('request.jwt.claims', '', true); set local role anon;
    else perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
         set local role authenticated; end if;
    begin execute p_sql into v; v := 'OK:' || coalesce(v, ''); exception when others then v := 'ERRO:' || sqlerrm; end;
    reset role; perform set_config('request.jwt.claims', '', true);
    return v; end $b$ $f$;
  grant execute on function pg_temp.chama(uuid, text) to authenticated, anon;
  insert into auth.users (id, email) values (op, 'operador95@teste.invalid');
  insert into public.administradores_plataforma (user_id, nome, email, papel, ativo) values (op, 'Operador 95', 'operador95@teste.invalid', 'operador', true);
  update public.crm_configuracao set hora_inicio = 0, hora_fim = 24 where id;   -- o teste não depende da hora a que corre
  insert into public.simulacoes (id, codigo, cliente_id, origem, destino, tipo_carga, quantidade, peso_kg, volume_m3, estado)
    select x, 'SM-95-' || right(x::text, 1), c1, 'Lisboa', 'São Tomé', 'carga', 1, 10, 2, 'rascunho' from unnest(array[s1, s2, s3, s4]) x;
  select count(*) into prop0 from public.propostas; select count(*) into enc0 from public.encomendas;
  select preco_estimado into preco0 from public.simulacoes where id = s1;

  -- 1: só o dono da simulação envia sinais
  r := pg_temp.chama(fa, format($$select public.simulacao_sinal(%L, 'ativo')::text$$, s1)) || '|' || pg_temp.chama(null, format($$select public.simulacao_sinal(%L, 'ativo')::text$$, s1));
  o := o || E'\n1 sinal alheio: ' || left(r, 90); if r like 'ERRO:Sem permissão%|ERRO:permission denied%' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 2: propostas vistas: o servidor calcula-as com as tarifas reais (2 m³ × 250 € = 500 €), nunca o cliente
  r := pg_temp.chama(c1, format($$select public.simulacao_sinal(%L, 'propostas_vistas', '{"propostas":[{"preco":1}]}')::text$$, s1));
  select dados into j from public.simulacao_atividade where simulacao_id = s1 and tipo = 'propostas_vistas';
  o := o || E'\n2 propostas vistas: ' || r || ' ' || left(coalesce(j::text, '-'), 120);
  if r = 'OK:true' and exists (select 1 from jsonb_array_elements(j -> 'propostas') x where x ->> 'prestador_id' = em::text and (x ->> 'preco')::numeric = 500)
     and not exists (select 1 from jsonb_array_elements(j -> 'propostas') x where (x ->> 'preco')::numeric = 1)
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 3: em utilização (atividade recente): não é abandono
  n := private.crm_detetar_abandonos();
  o := o || E'\n3 em utilização: ' || n; if n = 0 and not exists (select 1 from public.seguimento_simulacoes where simulacao_id = s1) then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 4: concluída sem escolha e sem atividade há 40 min: abandonada, sem consentimento → só CRM e lembrete na app, sem email
  update public.simulacao_atividade set created_at = now() - interval '40 minutes' where simulacao_id = s1;
  n := private.crm_detetar_abandonos();
  select count(*) into m from public.notificacoes where user_id = c1 and tipo = 'recuperacao_lembrete' and referencia_id = s1;
  o := o || E'\n4 abandonada: ' || n || '/' || m;
  if n = 1 and m = 1 and exists (select 1 from public.seguimento_simulacoes where simulacao_id = s1 and fluxo = 'recuperacao' and crm_estado = 'abandonada'
       and estado = 'inativo' and proximo_envio is null and abandonada_em < now() - interval '39 minutes')
     and not exists (select 1 from public.emails_fila where notificacao_id in (select id from public.notificacoes where referencia_id = s1))
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 5: sem consentimento não sai nenhum email; detetar de novo não repete nada
  n := private.crm_detetar_abandonos();
  select count(*) into m from public.notificacoes where user_id = c1 and tipo = 'recuperacao_lembrete';
  o := o || E'\n5 sem email e sem repetir: ' || n || '/' || m;
  if n = 0 and m = 1 and not exists (select 1 from public.servico_recuperacao_pendentes(50)) then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 6: com consentimento explícito: o 1.º email fica na hora (30 min depois de sair)
  r := pg_temp.chama(c1, format($$select public.seguimento_recuperacao(%L, true)::text$$, s2))
       || '|' || pg_temp.chama(c1, format($$select public.simulacao_sinal(%L, 'propostas_vistas')::text$$, s2));
  update public.simulacao_atividade set created_at = now() - interval '35 minutes' where simulacao_id = s2;
  perform private.crm_detetar_abandonos();
  create temp table p95 as select * from public.servico_recuperacao_pendentes(50);
  o := o || E'\n6 consentimento: ' || r || ' pendentes=' || (select count(*) from p95);
  if r = 'OK:true|OK:true' and (select count(*) from p95) = 1 and (select passo = 1 and simulacao_id = s2 and jsonb_array_length(propostas_vistas) >= 1 from p95)
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 7: contactos duplicados: reservado, não volta a sair; marcar duas vezes o mesmo passo não duplica
  r := public.servico_recuperacao_marcar(s2, 1, true, 'Lembrete') || '|' || public.servico_recuperacao_marcar(s2, 1, true, 'Lembrete');
  select count(*) into n from public.crm_contactos where simulacao_id = s2 and canal = 'email' and resultado = 'enviado';
  o := o || E'\n7 duplicados: ' || r || ' emails=' || n;
  if r = 'enviado|ignorado' and n = 1 and not exists (select 1 from public.servico_recuperacao_pendentes(50))
     and (select passo = 1 and estado = 'ativo' and proximo_envio = abandonada_em + interval '1440 minutes' from public.seguimento_simulacoes where simulacao_id = s2)
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 8: no máximo 1 email automático por cliente em 24 h, mesmo com o passo seguinte na hora
  update public.seguimento_simulacoes set proximo_envio = now() - interval '1 minute' where simulacao_id = s2;
  n := (select count(*) from public.servico_recuperacao_pendentes(50));
  update public.crm_contactos set created_at = now() - interval '25 hours' where simulacao_id = s2 and canal = 'email';
  update public.seguimento_simulacoes set proximo_envio = now() - interval '1 minute' where simulacao_id = s2;
  drop table p95; create temp table p95 as select * from public.servico_recuperacao_pendentes(50);
  o := o || E'\n8 limite 24 h: ' || n || ' depois=' || (select count(*) from p95);
  if n = 0 and (select count(*) from p95) = 1 and (select passo = 2 and exists (select 1 from jsonb_array_elements(propostas_agora) x where (x ->> 'preco')::numeric = 500) from p95)
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 9: falhas no envio: repete em 1 h e ao fim de 3 fica «falhou» (visível no CRM), sem avançar sozinha
  r := public.servico_recuperacao_marcar(s2, 2, false, 'Propostas', 'rede');
  t := (select proximo_envio from public.seguimento_simulacoes where simulacao_id = s2);
  r := r || '|' || public.servico_recuperacao_marcar(s2, 2, false, 'Propostas', 'rede') || '|' || public.servico_recuperacao_marcar(s2, 2, false, 'Propostas', 'rede');
  select count(*) into n from public.crm_contactos where simulacao_id = s2 and resultado = 'falhou';
  o := o || E'\n9 falhas: ' || r || ' registos=' || n;
  if r = 'repetir|repetir|falhou' and n = 3 and t > now() + interval '50 minutes'
     and (select estado = 'falhou' and passo = 1 and proximo_envio is null from public.seguimento_simulacoes where simulacao_id = s2)
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 10: cliente que regressa: passa a «interessado»; ao escolher prestador fica «recuperada» e não recebe mais nada
  r := pg_temp.chama(c1, format($$select public.seguimento_recuperacao(%L, true)::text$$, s3)) || '|' || pg_temp.chama(c1, format($$select public.simulacao_sinal(%L, 'propostas_vistas')::text$$, s3));
  update public.simulacao_atividade set created_at = now() - interval '2 hours' where simulacao_id = s3;
  perform private.crm_detetar_abandonos();
  r := r || '|' || pg_temp.chama(c1, format($$select public.simulacao_sinal(%L, 'retomou')::text$$, s3));
  r := r || '|' || coalesce((select crm_estado from public.seguimento_simulacoes where simulacao_id = s3), '-');
  r := r || '|' || pg_temp.chama(c1, format($$select (public.enviar_simulacao(%L, %L)).estado::text$$, s3, em));
  o := o || E'\n10 regressa e escolhe: ' || left(r, 160);
  if r like 'OK:true|OK:true|OK:true|interessado|%'
     and (select crm_estado = 'recuperada' and estado = 'saiu' and recuperada_em is not null and proximo_envio is null from public.seguimento_simulacoes where simulacao_id = s3)
     and not exists (select 1 from public.servico_recuperacao_pendentes(50) x where x.simulacao_id = s3)
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 11: «deixar de receber» na ligação do email: sai da sequência e fica no histórico
  update public.seguimento_simulacoes set estado = 'ativo', tentativas = 0, proximo_envio = now() + interval '1 day' where simulacao_id = s2;
  r := public.servico_seguimento_sair((select token from public.seguimento_simulacoes where simulacao_id = s2))::text;
  o := o || E'\n11 deixar de receber: ' || r;
  if r = 'true' and (select estado = 'cancelado' and not rec_consentimento from public.seguimento_simulacoes where simulacao_id = s2)
     and exists (select 1 from public.crm_contactos where simulacao_id = s2 and resultado = 'recusou')
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 12: cliente que recusa no perfil: sem lembretes, sem emails, sem novo consentimento
  r := pg_temp.chama(c1, $$select (public.gravar_preferencias_comunicacao('{"oposicao_marketing":true}') ->> 'oposicao_marketing')$$)
       || '|' || pg_temp.chama(c1, format($$select public.seguimento_recuperacao(%L, true)::text$$, s4))
       || '|' || pg_temp.chama(c1, format($$select public.simulacao_sinal(%L, 'propostas_vistas')::text$$, s4));
  update public.simulacao_atividade set created_at = now() - interval '1 hour' where simulacao_id = s4;
  perform private.crm_detetar_abandonos();
  o := o || E'\n12 recusa: ' || r;
  if r = 'OK:true|OK:false|OK:true'
     and (select crm_estado = 'abandonada' and estado = 'inativo' from public.seguimento_simulacoes where simulacao_id = s4)
     and not exists (select 1 from public.notificacoes where referencia_id = s4 and tipo = 'recuperacao_lembrete')
     and not exists (select 1 from public.seguimento_simulacoes where user_id = c1 and estado = 'ativo')
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 13: pedir assistência: contacto pendente no CRM e aviso à equipa; repetir no mesmo minuto não duplica
  r := pg_temp.chama(c1, format($$select public.pedir_assistencia_simulacao(%L, 'Não sei qual escolher.')::text$$, s1))
       || '|' || pg_temp.chama(c1, format($$select public.pedir_assistencia_simulacao(%L, null)::text$$, s1));
  select count(*) into n from public.crm_contactos where simulacao_id = s1 and resultado = 'pediu_assistencia';
  select count(*) into m from public.notificacoes where para_plataforma and tipo = 'crm_assistencia' and referencia_id = s1;
  o := o || E'\n13 assistência: ' || r || ' ' || n || '/' || m;
  if r = 'OK:true|OK:true' and n = 1 and m = 1 and (select crm_estado = 'contacto_pendente' from public.seguimento_simulacoes where simulacao_id = s1)
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 14: permissões: cliente, prestador e anónimo não chegam ao CRM; o cliente não lê as tabelas; o serviço só com service_role
  r := pg_temp.chama(c1, $$select public.crm_resumo(30)::text$$) || '|' || pg_temp.chama(fa, $$select count(*)::text from public.crm_lista()$$)
       || '|' || pg_temp.chama(null, $$select public.crm_resumo(30)::text$$) || '|' || pg_temp.chama(c1, $$select count(*)::text from public.crm_contactos$$)
       || '|' || pg_temp.chama(c1, $$select count(*)::text from public.servico_recuperacao_pendentes(5)$$)
       || '|' || pg_temp.chama(c1, $$select count(*)::text from public.simulacao_atividade$$);
  o := o || E'\n14 permissões: ' || left(r, 220);
  if r like 'ERRO:Sem permissão%|ERRO:Sem permissão%|ERRO:permission denied%|ERRO:permission denied%|ERRO:permission denied%|ERRO:permission denied%'
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 15: operador trabalha o CRM mas não muda a sequência; o administrador muda, com validação
  r := pg_temp.chama(op, $$select (public.crm_resumo(30) ->> 'abandonadas')$$)
       || '|' || pg_temp.chama(op, $$select public.crm_configuracao_gravar('{"passos":[{"passo":1,"minutos":30,"ativo":true},{"passo":2,"minutos":1440,"ativo":true},{"passo":3,"minutos":2880,"ativo":true},{"passo":4,"minutos":5760,"ativo":true},{"passo":5,"minutos":10080,"ativo":true}]}')::text$$)
       || '|' || pg_temp.chama(ad, $$select public.crm_configuracao_gravar('{"passos":[{"passo":1,"minutos":60,"ativo":true},{"passo":2,"minutos":30,"ativo":true},{"passo":3,"minutos":2880,"ativo":true},{"passo":4,"minutos":5760,"ativo":true},{"passo":5,"minutos":10080,"ativo":true}]}')::text$$)
       || '|' || pg_temp.chama(ad, $$select (public.crm_configuracao_gravar('{"passos":[{"passo":1,"minutos":30,"ativo":true},{"passo":2,"minutos":1440,"ativo":true},{"passo":3,"minutos":2880,"ativo":false},{"passo":4,"minutos":5760,"ativo":true},{"passo":5,"minutos":10080,"ativo":true}]}') -> 'passos' -> 2 ->> 'ativo')$$);
  o := o || E'\n15 configuração: ' || left(r, 200);
  if r like 'OK:4|ERRO:Só o administrador%|ERRO:Os atrasos têm de crescer%|OK:false' and (private.crm_proximo_passo(2)).passo = 4
     and exists (select 1 from public.auditoria where acao = 'crm_configuracao' and user_id = ad)
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 16: registo manual (WhatsApp) com responsável, resultado e próximo contacto; estados «recuperada»/«convertida» não se põem à mão
  r := pg_temp.chama(op, format($$select (public.crm_registar_contacto(%L, 'whatsapp', 'interessado', 'Vai decidir amanhã.', now() + interval '1 day') is not null)::text$$, s1))
       || '|' || pg_temp.chama(op, format($$select public.crm_atualizar(%L, '{"crm_estado":"recuperada"}')::text$$, s1))
       || '|' || pg_temp.chama(op, format($$select public.crm_atualizar(%L, jsonb_build_object('motivo_abandono', 'preco', 'responsavel_id', %L))->>'crm_estado'$$, s1, ad));
  o := o || E'\n16 contacto manual: ' || left(r, 200);
  if r like 'OK:true|ERRO:Estado inválido%|OK:em_negociacao'
     and (select responsavel_id = ad and motivo_abandono = 'preco' and proximo_contacto > now() from public.seguimento_simulacoes where simulacao_id = s1)
     and exists (select 1 from public.crm_contactos where simulacao_id = s1 and canal = 'whatsapp' and autor_id = op and resumo = 'Vai decidir amanhã.')
     and exists (select 1 from public.auditoria where acao = 'crm_atualizar' and entidade_id = s1::text and antes ->> 'motivo_abandono' is null and depois ->> 'motivo_abandono' = 'preco')
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 17: conversão: a simulação recuperada que dá encomenda conta como convertida (e entra nas boas-vindas, como antes)
  update public.simulacoes set estado = 'convertida' where id = s3;
  r := pg_temp.chama(ad, $$select public.crm_resumo(30)::text$$);
  j := substr(r, 4)::jsonb;
  o := o || E'\n17 indicadores: ' || left(r, 260);
  if (select crm_estado = 'convertida' and fluxo = 'boas_vindas' and convertida_em is not null from public.seguimento_simulacoes where simulacao_id = s3)
     and (j ->> 'abandonadas')::int = 4 and (j ->> 'recuperadas')::int = 1 and (j ->> 'conversoes')::int = 1 and (j ->> 'taxa_recuperacao')::numeric = 25.0
     and (j ->> 'falhas')::int = 0 and (j ->> 'negociacao')::int = 1
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 18: lista com pesquisa e filtros, ficha com histórico completo
  r := pg_temp.chama(op, $$select count(*)::text from public.crm_lista(null, 'SM-95', null, 90, 200)$$)
       || '|' || pg_temp.chama(op, $$select count(*)::text from public.crm_lista('em_negociacao', null, null, 90, 200)$$)
       || '|' || pg_temp.chama(op, format($$select jsonb_array_length(public.crm_ficha(%L) -> 'contactos')::text$$, s1))
       || '|' || pg_temp.chama(op, format($$select ((public.crm_ficha(%L) -> 'propostas_vistas' -> 'lista' -> 0 ->> 'preco')::numeric)::int::text$$, s1));
  o := o || E'\n18 lista e ficha: ' || r;
  if r = 'OK:4|OK:1|OK:3|OK:500' then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 19: integridade: nenhuma proposta, preço ou encomenda criada ou alterada pelo CRM; nada convertido automaticamente
  select count(*) into n from public.propostas; select count(*) into m from public.encomendas;
  o := o || E'\n19 integridade: ' || n || '/' || m;
  if n = prop0 and m = enc0 and (select preco_estimado is not distinct from preco0 and estado = 'rascunho' from public.simulacoes where id = s1)
     and (select count(*) from public.simulacoes where id in (s1, s2, s4) and estado = 'rascunho') = 3
  then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  -- 20: as funções existentes da nutrição continuam a ignorar a recuperação
  update public.seguimento_simulacoes set estado = 'ativo', proximo_envio = now() - interval '1 minute' where simulacao_id = s4;
  n := (select count(*) from public.servico_seguimento_pendentes(50) x where x.simulacao_id = s4);
  o := o || E'\n20 nutrição separada: ' || n;
  if n = 0 then ok := ok + 1; else falhas := falhas + 1; o := o || ' FALHA'; end if;
  raise exception 'RELATORIO ok=% falhas=% %', ok, falhas, o;
end $teste$;
rollback;
