/* Elolog — Centro de comando: funil comercial, rotas com mais pedidos e prestadores com mais encomendas (proposta v19, «A plataforma num ecrã»).
   Dados de painel_administracao(p_dias): funil, rotas, top_prestadores. Barras horizontais simples, sem gráficos decorativos. */
(function(){"use strict";
const esc=s=>String(s??"").replace(/[&<>"]/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"})[c]);
const num=v=>(Number(v)||0).toLocaleString("pt-PT"),eur=v=>(Number(v)||0).toLocaleString("pt-PT",{style:"currency",currency:"EUR",maximumFractionDigits:0});
const barras=(l,vazio)=>{const max=Math.max(1,...l.map(x=>Number(x[1])||0));
  return l.length&&l.some(x=>Number(x[1])>0)?`<ul class="v19-barras">${l.map(([r,n,t])=>`<li><span class="v19-b-r" title="${esc(t||r)}">${esc(r)}</span><span class="v19-b-t" aria-hidden="true"><i style="width:${Math.max(2,Math.round((Number(n)||0)*100/max))}%"></i></span><b>${num(n)}</b></li>`).join("")}</ul>`
    :`<p class="v19-vazio">${vazio}</p>`};
function funil(P){const f=P.funil||{};return barras([["Simulações",f.simulacoes],["Propostas",f.propostas],["Aceites",f.aceites],["Encomendas",f.encomendas],["Levantadas",f.entregues]],"Ainda não há simulações neste período.")}
function rotas(P){return barras((P.rotas||[]).map(r=>[`${r.origem||"?"} → ${r.destino||"?"}`,r.pedidos]),"Ainda não há pedidos neste período.")}
function top(P){const l=P.top_prestadores||[];if(!l.length)return'<p class="v19-vazio">Ainda não há encomendas de prestadores neste período.</p>';
  return`<table class="v19-top"><thead><tr><th scope="col">Prestador</th><th scope="col" class="n">Encomendas</th><th scope="col" class="n">Valor do período</th></tr></thead>
    <tbody>${l.map(x=>`<tr><td>${esc(x.nome)}</td><td class="n">${num(x.encomendas)}</td><td class="n">${eur(x.valor)}</td></tr>`).join("")}</tbody></table>`}
function html(P,dias){if(!P)return"";const d=dias||P.periodo_dias||30;
  return`<div class="v19-grelha"><section class="v19-painel" aria-labelledby="v19Fun"><header><h3 id="v19Fun">Funil comercial</h3><small>${d} dias</small></header>${funil(P)}</section>
    <section class="v19-painel" aria-labelledby="v19Rot"><header><h3 id="v19Rot">Rotas com mais pedidos</h3><small>${d} dias</small></header>${rotas(P)}</section>
    <section class="v19-painel v19-largo" aria-labelledby="v19Top"><header><h3 id="v19Top">Prestadores com mais encomendas</h3><button type="button" class="pv-lig" data-pv-ir="adminActiveProviders">Ver prestadores</button></header>${top(P)}</section></div>`}
window.elologPV19={html};
})();
