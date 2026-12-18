#!/usr/bin/env node
/* Elolog — escreve uma consulta SQL (só leitura) que mostra que migrações de supabase/migrations ainda não estão na produção.
   Uso (na raiz do projeto):  node ferramentas/supabase/migracoes-em-falta.mjs
   Copie o resultado para o SQL Editor da Supabase e corra-o. Não altera nada: só lê supabase_migrations.schema_migrations.
   Resultado vazio = a base de dados já tem todas as migrações do repositório e o site pode ser publicado (documentacao/ORDEM_DE_PUBLICACAO.md). */
import fs from "node:fs";

const PASTA = "supabase/migrations";
const versoes = fs.readdirSync(PASTA)
  .map((f) => f.match(/^(\d{14})_(.+)\.sql$/))
  .filter(Boolean)
  .map((m) => ({ versao: m[1], nome: m[2] }))
  .sort((a, b) => a.versao.localeCompare(b.versao));
if (!versoes.length) { console.error("Não encontrei migrações em " + PASTA + ". Corra o script na raiz do projeto."); process.exit(1); }

const linhas = versoes.map((v) => `  ('${v.versao}', '${v.nome.replace(/'/g, "''")}')`).join(",\n");
console.log(`-- Migrações do repositório (${versoes.length}) que a base de dados ainda não tem. Só leitura.
select r.versao, r.nome
  from (values
${linhas}
  ) as r(versao, nome)
 where r.versao not in (select version from supabase_migrations.schema_migrations)
 order by r.versao;`);
