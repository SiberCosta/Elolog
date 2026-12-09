/* Elolog — Alterar o preço de uma encomenda (contrato CT-COM-2, alterar_preco_encomenda; decisão do Siber 09/12/2026 15:05 e 15:15).
   Na ficha da operação, separador Financeiro. Quem pode: administrador ou financeiro da empresa, e a ELOLog (administração).
   Motivo sempre obrigatório (5 caracteres ou mais). Depois do 1.º pagamento pago, a empresa só sobe o preço; descer é só da ELOLog.
   As regras ficam no servidor (42501): o ecrã só as explica antes de enviar. O cliente é avisado (notificação preco_alterado);
   a comissão recalcula-se no servidor com a regra congelada na aceitação. Preço abaixo do pago → reembolso pendente (só a ELOLog). */
(function(){"use strict";
const P=()=>window.elologProducao,F=()=>window.elologFichaDados;
const esc=v=>String(v??"").replace(/[&<>"]/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"})[c]);
const aviso=(t,k)=>window.showPlatformNotice?.(t,k||"info");
const moeda=f=>String(f?.encomenda?.moeda||f?.financeiro?.moeda||"EUR").toUpperCase();
const din=(v,m)=>{try{return Number(v||0).toLocaleString("pt-PT",{style:"currency",currency:m||"EUR"})}catch(_){return Number(v||0).toFixed(2)+" "+(m||"")}};
const PAPEIS=["admin_empresa","financeiro","administracao"];
const plataforma=f=>f?.papel==="administracao";
/* «1.º pagamento» = algum pagamento pago que não seja reembolso (a mesma condição do servidor). */
const pagou=f=>(f?.pagamentos||[]).some(p=>p.estado==="pago"&&p.tipo!=="reembolso");
const pode=f=>!!f&&!f.demo&&f.encomenda?.estado!=="cancelada"&&PAPEIS.includes(f.papel);

function historico(f){const a=f?.financeiro?.ajustes;if(!Array.isArray(a)||!a.length)return"";const m=moeda(f);
  return`<h5>Alterações de preço</h5><ol class="pa-hist">${a.slice().reverse().map(x=>`<li><strong>${din(x.preco_antes,m)} → ${din(x.preco_depois,m)}</strong>
    <small>${esc(x.papel==="plataforma"?"ELOLog":x.papel==="financeiro"?"Financeiro da empresa":"Administração da empresa")}, ${esc(x.em?new Date(x.em).toLocaleString("pt-PT"):"")}</small>
    <p>${esc(x.motivo)}</p></li>`).join("")}</ol>`}

function botao(f){if(!pode(f))return historico(f);const so=pagou(f)&&!plataforma(f);
  return`<div class="pa-bloco"><div class="fo-acoes"><button type="button" class="btn-secondary" data-preco-alterar>Alterar preço</button></div>
    <p class="fo-nota">${so?"Já há um pagamento: pode subir o preço, com motivo. Para baixar, peça à ELOLog.":"Com motivo obrigatório. O cliente é avisado e a comissão acompanha o preço novo."}</p></div>${historico(f)}`}

function nota(f,novo){const x=f.financeiro||{},m=moeda(f),atual=Number(x.preco||0),pago=Number(x.pago||0);
  if(!(novo>=0)||novo===atual)return"";const dif=novo-atual,l=[`${dif>0?"Sobe":"Desce"} ${din(Math.abs(dif),m)}. O cliente recebe um aviso com o motivo.`];
  if(dif<0&&pagou(f)&&!plataforma(f))return`<p class="pa-erro">Depois do primeiro pagamento, só a ELOLog pode baixar o preço.</p>`;
  if(plataforma(f)&&novo<pago)l.push(`O cliente já pagou ${din(pago,m)}: fica um reembolso pendente de ${din(pago-novo,m)} e o financeiro da empresa é avisado.`);
  if(x.comissao!=null&&x.comissao>0)l.push("A comissão é recalculada com a regra da aceitação.");
  return`<p class="pa-info">${l.map(esc).join(" ")}</p>`}

function abrir(f){if(!pode(f)||!P()?.janela)return;const e=f.encomenda,x=f.financeiro||{},m=moeda(f),so=pagou(f)&&!plataforma(f);
  const j=P().janela({eyebrow:"Encomenda "+e.codigo,titulo:"Alterar preço"});
  j.mostrar(`<p class="ed-intro">Preço atual: <b>${din(x.preco,m)}</b>${x.pago>0?`, pago ${din(x.pago,m)}`:""}.${so?" Como já há um pagamento, só pode subir.":""}</p>
    <div class="pc-grelha"><div class="pc-campo"><label for="paPreco">Preço novo (${esc(m)}) *</label>
      <input id="paPreco" type="number" inputmode="decimal" step="0.01" min="${so?esc(x.preco):0}" value="${esc(x.preco??"")}"></div>
    <div class="pc-campo ed-largo"><label for="paMotivo">Motivo * <small>(o cliente vê-o no aviso)</small></label>
      <textarea id="paMotivo" rows="2" maxlength="300" placeholder="Ex.: volume final maior do que o declarado"></textarea></div></div>
    <div id="paNota" aria-live="polite"></div><p class="campo-erro" id="paErro" role="alert"></p>`,
    [{texto:"Voltar",acao:()=>j.fechar()},{texto:"Guardar preço",principal:true,acao:async()=>{const er=document.getElementById("paErro");er.textContent="";
      try{const r=await guardar(f);j.fechar();aviso(resultado(r,m),"success");await window.elologFicha?.recarregar?.()}catch(z){er.textContent=mensagem(z)}}}]);
  const inp=document.getElementById("paPreco");inp?.addEventListener("input",()=>{document.getElementById("paNota").innerHTML=nota(f,Number(inp.value))})}

async function guardar(f){const x=f.financeiro||{},v=document.getElementById("paPreco")?.value.trim()||"",mot=(document.getElementById("paMotivo")?.value||"").trim();
  const novo=Math.round(Number(v.replace(",","."))*100)/100;
  if(v===""||!Number.isFinite(novo)||novo<0)throw new Error("Indique um preço válido.");
  if(novo===Math.round(Number(x.preco||0)*100)/100)throw new Error("O preço indicado é igual ao atual.");
  if(novo<Number(x.preco||0)&&pagou(f)&&!plataforma(f))throw new Error("Depois do primeiro pagamento, só a ELOLog pode baixar o preço. Peça a alteração à ELOLog, com o motivo.");
  if(mot.length<5)throw new Error("Indique o motivo da alteração do preço (5 caracteres ou mais).");
  const c=await P().sb();const{data,error}=await c.rpc("alterar_preco_encomenda",{p_encomenda:f.encomenda.id,p_preco:novo,p_motivo:mot});if(error)throw error;return data||{}}

function mensagem(z){const c=z?.code;if(c==="PGRST202"||c==="42883")return"A alteração de preço ainda não está disponível no servidor.";return F()?.erro?F().erro(z):z?.message||String(z)}
function resultado(r,m){const mm=r.moeda||m;let t=`Preço alterado para ${din(r.preco,mm)}.`;
  if(r.comissao!=null)t+=` Comissão: ${din(r.comissao,mm)}.`;if(r.reembolso_pendente)t+=" Ficou um reembolso pendente pelo valor pago a mais.";return t}

document.addEventListener("click",ev=>{if(!ev.target.closest("[data-preco-alterar]"))return;ev.preventDefault();abrir(window.elologFicha?.dados?.())});
window.elologPrecoAlterar={botao,abrir,nota,pode,pagou};
})();
