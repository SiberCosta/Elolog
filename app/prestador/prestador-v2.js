/* Elolog — redesign do Prestador (v214, canvas «Prestador · Painel / Encomendas / Plano / Gestão › Empresa › Logotipo»,
   pedido da ana 18/12). Só apresentação, depois de cada desenho dos ecrãs que já existem:
   · Histórico de encomendas: contagem em cada separador e o estado como etiqueta do sistema;
   · Logotipo da empresa (Configurações): pré-visualização, botão «Carregar logotipo» e a regra do sistema
     (só o logotipo é personalizável; aparece no perfil da empresa e nos documentos). O campo de ficheiro
     #providerSettingLogo continua a ser o mesmo, por isso «Guardar» e o envio para os documentos não mudam. */
(function(){"use strict";
const $=id=>document.getElementById(id),esc=v=>String(v??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"})[c]);
const tom=t=>{t=String(t||"").toLowerCase();return/levantad|entregue|conclu|dispon/.test(t)?"ok":/cancel|rejeit|anulad|expirad/.test(t)?"":/suspens|atras|ocorr/.test(t)?"erro":/aprova|pagament|pendente/.test(t)?"aviso":"info"};

/* ---------- Histórico de encomendas ---------- */
function historico(){const tabs=$("providerOrderHistoryTabs");if(!tabs)return;
  let todas=[];try{todas=providerCompanyOperations()}catch(_){}
  tabs.querySelectorAll("button[data-category]").forEach(b=>{let n=0;try{n=b.dataset.category==="all"?todas.length:todas.filter(o=>providerOrderHistoryCategoryMatch(o,b.dataset.category)).length}catch(_){}
    let c=b.querySelector(".pv2-cont");if(!c){b.insertAdjacentHTML("beforeend",' <span class="pv2-cont"></span>');c=b.querySelector(".pv2-cont")}c.textContent=n;c.hidden=!n});
  document.querySelectorAll("#providerOrderHistoryList .provider-history-status").forEach(s=>{if(s.classList.contains("ds-etiqueta"))return;s.classList.add("ds-etiqueta");const t=tom(s.textContent);if(t)s.classList.add(t)})}

/* ---------- Logotipo da empresa ---------- */
function iniciais(n){return String(n||"").replace(/,?\s*(lda|s\.?a)\.?$/i,"").split(/\s+/).filter(Boolean).slice(0,2).map(p=>p[0]).join("").toUpperCase()||"—"}
function logotipo(){const inp=$("providerSettingLogo");if(!inp||inp.dataset.pv2)return;inp.dataset.pv2="1";
  const card=inp.closest(".admin-setting-card");if(!card)return;card.classList.add("pv2-logo");
  let s={};try{s=getProviderSettings()||{}}catch(_){}
  const nome=s.name||currentUser?.providerCompany?.name||"";
  card.querySelector("label")?.setAttribute("for","providerSettingLogo");
  inp.classList.add("pv2-ficheiro");
  inp.insertAdjacentHTML("beforebegin",`<div class="pv2-logo-linha"><div class="pv2-logo-ver" aria-hidden="true">${s.logo?`<img src="${esc(s.logo)}" alt="">`:`<span>${esc(iniciais(nome))}</span>`}</div>
    <div class="pv2-logo-acoes"><label for="providerSettingLogo" class="btn-secondary pv2-pequeno">${s.logo?"Mudar logotipo":"Carregar logotipo"}</label><span class="pv2-logo-nome" aria-live="polite">${s.logo?"Logotipo atual":"Ainda sem logotipo"}</span></div></div>`);
  inp.insertAdjacentHTML("afterend",'<small class="pv2-ajuda">PNG ou SVG, fundo transparente, até 1 MB. Aparece no perfil da empresa e nos documentos que emite. O resto da plataforma fica com o aspeto Elolog.</small>');
  inp.addEventListener("change",()=>{const f=inp.files?.[0],ver=card.querySelector(".pv2-logo-ver"),nm=card.querySelector(".pv2-logo-nome");if(!f)return;
    nm.textContent=`${f.name} · por guardar`;const r=new FileReader();r.onload=()=>{ver.innerHTML=`<img src="${esc(r.result)}" alt="">`};r.readAsDataURL(f)})}

/* depois de cada desenho */
const embrulhar=(nome,fn)=>{const f=window[nome];if(typeof f!=="function"||f.__pv2)return;const n=function(){const r=f.apply(this,arguments);try{fn()}catch(_){}return r};Object.assign(n,f);n.__pv2=1;window[nome]=n};
function ligar(){embrulhar("renderProviderOrderHistory",historico);embrulhar("renderProviderSettings",logotipo);try{historico();logotipo()}catch(_){}}
ligar();setTimeout(ligar,400);setTimeout(ligar,1500);
})();
