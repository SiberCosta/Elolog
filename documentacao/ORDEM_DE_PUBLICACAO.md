# Ordem de publicação

O site e a aplicação (`index.html`, `site/`, `app/`, `partilhado/`) são ficheiros estáticos: ficam visíveis assim que o `main` é publicado (Cloudflare ou GitHub Pages). A base de dados e as Edge Functions **não** se publicam sozinhas. Se o site sair primeiro, os ecrãs novos chamam funções ou colunas que a produção ainda não tem e mostram erro.

## Regra

Publicar sempre por esta ordem, e só passar ao passo seguinte quando o anterior estiver confirmado:

1. **Base de dados.** Aplicar na produção as migrações novas de `supabase/migrations/`, pela ordem da data no nome.
2. **Edge Functions.** Publicar as funções alteradas em `servidor/supabase/functions/` (o `CHANGELOG.md` diz quais). Uma função nova de que o site dependa (ex.: `localizar-recolha`) tem de estar publicada antes do site; se faltar, o site continua a funcionar, mas os pedidos com recolha chegam ao prestador sem preço automático.
3. **Site e aplicação.** Só então juntar ao `main` (ou publicar o `main`) os ficheiros do site e da aplicação que dependem delas.

Se o `main` for publicado automaticamente, o pull request com ecrãs novos só deve ser juntado ao `main` depois dos passos 1 e 2.

## Confirmar o passo 1 (só leitura)

```
node ferramentas/supabase/migracoes-em-falta.mjs
```

O comando escreve uma consulta SQL. Corra-a no SQL Editor da Supabase: mostra as migrações do repositório que a produção ainda não tem. **Lista vazia = pode avançar.** A consulta não altera nada.

## Se o site sair antes da base de dados

Desde a correção N-01 (18/12/2026), a aplicação já não mostra o erro técnico do servidor nestes casos. Mostra «Esta opção ainda não está ativa no servidor: falta publicar a atualização da base de dados. Avise a equipa técnica.» O resto da aplicação continua a funcionar. A solução é aplicar as migrações em falta (passo 1).

## Pré-pedido do PostgREST (migração 20261218400000)

Depois desta migração, a API chama `public.verificar_pedido()` antes de cada pedido (`pgrst.db_pre_request`). **Nunca apagar, renomear nem mudar a assinatura desta função** sem antes correr:

```
alter role authenticator reset pgrst.db_pre_request; notify pgrst, 'reload config';
```

Sem isto a API inteira deixa de responder. Em cada pull request, o teste SQL `91_cliente_bloqueado.sql` confirma que a função e a configuração estão certas, e a auditoria estática (`ferramentas/auditoria.cjs`, regra 11) recusa uma migração que apague ou renomeie a função sem o `reset`.
