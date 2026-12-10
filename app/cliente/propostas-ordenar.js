/* Elolog — ordenar as propostas comparadas (proposta v19 §08: Recomendação · Preço · Prazo · Fiabilidade). Pedido do Siber 10/12.
   Só muda a ordem dos cartões já desenhados (os mesmos elementos: a escolha e os atributos de que depende mantêm-se).
   Propostas sem valor no critério (pendentes, sem prazo ou com poucas avaliações) ficam no fim, nunca escondidas. */
(function(){"use strict";
const GRELHA="clientProviderProposalsGrid";let criterio="rec",ocupado=false;
const num=(c,k)=>{const v=c.dataset[k];return v===""||v==null||(k==="price"&&Number(v)<=0)?null:Number(v)};
const REGRAS={rec:null,preco:["price",1],prazo:["prazo",1],fiab:["fiab",-1]};
function ordenar(g){const cs=[...g.querySelectorAll(":scope > .pc-cartao")];if(cs.length<2)return;
  if(!cs.some(c=>c.dataset.ordemOriginal))cs.forEach((c,i)=>c.dataset.ordemOriginal=i);
  const r=REGRAS[criterio];const chave=c=>r?num(c,r[0]):null,orig=c=>Number(c.dataset.ordemOriginal);
  const fim=[...cs].sort((a,b)=>{if(!r)return orig(a)-orig(b);const x=chave(a),y=chave(b);if(x==null&&y==null)return orig(a)-orig(b);if(x==null)return 1;if(y==null)return-1;return(x-y)*r[1]||orig(a)-orig(b)});
  if(fim.every((c,i)=>cs[i]===c))return;ocupado=true;fim.forEach(c=>g.appendChild(c));ocupado=false}
function barra(g){const n=g.querySelectorAll(":scope > .pc-cartao").length;let b=g.previousElementSibling;if(!b||!b.classList.contains("po-barra")){
    b=document.createElement("div");b.className="po-barra";b.setAttribute("role","group");b.setAttribute("aria-label","Ordenar propostas");
    b.innerHTML=[["rec","Recomendação"],["preco","Preço"],["prazo","Prazo"],["fiab","Fiabilidade"]].map(([k,t])=>`<button type="button" data-po="${k}" aria-pressed="false">${t}</button>`).join("");
    b.addEventListener("click",e=>{const x=e.target.closest("[data-po]");if(!x)return;criterio=x.dataset.po;atualizar()});g.parentNode.insertBefore(b,g)}
  const ver=n>1;if(b.hidden===ver)b.hidden=!ver;b.querySelectorAll("[data-po]").forEach(x=>{const v=String(x.dataset.po===criterio);if(x.getAttribute("aria-pressed")!==v)x.setAttribute("aria-pressed",v)})}
function atualizar(){const g=document.getElementById(GRELHA);if(!g)return;barra(g);ordenar(g)}
function iniciar(){const g=document.getElementById(GRELHA);if(!g)return;
  new MutationObserver(()=>{if(ocupado)return;if(!g.querySelector(":scope > .pc-cartao[data-ordem-original]"))criterio="rec";atualizar()}).observe(g,{childList:true});atualizar()}
document.readyState==="loading"?document.addEventListener("DOMContentLoaded",iniciar):iniciar();
})();
