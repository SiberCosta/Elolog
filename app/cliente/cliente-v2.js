/* Elolog — redesign do Cliente (v213, canvas «Cliente · Encomendas / Pagamentos / Apoio e perfil», escolha da ana 18/12).
   Só apresentação, depois de cada desenho dos ecrãs que já existem (renderClientTracking, renderPayments):
   · Encomendas: frase, botão «Criar encomenda» e separadores Em curso / Histórico (as mesmas secções do menu);
     estado de cada encomenda como etiqueta do sistema e o botão de abrir em contorno pequeno;
   · Pagamentos: estado como etiqueta do sistema e uma linha de apoio por indicador;
   · Perfil: uma frase de ajuda por campo.
   Não muda dados, pedidos ao servidor nem fluxos (pagar, comprovativos, pedir alteração dos dados). */
(function(){"use strict";
const $=id=>document.getElementById(id),esc=v=>String(v??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"})[c]);
const cliente=()=>{try{return currentUser?.role==="cliente"}catch(_){return false}};
const tom=t=>{t=String(t||"").toLowerCase();return/levantad|entregue|conclu|pago|confirmad/.test(t)?"ok":/cancel|recusad|anulad/.test(t)?"":/suspens|pendente|pagament|aguard|falta/.test(t)?"aviso":"info"};
const etiqueta=el=>{if(!el||el.querySelector(".ds-etiqueta"))return;const t=el.textContent.trim();el.innerHTML=`<span class="ds-etiqueta ${tom(t)}">${esc(t)}</span>`};

/* ---------- Encomendas ---------- */
function encomendas(){const pag=$("tracking");if(!pag||!cliente())return;
  const tit=pag.querySelector(".card-title");
  if(tit&&!tit.querySelector(".cv2-acoes")){tit.classList.add("cv2-cab");
    tit.insertAdjacentHTML("beforeend",`<div class="cv2-acoes"><button type="button" class="btn-primary" onclick="window.elologCriarEncomenda?elologCriarEncomenda.abrir(this):showPage('clientSimulation',this)">Criar encomenda</button></div>`)}
  const hist=$("clientHistorySection"),emHist=!!hist&&hist.style.display!=="none";
  let sep=pag.querySelector(".cv2-separadores");
  if(!sep&&tit){tit.insertAdjacentHTML("afterend",`<div class="cv2-separadores" role="tablist" aria-label="Encomendas"><button type="button" role="tab" data-sec="status">Em curso</button><button type="button" role="tab" data-sec="history">Histórico</button></div>`);
    sep=pag.querySelector(".cv2-separadores");sep.addEventListener("click",e=>{const b=e.target.closest("[role=tab]");if(b&&typeof openClientOrderSection==="function")openClientOrderSection(b.dataset.sec)})}
  sep?.querySelectorAll("[role=tab]").forEach(b=>{const on=(b.dataset.sec==="history")===emHist;b.setAttribute("aria-selected",String(on));b.tabIndex=on?0:-1});
  pag.querySelectorAll(".client-order-card").forEach(c=>{const itens=c.querySelectorAll(".client-order-summary-item");etiqueta(itens[1]?.querySelector("strong"));
    const b=c.querySelector(".client-order-toggle");if(b&&!b.classList.contains("btn-secondary"))b.classList.add("btn-secondary","cv2-pequeno")})}

/* ---------- Pagamentos ---------- */
function pagamentos(){const box=$("paymentsList");if(!box||!cliente())return;
  box.querySelectorAll(".client-payment-item .status").forEach(s=>{if(s.classList.contains("ds-etiqueta"))return;s.className=`ds-etiqueta ${tom(s.textContent)}`});
  const n=box.querySelectorAll(".client-payment-item").length,k=box.querySelectorAll(".client-payment-kpi");
  const pend=box.querySelectorAll(".client-payment-item .ds-etiqueta.aviso").length;
  const sub=[n===1?"1 pagamento":`${n} pagamentos`,pend?(pend===1?"1 por pagar":`${pend} por pagar`):"nada por pagar",n-pend?`${n-pend} concluído${n-pend===1?"":"s"}`:"ainda nada pago"];
  k.forEach((el,i)=>{if(!el.querySelector(".cv2-sub")&&sub[i])el.insertAdjacentHTML("beforeend",`<span class="cv2-sub">${sub[i]}</span>`)})}

/* ---------- Perfil ---------- */
const AJUDA={clientProfileName:"Como o prestador o vê.",clientProfileNif:"Obrigatório para faturar.",clientProfilePhone:"Para o prestador combinar a recolha.",clientProfileEmail:"Usamos o e-mail para avisos de estado e de pagamento.",clientProfileAddress:"Morada de faturação e de recolha."};
function perfil(){if(!cliente())return;Object.entries(AJUDA).forEach(([id,t])=>{const v=$(id),box=v?.parentElement;if(box&&!box.querySelector(".cv2-ajuda"))box.querySelector("small")?.insertAdjacentHTML("afterend",`<span class="cv2-ajuda">${t}</span>`)})}

/* depois de cada desenho */
const embrulhar=(nome,fn)=>{const f=window[nome];if(typeof f!=="function"||f.__cv2)return false;const n=function(){const r=f.apply(this,arguments);try{fn()}catch(_){}return r};Object.assign(n,f);n.__cv2=1;window[nome]=n;return true};
function ligar(){embrulhar("renderClientTracking",encomendas);embrulhar("renderPayments",pagamentos);
  const sp=window.showPage;if(typeof sp==="function"&&!sp.__cv2){const n=function(p){const r=sp.apply(this,arguments);setTimeout(()=>{try{encomendas();pagamentos();perfil()}catch(_){}},0);return r};Object.assign(n,sp);n.__cv2=1;window.showPage=n}
  try{encomendas();pagamentos();perfil()}catch(_){}}
ligar();setTimeout(ligar,400);setTimeout(ligar,1500);
})();
