-- Fins de linha nas funções do PR 105 (Conselho 16/12/2026 20:09).
-- O script 15 foi corrido na produção pelo SQL Editor (copiar e colar), que trocou LF por CRLF no corpo de 13 funções.
-- O comportamento é o mesmo, mas a impressão de esquema compara o texto. Recria só essas 13 com o mesmo corpo sem chr(13),
-- como a 20261209800000. Noutra base (CI, local) não há CR e não muda nada.
do $$
declare r record;
begin
  for r in
    select p.oid from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where position(chr(13) in p.prosrc) > 0
       and (n.nspname, p.proname) in (('private', 'comissao_demo_descartar'), ('private', 'e_admin_plataforma_papel'), ('private', 'e_demo_encomenda'),
                                      ('private', 'email_demo_descartar'), ('private', 'encomenda_falta'), ('private', 'evento_demo_descartar'),
                                      ('private', 'pagamento_estado'), ('private', 'pagamento_manual_autorizado'), ('private', 'pedido_pagamento_so_euros'),
                                      ('public', 'concluir_reembolso'), ('public', 'reembolsos_pendentes'), ('public', 'registar_pagamento'),
                                      ('public', 'registar_reembolso'))
  loop
    execute replace(pg_get_functiondef(r.oid), chr(13), '');
  end loop;
end $$;
