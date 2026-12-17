-- AUD-025 (auditoria 17/12): o cliente deixa de ler pela API os dados internos da encomenda.
-- Antes: authenticated tinha SELECT na tabela inteira e a política enc_cliente_ver devolvia a linha toda ao cliente,
-- incluindo preco_detalhe (comissão da ELOLog, líquido do prestador, regra aplicada) e pin_validacao_hash.
-- Agora: SELECT só por colunas. Ficam de fora preco_detalhe e pin_validacao_hash, para TODOS os utilizadores da API
-- (cliente e funcionários; os privilégios de coluna valem por papel, não por linha). A equipa continua a ver a comissão
-- pelas funções do servidor (encomenda_ficha, pagamento_estado, Comissões), que correm como SECURITY DEFINER.
-- O Realtime respeita os privilégios de coluna (realtime.apply_rls usa has_column_privilege): estas duas colunas
-- deixam de ir nos eventos enviados ao navegador.
-- Consequência: «select *» em encomendas deixa de funcionar para authenticated; a app passa a pedir colunas explícitas.
-- Colunas novas acrescentadas no futuro NÃO ficam legíveis automaticamente: cada migração que as criar tem de as conceder.

revoke select on public.encomendas from authenticated;

do $$
declare v_cols text;
begin
  select string_agg(quote_ident(a.attname), ', ' order by a.attnum) into v_cols
    from pg_attribute a
   where a.attrelid = 'public.encomendas'::regclass and a.attnum > 0 and not a.attisdropped
     and a.attname not in ('preco_detalhe', 'pin_validacao_hash');
  execute format('grant select (%s) on public.encomendas to authenticated', v_cols);
end $$;
