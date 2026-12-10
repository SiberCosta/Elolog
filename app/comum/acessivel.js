/* Elolog — acessibilidade no telemóvel (pedido do Siber 10/12, «Acessibilidade e telemóvel»).
   1) Menu lateral fechado (fora do ecrã) deixa de receber o foco do teclado e do leitor de ecrã (inert): antes, quem usava
      Tab passava por 13 entradas invisíveis antes de chegar ao conteúdo.
   2) O botão ☰ diz se o menu está aberto (aria-expanded); ao abrir, o foco vai para o menu; Esc fecha e devolve o foco.
   Não muda o que o menu faz: só lê a classe «open» que toggleSidebar()/closeSidebar() já põem. */
(function(){"use strict";
const sb=()=>document.getElementById("sidebar"),botao=()=>document.querySelector(".mobile-menu");
const fora=s=>{const r=s.getBoundingClientRect();return r.right<=1||r.left>=innerWidth-1};
let antes=null;
function aplicar(){const s=sb();if(!s)return;const b=botao(),aberto=s.classList.contains("open");
  const esconder=!aberto&&innerWidth<=900&&fora(s);if(s.inert!==esconder)s.inert=esconder;
  if(b){const v=String(aberto);if(b.getAttribute("aria-expanded")!==v)b.setAttribute("aria-expanded",v)}
  if(aberto&&antes===false&&innerWidth<=900){const alvo=s.querySelector(".sidebar-mobile-close")||s.querySelector("button");try{alvo&&alvo.focus({preventScroll:true})}catch(_){}}
  if(!aberto&&antes===true&&s.contains(document.activeElement)&&b)try{b.focus({preventScroll:true})}catch(_){}
  antes=aberto}
function iniciar(){const s=sb();if(!s)return setTimeout(iniciar,500);
  new MutationObserver(()=>setTimeout(aplicar,320)/* espera o fim da animação de entrada/saída */).observe(s,{attributes:true,attributeFilter:["class"]});
  addEventListener("resize",aplicar);
  document.addEventListener("keydown",e=>{if(e.key==="Escape"&&sb()?.classList.contains("open")&&innerWidth<=900&&typeof closeSidebar==="function"){closeSidebar();const b=botao();b&&b.focus()}});
  aplicar()}
document.readyState==="loading"?document.addEventListener("DOMContentLoaded",iniciar):iniciar();
})();
