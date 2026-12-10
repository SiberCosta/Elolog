-- Elolog — dados de referência para bases de teste (não é usado na produção). Só configuração, sem pessoas nem empresas:
-- transições permitidas da encomenda, planos e a regra de 2 passos da administração (desligada, como na produção a 05/12/2026).
insert into public.encomenda_transicoes (de, para, papeis) values
  ('aprovacao','agendamento','{admin_empresa,operador}'), ('agendamento','recolha','{admin_empresa,operador,operador_terreno}'),
  ('recolha','armazenamento','{admin_empresa,operador,operador_terreno,armazem}'), ('armazenamento','expedicao','{admin_empresa,operador,armazem}'),
  ('expedicao','em_transito','{admin_empresa,operador,armazem}'), ('em_transito','destino','{admin_empresa,operador,armazem}'),
  ('aprovacao','cancelada','{admin_empresa,operador}'), ('agendamento','cancelada','{admin_empresa,operador}'),
  ('recolha','cancelada','{admin_empresa,operador}'), ('armazenamento','cancelada','{admin_empresa}'),
  ('destino','disponivel','{admin_empresa,operador}'), ('disponivel','entregue','{admin_empresa,operador,operador_terreno}'),
  ('aprovacao','armazenamento','{admin_empresa,operador,armazem}'), ('recolha','agendamento','{admin_empresa,operador}')
on conflict do nothing;
insert into public.planos (nome, preco_mensal, personalizado, trial_dias, max_funcionarios, max_operacoes, armazenamento_gb, suporte, ativo) values
  ('Básico', 29, false, 14, 3, 100, 2, 'Suporte normal', true),
  ('Profissional', 79, false, 30, 15, 1000, 20, 'Suporte prioritário', true),
  ('Empresarial', 0, true, 30, null, null, null, 'Gestor dedicado', true)
on conflict (nome) do nothing;
insert into private.plataforma_config (chave, valor) values ('exigir_mfa_admin', 'false') on conflict do nothing;
-- Definições do site público (valores por omissão da 00202; a produção só difere nas listas de ocultos).
insert into public.site_definicoes (chave, valor) values
  ('saidas', '{"mostrar": true, "max": 6, "ocultas": []}'),
  ('prestadores', '{"mostrar": true, "auto": true, "max": 8, "escolhidos": [], "ocultos": []}'),
  ('feed', '{"mostrar": true, "auto": true, "max": 6}')
on conflict (chave) do nothing;
