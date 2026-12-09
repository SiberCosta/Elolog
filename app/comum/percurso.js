/* Elolog — EloUI.percurso (v201): linha de percurso da encomenda (proposta de interface v19).
   Nove estações = estado_encomenda; a atual tem aria-current="step". Suspensa é uma marca na estação atual, não um estado.
   Por baixo, o carril de pagamento (paralelo, nunca uma estação), lido de pagamento_resumo pelo EloUI.lerPagamento.
   Uso: el.innerHTML = EloUI.percurso({estado, suspensa, motivo, pagamento, nome, compacto}) — nome(estado) opcional, para usar os rótulos do ecrã. */
(function(){"use strict";
const UI=window.EloUI=window.EloUI||{};
function carril(p,compacto){if(!p||!(p.total>0))return"";/* sem preço ainda (total 0 ou nulo): não há carril */const pct=Math.max(0,Math.min(100,p.pct)),e=UI.esc;
  return`<div class="eu-carril" role="group" aria-label="Pagamento: ${pct}% pago">
    <div class="eu-carril-barra" aria-hidden="true"><i style="width:${pct}%"></i></div>
    <p class="eu-carril-texto"><span>Pago <b>${e(UI.dinheiro(p.pago,p.moeda))}</b> de ${e(UI.dinheiro(p.total,p.moeda))}</span>${
      p.falta>0?`<span>Falta ${e(UI.dinheiro(p.falta,p.moeda))}</span>`:`<span class="ds-etiqueta ok">Pago</span>`}${
      p.excesso>0&&!compacto?`<span class="ds-etiqueta aviso">Reembolso pendente ${e(UI.dinheiro(p.excesso,p.moeda))}</span>`:""}</p></div>`}
UI.percurso=function(o){o=o||{};const e=UI.esc,nome=typeof o.nome==="function"?x=>o.nome(x)||UI.nomeEstado(x):UI.nomeEstado,
  est=UI.ESTACOES,cancelada=o.estado==="cancelada",i=est.indexOf(o.estado),pag=o.pagamento?(o.pagamento.pct!==undefined&&"etapas"in o.pagamento?o.pagamento:UI.lerPagamento(o.pagamento)):null;
  const total=est.length,resumo=cancelada?"Encomenda cancelada":i<0?"Estado desconhecido":`Etapa ${i+1} de ${total}, ${nome(o.estado)}${o.suspensa?", suspensa":""}`;
  const li=est.map((k,n)=>{const c=cancelada||i<0?"":n<i?"feito":n===i?"atual":"";const sus=n===i&&o.suspensa;
    return`<li class="${c}${sus?" suspensa":""}"${n===i&&!cancelada?' aria-current="step"':""}><span class="eu-ponto" aria-hidden="true">${n<i&&!cancelada?"✓":n+1}</span><span class="eu-nome">${e(nome(k))}</span>${
      sus?`<span class="eu-nota">Suspensa${o.motivo?": "+e(o.motivo):""}</span>`:""}</li>`}).join("");
  return`<div class="eu-percurso${o.compacto?" compacto":""}${cancelada?" cancelada":""}">
    <p class="eu-resumo">${e(resumo)}</p>${cancelada?`<p class="ds-mensagem erro">Esta encomenda foi cancelada${o.motivo?": "+e(o.motivo):""}.</p>`:""}
    <ol class="eu-estacoes" aria-label="Percurso da encomenda">${li}</ol>${carril(pag,o.compacto)}</div>`};
})();
