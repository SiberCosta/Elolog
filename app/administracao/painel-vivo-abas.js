/* Elolog — centro de comando em separadores (v186; v206 com «Hoje» e «Análise», pedido da ana a 18/12: painel de gestão,
   menos informação no ecrã).
   - Hoje (abre por omissão): navios, números do dia, atenção necessária, encomendas a acompanhar e onde estão as encomendas;
   - Análise: funil comercial, rotas, prestadores com mais encomendas e negócio dos últimos 30 dias;
   - Simulações dos clientes: o bloco que já existia.
   Antes eram 9 blocos seguidos (cerca de 2,5 ecrãs). Não muda os dados nem os blocos: só esconde o que não está escolhido.
   Sobrevive às atualizações automáticas (o painel redesenha-se sozinho) e lembra a escolha durante a visita. Teclado: setas. */
(function(){"use strict";
let escolha="hoje";
const ABAS=[["hoje","Hoje"],["analise","Análise"],["simulacoes","Simulações dos clientes"]];
const corpo=()=>document.querySelector("#pvPainel .pv-corpo");
/* cada bloco pertence a um separador; o que não for reconhecido fica em «Hoje» (nada desaparece) */
function separador(el){if(el.id==="pvAbas")return null;if(el.matches(".v19-grelha,.pv-negocio"))return"analise";return"hoje"}
function blocos(){const c=corpo();return c?[...c.children].filter(e=>e.id!=="pvAbas"):[]}
function aplicar(){const barra=document.getElementById("pvAbas");if(!barra)return;const sim=document.getElementById("paSimulacoes");
  blocos().forEach(el=>{const k=separador(el);if(!k)return;const on=k===escolha;if(el.hidden!==!on)el.hidden=!on;el.dataset.pva=k});
  if(sim){const on=escolha==="simulacoes";if(sim.hidden!==!on)sim.hidden=!on;sim.setAttribute("role","tabpanel");sim.setAttribute("aria-labelledby","pvAba-simulacoes")}
  ABAS.forEach(([k])=>{const b=barra.querySelector(`[data-pva="${k}"]`),on=k===escolha;if(b){b.setAttribute("aria-selected",String(on));b.tabIndex=on?0:-1;b.classList.toggle("on",on)}})}
function montar(){const c=corpo(),sim=document.getElementById("paSimulacoes");
  if(!c){document.getElementById("pvAbas")?.remove();if(sim)sim.hidden=false;return}
  let barra=document.getElementById("pvAbas");
  const temSim=!!sim,lista=ABAS.filter(([k])=>k!=="simulacoes"||temSim);
  if(!barra||barra.parentElement!==c||c.firstElementChild!==barra){barra?.remove();
    c.insertAdjacentHTML("afterbegin",`<div id="pvAbas" class="pv-abas pv-abas-topo" role="tablist" aria-label="Centro de comando">${lista.map(([k,t])=>`<button type="button" role="tab" id="pvAba-${k}" data-pva="${k}">${t}</button>`).join("")}</div>`);barra=document.getElementById("pvAbas")}
  if(!temSim&&escolha==="simulacoes")escolha="hoje";
  const n=sim?sim.querySelectorAll(".sa-linha,.sa-item,li,tr").length:0,bs=barra.querySelector('[data-pva="simulacoes"]');
  if(bs){const h=`Simulações dos clientes${n?` <span class="pv-abas-n">${n}</span>`:""}`;if(bs.innerHTML!==h)bs.innerHTML=h}aplicar()}
document.addEventListener("click",e=>{const b=e.target.closest?.("#pvAbas [data-pva]");if(!b)return;escolha=b.dataset.pva;aplicar()});
document.addEventListener("keydown",e=>{const b=e.target.closest?.("#pvAbas [data-pva]");if(!b||!["ArrowLeft","ArrowRight"].includes(e.key))return;e.preventDefault();
  const l=[...document.querySelectorAll("#pvAbas [data-pva]")].map(x=>x.dataset.pva),i=l.indexOf(b.dataset.pva),j=(i+(e.key==="ArrowRight"?1:l.length-1))%l.length;
  escolha=l[j];aplicar();document.getElementById("pvAba-"+escolha)?.focus()});
let pend=false;const obs=new MutationObserver(()=>{if(pend)return;pend=true;requestAnimationFrame(()=>{pend=false;obs.disconnect();try{montar()}finally{ligar()}})});
function ligar(){const p=document.getElementById("adminDashboardProviders");if(p)obs.observe(p,{childList:true,subtree:true})}
function arrancar(){if(!document.getElementById("adminDashboardProviders"))return setTimeout(arrancar,800);montar();ligar()}
if(document.readyState==="loading")document.addEventListener("DOMContentLoaded",arrancar);else arrancar();
})();
