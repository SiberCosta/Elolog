/* Elolog — menu em lista simples (proposta v19; Siber escolheu 10/12): no prestador e no cliente, cada área do menu é uma só
   entrada. Clicar numa área abre a primeira subpágina a que a pessoa tem acesso; as subpáginas aparecem em separadores no topo
   do conteúdo. Os botões das subpáginas continuam no menu (escondidos), com os mesmos onclick e permissões: os separadores
   só os clicam, por isso nada deixa de funcionar. A administração mantém os grupos. */
(function(){"use strict";
const ativo=()=>document.body.classList.contains("modo-lat")&&!document.body.classList.contains("modo-admin");
/* só as áreas do próprio perfil: o menu da administração também está no DOM (escondido) e não pode dar separadores */
const FORA=":not(#adminMenuStructure *)",SUB_P=`#sidebar .provider-submenu${FORA}`,SUB_C=`#sidebar .client-submenu${FORA}`,MAIN=`#sidebar :is(.provider-menu-main,button.client-group)${FORA}`;
/* v284: o cliente só vê grupos do cliente. O grupo do terreno do prestador (providerFieldGroup) também está no DOM do cliente e o seu
   «Painel» (showProviderFieldPage('dashboard')) coincidia com o Início do cliente: apareciam Planeamento, Recolhas, Entregas… */
const eCliente=()=>{try{return currentUser?.role==="cliente"}catch(_){return document.body.classList.contains("client-dashboard-mode")}};
const subSel=()=>eCliente()?SUB_C:SUB_P;
const vis=b=>!b.hidden&&b.style.display!=="none"&&!b.closest("[hidden]");
const eAtivo=b=>b.matches(".active,.client-menu-active,[aria-current=page]");
const esc=v=>String(v??"").replace(/[&<>"]/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"}[c]));
function subDe(main){if(main.matches(".provider-menu-main"))return main.nextElementSibling;const m=(main.getAttribute("onclick")||"").match(/'([^']+)'/);return m?document.getElementById(m[1]):null}
let ultima=null;/* área (e separador) escolhidos por último: há subpáginas que abrem janelas ou secções de outra página */
const itens=s=>s?[...s.querySelectorAll("button")].filter(vis):[];
/* v202: o nome do separador sem o contador do menu (<span class="nv-conta">): antes o textContent colava o número ao nome
   («Programar recolhas5»). O contador passa a aparecer à parte, num círculo pequeno, e só quando há alguma coisa. */
const nome=b=>{const c=b.cloneNode(true);c.querySelectorAll(".nv-conta,.badge,[class*=conta]").forEach(x=>x.remove());return c.textContent.replace(/\s+/g," ").trim()};
const conta=b=>{const n=(b.querySelector(".nv-conta")?.textContent||"").trim();return/^\d+\+?$/.test(n)&&n!=="0"?n:""};

/* clicar numa área: vai para a primeira subpágina (em vez de abrir a lista por baixo) */
document.addEventListener("click",e=>{const m=e.target.closest?.(MAIN);if(!m||!ativo())return;const s=subDe(m),l=itens(s);if(!l.length)return;
  e.preventDefault();e.stopImmediatePropagation();const b=l.find(eAtivo)||l[0];ultima={s,i:l.indexOf(b),t:Date.now()};b.click()},true);
/* um clique noutra entrada do menu (fora das áreas) esquece a área lembrada */
document.addEventListener("click",e=>{const b=e.target.closest?.("#sidebar button");if(b&&!b.closest(`${SUB_P},${SUB_C}`)&&!b.matches(MAIN))ultima=null},true);

/* área atual: a subpágina marcada no menu ou, se se chegou por outro caminho, a que corresponde à página aberta */
const paginaAtiva=()=>document.querySelector("#app main :is(.page,.provider-page).active");
/* com data-pagina (prestador) só conta esse; sem ele (cliente) olha para o onclick. Antes, «Painel do terreno»
   (showProviderFieldPage('dashboard')) passava por ser o Painel e a Equipa ficava marcada no início */
const daPagina=(b,pg)=>!!pg&&(b.hasAttribute("data-pagina")?b.dataset.pagina===pg:(b.getAttribute("onclick")||"").includes(`'${pg}'`));
function grupoAtual(){if(ultima?.s.isConnected){const pg=paginaAtiva()?.id;if(Date.now()-ultima.t<1500)ultima.pg=pg;/* algumas subpáginas abrem a página com atraso */
    if(ultima.pg===pg||itens(ultima.s).some(b=>daPagina(b,pg)))return ultima.s}ultima=null;const subs=[...document.querySelectorAll(subSel())],pg=paginaAtiva()?.id;
  return subs.find(x=>itens(x).some(b=>daPagina(b,pg)&&eAtivo(b)))||subs.find(x=>itens(x).some(b=>daPagina(b,pg)))||subs.find(x=>itens(x).some(eAtivo))||null}
function indiceAtual(l,pg){const c=l.map((b,n)=>[b,n]).filter(([b])=>daPagina(b,pg));return(c.find(([b])=>eAtivo(b))||c[0]||[null,l.findIndex(eAtivo)])[1]}
function marcarArea(s){document.querySelectorAll("#sidebar .v19-area-ativa").forEach(x=>{if(!s||subDe(x)!==s)x.classList.remove("v19-area-ativa")});
  if(!s)return;const m=[...document.querySelectorAll(MAIN)].find(x=>subDe(x)===s);if(m&&!m.classList.contains("v19-area-ativa"))m.classList.add("v19-area-ativa")}/* v277: só mexe se mudar (classList.add repete a mutação e o observador entrava em ciclo) */

/* v207: no cliente, o showPage marcava a nova opção mas não desmarcava as anteriores dentro dos grupos: depois de abrir
   Documentos e Apoio, a página Pagamentos ficava com 3 opções realçadas e os separadores «Documentos | Centro documental».
   Aqui desmarca-se qualquer opção do cliente que abra outra página (showPage('…')) que não a que está aberta. */
function limparAtivos(){if(!eCliente())return;const pg=paginaAtiva()?.id;if(!pg)return;
  document.querySelectorAll(`#sidebar :is(.client-menu-active,[aria-current=page])${FORA}`).forEach(b=>{const m=(b.getAttribute("onclick")||"").match(/showPage\('([^']+)'/);
    if(m&&m[1]!==pg){b.classList.remove("client-menu-active","active");if(b.getAttribute("aria-current")==="page")b.removeAttribute("aria-current")}})}
function desenhar(){try{limparAtivos()}catch(_){}let bar=document.getElementById("v19Abas");const s=ativo()?grupoAtual():null,l=itens(s);
  marcarArea(l.length>1?s:null);
  if(!s||l.length<2){if(bar)bar.remove();return}
  const pg=paginaAtiva();if(!pg)return;
  let i=indiceAtual(l,pg.id);if(ultima?.s===s&&(i<0||!daPagina(l[i],pg.id)||!eAtivo(l[i])))i=ultima.i;
  /* a página já tem separadores próprios com os mesmos nomes (ex.: Financeiro): não repetir */
  const prop=[...pg.querySelectorAll(":is([role=tablist],[class*=tabs],[class*=abas]) :is(button,a)")].map(x=>x.textContent.trim());
  if(l.filter(x=>prop.includes(nome(x))).length*2>=l.length){if(bar)bar.remove();return}
  const k=s.id+"|"+l.map(x=>nome(x)+"#"+conta(x)).join("|")+"|"+i;
  if(!bar){bar=document.createElement("nav");bar.id="v19Abas";bar.className="v19-abas";bar.setAttribute("aria-label","Secções desta área")}
  if(bar.parentElement!==pg.parentElement||bar.nextElementSibling===null)pg.parentElement.insertBefore(bar,pg.parentElement.firstElementChild);
  if(bar.dataset.k===k)return;bar.dataset.k=k;bar.dataset.g=s.id||"";
  bar.innerHTML=l.map((x,n)=>{const c=conta(x);return`<button type="button" data-i="${n}"${n===i?' class="ativo" aria-current="page"':""}>${esc(nome(x))}${c?`<span class="v19-conta" aria-label="${esc(c)} por tratar">${esc(c)}</span>`:""}</button>`}).join("")}
document.addEventListener("click",e=>{const t=e.target.closest?.("#v19Abas [data-i]");if(!t)return;const s=grupoAtual(),l=itens(s),i=+t.dataset.i;if(!l[i])return;ultima={s,i,t:Date.now()};l[i].click();agendar()});

let pedido=0;const agendar=()=>{if(pedido)return;pedido=requestAnimationFrame(()=>{pedido=0;try{desenhar()}catch(_){}})};
function vigiar(){const sb=document.getElementById("sidebar"),mn=document.querySelector("#app main");if(!sb||!mn)return setTimeout(vigiar,500);
  const o=new MutationObserver(ms=>{if(ms.some(m=>!m.target.closest?.("#v19Abas")))agendar()});
  o.observe(sb,{subtree:true,childList:true,attributes:true,attributeFilter:["class","aria-current"]});
  o.observe(mn,{subtree:true,attributes:true,attributeFilter:["class"]});agendar()}
document.readyState==="loading"?document.addEventListener("DOMContentLoaded",vigiar):vigiar();
})();
