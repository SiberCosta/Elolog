-- Armazém pode passar a encomenda de Recolha para Armazenamento (Siber 10/12/2026 14:51; Conselho: APROVADO 8,5).
-- Hoje o armazém confirma a receção (encomenda_rececao_armazem) mas não pode avançar a etapa, embora já faça as seguintes
-- (armazenamento → expedicao, expedicao → em_transito, em_transito → destino). Só acrescenta o papel; as exigências de
-- private.encomenda_falta não mudam (receção com quantidade confirmada; encomendas de terreno: 1.º pagamento e assinatura/PIN).
-- Idempotente: só acrescenta 'armazem' se ainda não estiver na lista.
update public.encomenda_transicoes
   set papeis = array_append(papeis, 'armazem')
 where de = 'recolha' and para = 'armazenamento' and not ('armazem' = any (papeis));
