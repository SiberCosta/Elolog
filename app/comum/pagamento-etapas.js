/* Elolog — EloUI.bloqueiosEtapa e EloUI.calendarioPrestacoes (v201), modelo único «condição de pagamento» (proposta técnica 3.1, interface v19).
   Primeiro os bloqueios por etapa (o que tem de estar pago para a encomenda avançar), depois o calendário, que nunca desbloqueia etapas.
   Ambos recebem o resultado de EloUI.lerPagamento(pagamento_resumo). Sem etapas ou sem calendário devolvem "" e o ecrã fica como hoje.
   exigencia: "primeiro_pagamento" (sem marca na barra, cumprida com o 1.º pagamento) ou "percentagem" (marca em percentagem_acumulada). */
(function(){"use strict";
const UI=window.EloUI=window.EloUI||{};
const ESTADO={por_pagar:["Por pagar","neutro"],parcial:["Parcial","aviso"],paga:["Paga","ok"],vencida:["Vencida","erro"],anulada:["Anulada","neutro"]};
UI.bloqueiosEtapa=function(p,o){/* o.semBarra: quando o carril de pagamento já está por cima (vista do cliente) */if(!p||!p.etapas.length)return"";const e=UI.esc,pct=Math.max(0,Math.min(100,p.pct));
  const marcas=p.etapas.filter(g=>g.exigencia!=="primeiro_pagamento"&&UI.num(g.percentagem_acumulada)!==null)
    .map(g=>`<i class="${g.cumprida?"ok":""}" style="left:${Math.min(100,UI.num(g.percentagem_acumulada))}%"></i>`).join("");
  const itens=p.etapas.map(g=>{const primeiro=g.exigencia==="primeiro_pagamento",alvo=UI.num(g.percentagem_acumulada);
    const rotulo=primeiro?"1.º pagamento":`${alvo??"—"}%`;
    const falta=!g.cumprida&&!primeiro&&alvo!==null&&p.total!==null?Math.max(0,Math.round((p.total*alvo/100-p.pago)*100)/100):null;
    const detalhe=g.cumprida?"Cumprido":primeiro?"Falta o primeiro pagamento confirmado pelo financeiro":falta!==null?`Faltam ${UI.dinheiro(falta,p.moeda)} para avançar`:"Por cumprir";
    return`<li class="${g.cumprida?"ok":""}"><span class="eu-exige">${g.cumprida?"✓ ":""}${e(rotulo)}</span><span><b>Antes de ${e(UI.nomeEstado(g.etapa))}</b><small>${e(detalhe)}</small></span></li>`}).join("");
  return`<div class="eu-bloqueios" role="group" aria-label="O que tem de estar pago para avançar: ${pct}% pago">
    ${UI.nomeCondicao(p)?`<p class="eu-condicao">${e(UI.nomeCondicao(p))}</p>`:""}${o&&o.semBarra?"":`<div class="eu-bloqueios-barra" aria-hidden="true"><span style="width:${pct}%"></span>${marcas}</div>`}<ul>${itens}</ul></div>`};
UI.calendarioPrestacoes=function(p){if(!p||!p.calendario.length)return"";const e=UI.esc,soma=p.calendario.reduce((a,x)=>a+(UI.num(x.valor)||0),0)||1;
  const seg=p.calendario.map(x=>{const[t,v]=ESTADO[x.estado]||[x.estado||"—","neutro"],nome=UI.num(x.numero)===0?"Entrada":`${x.numero}.ª prestação`;
    return`<li class="${e(x.estado||"")}" style="flex:${(UI.num(x.valor)||0)/soma}"><span class="eu-seg" aria-hidden="true"></span><b>${e(nome)}</b>
      <small>${e(UI.dinheiro(x.valor,p.moeda))}${x.vencimento?" · "+e(UI.data(x.vencimento)):""}</small><span class="ds-etiqueta ${v}">${e(t)}</span></li>`}).join("");
  return`<div class="eu-calendario"><p class="eu-calendario-titulo">Calendário de prestações <small>não desbloqueia etapas</small></p><ol>${seg}</ol></div>`};
})();
