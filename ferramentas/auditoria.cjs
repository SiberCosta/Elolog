#!/usr/bin/env node
/* Elolog — auditoria estática da plataforma (regra de trabalho: identificar → analisar → alterar → verificar → validar a página completa).
   Uso: node ferramentas/auditoria.cjs   (a partir da raiz do projeto; não altera nenhum ficheiro)
   Verifica: sintaxe de todo o JavaScript; ficheiros referidos que não existem (HTML, lista de scripts, service worker);
   versões ?v= misturadas; ficheiros com mais de 200 linhas; ids repetidos no HTML gerado; palavras do português do Brasil. */
"use strict";
const fs = require("fs"), path = require("path");
const RAIZ = process.cwd(), IGNORAR = /(^|\/)(\.git|node_modules|servidor)(\/|$)/;
const lista = (d, ext, out = []) => { for (const f of fs.readdirSync(d)) { const p = path.join(d, f), r = path.relative(RAIZ, p);
  if (IGNORAR.test(r)) continue; const s = fs.statSync(p); if (s.isDirectory()) lista(p, ext, out); else if (ext.includes(path.extname(f))) out.push(r) } return out };
// bibliotecas de terceiros copiadas do npm sem alterações (verificáveis pelo hash): fora das regras de tamanho e de português
const TERCEIROS = new Set(["app/comum/supabase.js", "app/comum/jsQR.js"]);
const problemas = []; const p = (tipo, ficheiro, msg) => problemas.push({ tipo, ficheiro, msg });

// 1) sintaxe
const js = lista(RAIZ, [".js", ".cjs", ".mjs"]).filter(f => !f.startsWith("ferramentas/"));
for (const f of js) { try { new Function(fs.readFileSync(f, "utf8").replace(/^#!.*/, "")) } catch (e) { if (!/import|export/.test(e.message)) p("sintaxe", f, e.message) } }

// 2) referências a ficheiros que não existem
const existe = (base, ref) => { const limpo = ref.split(/[?#]/)[0]; if (!limpo || /^(https?:|data:|mailto:|tel:|#|javascript:|\/\/)/.test(ref) || limpo.includes("${")) return true;
  return fs.existsSync(limpo.startsWith("/") ? path.join(RAIZ, limpo) : path.resolve(path.dirname(base), limpo)) };
for (const f of lista(RAIZ, [".html"])) { const s = fs.readFileSync(f, "utf8");
  for (const m of s.matchAll(/(?:src|href)="([^"]+)"/g)) if (!existe(f, m[1]) && !/\.html$/.test(m[1].split("?")[0]) ) p("ficheiro em falta", f, m[1]) }
const pag3 = "app/comum/pagina-3.js"; if (fs.existsSync(pag3)) { const s = fs.readFileSync(pag3, "utf8");
  for (const m of s.matchAll(/src="([^"]+)"/g)) if (!existe("app/area-cliente.html", m[1])) p("script em falta", pag3, m[1]) }
const sw = "app/service-worker.js"; if (fs.existsSync(sw)) { const s = fs.readFileSync(sw, "utf8"), shell = (s.match(/SHELL=\[([\s\S]*?)\]/) || [])[1] || "";
  for (const m of shell.matchAll(/"([^"]+)"/g)) if (!existe(sw, m[1])) p("cache do service worker", sw, m[1]) }

// 3) versões misturadas
const versoes = {}; for (const f of [...lista(RAIZ, [".html"]), ...js]) for (const m of fs.readFileSync(f, "utf8").matchAll(/\?v=(\d+)/g)) versoes[m[1]] = (versoes[m[1]] || 0) + 1;
if (Object.keys(versoes).length > 1) p("versões misturadas", "*", JSON.stringify(versoes));

// 4) tamanho (regra: ficheiros com 200 linhas ou menos; documentação e instaladores SQL não contam)
for (const f of [...js, ...lista(RAIZ, [".css", ".html"])]) { if (f === "app/comum/pacote.js" || f === "app/comum/estilos.css" || TERCEIROS.has(f)) continue; const n = fs.readFileSync(f, "utf8").split("\n").length; if (n > 201) p("mais de 200 linhas", f, n + " linhas") }

// 5) português do Brasil em textos visíveis (palavras inequívocas; exceções entre «» ou em comentários de código são raras)
const BR = /\b(usuári[oa]s?|cadastr(o|ar|ado|ados)|celular(es)?|tela(s)? de|equipe|contato(s)?|salvar|deletar|ônibus|planilha|time de|baixar o app|você precisa|fatura(mento)? emitido pelo|caminhão|caminhões|aplicativo)\b/i;
for (const f of [...js, ...lista(RAIZ, [".html"])]) { if (TERCEIROS.has(f)) continue; const linhas = fs.readFileSync(f, "utf8").split("\n");
  linhas.forEach((l, i) => { const t = l.replace(/\/\*.*?\*\/|\/\/.*$/g, ""); const m = t.match(BR); if (m && !/elolog_|contato@|data-/.test(t.slice(Math.max(0, m.index - 20), m.index + 30))) p("pt-BR", `${f}:${i + 1}`, m[0]) }) }

// 6) segurança: todas as páginas HTML com política de conteúdo (CSP) e referrer restrito; nenhuma chave service_role
for (const f of lista(RAIZ, [".html"])) { const s = fs.readFileSync(f, "utf8");
  if (!/http-equiv="Content-Security-Policy"/.test(s)) p("segurança", f, "sem Content-Security-Policy");
  if (!/name="referrer"/.test(s)) p("segurança", f, "sem meta referrer") }
for (const f of [...js, ...lista(RAIZ, [".html"])]) if (/service_role"?\s*[:=]\s*["']ey|SUPABASE_SERVICE_ROLE_KEY\s*=\s*["']/.test(fs.readFileSync(f, "utf8"))) p("segurança", f, "possível chave service_role no front-end");

// 7) pacote da área de cliente (app/comum/pacote.js) igual aos ficheiros originais
if (fs.existsSync("ferramentas/app/pacote.mjs")) { const r = require("child_process").spawnSync(process.execPath, ["ferramentas/app/pacote.mjs", "--verificar"], { encoding: "utf8" });
  if (r.status !== 0) p("pacote desatualizado", "app/comum/pacote.js", (r.stderr || r.stdout).trim()) }

// 8) pré-carregamento (<link rel="preload">) igual aos <script> e estilos de cada página
if (fs.existsSync("ferramentas/site/precarregar.py")) { const r = require("child_process").spawnSync("python3", ["ferramentas/site/precarregar.py", "--verificar"], { encoding: "utf8" });
  if (r.status !== 0 && !r.error) p("pré-carregamento desatualizado", "*", (r.stdout || r.stderr).trim()) }

// 9) segurança: num atributo on…="…" cada ${…} tem de ser ${jsArg(valor)} (texto) ou estar na lista explícita abaixo
//    (números, booleanos e código gerado pela própria app). Texto entre plicas — f('${x}') — é sempre recusado:
//    o &#39; do escape HTML volta a ser ' antes de o JavaScript correr → XSS. Acrescentar à lista só com revisão.
const ON_PERMITIDOS = new Set([
  "ir", "p.ir", "k.action", "acao", "ok[0][1]", "esc(js)",                       // código de navegação montado pela app
  "abrir(String(x.id||\"\"))", "abrir(x.id||\"\")", "abrirEnc(x.encomenda)",      // geradores que já usam jsArg por dentro
  "index", "i", "n", "clientGoodsId", "clientVolumeId", "forceNew", "!bloq", "status===\"Ativo\"",   // números e booleanos
  "v===\"accepted\"?\"showProviderPage('providerAprovacao')\":\"showProviderPage('providerOrderHistory')\"",
  "authorized?\"openFieldCashPayment()\":\"showPlatformNotice('Solicite ao administrador autorização para confirmar pagamentos em numerário.','warning')\"",
]);
const fimChaveta = (s, i) => { let d = 0; for (let j = i; j < s.length; j++) { const c = s[j];   // s[i] === "{"
  if (c === "{") d++; else if (c === "}") { if (--d === 0) return j } else if (c === "`") { j++; while (j < s.length && s[j] !== "`") { if (s[j] === "$" && s[j + 1] === "{") j = fimChaveta(s, j + 1); j++ } } }
  return s.length };
function valoresOn(l) { const out = [], re = /(?<![\w-])on[a-z]+=\\?"/g; let m;
  while ((m = re.exec(l))) { let j = m.index + m[0].length;
    while (j < l.length && l[j] !== '"') { if (l[j] === "$" && l[j + 1] === "{") { const e = fimChaveta(l, j + 1); out.push({ expr: l.slice(j + 2, e), plica: l[j - 1] === "'" }); j = e + 1 } else j++ }
    re.lastIndex = j } return out }
const permitido = v => !v.plica && (/^jsArg\(/.test(v.expr) && fimChaveta("{" + v.expr + "}", 0) > 0 && v.expr.endsWith(")") || ON_PERMITIDOS.has(v.expr) ||
  /^[\w.()!=="]+\?`[^`]*`:`[^`]*`$/.test(v.expr) && !/'\$\{/.test(v.expr) && (v.expr.match(/\$\{/g) || []).length === (v.expr.match(/\$\{jsArg\(/g) || []).length);  // cond?`f(${jsArg(a)})`:`g(${jsArg(b)})`
for (const f of js.filter(f => f.startsWith("app/") && f !== "app/comum/pacote.js")) fs.readFileSync(f, "utf8").split("\n").forEach((l, i) => {
  for (const v of valoresOn(l)) if (!permitido(v)) p("segurança", `${f}:${i + 1}`, `valor num atributo on…= sem jsArg: \${${v.expr.slice(0, 60)}}`) });
// 9b) código guardado num texto para pôr depois num on…= (ex.: abrir(id) → "f('${id}')"): também só com ${jsArg(…)}.
const COD_TXT = /[\w.]+\('\$\{(?:esc|escapeHtml|escAttr)\(|===?'\$\{/;
for (const f of js.filter(f => f.startsWith("app/") && f !== "app/comum/pacote.js")) fs.readFileSync(f, "utf8").split("\n").forEach((l, i) => { if (COD_TXT.test(l)) p("segurança", `${f}:${i + 1}`, "texto escapado para HTML dentro de código JavaScript (usar jsArg)") });

// 10) cada .rpc("nome") / rpc("nome") da aplicação existe em supabase/migrations (esquema atual)
if (fs.existsSync("supabase/migrations")) { const sql = fs.readdirSync("supabase/migrations").filter(f => f.endsWith(".sql")).map(f => fs.readFileSync(path.join("supabase/migrations", f), "utf8")).join("\n");
  const fns = new Set([...sql.matchAll(/function\s+"?public"?\."?([a-z_0-9]+)/gi)].map(m => m[1].toLowerCase()));
  for (const f of js.filter(f => f.startsWith("app/") && f !== "app/comum/pacote.js")) for (const m of fs.readFileSync(f, "utf8").matchAll(/\brpc\(\s*["']([a-z_0-9]+)["']/g)) if (!fns.has(m[1])) p("rpc inexistente", f, m[1]) }

// 11) pré-pedido do PostgREST (public.verificar_pedido, migração 20261218400000): apagá-lo ou renomeá-lo sem «reset pgrst.db_pre_request»
//     na mesma migração deixa a API inteira sem responder (N-06, documentacao/ORDEM_DE_PUBLICACAO.md)
if (fs.existsSync("supabase/migrations")) for (const f of fs.readdirSync("supabase/migrations").filter(f => f.endsWith(".sql") && f > "20261218400000_")) {
  const s = fs.readFileSync(path.join("supabase/migrations", f), "utf8").toLowerCase().replace(/--.*$/gm, "");
  const mexe = /drop\s+function\s+(if\s+exists\s+)?"?public"?\."?verificar_pedido\b|alter\s+function\s+"?public"?\."?verificar_pedido"?\s*(\(\s*\))?\s*(rename|set\s+schema)/.test(s);
  if (mexe && !/reset\s+pgrst\.db_pre_request/.test(s)) p("segurança", "supabase/migrations/" + f, "apaga ou renomeia public.verificar_pedido sem «alter role authenticator reset pgrst.db_pre_request»") }

// relatório
const grupos = {}; for (const x of problemas) (grupos[x.tipo] ||= []).push(x);
console.log(`Auditoria Elolog: ${js.length} ficheiros JS, ${problemas.length} problema(s)`);
for (const [t, l] of Object.entries(grupos)) { console.log(`\n## ${t} (${l.length})`); l.slice(0, 60).forEach(x => console.log(`- ${x.ficheiro}: ${x.msg}`)); if (l.length > 60) console.log(`… e mais ${l.length - 60}`) }
// Qualquer problema faz falhar (corre no CI: job «auditoria» de .github/workflows/verificar.yml).
process.exitCode = problemas.length ? 1 : 0;
