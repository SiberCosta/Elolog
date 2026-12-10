/* Elolog — simulação «preço sempre à vista» (proposta v19, secção 07). Pedido do Siber 10/12.
   Telemóvel (<900px): barra fixa em baixo com o preço e o resumo da carga, enquanto o resumo da página não está à vista;
   «Continuar» carrega no botão que já existe («Avançar para propostas»), por isso a validação e o fluxo não mudam.
   Computador: o resumo acompanha o formulário (CSS em sim-barra.css). Só lê o que a página já mostra. */
(function(){"use strict";
const $=id=>document.getElementById(id),PAG="clientSimulation";let barra,resumoVisivel=false;
const txt=id=>($(id)?.textContent||"").trim();
function botaoAvancar(){const b=document.querySelector("#"+PAG+' [onclick="runClientSimulation()"]');return b&&b.offsetParent?b:null}
function criar(){const pag=$(PAG);if(!pag||barra)return;barra=document.createElement("div");barra.className="sb-barra";barra.hidden=true;
  barra.setAttribute("role","region");barra.setAttribute("aria-label","Estimativa");
  barra.innerHTML='<div class="sb-info"><small class="sb-rotulo">Preço</small><strong class="sb-preco"></strong><span class="sb-carga"></span></div>'+
    '<button type="button" class="btn-primary sb-continuar">Continuar</button>';
  barra.querySelector(".sb-continuar").onclick=()=>{const b=botaoAvancar();if(b)b.click();else{const r=pag.querySelector(".ss-resumo");if(r)r.scrollIntoView({behavior:"smooth",block:"center"})}};
  pag.appendChild(barra);
  const r=pag.querySelector(".ss-resumo");if(r&&"IntersectionObserver"in window)new IntersectionObserver(es=>{resumoVisivel=es.some(e=>e.isIntersecting);desenhar()}).observe(r);
  new MutationObserver(desenhar).observe(pag,{subtree:true,childList:true,characterData:true,attributes:true,attributeFilter:["hidden","class"]})}
function desenhar(){if(!barra)return;const pag=$(PAG),ativo=pag&&pag.classList.contains("active")&&innerWidth<900;
  const preco=txt("clientResTotal")||"—",carga=[txt("clientResPackages")&&txt("clientResPackages")!=="0"?txt("clientResPackages")+" vol.":"",txt("clientResVolWeight"),txt("clientResVolume")].filter(Boolean).join(" · ");
  const ver=!!(ativo&&!resumoVisivel&&botaoAvancar());
  if(barra.hidden===ver)barra.hidden=!ver;
  document.body.classList.toggle("sb-com-barra",ver);
  const p=barra.querySelector(".sb-preco"),c=barra.querySelector(".sb-carga");
  if(p.textContent!==preco){p.textContent=preco;p.classList.toggle("sb-espera",!/\d/.test(preco))}
  if(c.textContent!==carga)c.textContent=carga;
  const rs=pag&&pag.querySelector(".ss-resumo");if(rs){const ao=pag.querySelector(".ss-cartao"),lado=ao&&rs.getBoundingClientRect().left>ao.getBoundingClientRect().left+40;
    const fixo=!!(innerWidth>=900&&lado&&rs.offsetHeight<innerHeight-110);if(rs.classList.contains("sb-fixo")!==fixo)rs.classList.toggle("sb-fixo",fixo)}
  const t=$("clientResTotal");if(t){const sem=!/\d/.test(t.textContent);if(t.classList.contains("sb-sem-valor")!==sem)t.classList.toggle("sb-sem-valor",sem)}}
function iniciar(){criar();desenhar();addEventListener("resize",desenhar)}
document.readyState==="loading"?document.addEventListener("DOMContentLoaded",iniciar):iniciar();
window.elologSimBarra={desenhar};
})();
