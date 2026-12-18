/* Elolog — painel do cliente como na proposta v19 («As minhas encomendas, sem jargão»): aviso de encomenda suspensa,
   encomendas com a linha de percurso e o carril de pagamento (EloUI), bloco «A pagar» e documentos recentes.
   Só dados da conta: encomendas e pagamentos já carregados, pagamento_resumo e documentos_emitidos (o RLS decide o que se vê).
   Regista blocos no painel do cliente (app/cliente/painel.js); os blocos antigos continuam disponíveis. */
(function(){"use strict";
const UI=()=>window.EloUI,PC=()=>window.elologPercursoCliente,esc=v=>escapeHtml(String(v??""));
const eur=v=>Number(v||0).toLocaleString("pt-PT",{style:"currency",currency:"EUR"});
const FINAIS=/levantad|entregue|conclu|disponível/i,CANCEL=/cancel/i;
const minhas=()=>{try{return operations.filter(o=>!o.client||o.client===currentUser.name)}catch(_){return[]}};
const quando=o=>String(o.created||o.createdAt||o.date||"");
const GRUPOS={curso:["Em curso",o=>!FINAIS.test(o.status||"")&&!CANCEL.test(o.status||"")],levantadas:["Levantadas",o=>FINAIS.test(o.status||"")],canceladas:["Canceladas",o=>CANCEL.test(o.status||"")]};
let filtro="curso";const pedidos=new Set();
const lista=()=>minhas().filter(GRUPOS[filtro][1]).sort((a,b)=>quando(b).localeCompare(quando(a)));
const porPagar=()=>{try{const ids=new Set(minhas().map(o=>o.id));return payments.filter(p=>ids.has(p.operationId)&&p.status!=="Pago")}catch(_){return[]}};
const atualizar=()=>{try{renderClientDashboard()}catch(_){}};

/* percurso de cada encomenda: EloUI (nove estações reais) quando a encomenda vem do servidor; senão o Fluxo Vivo compacto */
function percurso(o){const u=UI();if(o.servidor&&u?.percurso&&u.ESTACOES?.includes(o.estadoServidor)){
    const k=String(o.id),c=PC()?._cache?.[k];if(!c&&!pedidos.has(k)&&PC()?.carregar){pedidos.add(k);PC().carregar(k).then(()=>{if(PC()._cache?.[k])atualizar()})}
    return u.percurso({estado:o.estadoServidor,suspensa:!!o.suspended,compacto:true,pagamento:c?.dados||null})}
  return window.elologFluxo?.compacto?window.elologFluxo.compacto(o,"cliente"):""}
/* v213 (redesign do cliente): etiqueta de estado do sistema, rota por baixo do código e previsão de chegada à direita */
const tomEstado=o=>FINAIS.test(o.status||"")?"ok":CANCEL.test(o.status||"")?"":/suspens|pagament/i.test(o.status||"")||porPagar().some(p=>p.operationId===o.id)?"aviso":"info";
const chegada=o=>{const c=window.elologPrevisao?.chegada?.(o);return c?.data?window.elologPrevisao.dia(c.data):"a confirmar"};
function cartao(o){const susp=!!o.suspended||/suspens/i.test(o.status||""),pag=porPagar().some(p=>p.operationId===o.id)&&!susp;
  return`<article class="v19-enc"><header><span class="cv2-enc-cod"><b>${esc(o.id||"—")}</b></span><span class="v19-enc-et">${susp?'<span class="ds-etiqueta erro">Suspensa</span>':""}<span class="ds-etiqueta ${pag?"aviso":tomEstado(o)}">${pag?"Pagamento por fazer":esc(o.status||"Recebido")}</span></span><small class="cv2-enc-prev">Previsão de chegada: ${esc(chegada(o))}</small></header>
    <small class="cv2-enc-rota">${esc(o.origin||"—")} → ${esc(o.destination||"—")}</small>
    ${percurso(o)}
    <button type="button" class="v19-enc-ver" onclick="openClientOrderSection('status')">Ver estado do pedido</button></article>`}
function encomendas(){const l=lista(),fil=Object.entries(GRUPOS).map(([k,[t,f]])=>{const n=minhas().filter(f).length;return`<button type="button" class="pa-periodo ${k===filtro?"ativo":""}" aria-pressed="${k===filtro}" onclick="elologPainelEncomendas.filtrar(${jsArg(k)})">${t}${n?` <span class="cv2-cont">${n}</span>`:""}</button>`}).join("");
  return`<div class="v19-enc-filtros" role="group" aria-label="Mostrar encomendas">${fil}</div>${l.length?`<div class="v19-enc-lista">${l.slice(0,5).map(cartao).join("")}</div>`
    :`<p class="v19-vazio">${filtro==="curso"?"Não tem encomendas a caminho. Faça uma simulação e escolha a proposta que lhe serve.":"Nada aqui por agora."}</p>${filtro==="curso"?'<button type="button" class="btn-secondary" onclick="showPage(\'clientSimulation\')">Fazer uma simulação</button>':""}`}`}

/* aviso: a primeira encomenda suspensa, com o motivo quando existe */
function aviso(){const o=minhas().find(x=>!FINAIS.test(x.status||"")&&(x.suspended||/suspens/i.test(x.status||"")));
  if(!o){const pp=porPagar();if(!pp.length)return"";const um=pp.length===1;
    return`<div class="ds-mensagem aviso cv2-aviso" role="status"><i class="ic ic-card" aria-hidden="true"></i><div><strong>${um?`Falta pagar ${window.elologMoeda.fmt(pp[0].amount,window.elologMoeda.de(pp[0]))} da encomenda ${esc(pp[0].operationId)}.`:`Tem ${pp.length} pagamentos por fazer (${window.elologMoeda.total(pp,x=>x.amount)}).`}</strong> A recolha só é marcada depois do pagamento.</div><button type="button" class="btn-primary" onclick="showPage('payments')">Pagar agora</button></div>`}
  return`<div class="v19-aviso" role="status"><b>${esc(o.id)} está suspensa.</b> ${esc(o.suspensionReason||o.motivo||"Veja o que falta no estado do pedido.")} <button type="button" onclick="openClientOrderSection('status')">Ver o que falta</button></div>`}

/* documentos recentes: lê documentos_emitidos (cliente vê os seus pelo RLS); demonstração usa a lista de exemplo */
const NOMES={guia:"Guia",rececao:"Receção",pagamento:"Pagamento",comprovativo:"Pagamento",entrega:"Entrega"};
let docs=null,lidoEm=0,aLer=false;
async function lerDocs(){if(aLer||Date.now()-lidoEm<60e3)return;aLer=true;
  try{const S=window.ELOLogServidor;if(S?.ativo?.()&&currentUser?.authenticatedBy!=="local-demo"){const sb=await S.cliente();
      const{data,error}=await sb.from("documentos_emitidos").select("id,tipo,numero,estado,emitido_em").order("emitido_em",{ascending:false}).limit(3);docs=error?[]:data||[]}
    else docs=(window.elologDocDemo?.lista?.()||[]).slice(0,3)}catch(_){docs=[]}finally{lidoEm=Date.now();aLer=false;atualizar()}}
function lado(){const pp=porPagar(),p=pp[0],total=window.elologMoeda.total(pp,x=>x.amount);if(docs===null)lerDocs();
  const pagar=p?`<p class="v19-valor">${total}</p><small>${pp.length===1?`Encomenda ${esc(p.operationId)}`:`${pp.length} pagamentos por fazer`}</small>
      <div class="v19-pagar-bt ds-varias-acoes"><button type="button" class="btn-primary" onclick="showPage('payments')">Multibanco</button><button type="button" class="btn-secondary" onclick="showPage('payments')">MB WAY</button></div>`
    :'<p class="v19-vazio">Não tem pagamentos por fazer.</p>';
  const d=docs||[],lst=d.length?`<ul class="v19-docs">${d.map(x=>`<li><span>${esc(NOMES[x.tipo]||x.tipo||"Documento")} <small>${esc(x.numero||"")}</small></span><span class="ds-etiqueta ${x.estado==="valido"?"ok":x.estado==="anulado"?"erro":""}">${x.estado==="valido"?"Válido":x.estado==="anulado"?"Anulado":"Substituído"}</span></li>`).join("")}</ul>`
    :`<p class="v19-vazio">${docs===null?"A carregar…":"Ainda não há documentos. A guia aparece quando a encomenda for aprovada."}</p>`;
  return`<section class="pa-cartao v19-lado"><div class="pa-titulo"><h4>A pagar</h4></div>${pagar}</section>
    <section class="pa-cartao v19-lado"><div class="pa-titulo"><h4>Documentos recentes</h4><button type="button" class="v19-mais" onclick="showPage('documents')">Todos</button></div>${lst}</section>`}

/* frase do cabeçalho: quantas a caminho e quantos pagamentos por fazer */
function frase(){const n=minhas().filter(GRUPOS.curso[1]).length,p=porPagar().length;
  if(!n&&!p)return"Não tem encomendas a caminho.";
  return`Tem ${n} ${n===1?"encomenda":"encomendas"} a caminho${p?` e ${p===1?"um pagamento":p+" pagamentos"} por fazer`:""}.`}

window.elologPainelEncomendas={frase,filtrar(k){filtro=k;atualizar()},widgets:()=>[
  {id:"v19aviso",titulo:"Encomenda suspensa",span:12,cru:true,render:aviso},
  {id:"v19encomendas",titulo:"As minhas encomendas",sub:"o percurso e o pagamento de cada uma",span:8,render:encomendas},
  {id:"v19lado",titulo:"A pagar e documentos",span:4,cru:true,render:lado}]};
})();
