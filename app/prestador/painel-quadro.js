/* Elolog — painel do prestador como na proposta v19 («Operação ao vivo»): indicadores do dia, quadro de encomendas por etapa,
   viagens em curso e terreno de hoje. Só dados da empresa já carregados na aplicação (encomendas, pagamentos, trabalhos de terreno).
   Regista blocos no painel do prestador (app/prestador/painel.js); os blocos antigos continuam em «Opções › Personalizar o painel». */
(function(){"use strict";
const E=()=>window.EtapasPrestador,F=()=>window.FilaPrestador,P=()=>window.elologPrevisao;
const esc=v=>escapeHtml(String(v??"")),eur=v=>Number(v||0).toLocaleString("pt-PT",{style:"currency",currency:"EUR"});
const ops=()=>{try{return providerCompanyOperations()}catch(_){return[]}};
const FECHADA=/levantad|entregue|conclu|cancel|rejeit|anulad/i,aberta=o=>!FECHADA.test(o.status||o.stage||"");
const hoje=()=>new Date().toISOString().slice(0,10),dia=d=>{const x=new Date(d);return isNaN(x)?"":x.toISOString().slice(0,10)};
const curto=d=>{if(!d)return"—";const x=new Date(d);return isNaN(x)?"—":x.toLocaleDateString("pt-PT",{day:"2-digit",month:"short"})};
const jobs=()=>{try{const eu=currentUser?.providerCompany?.name;return(getFieldJobs()||[]).filter(j=>!eu||!j.company||j.company===eu)}catch(_){return[]}};
const etapa=o=>E()?.etapa(o)||o.stage||"";
const rota=o=>F()?.rota?F().rota(o):`${o.origin||"—"} → ${o.destination||"—"}`;
const abrir=id=>F()?.abrir?F().abrir(esc(id)):"";
const pagos=()=>{try{return payments}catch(_){return[]}};

/* indicadores do dia (proposta v19): serviços, trânsito, atrasos, pagamentos pendentes, recebido hoje */
function kpis(){const o=ops(),ids=new Set(o.map(x=>x.id)),h=hoje();
  const j=jobs().filter(x=>dia(x.scheduledAt)===h),porFazer=j.filter(x=>!/Conclu|Cancel/.test(x.status||"")).length;
  const tr=o.filter(x=>etapa(x)==="Em trânsito"),navios=new Set(tr.map(x=>P()?.chegada?.(x)?.navio).filter(Boolean)).size;
  const atr=o.filter(x=>aberta(x)&&(()=>{const c=P()?.chegada?.(x)?.data;return c&&c<h})()).length;
  const pend=pagos().filter(p=>ids.has(p.operationId)&&p.status!=="Pago"),rec=pagos().filter(p=>ids.has(p.operationId)&&p.status==="Pago"&&dia(p.confirmedAt||p.pago_em||p.date)===h);
  const k=(t,v,s,ir,c="")=>`<button type="button" class="pw-kpi ck ${c}" onclick="${ir}"><span class="ck-txt"><small>${t}</small><strong>${v}</strong><em>${s}</em></span></button>`;
  return`<div class="pw-kpis ck-grelha v19-k5">${k("Serviços hoje",j.length,`${porFazer} por fazer`,"showProviderPage('providerRecolha')")}
    ${k("Em trânsito",tr.length,navios?`${navios} ${navios===1?"navio":"navios"}`:"a caminho do destino","showProviderPage('providerTransito')")}
    ${k("Atrasadas",atr,atr?"chegada prevista já passou":"nenhuma fora do prazo","abrirQuadro()",atr?"v19-mau":"")}
    ${k("Pagamento pendente",pend.length,`${window.elologMoeda.total(pend,p=>p.amount)} por receber`,"showProviderFinanceTab('receipts')")}
    ${k("Recebido hoje",window.elologMoeda.total(rec,p=>p.amount),`${rec.length} ${rec.length===1?"pagamento":"pagamentos"}`,"showProviderFinanceTab('receipts')")}</div>`}

/* quadro por etapa: só etapas em aberto; mostra as que têm encomendas (ou as cinco primeiras, se não houver nenhuma) */
const ABERTAS=["Aprovação","Agendamento","Recolha","Armazém","Expedição","Em trânsito","No destino","Disponível"];
function quadro(){const o=ops().filter(aberta),por=e=>o.filter(x=>etapa(x)===e);
  let cols=ABERTAS.filter(e=>por(e).length);if(!cols.length)cols=ABERTAS.slice(0,5);
  const cartao=x=>{const susp=/suspens/i.test(x.status||"")||x.suspensa;
    return`<button type="button" class="v19-cq${susp?" susp":""}" onclick="${abrir(x.id||"")}"><b>${esc(x.id||"—")}</b>${susp?'<span class="v19-tag">Suspensa</span>':""}<small>${esc(x.client||"Cliente")} · ${esc(rota(x))}</small></button>`};
  const vazio=!o.length;
  return`<div class="v19-quadro${vazio?" v19-tudo-vazio":""}" style="--n:${cols.length}">${vazio?'<p class="v19-quadro-vazio">Sem encomendas em aberto. Aparecem aqui por etapa quando aceitar um pedido.</p>':""}${cols.map(e=>{const l=por(e);
    return`<section class="v19-col${l.length?"":" v19-col-zero"}" aria-label="${esc(e)}"><header><button type="button" class="v19-pill" onclick="abrirQuadro(${jsArg(e)})">${esc(e)}</button><b>${l.length}</b></header>
      ${l.length?l.slice(0,4).map(cartao).join("")+(l.length>4?`<button type="button" class="v19-mais" onclick="abrirQuadro(${jsArg(e)})">+ ${l.length-4} nesta etapa</button>`:""):'<p class="v19-col-vazio">Nenhuma encomenda</p>'}</section>`}).join("")}</div>`}

/* viagens: encomendas em expedição ou em trânsito, agrupadas por navio e viagem */
function viagens(){const g=new Map();ops().filter(x=>["Expedição","Em trânsito"].includes(etapa(x))).forEach(x=>{const c=P()?.chegada?.(x)||{};
  const k=(c.navio||"Sem navio")+"|"+(c.viagem||x.voyageNumber||"");const v=g.get(k)||{navio:c.navio||"Navio por indicar",viagem:c.viagem||x.voyageNumber||"",partida:c.partida,eta:c.data,n:0};v.n++;g.set(k,v)});
  const l=[...g.values()].sort((a,b)=>String(a.eta||"9").localeCompare(String(b.eta||"9")));
  if(!l.length)return'<p class="v19-vazio">Sem viagens em curso. Aparecem aqui quando uma encomenda passa a Expedição.</p>';
  return`<table class="v19-top"><thead><tr><th>Navio · viagem</th><th>Partida</th><th>ETA</th><th class="n">Encomendas</th></tr></thead><tbody>${l.map(v=>`<tr><td>${esc(v.navio)}${v.viagem?` · ${esc(v.viagem)}`:""}</td><td>${curto(v.partida)}</td><td>${curto(v.eta)}</td><td class="n">${v.n}</td></tr>`).join("")}</tbody></table>`}

/* terreno de hoje: recolhas e entregas agendadas para hoje, com o estado */
function terreno(){const h=hoje(),l=jobs().filter(j=>dia(j.scheduledAt)===h).sort((a,b)=>String(a.scheduledAt).localeCompare(String(b.scheduledAt)));
  if(!l.length)return`<p class="v19-vazio">Nada agendado para hoje.</p><button type="button" class="btn-secondary v19-terreno-btn" onclick="showProviderPage('providerRecolha')">Programar recolhas</button>`;
  return`<ul class="v19-terreno">${l.slice(0,6).map(j=>{let op=null;try{op=fieldJobOperation(j)}catch(_){}
    const onde=op?.pickupAddress||op?.origin||j.address||"—",st=j.status||"Planeada",cl=/Conclu/.test(st)?"ok":/ausente|ocorr/i.test(st)?"mau":/curso|caminho/i.test(st)?"vivo":"";
    return`<li><span><b>${esc(j.type||"Serviço")}</b> · ${esc(onde)}</span><span class="v19-estado ${cl}">${esc(st)}</span></li>`}).join("")}</ul>`}

window.elologPainelQuadro={widgets:()=>[
  {id:"v19kpis",titulo:"Indicadores do dia",span:12,cru:true,render:kpis},
  {id:"quadro",titulo:"Encomendas por etapa",sub:"clique numa encomenda para a abrir",span:12,render:quadro},
  {id:"viagens",titulo:"Viagens",sub:"expedição e trânsito",span:7,render:viagens},
  {id:"terreno",titulo:"Terreno hoje",sub:"recolhas e entregas",span:5,render:terreno}]};
})();
