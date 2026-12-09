/* Elolog — tabelas em cartões no telemóvel (proposta v19, «Padrão das 12 tabelas no telemóvel»).
   Abaixo de 600 px cada linha passa a cartão: a 1.ª coluna é o título, as outras descem para pares rótulo/valor e a coluna de
   ações ocupa a largura toda. No ecrã largo nada muda. Só marca tabelas de ecrã com cabeçalho e 3 ou mais colunas.
   Fica de fora: documentos A4 (.cdoc-*), o painel vivo (.pv, já tem o seu), tabelas marcadas data-cartoes="nao" e linhas com
   colspan (estados vazios), que ficam como estão. Não muda dados nem ações: só acrescenta data-l e uma classe. */
(function(){"use strict";
const FORA='[data-cartoes="nao"],.pv,[class*="cdoc-"],.cd-folha,.fo-conta';
const texto=th=>(th.getAttribute("aria-label")||th.textContent||"").replace(/\s+/g," ").trim();
function marcar(t){if(t.dataset.cartoes||t.closest(FORA))return;
  const cab=t.tHead?.rows[t.tHead.rows.length-1];if(!cab){t.dataset.cartoes="sem";return}
  const nomes=[...cab.cells].map(texto);if(nomes.length<3||[...cab.cells].some(c=>c.colSpan>1)){t.dataset.cartoes="sem";return}
  t.dataset.cartoes="sim";t.classList.add("ds-cartoes");linhas(t,nomes)}
function linhas(t,nomes){[...t.tBodies].forEach(b=>[...b.rows].forEach(r=>{if(r.dataset.l)return;r.dataset.l="1";
  const cs=[...r.cells];if(cs.length!==nomes.length){r.classList.add("ds-cartao-inteiro");return}
  cs.forEach((c,i)=>{if(!c.hasAttribute("data-l"))c.setAttribute("data-l",nomes[i]||"");
    if(!nomes[i]||c.querySelector("button,a.btn-primary,a.btn-secondary,select"))c.classList.add("ds-cartao-acoes")})}))}
function varrer(){document.querySelectorAll("table:not([data-cartoes])").forEach(marcar);
  document.querySelectorAll('table[data-cartoes="sim"]').forEach(t=>{const cab=t.tHead?.rows[t.tHead.rows.length-1];if(cab)linhas(t,[...cab.cells].map(texto))})}
let tm=0;new MutationObserver(()=>{clearTimeout(tm);tm=setTimeout(varrer,120)}).observe(document.documentElement,{childList:true,subtree:true});
document.addEventListener("DOMContentLoaded",varrer);window.elologTabelasMovel={varrer,marcar};
})();
