/* Elolog — pesos da recomendação «Recomendado pela ELOLog» (administração, modelo híbrido C, v189).
   Quatro critérios que somam 100: preço pago pelo cliente, fiabilidade (avaliações), prazo e serviços incluídos.
   A comissão da Elolog nunca é um critério. Cada alteração pede motivo e fica na auditoria (guardar_recomendacao_pesos). */
(function(){"use strict";
const P=()=>window.elologProducao,esc=s=>String(s??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"})[c]);
const CRIT=[["preco","Preço pago pelo cliente"],["fiabilidade","Fiabilidade (avaliações dos clientes)"],["prazo","Prazo"],["servicos","Serviços incluídos"]];
const PADRAO={preco:40,fiabilidade:25,prazo:20,servicos:15};
async function sb(){const c=await P()?.sb?.();if(!c)throw new Error("Sem ligação ao servidor.");return c}
function soma(){return CRIT.reduce((t,[k])=>t+(parseInt(document.getElementById("rpP_"+k)?.value,10)||0),0)}
function mostrarSoma(){const s=soma(),el=document.getElementById("rpSoma");if(!el)return;el.textContent=`Soma: ${s} de 100`;el.className="rp-soma "+(s===100?"ok":"erro")}

function desenhar(p,erro){const box=document.getElementById("rpCaixa");if(!box)return;
  box.innerHTML=`<h4 class="tf-sub">Recomendação ELOLog</h4><p class="tf-nota">Como se escolhe a proposta destacada ao cliente. Todas as propostas continuam visíveis e o cliente pode escolher qualquer uma.
    Propostas sem preço confirmado nunca são recomendadas. <b>A comissão da Elolog não entra nesta conta.</b></p>
  ${erro?`<p class="tf-nota">${esc(erro)}</p>`:`<form id="rpForm" class="rp-form" novalidate><div class="rp-grelha">${CRIT.map(([k,t])=>`<div class="form-group"><label for="rpP_${k}">${t} (%)</label>
    <input id="rpP_${k}" type="number" inputmode="numeric" min="0" max="100" step="1" value="${esc(p[k])}"></div>`).join("")}</div>
    <p id="rpSoma" class="rp-soma" role="status"></p><div class="form-group"><label for="rpMotivo">Motivo da alteração *</label><input id="rpMotivo" maxlength="300"></div>
    <p class="tv-erro" id="rpErro" role="alert"></p><div class="tv-botoes"><button type="button" class="btn-secondary" data-rp-padrao="1">Repor 40/25/20/15</button><button type="submit" class="btn-primary">Guardar pesos</button></div></form>`}`;
  mostrarSoma()}
async function carregar(){try{const{data,error}=await (await sb()).rpc("recomendacao_pesos");if(error)throw error;desenhar({...PADRAO,...(data||{})})}
  catch(e){desenhar(PADRAO,/recomendacao_pesos|PGRST202|does not exist/.test(String(e?.message||e))?"Disponível depois da atualização do servidor.":String(e?.message||e))}}
async function guardar(){const err=document.getElementById("rpErro");err.textContent="";const p={};CRIT.forEach(([k])=>p[k]=parseInt(document.getElementById("rpP_"+k).value,10));
  if(CRIT.some(([k])=>!Number.isInteger(p[k])||p[k]<0||p[k]>100)){err.textContent="Cada peso é um número inteiro de 0 a 100.";return}
  if(soma()!==100){err.textContent="Os pesos têm de somar 100.";return}const motivo=document.getElementById("rpMotivo").value.trim();
  if(motivo.length<5){err.textContent="Explique o motivo (fica registado).";return}
  try{const{error}=await (await sb()).rpc("guardar_recomendacao_pesos",{p,p_motivo:motivo});if(error)throw error;P()?.aviso?.("Pesos guardados: as próximas comparações já os usam.","success");carregar()}
  catch(e){err.textContent=String(e?.message||e).replace(/^.*?ERROR:\s*/,"")}}
document.addEventListener("input",e=>{if(e.target.closest?.("#rpForm"))mostrarSoma()});
document.addEventListener("submit",e=>{if(e.target.id!=="rpForm")return;e.preventDefault();guardar()});
document.addEventListener("click",e=>{if(!e.target.closest("[data-rp-padrao]"))return;CRIT.forEach(([k])=>{const i=document.getElementById("rpP_"+k);if(i)i.value=PADRAO[k]});mostrarSoma()});
window.elologRecomendacaoPesos={html(){setTimeout(carregar,0);return'<div id="rpCaixa" class="rp-caixa"><p class="tf-nota">A carregar…</p></div>'}};
})();
