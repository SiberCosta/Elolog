-- Elolog — dados SINTÉTICOS para a base de testes do CI (job testes-sql). Nunca aplicar na produção.
-- Aplicado depois de supabase/migrations (linha de base) e supabase/seed.sql. Só usa o esquema da linha de base e o
-- comportamento atual (prestacao_minima, regras de private.encomenda_falta); nada dos módulos propostos.
-- Pessoas e empresas fictícias, emails em .invalid. Sem regra de comissão: só existe quando o administrador a configura.
\set ON_ERROR_STOP 1
do $guarda$ begin
  if (select count(*) from public.empresas) > 0 then
    raise exception 'Recusado: a base já tem empresas (%). Estes dados só entram numa base de teste vazia.', (select count(*) from public.empresas);
  end if;
end $guarda$;
begin;
insert into auth.users (id, email) values
  ('e0000000-0000-4000-8000-000000000001','admin@transportes-teste.invalid'),
  ('e0000000-0000-4000-8000-000000000002','operador@transportes-teste.invalid'),
  ('e0000000-0000-4000-8000-000000000003','armazem@transportes-teste.invalid'),
  ('e0000000-0000-4000-8000-000000000004','terreno@transportes-teste.invalid'),
  ('e0000000-0000-4000-8000-000000000005','financeiro@transportes-teste.invalid'),
  ('c0000000-0000-4000-8000-000000000001','cliente@teste.invalid'),
  ('a0000000-0000-4000-8000-000000000001','plataforma@teste.invalid');
insert into public.administradores_plataforma (user_id, nome, email, papel, ativo)
  values ('a0000000-0000-4000-8000-000000000001','Equipa Teste','plataforma@teste.invalid','admin',true);
set local session_replication_role = replica;   -- dados de partida: sem notificações nem auditoria
insert into public.empresas (id, nome, nome_comercial, nif, email, estado, cidade, aprovada_em)
  values ('b0000000-0000-4000-8000-000000000001','Transportes Teste Lda','Transportes Teste','999999999','geral@transportes-teste.invalid','aprovada','Lisboa', now() - interval '30 days');
insert into public.subscricoes (empresa_id, plano_id, estado, valor)
  select 'b0000000-0000-4000-8000-000000000001', id, 'ativa', 0 from public.planos where nome = 'Básico';
insert into public.funcionarios (id, empresa_id, nome, email, papel) values
  ('e0000000-0000-4000-8000-000000000001','b0000000-0000-4000-8000-000000000001','Ana Administradora','admin@transportes-teste.invalid','admin_empresa'),
  ('e0000000-0000-4000-8000-000000000002','b0000000-0000-4000-8000-000000000001','Rui Operador','operador@transportes-teste.invalid','operador'),
  ('e0000000-0000-4000-8000-000000000003','b0000000-0000-4000-8000-000000000001','Bia Armazém','armazem@transportes-teste.invalid','armazem'),
  ('e0000000-0000-4000-8000-000000000004','b0000000-0000-4000-8000-000000000001','Tó Terreno','terreno@transportes-teste.invalid','operador_terreno'),
  ('e0000000-0000-4000-8000-000000000005','b0000000-0000-4000-8000-000000000001','Fá Financeiro','financeiro@transportes-teste.invalid','financeiro');
insert into public.clientes (id, nome, email) values ('c0000000-0000-4000-8000-000000000001','Cliente Teste','cliente@teste.invalid');
-- tarifa de carga aprovada Lisboa → São Tomé (volume: 250 €/m³, mínimo 400 €)
insert into public.tarifas (empresa_id, nome, aplicacao, metodo, valor, preco_minimo, origem, destino, estado, ativa)
  values ('b0000000-0000-4000-8000-000000000001','Grupagem Lisboa–São Tomé','carga','volume',250,400,'Lisboa','São Tomé','aprovada',true);
-- encomenda em «recolha», do cliente, sem pagamentos (testes 38 e 41)
insert into public.encomendas (id, codigo, empresa_id, cliente_id, cliente_nome, origem, destino, quantidade, preco_total, estado)
  values ('d0000000-0000-4000-8000-000000000001','EL-TESTE-0001','b0000000-0000-4000-8000-000000000001','c0000000-0000-4000-8000-000000000001',
          'Cliente Teste','Lisboa','São Tomé',2,120,'recolha');
-- uma saída marítima publicada (calendário de saídas do site, teste 35)
insert into public.viagens_maritimas (empresa_id, navio, sentido, porto_origem, porto_destino, partida, chegada, fecho_carga, publicada, estado)
  values ('b0000000-0000-4000-8000-000000000001','Navio Elo Teste','PT-STP','Lisboa','São Tomé',current_date + 10,current_date + 25,current_date + 7,true,'aberta');
commit;
