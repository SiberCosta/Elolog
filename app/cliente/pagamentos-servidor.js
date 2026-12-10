/* Elolog — Pagamentos do cliente a partir do servidor (v290, verificação de 10/12 para a apresentação).
   Antes, numa conta real o ecrã «Pagamentos» só mostrava o que estava guardado no navegador: ficava vazio e o cliente não sabia
   quanto devia nem como pagar. Agora cada encomenda do servidor tem uma linha com total, pago e em falta, lidos de pagamento_resumo
   (o mesmo cálculo que a ficha e o prestador veem). Sem pagamento online configurado pelo prestador, «Pagar» explica como pagar
   em vez de criar referências só neste aparelho. O comprovativo é o documento emitido pelo servidor (Centro documental).
   Em demonstração (sem servidor) nada muda. */
(function(){"use strict";
const S=()=>window.ELOLogServidor,u=()=>typeof currentUser!=="undefined"?currentUser:null;
const real=()=>u()?.role==="cliente"&&u()?.authenticatedBy!=="local-demo"&&!!S()?.ativo?.();
const lista=()=>typeof payments!=="undefined"&&Array.isArray(payments)?payments:null;
const ops=()=>typeof operations!=="undefined"&&Array.isArray(operations)?operations:[];
const aviso=(t,k)=>typeof showPlatformNotice==="function"?showPlatformNotice(t,k||"info"):console.info(t);
const resumos={};let lido=0,aLer=null;
const PAGAR_FORA="O pagamento online ainda não está disponível para esta encomenda. Pague diretamente ao prestador (transferência bancária ou numerário). Quando o prestador registar o pagamento, o valor em falta atualiza-se aqui e o comprovativo fica nos seus documentos.";
const doServidor=o=>o&&o.servidor===true&&o.estadoServidor&&!String(o.estadoServidor).startsWith("sim_")&&o.estadoServidor!=="cancelada";

/* lê o resumo de cada encomenda (no máximo a cada 30 s) */
async function ler(){if(aLer)return aLer;if(Date.now()-lido<30000)return;
  aLer=(async()=>{try{const sb=await S().cliente();await Promise.all(ops().filter(doServidor).map(async o=>{
      const{data,error}=await sb.rpc("pagamento_resumo",{p_encomenda:o.id});if(!error&&data)resumos[o.id]=data}));lido=Date.now()}
    catch(e){console.warn("Pagamentos do servidor:",e)}finally{aLer=null}})();return aLer}

/* uma linha por encomenda do servidor; substitui as linhas antigas só locais dessas encomendas */
function aplicar(){const l=lista();if(!l)return;
  ops().filter(doServidor).forEach(o=>{const r=resumos[o.id];if(!r)return;const id="PAY-"+o.id;
    for(let i=l.length-1;i>=0;i--)if(String(l[i].operationId)===String(o.id)&&l[i].id!==id)l.splice(i,1);
    let p=l.find(x=>x.id===id);if(!p){p={id,operationId:o.id,client:o.client,createdAt:o.createdAt};l.unshift(p)}
    const total=Number(r.total)||0,pago=Number(r.pago)||0,falta=Math.max(0,Number(r.falta)||0);
    Object.assign(p,{servidor:true,amount:total,amountDue:falta,currency:r.moeda||o.currency,online:!!r.online,
      method:pago>0?"Registado pelo prestador":r.online?"Multibanco ou MB WAY":"Ao prestador",
      status:total>0&&falta<=0.009?"Pago":pago>0?"Pagamento parcial":"Por pagar"})})}

function ligar(){
  const rp=window.renderPayments;if(typeof rp==="function"&&!rp.__srv){
    const n=function(){if(real()){aplicar();ler().then(()=>{aplicar();if(document.getElementById("paymentsList"))rp.apply(this,arguments)})}return rp.apply(this,arguments)};
    Object.assign(n,rp);n.__srv=1;window.renderPayments=n}
  const pg=window.pay;if(typeof pg==="function"&&!pg.__srv){
    const n=function(id){const p=lista()?.find(x=>x.id===id);if(real()&&p?.servidor&&!p.online){aviso(PAGAR_FORA,"info");return}return pg.apply(this,arguments)};
    Object.assign(n,pg);n.__srv=1;window.pay=n}
  const cp=window.confirmClientPaymentMethod;if(typeof cp==="function"&&!cp.__srv){
    const n=function(id){if(real()){aviso(PAGAR_FORA,"info");window.closeClientPaymentModal?.();return}return cp.apply(this,arguments)};
    Object.assign(n,cp);n.__srv=1;window.confirmClientPaymentMethod=n}
  const bc=window.baixarComprovativoPagamento;if(typeof bc==="function"&&!bc.__srv){
    const n=function(id){const p=lista()?.find(x=>x.id===id);if(real()&&p?.servidor&&window.elologCentroDoc){window.elologCentroDoc.abrir();return}return bc.apply(this,arguments)};
    Object.assign(n,bc);n.__srv=1;window.baixarComprovativoPagamento=n}}
/* liga depois do «load»: fica por fora de so-meus.js e de producao-3.js (pagamento online), que ligam antes */
if(document.readyState==="complete")setTimeout(ligar,700);else window.addEventListener("load",()=>setTimeout(ligar,700));
window.elologPagamentosCliente={ler,aplicar,resumos};
})();
