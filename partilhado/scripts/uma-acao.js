/* Elolog — uma ação por cartão (v196). Regra do sistema de design: cada cartão mostra só UM botão (a ação principal);
   as outras ações do mesmo cartão passam para «Mais ações» (o mesmo menu já usado nas linhas com muitas ações).
   Os botões são MOVIDOS, não copiados: continuam a ter os mesmos onclick, ids e permissões, por isso nada deixa de funcionar.
   Não mexe em: formulários, janelas, separadores e filtros, paginação, menus de navegação, mosaicos de atalhos e botões só com ícone.
   Para excluir um cartão: classe «ds-varias-acoes» no cartão ou no grupo de botões. Corre no site e na aplicação. */
(function(){"use strict";
var CARTAO='[class*="card"],[class*="cartao"],[class*="-row"],[class*="-item"],.pw,article,li';
var FORA='nav,#sidebar,.sidebar,header,footer,form,dialog,[role=dialog],.pm-fundo,.modal,.modal-content,.pm-rodape,[role=tablist],[role=toolbar],'+
  '.pv-abas,.pv-pers,.fs-filtros,.client-payment-tabs,.provider-history-tabs,.paginacao,.pagination,.acoes-mais,.pr-mais,.ds-varias-acoes,'+
  '.client-sim-section,.field-dashboard-actions,.atalhos,.quick-actions,[class*="quick-action"],.vz,.employee-empty';
var PRINC=/(^|\s)(btn-primary|btn-success|primary-btn|primary|principal|bt-urgente|btn-client|btn-simulate)(\s|$)/;
var PERIGO=/elimin|apagar|remov|cancel|rejeit|recus|delete/i;
function txt(e){return (e.textContent||"").replace(/\s+/g," ").trim()}
function visivel(b){return !!(b.offsetWidth||b.offsetHeight||b.getClientRects().length)&&getComputedStyle(b).visibility!=="hidden"}
/* botão de ação: com texto, não é separador/alternador nem mosaico com conteúdo em bloco */
function acao(b){if(!(b.tagName==="BUTTON"||(b.tagName==="A"&&/btn|acao|action/.test(b.className))))return false;
  if(b.getAttribute("role")==="tab"||b.hasAttribute("aria-pressed")||b.getAttribute("role")==="menuitem"||b.closest("summary"))return false;
  var t=txt(b);if(t.length<2||/^[×✕+−\-]$/.test(t))return false;
  return !mosaico(b)}
/* mosaico de atalho: botão com subtítulo ou blocos (ex.: «Criar encomenda · Registo direto com preço») */
function mosaico(b){return /tile|atalho|mosaico/.test(b.className)||!!b.querySelector("div,p,h2,h3,h4,small")}
function grupo(g){if(g.dataset.umaAcao||g.closest(FORA)||!g.closest(CARTAO))return;
  var filhos=[].slice.call(g.children);if(filhos.some(function(x){return /^(INPUT|SELECT|TEXTAREA)$/.test(x.tagName)}))return;
  var bs=filhos.filter(acao);if(bs.length<2)return;
  if(filhos.some(function(x){return x.tagName==="BUTTON"&&mosaico(x)}))return;   // grelha de atalhos
  var vis=bs.filter(visivel);if(vis.length<2)return;
  g.dataset.umaAcao="1";
  var principal=vis.filter(function(b){return PRINC.test(b.className)})[0]||vis.filter(function(b){return !PERIGO.test(txt(b)+" "+(b.getAttribute("onclick")||""))})[0]||vis[0];
  var mais=g.querySelector(":scope>details.acoes-mais,:scope>details.pr-mais,:scope>*>details.pr-mais");
  if(!mais){mais=document.createElement("details");mais.className="acoes-mais ds-mais";
    mais.innerHTML='<summary aria-label="Mais ações">Mais ações</summary><div role="menu"></div>';
    mais.addEventListener("click",function(e){if(e.target.closest("[role=menuitem]"))mais.open=false});
    principal.insertAdjacentElement("afterend",mais)}
  var menu=mais.querySelector("[role=menu]")||mais.lastElementChild;
  bs.forEach(function(b){if(b===principal)return;b.setAttribute("role","menuitem");
    if(PERIGO.test(txt(b)+" "+(b.getAttribute("onclick")||""))){b.classList.add("acao-perigo");menu.appendChild(b)}else menu.insertBefore(b,[].slice.call(menu.children).filter(function(x){return x.classList.contains("acao-perigo")||PERIGO.test(txt(x))})[0]||null)})}
function rever(r){var base=r&&r.querySelectorAll?r:document,vistos=new Set();
  [].slice.call(base.querySelectorAll("button,a[class*=btn]")).forEach(function(b){var g=b.parentElement;if(g&&!vistos.has(g)){vistos.add(g);try{grupo(g)}catch(e){}}});
  if(r&&r.parentElement&&r.matches&&r.matches("button"))try{grupo(r.parentElement)}catch(e){}}
document.addEventListener("click",function(e){[].slice.call(document.querySelectorAll("details.ds-mais[open]")).forEach(function(d){if(!d.contains(e.target))d.open=false})});
document.addEventListener("keydown",function(e){if(e.key==="Escape")[].slice.call(document.querySelectorAll("details.ds-mais[open]")).forEach(function(d){d.open=false;d.querySelector("summary").focus()})});
function iniciar(){rever(document);var fila=[],t,tp;
  new MutationObserver(function(rs){rs.forEach(function(x){if(x.type==="attributes"){clearTimeout(tp);tp=setTimeout(function(){rever(document)},120);return}
    x.addedNodes.forEach(function(n){if(n.nodeType===1)fila.push(n)})});
    clearTimeout(t);t=setTimeout(function(){var f=fila;fila=[];f.forEach(function(n){if(n.isConnected)rever(n.parentElement||n)})},60)})
  .observe(document.body,{childList:true,subtree:true,attributes:true,attributeFilter:["class","hidden"]})}
window.elologUmaAcao=rever;
if(document.readyState==="loading")document.addEventListener("DOMContentLoaded",iniciar);else iniciar()})();
