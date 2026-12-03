-- v189 — Modelo híbrido C: comissão de referência da Elolog (8 %, incluída no preço, sobre o custo do prestador).
-- Só cria a regra geral se ainda não existir nenhuma regra geral ativa. Regras por prestador (já existentes ou futuras)
-- continuam a ter prioridade (private.comissao_escolhida escolhe a mais específica). Preços já dados ficam congelados.
-- NÃO APLICADA (3 dez. 2026): o dono autorizou só 00213–00216. Aplicar apenas com nova autorização expressa.
-- ATENÇÃO: muda o valor líquido dos prestadores nas NOVAS simulações. Aplicar só com autorização expressa.

insert into public.regras_comissao (empresa_id, escopo, evento, tipo_valor, valor, ativa, nome, apresentacao, prioridade, motivo_alteracao)
select null, 'encomenda', 'aprovacao', 'percentagem', 8, true, 'Comissão de referência Elolog (8 %)', 'incluida', 0,
       'Modelo híbrido C: comissão inicial de referência de 8 %, configurável por prestador.'
 where not exists (select 1 from public.regras_comissao where empresa_id is null and ativa);
