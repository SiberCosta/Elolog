// @ts-check
/* Elolog — fase 1 da sincronização: encomendas (v221). Usa o motor comum/sincronizador.js.
   Prestador: as etapas mudam pela ficha da operação (avancar_encomenda) e por «Aprovar pedidos» (transitar_encomenda), com Optimistic UI: a etapa muda logo no ecrã e fica
   «A sincronizar…» até o servidor confirmar (resposta da função ou evento Realtime). Erro do servidor → volta à etapa confirmada,
   com a mensagem (ex.: «Falta: …»). Rede em baixo → fica a sincronizar e repete. Outra pessoa mudou a mesma encomenda → conflito avisado.
   A etapa só muda pela função do servidor: o UPDATE direto de «estado» é recusado (trg_encomenda_estado_direto), porque é a função que
   verifica os requisitos e grava encomenda_historico, auditoria e notificações. O Realtime recebe o UPDATE feito pela função.
   Cliente e administração: a encomenda que muda no servidor atualiza os ecrãs logo (Realtime ou, se cair, polling incremental).
   Substitui a releitura completa a cada 60 s (prestador) e a cada 30 s (cliente) enquanto o motor está ativo. */
(function(){"use strict";
/** @typedef {{id:string, status?:string, stage?:string, servidor?:any, uidServidor?:string, estadoServidor?:string, estadoConfirmado?:string,
 *   suspended?:boolean, updatedAt?:string, pendingMutation?:boolean, pendingTo?:string, pendingFrom?:string, conflito?:{estado:string}|null}} Operacao */
/** @returns {any} */ const W=()=>/** @type {any} */(window);
const Sinc=()=>W().elologSinc;
const NOME=/** @type {Record<string,string>} */({aprovacao:"Aprovação",agendamento:"Recolha por atribuir",recolha:"Recolha",armazenamento:"Armazém",expedicao:"Expedição",
  em_transito:"Em trânsito",destino:"No destino",disponivel:"Disponível",entregue:"Entregue",cancelada:"Cancelada"});
const CAMPOS="id,codigo,estado,suspensa,updated_at",FONTE="encomendas";
/** @returns {any} */ function eu(){try{return W().currentUser||(typeof currentUser!=="undefined"?currentUser:null)}catch(_){return null}}
/** @returns {Operacao[]} */ function ops(){try{return Array.isArray(/** @type {any} */(operations))?/** @type {any} */(operations):[]}catch(_){return[]}}
const papel=()=>{const u=eu();return u?.role==="prestador"&&u.providerCompany?.server===true?"prestador":u?.role==="cliente"&&u.authenticatedBy!=="local-demo"?"cliente":u?.role==="admin"?"admin":""};
/** @param {Operacao} o */ const idServ=o=>o?.servidor?.id||o?.uidServidor||"";
/** @param {string} id */ const porId=id=>ops().find(o=>idServ(o)===id);
/** @param {Operacao} o @param {string} e */ function porEtapa(o,e){o.estadoServidor=e;o.status=o.stage=papel()==="prestador"?(NOME[e]||e):o.status}

let redesenharEspera=0;
function redesenhar(){clearTimeout(redesenharEspera);redesenharEspera=setTimeout(()=>{try{W().saveAll?.()}catch(_){}
  const p=papel();
  if(p==="prestador"){["renderProviderDashboardForCompany","renderProviderOrderList","renderProviderAprovacao"].forEach(f=>{try{W()[f]?.()}catch(_){}});
    const ativa=document.querySelector("section.page.active");if(ativa?.id&&W().elologEtapasServidor?.PAGINA?.[ativa.id])try{W().renderProviderExtendedPages?.(ativa.id)}catch(_){}
    try{W().elologRececao?.desenhar?.()}catch(_){}}
  window.dispatchEvent(new CustomEvent("elolog:etapas-alteradas"))},60)}
/* ecrãs do cliente e da administração: releitura dos dados já existentes, uma vez por rajada de mudanças */
let releituraEspera=0;
function reler(){clearTimeout(releituraEspera);releituraEspera=setTimeout(()=>{const p=papel();
  if(p==="cliente")try{W().elologAtualizarCliente?.()}catch(_){}
  if(p==="admin")try{W().elologAdminServidor?.atualizar?.()}catch(_){}
  if(p==="prestador")try{W().elologSincronizarEncomendas?.sincronizar?.()}catch(_){}
  window.dispatchEvent(new CustomEvent("elolog:mudanca",{detail:{tabelas:["encomendas"],origem:"sincronizador"}}))},250)}

/** @param {Record<string,any>} l */
function aplicar(l){const p=papel();
  if(p!=="prestador"){/* cliente e administração: os ecrãs leem a ficha completa; aqui só se pede a releitura se algo mudou */
    const o=porId(l.id);if(p==="cliente"&&o&&o.estadoServidor===l.estado&&!!o.suspended===!!l.suspensa)return false;reler();return true}
  const o=porId(l.id);if(!o)return false;o.estadoConfirmado=l.estado;o.updatedAt=l.updated_at||o.updatedAt;let mudou=false;
  if(l.suspensa!=null&&!!o.suspended!==!!l.suspensa){o.suspended=!!l.suspensa;mudou=true}
  if(o.pendingMutation&&o.pendingTo===l.estado){o.pendingMutation=false;o.pendingTo=o.pendingFrom=undefined;o.conflito=null;mudou=true}
  if(!o.pendingMutation&&(o.estadoServidor!==l.estado||o.status!==(NOME[l.estado]||l.estado))){porEtapa(o,l.estado);o.conflito=null;mudou=true}
  if(mudou)redesenhar();return mudou}

Sinc()?.registar({nome:FONTE,tabela:"encomendas",campos:CAMPOS,carimbo:"updated_at",eventos:["UPDATE","INSERT"],
  ativa:()=>!!papel(),
  ids:()=>papel()==="admin"?[]:ops().map(idServ).filter(Boolean),
  preparar:async()=>papel()==="prestador"?await W().elologProducao?.minhaEmpresa?.().catch(/** @returns {any} */()=>null):null,
  consulta:(/** @type {any} */q,/** @type {any} */e)=>e?.empresa_id?q.eq("empresa_id",e.empresa_id):q,
  aplicar,
  nova:()=>reler()});/* encomenda nova: a leitura completa traz todos os dados */

/* ---------- Optimistic UI: ficha da operação e «Aprovar pedidos» ---------- */
/** Muda a etapa com Optimistic UI e grava pela função do servidor. @param {string} id @param {string} para @param {string} deServidor
 *  @param {() => Promise<any>} enviar @returns {Promise<any>} */
async function avancarOtimista(id,para,deServidor,enviar){const S=Sinc(),o=porId(id);
  if(!S?.ativo?.()||papel()!=="prestador"||!o||para==="cancelada")return enviar();
  const de=o.estadoConfirmado||deServidor||o.estadoServidor||"";
  const r=await S.mutar({fonte:FONTE,id,rotulo:"a encomenda "+o.id,
    otimista:()=>{o.estadoConfirmado=de;o.pendingMutation=true;o.pendingFrom=de;o.pendingTo=para;o.conflito=null;porEtapa(o,para);redesenhar()},
    enviar,confirma:(/** @type {any} */l)=>l.estado===para,anterior:(/** @type {any} */l)=>l.estado===de,
    conflito:(/** @type {any} */l)=>{o.conflito={estado:l.estado};redesenhar()},
    reverter:(/** @type {any} */l,/** @type {string} */motivo)=>{const volta=l?.estado||o.conflito?.estado||de;o.pendingMutation=false;o.pendingTo=o.pendingFrom=undefined;o.conflito=null;porEtapa(o,volta);o.estadoConfirmado=volta;redesenhar();
      if(motivo)W().showPlatformNotice?.(`Encomenda ${o.id}: a etapa voltou a «${NOME[volta]||volta}». ${motivo}`,"error")}});
  if(o.pendingMutation&&o.pendingTo===para&&r&&r.estado===para){o.pendingMutation=false;o.pendingTo=o.pendingFrom=undefined;redesenhar()}
  return r||{id,estado:para,pendente:true}}
function ligarFicha(){const F=W().elologFichaDados;if(!F||typeof F.avancar!=="function"||F.avancar.__sinc)return;const original=F.avancar;
  /** @this {any} @param {any} f @param {string} para */
  const novo=function(f,para,/** @type {any[]} */...resto){const ctx=this;
    return f?.encomenda?.id?avancarOtimista(f.encomenda.id,para,f.encomenda.estado,()=>original.call(ctx,f,para,...resto)):original.call(ctx,f,para,...resto)};
  /** @type {any} */(novo).__sinc=1;F.avancar=novo}
/* «Aprovar pedidos» (prestador/servidor.js) usa ELOLogServidor.transitarEncomenda */
function ligarTransitar(){const S=W().ELOLogServidor;if(!S||typeof S.transitarEncomenda!=="function"||S.transitarEncomenda.__sinc)return;const original=S.transitarEncomenda;
  /** @this {any} @param {string} id @param {string} para @param {string} nota */
  const novo=function(id,para,nota){const ctx=this;return avancarOtimista(id,para,"",()=>original.call(ctx,id,para,nota))};
  /** @type {any} */(novo).__sinc=1;S.transitarEncomenda=novo}
function ligar(){ligarFicha();ligarTransitar()}
ligar();window.addEventListener("load",()=>setTimeout(ligar,300));

/* a releitura completa (encomendas-sincronizar.js) não mexe em encomendas pendentes e guarda a etapa confirmada */
window.addEventListener("elolog:encomendas-sincronizadas",()=>{ops().forEach(o=>{if(o.estadoServidor&&!o.pendingMutation)o.estadoConfirmado=o.estadoServidor})});
W().elologSincEncomendas={NOME,pendentes:()=>ops().filter(o=>o.pendingMutation).map(o=>({id:o.id,de:o.pendingFrom,para:o.pendingTo,conflito:o.conflito||null}))};
})();
