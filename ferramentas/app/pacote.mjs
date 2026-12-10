#!/usr/bin/env node
/* Elolog — junta os scripts da área de cliente num só ficheiro (app/comum/pacote.js).
   Antes eram 158 pedidos, um a seguir ao outro (cerca de 7 s a abrir a área de cliente); agora é 1.
   Uso (na raiz do projeto):  node ferramentas/app/pacote.mjs            → gera o pacote e atualiza a referência em pagina-3.js
                              node ferramentas/app/pacote.mjs --verificar → só confirma que o pacote está atualizado (sai com 1 se não)
   A lista e a ordem estão em ferramentas/app/pacote-lista.txt. Depois de mudar qualquer ficheiro da lista, corra este script
   e publique também app/comum/pacote.js e pagina-3.js. Se se esquecer, a verificação dos PR (.github/workflows/verificar.yml)
   e a auditoria (ferramentas/auditoria.cjs) ficam vermelhas. */
import fs from "node:fs";
import crypto from "node:crypto";
import path from "node:path";

const LISTA = "ferramentas/app/pacote-lista.txt", PACOTE = "app/comum/pacote.js", PAGINA = "app/comum/pagina-3.js";
const REF = /comum\/pacote\.js\?h=[0-9a-f]*/;

const ficheiros = fs.readFileSync(LISTA, "utf8").split("\n").map(l => l.trim()).filter(l => l && !l.startsWith("#"));
const repetidos = ficheiros.filter((f, i) => ficheiros.indexOf(f) !== i);
if (repetidos.length) { console.error("Repetidos na lista:", repetidos.join(", ")); process.exit(1) }

/* Cada ficheiro fica como estava: sem embrulho, para as declarações continuarem globais (como em <script> separados).
   O «;» inicial impede que um "use strict" do 1.º ficheiro passe a valer para o pacote inteiro. */
const partes = [";/* Gerado por ferramentas/app/pacote.mjs: não editar à mão. Edite os ficheiros originais. */"];
for (const f of ficheiros) {
  const caminho = "app/" + f;
  if (!fs.existsSync(caminho)) { console.error("Não existe:", caminho); process.exit(1) }
  partes.push(`\n/* ===== ${f} ===== */\n` + fs.readFileSync(caminho, "utf8").replace(/^﻿/, "") + "\n;");
}
const conteudo = partes.join("") + "\n";
const hash = crypto.createHash("sha256").update(conteudo).digest("hex").slice(0, 12);
const pagina = fs.readFileSync(PAGINA, "utf8");
if (!REF.test(pagina)) { console.error("pagina-3.js não tem a referência ao pacote"); process.exit(1) }
const novaPagina = pagina.replace(REF, `comum/pacote.js?h=${hash}`);
/* area-cliente.html pede o pacote logo no início (<link rel="preload">, ver ferramentas/site/precarregar.py): mesmo endereço. */
const HTML = "app/area-cliente.html", html = fs.readFileSync(HTML, "utf8");
/* v285 (rapidez no telemóvel): os ~80 estilos da área eram ~80 pedidos que bloqueiam o 1.º desenho. Passam a um só ficheiro,
   app/comum/estilos.css, juntos pela MESMA ordem (ferramentas/app/estilos-lista.txt), por isso a cascata é igual.
   Os url() relativos são reescritos para valerem a partir de app/comum/. Os originais ficam (o site público usa os de partilhado/). */
const ESTILOS = "app/comum/estilos.css", LISTA_CSS = "ferramentas/app/estilos-lista.txt";
const css = fs.readFileSync(LISTA_CSS, "utf8").split("\n").map(l => l.trim()).filter(l => l && !l.startsWith("#"));
const estilos = ["/* Gerado por ferramentas/app/pacote.mjs: não editar à mão. Edite os ficheiros originais (lista em " + LISTA_CSS + "). */"].concat(css.map(f => {
  const origem = path.posix.dirname(path.posix.normalize("app/" + f));
  if (!fs.existsSync("app/" + f)) { console.error("Não existe:", "app/" + f); process.exit(1) }
  const t = fs.readFileSync("app/" + f, "utf8").replace(/^\uFEFF/, "").replace(/@charset[^;]*;/gi, "")
    .replace(/url\(\s*(["']?)([^"')]+)\1\s*\)/g, (m, q, u) => /^(data:|https?:|\/|#|var\()/i.test(u) ? m
      : `url(${q}${path.posix.relative("app/comum", path.posix.normalize(origem + "/" + u))}${q})`);
  return `\n/* ===== ${f} ===== */\n` + t })).join("") + "\n";
if (/<link rel="stylesheet" href="(?!comum\/estilos\.css)(?!https)[^"]+"/.test(html)) { console.error("area-cliente.html ainda liga estilos soltos: junte-os a " + LISTA_CSS); process.exit(1) }
/* v268: cada estilo e script da área (app/…?v=N) leva também «&h=» com o resumo do seu conteúdo. O «?v=» fica igual entre
   publicações (a auditoria exige uma só versão em todo o site), por isso sem o «&h=» o service worker e a cache do navegador
   (1 hora, ver _headers) mostravam a versão anterior. Assim só os ficheiros que mudaram são pedidos de novo. */
const resumo = t => crypto.createHash("sha256").update(t).digest("hex").slice(0, 10);
const carimbar = t => t.replace(/"((?:comum|cliente|prestador|administracao)\/[\w./-]+\.(?:js|css))\?v=(\d+)(?:&h=[0-9a-f]+)?"/g, (_, f, v) => {
  const c = f === "comum/pagina-3.js" ? novaPagina : f === "comum/estilos.css" ? estilos : fs.existsSync("app/" + f) ? fs.readFileSync("app/" + f, "utf8") : null;
  return c === null ? `"${f}?v=${v}"` : `"${f}?v=${v}&h=${resumo(c)}"` });
const novoHtml = carimbar(html.replace(new RegExp(REF.source, "g"), `comum/pacote.js?h=${hash}`));

if (process.argv.includes("--verificar")) {
  const atual = fs.existsSync(PACOTE) ? fs.readFileSync(PACOTE, "utf8") : "";
  const atualCss = fs.existsSync(ESTILOS) ? fs.readFileSync(ESTILOS, "utf8") : "";
  if (atual !== conteudo || novaPagina !== pagina || novoHtml !== html || atualCss !== estilos) { console.error("O pacote da área de cliente está desatualizado: corra  node ferramentas/app/pacote.mjs"); process.exit(1) }
  console.log(`Pacote atualizado (${ficheiros.length} ficheiros, h=${hash})`);
} else {
  fs.writeFileSync(PACOTE, conteudo);
  fs.writeFileSync(ESTILOS, estilos);
  if (novaPagina !== pagina) fs.writeFileSync(PAGINA, novaPagina);
  if (novoHtml !== html) fs.writeFileSync(HTML, novoHtml);
  console.log(`Pacote gerado: ${ficheiros.length} ficheiros, ${Math.round(conteudo.length / 1024)} KB, h=${hash}`);
}
