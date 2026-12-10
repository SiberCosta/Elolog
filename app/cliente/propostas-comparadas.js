/* Elolog — cartões das propostas comparadas (modelo híbrido C, v189).
   Mostra TODAS as propostas dos prestadores ativos; destaca uma como «Recomendado pela ELOLog» (pontuação do servidor:
   preço, fiabilidade, prazo e serviços; a comissão da Elolog não entra) e explica porquê. Qualquer proposta pode ser escolhida.
   As que ainda não têm preço aparecem como «Pendente de confirmação». Mantém os atributos de que a seleção depende. */
(function(){"use strict";
const esc=s=>String(s??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"})[c]);
const NOME_CRIT={preco:"Preço",fiabilidade:"Fiabilidade",prazo:"Prazo",servicos:"Serviços incluídos"};

/* recomendada primeiro, depois as confirmadas por pontuação, por fim as pendentes (nenhuma é escondida) */
function ordenar(l){return[...l].sort((a,b)=>(b.recomendado?1:0)-(a.recomendado?1:0)||(b.disponivel?1:0)-(a.disponivel?1:0)
  ||(Number(b.pontuacao)||0)-(Number(a.pontuacao)||0)||(Number(a.preco_final)||0)-(Number(b.preco_final)||0))}

function lista(titulo,itens,cl){if(!Array.isArray(itens)||!itens.length)return"";
  return`<div class="pc-lista ${cl}"><span>${titulo}</span><ul>${itens.slice(0,8).map(x=>`<li>${esc(x)}</li>`).join("")}</ul></div>`}
function fiab(l){const n=Number(l.avaliacoes)||0;if(n<3)return`<span class="pc-fiab sem">${n?`${n} avaliação${n>1?"ões":""}`:"Sem avaliações"} (poucas para contar)</span>`;
  return`<span class="pc-fiab" title="Média das avaliações dos clientes">★ ${Number(l.fiabilidade).toLocaleString("pt-PT",{maximumFractionDigits:1})} <small>(${n})</small></span>`}
function porque(l){const c=l.criterios;if(!c||!c.pesos)return"";
  const linhas=Object.keys(NOME_CRIT).map(k=>`<li><span>${NOME_CRIT[k]} <small>peso ${esc(c.pesos[k])} %</small></span><b>${Math.round(Number(c[k])||0)}</b></li>`).join("");
  return`<details class="pc-porque"><summary>${l.recomendado?"Porque recomendamos":"Como foi avaliada"} (${Math.round(Number(l.pontuacao)||0)} pontos)</summary>
    <ul>${linhas}</ul><p>Cada critério vale de 0 a 100. A comissão da Elolog não entra nesta conta.</p></details>`}
function resumo(l,euros){const r=l.resumo;if(!r)return"";const p=[];
  if(r.preco_base!=null)p.push(["Transporte",r.preco_base]);(r.taxas||[]).forEach(t=>p.push([t.nome,t.montante]));
  if(Number(r.inoperacional)>0)p.push(["Viatura inoperacional",r.inoperacional]);(r.suplementos||[]).forEach(s=>p.push([s.nome,s.montante]));
  if(Number(r.seguro)>0)p.push(["Seguro",r.seguro]);if(Number(r.custos_operacionais)>0)p.push(["Custos operacionais",r.custos_operacionais]);
  if(p.length<2)return"";return`<details class="pc-detalhe"><summary>Ver o que está incluído no preço</summary><ul>${p.map(([n,v])=>`<li><span>${esc(n)}</span><b>${euros(v)}</b></li>`).join("")}</ul></details>`}

function cartao(l,euros){const nome=esc(l.prestador_nome||""),id=esc(l.prestador_id),pend=!l.disponivel;
  const prazo=l.prazo_dias?`<span><i class="ic ic-clock" aria-hidden="true"></i> ${esc(l.prazo_dias)} dias</span>`:"";
  const mod=l.modalidade?`<span><i class="ic ic-ship" aria-hidden="true"></i> ${esc(l.modalidade)}</span>`:"";
  const avisos=(l.avisos||[]).filter(a=>!/Pendente|avaliaç/.test(a)).map(a=>`<li>${esc(a)}</li>`).join("");
  const preco=pend?`<div class="sim-provider-proposal-price">Por cotação</div>`
    :`<div class="sim-provider-proposal-price">${euros(l.preco_final)}</div>${l.taxa_servico!=null?`<div class="sim-provider-proposal-taxa">Inclui ${euros(l.taxa_servico)} de taxa de serviço Elolog</div>`:""}`
     +(Number(l.recolha_km)>0?`<div class="sim-provider-proposal-taxa">Inclui a recolha (${Number(l.recolha_km).toLocaleString("pt-PT")} km do armazém mais próximo)</div>`:"");
  return`<article class="sim-provider-proposal pc-cartao${pend?" is-quote":""}${l.recomendado?" pc-recomendada":""}" data-provider="${nome}" data-empresa-id="${id}" data-price="${pend?"0":Number(l.preco_final).toFixed(2)}" data-prazo="${esc(l.prazo_dias??"")}" data-fiab="${Number(l.avaliacoes)>=3?esc(l.fiabilidade):""}" data-rec="${l.recomendado?1:0}"${pend?' data-cotacao="1"':""} tabindex="0" role="button" aria-pressed="false">
    ${l.recomendado?'<span class="pc-selo"><i class="ic ic-circle-check" aria-hidden="true"></i> Recomendado pela ELOLog</span>':""}${pend?'<span class="pc-selo pc-pendente">Pendente de confirmação</span>':""}
    <div class="sim-provider-proposal-name">${nome}</div>${preco}
    <div class="pc-meta">${prazo}${mod}${fiab(l)}</div>
    ${lista("Inclui",l.servicos_incluidos,"pc-inclui")}${lista("Não inclui",l.exclusoes,"pc-exclui")}
    ${pend?`<p class="pc-msg">${esc(l.mensagem||"O prestador indica o preço depois de receber o pedido.")}</p>`:""}
    ${avisos?`<ul class="pc-avisos">${avisos}</ul>`:""}${resumo(l,euros)}${porque(l)}
    <div class="sim-provider-proposal-action">${pend?"Pedir cotação":"Selecionar proposta"}</div></article>`}

/* abrir os «detalhes» não deve escolher a proposta */
document.addEventListener("click",e=>{if(e.target.closest(".pc-cartao details"))e.stopPropagation()},true);
document.addEventListener("keydown",e=>{if((e.key==="Enter"||e.key===" ")&&e.target.closest?.(".pc-cartao summary"))e.stopPropagation()},true);
window.elologPropostas={ordenar,cartao};
})();
