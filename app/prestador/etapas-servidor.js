/* Elolog — etapas do prestador ligadas ao servidor (v220). Pedido da ana 19/12: «a aplicação não deve basear no cache do computador».
   Antes, nas páginas de etapa (Recolha, Receção e localização, Expedição, Em trânsito, Destino, Disponível, Entrega e levantamento)
   o botão «Abrir registo» abria uma janela antiga que só mudava a etapa NESTE navegador. O servidor não sabia de nada e, na
   sincronização seguinte (até 60 s), a encomenda voltava à etapa real. As listas filtravam pelo nome da etapa («armazen»), que
   não apanhava o nome que vem do servidor («Armazém»): o menu contava 1 encomenda e a página aparecia vazia.
   Com a empresa no servidor:
   1) cada página de etapa (menos «Programar recolhas», que já tem lista própria) lista as encomendas pelo estado do servidor (o.estadoServidor, gravado pela sincronização);
   2) «Abrir ficha» abre a ficha da operação, que avança no servidor (avancar_encomenda e funções de etapa) e mostra o que falta;
   3) uma mudança de etapa feita só neste navegador (providerWorkflowTransition) não é aplicada às encomendas do servidor:
      o ecrã volta a ler o servidor, em vez de mostrar uma etapa que depois desaparece;
   4) depois de cada ação na ficha, as listas e o menu são lidos de novo do servidor logo a seguir (sem esperar 60 s).
   Sem servidor (demonstração) tudo fica como estava. Carregar depois de manifestos.js e de encomendas-sincronizar.js. */
(function(){"use strict";
const P=()=>window.elologProducao;
const esc=v=>typeof escapeHtml==="function"?escapeHtml(v):String(v??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const eu=()=>{try{return typeof currentUser!=="undefined"?currentUser:null}catch(_){return null}};
const ops=()=>{try{return Array.isArray(operations)?operations:[]}catch(_){return[]}};
function comServidor(){const u=eu();if(u?.role!=="prestador"||u.providerCompany?.server!==true)return false;try{return!!P()?.online?.()}catch(_){return false}}
const doServidor=o=>!!(o&&o.servidor&&o.servidor.id);

/* estados do servidor que cada página mostra (encomenda_transicoes e ficha da operação) */
/* «Programar recolhas» já tem lista própria (recolhas-por-agendar.js); aqui só muda o «Abrir registo» para a ficha */
const PAGINA={providerArmazenamento:["armazenamento"],providerExpedicao:["expedicao"],
  providerTransito:["em_transito"],providerDestino:["destino"],providerDisponivel:["disponivel"],providerLevantamento:["disponivel"]};
const NOME={aprovacao:"Aprovação",agendamento:"Recolha por atribuir",recolha:"Recolha",armazenamento:"Armazém",expedicao:"Expedição",em_transito:"Em trânsito",
  destino:"No destino",disponivel:"Disponível",entregue:"Entregue",cancelada:"Cancelada"};
const CODIGO={};Object.entries(NOME).forEach(([k,v])=>CODIGO[v.toLowerCase()]=k);
/* estado do servidor de uma encomenda: o que a sincronização gravou ou, em registos antigos, o nome da etapa do servidor */
function estado(o){return o.estadoServidor||CODIGO[String(o.status||o.stage||"").toLowerCase()]||""}

function daEmpresa(){try{return typeof providerCompanyOperations==="function"?providerCompanyOperations():ops()}catch(_){return ops()}}
function linha(o,pagina){const cod=o.servidor.codigo||o.id,susp=o.suspended?'<span class="ds-etiqueta aviso">Suspensa</span> ':"",
    /* v221: alteração otimista por confirmar e conflito com outra pessoa */
    sinc=o.conflito?'<span class="ds-etiqueta erro">Alterada por outra pessoa</span> ':o.pendingMutation?'<span class="ds-etiqueta neutro" aria-live="polite">A sincronizar…</span> ':"";
  return`<div class="admin-record-row"><div><strong>${esc(o.id)}</strong><small>${esc(o.client||"—")}, ${esc(o.destination||"—")}</small></div><span>${sinc}${susp}${esc(NOME[estado(o)]||o.status||"—")}</span><button class="btn-secondary" type="button" data-etapa-ficha="${esc(cod)}" data-etapa-pagina="${esc(pagina)}">Abrir ficha</button></div>`}
function desenhar(pagina){const box=document.getElementById(pagina+"List"),quer=PAGINA[pagina];if(!box||!quer)return;
  /* com alteração pendente, a encomenda aparece na etapa pedida (otimista) */
  const lista=daEmpresa().filter(o=>doServidor(o)&&quer.includes(estado(o)));
  box.innerHTML=lista.map(o=>linha(o,pagina)).join("")||(window.elologVazio?elologVazio.etapa(pagina):'<div class="provider-order-empty">Sem encomendas nesta etapa.</div>')}

/* 1) listas pelo estado do servidor */
function ligarListas(){const f=window.renderProviderExtendedPages;if(typeof f!=="function"||f.__etapasSrv)return;
  const g=function(pagina){const r=f.apply(this,arguments);if(PAGINA[pagina]&&comServidor())try{desenhar(pagina)}catch(e){console.warn("Etapas:",e)}return r};
  Object.assign(g,f);g.__etapasSrv=true;window.renderProviderExtendedPages=renderProviderExtendedPages=g}

/* 2) «Abrir registo» de uma encomenda do servidor abre a ficha da operação */
function ligarRegisto(){const f=window.openProviderStageRecord;if(typeof f!=="function"||f.__etapasSrv)return;
  const g=function(id){const o=ops().find(x=>String(x.id)===String(id));
    if(doServidor(o)&&comServidor()&&window.elologFicha?.abrir){window.elologFicha.abrir(o.servidor.codigo||o.id);return}
    return f.apply(this,arguments)};
  g.__etapasSrv=true;window.openProviderStageRecord=openProviderStageRecord=g}
document.addEventListener("click",ev=>{const b=ev.target.closest?.("[data-etapa-ficha]");if(!b||!window.elologFicha?.abrir)return;ev.preventDefault();window.elologFicha.abrir(b.dataset.etapaFicha)});

/* 3) mudanças de etapa só locais não tocam nas encomendas do servidor */
function ligarTransicao(){const f=window.providerWorkflowTransition;if(typeof f!=="function"||f.__etapasSrv)return;
  const g=function(order,next){const o=order&&typeof order==="object"?order:ops().find(x=>String(x.id)===String(order));
    if(doServidor(o)&&comServidor()){/* a etapa muda pela ficha da operação (regras do servidor); aqui só se volta a ler o servidor */
      ler();return false}
    return f.apply(this,arguments)};
  Object.assign(g,f);g.__etapasSrv=true;window.providerWorkflowTransition=providerWorkflowTransition=g}

/* 4) ler o servidor logo depois de uma ação na ficha */
let espera=0;function ler(){clearTimeout(espera);espera=setTimeout(()=>{try{window.elologSincronizarEncomendas?.sincronizar?.()}catch(_){}},300)}
window.addEventListener("elolog:operacao-alterada",()=>{if(comServidor())ler()});
window.addEventListener("elolog:encomendas-sincronizadas",()=>{if(!comServidor())return;
  const ativa=document.querySelector(".provider-page.active, [id^='provider'].active");const id=ativa?.id;if(id&&PAGINA[id])try{desenhar(id)}catch(_){}});

function ligar(){ligarListas();ligarRegisto();ligarTransicao()}
ligar();if(document.readyState==="loading")document.addEventListener("DOMContentLoaded",ligar);window.addEventListener("load",()=>setTimeout(ligar,0));
window.elologEtapasServidor={desenhar,estado,PAGINA};
})();
