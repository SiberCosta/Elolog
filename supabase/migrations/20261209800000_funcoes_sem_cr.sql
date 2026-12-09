-- Fins de linha nas funções de comissão (Conselho 09/12/2026 20:09).
-- As migrações 20261209600000 e 20261209700000 foram aplicadas na produção pelo SQL Editor (copiar e colar), que trocou LF por CRLF
-- no corpo de 9 funções. O comportamento é o mesmo, mas a impressão de esquema compara o texto e acusaria diferença face ao repositório.
-- Recria só essas 9 com o mesmo corpo sem chr(13). Noutra base (CI, local) não há CR e não muda nada.
-- Não toca nas funções que já tinham CRLF na linha de base (20261205000000), que o repositório guarda assim.
do $$
declare r record;
begin
  for r in
    select p.oid from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where position(chr(13) in p.prosrc) > 0
       and (n.nspname, p.proname) in (('public', 'alterar_comissao_encomenda'), ('public', 'alterar_preco_encomenda'), ('private', 'comissao_base'),
                                      ('private', 'comissao_lancar'), ('public', 'criar_encomenda_prestador'), ('public', 'encomenda_ficha'),
                                      ('public', 'minhas_comissoes_lancamentos'), ('private', 'proteger_preco_detalhe'), ('private', 'proteger_preco_encomenda'))
  loop
    execute replace(pg_get_functiondef(r.oid), chr(13), '');
  end loop;
end $$;
