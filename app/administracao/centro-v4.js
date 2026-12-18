/* Elolog — Centro de comando, separador «Hoje» (v208, pedido da ana a 18/12: ecrã pensado para o fluxo da Elolog,
   cartões feitos de raiz e estilo sóbrio, sem faixas escuras, frases rotativas nem etiquetas coloridas em tudo).
   A ordem segue o trabalho de quem gere a plataforma: 1) o que espera uma decisão, 2) os números do dia,
   3) onde estão as encomendas, 4) as que precisam de acompanhamento, 5) os navios em viagem.
   Só apresentação: usa os mesmos dados (painel_vivo e painel_administracao) e os mesmos botões (data-pv-*) que o
   painel-vivo.js já trata. Nenhuma ação, permissão ou dado muda. Estilos em centro-v4.css (prefixo cv-). */
(function(){"use strict";
const esc=s=>String(s??"").replace(/[&<>"]/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"})[c]);
const num=v=>(Number(v)||0).toLocaleString("pt-PT");
const eur=v=>(Number(v)||0).toLocaleString("pt-PT",{style:"currency",currency:"EUR",minimumFractionDigits:0,maximumFractionDigits:Math.abs(Number(v)||0)>=1e3?0:2});
const dia=v=>v?new Date(v).toLocaleDateString("pt-PT",{day:"2-digit",month:"2-digit"}):"—";
const pl=(n,um,v)=>`${num(n)} ${Number(n)===1?um:v}`;
const ic=(p,s)=>`<svg width="${s||16}" height="${s||16}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${p}"/></svg>`;
const IC={mais:"M12 5v14M5 12h14",lista:"M9 4h6v3H9zM7 5H5v16h14V5h-2M9 13l2 2 4-4",ecra:"M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5",
  atualizar:"M20 11a8 8 0 1 0-2.3 5.7M20 4v7h-7",seta:"M9 6l6 6-6 6"};
const ETAPAS=[["aprovacao","Aprovação"],["agendamento","Agendamento"],["recolha","Recolha"],["armazenamento","Em armazém"],
  ["expedicao","Expedição"],["em_transito","Em trânsito"],["destino","No destino"]];

/* Lê os avisos que o painel da administração já calcula (painel.js → alertas) e devolve-os como dados simples */
function decisoes(ctx){const l=[];
  if(ctx.ed>0)l.push({t:ctx.ed===1?"Uma encomenda direta espera a sua decisão":`${num(ctx.ed)} encomendas diretas esperam a sua decisão`,
    s:"Valide ou recuse para o cliente saber o que acontece a seguir.",a:"Decidir",ir:"adminDirectOrders",alta:true});
  (ctx.alertas||[]).forEach(li=>{const m=r=>(li.match(r)||[])[1]||"",pg=m(/showAdminPage\((?:&quot;|")([^"&]+)/)||m(/data-pv-ir="([^"]+)"/);
    l.push({t:m(/<strong>([\s\S]*?)<\/strong>/),s:m(/<small>([\s\S]*?)<\/small>/),a:m(/class="ct-ir2">([\s\S]*?)<\/span>/)||"Abrir",ir:pg||"adminOperations",alta:/class="alta/.test(li)})});
  return l}

function topo(ctx){const n=ctx.decisoes.length,hora=new Date(ctx.d.gerado_em||Date.now()).toLocaleTimeString("pt-PT",{hour:"2-digit",minute:"2-digit"});
  const hoje=new Date().toLocaleDateString("pt-PT",{weekday:"long",day:"numeric",month:"long"});
  return`<header class="cv-topo"><div class="cv-topo-t"><p class="cv-sobre">${esc(hoje.charAt(0).toUpperCase()+hoje.slice(1))}</p><h2>${n?pl(n,"assunto espera","assuntos esperam")+" por si":"Nada à espera de uma decisão sua"}</h2>
      <p class="cv-meta"><span class="cv-ao-vivo"><i aria-hidden="true"></i>${ctx.d.demo?"Demonstração":"Ao vivo"}</span> · <span class="cv-relogio" data-t="${esc(ctx.d.gerado_em||new Date().toISOString())}" title="Atualizado às ${hora}; atualiza sozinho de 30 em 30 s">atualizado às ${hora}</span>${ctx.erro?` · <span class="cv-erro">não foi possível atualizar (${esc(ctx.erro)})</span>`:""}</p></div>
    <div class="cv-topo-a"><button type="button" class="cv-bt cv-bt-p" data-pv-acao="contacto">${ic(IC.mais,15)}Pedido por contacto</button>
      <button type="button" class="cv-bt" data-pv-acao="auditoria">${ic(IC.lista,15)}Auditoria de prestador</button>
      <button type="button" class="cv-bt cv-bt-i" data-pv-acao="atualizar" aria-label="Atualizar agora" title="Atualizar agora">${ic(IC.atualizar)}</button>
      <button type="button" class="cv-bt cv-bt-i" data-pv-acao="ecra" aria-label="Modo apresentação (ecrã inteiro)" title="Modo apresentação">${ic(IC.ecra)}</button></div></header>`}

function numeros(P){if(!P)return"";const s=P.subscricoes||{},e=P.encomendas||{},pr=P.prestadores||{},a=P.apoio||{};
  const K=[["Receita recorrente",eur(s.mrr),pl(s.ativas,"subscrição ativa","subscrições ativas"),"adminBilling"],["Valor em curso",eur(e.valor_em_curso),pl(e.em_curso,"encomenda","encomendas"),"adminOperations"],
    ["Pagamentos pendentes",num(s.pagamentos_por_confirmar),eur(s.valor_por_confirmar),"adminBilling",s.pagamentos_por_confirmar>0?"aviso":""],["Prestadores ativos",num(pr.ativos),pl(pr.pendentes,"pedido pendente","pedidos pendentes"),"adminProviderRequests"],
    ["Apoio escalado",num(a.escalados),pl(a.abertos,"pedido aberto","pedidos abertos"),"adminSupport",a.escalados>0?"erro":""]];
  return`<section class="cv-numeros" aria-label="Números da plataforma">${K.map(k=>`<button type="button" class="cv-num" data-pv-ir="${k[3]}"${k[4]?` data-tom="${k[4]}"`:""}><span>${k[0]}</span><strong>${k[1]}</strong><small>${k[2]}</small></button>`).join("")}</section>`}

function cartao(id,titulo,extra,corpo,cls){return`<section class="cv-cartao ${cls||""}" id="${id}" aria-labelledby="${id}T"><header class="cv-cab"><h3 id="${id}T">${titulo}</h3>${extra||""}</header>${corpo}</section>`}

function decidir(ctx){const l=ctx.decisoes;
  const corpo=l.length?`<ul class="cv-decisoes">${l.map(x=>`<li><button type="button" class="cv-dec ${x.alta?"alta":""}" data-pv-ir="${esc(x.ir)}">
      <span class="cv-dec-t"><strong>${x.t}</strong><small>${x.s}</small></span><span class="cv-dec-a">${x.a}${ic(IC.seta,14)}</span></button></li>`).join("")}</ul>`
    :`<p class="cv-vazio">${ctx.paradas?`Nenhuma decisão espera por si. ${ctx.paradas===1?"Uma encomenda está parada":num(ctx.paradas)+" encomendas estão paradas"} há mais de uma semana (ver «Encomendas a acompanhar»).`:"Tudo em ordem. Quando algo precisar de si, aparece aqui."}</p>`;
  return cartao("pvAt","Para decidir",l.length?`<span class="cv-conta">${num(l.length)}</span>`:"",corpo,"cv-decidir")}

function etapas(P,recs){const pl2=P?.pipeline||{},tot=ETAPAS.reduce((t,[k])=>t+(pl2[k]||0),0),max=Math.max(1,...ETAPAS.map(([k])=>pl2[k]||0)),V=window.elologCV4Vivo;
  const corpo=tot?`<ul class="cv-etapas">${ETAPAS.map(([k,n])=>`<li><button type="button" data-cv-etapa="${k}" aria-pressed="false" title="Ver as encomendas em ${n}"><span class="cv-et-n">${n}</span>
      <b>${num(pl2[k])}</b><span class="cv-et-b" aria-hidden="true"><i style="width:${pl2[k]?Math.max(3,Math.round(pl2[k]*100/max)):0}%"></i></span></button></li>`).join("")}</ul>${V?.detalhe(recs)||""}`
    :'<p class="cv-vazio">Ainda não há encomendas em curso.</p>';
  return cartao("pvCor","Encomendas por etapa",`<span class="cv-cab-n">${pl(tot,"em curso","em curso")} · ${pl(pl2.entregue,"levantada","levantadas")} · escolha uma etapa</span>`,corpo,"cv-etapas-c")}

function acompanhar(ctx){const l=ctx.exc;
  return cartao("pvEncC","Encomendas a acompanhar",`<button type="button" class="cv-lig" data-pv-ir="adminOperations">Ver todas as operações</button>`,
    `<p class="cv-nota">Com atraso, pagamento pendente ou suspensas.</p><div class="pv-tab-w cv-tab-w">${l.length?ctx.tabela(l).replace('<table class="pv-tab"','<table class="pv-tab sem-cartoes" data-cartoes="nao"'):'<p class="cv-vazio">Nenhuma encomenda com atraso, pagamento pendente ou suspensão.</p>'}</div>`,"cv-acomp")}

function navios(ctx){const vs=ctx.d.viagens||[],M=window.elologPVMapa;
  if(!vs.length)return cartao("pvMapa","Navios em viagem","",'<p class="cv-vazio">Nenhum navio leva carga Elolog neste momento. Aparece aqui quando um prestador expedir uma encomenda.</p>',"cv-navios");
  const linhas=vs.map((v,i)=>{const p=Math.round((M?.progresso?.(v)||0)*100),on=i===ctx.aberto,est=v.atrasada?"Atrasado":v.em_transito?"Em rota":"No porto";
    return`<li class="${on?"on":""}"><button type="button" class="cv-navio" data-pv-viagem="${i}" aria-expanded="${on}">
        <span class="cv-nv-n"><strong>${esc(v.navio)}</strong>${v.viagem?`<small>viagem ${esc(v.viagem)}</small>`:""}</span>
        <span class="cv-nv-r">${esc((v.origem||"").split(",")[0])} → ${esc((v.destino||"").split(",")[0])}</span>
        <span class="cv-nv-e">${pl(v.encomendas,"encomenda","encomendas")}</span>
        <span class="cv-nv-p"><span class="cv-prog" aria-hidden="true"><i style="width:${p}%"></i></span>${p} %</span>
        <span class="cv-nv-c">Chega ${dia(v.chegada)}</span><span class="cv-nv-s ${v.atrasada?"mau":""}">${est}</span></button>
      ${on?`<div class="cv-codigos"><small>${esc((v.prestadores||[]).join(", "))}</small>${(v.codigos||[]).slice(0,8).map(c=>`<button type="button" class="cv-cod" data-ficha="${esc(c)}">${esc(c)}</button>`).join("")}</div>`:""}</li>`}).join("");
  return cartao("pvMapa","Navios em viagem",`<span class="cv-cab-n">Toque num navio para ver as encomendas</span>`,`<ul class="cv-lista-navios">${linhas}</ul>`,"cv-navios")}

/* ctx: d (painel_vivo), P (painel_administracao), ed, erro, exc, recs, tabela, aberto, alertas, paradas */
function html(ctx){ctx.decisoes=decisoes(ctx);
  return`${topo(ctx)}${numeros(ctx.P)}<div class="cv-duas">${decidir(ctx)}${window.elologCV4Vivo?.atividade(ctx.recs)||""}</div>${etapas(ctx.P,ctx.recs)}${acompanhar(ctx)}${navios(ctx)}`}
/* Estado de carregamento: a mesma composição, em blocos cinzentos (sem saltos quando os dados chegam) */
function carregando(){const b=n=>Array.from({length:n},()=>"<i></i>").join("");
  return`<div class="cv-esqueleto" aria-busy="true" aria-label="A carregar o centro de comando"><div class="cv-esq-topo">${b(2)}</div><div class="cv-esq-num">${b(5)}</div><div class="cv-esq-duas"><div>${b(4)}</div><div>${b(5)}</div></div></div>`}
window.elologCV4={html,carregando};
})();
