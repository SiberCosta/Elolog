/* Elolog — teste de fumo E2E (Playwright, Chromium), em modo de demonstração: dados locais, nunca toca no servidor.
   Uso: BASE=http://127.0.0.1:8772 node ferramentas/e2e/fumo.cjs   (servir a raiz do repositório, ex.: python3 -m http.server 8772)
   Para cada perfil (cliente, prestador, terreno, administração) e largura (390, 820, 1280):
   abre a área, carrega em cada opção do menu lateral e falha se houver erro de JavaScript
   ou deslocamento horizontal. Verifica também que um nome malicioso num botão (jsArg, AUD-001) não executa código. */
"use strict";
const { chromium } = require("playwright");
const BASE = (process.env.BASE || "http://127.0.0.1:8772").replace(/\/$/, "") + "/app/area-cliente.html";
const EMP = { id: "DEMO-PRV-001", type: "prestador", name: "Transatlântico Demo, Lda.", tradeName: "Transatlântico Demo", nif: "509999990", status: "Ativo", validationStatus: "approved", plan: "Profissional" };
const PERFIS = {
  cliente: { u: { email: "cliente@demo.elolog.pt", role: "cliente", name: "Comercial Atlântico Demo", profile: { nif: "599999991" }, providerFunction: null, providerCompany: null, authenticatedBy: "local-demo" }, acesso: "", mostrar: "showPage" },
  prestador: { u: { email: "admin@transatlantico.demo", role: "prestador", name: "Marta Ferreira", providerFunction: "admin", providerCompany: EMP, authenticatedBy: "local-demo" }, acesso: "?acesso=prestador", mostrar: "showProviderPage" },
  terreno: { u: { email: "terreno@transatlantico.demo", role: "prestador", name: "Rui Costa", providerFunction: "field_operator", providerCompany: EMP, authenticatedBy: "local-demo" }, acesso: "?acesso=prestador", mostrar: "showProviderPage" },
  admin: { u: { email: "admin@demo.elolog.pt", role: "admin", name: "Administrador Elolog Demo", profile: { id: "LOCAL-ADMIN" }, providerFunction: null, providerCompany: null, authenticatedBy: "local-demo" }, acesso: "?acesso=administracao", mostrar: "showAdminPage" },
};
const LARGURAS = (process.env.LARGURAS || "390,820,1280").split(",").map(Number);
const IGNORAR = /Failed to load resource|net::ERR_|favicon|ServiceWorker|service worker/i;
(async () => {
  const nav = await chromium.launch(); let falhas = 0, ok = 0; const linhas = [];
  for (const [perfil, P] of Object.entries(PERFIS)) for (const w of LARGURAS) {
    const ctx = await nav.newContext({ viewport: { width: w, height: 900 }, serviceWorkers: "block" }); const pg = await ctx.newPage(); const erros = [];
    pg.on("pageerror", e => erros.push("JS: " + e.message)); pg.on("console", m => { if (m.type() === "error" && !IGNORAR.test(m.text())) erros.push("consola: " + m.text().slice(0, 200)) });
    pg.on("dialog", d => d.dismiss().catch(() => {}));
    await pg.goto(BASE + "?demo=1", { waitUntil: "load" }); await pg.waitForTimeout(600);
    await pg.evaluate(u => { sessionStorage.setItem("elolog_demo", "1"); sessionStorage.setItem("th_user", JSON.stringify(u)); localStorage.setItem("elolog_cookie_consent", "1") }, P.u);
    await pg.goto(BASE + P.acesso, { waitUntil: "load" }); await pg.waitForTimeout(1500);
    const papel = await pg.evaluate(() => typeof currentUser !== "undefined" && currentUser ? currentUser.role : null); if (papel !== P.u.role) erros.push(`sessão não abriu (papel ${papel})`);
    // Cada opção do menu lateral, como o utilizador a usa (sem grupos, sair, instalar nem fechar).
    const opcoes = await pg.evaluate(() => [...document.querySelectorAll("#sidebar [onclick]")].filter(b => { for (let e = b; e && e.id !== "sidebar"; e = e.parentElement) if (e.hidden || (getComputedStyle(e).display === "none" && !e.matches("[class*=sub], [class*=grupo], [class*=group], ul, .pm-sub, [id^=pm-]"))) return false; return true }).map(b => b.getAttribute("onclick"))
      .filter(c => !/elologGrupo|closeSidebar|logout|sair|terminarSessao|instalar|querySelector/i.test(c)));
    const largas = []; const paginas = opcoes;
    for (const [i, cod] of opcoes.entries()) {
      const r0 = await pg.evaluate(cod => { const b = [...document.querySelectorAll("#sidebar [onclick]")].find(b => b.getAttribute("onclick") === cod); if (!b) return "opção desapareceu do menu"; try { b.click(); return "" } catch (e) { return "erro: " + e.message } }, cod);
      await pg.waitForTimeout(400);
      const r = r0 || await pg.evaluate(() => { const d = document.documentElement;
        if (![...document.querySelectorAll("section.page")].some(s => s.offsetParent) && !document.querySelector("[role=dialog]:not([hidden]), dialog[open], .drawer.open, .modal.open, .ed-janela")) return "nenhum ecrã visível";
        return d.scrollWidth > d.clientWidth + 1 ? `deslocamento horizontal ${d.scrollWidth}>${d.clientWidth}` : "" });
      if (r) largas.push(`${cod.slice(0, 50)}: ${r}`);
      await pg.keyboard.press("Escape").catch(() => {});
    }
    const prob = [...erros, ...largas];
    if (prob.length) { falhas++; linhas.push(`FALHA ${perfil} ${w}px (${paginas.length} opções): ` + prob.slice(0, 6).join(" | ")) }
    else { ok++; linhas.push(`OK    ${perfil} ${w}px: ${paginas.length} opções do menu sem erros nem deslocamento horizontal`) }
    if (perfil === "admin" && w === LARGURAS[LARGURAS.length - 1]) {
      const x = await pg.evaluate(() => { if (typeof jsArg !== "function") return { erro: "jsArg não existe" };
        window.__pwned = 0; window.__rec = []; const nomes = ["');window.__pwned=1;//", "\");window.__pwned=1;//", "</button><img src=x onerror=window.__pwned=1>", "Ana D'Almeida \"Zé\""];
        const box = document.createElement("div"); document.body.appendChild(box);
        box.innerHTML = nomes.map(n => `<button onclick="window.__rec.push(${jsArg(n)})">x</button>`).join(""); box.querySelectorAll("button").forEach(b => b.click()); box.remove();
        return { pwned: window.__pwned, iguais: JSON.stringify(window.__rec) === JSON.stringify(nomes) } });
      if (x.erro || x.pwned || !x.iguais) { falhas++; linhas.push("FALHA jsArg: " + JSON.stringify(x)) } else { ok++; linhas.push("OK    jsArg: 4 nomes maliciosos passados como texto, nenhum executou código") }
    }
    await ctx.close();
  }
  await nav.close(); console.log(linhas.join("\n")); console.log(`\nE2E de fumo: ${ok} OK, ${falhas} com falhas.`); process.exit(falhas ? 1 : 0);
})().catch(e => { console.error(e); process.exit(1) });
