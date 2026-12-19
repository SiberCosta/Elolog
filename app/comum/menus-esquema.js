/* Elolog — menus do cliente e da administração organizados como no quadro «estrutura do Elolog» (v133).
   Cliente: Início · Nova simulação · Criar encomenda · Encomendas · Encomendas diretas · Pagamentos · Documentos · Apoio e perfil.
   Administração: Centro de comando · Prestadores · Subscrições · Operações · Conformidade e segurança · Apoio e reclamações ·
   Relatórios e definições · Configurações. Só muda nomes, ordem e agrupamento: os botões continuam a abrir as mesmas páginas,
   e o que não estava no desenho (por exemplo Email e Chat da equipa) fica onde estava. Corre depois dos módulos que acrescentam entradas. */
(function(){"use strict";
const $=id=>document.getElementById(id);
const SVG=d=>`<svg class="mi" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`;
const ICONE={enc:'<path d="M21 8 12 3 3 8v8l9 5 9-5z"/><path d="m3 8 9 5 9-5M12 13v8"/>',cli:'<circle cx="12" cy="8" r="4"/><path d="M4 21c1.5-4 4.5-6 8-6s6.5 2 8 6"/>',
  rede:'<circle cx="5" cy="6" r="2"/><circle cx="19" cy="6" r="2"/><circle cx="12" cy="18" r="2"/><path d="M7 6h10M6 8l5 8M18 8l-5 8"/>',
  alerta:'<path d="M12 3 2 20h20z"/><path d="M12 10v4M12 17h.01"/>',com:'<path d="M4 5h16v11H8l-4 4z"/><path d="M8 9h8M8 12h5"/>',criar:'<path d="M12 5v14M5 12h14"/><rect x="3" y="3" width="18" height="18" rx="3"/>',pagar:'<rect x="3" y="6" width="18" height="13" rx="2"/><path d="M3 10h18M7 15h3"/>',
  doc:'<path d="M7 3h7l4 4v14H7z"/><path d="M14 3v4h4M10 12h5M10 16h5"/>',conf:'<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/>'};
/* troca o texto visível de um botão sem mexer no ícone */
function rotulo(b,novo){if(!b)return;const alvo=b.querySelector(".mi-l")||b;const t=[...alvo.childNodes].reverse().find(n=>n.nodeType===3&&n.textContent.trim());
  if(t){if(t.textContent.trim()!==novo)t.textContent=novo}else if(!alvo.querySelector("svg,i"))alvo.textContent=novo}
const porTexto=(raiz,txt)=>raiz?[...raiz.querySelectorAll("button")].find(b=>b.textContent.replace(/[⌄⌃]/g,"").trim()===txt):null;
const porAcao=(raiz,re)=>raiz?[...raiz.querySelectorAll("button")].find(b=>re.test(b.getAttribute("onclick")||"")):null;

/* ---------- cliente ---------- */
function cliente(){if(typeof currentUser==="undefined"||currentUser?.role!=="cliente")return;const nav=document.querySelector("#sidebar .menu");if(!nav)return;
  let criar=$("menuCriarEncomenda");
  if(!criar){criar=document.createElement("button");criar.type="button";criar.id="menuCriarEncomenda";criar.innerHTML=SVG(ICONE.criar)+"Criar encomenda";
    criar.setAttribute("onclick","window.elologCriarEncomenda?elologCriarEncomenda.abrir(this):showPage('clientSimulation',this)");nav.appendChild(criar)}
  /* Pagamentos passa a ser uma entrada própria; o grupo fica só com Documentos e Centro documental */
  const pag=$("menuPayments");if(pag&&pag.parentElement?.id==="clientFinanceSubmenu"){pag.classList.add("menu-esq-topo");if(!pag.querySelector("svg"))pag.insertAdjacentHTML("afterbegin",SVG(ICONE.pagar));nav.appendChild(pag)}
  const fin=$("menuFinance");if(fin)rotulo(fin,"Documentos");
  const ordem={menuDashboard:1,menuSimulation:2,menuCriarEncomenda:3,menuOrders:4,clientOrdersSubmenu:5,menuDirectOrders:6,menuPayments:7,menuFinance:8,clientFinanceSubmenu:9,menuHelp:10,clientHelpSubmenu:11};
  Object.entries(ordem).forEach(([id,n])=>{const e=$(id);if(e)e.style.order=String(n)});
  [criar,pag].forEach(b=>{if(b)b.style.display="block"})}

/* ---------- administração ---------- */
function admin(){const m=$("adminMenuStructure");if(!m||typeof currentUser==="undefined"||currentUser?.role!=="admin")return;
  const grupo=id=>$(id)?.closest(".provider-menu-group")?.querySelector(".provider-menu-main");
  rotulo(grupo("adminGrpFin"),"Financeiro");rotulo(grupo("adminGrpOp"),"Operações");
  rotulo(porTexto($("adminGrpPrest"),"Prestadores ativos"),"Ativos");rotulo(porTexto($("adminGrpFin"),"Planos e subscrições"),"Planos");
  const op=$("adminGrpOp");if(op){rotulo(porAcao(op,/elologPedidoContacto/),"Criar encomenda");rotulo(op.querySelector("#adminMenuTerreno"),"Acompanhamento");
    [porAcao(op,/adminOperations/),porAcao(op,/adminClients/),porAcao(op,/elologPedidoContacto/),porAcao(op,/elologEncDiretasGestao/),op.querySelector("#adminMenuTerreno")].forEach(b=>{if(b)op.appendChild(b)})}
  rotulo(porTexto($("adminGrpSis"),"Auditoria de prestador"),"Auditoria do prestador");
  /* Configurações passa a entrada própria, a seguir a «Relatórios e definições» */
  const sis=$("adminGrpSis"),cfg=porAcao(sis,/adminSettings/);
  if(cfg){cfg.className="provider-menu-main";cfg.innerHTML=`<span class="mi-l">${SVG(ICONE.conf)}Configurações</span>`;sis.closest(".provider-menu-group").after(cfg)}
  /* v135: «Relatórios»; Operações antes de Subscrições; Apoio, Email e Chat juntos em «Comunicação» */
  rotulo(grupo("adminGrpSis"),"Relatórios");
  const gOp=$("adminGrpOp")?.closest(".provider-menu-group"),gFin=$("adminGrpFin")?.closest(".provider-menu-group");if(gOp&&gFin&&gOp.compareDocumentPosition(gFin)&Node.DOCUMENT_POSITION_PRECEDING)gFin.before(gOp);
  if(!$("adminGrpCom")){const soltos=[porAcao(m,/showAdminPage\('adminSupport'/),porAcao(m,/elologEmail\.abrir/),porAcao(m,/elologChat\.abrir/)].filter(b=>b&&!b.closest(".provider-submenu"));
    if(soltos.length>1){const g=document.createElement("div");g.className="provider-menu-group";
      g.innerHTML=`<button type="button" class="provider-menu-main" aria-expanded="false" onclick="toggleAdminGroup('adminGrpCom',this)"><span class="mi-l">${SVG(ICONE.com)}Comunicação</span><span>⌄</span></button><div id="adminGrpCom" class="provider-submenu"></div>`;
      soltos[0].before(g);const sub=g.querySelector("#adminGrpCom");
      soltos.forEach(b=>{const t=b.textContent.replace(/\s+/g," ").trim();b.className="";b.textContent=t;sub.appendChild(b)})}}
  try{areas(m)}catch(e){console.warn("menu em 9 áreas",e)}}

/* v300 (redesign enterprise, fase 2): menu da administração em 9 áreas — Centro de comando (fora deste bloco), Encomendas,
   Clientes (grupo desde a fase 4), Prestadores, Operações, Rede logística, Financeiro, Alertas e ocorrências, Auditoria e segurança — e depois
   Comunicação, Relatórios, Site público e Configurações. Os botões antigos continuam a abrir as mesmas páginas; só mudam de sítio.
   As páginas novas abrem-se com elologCC.abrir (app/administracao/cc-*.js). Idempotente: pode correr várias vezes. */
function areas(m){const cc=k=>`window.elologCC&&elologCC.abrir('${k}',this)`;
  const topo=(id,txt,ic,acao,k)=>{let b=$(id);if(!b){b=document.createElement("button");b.type="button";b.id=id;b.className="provider-menu-main";
    b.innerHTML=`<span class="mi-l">${SVG(ICONE[ic])}${txt}</span>`;b.setAttribute("onclick",acao);if(k)b.dataset.cc=k}return b};
  const item=(sub,id,txt,k)=>{let b=$(id);if(!b){b=document.createElement("button");b.type="button";b.id=id;b.textContent=txt;b.setAttribute("onclick",cc(k));b.dataset.cc=k}sub.prepend(b);return b};
  const g=id=>$(id)?.closest(".provider-menu-group");
  /* Encomendas: a tabela global, as diretas e criar encomenda (saem de Operações) */
  if(!$("adminGrpEnc")){const d=document.createElement("div");d.className="provider-menu-group";
    d.innerHTML=`<button type="button" class="provider-menu-main" aria-expanded="false" onclick="toggleAdminGroup('adminGrpEnc',this);this.setAttribute('aria-expanded',document.getElementById('adminGrpEnc').classList.contains('open'))"><span class="mi-l">${SVG(ICONE.enc)}Encomendas</span><span>⌄</span></button><div id="adminGrpEnc" class="provider-submenu"></div>`;m.prepend(d)}
  const enc=$("adminGrpEnc"),op=$("adminGrpOp");
  [porAcao(m,/elologEncDiretasGestao/),porAcao(m,/elologPedidoContacto/)].forEach(b=>{if(b&&b.parentElement!==enc)enc.appendChild(b)});
  item(enc,"adminCcMenuEnc","Todas as encomendas","encomendas");
  /* Clientes: grupo próprio com a lista 360° (fase 4) e a página antiga de pedidos e contas */
  if(!$("adminGrpCli")){const d=document.createElement("div");d.className="provider-menu-group";
    d.innerHTML=`<button type="button" class="provider-menu-main" aria-expanded="false" onclick="toggleAdminGroup('adminGrpCli',this);this.setAttribute('aria-expanded',document.getElementById('adminGrpCli').classList.contains('open'))"><span class="mi-l">${SVG(ICONE.cli)}Clientes</span><span>⌄</span></button><div id="adminGrpCli" class="provider-submenu"></div>`;m.prepend(d)}
  const cg=$("adminGrpCli"),cli=porAcao(m,/showAdminPage\('adminClients'/);
  if(cli&&cli.parentElement!==cg){cli.className="";cli.textContent="Pedidos e contas";cg.appendChild(cli)}
  item(cg,"adminCcMenuCli","Todos os clientes","clientes");
  /* CRM de recuperação (migração 20261219200000): no fim do grupo Clientes */
  cg.appendChild(item(cg,"adminCcMenuCrm","Recuperação (CRM)","crm"));
  /* Operações: a vista por prestador e o acompanhamento no terreno */
  if(op){rotulo(porAcao(op,/showAdminPage\('adminOperations'/),"Por prestador")}
  /* Prestadores: junta a auditoria do prestador (estava em Relatórios) */
  const aud=porAcao(m,/abrirAuditoria/),pr=$("adminGrpPrest");if(aud&&pr&&aud.parentElement!==pr)pr.appendChild(aud);
  if(pr)item(pr,"adminCcMenuPrest","Todos os prestadores","prestadores");
  /* Auditoria e segurança: o registo completo primeiro */
  const conf=$("adminGrpConf");if(conf){rotulo(g("adminGrpConf")?.querySelector(".provider-menu-main"),"Auditoria e segurança");
    rotulo(porAcao(conf,/showAdminPage\('adminSecurity'/),"Sessões e bloqueios");item(conf,"adminCcMenuAud","Registo de auditoria","auditoria")}
  const ordem=[g("adminGrpEnc"),g("adminGrpCli"),g("adminGrpPrest"),g("adminGrpOp"),topo("adminCcMenuRede","Rede logística","rede",cc("rede"),"rede"),g("adminGrpFin"),
    topo("adminCcMenuOcorr","Alertas e ocorrências","alerta",cc("ocorrencias"),"ocorrencias"),g("adminGrpConf"),g("adminGrpCom"),g("adminGrpSis"),
    $("adminSiteGrupo"),porAcao(m,/showAdminPage\('adminSettings'/)].filter(Boolean);
  ordem.forEach(e=>{if(e.parentElement!==m||m.lastElementChild!==e)m.appendChild(e)})}

/* v203 (pedido da ana, 18/12: «melhorar as opções dos submenus»): um grupo com uma só opção visível deixa de abrir uma lista
   com essa opção repetida (ex.: Documentos → Documentos, Relatórios → Relatórios, Operações → Por prestador). O botão do grupo
   passa a abrir logo a página; se o grupo voltar a ter 2 ou mais opções (permissões, módulos que acrescentam entradas), volta ao normal. */
function diretos(){const sb=document.getElementById("sidebar");if(!sb)return;const vis=b=>!b.hidden&&getComputedStyle(b).display!=="none";
  const pares=[...sb.querySelectorAll("button.client-group")].map(h=>[h,$(((h.dataset.grupoOrig||h.getAttribute("onclick")||"").match(/toggleClientGroup\('([^']+)'/)||[])[1])])
    .concat([...sb.querySelectorAll("#adminMenuStructure .provider-menu-group>.provider-menu-main")].map(h=>[h,h.nextElementSibling]));
  pares.forEach(([h,sub])=>{if(!h||!sub||!sub.matches(".client-submenu,.provider-submenu"))return;const its=[...sub.querySelectorAll(":scope>button")].filter(vis);
    const so=its.length===1&&its[0].getAttribute("onclick")?its[0]:null;
    if(so){if(!h.dataset.grupoOrig)h.dataset.grupoOrig=h.getAttribute("onclick")||"";const acao=so.getAttribute("onclick");if(h.getAttribute("onclick")!==acao)h.setAttribute("onclick",acao);
      if(!h.classList.contains("menu-direto")){h.classList.add("menu-direto");h.removeAttribute("aria-expanded");sub.classList.add("menu-direto-sub")}}
    else if(h.dataset.grupoOrig!==undefined){h.setAttribute("onclick",h.dataset.grupoOrig);delete h.dataset.grupoOrig;h.classList.remove("menu-direto");sub.classList.remove("menu-direto-sub")}})}
/* v205 (pedido da ana, 18/12: «um modelo que combina com um painel de administração»): o menu da administração passa a ter
   secções com título, como num painel de gestão: Operação (o dia a dia), Negócio (clientes, prestadores e dinheiro) e
   Plataforma (comunicação, segurança, relatórios, site e configurações). Os grupos continuam a abrir um de cada vez;
   o grupo da página aberta fica aberto. Só muda a ordem e junta os títulos: os botões são os mesmos. */
const SECOES=[["Operação",[()=>g("adminGrpEnc"),()=>g("adminGrpOp"),()=>$("adminCcMenuRede"),()=>$("adminCcMenuOcorr")]],
  ["Negócio",[()=>g("adminGrpCli"),()=>g("adminGrpPrest"),()=>g("adminGrpFin")]],
  ["Plataforma",[()=>g("adminGrpCom"),()=>g("adminGrpConf"),()=>g("adminGrpSis"),()=>$("adminSiteGrupo"),()=>porAcao($("adminMenuStructure"),/showAdminPage\('adminSettings'/)]]];
function g(id){return $(id)?.closest(".provider-menu-group")||null}
function secoes(){const m=$("adminMenuStructure");if(!m||typeof currentUser==="undefined"||currentUser?.role!=="admin")return;
  SECOES.forEach(([nome,its],i)=>{const els=its.map(f=>{try{return f()}catch(_){return null}}).filter(e=>e&&e.parentElement===m);if(!els.length)return;
    let t=m.querySelector(`:scope>.adm-secao[data-s="${i}"]`);if(!t){t=document.createElement("div");t.className="adm-secao";t.dataset.s=String(i);t.setAttribute("role","presentation");t.textContent=nome}
    [t,...els].forEach(e=>{if(m.lastElementChild!==e)m.appendChild(e)})});
  /* o que não entrou numa secção (entradas que outros módulos juntem) fica no fim, como antes */
  [...m.children].filter(e=>!e.classList.contains("adm-secao")&&!SECOES.some(([,its])=>its.some(f=>{try{return f()===e}catch(_){return false}}))).forEach(e=>{if(m.lastElementChild!==e)m.appendChild(e)});
  /* o grupo da opção ativa fica aberto (os outros fechados), para se ver onde se está */
  const at=m.querySelector(".provider-submenu button.active");const sub=at?.closest(".provider-submenu");
  if(sub&&!sub.classList.contains("open")&&!sub.classList.contains("menu-direto-sub")){m.querySelectorAll(".provider-submenu.open").forEach(x=>x.classList.remove("open"));sub.classList.add("open")}}
function aplicar(){try{cliente()}catch(e){console.warn("menu do cliente",e)}try{admin()}catch(e){console.warn("menu da administração",e)}try{diretos()}catch(e){console.warn("submenus diretos",e)}try{secoes()}catch(e){console.warn("secções da administração",e)}}
const conf=window.configureRole;if(typeof conf==="function"&&!conf.__esq){const n=function(){const r=conf.apply(this,arguments);aplicar();setTimeout(aplicar,0);setTimeout(aplicar,900);return r};n.__esq=1;window.configureRole=n}
if(document.readyState==="loading")document.addEventListener("DOMContentLoaded",aplicar);else aplicar();
window.addEventListener("load",()=>setTimeout(aplicar,300));
window.elologMenusEsquema={aplicar};
})();
