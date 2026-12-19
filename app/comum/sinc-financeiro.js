// @ts-check
/* Elolog — fase 2 da sincronização: pedidos (simulações), propostas e pagamentos (v222). Usa o motor comum/sincronizador.js.
   - Mudanças no servidor chegam logo (Realtime) ou, com a ligação em baixo, pelo polling incremental do motor; os ecrãs que já
     existiam releem os seus dados uma vez por rajada (cotações e aprovação do prestador, área do cliente, propostas, pagamentos).
   - Cliente: aceitar ou recusar uma proposta é otimista (o cartão mostra «A sincronizar…» e os botões saem até o servidor confirmar;
     erro → o cartão volta como estava, com a mensagem; rede em baixo → repete).
   - Pagamentos: sem alteração otimista de propósito. Um pagamento só aparece registado depois de o servidor o confirmar
     (valores financeiros nunca se mostram como feitos antes de o serem).
   - Saem os relógios destes ecrãs enquanto o motor está ativo: prestador/servidor.js (20 s), cliente/propostas-cliente.js (120 s);
     «simulacoes» e «pagamentos» saem do canal genérico de tempo-real.js. */
(function(){"use strict";
/** @returns {any} */ const W=()=>/** @type {any} */(window);
const Sinc=()=>W().elologSinc;
/** @returns {any} */ function eu(){try{return W().currentUser||(typeof currentUser!=="undefined"?currentUser:null)}catch(_){return null}}
const papel=()=>{const u=eu();return u?.role==="prestador"&&u.providerCompany?.server===true?"prestador":u?.role==="cliente"&&u.authenticatedBy!=="local-demo"?"cliente":u?.role==="admin"?"admin":""};

/** @type {Set<string>} */ const tabelas=new Set();let espera=0;
/** Releitura dos ecrãs existentes, uma vez por rajada. @param {string} tabela */
function reler(tabela){tabelas.add(tabela);clearTimeout(espera);espera=setTimeout(()=>{const t=[...tabelas];tabelas.clear();const p=papel();
  if(p==="prestador"){if(t.includes("simulacoes")||t.includes("propostas"))try{W().elologAtualizarCotacoes?.()}catch(_){}
    if(t.includes("pagamentos"))try{W().elologSincronizarEncomendas?.sincronizar?.()}catch(_){}
    ["renderProviderPagamentos","renderProviderDashboardForCompany"].forEach(f=>{try{if(t.includes("pagamentos"))W()[f]?.()}catch(_){}})}
  if(p==="cliente"){if(t.includes("propostas"))try{W().elologPropostasCliente?.carregar?.()}catch(_){}
    try{W().elologAtualizarCliente?.()}catch(_){}}
  if(p==="admin")try{W().elologAdminServidor?.atualizar?.()}catch(_){}
  /* os módulos que já ouviam o tempo real (pagamentos do cliente, centro de comando, avisos de novidade) */
  window.dispatchEvent(new CustomEvent("elolog:mudanca",{detail:{tabelas:t,origem:"sincronizador"}}))},250)}

const S=Sinc();
if(S){
  S.registar({nome:"simulacoes",tabela:"simulacoes",campos:"id,codigo,estado,updated_at",carimbo:"updated_at",eventos:["UPDATE","INSERT"],
    ativa:()=>!!papel(),aplicar:()=>{reler("simulacoes");return true},nova:()=>reler("simulacoes")});
  S.registar({nome:"propostas",tabela:"propostas",campos:"id,codigo,simulacao_id,estado,updated_at",carimbo:"updated_at",eventos:["UPDATE","INSERT"],
    ativa:()=>!!papel(),aplicar:()=>{reler("propostas");return true},nova:()=>reler("propostas")});
  S.registar({nome:"pagamentos",tabela:"pagamentos",campos:"id,encomenda_id,estado,valor,updated_at",carimbo:"updated_at",eventos:["UPDATE","INSERT"],
    ativa:()=>!!papel(),aplicar:()=>{reler("pagamentos");return true},nova:()=>reler("pagamentos")})}

/** Aceitar/recusar uma proposta com Optimistic UI (usado por cliente/propostas-cliente.js).
 * @param {{id:string, __pendente?:string}} p proposta da lista do ecrã
 * @param {boolean} aceitar
 * @param {() => Promise<any>} enviar chamada à função do servidor
 * @param {() => void} desenhar redesenha o cartão
 * @returns {Promise<any>} */
async function decidirProposta(p,aceitar,enviar,desenhar){const S=Sinc();const alvo=aceitar?"aceite":"recusada";
  if(!S?.ativo?.())return enviar();
  let resposta=null;
  await S.mutar({fonte:"propostas",id:p.id,rotulo:"a proposta",
    otimista:()=>{p.__pendente=alvo;desenhar()},
    enviar:async()=>{resposta=await enviar();return{id:p.id,estado:alvo}},
    confirma:(/** @type {any} */l)=>l.estado===alvo,anterior:(/** @type {any} */l)=>l.estado==="enviada",
    conflito:()=>{p.__pendente=undefined;desenhar()},
    reverter:(/** @type {any} */_l,/** @type {string} */motivo)=>{p.__pendente=undefined;desenhar();if(motivo)W().showPlatformNotice?.(motivo,"error")}});
  return resposta}
W().elologSincFinanceiro={decidirProposta,reler};
})();
