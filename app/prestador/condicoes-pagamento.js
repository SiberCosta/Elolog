/* Elolog — Condições de pagamento do prestador: planos de 2, 3, 4 ou 6 prestações (AUD-013; decisões do Siber 16/12 23:09 e 23:13).
   Financeiro › Regras de cobrança › separador «Prestações». Cada plano: percentagem e dias desde a escolha do plano pelo cliente.
   As regras ficam no servidor (guardar_condicao_pagamento): soma 100, 1.ª ≥ 25 %, dias de 0 a 365 a subir; aqui só se explicam antes de enviar.
   Guardar cria uma versão nova (com motivo): as encomendas com plano já escolhido mantêm o que tinham. O cliente escolhe o plano na encomenda.
   O calendário só informa: o 1.º pagamento antes do Armazenamento e 100 % antes da Expedição continuam a ser exigidos. */
(function(){"use strict";
const P=()=>window.elologProducao,NS=[2,3,4,6];
const esc=v=>String(v??"").replace(/[&<>"]/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"})[c]);
const aviso=(t,k)=>window.showPlatformNotice?.(t,k||"info");
const podeEditar=()=>["admin","financeiro"].includes(typeof providerFunction==="function"?providerFunction():"");
let estado={carregado:false,versoes:[],erro:""};

/* Condição geral (igual à do servidor): 1.ª = máx(25 %, 100/N), resto em partes iguais, cêntimos na última; 30 dias entre prestações. */
function geral(n){const p1=Math.max(25,Math.floor(10000/n)/100),pr=Math.floor((100-p1)/(n-1)*100)/100;
  return Array.from({length:n},(_,i)=>({pct:i===0?p1:i<n-1?pr:Math.round((100-p1-pr*(n-2))*100)/100,dias:i*30}))}

async function carregar(){try{const c=await P().sb(),{data,error}=await c.from("condicoes_pagamento").select("id,versao,planos,motivo,created_at").order("versao",{ascending:false});
    if(error)throw error;estado={carregado:true,versoes:data||[],erro:""}}
  catch(z){estado={carregado:true,versoes:[],erro:z?.code==="42P01"||z?.code==="PGRST205"?"As condições de pagamento ainda não estão disponíveis no servidor.":(z?.message||String(z))}}
  const box=document.getElementById("cpPrestacoes");if(box)box.outerHTML=html()}

function plano(n,linhas,ofer,ed){return`<fieldset class="cp-plano" data-cp-n="${n}"><legend><label><input type="checkbox" data-cp-oferecer ${ofer?"checked":""} ${ed?"":"disabled"}> Oferecer ${n} prestações</label></legend>
  <table class="fo-tab"><thead><tr><th>Prestação</th><th>% do preço</th><th>Dias desde a escolha do plano</th></tr></thead><tbody>${linhas.map((l,i)=>`<tr><td>${i+1}.ª</td>
    <td><input type="number" inputmode="decimal" min="1" max="100" step="0.01" value="${esc(l.pct)}" data-cp-pct aria-label="Percentagem da ${i+1}.ª prestação de ${n}" ${ed?"":"disabled"}></td>
    <td><input type="number" inputmode="numeric" min="0" max="365" step="1" value="${esc(l.dias)}" data-cp-dias aria-label="Dias da ${i+1}.ª prestação de ${n}" ${ed?"":"disabled"} ${i===0?"readonly":""}></td></tr>`).join("")}</tbody></table>
  <p class="fo-nota" data-cp-soma></p></fieldset>`}

function historico(){const v=estado.versoes;if(!v.length)return"";
  return`<h4 class="tf-sub">Versões</h4><ol class="pa-hist">${v.map(x=>`<li><strong>Versão ${esc(x.versao)}</strong> <small>${esc(new Date(x.created_at).toLocaleString("pt-PT"))} · ${esc(Object.keys(x.planos||{}).sort((a,b)=>a-b).join(", "))} prestações</small><p>${esc(x.motivo)}</p></li>`).join("")}</ol>`}

function html(){if(!estado.carregado){setTimeout(carregar,0);return`<section id="cpPrestacoes" class="cp-prestacoes"><p class="tf-nota">A carregar…</p></section>`}
  const atual=estado.versoes[0],planos=atual?.planos||null,ed=podeEditar();
  return`<section id="cpPrestacoes" class="cp-prestacoes"><div class="tf-topo"><p>Os planos de prestações que oferece aos seus clientes. O cliente escolhe um na encomenda; antes do 1.º pagamento pode mudá-lo, depois só o administrador da empresa ou o financeiro.
    O calendário só informa: o 1.º pagamento antes do Armazenamento e o pagamento total antes da Expedição continuam obrigatórios.</p>
    <p class="tf-nota">${atual?`Em vigor: versão ${esc(atual.versao)}.`:"Ainda não definiu planos: os clientes veem a condição geral da ELOLog (1.ª prestação de pelo menos 25 %, o resto em partes iguais, de 30 em 30 dias)."}</p></div>
    ${estado.erro?`<p class="pa-erro">${esc(estado.erro)}</p>`:""}
    <div class="cp-planos">${NS.map(n=>plano(n,planos?.[n]||geral(n),planos?!!planos[n]:true,ed)).join("")}</div>
    ${ed?`<div class="pc-campo ed-largo"><label for="cpMotivo">Motivo da alteração *</label><textarea id="cpMotivo" rows="2" maxlength="300" placeholder="Ex.: novos prazos para clientes empresariais"></textarea></div>
      <p class="campo-erro" id="cpErro" role="alert"></p><div class="fo-acoes"><button type="button" class="btn-primary" data-cp-guardar>Guardar nova versão</button></div>`
      :`<p class="fo-nota">Só o administrador da empresa ou o financeiro podem alterar os planos.</p>`}${historico()}</section>`}

function ler(){const out={};document.querySelectorAll("#cpPrestacoes .cp-plano").forEach(fs=>{if(!fs.querySelector("[data-cp-oferecer]").checked)return;
  const pct=[...fs.querySelectorAll("[data-cp-pct]")].map(i=>Number(String(i.value).replace(",","."))),dias=[...fs.querySelectorAll("[data-cp-dias]")].map(i=>Number(i.value));
  out[fs.dataset.cpN]=pct.map((p,i)=>({pct:Math.round(p*100)/100,dias:dias[i]}))});return out}

/* Mesmas regras do servidor (private.planos_erro), para avisar antes de enviar. */
function validar(planos){const ks=Object.keys(planos);if(!ks.length)return"Ofereça pelo menos um plano de prestações.";
  for(const k of ks){const l=planos[k],s=Math.round(l.reduce((a,x)=>a+x.pct,0)*100)/100;
    if(l.some(x=>!(x.pct>=1&&x.pct<=100)))return`Plano de ${k}: cada percentagem fica entre 1 e 100.`;
    if(l[0].pct<25)return`Plano de ${k}: a 1.ª prestação tem de ser pelo menos 25 %.`;
    if(s!==100)return`Plano de ${k}: as percentagens têm de somar 100 (somam ${s.toLocaleString("pt-PT")}).`;
    if(l.some((x,i)=>!Number.isInteger(x.dias)||(i===0&&x.dias!==0)||(i&&x.dias<=l[i-1].dias)||x.dias>365))return`Plano de ${k}: os dias começam em 0, sobem de prestação para prestação e não passam de 365.`}
  return""}

function somas(){document.querySelectorAll("#cpPrestacoes .cp-plano").forEach(fs=>{const s=[...fs.querySelectorAll("[data-cp-pct]")].reduce((a,i)=>a+(Number(String(i.value).replace(",","."))||0),0);
  const r=Math.round(s*100)/100,el=fs.querySelector("[data-cp-soma]");if(el){el.textContent=`Soma: ${r.toLocaleString("pt-PT")} %`;el.classList.toggle("pa-erro",r!==100)}})}

async function guardar(){const er=document.getElementById("cpErro"),mot=(document.getElementById("cpMotivo")?.value||"").trim(),planos=ler();er.textContent="";
  const v=validar(planos);if(v){er.textContent=v;return}if(mot.length<5){er.textContent="Indique o motivo da alteração (5 caracteres ou mais).";return}
  try{const c=await P().sb(),{data,error}=await c.rpc("guardar_condicao_pagamento",{p_planos:planos,p_motivo:mot});if(error)throw error;
    aviso(`Planos guardados (versão ${data?.versao??""}). As encomendas com plano já escolhido mantêm o que tinham.`,"success");estado.carregado=false;await carregar()}
  catch(z){er.textContent=z?.code==="PGRST202"?"As condições de pagamento ainda não estão disponíveis no servidor.":z?.message||String(z)}}

document.addEventListener("input",ev=>{if(ev.target.closest?.("#cpPrestacoes [data-cp-pct]"))somas()});
document.addEventListener("click",ev=>{if(ev.target.closest?.("#cpPrestacoes [data-cp-guardar]")){ev.preventDefault();guardar()}});
window.elologCondicoesPagamento={html,validar,geral,recarregar:()=>{estado.carregado=false;return carregar()}};
})();
