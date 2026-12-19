/* Elolog — preços para o cliente aceitar (v179, auditoria A-14; v261: comparação e consentimento, proposta v19 «Escolher com critério», R8).
   Quando o prestador indica um preço que o cliente ainda não viu (pedido de cotação, ou preço acima do calculado), o servidor
   guarda uma proposta «enviada» (válida 7 dias) em vez de criar logo a encomenda. Aqui o cliente vê-a no Início e decide:
   «Aceitar» (aceitar_proposta → a encomenda é criada a esse preço) ou «Recusar» (recusar_proposta, com motivo opcional;
   o prestador pode indicar outro preço). Sem propostas por decidir, nada aparece.
   v261: as propostas do mesmo pedido aparecem juntas, com prazo, validade e as marcas factuais «Mais barata» / «Mais rápida»
   (só quando há mais de uma e a diferença existe). Aceitar abre sempre um diálogo de consentimento com preço, prazo, validade e
   o aviso de que as outras propostas do mesmo pedido ficam recusadas (é o que aceitar_proposta faz). Propostas expiradas há
   menos de 7 dias aparecem desativadas, com a data. */
(function(){"use strict";
const $=id=>document.getElementById(id),S=()=>window.ELOLogServidor;
const esc=v=>String(v??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"})[c]);
const aviso=(t,k)=>typeof showPlatformNotice==="function"?showPlatformNotice(t,k||"info"):alert(t);
const eur=(v,m)=>{try{return Number(v||0).toLocaleString("pt-PT",{style:"currency",currency:String(m||"EUR").trim()||"EUR"})}catch(_){return Number(v||0).toFixed(2)+" "+(m||"")}};
const dia=v=>v?new Date(v+"T12:00").toLocaleDateString("pt-PT",{day:"numeric",month:"long"}):"";
const hoje=()=>new Date().toISOString().slice(0,10);
const expirada=p=>!!p.validade&&p.validade<hoje();
const prazo=p=>p.prazo_dias>0?`${p.prazo_dias} ${p.prazo_dias===1?"dia":"dias"}`:"";
let lista=[],ocupado=false;
const cliente=()=>typeof currentUser!=="undefined"&&currentUser?.role==="cliente";

/* agrupa por pedido (simulação), mantendo a ordem de chegada */
function grupos(){const m=new Map();lista.forEach(p=>{const k=p.simulacao_id||p.id;if(!m.has(k))m.set(k,[]);m.get(k).push(p)});return[...m.values()]}
/* marcas factuais: só entre propostas válidas, só se houver mais de uma e a diferença existir */
function marcas(g){const v=g.filter(p=>!expirada(p)),r={};if(v.length<2)return r;
  const pmin=Math.min(...v.map(p=>Number(p.preco)));if(v.some(p=>Number(p.preco)!==pmin))v.filter(p=>Number(p.preco)===pmin).forEach(p=>(r[p.id]=["Mais barata"]));
  const pz=v.filter(p=>p.prazo_dias>0);if(pz.length>1){const dmin=Math.min(...pz.map(p=>p.prazo_dias));
    if(pz.some(p=>p.prazo_dias!==dmin))pz.filter(p=>p.prazo_dias===dmin).forEach(p=>(r[p.id]=(r[p.id]||[]).concat("Mais rápida")))}return r}

function linha(p,mk,n){const exp=expirada(p),tags=(mk[p.id]||[]).map(t=>`<span class="pc-marca">${esc(t)}</span>`).join("");
  return`<div class="pc-linha${exp?" pc-expirada":""}"><div><strong>${esc(eur(p.preco,p.moeda))}</strong>${tags?`<span class="pc-marcas">${tags}</span>`:""}
    <small>${n>1&&p.codigo?esc(p.codigo)+" · ":""}${prazo(p)?"Prazo "+esc(prazo(p))+" · ":""}${p.validade?(exp?`Expirou a ${esc(dia(p.validade))}`:`Válida até ${esc(dia(p.validade))}`):""}</small>
    ${p.mensagem?`<p>${esc(p.mensagem)}</p>`:""}</div>
    ${p.__pendente?'<span class="pc-acoes"><span class="ds-etiqueta neutro" aria-live="polite">A sincronizar…</span></span>':/* v222: decisão otimista à espera do servidor */
    exp?'<span class="pc-acoes"><small class="pc-nota">Já não pode ser aceite. Peça um preço novo ao prestador.</small></span>':
    `<span class="pc-acoes"><button type="button" class="btn-secondary" data-pc-recusar="${esc(p.id)}">Recusar</button><button type="button" class="btn-primary" data-pc-aceitar="${esc(p.id)}">Aceitar ${esc(eur(p.preco,p.moeda))}</button></span>`}</div>`}

function desenhar(){const pag=$("dashboard");if(!pag)return;let box=$("propostasCliente");
  const validas=lista.filter(p=>!expirada(p)).length;
  if(!lista.length){box?.remove();return}
  if(!box){box=document.createElement("section");box.id="propostasCliente";box.className="card pc-cartao";pag.prepend(box)}
  box.innerHTML=`<header><h3>${validas===0?"Propostas expiradas":validas===1?"Tem um preço para aceitar":"Tem "+validas+" preços para aceitar"}</h3>
    <p>O prestador indicou o preço do seu pedido. A encomenda só é criada se aceitar.</p></header>
    ${grupos().map(g=>{const s=g[0].simulacoes,mk=marcas(g);return`<div class="pc-grupo">${s||g.length>1?`<h4>${s?`${esc(s.origem)} → ${esc(s.destino)} <small>${esc(s.codigo||"")}</small>`:"Pedido"}${g.length>1?` <small>· ${g.length} propostas</small>`:""}</h4>`:""}
      ${g.map(p=>linha(p,mk,g.length)).join("")}</div>`}).join("")}`}

async function carregar(){if(!cliente()||!S()?.ativo?.())return;
  try{const sb=await S().cliente(),d=new Date(Date.now()-7*864e5).toISOString().slice(0,10);
    const{data,error}=await sb.from("propostas").select("id,codigo,simulacao_id,preco,moeda,prazo_dias,validade,mensagem,simulacoes(codigo,origem,destino)").eq("estado","enviada").or(`validade.is.null,validade.gte.${d}`).order("created_at",{ascending:false}).limit(20);
    if(error)throw error;lista=data||[];desenhar()}catch(_){/* sem propostas: nada muda */}}

/* R8: consentimento antes de aceitar. Sem janela (casos raros) cai na confirmação no próprio cartão. */
function confirmar(id){const p=lista.find(x=>x.id===id);if(!p)return;const outras=lista.filter(x=>x.simulacao_id&&x.simulacao_id===p.simulacao_id&&x.id!==p.id&&!expirada(x)).length;
  const corpo=`<dl class="pc-resumo"><div><dt>Preço</dt><dd>${esc(eur(p.preco,p.moeda))}</dd></div>${prazo(p)?`<div><dt>Prazo indicado</dt><dd>${esc(prazo(p))}</dd></div>`:""}
    ${p.simulacoes?`<div><dt>Rota</dt><dd>${esc(p.simulacoes.origem)} → ${esc(p.simulacoes.destino)}</dd></div>`:""}${p.validade?`<div><dt>Válida até</dt><dd>${esc(dia(p.validade))}</dd></div>`:""}</dl>
    ${p.mensagem?`<p class="pc-msg">«${esc(p.mensagem)}»</p>`:""}
    <ul class="pc-consente"><li>O preço fica fixo e a encomenda é criada já, à espera de aprovação do prestador.</li>
    ${outras?`<li>${outras===1?"A outra proposta deste pedido fica recusada.":`As outras ${outras} propostas deste pedido ficam recusadas.`}</li>`:""}
    <li>Os pagamentos seguem as condições do prestador; vê-as na encomenda.</li></ul>`;
  const P=window.elologProducao;if(!P?.janela){const b=document.querySelector(`[data-pc-aceitar="${id}"]`)?.closest(".pc-acoes");if(b)b.innerHTML=`<button type="button" class="btn-secondary" data-pc-voltar>Voltar</button><button type="button" class="btn-primary" data-pc-sim="${esc(id)}">Confirmar ${esc(eur(p.preco,p.moeda))}</button>`;return}
  const j=P.janela({eyebrow:"Proposta "+(p.codigo||""),titulo:"Aceitar este preço?"});
  j.mostrar(corpo,[{texto:"Voltar",acao:()=>j.fechar()},{texto:`Aceitar ${eur(p.preco,p.moeda)}`,principal:true,acao:async()=>{await decidir(id,true);j.fechar()}}])}

async function decidir(id,aceitar){if(ocupado)return;ocupado=true;const sb=await S().cliente();
  /* v222: com o motor de sincronização ativo, a decisão é otimista (comum/sinc-financeiro.js) */
  const p=lista.find(x=>x.id===id)||{id},F=window.elologSincFinanceiro,via=fn=>F?F.decidirProposta(p,aceitar,fn,desenhar):fn();
  try{if(aceitar){const data=await via(async()=>{const{data,error}=await sb.rpc("aceitar_proposta",{p_proposta:id});if(error)throw error;return data});
      if(window.elologSinc?.pendente?.("propostas",id))return;/* sem rede: fica «A sincronizar…» e o motor repete */
      const e=Array.isArray(data)?data[0]:data;aviso(`Aceite. Encomenda ${e?.codigo||""} criada; o prestador trata da aprovação.`,"success")}
    else{const motivo=document.querySelector(`[data-pc-motivo="${id}"]`)?.value.trim()||null;
      await via(async()=>{const{error}=await sb.rpc("recusar_proposta",{p_proposta:id,p_motivo:motivo});if(error)throw error;return null});
      if(!window.elologSinc?.pendente?.("propostas",id))aviso("Preço recusado. O prestador pode indicar outro.","info")}
    await carregar();window.elologAtualizarCliente?.()}
  catch(e){aviso(S()?.mensagem?.(e)||e.message,"error")}finally{ocupado=false}}
document.addEventListener("click",e=>{const a=e.target.closest("[data-pc-aceitar]"),r=e.target.closest("[data-pc-recusar]"),s=e.target.closest("[data-pc-sim]");
  const c=e.target.closest("[data-pc-confirmar]"),v=e.target.closest("[data-pc-voltar]");
  if(a)confirmar(a.dataset.pcAceitar);
  else if(s){s.disabled=true;decidir(s.dataset.pcSim,true).finally(()=>{s.disabled=false})}
  else if(r){const id=r.dataset.pcRecusar;r.closest(".pc-acoes").innerHTML=`<label class="pc-motivo">Motivo (opcional)<input data-pc-motivo="${esc(id)}" maxlength="300" placeholder="Ex.: acima do meu orçamento"></label><button type="button" class="btn-secondary" data-pc-voltar>Voltar</button><button type="button" class="btn-primary" data-pc-confirmar="${esc(id)}">Recusar preço</button>`;document.querySelector(`[data-pc-motivo="${id}"]`)?.focus()}
  else if(c)decidir(c.dataset.pcConfirmar,false);else if(v)desenhar()});
const ini=window.startApp;if(typeof ini==="function")window.startApp=async function(){const r=await ini.apply(this,arguments);setTimeout(carregar,1300);return r};
setTimeout(carregar,2800);setInterval(()=>{if(document.visibilityState==="visible"&&!window.elologSinc?.ativo?.())carregar()},120000);/* v222: com o motor ativo, as propostas chegam pelo Realtime */window.elologPropostasCliente={carregar,_teste:{marcas,set:l=>{lista=l;desenhar()}}};
})();
