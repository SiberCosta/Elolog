-- Auditoria de 16/12/2026, AUD-026 parte 2 (nota N2 do Conselho ao PR 105): as funções de administração que escrevem
-- passam a seguir os papéis da equipa da plataforma decididos pelo Siber (16/12 17:26), como as políticas da 20261216600000:
--   só admin            → preços abaixo do custo, subscrições, aprovação de empresas, espaço acordado, pesos da recomendação,
--                         tarifas, suplementos, tarifas de veículos e de viaturas;
--   admin e operador    → encomendas diretas (comprovativo, correção, decisão) e registo de pedidos em nome do cliente.
-- Fora desta lista: criar_encomenda_direta (usa e_admin_plataforma() só para RECUSAR a administração) e
-- alterar_comissao_encomenda (já exige o papel admin).
-- Muda só a verificação de quem pode: o corpo de cada função é o atual, com private.e_admin_plataforma() trocado
-- por private.e_admin_plataforma_papel(...). Falha se alguma função não tiver exatamente as ocorrências esperadas.
do $$
declare r record; v_def text; v_novo text; v_n int;
begin
  for r in
    select p.oid, x.nome as proname, x.papeis, x.esperado
      from (values ('autorizar_preco_abaixo_custo', 'array[''admin'']', 1), ('confirmar_pagamento_subscricao', 'array[''admin'']', 1),
                   ('decidir_empresa', 'array[''admin'']', 1), ('espaco_definir_acordado', 'array[''admin'']', 1),
                   ('guardar_recomendacao_pesos', 'array[''admin'']', 1), ('suplemento_decidir', 'array[''admin'']', 1),
                   ('tarifa_decidir', 'array[''admin'']', 1), ('veiculo_decidir', 'array[''admin'']', 1),
                   ('viatura_nova_versao', 'array[''admin'']', 2),
                   ('admin_comprovativo_visto', 'array[''admin'',''operador'']', 1), ('admin_corrigir_encomenda_direta', 'array[''admin'',''operador'']', 1),
                   ('admin_encomenda_direta', 'array[''admin'',''operador'']', 1), ('admin_registar_pedido', 'array[''admin'',''operador'']', 1)
           ) as x(nome, papeis, esperado)
      left join pg_proc p on p.proname = x.nome and p.pronamespace = 'public'::regnamespace
  loop
    if r.oid is null then raise exception 'Função % não encontrada.', r.proname; end if;
    v_def := pg_get_functiondef(r.oid);
    v_n := (length(v_def) - length(replace(v_def, 'private.e_admin_plataforma()', ''))) / length('private.e_admin_plataforma()');
    if v_n <> r.esperado then raise exception 'Função %: % ocorrências de e_admin_plataforma(), esperadas %.', r.proname, v_n, r.esperado; end if;
    v_novo := replace(v_def, 'private.e_admin_plataforma()', 'private.e_admin_plataforma_papel(' || r.papeis || ')');
    execute v_novo;
  end loop;
end $$;
