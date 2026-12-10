/* Elolog — Receção no armazém como na proposta v19 (secção 05 «Receção conferida, sem inventário inventado»). Pedido do Siber 10/12.
   1) Quadro «Receção»: frase do dia, filtros A chegar / No armazém / Com ocorrência e tabela (encomenda, cliente, origem,
      volumes, peso, estado). Sem stock nem posições internas: só o que o modelo tem.
   2) Comunicação: «Confirmar receção» de uma encomenda do servidor passa a gravar no servidor (encomenda_rececao_armazem,
      pela ficha da operação), para o cliente e a ELOLog verem a receção. Antes ficava só neste navegador.
      Encomendas só locais (demonstração) continuam com a janela antiga.
   A lista antiga (#providerArmazenamentoList) fica no DOM, escondida, e os seus botões continuam a ser os usados. */
(function(){"use strict";
const ID="providerArmazenamento",esc=s=>String(s??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"})[c]);
const CHEGAR=/^(aprova|recolha)/i,NO_ARM=/^armaz/i;let filtro="chegar",assin="";
/* operations é um let global (window.operations seria o elemento com id «operations») */
const ops=()=>{try{return Array.isArray(operations)?operations:[]}catch(_){return[]}};

/* 2) receção no servidor */
function ligarRececao(){const orig=window.openWarehouseReceipt;if(typeof orig!=="function"||orig.__srv)return;
  const novo=function(id){const o=ops().find(x=>x.id===id);const cod=o&&o.servidor&&o.servidor.codigo;
    if(cod&&window.elologFicha&&!(o.warehouseReceipt&&o.warehouseReceipt.confirmed))return abrirFichaRececao(cod);return orig.apply(this,arguments)};
  novo.__srv=1;window.openWarehouseReceipt=novo}
async function abrirFichaRececao(cod){await elologFicha.abrir(cod);
  for(let i=0;i<20;i++){const b=document.querySelector('#foPainel [data-fa="rececao"]');if(b){b.click();return}
    if(document.querySelector("#foPainel .fo-passo")?.textContent.trim()&&i>4)return;await new Promise(r=>setTimeout(r,150))}}

/* 1) quadro */
function minhas(){const emp=typeof currentProviderCompanyName==="function"?currentProviderCompanyName():"";
  return ops().filter(o=>!emp||[o.company,o.providerCompany,o.provider].some(x=>x&&String(x)===emp)||o.doServidor)}
function estado(o){return String(o.stage||o.status||"")}
function ocorrencia(o){return!!(o.warehouseOccurrenceOpen||(o.warehouseReceipt&&o.warehouseReceipt.incidentId))}
function linhas(){const t=minhas();return{chegar:t.filter(o=>CHEGAR.test(estado(o))&&!(o.warehouseReceipt&&o.warehouseReceipt.confirmed)),
  arm:t.filter(o=>NO_ARM.test(estado(o))),oc:t.filter(ocorrencia)}}
function hojeChega(o){const d=String(o.date||o.arrivalDate||"").slice(0,10);return d&&d===new Date().toISOString().slice(0,10)}
function pill(o){const e=estado(o),c=ocorrencia(o)?"rc-mau":NO_ARM.test(e)?"rc-ok":"rc-info";return`<span class="rc-pill ${c}">${esc(ocorrencia(o)?"Com ocorrência":e)}</span>`}
function peso(o){const p=Number(o.weight||0);return p?`${p.toLocaleString("pt-PT",{maximumFractionDigits:1})} kg`:"—"}
function volumes(o){const v=o.quantity??o.packages??(Array.isArray(o.volumes)?o.volumes.length:null);return v||v===0?String(v):"—"}
function acoes(o){const rec=o.warehouseReceipt&&o.warehouseReceipt.confirmed;
  return`<button type="button" class="${rec?"btn-secondary":"btn-primary"}" data-rc-rec="${esc(o.id)}">${rec?"Ver receção":"Confirmar receção"}</button>`+
    (o.servidor&&o.servidor.codigo?`<button type="button" class="btn-secondary" data-rc-ficha="${esc(o.servidor.codigo)}">Abrir ficha</button>`:
     linhaAntiga(o.id)?`<button type="button" class="btn-secondary" data-rc-reg="${esc(o.id)}">Abrir registo</button>`:"")}
/* botão «Abrir registo» da lista antiga (encomendas só locais): carrega-se nele, para manter o mesmo comportamento */
function linhaAntiga(id){const l=document.getElementById("providerArmazenamentoList");if(!l)return null;
  const row=[...l.querySelectorAll(".admin-record-row")].find(r=>r.querySelector("strong")?.textContent.trim()===id);
  return row?[...row.querySelectorAll("button")].find(b=>/Abrir registo/.test(b.textContent))||null:null}
function fraseDia(chegar,hoje,arm){const pl=(n,a,b)=>n===1?a:b,resto=chegar-hoje,p=[];
  if(hoje)p.push(`${pl(hoje,"Chega","Chegam")} hoje ${hoje} ${pl(hoje,"encomenda","encomendas")}.`);
  if(resto)p.push(hoje?`Mais ${resto} a caminho do armazém.`:`${resto} ${pl(resto,"encomenda","encomendas")} a caminho do armazém.`);
  if(!chegar)p.push("Nada a caminho do armazém.");p.push(arm?`Já ${pl(arm,"está","estão")} ${arm} no armazém.`:"O armazém está vazio.");return p.join(" ")}
function desenhar(){const pag=document.getElementById(ID),lista=document.getElementById("providerArmazenamentoList");if(!pag||!lista)return;
  let q=pag.querySelector(".rc-quadro");if(!q){q=document.createElement("section");q.className="rc-quadro";q.setAttribute("aria-label","Receção no armazém");
    lista.parentNode.insertBefore(q,lista);q.addEventListener("click",clique);lista.classList.add("rc-lista-antiga")}
  const L=linhas(),hoje=L.chegar.filter(hojeChega).length,ver=filtro==="arm"?L.arm:filtro==="oc"?L.oc:L.chegar;
  const s=JSON.stringify([filtro,ver.map(o=>[o.id,estado(o),o.warehouseReceipt&&o.warehouseReceipt.confirmed,ocorrencia(o),o.weight,o.quantity]),L.chegar.length,L.arm.length,L.oc.length,hoje]);
  if(s===assin&&q.childElementCount)return;assin=s;
  const frase=fraseDia(L.chegar.length,hoje,L.arm.length);
  const chip=(k,t,n)=>`<button type="button" class="rc-chip" data-rc-f="${k}" aria-pressed="${filtro===k}">${t} <b>${n}</b></button>`;
  const vazio={chegar:"Nenhuma carga a caminho. Aparece aqui quando a recolha fica registada.",arm:"Ainda não há cargas no armazém.",oc:"Sem ocorrências na receção."}[filtro];
  q.innerHTML=`<header class="rc-topo"><div><h4>Receção</h4><p>${esc(frase)}</p></div><div class="rc-chips" role="group" aria-label="Filtrar">${chip("chegar","A chegar",L.chegar.length)}${chip("arm","No armazém",L.arm.length)}${chip("oc","Com ocorrência",L.oc.length)}</div></header>`+
    (ver.length?`<div class="rc-tabela-env"><table class="rc-tabela"><thead><tr><th>Encomenda</th><th>Cliente</th><th>Origem</th><th class="rc-n">Volumes</th><th class="rc-n">Peso</th><th>Estado</th><th><span class="sr-only">Ações</span></th></tr></thead><tbody>`+
      ver.map(o=>`<tr><td class="rc-cod">${esc(o.id)}</td><td>${esc(o.client||"—")}</td><td>${esc(o.origin||"—")}</td><td class="rc-n">${esc(volumes(o))}</td><td class="rc-n">${esc(peso(o))}</td><td>${pill(o)}</td><td class="rc-acoes">${acoes(o)}</td></tr>`).join("")+
      `</tbody></table></div>`:`<p class="rc-vazio">${esc(vazio)}</p>`)}
function clique(ev){const f=ev.target.closest("[data-rc-f]");if(f){filtro=f.dataset.rcF;assin="";return desenhar()}
  const r=ev.target.closest("[data-rc-rec]");if(r&&typeof window.openWarehouseReceipt==="function")return window.openWarehouseReceipt(r.dataset.rcRec);
  const g=ev.target.closest("[data-rc-reg]");if(g){const b=linhaAntiga(g.dataset.rcReg);if(b)b.click();return}
  const c=ev.target.closest("[data-rc-ficha]");if(c&&window.elologFicha)elologFicha.abrir(c.dataset.rcFicha)}
function iniciar(){ligarRececao();const pag=document.getElementById(ID);if(!pag)return;let t=0;const agendar=()=>{clearTimeout(t);t=setTimeout(()=>{if(pag.classList.contains("active"))desenhar()},120)};
  new MutationObserver(agendar).observe(pag,{attributes:true,attributeFilter:["class"]});
  const lista=document.getElementById("providerArmazenamentoList");if(lista)new MutationObserver(agendar).observe(lista,{childList:true,subtree:true});
  window.addEventListener("elolog:operacao-alterada",agendar);setInterval(agendar,30000);agendar()}
document.readyState==="loading"?document.addEventListener("DOMContentLoaded",iniciar):iniciar();
window.addEventListener("load",()=>setTimeout(ligarRececao,300));
window.elologRececao={desenhar};
})();
