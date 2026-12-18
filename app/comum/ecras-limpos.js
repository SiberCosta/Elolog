/* Elolog — ecrãs mais limpos (v204, fase 2 do pedido da ana a 18/12). Estilos em ecras-limpos.css.
   1. O título de um cartão igual ao título da página (ex.: «Em trânsito» por baixo de «Em trânsito») fica escondido.
   2. No cartão da etapa, o texto de ajuda passa para o title (o CSS esconde o parágrafo para caber numa linha).
   Não muda dados nem ações. */
(function(){"use strict";
const norm=v=>String(v||"").replace(/\s+/g," ").trim().toLowerCase();
function limpar(){const main=document.querySelector("#app main");if(!main)return;const tit=norm(document.getElementById("pageTitle")?.textContent);
  const ativa=main.querySelector(":is(.page,.provider-page).active");if(!ativa)return;
  ativa.querySelectorAll(":scope>.card>.card-title").forEach(t=>{const h=t.querySelector(":scope>h3:only-child");const rep=!!h&&!!tit&&norm(h.textContent)===tit;
    if(t.classList.contains("el-titulo-repetido")!==rep)t.classList.toggle("el-titulo-repetido",rep)});
  ativa.querySelectorAll(".et-cartao:not([title])").forEach(c=>{const p=c.querySelector(":scope>p:not(.et-seguinte)");if(p)c.title=p.textContent.trim()})}
let pedido=0;const agendar=()=>{if(pedido)return;pedido=requestAnimationFrame(()=>{pedido=0;try{limpar()}catch(_){}})};
function vigiar(){const mn=document.querySelector("#app main"),t=document.getElementById("pageTitle");if(!mn)return setTimeout(vigiar,500);
  new MutationObserver(agendar).observe(mn,{subtree:true,childList:true,attributes:true,attributeFilter:["class"]});
  if(t)new MutationObserver(agendar).observe(t,{childList:true,characterData:true,subtree:true});agendar()}
document.readyState==="loading"?document.addEventListener("DOMContentLoaded",vigiar):vigiar();
})();
