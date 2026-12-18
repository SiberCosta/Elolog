/* Elolog — ações dos cartões à vista (v277, pedido do Siber 10/12; substitui na aplicação a regra «uma ação por cartão»,
   partilhado/scripts/uma-acao.js, que escondia as outras ações em «Mais ações»). O ficheiro partilhado não muda (ADR-015).
   Agora, num cartão com várias ações:
   - a ação principal fica cheia, as outras ficam à vista como botões discretos ao lado, e as de risco (eliminar, cancelar,
     recusar) passam para o fim em texto vermelho, separadas;
   - só quando há mais de 4 ações é que as que sobram (nunca a principal) vão para um botão «⋯» no fim.
   Os botões não são copiados: continuam com os mesmos onclick, ids e permissões. Não mexe em formulários, janelas,
   separadores, filtros, menus de navegação, mosaicos de atalhos e botões só com ícone. Excluir: classe «ds-varias-acoes». */
(function(){"use strict";
const CARTAO='[class*="card"],[class*="cartao"],[class*="-row"],[class*="-item"],.pw,article,li';
const FORA='nav,#sidebar,.sidebar,header,footer,form,dialog,[role=dialog],.pm-fundo,.modal,.modal-content,.pm-rodape,[role=tablist],[role=toolbar],'+
  '.pv-abas,.pv-pers,.fs-filtros,.client-payment-tabs,.provider-history-tabs,.paginacao,.pagination,.acoes-mais,.pr-mais,.ds-varias-acoes,'+
  '.client-sim-section,.field-dashboard-actions,.atalhos,.quick-actions,[class*="quick-action"],.vz,.employee-empty,.v19-abas';
const PRINC=/(^|\s)(btn-primary|btn-success|primary-btn|primary|principal|bt-urgente|btn-client|btn-simulate)(\s|$)/;
/* v204 (pedido da ana, 18/12: «diminuindo… os botões»): com mais de 3 ações, ficam à vista a principal e mais uma; as outras
   (incluindo as de risco) vão para «⋯». Antes eram 4 à vista. */
const PERIGO=/elimin|apagar|remov|cancel|rejeit|recus|delete/i,MAX=3;
const txt=e=>(e.textContent||"").replace(/\s+/g," ").trim();
const visivel=b=>!!(b.offsetWidth||b.offsetHeight||b.getClientRects().length)&&getComputedStyle(b).visibility!=="hidden";
const mosaico=b=>/tile|atalho|mosaico/.test(b.className)||!!b.querySelector("div,p,h2,h3,h4,small");
function acao(b){if(!(b.tagName==="BUTTON"||(b.tagName==="A"&&/btn|acao|action/.test(b.className))))return false;
  if(b.getAttribute("role")==="tab"||b.hasAttribute("aria-pressed")||b.closest("summary"))return false;
  const t=txt(b);if(t.length<2||/^[×✕+−\-⋯]$/.test(t))return false;return !mosaico(b)}
const risco=b=>PERIGO.test(txt(b)+" "+(b.getAttribute("onclick")||""));

/* um cartão que a versão anterior já tinha arrumado em «Mais ações» volta a ter os botões à vista */
function desfazer(g){const d=g.querySelector(":scope>details.ds-mais");if(!d)return;
  [...d.querySelectorAll("[role=menuitem]")].forEach(b=>{b.removeAttribute("role");g.insertBefore(b,d)});d.remove()}

/* v204: botões que outros módulos juntam depois (ex.: «Ficha», «Ocorrências») vão para o «⋯» quando o cartão já tem
   a principal e mais uma à vista; antes ficavam soltos ao lado e o cartão voltava a ter 5 ou 6 botões. */
function tardios(g){const ja=c=>/(^|\s)ac-(principal|sec|perigo|mais)(\s|$)/.test(c.className);
  const novos=[...g.children].filter(b=>acao(b)&&visivel(b)&&!ja(b));if(!novos.length)return;
  const vistos=[...g.children].filter(b=>acao(b)&&visivel(b)&&ja(b)).length;
  let mais=g.querySelector(":scope>details.ac-mais");if(!mais&&vistos+novos.length<=MAX){novos.forEach(b=>b.classList.add(risco(b)?"ac-perigo":"ac-sec"));return}
  if(!mais){mais=document.createElement("details");mais.className="acoes-mais ds-mais ac-mais";
    mais.innerHTML='<summary aria-label="Outras ações" title="Outras ações">⋯</summary><div role="menu"></div>';
    mais.addEventListener("click",e=>{if(e.target.closest("[role=menuitem]"))mais.open=false});g.appendChild(mais)}
  const menu=mais.lastElementChild;novos.forEach(b=>{b.classList.add(risco(b)?"ac-perigo":"ac-sec");b.setAttribute("role","menuitem");menu.appendChild(b)})}
function grupo(g){if(g.dataset.acoesVista){if(!g.closest(FORA))tardios(g);return}if(g.closest(FORA)||!g.closest(CARTAO))return;
  const filhos=[...g.children];if(filhos.some(x=>/^(INPUT|SELECT|TEXTAREA)$/.test(x.tagName)))return;
  if(filhos.some(x=>x.tagName==="BUTTON"&&mosaico(x)))return;
  const bs=filhos.filter(acao),vis=bs.filter(visivel);if(vis.length<2)return;
  g.dataset.acoesVista="1";desfazer(g);g.classList.add("ac-grupo");
  const principal=vis.find(b=>PRINC.test(b.className))||vis.find(b=>!risco(b))||vis[0];
  principal.classList.add("ac-principal");
  const sec=vis.filter(b=>b!==principal&&!risco(b)),perigo=vis.filter(b=>b!==principal&&risco(b));
  sec.forEach(b=>b.classList.add("ac-sec"));perigo.forEach(b=>b.classList.add("ac-perigo"));
  perigo.forEach(b=>g.appendChild(b));   // as de risco passam para o fim; as outras mantêm a ordem
  if(vis.length<=MAX)return;
  const sobra=[...sec.slice(MAX-2),...perigo];if(!sobra.length)return;   // ficam à vista a principal e mais 1 (MAX-2)
  const mais=document.createElement("details");mais.className="acoes-mais ds-mais ac-mais";
  mais.innerHTML='<summary aria-label="Outras ações" title="Outras ações">⋯</summary><div role="menu"></div>';
  mais.addEventListener("click",e=>{if(e.target.closest("[role=menuitem]"))mais.open=false});
  const menu=mais.lastElementChild;sobra.forEach(b=>{b.setAttribute("role","menuitem");menu.appendChild(b)});g.appendChild(mais)}

function rever(r){const base=r&&r.querySelectorAll?r:document,vistos=new Set();
  base.querySelectorAll("button,a[class*=btn]").forEach(b=>{const g=b.parentElement;if(g&&!vistos.has(g)){vistos.add(g);try{grupo(g)}catch(_){}}})}
document.addEventListener("click",e=>document.querySelectorAll("details.ac-mais[open]").forEach(d=>{if(!d.contains(e.target))d.open=false}));
document.addEventListener("keydown",e=>{if(e.key==="Escape")document.querySelectorAll("details.ac-mais[open]").forEach(d=>{d.open=false;d.querySelector("summary").focus()})});
function iniciar(){rever(document);let fila=[],t,tp;
  new MutationObserver(rs=>{rs.forEach(x=>{if(x.type==="attributes"){clearTimeout(tp);tp=setTimeout(()=>rever(document),120);return}
    x.addedNodes.forEach(n=>{if(n.nodeType===1)fila.push(n)})});
    clearTimeout(t);t=setTimeout(()=>{const f=fila;fila=[];f.forEach(n=>{if(n.isConnected)rever(n.parentElement||n)})},60)})
  .observe(document.body,{childList:true,subtree:true,attributes:true,attributeFilter:["class","hidden"]})}
window.elologUmaAcao=rever;window.elologAcoesCartao=rever;
document.readyState==="loading"?document.addEventListener("DOMContentLoaded",iniciar):iniciar();
})();
