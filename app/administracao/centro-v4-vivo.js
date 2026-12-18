/* Elolog — Centro de comando dinâmico (v209, pedido da ana a 18/12: «criar um ecrã dinâmico»).
   Acrescenta ao separador «Hoje» (centro-v4.js):
   - relógio «atualizado há X s» que anda sozinho e um ponto «ao vivo» (o painel já se atualiza de 30 em 30 s);
   - números que mudaram desde a última atualização ficam assinalados uns segundos, com a diferença (↑ 2 / ↓ 1);
   - «Atividade ao vivo»: os últimos movimentos das encomendas, do mais recente para o mais antigo; os novos entram em destaque;
   - etapas clicáveis: escolher uma etapa mostra as encomendas recentes nessa etapa no próprio ecrã, sem mudar de página.
   Só apresentação e estado local: usa os dados que o painel já carregou (painel_vivo → recentes). */
(function(){"use strict";
const esc=s=>String(s??"").replace(/[&<>"]/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"})[c]);
const NOMES={aprovacao:"Aprovação",agendamento:"Agendamento",recolha:"Recolha",armazenamento:"Em armazém",expedicao:"Expedição",em_transito:"Em trânsito",
  destino:"No destino",disponivel:"Disponível",entregue:"Levantada",cancelada:"Cancelada"};
let etapa=null,antes=null,vistos=null,relogio=0;

function ha(iso){const t=Date.parse(iso||0);if(!t)return"";const s=Math.max(0,Math.round((Date.now()-t)/1e3));if(s<60)return`há ${s} s`;const m=Math.round(s/60);if(m<60)return`há ${m} min`;
  const h=Math.round(m/60);if(h<24)return`há ${h} h`;const d=Math.round(h/24);return d===1?"ontem":`há ${d} dias`}
const ordem=l=>l.slice().sort((a,b)=>Date.parse(b.atualizada||0)-Date.parse(a.atualizada||0));
const chave=r=>`${r.codigo}|${r.estado}|${r.atualizada}`;

/* Atividade ao vivo: até 6 movimentos */
function atividade(recs){const l=ordem(recs||[]).slice(0,6),novo=vistos?new Set(l.map(chave).filter(k=>!vistos.has(k))):new Set();
  const corpo=l.length?`<ol class="cv-feed">${l.map(r=>`<li class="${novo.has(chave(r))?"novo":""}"><button type="button" data-ficha="${esc(r.codigo)}" title="Abrir a ficha da operação">
      <span class="cv-feed-t"><strong>${esc(r.codigo)}</strong> ${r.atrasada?"está atrasada em":"passou a"} <b>${esc(NOMES[r.estado]||r.estado||"")}</b></span>
      <span class="cv-feed-s">${esc([r.cliente,r.prestador].filter(Boolean).join(" · "))}</span><time data-cv-ha="${esc(r.atualizada||"")}">${ha(r.atualizada)}</time></button></li>`).join("")}</ol>`
    :'<p class="cv-vazio">Ainda não há movimentos. Cada mudança de etapa aparece aqui.</p>';
  return`<section class="cv-cartao cv-atividade" id="cvAtiv" aria-labelledby="cvAtivT" aria-live="polite"><header class="cv-cab"><h3 id="cvAtivT"><span class="cv-pulso" aria-hidden="true"></span>Atividade ao vivo</h3>
    <button type="button" class="cv-lig" data-pv-ir="adminOperations">Operações</button></header>${corpo}</section>`}

/* Encomendas da etapa escolhida, logo abaixo das etapas */
function detalhe(recs){if(!etapa)return"";const l=ordem((recs||[]).filter(r=>r.estado===etapa)).slice(0,8),n=NOMES[etapa]||etapa;
  return`<div class="cv-et-det" role="region" aria-label="Encomendas em ${esc(n)}"><div class="cv-et-det-c"><strong>${esc(n)}</strong><span>${l.length?"encomendas recentes nesta etapa":""}</span>
      <button type="button" class="cv-lig" data-pv-ir="adminOperations">Ver todas em Operações</button><button type="button" class="cv-x" data-cv-etapa="" aria-label="Fechar">×</button></div>
    ${l.length?`<ul>${l.map(r=>`<li><button type="button" data-ficha="${esc(r.codigo)}"><strong>${esc(r.codigo)}</strong><span>${esc(r.cliente||"")}</span><span>${esc(r.prestador||"")}</span>
      <time data-cv-ha="${esc(r.atualizada||"")}">${ha(r.atualizada)}</time></button></li>`).join("")}</ul>`
      :`<p class="cv-vazio">Nenhuma das encomendas atualizadas recentemente está nesta etapa. A lista completa está em Operações.</p>`}</div>`}

/* Depois de cada desenho: diferenças nos números, relógio e memória do que já se viu */
function depois(c){const agora={};c.querySelectorAll(".cv-num").forEach(b=>{const k=b.querySelector("span")?.textContent,v=b.querySelector("strong")?.textContent||"";agora[k]=v;
    if(antes&&k in antes&&antes[k]!==v){const n=x=>Number(String(x).replace(/[^\d,-]/g,"").replace(",",".")),d=n(v)-n(antes[k]);b.classList.add("mudou");
      if(Number.isFinite(d)&&d)b.querySelector("strong")?.insertAdjacentHTML("beforeend",` <em class="${d>0?"sobe":"desce"}" title="Diferença desde a última atualização">${d>0?"↑":"↓"} ${Math.abs(Math.round(d*100)/100).toLocaleString("pt-PT")}</em>`);
      setTimeout(()=>b.classList.remove("mudou"),6e3)}});
  antes=agora;const recs=window.elologPainelVivo?.dados?.()?.recentes||[];vistos=new Set(recs.map(chave));
  c.querySelectorAll(".cv-etapas [data-cv-etapa]").forEach(b=>{const on=b.dataset.cvEtapa===etapa;b.setAttribute("aria-pressed",String(on));b.parentElement.classList.toggle("on",on);if(on){const ul=b.closest("ul");if(ul&&ul.scrollWidth>ul.clientWidth)ul.scrollLeft=b.parentElement.offsetLeft-16}});
  if(!relogio)relogio=setInterval(tique,1e3);tique();ambito()}
function tique(){const p=document.getElementById("pvPainel");if(!p||!p.offsetParent)return;
  p.querySelectorAll("[data-cv-ha]").forEach(t=>{const v=ha(t.dataset.cvHa);if(t.textContent!==v)t.textContent=v});
  const r=p.querySelector(".cv-relogio");if(r){const v="atualizado "+ha(r.dataset.t);if(r.textContent!==v)r.textContent=v}}

document.addEventListener("click",ev=>{const b=ev.target.closest?.("#pvPainel [data-cv-etapa]");if(!b)return;ev.preventDefault();const k=b.dataset.cvEtapa||null;
  etapa=etapa===k?null:k;window.elologPainelVivo?.desenhar?.();document.querySelector("#pvPainel .cv-et-det")?.scrollIntoView({behavior:"smooth",block:"nearest"})});

/* Âmbito: a classe «acc-ativo» no body só existe enquanto a administração está no centro de comando.
   Todo o CSS da moldura (cabeçalho, menu, modais) depende dela, por isso nenhum outro ecrã, perfil ou o site público muda. */
function ambito(){const u=typeof currentUser!=="undefined"?currentUser:null,p=document.getElementById("pvPainel");
  const on=!!(u&&u.role==="admin"&&p&&p.offsetParent!==null);if(document.body.classList.contains("acc-ativo")!==on)document.body.classList.toggle("acc-ativo",on)}
(function ligar(){const o=window.showAdminPage;if(typeof o==="function"&&!o.__acc){const n=function(){const r=o.apply(this,arguments);requestAnimationFrame(ambito);return r};n.__acc=1;window.showAdminPage=n}
  else if(typeof o!=="function")return setTimeout(ligar,500)})();
setInterval(ambito,1200);document.addEventListener("visibilitychange",ambito);
window.elologCV4Vivo={atividade,detalhe,depois,etapa:()=>etapa,ha,ambito};
})();
