-- Tira os CR (\r) das 4 funções da 20261217980000 que ficaram com CRLF por terem sido coladas no SQL Editor da produção
-- (pedido do Conselho, 17/12). Só muda o fim das linhas: o corpo, SECURITY DEFINER, search_path, dono e permissões mantêm-se
-- (CREATE OR REPLACE a partir de pg_get_functiondef). Numa base onde já não há CR (CI, repositório) não faz nada.
do $$
declare f regprocedure; d text;
begin
  foreach f in array array[
    'private.sessao_reforcada()'::regprocedure,
    'public.gerar_codigo_reserva()'::regprocedure,
    'public.repor_aplicacao_autenticacao()'::regprocedure,
    'public.confirmar_reposicao_autenticacao()'::regprocedure]
  loop
    d := pg_get_functiondef(f);
    if position(chr(13) in d) > 0 then execute replace(d, chr(13), ''); end if;
  end loop;
end $$;
